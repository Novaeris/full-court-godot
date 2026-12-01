class_name FcPlayerFigureIllustrated
extends RefCounted
## The stylised illustrated player figure: a sports-card look for the procedural portrait. Same contract as FcPlayerFigureHd (draw a resolved
## FcPlayerVisual onto any CanvasItem into a rectangle; the same visual always gives the same picture), but drawn like an illustration:
##   - flat colour with hard tone bands instead of soft gradients: each surface gets a shadow band cut from the shape itself (the shape minus
##     a copy moved toward the light), a thin highlight on the lit edge and a rim light in the team colour on the shadow side,
##   - a dark outline whose weight grows with size, heavier on the silhouette than on inner features,
##   - a closer crop with a bigger head and an athletic neck and shoulders, so the face reads at small sizes,
##   - stronger face structure (cheekbone planes, eye sockets, a nose shadow plane, jaw and chin shapes pushed further apart) so two players
##     with the same skin and hair are easier to tell apart; silhouette-first hair with chunky highlights; shaped beards.
## It reads ONLY the visual from FcPlayerVisual.resolve (plus the optional age and body inputs) and the hash traits of FcPlayerTraits, so
## identity, saves and the golden test are untouched. Colours and weights come from data/ui/portrait_style.json (FcPortraitStyle).
## Chosen with FcPlayerFigure.style = "illustrated" (opt-in until the founder approves the look).
## Detail by size (px of the figure's width): 0 below 30 (silhouette, hair, jersey), 1 below 56 (eyes and brows as strokes, tone bands),
## 2 below 90 (every feature, rim light), 3 below 150 (age lines, freckles, tattoos, trim), 4 above (hero: lashes, crease lines).

## Where the light comes from (up and to the left), as a unit vector pointing toward it.
const LIGHT := Vector2(-0.55, -0.83)
## Faces are lit more from the side, so the shadow falls down the right cheek instead of filling the lower face.
const FACE_LIGHT := Vector2(-0.88, -0.47)
## The rim light sits on the right, slightly from behind.
const RIM := Vector2(-1.0, 0.2)


# --- entry points ---------------------------------------------------------------------------------------------------------

## Head and shoulders filling `rect` (the same layout contract as FcPlayerFigureHd.bust, with a closer crop).
static func bust(ci: CanvasItem, rect: Rect2, visual: Dictionary) -> void:
	var px := minf(rect.size.x, rect.size.y * 0.9)
	var u := px / 100.0
	var c := _ctx(visual, px)
	var cx := rect.position.x + rect.size.x / 2.0
	_character(ci, Vector2(cx, rect.end.y - 26.0 * u), u, 40.0, 0.0, c)


## The whole player standing, filling `rect`.
static func full(ci: CanvasItem, rect: Rect2, visual: Dictionary) -> void:
	var body: Dictionary = FcPlayerTraits.body(str(visual.get("key", "")), visual.get("body_in", {}))
	var leg_scale := float(body["leg"]) / 100.0
	var floor_rel := 100.0 + 99.0 * leg_scale
	var u := minf(rect.size.y / (68.0 + floor_rel), rect.size.x / (108.0 * float(body["shoulder"]) / 100.0)) * float(body["height"]) / 106.0
	var c := _ctx(visual, u * 100.0)
	var cx := rect.position.x + rect.size.x / 2.0
	var chest_top := rect.position.y + rect.size.y - floor_rel * u
	_legs(ci, cx, chest_top, u, c)
	_character(ci, Vector2(cx, chest_top), u, 62.0 * float(body["torso"]) / 100.0, 36.0 * float(body["arm"]) / 100.0, c)


## A trading-card backdrop in the team colours: a dark field, a bright diagonal band and thin stripes (for hero shots; small portraits keep their well).
static func backdrop(ci: CanvasItem, rect: Rect2, visual: Dictionary) -> void:
	var primary: Color = visual["uniform"]["primary"]
	var secondary: Color = visual["uniform"]["secondary"]
	ci.draw_rect(rect, primary.darkened(0.62))
	var w := rect.size.x
	var h := rect.size.y
	var o := rect.position
	var band := PackedVector2Array([o + Vector2(w * 0.18, h), o + Vector2(w * 0.62, 0), o + Vector2(w * 1.0, 0), o + Vector2(w * 0.56, h)])
	for poly in FcFigureGeometry.within(band, _rect_pts(rect)):
		FcFigureGeometry.fill(ci, poly, Color(primary, 0.55))
	var step := maxf(4.0, w * 0.045)
	var x := -h
	while x < w:
		var a := o + Vector2(x, h)
		var b := o + Vector2(x + h, 0)
		ci.draw_line(_clip_point(a, b, rect), _clip_point(b, a, rect), Color(secondary, 0.1), maxf(1.0, w * 0.006), true)
		x += step
	ci.draw_rect(Rect2(o + Vector2(0, h * 0.86), Vector2(w, h * 0.14)), Color(primary.darkened(0.75), 0.6))


# --- context and colour -------------------------------------------------------------------------------------------------------

static func _ctx(visual: Dictionary, px: float) -> Dictionary:
	var id: Dictionary = visual["identity"]
	var prop: Dictionary = id.get("proportions", FcPlayerFigure.DEFAULTS)
	var key := str(visual.get("key", ""))
	var t := FcPlayerTraits.of(key, int(visual.get("age", 0)))
	var u := px / 100.0
	var detail := 0 if px < 30.0 else (1 if px < 56.0 else (2 if px < 90.0 else (3 if px < 150.0 else 4)))
	return {
		"key": key, "id": id, "prop": prop, "t": t, "u": u, "detail": detail,
		"skin": FcPlayerTraits.skin(id["skin_color"], int(prop.get("warmth", 0)), int(t["undertone"])),
		"hair": FcPlayerTraits.greyed(id["hair_color"], int(t["grey"])),
		"uniform": visual["uniform"],
		"body": FcPlayerTraits.body(key, visual.get("body_in", {})),
		"ink": FcPortraitStyle.color("ink"),
		"line": clampf(FcPortraitStyle.number("outline_width") * u, 0.8, 4.0),
		"thin": clampf(FcPortraitStyle.number("inner_line_width") * u, 0.7, 2.6),
		"rim": _rim_color(visual["uniform"]),
	}


## The rim light: the brighter of the two team colours, lifted, so it reads against skin and jersey alike.
static func _rim_color(uni: Dictionary) -> Color:
	var a: Color = uni["primary"]
	var b: Color = uni["secondary"]
	var pick := a if a.get_luminance() >= b.get_luminance() else b
	return pick.lightened(0.35)


## A shadow band colour: darker and pulled toward a tint (cool for cloth and hair, warm for skin), never just black.
static func _shade(base: Color, tint_name: String, amount: float) -> Color:
	return base.darkened(amount).lerp(FcPortraitStyle.color(tint_name), 0.22)


static func _rnd(key: String, i: int) -> float:
	return float(FcPlayerVisual.fnv1a("%s|il%d" % [key, i]) % 10000) / 10000.0


## The cel-shaded fill: base colour, a hard shadow band on the side away from the light, a thin highlight on the lit edge, the team-colour
## rim light on the shadow edge and the outline. `depth` is how wide the shadow band is (pixels). Everything is cut from the shape itself, so
## bands never leave the shape.
static func _cel(ci: CanvasItem, pts: PackedVector2Array, base: Color, c: Dictionary, tint: String, amount: float, depth: float, outline: bool = true, rim: bool = true, light: Vector2 = LIGHT, shine: float = 1.0) -> void:
	if pts.size() < 3:
		return
	FcFigureGeometry.fill(ci, pts, base)
	var detail: int = c["detail"]
	if detail >= 1 and depth > 0.0:
		for poly in FcFigureGeometry.minus(pts, FcFigureGeometry.moved(pts, light * depth)):
			FcFigureGeometry.fill(ci, poly, _shade(base, tint, amount))
		if detail >= 2 and shine > 0.0:
			var hi := depth * FcPortraitStyle.number("highlight_offset") / maxf(0.01, FcPortraitStyle.number("shadow_offset"))
			for poly in FcFigureGeometry.minus(pts, FcFigureGeometry.moved(pts, -light * hi)):
				FcFigureGeometry.fill(ci, poly, base.lerp(FcPortraitStyle.color("highlight"), FcPortraitStyle.number("highlight_amount") * shine))
			if rim:
				var r := depth * FcPortraitStyle.number("rim_offset") / maxf(0.01, FcPortraitStyle.number("shadow_offset"))
				for poly in FcFigureGeometry.minus(pts, FcFigureGeometry.moved(pts, RIM * r)):
					FcFigureGeometry.fill(ci, poly, Color(c["rim"], FcPortraitStyle.number("rim_strength")))
	if outline:
		FcFigureGeometry.outline(ci, pts, c["ink"], c["line"])


static func _rect_pts(r: Rect2) -> PackedVector2Array:
	return PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])


## Moves `p` along the line toward `q` until it is inside `r` (keeps backdrop stripes inside the card).
static func _clip_point(p: Vector2, q: Vector2, r: Rect2) -> Vector2:
	var out := p
	for i in 24:
		if r.grow(0.5).has_point(out):
			break
		out = out.lerp(q, 0.08)
	return out


# --- the character ----------------------------------------------------------------------------------------------------------

## Arms, neck and shoulders, jersey, then the head. `o` is the base of the neck on the shoulder line; torso_len and arm_len are in figure units.
static func _character(ci: CanvasItem, o: Vector2, u: float, torso_len: float, arm_len: float, c: Dictionary) -> void:
	var t: Dictionary = c["t"]
	var detail: int = c["detail"]
	var skin: Color = c["skin"]
	var body: Dictionary = c["body"]
	var build := float(c["id"]["build"])
	var sw := (0.94 + 0.07 * build) * float(body["shoulder"]) / 100.0 * sqrt(float(body["girth"]) / 100.0)
	var so := (1.0 - float(t["slope"])) * 1.8   # square shoulders sit higher
	var nw := 9.5 + 1.6 * float(t["neck"]) + 0.6 * build   # an athletic neck
	var depth := 7.0 * u
	for side in [-1.0, 1.0]:
		_arm(ci, o, u, side, sw, so, torso_len, arm_len, c)
	# neck and trapezius in one shape, under the head
	var yoke_r: Array = [Vector2(nw * 0.92, -34), Vector2(nw, -16), Vector2(nw + 8.0, -7.0 + so * 0.5), Vector2(25 * sw, -3.5 + so), Vector2(28 * sw, 8), Vector2(26 * sw, maxf(torso_len, 30.0))]
	var yoke := FcFigureGeometry.map(FcFigureGeometry.ring(yoke_r), o, u, u)
	_cel(ci, yoke, skin.darkened(0.04), c, "skin_shadow_tint", FcPortraitStyle.number("skin_shadow"), depth * 0.8)
	# the shadow the jaw throws on the neck: a hard band just under the chin
	if detail >= 1:
		var throat := FcFigureGeometry.ellipse_pts(o + Vector2(1.5, -25) * u, (nw + 2.0) * u, 7.5 * u, 18)
		for poly in FcFigureGeometry.within(throat, yoke):
			FcFigureGeometry.fill(ci, poly, Color(_shade(skin, "skin_shadow_tint", 0.42), 0.85))
	if detail >= 3:   # the neck muscles running to the collarbone
		for side in [-1.0, 1.0]:
			var s: float = side
			FcFigureGeometry.poly_line(ci, PackedVector2Array([o + Vector2(s * nw * 0.85, -24) * u, o + Vector2(s * nw * 0.35, -9) * u]), Color(c["ink"], 0.28), c["thin"] * 0.8)
	_jersey(ci, o, u, sw, so, torso_len, c)
	if int(t["chain"]) == 1 and detail >= 2:
		var chain := PackedVector2Array()
		for i in 11:
			var a := float(i) / 10.0
			chain.append(o + Vector2(lerpf(-12.0, 12.0, a), -6.0 + 15.0 * (1.0 - pow(2.0 * a - 1.0, 2.0))) * u)
		FcFigureGeometry.poly_line(ci, chain, c["ink"], 2.6 * u)
		FcFigureGeometry.poly_line(ci, chain, FcPortraitStyle.color("chain"), 1.5 * u)
	_head(ci, o + Vector2(0, -47) * u, 28.0 * u, c)


static func _arm(ci: CanvasItem, o: Vector2, u: float, side: float, sw: float, so: float, tlen: float, alen: float, c: Dictionary) -> void:
	var t: Dictionary = c["t"]
	var detail: int = c["detail"]
	var skin: Color = c["skin"]
	var uni: Dictionary = c["uniform"]
	var a_end := maxf(tlen, 34.0) + alen
	var pts: Array = [Vector2(23 * sw, -7 + so), Vector2(36 * sw, -4 + so), Vector2(44.5 * sw, 5 + so), Vector2(47.5 * sw, 19), Vector2(46 * sw, a_end * 0.55 + 6), Vector2(42 * sw, a_end), Vector2(32 * sw, a_end), Vector2(30.5 * sw, 24), Vector2(26.5 * sw, 3)]
	var poly := PackedVector2Array()
	for p in FcFigureGeometry.spline(pts, 3, true):
		poly.append(o + Vector2(p.x * side, p.y) * u)
	if side > 0.0:
		poly.reverse()
	_cel(ci, poly, skin.darkened(0.02 if side < 0.0 else 0.07), c, "skin_shadow_tint", FcPortraitStyle.number("skin_shadow"), 6.0 * u)
	if detail >= 3:   # the line between the shoulder and the upper arm
		var line := PackedVector2Array([o + Vector2(side * 37.0 * sw, 4.0 + so) * u, o + Vector2(side * 40.5 * sw, 14.0) * u, o + Vector2(side * 43.5 * sw, 19.0) * u])
		FcFigureGeometry.poly_line(ci, line, Color(c["ink"], 0.35), c["thin"])
	if ((int(t["tattoo"]) == 0 and side < 0.0) or (int(t["tattoo"]) == 1 and side > 0.0)) and detail >= 3:
		var ink := FcPortraitStyle.color("tattoo")
		for j in 3:
			var y0 := 10.0 + float(j) * 5.0
			var band := PackedVector2Array()
			for k in 7:
				var xx := lerpf(37.0, 46.5, float(k) / 6.0) * sw
				band.append(o + Vector2(xx * side, y0 + sin(float(k) * 1.3 + float(j)) * 1.5) * u)
			FcFigureGeometry.poly_line(ci, band, Color(ink, 0.7), 1.7 * u)
	if int(t["sleeve"]) == 1 and ((FcPlayerVisual.fnv1a(str(c["key"]) + "|sleeve_side") & 1) == 0) == (side < 0.0):
		var sleeve := PackedVector2Array()
		for p in [Vector2(36 * sw, -3 + so), Vector2(45 * sw, 4 + so), Vector2(48.3 * sw, 18), Vector2(47 * sw, a_end * 0.62 + 8), Vector2(33.5 * sw, a_end * 0.62 + 8), Vector2(30.5 * sw, 20)]:
			sleeve.append(o + Vector2(p.x * side, p.y) * u)
		if side > 0.0:
			sleeve.reverse()
		_cel(ci, sleeve, uni["secondary"], c, "cloth_shadow_tint", FcPortraitStyle.number("cloth_shadow"), 5.0 * u)
	if alen > 0.0:   # a hand
		_cel(ci, FcFigureGeometry.ellipse_pts(o + Vector2(side * 37.0 * sw, a_end + 6) * u, 5.8 * u, 8.4 * u, 16), skin.darkened(0.05), c, "skin_shadow_tint", FcPortraitStyle.number("skin_shadow"), 2.5 * u)


static func _jersey(ci: CanvasItem, o: Vector2, u: float, sw: float, so: float, tlen: float, c: Dictionary) -> void:
	var detail: int = c["detail"]
	var uni: Dictionary = c["uniform"]
	var primary: Color = uni["primary"]
	var secondary: Color = uni["secondary"]
	var right: Array = [Vector2(0, 13), Vector2(7, 3.5), Vector2(13, -7.5), Vector2(20.5 * sw, -6 + so), Vector2(28.5 * sw, -3.5 + so), Vector2(29.5 * sw, 7), Vector2(27 * sw, 17), Vector2(25.5 * sw, 27), Vector2(26 * sw, minf(34.0, tlen)), Vector2(27 * sw, tlen)]
	var ring := FcFigureGeometry.map(FcFigureGeometry.ring(right), o, u, u)
	_cel(ci, ring, primary, c, "cloth_shadow_tint", FcPortraitStyle.number("cloth_shadow"), 9.0 * u)
	var neck := PackedVector2Array([o + Vector2(13, -7.5) * u, o + Vector2(7, 3.5) * u, o + Vector2(0, 13) * u, o + Vector2(-7, 3.5) * u, o + Vector2(-13, -7.5) * u])
	if detail >= 2:
		for side in [-1.0, 1.0]:   # armhole trim
			var s: float = side
			var trim := PackedVector2Array()
			for p in [Vector2(28.5 * sw, -3.5 + so), Vector2(29.5 * sw, 7), Vector2(27 * sw, 17), Vector2(25.5 * sw, 27)]:
				trim.append(o + Vector2(p.x * s, p.y) * u)
			FcFigureGeometry.poly_line(ci, trim, secondary, 2.0 * u)
			if detail >= 3:   # a side panel
				ci.draw_line(o + Vector2(s * 25.5 * sw, 27) * u, o + Vector2(s * 26.6 * sw, tlen) * u, Color(secondary, 0.9), maxf(1.0, 2.2 * u), true)
	# neckline: the trim colour band with an ink edge inside and out
	FcFigureGeometry.poly_line(ci, neck, c["ink"], (4.6 if detail >= 2 else 3.4) * u)
	FcFigureGeometry.poly_line(ci, neck, secondary, (3.0 if detail >= 2 else 2.2) * u)
	if int(uni["number"]) > 0 or str(uni["abbreviation"]) != "":
		var font := FcUiFonts.display(700)
		if font == null:
			font = ThemeDB.fallback_font
		var text := str(uni["number"]) if int(uni["number"]) > 0 else str(uni["abbreviation"]).substr(0, 3)
		var fs := int(15 * u)
		if fs >= 6:
			var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			var pos := o + Vector2(0, 29.5 * u) - Vector2(w / 2.0, 0)
			ci.draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, maxi(2, int(2.6 * u)), c["ink"])
			ci.draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, secondary)


static func _legs(ci: CanvasItem, cx: float, top: float, u: float, c: Dictionary) -> void:
	var skin: Color = c["skin"]
	var uni: Dictionary = c["uniform"]
	var primary: Color = uni["primary"]
	var secondary: Color = uni["secondary"]
	var detail: int = c["detail"]
	var body: Dictionary = c["body"]
	var hip := top + 58.0 * u
	var shorts_end := top + 104.0 * u
	var leg_scale := float(body["leg"]) / 100.0
	var leg_map := 0.82 * leg_scale
	var floor_y := top + (100.0 + 99.0 * leg_scale) * u
	var girth := float(body["girth"]) / 100.0
	var shoes := [FcPortraitStyle.color("shoe_white"), FcPortraitStyle.color("shoe_black"), secondary.lightened(0.15), FcPortraitStyle.color("shoe_grey")]
	var shoe_color: Color = shoes[int(body["shoe"])]
	for side in [-1.0, 1.0]:
		var s: float = side
		var thigh_x := cx + s * 10.0 * u
		var outer: Array = [Vector2(22, 100), Vector2(22.5, 126), Vector2(19.5, 150), Vector2(20.5, 170), Vector2(18.5, 196), Vector2(15.5, 220)]
		var inner: Array = [Vector2(4, 220), Vector2(2.5, 196), Vector2(1.8, 170), Vector2(1.5, 150), Vector2(1.5, 126), Vector2(2, 100)]
		var poly := PackedVector2Array()
		for side_list in [outer, inner]:
			var mapped: Array = []
			for p in side_list:
				mapped.append(Vector2(p.x * s * 1.08 * girth, 100.0 + (p.y - 100.0) * leg_map))
			for p in FcFigureGeometry.spline(mapped, 3, false):
				poly.append(Vector2(cx + p.x * u, top + p.y * u))
		if s > 0.0:
			poly.reverse()
		_cel(ci, poly, skin.darkened(0.02 if s < 0.0 else 0.07), c, "skin_shadow_tint", FcPortraitStyle.number("skin_shadow"), 5.0 * u)
		var sock_top := floor_y - 20.0 * u
		var sock := _rect_pts(Rect2(thigh_x - 9.5 * u, sock_top, 19 * u, 18 * u))
		_cel(ci, sock, FcPortraitStyle.color("sock"), c, "cloth_shadow_tint", 0.18, 3.0 * u, true, false)
		ci.draw_rect(Rect2(thigh_x - 9.5 * u, sock_top + 3 * u, 19 * u, 2.4 * u), secondary)
		var shoe := PackedVector2Array([Vector2(thigh_x - 9 * u, floor_y - 3 * u), Vector2(thigh_x + 9 * u, floor_y - 3 * u), Vector2(thigh_x + 12 * u, floor_y + 2 * u), Vector2(thigh_x + 12.5 * u, floor_y + 7 * u), Vector2(thigh_x - 12.5 * u, floor_y + 7 * u), Vector2(thigh_x - 12 * u, floor_y + 2 * u)])
		_cel(ci, shoe, shoe_color, c, "cloth_shadow_tint", 0.25, 3.0 * u, true, false)
		ci.draw_rect(Rect2(thigh_x - 11 * u, floor_y + 5.2 * u, 23.5 * u, 2.6 * u), secondary)
		if detail >= 3:
			ci.draw_line(Vector2(thigh_x - 4 * u, floor_y), Vector2(thigh_x + 6 * u, floor_y + 2 * u), primary, maxf(1.0, 2.0 * u), true)
	var shorts := PackedVector2Array([Vector2(cx - 27 * u, hip - 4 * u), Vector2(cx + 27 * u, hip - 4 * u), Vector2(cx + 31 * u, shorts_end + 4 * u), Vector2(cx + 3 * u, shorts_end + 7 * u), Vector2(cx, shorts_end - 6 * u), Vector2(cx - 3 * u, shorts_end + 7 * u), Vector2(cx - 31 * u, shorts_end + 4 * u)])
	_cel(ci, shorts, primary.darkened(0.05), c, "cloth_shadow_tint", FcPortraitStyle.number("cloth_shadow"), 8.0 * u)
	ci.draw_rect(Rect2(cx - 27 * u, hip - 4 * u, 54 * u, 4.2 * u), secondary)
	if detail >= 2:
		for side in [-1.0, 1.0]:
			var s2: float = side
			ci.draw_line(Vector2(cx + s2 * 29 * u, hip), Vector2(cx + s2 * 31 * u, shorts_end + 4 * u), secondary, maxf(1.0, 3.0 * u), true)


# --- the head ---------------------------------------------------------------------------------------------------------------

static func _head_outline(hc: Vector2, rx: float, ry: float, prop: Dictionary, t: Dictionary) -> PackedVector2Array:
	var jaw := int(prop.get("jaw", 0))
	var cheek := float(t["cheek"])
	var jaw_x: float = [0.72, 0.86, 0.58][jaw] + 0.03 * cheek
	var chin_x: float = [0.34, 0.5, 0.2][jaw] + 0.07 * float(int(t["chin"]) - 1)
	var cheek_x := 0.88 + 0.05 * cheek
	var chin_y := 0.98 if jaw == 1 else 1.0
	var temple := 0.9 - 0.03 * float(1 - int(t["forehead"]))
	var right: Array = [Vector2(0, -1.0), Vector2(0.44, -0.97), Vector2(0.74, -0.85), Vector2(temple, -0.5), Vector2(0.97, -0.08), Vector2(cheek_x, 0.3), Vector2(jaw_x, 0.68), Vector2(chin_x, 0.92 * chin_y), Vector2(0.0, chin_y)]
	return FcFigureGeometry.map(FcFigureGeometry.spline(FcFigureGeometry.ring(right), 4, true), hc, rx, ry)


static func _head(ci: CanvasItem, hc: Vector2, ry: float, c: Dictionary) -> void:
	var t: Dictionary = c["t"]
	var prop: Dictionary = c["prop"]
	var id: Dictionary = c["id"]
	var detail: int = c["detail"]
	var skin: Color = c["skin"]
	var rx := ry * (float(prop.get("face_w", 86)) + 2.0 * float(t["cheek"])) / 100.0
	var outline := _head_outline(hc, rx, ry, prop, t)
	var style := str(id["hair"])
	var variant := int(t["hair_variant"])
	var hair: Color = c["hair"]
	_hair_back(ci, hc, rx, ry, style, variant, hair, c)
	if detail >= 1:   # ears
		var ear_r := ry * (0.19 + 0.025 * float(t["ear"]))
		for side in [-1.0, 1.0]:
			var s: float = side
			var ec := hc + Vector2(s * rx * 1.0, ry * 0.06)
			var ear := FcFigureGeometry.ellipse_pts(ec, ear_r * 0.66, ear_r * 1.05, 16)
			_cel(ci, ear, skin.darkened(0.08), c, "skin_shadow_tint", 0.3, ear_r * 0.35, true, s > 0.0)
			if detail >= 2:
				FcFigureGeometry.fill(ci, FcFigureGeometry.ellipse_pts(ec + Vector2(s * ear_r * 0.08, 0), ear_r * 0.28, ear_r * 0.58, 12), _shade(skin, "skin_shadow_tint", 0.36))
			if int(t["earring"]) == 1 and detail >= 2:
				ci.draw_circle(ec + Vector2(0, ear_r * 0.95), maxf(1.2, ry * 0.05), c["ink"])
				ci.draw_circle(ec + Vector2(0, ear_r * 0.95), maxf(1.0, ry * 0.038), FcPortraitStyle.color("earring"))
	_cel(ci, outline, skin, c, "skin_shadow_tint", FcPortraitStyle.number("skin_shadow"), ry * FcPortraitStyle.number("shadow_offset") * 1.1, false, true, FACE_LIGHT)
	if detail >= 2:
		_planes(ci, hc, rx, ry, skin, outline, prop, t, c)
	_facial_hair_back(ci, hc, rx, ry, str(id["facial_hair"]), hair, outline, c)
	if detail >= 1:
		_features(ci, hc, rx, ry, skin, prop, t, hair, c)
	_facial_hair_front(ci, hc, rx, ry, str(id["facial_hair"]), hair, c)
	FcFigureGeometry.outline(ci, outline, c["ink"], c["line"])
	_hair_front(ci, hc, rx, ry, style, variant, hair, outline, c)
	if int(prop.get("accessory", 0)) == 1 and detail >= 1:
		_headband(ci, hc, rx, ry, c)


## The structure of the face as flat planes: cheekbone hollows (deeper on a lean face), eye sockets, a forehead highlight and the chin.
static func _planes(ci: CanvasItem, hc: Vector2, rx: float, ry: float, skin: Color, outline: PackedVector2Array, prop: Dictionary, t: Dictionary, c: Dictionary) -> void:
	var shadow := _shade(skin, "skin_shadow_tint", 0.3)
	var lean := 1.0 - 0.3 * float(t["cheek"])
	for side in [-1.0, 1.0]:
		var s: float = side
		var strength := (0.5 if s > 0.0 else 0.26) * lean
		var plane := PackedVector2Array([hc + Vector2(s * rx * 0.94, ry * 0.08), hc + Vector2(s * rx * 0.6, ry * 0.3), hc + Vector2(s * rx * 0.58, ry * 0.46), hc + Vector2(s * rx * 0.78, ry * 0.66), hc + Vector2(s * rx * 0.99, ry * 0.4)])
		for poly in FcFigureGeometry.within(plane, outline):
			FcFigureGeometry.fill(ci, poly, Color(shadow, strength))
	var gap := rx * (float(prop.get("eye_gap", 34)) / 100.0 + 0.012)
	for side in [-1.0, 1.0]:
		var s2: float = side
		var socket := FcFigureGeometry.ellipse_pts(hc + Vector2(s2 * gap * 1.05, -ry * 0.12), rx * 0.25, ry * 0.08, 16)
		FcFigureGeometry.fill(ci, socket, Color(shadow, 0.1 if s2 < 0.0 else 0.18))
	var shine := FcFigureGeometry.ellipse_pts(hc + Vector2(-rx * 0.3, -ry * 0.6), rx * 0.34, ry * 0.13, 16)
	for poly in FcFigureGeometry.within(shine, outline):
		FcFigureGeometry.fill(ci, poly, Color(FcPortraitStyle.color("highlight"), 0.13))
	var chin := FcFigureGeometry.ellipse_pts(hc + Vector2(0, ry * 0.8), rx * 0.22, ry * 0.08, 14)
	FcFigureGeometry.fill(ci, chin, Color(FcPortraitStyle.color("highlight"), 0.08))


static func _features(ci: CanvasItem, hc: Vector2, rx: float, ry: float, skin: Color, prop: Dictionary, t: Dictionary, hair: Color, c: Dictionary) -> void:
	var detail: int = c["detail"]
	var ink: Color = c["ink"]
	var thin: float = c["thin"]
	var gap := rx * (float(prop.get("eye_gap", 34)) / 100.0 + 0.012)
	var ey := hc.y - ry * 0.03
	var esize := float(prop.get("eye_size", 100)) / 100.0
	var ew := ry * 0.21 * esize
	var eh: float = ry * [0.085, 0.105, 0.07][int(t["eye_shape"])] * (0.9 + 0.1 * esize)
	var tilt := float(t["eye_tilt"])
	var brow_col := hair.darkened(0.3).lerp(ink, 0.25)
	for side in [-1.0, 1.0]:
		var s: float = side
		var ex := hc.x + s * gap
		var inner := Vector2(ex - s * ew, ey + ew * 0.1 * tilt)
		var outer := Vector2(ex + s * ew, ey - ew * 0.16 * tilt - ew * 0.05)
		var upper := PackedVector2Array()
		var lower := PackedVector2Array()
		for i in 9:
			var f := float(i) / 8.0
			var base := inner.lerp(outer, f)
			var arc := sin(f * PI)
			upper.append(base + Vector2(0, -eh * 1.3 * arc * (1.0 + 0.2 * (1.0 - f))))
			lower.append(base + Vector2(0, eh * 0.8 * arc))
		if detail >= 2:
			var shape := PackedVector2Array(upper)
			var lower_rev := PackedVector2Array(lower)
			lower_rev.reverse()
			shape.append_array(lower_rev)
			FcFigureGeometry.fill(ci, shape, FcPortraitStyle.color("eye_white").lerp(skin, 0.1))
			var iris_center := Vector2(ex - s * ew * 0.03, ey - eh * 0.08)
			var iris_r: float = eh * 1.3
			for poly in FcFigureGeometry.within(FcFigureGeometry.ellipse_pts(iris_center, iris_r, iris_r, 16), shape):
				FcFigureGeometry.fill(ci, poly, FcPlayerTraits.IRIS_COLORS[int(t["iris"])])
			for poly in FcFigureGeometry.within(FcFigureGeometry.ellipse_pts(iris_center, iris_r * 0.5, iris_r * 0.5, 12), shape):
				FcFigureGeometry.fill(ci, poly, FcPortraitStyle.color("pupil"))
			var lid_shadow := FcFigureGeometry.minus(shape, FcFigureGeometry.moved(shape, Vector2(0, eh * 0.7)))
			for poly in lid_shadow:   # the lid's shadow on the eyeball: a hard band at the top
				FcFigureGeometry.fill(ci, poly, Color(ink, 0.22))
			ci.draw_circle(iris_center + Vector2(-iris_r * 0.32, -iris_r * 0.3), maxf(0.7, iris_r * 0.26), FcPortraitStyle.color("catchlight"))
		# the upper lid as a heavy tapered stroke with a flick at the outer corner; the lower lid faint
		var lid_w := maxf(1.2, ry * (0.06 if int(t["eye_shape"]) != 2 else 0.075))
		FcFigureGeometry.taper(ci, upper, lid_w * 0.7, lid_w * 1.15, ink)
		ci.draw_line(upper[8], upper[8] + Vector2(s * ew * 0.25, -ew * 0.14), ink, maxf(1.0, lid_w * 0.8), true)
		if detail >= 2:
			FcFigureGeometry.poly_line(ci, lower, Color(ink, 0.35), thin * 0.7)
		if detail >= 4:   # the lid crease
			var crease := PackedVector2Array()
			for i in 9:
				var f2 := float(i) / 8.0
				crease.append(inner.lerp(outer, f2) + Vector2(0, -eh * (1.9 if int(t["eye_shape"]) != 2 else 1.45) * sin(f2 * PI) - eh * 0.2))
			FcFigureGeometry.poly_line(ci, crease, Color(ink, 0.3), thin * 0.6)
		if detail >= 3 and int(t["lines"]) >= 2:
			FcFigureGeometry.poly_line(ci, PackedVector2Array([Vector2(ex - s * ew * 0.6, ey + eh * 2.1), Vector2(ex, ey + eh * 2.6), Vector2(ex + s * ew * 0.8, ey + eh * 2.1)]), Color(ink, 0.22), thin * 0.6)
		if detail >= 3 and int(t["lines"]) >= 3:
			for k in 2:
				ci.draw_line(outer + Vector2(s * ew * 0.25, 0), outer + Vector2(s * ew * 0.75, (float(k) - 0.5) * ew * 0.6), Color(ink, 0.25), maxf(1.0, thin * 0.6), true)
		# the brow: a bold tapered, arched shape
		var thick := ry * (0.05 + 0.03 * float(prop.get("brow", 1)))
		var arch := float(t["brow_arch"])
		var by := ey - ry * 0.21 - ry * 0.015 * float(int(t["brow_gap"]) - 1)
		var peak := by - ry * (0.04 + 0.03 * arch)
		var brow := FcFigureGeometry.spline([Vector2(ex - s * ew * 1.15, by + ry * 0.02), Vector2(ex - s * ew * 0.25, peak + ry * 0.01), Vector2(ex + s * ew * 0.6, peak), Vector2(ex + s * ew * 1.45, by + ry * 0.05)], 4)
		FcFigureGeometry.taper(ci, brow, thick * 1.15, thick * 0.3, brow_col)
	if detail < 2:
		return
	if int(t["scar"]) == 1:
		var sx := hc.x + gap * (1.0 if int(t["brow_gap"]) != 1 else -1.0)
		ci.draw_line(Vector2(sx - ry * 0.035, ey - ry * 0.32), Vector2(sx + ry * 0.05, ey - ry * 0.1), skin.lightened(0.4), maxf(1.0, ry * 0.035), true)
	if int(t["freckles"]) == 1 and detail >= 3:
		for i in 12:
			var fa := _rnd(str(c["key"]) + "fr", i)
			var fb := _rnd(str(c["key"]) + "fq", i)
			ci.draw_circle(Vector2(hc.x + (fa * 2.0 - 1.0) * rx * 0.55, hc.y + ry * (0.02 + fb * 0.26)), maxf(0.7, ry * 0.018), Color(skin.darkened(0.45), 0.6))
	if int(t["glasses"]) == 1:
		var frame := FcPortraitStyle.color("glasses_frame")
		for side in [-1.0, 1.0]:
			var s4: float = side
			var lens_c := Vector2(hc.x + s4 * gap, ey)
			FcFigureGeometry.fill(ci, FcFigureGeometry.ellipse_pts(lens_c, ew * 1.5, eh * 3.0, 18), Color(FcPortraitStyle.color("glasses_lens"), 0.16))
			FcFigureGeometry.outline(ci, FcFigureGeometry.ellipse_pts(lens_c, ew * 1.55, eh * 3.1, 18), frame, maxf(1.2, ry * 0.045))
		ci.draw_line(Vector2(hc.x - gap + ew * 1.55, ey), Vector2(hc.x + gap - ew * 1.55, ey), frame, maxf(1.0, ry * 0.035), true)
	# the nose: a shadow plane down its right side, the shadow under it, nostrils and a small hard highlight on the tip
	var nw := ry * (0.11 + 0.035 * float(t["nose_w"]) + 0.012 * float(prop.get("nose", 1)))
	var nbase := hc.y + ry * 0.25
	var bridge := 0.03 + 0.02 * float(t["nose_bridge"])
	var nshadow := _shade(skin, "skin_shadow_tint", 0.34)
	FcFigureGeometry.fill(ci, PackedVector2Array([Vector2(hc.x + rx * bridge, hc.y - ry * 0.1), Vector2(hc.x + rx * (bridge + 0.06), hc.y + ry * 0.12), Vector2(hc.x + nw * 1.0, nbase), Vector2(hc.x + nw * 0.4, nbase + ry * 0.04), Vector2(hc.x + rx * 0.01, nbase - ry * 0.02)]), Color(nshadow, 0.55))
	FcFigureGeometry.fill(ci, FcFigureGeometry.ellipse_pts(Vector2(hc.x + nw * 0.15, nbase + ry * 0.07), nw * 1.05, ry * 0.035, 14), Color(nshadow, 0.7))
	for side in [-1.0, 1.0]:
		var s2: float = side
		FcFigureGeometry.fill(ci, FcFigureGeometry.ellipse_pts(Vector2(hc.x + s2 * nw * 0.42, nbase + ry * 0.03), nw * 0.2, ry * 0.024, 10), Color(ink, 0.75))
	var wing := PackedVector2Array()
	for i in 6:
		var a := lerpf(-0.4, 1.3, float(i) / 5.0)
		wing.append(Vector2(hc.x - (nw * 0.62 + cos(a * 2.0) * nw * 0.38), nbase + sin(a) * ry * 0.06 - ry * 0.03))
	FcFigureGeometry.poly_line(ci, wing, Color(ink, 0.55), thin * 0.8)
	FcFigureGeometry.fill(ci, FcFigureGeometry.ellipse_pts(Vector2(hc.x - nw * 0.12, nbase - ry * 0.06), nw * 0.28, ry * 0.035, 10), Color(FcPortraitStyle.color("highlight"), 0.3))
	# the mouth: a dark upper lip, a lighter lower lip with a hard highlight, a clean mouth line and a shadow under the lower lip
	var my := hc.y + ry * 0.5
	var mw := rx * (0.27 + 0.035 * float(t["lips"]))
	var up := ry * (0.04 + 0.018 * float(t["lips"]))
	var low := ry * (0.055 + 0.026 * float(t["lips"]))
	var expr := int(prop.get("mouth", 0))
	var lift: float = ry * [0.055, 0.0, 0.0][expr]
	var lip_color := skin.lerp(FcPortraitStyle.color("lip_tint"), 0.42)
	var line := PackedVector2Array()
	var top_edge := PackedVector2Array()
	var bottom_edge := PackedVector2Array()
	for i in 11:
		var f := float(i) / 10.0 * 2.0 - 1.0
		var tilt_m := (ry * 0.05 * f) if expr == 2 else 0.0
		var yy: float = my - lift * f * f - tilt_m
		line.append(Vector2(hc.x + f * mw, yy))
		var body := pow(maxf(0.0, 1.0 - f * f), 0.7)
		top_edge.append(Vector2(hc.x + f * mw, yy - up * body + (up * 0.55 * exp(-f * f * 18.0))))
		bottom_edge.append(Vector2(hc.x + f * mw, yy + low * pow(maxf(0.0, 1.0 - f * f), 0.8)))
	FcFigureGeometry.fill(ci, FcFigureGeometry.ellipse_pts(Vector2(hc.x, my + low + ry * 0.05), mw * 0.6, ry * 0.04, 14), Color(_shade(skin, "skin_shadow_tint", 0.3), 0.75))
	var upper_lip := PackedVector2Array(top_edge)
	var line_rev := PackedVector2Array(line)
	line_rev.reverse()
	upper_lip.append_array(line_rev)
	FcFigureGeometry.fill(ci, upper_lip, _shade(lip_color, "skin_shadow_tint", 0.14))
	var lower_lip := PackedVector2Array(line)
	var bottom_rev := PackedVector2Array(bottom_edge)
	bottom_rev.reverse()
	lower_lip.append_array(bottom_rev)
	FcFigureGeometry.fill(ci, lower_lip, lip_color)
	FcFigureGeometry.fill(ci, FcFigureGeometry.ellipse_pts(Vector2(hc.x - mw * 0.15, line[5].y + low * 0.45), mw * 0.28, low * 0.18, 10), Color(FcPortraitStyle.color("highlight"), 0.28))
	FcFigureGeometry.poly_line(ci, line, ink, thin)
	if detail >= 3:
		if int(t["cleft"]) == 1:
			ci.draw_line(Vector2(hc.x, my + ry * 0.33), Vector2(hc.x, my + ry * 0.44), Color(ink, 0.25), maxf(1.0, thin * 0.7), true)
		if int(t["lines"]) >= 1:   # the folds from the nose to the mouth corners
			for side in [-1.0, 1.0]:
				var s3: float = side
				FcFigureGeometry.poly_line(ci, FcFigureGeometry.spline([Vector2(hc.x + s3 * nw * 1.15, nbase - ry * 0.02), Vector2(hc.x + s3 * mw * 1.15, my - ry * 0.08), Vector2(hc.x + s3 * mw * 1.2, my + ry * 0.02)], 3), Color(ink, 0.14 + 0.05 * float(t["lines"])), thin * 0.7)
		if int(t["lines"]) >= 2:
			for k in int(t["lines"]):
				var fy := hc.y - ry * (0.68 - 0.07 * float(k))
				FcFigureGeometry.poly_line(ci, PackedVector2Array([Vector2(hc.x - rx * 0.38, fy), Vector2(hc.x, fy - ry * 0.018), Vector2(hc.x + rx * 0.38, fy)]), Color(ink, 0.18), thin * 0.6)


# --- facial hair ------------------------------------------------------------------------------------------------------------

## The lower face below a cut line (the beard area): the head outline under `top`, closed by `inner` (head units).
static func _beard_polygon(hc: Vector2, rx: float, ry: float, outline: PackedVector2Array, inner: Array, top: float, grow: float = 0.0) -> PackedVector2Array:
	var poly := PackedVector2Array()
	for p in outline:
		if p.y >= hc.y + ry * top:
			poly.append(hc + (p - hc) * Vector2(1.0 + grow * 0.4, 1.0 + grow))
	for q in inner:
		poly.append(hc + Vector2(q.x * rx, q.y * ry))
	return poly


static func _facial_hair_back(ci: CanvasItem, hc: Vector2, rx: float, ry: float, style: String, hair: Color, outline: PackedVector2Array, c: Dictionary) -> void:
	var detail: int = c["detail"]
	if style == "none" or detail == 0:
		return
	var col := hair.darkened(0.06)
	var mouth: Array = [Vector2(-0.94, 0.0), Vector2(-0.68, 0.3), Vector2(-0.42, 0.42), Vector2(-0.3, 0.48), Vector2(-0.24, 0.66), Vector2(0, 0.62), Vector2(0.24, 0.66), Vector2(0.3, 0.48), Vector2(0.42, 0.42), Vector2(0.68, 0.3), Vector2(0.94, 0.0)]
	match style:
		"stubble":
			var poly := _beard_polygon(hc, rx, ry, outline, mouth, 0.06)
			for p in FcFigureGeometry.within(poly, outline):
				FcFigureGeometry.fill(ci, p, Color(col, 0.32))
			FcFigureGeometry.fill(ci, _moustache(hc, rx, ry, 0.0), Color(col, 0.28))
		"beard":
			var poly2 := _beard_polygon(hc, rx, ry, outline, mouth, 0.02, 0.03)
			_cel(ci, poly2, col, c, "hair_shadow_tint", FcPortraitStyle.number("hair_shadow"), ry * 0.16, false, false, FACE_LIGHT, 0.45)
			if detail >= 3:   # a few hard strands of light along the jaw
				for i in 5:
					var a := float(i) - 2.0
					ci.draw_line(hc + Vector2(a * rx * 0.26, ry * 0.78), hc + Vector2(a * rx * 0.31, ry * 0.96), Color(FcPortraitStyle.color("highlight"), 0.12), maxf(1.0, ry * 0.025), true)
		"goatee":
			var chin := PackedVector2Array([hc + Vector2(-rx * 0.3, ry * 0.6), hc + Vector2(-rx * 0.18, ry * 0.68), hc + Vector2(0, ry * 0.64), hc + Vector2(rx * 0.18, ry * 0.68), hc + Vector2(rx * 0.3, ry * 0.6), hc + Vector2(rx * 0.22, ry * 0.96), hc + Vector2(0, ry * 1.05), hc + Vector2(-rx * 0.22, ry * 0.96)])
			_cel(ci, chin, col, c, "hair_shadow_tint", FcPortraitStyle.number("hair_shadow"), ry * 0.08, false, false, FACE_LIGHT, 0.45)


static func _moustache(hc: Vector2, rx: float, ry: float, extra: float) -> PackedVector2Array:
	var my := hc.y + ry * 0.5
	return PackedVector2Array([Vector2(hc.x - rx * (0.36 + extra), my + ry * 0.01), Vector2(hc.x - rx * 0.2, my - ry * 0.14), Vector2(hc.x, my - ry * 0.1), Vector2(hc.x + rx * 0.2, my - ry * 0.14), Vector2(hc.x + rx * (0.36 + extra), my + ry * 0.01), Vector2(hc.x + rx * 0.17, my - ry * 0.04), Vector2(hc.x, my - ry * 0.035), Vector2(hc.x - rx * 0.17, my - ry * 0.04)])


static func _facial_hair_front(ci: CanvasItem, hc: Vector2, rx: float, ry: float, style: String, hair: Color, c: Dictionary) -> void:
	var detail: int = c["detail"]
	if detail < 2 or not (style == "goatee" or style == "beard"):
		return
	var m := _moustache(hc, rx, ry, 0.04 if style == "beard" else 0.0)
	_cel(ci, m, hair.darkened(0.06), c, "hair_shadow_tint", FcPortraitStyle.number("hair_shadow"), ry * 0.05, false, false, FACE_LIGHT, 0.0)


# --- hair -------------------------------------------------------------------------------------------------------------------

## The hairline: a curve across the forehead that rises with the forehead trait and recedes with age (as in FcPlayerFigureHd).
static func _hairline(hc: Vector2, rx: float, ry: float, t: Dictionary) -> PackedVector2Array:
	var age_push := clampf(float(int(t["age"]) - 26) / 14.0, 0.0, 1.0) * 0.045 * float(int(t["recession"]))
	var hl := -0.55 + 0.035 * float(int(t["forehead"]) - 1) + age_push
	var side_up := -0.26 + age_push * 1.8
	var pts: Array = [Vector2(1.0, -0.02), Vector2(0.97, side_up), Vector2(0.8, hl - 0.05), Vector2(0.44, hl - 0.02), Vector2(0.0, hl)]
	var ring: Array = []
	for p in pts:
		ring.append(p)
	for i in range(pts.size() - 2, -1, -1):
		var p: Vector2 = pts[i]
		ring.append(Vector2(-p.x, p.y))
	return FcFigureGeometry.map(FcFigureGeometry.spline(ring, 3, false), hc, rx, ry)


## The hair cap: the skull top (an outer arc) over the hairline. `grow` thickens it, `lift` raises the crown, `bumps` makes a curly edge.
static func _cap(hc: Vector2, rx: float, ry: float, t: Dictionary, grow: float = 0.04, lift: float = 0.0, bumps: float = 0.0) -> PackedVector2Array:
	var poly := PackedVector2Array()
	var steps := 28
	for i in steps + 1:
		var a := lerpf(PI, TAU, float(i) / float(steps))
		var lifted := lift * pow(sin(a - PI), 2.0)
		var bump := 1.0 + bumps * absf(sin(a * 9.0))
		poly.append(hc + Vector2(cos(a) * rx * (1.04 + grow) * bump, sin(a) * ry * (1.03 + grow + lifted) * bump))
	poly.append_array(_hairline(hc, rx, ry, t))
	return poly


## A hair mass: the shape, its shadow band and highlight, then the outline (silhouette first; detail comes from the bands).
static func _mass(ci: CanvasItem, pts: PackedVector2Array, hair: Color, ry: float, c: Dictionary, outline: bool = true, alpha: float = 1.0) -> void:
	if alpha < 1.0:
		FcFigureGeometry.fill(ci, pts, Color(hair, alpha))
		return
	_cel(ci, pts, hair, c, "hair_shadow_tint", FcPortraitStyle.number("hair_shadow"), ry * 0.2, outline, false, LIGHT, 0.45)


## Chunky sheen marks on top of a hair shape (two or three hard, curved highlight strokes on the lit side).
static func _sheen(ci: CanvasItem, hc: Vector2, rx: float, ry: float, hair: Color, c: Dictionary, count: int, radius: float) -> void:
	if int(c["detail"]) < 2:
		return
	var col := Color(hair.lightened(0.42), 0.55)
	for i in count:
		var a0 := PI * (1.18 + 0.09 * float(i))
		var arc := PackedVector2Array()
		for k in 5:
			var a := a0 + float(k) * 0.07
			arc.append(hc + Vector2(cos(a) * rx * radius, sin(a) * ry * radius))
		FcFigureGeometry.taper(ci, arc, ry * 0.035, ry * 0.012, col)


static func _hair_back(ci: CanvasItem, hc: Vector2, rx: float, ry: float, style: String, variant: int, hair: Color, c: Dictionary) -> void:
	var detail: int = c["detail"]
	var u: float = c["u"]
	match style:
		"afro":
			var size: float = [1.0, 1.16, 0.84][variant]
			var centre := hc + Vector2(0, -ry * 0.3)
			var ring := PackedVector2Array()
			for i in 48:
				var a := TAU * float(i) / 48.0
				var bump := 1.0 + (0.05 * absf(sin(a * 8.0 + float(variant))) if detail >= 1 else 0.0)
				ring.append(centre + Vector2(cos(a) * rx * 1.5 * size * bump, sin(a) * ry * 1.27 * size * bump))
			_mass(ci, ring, hair, ry * 1.2, c)
		"long":
			var back := PackedVector2Array([hc + Vector2(-rx * 1.14, -ry * 0.15), hc + Vector2(-rx * 1.18, ry * 1.2), hc + Vector2(-rx * 0.96, ry * 1.9), hc + Vector2(rx * 0.96, ry * 1.9), hc + Vector2(rx * 1.18, ry * 1.2), hc + Vector2(rx * 1.14, -ry * 0.15), hc + Vector2(0, -ry * 1.08)])
			if variant == 2:   # a ponytail: only a short fall behind the neck
				back = PackedVector2Array([hc + Vector2(-rx * 0.5, -ry * 0.6), hc + Vector2(-rx * 0.72, ry * 1.0), hc + Vector2(0, ry * 1.38), hc + Vector2(rx * 0.72, ry * 1.0), hc + Vector2(rx * 0.5, -ry * 0.6)])
			_mass(ci, back, hair.darkened(0.12), ry, c)
		"locs":
			var count := 5 if variant != 2 else 3
			for side in [-1.0, 1.0]:
				var s: float = side
				for j in count:
					var x0 := hc.x + s * rx * (0.6 + 0.14 * float(j))
					var len := ry * (1.15 + 0.2 * _rnd(c["key"], j + 3) + (0.5 if variant == 1 else 0.0))
					var p := PackedVector2Array([Vector2(x0, hc.y - ry * 0.35), Vector2(x0 + s * rx * 0.05, hc.y + len * 0.3), Vector2(x0 + s * rx * 0.1, hc.y + len)])
					var strand := FcFigureGeometry.taper_poly(FcFigureGeometry.spline(p, 4), 4.2 * u, 3.2 * u)
					_cel(ci, strand, hair.lightened(0.05 * float(j % 2)), c, "hair_shadow_tint", FcPortraitStyle.number("hair_shadow"), 1.6 * u, detail >= 2, false)
		"braids":
			if variant == 1:   # box braids hang behind the ears
				for side in [-1.0, 1.0]:
					var s2: float = side
					for j in 6:
						var x1 := hc.x + s2 * rx * (0.68 + 0.1 * float(j))
						var p2 := PackedVector2Array([Vector2(x1, hc.y - ry * 0.4), Vector2(x1 + s2 * rx * 0.04, hc.y + ry * 0.6), Vector2(x1 + s2 * rx * 0.06, hc.y + ry * (1.4 + 0.12 * float(j % 3)))])
						var braid := FcFigureGeometry.taper_poly(FcFigureGeometry.spline(p2, 4), 3.2 * u, 2.4 * u)
						_cel(ci, braid, hair, c, "hair_shadow_tint", FcPortraitStyle.number("hair_shadow"), 1.2 * u, detail >= 2, false)


static func _hair_front(ci: CanvasItem, hc: Vector2, rx: float, ry: float, style: String, variant: int, hair: Color, outline: PackedVector2Array, c: Dictionary) -> void:
	var detail: int = c["detail"]
	var t: Dictionary = c["t"]
	var u: float = c["u"]
	var ink: Color = c["ink"]
	match style:
		"bald":
			if variant == 0:   # a shaved shadow over the scalp
				for poly in FcFigureGeometry.within(_cap(hc, rx, ry, t, 0.0), outline):
					FcFigureGeometry.fill(ci, poly, Color(hair, 0.28))
			if detail >= 2:   # a hard shine on the dome
				var shine := FcFigureGeometry.ellipse_pts(hc + Vector2(-rx * 0.34, -ry * 0.78), rx * 0.28, ry * 0.09, 14)
				FcFigureGeometry.fill(ci, shine, Color(FcPortraitStyle.color("highlight"), 0.32))
		"short":
			if variant == 0:   # a buzz cut: a close shadow of hair, no volume
				for poly in FcFigureGeometry.within(_cap(hc, rx, ry, t, 0.0), outline):
					FcFigureGeometry.fill(ci, poly, Color(hair, 0.78))
				FcFigureGeometry.poly_line(ci, _hairline(hc, rx, ry, t), Color(ink, 0.4), c["thin"] * 0.7)
			else:
				_mass(ci, _cap(hc, rx, ry, t, 0.05, 0.14 if variant == 2 else 0.03), hair, ry, c)
				if variant == 2 and detail >= 2:   # a side part
					ci.draw_line(hc + Vector2(-rx * 0.3, -ry * 1.1), hc + Vector2(-rx * 0.32, -ry * 0.64), ink, maxf(1.0, c["thin"]), true)
				_sheen(ci, hc, rx, ry, hair, c, 2, 0.92)
		"fade":
			# faded sides: a thin shadow of hair, then a solid top
			for poly in FcFigureGeometry.within(_cap(hc, rx, ry, t, 0.0), outline):
				FcFigureGeometry.fill(ci, poly, Color(hair, 0.42))
			var top_cut := _rect_pts(Rect2(hc.x - rx * 2.0, hc.y - ry * 3.0, rx * 4.0, ry * 2.45))
			match variant:
				0:   # a high top
					var top := PackedVector2Array([hc + Vector2(-rx * 0.8, -ry * 0.62), hc + Vector2(-rx * 0.8, -ry * 1.42), hc + Vector2(-rx * 0.55, -ry * 1.55), hc + Vector2(rx * 0.55, -ry * 1.55), hc + Vector2(rx * 0.8, -ry * 1.42), hc + Vector2(rx * 0.8, -ry * 0.62)])
					_mass(ci, top, hair, ry, c)
				1:   # curls on top
					for poly in FcFigureGeometry.within(_cap(hc, rx, ry, t, 0.1, 0.06, 0.06), top_cut):
						_mass(ci, poly, hair, ry, c)
				_:   # a short brushed top with waves
					for poly in FcFigureGeometry.within(_cap(hc, rx, ry, t, 0.04), top_cut):
						_mass(ci, poly, hair, ry, c)
					if detail >= 2:
						for k in 3:
							var y := hc.y - ry * (0.98 - 0.13 * float(k))
							FcFigureGeometry.poly_line(ci, PackedVector2Array([Vector2(hc.x - rx * 0.5, y), Vector2(hc.x - rx * 0.15, y - ry * 0.05), Vector2(hc.x + rx * 0.15, y), Vector2(hc.x + rx * 0.5, y - ry * 0.05)]), Color(hair.lightened(0.3), 0.55), c["thin"] * 0.8)
			_sheen(ci, hc, rx, ry, hair, c, 1, 0.95)
		"afro":
			_mass(ci, _cap(hc, rx, ry, t, 0.07, 0.0, 0.03), hair, ry, c, false)
			_sheen(ci, hc + Vector2(0, -ry * 0.3), rx * 1.45, ry * 1.2, hair, c, 3, 0.85)
		"curly":
			_mass(ci, _cap(hc, rx, ry, t, 0.1, 0.05 + 0.04 * float(variant), 0.07), hair, ry, c)
			if detail >= 2:   # curl marks
				for i in 7:
					var a := PI * (1.15 + 0.11 * float(i))
					var p := hc + Vector2(cos(a) * rx * 0.86, sin(a) * ry * 0.92)
					ci.draw_arc(p, ry * 0.08, 0.0, PI * 1.3, 8, Color(hair.lightened(0.35), 0.6), maxf(1.0, c["thin"] * 0.8), true)
		"braids":
			var cap_b := _cap(hc, rx, ry, t, 0.03)
			_mass(ci, cap_b, hair, ry, c)
			if variant == 0 and detail >= 1:   # cornrows running back over the skull
				for i in 7:
					var f := (float(i) - 3.0) / 3.0
					var rows := PackedVector2Array()
					for k in 5:
						var kk := float(k) / 4.0
						rows.append(hc + Vector2(f * rx * (0.72 - 0.45 * kk), -ry * (0.5 + 0.55 * kk)))
					for piece in Geometry2D.intersect_polyline_with_polygon(rows, cap_b):
						FcFigureGeometry.poly_line(ci, piece, Color(ink, 0.45), c["thin"])
			elif variant == 2:   # a top bun
				_mass(ci, FcFigureGeometry.ellipse_pts(hc + Vector2(0, -ry * 1.2), ry * 0.32, ry * 0.28, 18), hair, ry * 0.5, c)
		"locs":
			_mass(ci, _cap(hc, rx, ry, t, 0.06, 0.04), hair, ry, c)
			if detail >= 1:   # twists across the crown
				for i in 7:
					var a3 := PI * 1.1 + float(i) * PI * 0.8 / 6.0
					var twist := FcFigureGeometry.taper_poly(PackedVector2Array([hc + Vector2(cos(a3) * rx * 0.7, sin(a3) * ry * 0.7), hc + Vector2(cos(a3) * rx * 1.1, sin(a3) * ry * 1.14 - ry * 0.05)]), 4.2 * u, 3.4 * u)
					_cel(ci, twist, hair.lightened(0.06), c, "hair_shadow_tint", FcPortraitStyle.number("hair_shadow"), 1.4 * u, detail >= 2, false)
		"long":
			_mass(ci, _cap(hc, rx, ry, t, 0.05, 0.02), hair, ry, c)
			if variant != 2:   # the front falls past the ears on both sides
				for side in [-1.0, 1.0]:
					var s2: float = side
					var lock := PackedVector2Array([hc + Vector2(s2 * rx * 0.88, -ry * 0.45), hc + Vector2(s2 * rx * 1.16, -ry * 0.1), hc + Vector2(s2 * rx * 1.18, ry * 1.25), hc + Vector2(s2 * rx * 0.95, ry * 1.25), hc + Vector2(s2 * rx * 0.98, ry * 0.1)])
					if s2 > 0.0:
						lock.reverse()
					_mass(ci, lock, hair, ry * 0.6, c)
			if detail >= 2:
				ci.draw_line(hc + Vector2(rx * 0.24, -ry * 1.04), hc + Vector2(rx * 0.42, -ry * 0.6), ink, maxf(1.0, c["thin"]), true)
				_sheen(ci, hc, rx, ry, hair, c, 3, 0.95)
	# grey at the temples with age, over styled hair that shows a hairline
	if int(t["grey"]) >= 1 and style in ["short", "fade", "braids", "locs", "long"] and detail >= 2:
		var cap_g := _cap(hc, rx, ry, t, 0.05)
		for side in [-1.0, 1.0]:
			var s3: float = side
			var patch := FcFigureGeometry.ellipse_pts(hc + Vector2(s3 * rx * 0.86, -ry * 0.3), rx * 0.24, ry * (0.2 + 0.1 * float(t["grey"])), 12)
			for poly in FcFigureGeometry.within(cap_g, patch):
				FcFigureGeometry.fill(ci, poly, Color(0.76, 0.76, 0.78, 0.3 + 0.15 * float(t["grey"])))


static func _headband(ci: CanvasItem, hc: Vector2, rx: float, ry: float, c: Dictionary) -> void:
	var y := hc.y - ry * 0.52
	var half := rx * 1.0 * sqrt(maxf(0.0, 1.0 - pow(0.5, 2.0)))
	var band := PackedVector2Array([Vector2(hc.x - half, y - ry * 0.09), Vector2(hc.x, y - ry * 0.11), Vector2(hc.x + half, y - ry * 0.09), Vector2(hc.x + half, y + ry * 0.07), Vector2(hc.x, y + ry * 0.09), Vector2(hc.x - half, y + ry * 0.07)])
	_cel(ci, band, c["uniform"]["secondary"], c, "cloth_shadow_tint", FcPortraitStyle.number("cloth_shadow"), ry * 0.08)
	ci.draw_line(Vector2(hc.x - half, y + ry * 0.07), Vector2(hc.x + half, y + ry * 0.09), c["uniform"]["primary"], maxf(1.0, ry * 0.035), true)

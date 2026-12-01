extends FcTestCase
## The stylised illustrated portrait (FcPlayerFigureIllustrated, opt-in): its style data is complete, the shipped default stays the approved HD
## look, the style is presentation only (it never changes a resolved visual), the cache keeps the looks apart, the head shape is deterministic
## and varies with the face, and the polygon helpers the cel shading is cut with behave. Drawing itself needs a scene tree:
## tests/live/test_live_player_illustrated.gd.


func after_each() -> void:
	FcPlayerFigure.hd_enabled = true
	FcPlayerFigure.style = FcPlayerFigure.STYLE_HD


func _visual(key: String) -> Dictionary:
	return FcPlayerVisual.resolve(FcPlayerPresentation.subject(key, "Illustrated Test", {"name": "T", "abbreviation": "TTT", "primary": "#1F3A5F", "secondary": "#C8A951"}, 7))


func test_the_style_data_is_complete() -> void:
	assert_eq(FcPortraitStyle.problems(), [], "every colour and number of data/ui/portrait_style.json is present and valid")
	assert_true(FcPortraitStyle.number("outline_width") > 0.0)
	assert_true(FcPortraitStyle.color("ink").get_luminance() < 0.2, "the outline is dark")


func test_the_approved_hd_look_stays_the_default() -> void:
	assert_eq(FcPlayerFigure.style, FcPlayerFigure.STYLE_HD, "illustrated is opt-in until the founder approves it")
	assert_eq(FcPlayerFigure.look_id(), "hd")
	FcPlayerFigure.style = FcPlayerFigure.STYLE_ILLUSTRATED
	assert_eq(FcPlayerFigure.look_id(), "illustrated")
	FcPlayerFigure.hd_enabled = false
	assert_eq(FcPlayerFigure.look_id(), "v1", "the old simple figure ignores the style")


func test_the_style_is_presentation_only() -> void:
	var subject := FcPlayerPresentation.subject("ill:same", "Same", {}, 4)
	var hd := FcPlayerVisual.resolve(subject)
	FcPlayerFigure.style = FcPlayerFigure.STYLE_ILLUSTRATED
	assert_eq(FcPlayerVisual.resolve(subject), hd, "switching the look never changes who the player is")


func test_the_two_looks_never_share_a_cached_picture() -> void:
	var v := _visual("ill:cache")
	var hd := FcPortraitBake.cache_key(v, Vector2i(96, 96), "bust")
	FcPlayerFigure.style = FcPlayerFigure.STYLE_ILLUSTRATED
	var ill := FcPortraitBake.cache_key(v, Vector2i(96, 96), "bust")
	assert_true(hd != ill, "the look is part of the cache key")
	assert_eq(ill, FcPortraitBake.cache_key(v, Vector2i(96, 96), "bust"), "and the same look gives the same key")


func test_the_head_shape_is_deterministic_and_varies_with_the_face() -> void:
	var t := FcPlayerTraits.of("ill:head")
	var hc := Vector2(50, 40)
	var round_jaw := {"face_w": 86, "jaw": 0}
	var a := FcPlayerFigureIllustrated._head_outline(hc, 24.0, 28.0, round_jaw, t)
	assert_eq(a, FcPlayerFigureIllustrated._head_outline(hc, 24.0, 28.0, round_jaw, t), "same face, same head")
	var square := FcPlayerFigureIllustrated._head_outline(hc, 24.0, 28.0, {"face_w": 86, "jaw": 1}, t)
	var narrow := FcPlayerFigureIllustrated._head_outline(hc, 24.0, 28.0, {"face_w": 86, "jaw": 2}, t)
	assert_true(a != square and a != narrow and square != narrow, "each jaw is a different shape")
	assert_true(_width_at(square, hc.y + 28.0 * 0.7) > _width_at(narrow, hc.y + 28.0 * 0.7) + 4.0, "a square jaw is clearly wider than a narrow one low on the face")
	for p in a:
		assert_true(p.y >= hc.y - 28.0 - 0.5 and p.y <= hc.y + 28.0 + 0.5, "the head stays inside its height")


func _width_at(outline: PackedVector2Array, y: float) -> float:
	var lo := 1.0e9
	var hi := -1.0e9
	for p in outline:
		if absf(p.y - y) < 2.0:
			lo = minf(lo, p.x)
			hi = maxf(hi, p.x)
	return hi - lo


func test_the_cel_bands_are_cut_from_the_shape_itself() -> void:
	var square := PackedVector2Array([Vector2(0, 0), Vector2(10, 0), Vector2(10, 10), Vector2(0, 10)])
	var band := FcFigureGeometry.minus(square, FcFigureGeometry.moved(square, Vector2(-2, -2)))
	assert_true(not band.is_empty(), "a shadow band remains on the far side")
	var area := 0.0
	for poly in band:
		for p in poly:
			assert_true(p.x >= -0.001 and p.x <= 10.001 and p.y >= -0.001 and p.y <= 10.001, "a band never leaves its shape")
		area += _area(poly)
	assert_true(absf(area - 36.0) < 0.01, "the band is the L-shaped strip the moved copy leaves uncovered (100 - 64): %s" % area)
	assert_eq(FcFigureGeometry.minus(square, FcFigureGeometry.moved(square, Vector2(50, 0))).size(), 1, "nothing covered: the whole shape")
	assert_eq(FcFigureGeometry.minus(PackedVector2Array(), square), [] as Array[PackedVector2Array], "an empty shape gives no band")
	assert_true(not FcFigureGeometry.within(square, FcFigureGeometry.moved(square, Vector2(5, 5))).is_empty(), "overlap is found")


func _area(poly: PackedVector2Array) -> float:
	var a := 0.0
	for i in poly.size():
		var p := poly[i]
		var q := poly[(i + 1) % poly.size()]
		a += p.x * q.y - q.x * p.y
	return absf(a) / 2.0


func test_the_rim_light_is_the_brighter_team_colour() -> void:
	var rim := FcPlayerFigureIllustrated._rim_color({"primary": Color("1F3A5F"), "secondary": Color("C8A951")})
	assert_true(rim.get_luminance() > Color("C8A951").get_luminance(), "lifted from the brighter colour (the gold, not the navy)")

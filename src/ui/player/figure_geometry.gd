class_name FcFigureGeometry
extends RefCounted
## Shared 2D geometry for the procedural player figures (FcPlayerFigureHd and FcPlayerFigureIllustrated): smooth outlines from a few control
## points, mirrored rings, ellipses, safe polygon fills and strokes, and the polygon boolean helpers the cel shading is built from.
## Why one file: both figures build heads and bodies from the same kinds of curves; keeping them here means a fix (for example a polygon that
## cannot be triangulated at a tiny size) helps both, and the figures only describe shapes. Pure functions, no state.


## A Catmull-Rom curve through `pts` with `sub` points per segment (closed: back to the start).
static func spline(pts: Array, sub: int = 4, closed: bool = false) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := pts.size()
	var segs := n if closed else n - 1
	for i in segs:
		var p0: Vector2 = pts[(i - 1 + n) % n] if closed else pts[maxi(i - 1, 0)]
		var p1: Vector2 = pts[i]
		var p2: Vector2 = pts[(i + 1) % n]
		var p3: Vector2 = pts[(i + 2) % n] if closed else pts[mini(i + 2, n - 1)]
		for s in sub:
			var t := float(s) / float(sub)
			out.append(0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t * t + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t * t * t))
	if not closed:
		out.append(pts[n - 1])
	return out


## Mirrors a right-side list of (x, y) points (x >= 0) into a closed ring: down the right, back up the left.
static func ring(right: Array) -> Array:
	var out: Array = []
	for p in right:
		out.append(p)
	for i in range(right.size() - 1, -1, -1):
		var p: Vector2 = right[i]
		if absf(p.x) > 0.001:
			out.append(Vector2(-p.x, p.y))
	return out


## Scales unit points by (sx, sy) and moves them to `origin`.
static func map(pts: Variant, origin: Vector2, sx: float, sy: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in pts:
		out.append(origin + Vector2(p.x * sx, p.y * sy))
	return out


static func ellipse_pts(c: Vector2, rx: float, ry: float, n: int = 20) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in n:
		var a := TAU * float(i) / float(n)
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	return pts


## Fills a polygon only if it can be triangulated (tiny or degenerate shapes, like lips at 24 px, are skipped instead of logging an error).
static func fill(ci: CanvasItem, pts: PackedVector2Array, color: Color) -> void:
	if pts.size() >= 3 and not Geometry2D.triangulate_polygon(pts).is_empty():
		ci.draw_colored_polygon(pts, color)


static func poly_line(ci: CanvasItem, pts: PackedVector2Array, color: Color, width: float) -> void:
	if pts.size() >= 2:
		ci.draw_polyline(pts, color, maxf(1.0, width), true)


## A closed outline around a polygon.
static func outline(ci: CanvasItem, pts: PackedVector2Array, color: Color, width: float) -> void:
	if pts.size() < 3:
		return
	var closed := PackedVector2Array(pts)
	closed.append(pts[0])
	ci.draw_polyline(closed, color, maxf(0.8, width), true)


## The polygon of a tapered stroke along `pts`: width goes from w0 to w1 (brows, lashes, locs).
static func taper_poly(pts: PackedVector2Array, w0: float, w1: float) -> PackedVector2Array:
	var n := pts.size()
	if n < 2:
		return PackedVector2Array()
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	for i in n:
		var dir := (pts[mini(i + 1, n - 1)] - pts[maxi(i - 1, 0)]).normalized()
		var nrm := Vector2(-dir.y, dir.x)
		var w := lerpf(w0, w1, float(i) / float(n - 1)) * 0.5
		left.append(pts[i] + nrm * w)
		right.append(pts[i] - nrm * w)
	right.reverse()
	left.append_array(right)
	return left


static func taper(ci: CanvasItem, pts: PackedVector2Array, w0: float, w1: float, color: Color) -> void:
	fill(ci, taper_poly(pts, w0, w1), color)


static func moved(pts: PackedVector2Array, by: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in pts:
		out.append(p + by)
	return out


## The parts of `a` outside `b` (holes are dropped: they would be drawn as filled shapes).
static func minus(a: PackedVector2Array, b: PackedVector2Array) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	if a.size() < 3 or b.size() < 3:
		return out
	var wind := Geometry2D.is_polygon_clockwise(a)
	for poly in Geometry2D.clip_polygons(a, b):
		if Geometry2D.is_polygon_clockwise(poly) == wind:
			out.append(poly)
	return out


## The parts of `a` inside `b`.
static func within(a: PackedVector2Array, b: PackedVector2Array) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	if a.size() < 3 or b.size() < 3:
		return out
	for poly in Geometry2D.intersect_polygons(a, b):
		out.append(poly)
	return out

extends FcLiveTestCase
## The stylised illustrated figure (opt-in) draws in a real scene tree for many seeded players, every hair and beard style, every size and crop
## and old ages, through the same entry points the screens use, and switching it on or off at run time is safe.


class Probe extends Control:
	var visual: Dictionary = {}
	var mode := "bust"

	func _draw() -> void:
		match mode:
			"full":
				FcPlayerFigure.draw(self, Rect2(Vector2.ZERO, size), visual, true)
			"head":
				FcPlayerFigure.draw_headshot(self, Rect2(Vector2.ZERO, size), visual)
			"backdrop":
				FcPlayerFigureIllustrated.backdrop(self, Rect2(Vector2.ZERO, size), visual)
			_:
				FcPlayerFigure.draw(self, Rect2(Vector2.ZERO, size), visual)


func after_each() -> void:
	FcPlayerFigure.hd_enabled = true
	FcPlayerFigure.style = FcPlayerFigure.STYLE_HD
	super.after_each()


func _probe(v: Dictionary, mode: String, px: int) -> Probe:
	var p := Probe.new()
	p.visual = v
	p.mode = mode
	p.size = Vector2(px, px * (2.2 if mode == "full" else 1.0))
	host.add_child(p)
	return p


func test_the_illustrated_figure_draws_every_look_at_every_size() -> void:
	FcPlayerFigure.style = FcPlayerFigure.STYLE_ILLUSTRATED
	var probes: Array = []
	for i in 40:
		var v := FcPlayerVisual.resolve(FcPlayerPresentation.subject("illlive:%d" % i, "Live %d" % i, {"name": "T%d" % (i % 5), "abbreviation": "T%d" % (i % 5)}, i))
		v["age"] = 19 + i % 26
		for m in ["bust", "head", "full"]:
			for px in [24, 48, 96, 200]:
				probes.append(_probe(v, m, px))
	await frames(3)
	assert_eq(probes.size(), 40 * 3 * 4)


func test_every_hair_and_facial_hair_style_and_variant_draws() -> void:
	FcPlayerFigure.style = FcPlayerFigure.STYLE_ILLUSTRATED
	var options := FcPlayerVisual._options()
	var count := 0
	for hair in options["hair"]:
		for facial in options["facial_hair"]:
			for k in 3:   # enough keys to meet each hair variant
				var subject := FcPlayerPresentation.subject("illstyle:%s:%s:%d" % [hair, facial, k], "Style", {}, 10 + k)
				subject["appearance"] = {"skin": options["skin"][count % options["skin"].size()], "hair": hair, "face": options["face"][k % options["face"].size()], "facial_hair": facial}
				var v := FcPlayerVisual.resolve(subject)
				assert_eq(str(v["identity"]["hair"]), str(hair), "the stored look is used")
				_probe(v, "bust", 160)
				_probe(v, "head", 72)
				count += 1
	await frames(3)
	assert_true(count >= 8 * 4 * 3)


func test_the_backdrop_and_a_run_time_switch_are_safe() -> void:
	var v := FcPlayerVisual.resolve(FcPlayerPresentation.subject("illlive:switch", "Switch", {}, 9))
	var p := _probe(v, "bust", 120)
	_probe(v, "backdrop", 200)
	await frames(2)
	FcPlayerFigure.style = FcPlayerFigure.STYLE_ILLUSTRATED
	p.queue_redraw()
	await frames(2)
	FcPlayerFigure.style = FcPlayerFigure.STYLE_HD
	p.queue_redraw()
	await frames(2)
	assert_true(is_instance_valid(p))

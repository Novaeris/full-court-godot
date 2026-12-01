class_name FcClockRunner
extends ColorRect
## Runs a season clock on screen (D-080 C): a dim layer with the sim progress card (FcSimProgress) that steps the clock one or a few days
## per frame, so the date, the bar and the latest real results move while the league plays, and Stop ends the run at the next day boundary.
## It only shows what the clock reports; the clock (FcSeasonClock) decides everything.
##
## Speeds (the "speed" sim preference): "normal" one day per frame, "fast" several days per frame, "instant" the whole run in one go
## behind the loading card. Outside a scene tree (headless scripts and tests) the run is always done at once.
##
## Use FcClockRunner.run(parent, clock, target, param, prefs, on_done); on_done receives the clock's result.

const DAYS_PER_FRAME := {"normal": 1, "fast": 6}

## True while a run is on screen: a second press of an advance button is ignored instead of starting another run.
static var busy := false

var progress: FcSimProgress
var _clock: FcSeasonClock


func _init() -> void:
	color = FcUiTokens.SCRIM
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	name = "ClockRunner"
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	progress = FcSimProgress.new()
	progress.name = "SimProgress"
	center.add_child(progress)


## Runs `clock` to `target` and calls on_done(result) when it stops. Returns false (and does nothing) while another run is on screen.
static func run(parent: Node, clock: FcSeasonClock, target: String, param: Dictionary, prefs: Dictionary, on_done: Callable) -> bool:
	if busy:
		return false
	var speed := str(prefs.get("speed", clock.controller.state.sim_pref("speed")))
	if parent == null or not parent.is_inside_tree() or speed == "instant":
		if parent != null and parent.is_inside_tree():
			_run_instant(parent, clock, target, param, prefs, on_done)
		else:
			on_done.call(clock.advance_until(target, param, prefs))
		return true
	var runner := FcClockRunner.new()
	runner._clock = clock
	parent.add_child(runner)
	runner._go(target, param, prefs, int(DAYS_PER_FRAME.get(speed, 1)), on_done)
	return true


static func _run_instant(parent: Node, clock: FcSeasonClock, target: String, param: Dictionary, prefs: Dictionary, on_done: Callable) -> void:
	busy = true
	var overlay := FcLoadingOverlay.show_on(parent, "%s..." % str(FcSeasonClock.TARGET_LABELS.get(target, "Simulating")))
	await parent.get_tree().process_frame
	var result := clock.advance_until(target, param, prefs)
	busy = false
	if is_instance_valid(overlay):
		overlay.dismiss()
	on_done.call(result)


func _go(target: String, param: Dictionary, prefs: Dictionary, per_frame: int, on_done: Callable) -> void:
	busy = true
	var planned := _clock.planned_days(target, param)
	progress.start("%s  ·  from %s" % [str(FcSeasonClock.TARGET_LABELS.get(target, "Simulating")), _clock.controller.state.current_date.to_iso()], planned)
	progress.stop_requested.connect(_clock.cancel)
	var done := [0]   # an array: a lambda captures plain integers by value
	var previous_on_day := _clock.on_day
	_clock.on_day = func(summary: Dictionary) -> void:
		if previous_on_day.is_valid():
			previous_on_day.call(summary)
		done[0] += 1
		progress.advance(int(done[0]), str(summary["date"]), (summary.get("results", []) as Array).slice(0, 2))
	_clock.begin(target, param, prefs)
	await get_tree().process_frame   # the card is drawn before the first day
	var going := true
	while going:
		for i in per_frame:
			going = _clock.step()
			if not going:
				break
		if going:
			await get_tree().process_frame
	var result := _clock.finish()
	_clock.on_day = previous_on_day
	busy = false
	progress.finish(str(result.get("reason", "")))
	queue_free()
	on_done.call(result)

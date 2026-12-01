extends SceneTree
## The UI frame-time benchmark (D-079 U8, docs/validation/PERFORMANCE_THRESHOLDS.md): opens a real 1920 x 1080 window with vsync OFF,
## starts a 30-team Owner league 30 days in, then drives the UI the way a player does while recording every frame's time: it walks
## through all 13 Owner sections (each built on first open), advances a day (the whole dashboard is rebuilt), and goes to the main menu and
## back, with motion ON (fades, staggers, count-ups, hover). Prints one block of numbers; writes nothing.
##
## Run (a window opens):  godot_console --path . --script res://tools/ui_frame_benchmark.gd -- [rounds=3]
## Run it alone: other Godot processes distort frame times.

const ACTION_GAP_MS := 400

var _app: FcApp
var _times: Array[float] = []
var _last := 0
var _rounds := 3
var _step := 0
var _plan: Array = []
var _next_at := 0
var _spikes: Array = []
## Frame times right after an action (what the player feels as the response to a click) and the rest (idle, animations, background warm-up).
var _response: Array[float] = []
var _after_action := false


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("rounds="):
			_rounds = int(arg.get_slice("=", 1))
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	root.size = Vector2i(1920, 1080)
	DisplayServer.window_set_size(Vector2i(1920, 1080))
	_app = FcApp.new()
	_app.preferences = FcPreferences.new("user://ui_bench_prefs.cfg")
	_app.preferences.tutorial_done = true
	_app.preferences.show_splash = false
	_app.saves = FcSaveManager.new("user://ui_bench_saves")
	root.add_child(_app)
	_app.setup()
	FcMotion.reduced = false
	_app.on_create_league({"teams": 30, "conferences": 2, "divisions": 3, "free_agents": 40, "seed": "7", "name": "Bench"})
	_app.on_start_game(_app._pending_state.world.teams.ids()[0])
	_app.controller.advance_days(30)
	_app.show_dashboard()
	for r in _rounds:
		for i in FcApp.TAB_NAMES.size():
			_plan.append(["section", i])
		_plan.append(["advance", 1])
		_plan.append(["menu", 0])
		_plan.append(["dashboard", 0])
	_last = Time.get_ticks_usec()


func _process(_delta: float) -> bool:
	var now := Time.get_ticks_usec()
	var ms := (now - _last) / 1000.0
	_last = now
	if _step > 0:   # the first frames include the window opening
		if _after_action:
			_response.append(ms)
			if ms > 16.6:
				_spikes.append("%s %.1f ms" % [str(_plan[_step - 1]), ms])
		else:
			_times.append(ms)
	_after_action = false
	if Time.get_ticks_msec() < _next_at:
		return false
	if _step >= _plan.size():
		_report()
		return true
	var action: Array = _plan[_step]
	_step += 1
	_next_at = Time.get_ticks_msec() + ACTION_GAP_MS   # real time between actions (faster than a person), so animations and warm-up run
	_after_action = true
	match str(action[0]):
		"section":
			_app._tabs.open(int(action[1]), true)
		"advance":
			_app.on_advance(int(action[1]))
		"menu":
			_app.show_main_menu()
		"dashboard":
			_app.show_dashboard()
	return false


func _report() -> void:
	print("UI frame benchmark: %d actions, %d ms apart" % [_plan.size(), ACTION_GAP_MS])
	_summary("response frames (the frame that handles a click)", _response)
	_summary("other frames (idle, animation, background warm-up)", _times)
	for s in _spikes.slice(0, 16):
		print("  slow response after %s" % s)
	FcSafeFile.remove_tree("user://ui_bench_saves")


func _summary(title: String, times: Array[float]) -> void:
	var sorted := times.duplicate()
	sorted.sort()
	var n := sorted.size()
	var total := 0.0
	var over16 := 0
	var over33 := 0
	for t in sorted:
		total += t
		if t > 16.6:
			over16 += 1
		if t > 33.3:
			over33 += 1
	var pct := func(p: float) -> float: return sorted[clampi(int(n * p), 0, n - 1)]
	print("  %s: %d frames" % [title, n])
	print("    average %.2f ms, p50 %.2f, p95 %.2f, p99 %.2f, worst %.2f" % [total / maxi(1, n), pct.call(0.5), pct.call(0.95), pct.call(0.99), sorted[n - 1] if n > 0 else 0.0])
	print("    frames over 16.6 ms: %d, over 33.3 ms: %d" % [over16, over33])

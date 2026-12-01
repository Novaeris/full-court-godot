extends FcTestCase
## The one season clock (N1 of D-080): the same league whatever the grouping of days (per-day random forks), every game played exactly
## once through a whole season, stops on the morning of consequential events, the warning list for long runs, stopping before the user's
## game, step-by-step runs with Stop, blockers, saves that keep the date and continue identically, Career through the clock, and the Owner
## and Career screens wired to it.

const SAVE_DIR := "user://test_saves_season_clock"


func _game(seed_value: int = 61, mode: String = FcGameState.MODE_OWNER) -> FcGameController:
	var data := FcGenerationData.load_default()
	var cfg := FcGenerationConfig.load_default(data)
	cfg.team_count = 8
	cfg.conference_count = 2
	cfg.divisions_per_conference = 1
	cfg.roster_size = 13
	cfg.free_agent_count = 10
	cfg.assistant_coaches = 1
	cfg.scouts = 0
	return FcGameController.new_game(FcWorldGenerator.new(data, FcDefinitionSet.load_default(), cfg), seed_value, mode, 0)


func _results(g: FcGameController) -> Array:
	var out: Array = []
	for game in g.season().games:
		if game.played:
			out.append([game.id, game.home_score, game.away_score])
	return out


func after_each() -> void:
	FcSafeFile.remove_tree(SAVE_DIR)


func test_the_same_league_whatever_the_grouping_of_days() -> void:
	var a := _game()
	var b := _game()
	var clock_a := FcSeasonClock.new(a)
	for i in 30:
		clock_a.advance_until(FcSeasonClock.TARGET_DAY)
		a.state.rng.next_float()   # something else drawing from the shared stream between days must not change the league
	var target := b.state.current_date.add_days(30).to_iso()
	var r := FcSeasonClock.new(b).advance_until(FcSeasonClock.TARGET_DATE, {"iso": target}, FcSeasonClock.NO_PAUSES)
	assert_eq(int(r["days"]), 30)
	assert_eq(a.state.current_date.to_iso(), b.state.current_date.to_iso())
	assert_true(_results(a).size() > 20, "games were played")
	assert_eq(_results(a), _results(b), "one day at a time and 30 days at once give the same league")


func test_every_game_is_played_exactly_once_through_a_whole_season() -> void:
	var g := _game(62)
	var r := FcSeasonClock.new(g).advance_until(FcSeasonClock.TARGET_SEASON_END, {}, FcSeasonClock.NO_PAUSES)
	assert_eq(str(r["stop"]), FcSeasonClock.STOP_SEASON_OVER)
	assert_eq(g.phase(), FcGameController.PHASE_COMPLETE)
	var ids := {}
	for game in g.season().games:
		assert_true(game.played, "every scheduled game was played")
		assert_true(not ids.has(game.id), "game ids are unique")
		ids[game.id] = true
	assert_eq(FcSimIntegrity.check(g.state), [] as Array[String], "the integrity checker finds nothing")
	assert_true(not FcSeasonClock.new(g).can_advance(), "the clock does not move once the season is over")


func test_a_long_run_stops_the_morning_of_the_all_star_break_and_the_deadline() -> void:
	var g := _game(63)
	var s := g.season()
	var clock := FcSeasonClock.new(g)
	var only_events := {"pause_trade_offers": false, "pause_injuries": false}   # the event stops only (offers and injuries have their own pauses)
	var first := clock.advance_until(FcSeasonClock.TARGET_REGULAR_END, {}, only_events)
	assert_eq(str(first["stop"]), FcSeasonClock.STOP_EVENT, str(first["reason"]))
	assert_eq(g.state.current_date.to_iso(), s.date_of_day(FcLeagueCalendar.all_star_day(s)).to_iso(), "stopped before the All-Star day was played")
	var second := clock.advance_until(FcSeasonClock.TARGET_REGULAR_END, {}, only_events)
	assert_eq(str(second["stop"]), FcSeasonClock.STOP_EVENT)
	assert_eq(g.state.current_date.to_iso(), s.date_of_day(FcLeagueCalendar.deadline_day(s)).to_iso(), "stopped the morning of the deadline")
	assert_true(str(second["reason"]).contains("last day to make trades"))
	var third := clock.advance_until(FcSeasonClock.TARGET_REGULAR_END, {}, only_events)
	assert_eq(str(third["stop"]), FcSeasonClock.STOP_TARGET)
	assert_eq(g.phase(), FcGameController.PHASE_PLAYOFFS)


func test_a_screen_is_told_which_events_a_run_would_pass() -> void:
	var g := _game(64)
	var clock := FcSeasonClock.new(g)
	var off := {"pause_deadline": false, "pause_all_star": false}
	var kinds := clock.passes_events(FcSeasonClock.TARGET_REGULAR_END, {}, off).map(func(e: Dictionary) -> String: return e["kind"])
	assert_true(kinds.has(FcLeagueCalendar.DEADLINE) and kinds.has(FcLeagueCalendar.ALL_STAR), str(kinds))
	assert_true(not kinds.has(FcLeagueCalendar.PLAYOFFS), "the regular-season run does not go into the playoffs")
	var defaults := clock.passes_events(FcSeasonClock.TARGET_REGULAR_END).map(func(e: Dictionary) -> String: return e["kind"])
	assert_true(not defaults.has(FcLeagueCalendar.DEADLINE), "the run stops for the deadline on its own, so it is not passed")
	assert_eq(clock.passes_events(FcSeasonClock.TARGET_DAY), [], "one day passes nothing silently")
	assert_eq(clock.passes_events(FcSeasonClock.TARGET_WEEK), [], "the first week has no consequential event")
	var season_kinds := clock.passes_events(FcSeasonClock.TARGET_SEASON_END, {}, off).map(func(e: Dictionary) -> String: return e["kind"])
	assert_true(season_kinds.has(FcLeagueCalendar.PLAYOFFS))


func test_next_game_stops_the_morning_of_the_users_game() -> void:
	var g := _game(65)
	var clock := FcSeasonClock.new(g)
	clock.advance_until(FcSeasonClock.TARGET_DAY)   # leave opening day behind
	var next := g.next_user_game()
	var r := clock.advance_until(FcSeasonClock.TARGET_NEXT_GAME)
	if g.season().next_day == next.day:
		assert_eq(str(r["stop"]), FcSeasonClock.STOP_USER_GAME)
		assert_eq(int(r["pause_game_id"]), next.id)
		assert_true(not next.played, "the run stops before the game, so the owner can watch or simulate it")
	else:
		assert_true(next.played, "the run started on game day, so it played the game")
	var again := clock.advance_until(FcSeasonClock.TARGET_DAY)
	assert_eq(int(again["days"]), 1)


func test_a_stepped_run_can_be_stopped_between_days() -> void:
	var g := _game(66)
	var clock := FcSeasonClock.new(g)
	var seen: Array = []
	clock.on_day = func(summary: Dictionary) -> void: seen.append(summary["date"])
	clock.begin(FcSeasonClock.TARGET_MONTH, {}, FcSeasonClock.NO_PAUSES)
	assert_true(clock.running())
	assert_true(clock.step())
	assert_true(clock.step())
	clock.cancel()
	assert_true(not clock.step(), "Stop ends the run at the next day boundary")
	var r := clock.finish()
	assert_eq(str(r["stop"]), FcSeasonClock.STOP_CANCELLED)
	assert_eq(int(r["days"]), 2)
	assert_eq(seen.size(), 2)
	assert_true(not clock.running())


func test_a_blocker_stops_the_run_before_the_next_day() -> void:
	var g := _game(67)
	var clock := FcSeasonClock.new(g)
	var days := [0]
	clock.on_day = func(_s: Dictionary) -> void: days[0] += 1
	clock.blocker = func() -> String: return "A decision is waiting." if days[0] >= 3 else ""
	var r := clock.advance_until(FcSeasonClock.TARGET_MONTH, {}, FcSeasonClock.NO_PAUSES)
	assert_eq(str(r["stop"]), FcSeasonClock.STOP_BLOCKED)
	assert_eq(int(r["days"]), 3)
	assert_eq(str(r["reason"]), "A decision is waiting.")


func test_autosave_runs_between_days_and_a_loaded_save_continues_identically() -> void:
	var a := _game(68)
	var b := _game(68)
	var manager := FcSaveManager.new(SAVE_DIR)
	var clock := FcSeasonClock.new(a)
	var saves := [0]
	clock.autosave = func() -> void:
		saves[0] += 1
		assert_true(a.autosave(manager).is_ok())
	clock.advance_until(FcSeasonClock.TARGET_DATE, {"iso": a.state.current_date.add_days(15).to_iso()}, FcSeasonClock.NO_PAUSES.merged({"autosave_days": 7}))
	assert_eq(saves[0], 3, "saved after days 7 and 14, and when the run stopped")
	var loaded := manager.load_slot(FcSaveManager.AUTOSAVE_SLOT, FcDefinitionSet.load_default())
	assert_true(loaded.is_ok(), loaded.message)
	var c := FcGameController.resume(loaded.state)
	assert_eq(c.state.current_date.to_iso(), a.state.current_date.to_iso(), "the save keeps the date")
	FcSeasonClock.new(c).advance_until(FcSeasonClock.TARGET_DATE, {"iso": c.state.current_date.add_days(20).to_iso()}, FcSeasonClock.NO_PAUSES)
	FcSeasonClock.new(b).advance_until(FcSeasonClock.TARGET_DATE, {"iso": b.state.current_date.add_days(35).to_iso()}, FcSeasonClock.NO_PAUSES)
	assert_eq(_results(c), _results(b), "saving and loading in the middle changes nothing")


func test_sim_preferences_accept_only_known_keys_and_types() -> void:
	var g := _game(69)
	assert_true(not bool(g.state.sim_pref("pause_user_games")), "off by default: a week means a week")
	assert_true(g.state.set_sim_pref("pause_user_games", true))
	assert_true(bool(g.state.sim_pref("pause_user_games")))
	assert_true(not g.state.set_sim_pref("pause_user_games", 3), "wrong type")
	assert_true(not g.state.set_sim_pref("no_such_pref", true), "unknown key")
	assert_true(not g.state.set_sim_pref("speed", "warp"), "unknown speed")
	assert_true(g.state.set_sim_pref("speed", "fast"))
	var r := FcSeasonClock.new(g).advance_until(FcSeasonClock.TARGET_WEEK)
	assert_true(int(r["days"]) <= 7)


func test_career_moves_through_the_clock_and_its_blockers() -> void:
	var defs := FcDefinitionSet.load_default()
	var spec := FcPlayerBuild.default_spec("two_way_wing", 3, defs)
	spec["first_name"] = "Ada"
	spec["last_name"] = "Clock"
	var c: FcCareerController = FcCareerController.new_career(spec, 71)["controller"]
	assert_eq(c.blocker_reason(), "Join a team first.")
	assert_true(not c.advance_clock(FcSeasonClock.TARGET_DAY)["ok"])
	assert_true(c.join_team(c.state.world.teams.ids()[1])["ok"])
	if c.pending_event().is_empty():
		c.profile().pending_event = "test"
	assert_true(c.blocker_reason() != "", "a decision blocks the clock")
	assert_true(not c.advance_clock(FcSeasonClock.TARGET_WEEK)["ok"])
	c.profile().pending_event = ""
	var before := c.state.current_date.to_iso()
	var r := c.advance_clock(FcSeasonClock.TARGET_DATE, {"iso": c.state.current_date.add_days(10).to_iso()}, FcSeasonClock.NO_PAUSES)
	assert_true(r["ok"], str(r.get("reason", "")))
	assert_true(c.state.current_date.to_iso() > before)
	assert_eq(int(r["clock"]["days"]), 10)


func test_the_owner_screens_advance_through_the_clock() -> void:
	var app := FcApp.new()
	app.preferences = FcPreferences.new("user://test_preferences_season_clock.cfg")
	app.preferences.tutorial_done = true
	app.saves = FcSaveManager.new(SAVE_DIR)
	Engine.get_main_loop().root.add_child(app)
	app.setup()
	assert_true(app.on_create_league({"teams": 8, "conferences": 2, "divisions": 1, "free_agents": 10, "seed": "12", "name": "Clock League"}))
	app.on_start_game(app._pending_state.world.teams.ids()[1])
	var before := app.controller.state.current_date
	app.run_owner_clock(FcSeasonClock.TARGET_DAY)
	assert_eq(app.controller.state.current_date.to_iso(), before.add_days(1).to_iso(), "Next Day is one day of the clock")
	app.on_advance(5)
	assert_eq(app.controller.state.current_date.to_iso(), before.add_days(6).to_iso(), "the scripted advance covers exactly the days asked")
	var bar := app.find_child("AdvanceBar", true, false)
	assert_true(bar != null)
	var labels: Array = []
	for b in bar.find_children("*", "Button", true, false):
		labels.append((b as Button).text)
	for label in ["Next Day", "Next Week", "Next Month", "Next Event", "To End of Regular Season", "Sim Settings"]:
		assert_true(labels.has(label), "%s in %s" % [label, str(labels)])
	app.open_sim_settings()
	var dialog := app.find_child("SimSettings", true, false)
	assert_true(dialog != null, "the Sim Settings dialog opens")
	assert_true(dialog.find_child("Pref_pause_deadline", true, false) != null)
	dialog.free()
	app.show_calendar({"iso": app.controller.state.current_date.add_days(4).to_iso()})
	var sim := app.find_child("SimToDate", true, false) as Button
	assert_true(sim != null, "a future date offers Sim to this date")
	var target := app.controller.state.current_date.add_days(4).to_iso()
	sim.pressed.emit()
	assert_eq(app.controller.state.current_date.to_iso(), target, "the calendar ran the clock to the morning of that date")
	app.show_calendar({"iso": app.controller.state.current_date.add_days(-2).to_iso()})
	assert_true(app.find_child("SimToDate", true, false) == null, "a past date offers no sim")
	Engine.get_main_loop().root.remove_child(app)
	app.free()
	DirAccess.remove_absolute("user://test_preferences_season_clock.cfg")

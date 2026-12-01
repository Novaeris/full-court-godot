extends FcTestCase
## The season lifecycle (N4 of D-080): the All-Star game (played once, an exhibition that changes no standings, statistics or injuries,
## saved and kept through archiving), the draft lottery as dated news, offseason events in the order they happen with the game's date
## following them, and two whole seasons through the clock with the integrity check after every day and a save and reload at every phase.

const SAVE_DIR := "user://test_saves_lifecycle"


func _game(seed_value: int = 101) -> FcGameController:
	var data := FcGenerationData.load_default()
	var cfg := FcGenerationConfig.load_default(data)
	cfg.team_count = 8
	cfg.conference_count = 2
	cfg.divisions_per_conference = 1
	cfg.roster_size = 13
	cfg.free_agent_count = 12
	cfg.assistant_coaches = 1
	cfg.scouts = 0
	return FcGameController.new_game(FcWorldGenerator.new(data, FcDefinitionSet.load_default(), cfg), seed_value, FcGameState.MODE_OWNER, 0)


func after_each() -> void:
	FcSafeFile.remove_tree(SAVE_DIR)


func test_the_all_star_game_is_played_once_on_its_day_from_each_conference() -> void:
	var g := _game()
	var s := g.season()
	var day := FcLeagueCalendar.all_star_day(s)
	var clock := FcSeasonClock.new(g)
	clock.advance_until(FcSeasonClock.TARGET_DATE, {"iso": s.date_of_day(day).to_iso()}, FcSeasonClock.NO_PAUSES)
	assert_eq(s.all_star, {}, "not before its day")
	clock.advance_until(FcSeasonClock.TARGET_DAY, {}, FcSeasonClock.NO_PAUSES)
	var a := s.all_star
	assert_true(not a.is_empty(), "played on the All-Star day")
	assert_eq(int(a["day"]), day)
	assert_true(int(a["scores"][0]) != int(a["scores"][1]), "a game has a winner")
	var league: FcLeague = g.state.world.leagues.get_by_id(g.league_id)
	for side in 2:
		var roster: Array = a["rosters"][side]
		assert_true(roster.size() >= 8 and roster.size() <= FcAllStar.ROSTER_SIZE, "side %d has %d players" % [side, roster.size()])
		for pid in roster:
			assert_eq(league.conference_of_team(g.state.world.team_of_player(int(pid)).id), league.conferences[side], "players come from their own conference")
	var winners: Array = a["rosters"][0 if int(a["scores"][0]) > int(a["scores"][1]) else 1]
	assert_true(winners.has(int(a["mvp"])), "the MVP played for the winners")
	assert_true(g.state.world.news.any(func(n: Dictionary) -> bool: return str(n["text"]).contains("All-Star MVP")))
	var again := a.duplicate(true)
	clock.advance_until(FcSeasonClock.TARGET_WEEK, {}, FcSeasonClock.NO_PAUSES)
	assert_eq(s.all_star, again, "played once only")
	assert_eq(FcSimIntegrity.check(g.state), [] as Array[String])


func test_the_all_star_game_changes_no_standings_statistics_or_injuries() -> void:
	var g := _game(102)
	var s := g.season()
	FcSeasonClock.new(g).advance_until(FcSeasonClock.TARGET_DATE, {"iso": s.date_of_day(FcLeagueCalendar.all_star_day(s)).to_iso()}, FcSeasonClock.NO_PAUSES)
	var stats := s.stats.to_dict()
	var games := s.games.map(func(x: FcScheduledGame) -> Dictionary: return x.to_dict())
	var out := {}
	for p in g.state.world.players.all():
		out[p.id] = p.games_out
	var careers := g.state.world.careers.duplicate(true)
	var summary := FcAllStar.play(g.state.world, s, FcLeagueCalendar.all_star_day(s), FcRng.new(3))
	assert_true(not summary.is_empty())
	assert_eq(s.stats.to_dict(), stats, "season statistics unchanged")
	assert_eq(s.games.map(func(x: FcScheduledGame) -> Dictionary: return x.to_dict()), games, "schedule and results unchanged")
	assert_eq(g.state.world.careers, careers, "careers unchanged")
	for p in g.state.world.players.all():
		assert_eq(p.games_out, int(out[p.id]), "nobody is hurt by an exhibition")


func test_the_all_star_summary_is_saved_and_kept_when_the_season_is_archived() -> void:
	var g := _game(103)
	var s := g.season()
	FcSeasonClock.new(g).advance_until(FcSeasonClock.TARGET_DATE, {"iso": s.date_of_day(FcLeagueCalendar.all_star_day(s) + 1).to_iso()}, FcSeasonClock.NO_PAUSES)
	assert_true(not s.all_star.is_empty())
	var round_trip := FcSeason.from_dict(JSON.parse_string(JSON.stringify(s.to_dict())))
	assert_eq(round_trip.all_star, s.all_star, "whole numbers survive JSON")
	assert_eq(typeof(round_trip.all_star["mvp"]), TYPE_INT)
	var old := s.to_dict()
	old.erase("all_star")
	assert_eq(FcSeason.from_dict(old).all_star, {}, "a save from before loads with no All-Star game")
	FcSeasonClock.new(g).advance_until(FcSeasonClock.TARGET_SEASON_END, {}, FcSeasonClock.NO_PAUSES)
	var kept := s.all_star.duplicate(true)
	s.archive()
	assert_eq(s.all_star, kept, "archiving keeps the All-Star game")


func test_the_offseason_happens_in_calendar_order_and_the_date_follows_it() -> void:
	var g := _game(104)
	FcSeasonClock.new(g).advance_until(FcSeasonClock.TARGET_SEASON_END, {}, FcSeasonClock.NO_PAUSES)
	var s := g.season()
	var last := FcLeagueCalendar.last_game_day(s)
	var days := FcLeagueCalendar.offseason_days(s)
	var order := [FcLeagueCalendar.MEETING, FcLeagueCalendar.LOTTERY, FcLeagueCalendar.DRAFT, FcLeagueCalendar.FREE_AGENCY]
	var previous := last
	for kind in order:
		assert_true(int(days[kind]) > previous, "%s after what comes before it" % kind)
		previous = int(days[kind])
	var kinds := FcLeagueCalendar.events(s).map(func(e: Dictionary) -> String: return e["kind"])
	assert_true(kinds.find(FcLeagueCalendar.MEETING) < kinds.find(FcLeagueCalendar.LOTTERY) and kinds.find(FcLeagueCalendar.DRAFT) < kinds.find(FcLeagueCalendar.FREE_AGENCY))
	var dates: Array = [g.state.current_date.to_iso()]
	if g.open_meeting():
		dates.append(g.state.current_date.to_iso())
		assert_eq(g.state.current_date.to_iso(), FcLeagueCalendar.offseason_date(s, FcLeagueCalendar.MEETING).to_iso(), "the meeting's date")
		g.close_meeting()
	g.begin_offseason()
	if g.phase() == FcGameController.PHASE_DRAFT:
		assert_eq(g.state.current_date.to_iso(), FcLeagueCalendar.offseason_date(s, FcLeagueCalendar.DRAFT).to_iso(), "draft day")
		dates.append(g.state.current_date.to_iso())
		g.draft_auto_rest()
	if g.phase() == FcGameController.PHASE_OFFSEASON:
		assert_eq(g.state.current_date.to_iso(), FcLeagueCalendar.offseason_date(s, FcLeagueCalendar.FREE_AGENCY).to_iso(), "free agency")
		dates.append(g.state.current_date.to_iso())
	var lottery := g.state.world.news.filter(func(n: Dictionary) -> bool: return str(n["text"]).begins_with("Draft lottery:"))
	assert_eq(lottery.size(), 1, "the lottery is announced once")
	assert_eq(str(lottery[0]["date"]), FcLeagueCalendar.offseason_date(s, FcLeagueCalendar.LOTTERY).to_iso())
	assert_true(str(lottery[0]["text"]).contains(g.state.world.team_display_name(int(g.state.draft_state.get("order", [0])[0])) if not g.state.draft_state.is_empty() else "Draft lottery"))
	g.start_next_season()
	dates.append(g.state.current_date.to_iso())
	for i in range(1, dates.size()):
		assert_true(str(dates[i]) >= str(dates[i - 1]), "the date never goes back: %s" % str(dates))


func test_two_seasons_through_the_clock_stay_consistent_every_day_and_survive_saves_at_every_phase() -> void:
	var g := _game(105)
	var manager := FcSaveManager.new(SAVE_DIR)
	var problems: Array = []
	var dates: Array = []
	for season_index in 2:
		var clock := FcSeasonClock.new(g)
		clock.on_day = func(summary: Dictionary) -> void:
			dates.append(str(summary["date"]))
			var found := FcSimIntegrity.check(g.state)
			if not found.is_empty():
				problems.append("%s: %s" % [summary["date"], found])
		for target in [FcSeasonClock.TARGET_REGULAR_END, FcSeasonClock.TARGET_SEASON_END]:
			clock.advance_until(target, {}, FcSeasonClock.NO_PAUSES)
			assert_true(g.autosave(manager).is_ok(), "saved at %s" % g.phase())
			var loaded := manager.load_slot(FcSaveManager.AUTOSAVE_SLOT, FcDefinitionSet.load_default())
			assert_true(loaded.is_ok(), loaded.message)
			var copy := FcGameController.resume(loaded.state)
			assert_eq(copy.phase(), g.phase())
			assert_eq(copy.state.current_date.to_iso(), g.state.current_date.to_iso(), "the save keeps the date at %s" % g.phase())
			assert_eq(FcSimIntegrity.check(copy.state), [] as Array[String], "a loaded save is consistent at %s" % g.phase())
		assert_eq(g.phase(), FcGameController.PHASE_COMPLETE)
		assert_true(not g.season().all_star.is_empty(), "season %d had its All-Star game" % season_index)
		g.start_next_season()
	assert_eq(problems, [], "the integrity check passed after every day")
	for i in range(1, dates.size()):
		assert_true(str(dates[i]) > str(dates[i - 1]), "every processed day has a later date than the one before")

extends FcTestCase
## The season calendar (M6 of D-077): the dated events (FcLeagueCalendar) for leagues of different sizes, the playoff-date fix, the calendar
## cells and day details against the real schedule (right dates, right home team, no result on a future date), and the screen's navigation.

const SAVE_DIR := "user://test_saves_calendar"


func _game(teams: int = 8, seed_value: int = 41) -> FcGameController:
	var data := FcGenerationData.load_default()
	var cfg := FcGenerationConfig.load_default(data)
	cfg.team_count = teams
	cfg.conference_count = 2
	cfg.divisions_per_conference = 1 if teams <= 8 else 2
	cfg.roster_size = 13
	cfg.free_agent_count = 10
	cfg.assistant_coaches = 1
	cfg.scouts = 0
	return FcGameController.new_game(FcWorldGenerator.new(data, FcDefinitionSet.load_default(), cfg), seed_value, FcGameState.MODE_OWNER, 0)


func test_events_are_dated_from_the_schedule_for_any_league_size() -> void:
	for teams in [8, 12, 20]:
		var g := _game(teams)
		var s := g.season()
		var events := FcLeagueCalendar.events(s)
		var kinds := events.map(func(e: Dictionary) -> String: return e["kind"])
		for k in [FcLeagueCalendar.CAMP, FcLeagueCalendar.OPENING, FcLeagueCalendar.ALL_STAR, FcLeagueCalendar.DEADLINE, FcLeagueCalendar.REGULAR_END, FcLeagueCalendar.PLAYOFFS]:
			assert_true(kinds.has(k), "%d teams: %s" % [teams, k])
		assert_true(not kinds.has(FcLeagueCalendar.DRAFT) and not kinds.has(FcLeagueCalendar.FINALS), "unknown dates are not guessed")
		for i in range(1, events.size()):
			assert_true(int(events[i]["day"]) >= int(events[i - 1]["day"]), "in date order")
		var deadline := FcLeagueCalendar.deadline_day(s)
		assert_true(deadline > FcLeagueCalendar.all_star_day(s) and deadline < s.total_days(), "%d teams: deadline after All-Star, inside the season" % teams)
		assert_eq(FcLeagueCalendar.events_on(s, s.start_date.to_iso())[0]["kind"], FcLeagueCalendar.OPENING)


func test_playoff_days_follow_each_other_and_the_offseason_appears_once_known() -> void:
	var g := _game()
	g.sim_playoffs()
	var s := g.season()
	var playoff_days := {}
	for game in s.games:
		if game.series > 0:
			playoff_days[game.day] = true
	var days := playoff_days.keys()
	days.sort()
	assert_eq(int(days[0]), s.total_days() + FcSeasonEngine.PLAYOFF_GAP_DAYS, "the playoffs start after the gap")
	assert_eq(int(days[-1]) - int(days[0]) + 1, days.size(), "one playoff day after another, no drift (regression: dates jumped a week per day)")
	assert_eq(s.total_days(), FcScheduleBuilder.length_in_days(s.games.filter(func(x: FcScheduledGame) -> bool: return x.series == 0)), "total_days counts the regular season only")
	var kinds := FcLeagueCalendar.events(s).map(func(e: Dictionary) -> String: return e["kind"])
	for k in [FcLeagueCalendar.FINALS, FcLeagueCalendar.SEASON_END, FcLeagueCalendar.LOTTERY, FcLeagueCalendar.DRAFT, FcLeagueCalendar.FREE_AGENCY]:
		assert_true(kinds.has(k), "known once the season is over: " + k)
	assert_eq(g.state.current_date.to_iso(), s.date_of_day(FcLeagueCalendar.last_game_day(s) + 1).to_iso(), "the date is the day after the last game")


func test_cells_match_the_schedule_and_never_show_a_future_result() -> void:
	var g := _game()
	g.advance_days(10)
	var s := g.season()
	var user := g.state.user_team_id
	var dates: Array = []
	for d in 30:
		dates.append(s.date_of_day(d).to_iso())
	var cells := FcCalendarData.cells(g, dates, user, "team")
	var league_cells := FcCalendarData.cells(g, dates, user, "league")
	for d in 30:
		var iso := s.date_of_day(d).to_iso()
		var mine: Array = s.games_on_day(d).filter(func(x: FcScheduledGame) -> bool: return x.involves(user))
		var cell: Dictionary = cells[iso]
		assert_eq(cell.has("user"), not mine.is_empty(), "the user's game is on its own date (%s)" % iso)
		if not mine.is_empty():
			var game: FcScheduledGame = mine[0]
			assert_eq(bool(cell["user"]["home"]), game.home_id == user, "home and away as scheduled")
			assert_eq(int(cell["user"]["game_id"]), game.id)
			assert_eq(str(cell["user"]["result"]) != "", game.played, "a result only once played")
			if d >= s.next_day:
				assert_eq(str(cell["user"]["result"]), "", "no result on a future date")
		assert_eq(int(league_cells[iso]["games"]), s.games_on_day(d).size(), "the league view counts every game")


func test_day_detail_lists_the_days_games_injuries_and_transactions() -> void:
	var g := _game()
	g.advance_days(5)
	var s := g.season()
	var past := FcCalendarData.day_detail(g, s.date_of_day(2).to_iso(), g.state.user_team_id, "league")
	assert_true(past["past"])
	assert_eq(past["games"].size(), s.games_on_day(2).size())
	for game in past["games"]:
		assert_true(game["final"])
	var future := FcCalendarData.day_detail(g, s.date_of_day(s.next_day + 3).to_iso(), g.state.user_team_id, "league")
	assert_true(not future["past"])
	for game in future["games"]:
		assert_true(not game["final"], "future games are upcoming, never final")
	var market := g.free_agent_market(10)
	market.sort_custom(func(a, b) -> bool: return int(a["ask"]) < int(b["ask"]))
	assert_true(g.sign_free_agent(market[0]["player"].id, int(market[0]["ask"]), int(market[0]["years"]))["signed"])
	var today := FcCalendarData.day_detail(g, g.state.current_date.to_iso(), g.state.user_team_id, "team")
	assert_eq(today["transactions"].size(), 1, "today's signing is on today")


func test_the_calendar_screen_navigates_and_opens_games() -> void:
	var app := FcApp.new()
	app.preferences = FcPreferences.new("user://test_preferences_calendar.cfg")
	app.preferences.tutorial_done = true
	app.saves = FcSaveManager.new(SAVE_DIR)
	Engine.get_main_loop().root.add_child(app)
	app.setup()
	assert_true(app.on_create_league({"teams": 8, "conferences": 2, "divisions": 1, "free_agents": 10, "seed": "3", "name": "Calendar League"}))
	app.on_start_game(app._pending_state.world.teams.ids()[0])
	app.on_advance(8)
	var calendar_button: Button = null
	for b in app.find_children("*", "Button", true, false):
		if (b as Button).text == "Calendar":
			calendar_button = b
	calendar_button.pressed.emit()
	assert_eq(app.navigator.current_id, "calendar")
	var screen := app.find_child("CalendarScreen", true, false)
	var grid := screen.find_child("MonthGrid", true, false) as FcCalendarGrid
	assert_true(grid != null, "the month view")
	assert_eq(grid.selected_iso, app.controller.state.current_date.to_iso(), "today is selected")
	var s := app.controller.season()
	grid.select(s.date_of_day(2).to_iso())
	assert_eq(app.navigator.top_args()["iso"], s.date_of_day(2).to_iso(), "selecting a date rebuilds on it")
	screen = app.find_child("CalendarScreen", true, false)
	var strip := screen.find_child("DayScoreboard", true, false) as FcScoreboardStrip
	assert_eq(strip.box_count(), s.games_on_day(2).filter(func(x: FcScheduledGame) -> bool: return x.involves(app.controller.state.user_team_id)).size(), "the team scope shows the team's game")
	(screen.find_child("CalendarScope", true, false) as FcChoiceGroup).selected.emit("league")
	screen = app.find_child("CalendarScreen", true, false)
	strip = screen.find_child("DayScoreboard", true, false) as FcScoreboardStrip
	assert_eq(strip.box_count(), s.games_on_day(2).size(), "the league scope shows every game")
	(screen.find_child("CalendarView", true, false) as FcChoiceGroup).selected.emit("week")
	assert_true(app.find_child("WeekView", true, false) != null, "the week view")
	assert_eq(app.navigator.stack_ids(), ["dashboard", "calendar"], "changing the calendar never stacks copies")
	strip = app.find_child("DayScoreboard", true, false) as FcScoreboardStrip
	strip.game_selected.emit(int(strip.games[0]["id"]))
	assert_true(app.navigator.current_id.begins_with("game:"), "a game opens its Game Center")
	app.go_back()
	assert_eq(app.navigator.current_id, "calendar", "and Back returns to the calendar where it was")
	assert_eq(str(app.navigator.top_args()["view"]), "week")
	FcSafeFile.remove_tree(SAVE_DIR)
	DirAccess.remove_absolute("user://test_preferences_calendar.cfg")
	Engine.get_main_loop().root.remove_child(app)
	app.free()

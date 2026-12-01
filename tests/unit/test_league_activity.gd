extends FcTestCase
## The living league (N2 of D-080): AI clubs trade during the season inside the window only and never with the owner's club, sign injury
## cover and release players with rosters always legal, the same seed gives the same moves, the trade deadline closes the owner's market,
## Player of the Week from stored result lines, streak and career-milestone news, and the expanded season awards.

var _shared: FcGameController = null


func _game(seed_value: int = 81, teams: int = 12, mode: String = FcGameState.MODE_OWNER) -> FcGameController:
	var data := FcGenerationData.load_default()
	var cfg := FcGenerationConfig.load_default(data)
	cfg.team_count = teams
	cfg.conference_count = 2
	cfg.divisions_per_conference = 2
	cfg.roster_size = 14
	cfg.free_agent_count = 20
	cfg.assistant_coaches = 1
	cfg.scouts = 0
	return FcGameController.new_game(FcWorldGenerator.new(data, FcDefinitionSet.load_default(), cfg), seed_value, mode, 0)


## One 12-team regular season (default generator settings, seed 81: deals are rare in a small league, and this seed makes two) played
## through the clock, shared by the tests that only read it.
func _played() -> FcGameController:
	if _shared == null:
		var data := FcGenerationData.load_default()
		var cfg := FcGenerationConfig.load_default(data)
		cfg.team_count = 12
		_shared = FcGameController.new_game(FcWorldGenerator.new(data, FcDefinitionSet.load_default(), cfg), 81, FcGameState.MODE_OWNER, 0)
		FcSeasonClock.new(_shared).advance_until(FcSeasonClock.TARGET_REGULAR_END, {}, FcSeasonClock.NO_PAUSES)
	return _shared


func _season_txns(g: FcGameController, kind: String) -> Array:
	var start := g.season().start_date.to_iso()
	return g.state.world.transactions.filter(func(t: Dictionary) -> bool: return str(t["kind"]) == kind and str(t["date"]) >= start)


func test_ai_clubs_trade_during_the_season_only_inside_the_window_and_never_with_the_owner() -> void:
	var g := _played()
	var s := g.season()
	var window := FcLeagueActivity.trade_window(s)
	var first := s.date_of_day(window.x).to_iso()
	var deadline := s.date_of_day(window.y).to_iso()
	var trades := _season_txns(g, "trade")
	assert_true(trades.size() >= 1, "AI clubs made at least one in-season trade")
	var per_team := {}
	for t in trades:
		assert_true(str(t["date"]) >= first and str(t["date"]) <= deadline, "trade on %s inside %s..%s" % [t["date"], first, deadline])
		assert_true(int(t["team"]) != g.state.user_team_id and int(t["other"]) != g.state.user_team_id, "the owner's club is never traded by the AI")
		for tid in [int(t["team"]), int(t["other"])]:
			per_team[tid] = int(per_team.get(tid, 0)) + 1
	for tid in per_team:
		assert_true(int(per_team[tid]) <= int(FcLeagueActivity.config()["max_in_season_trades_per_team"]), "a club trades at most the allowed number of times")


func test_rosters_stay_legal_and_the_league_stays_consistent() -> void:
	var g := _played()
	var rules := g.state.world.rules_of_league(g.league_id)
	var seen := {}
	for t in g.state.world.teams.all():
		assert_true(t.roster.size() <= rules.roster_max, "%s has %d players" % [t.identity.abbreviation, t.roster.size()])
		assert_true(t.roster.size() >= rules.roster_min - 1, "%s has %d players" % [t.identity.abbreviation, t.roster.size()])
		for pid in t.roster.player_ids:
			assert_true(not seen.has(pid), "a player is on one roster only")
			seen[pid] = true
			var c := g.state.world.active_contract_of(pid)
			assert_true(c != null and c.team_id == t.id, "every rostered player has an active contract with his club")
	assert_eq(FcSimIntegrity.check(g.state), [] as Array[String])
	for r in _season_txns(g, "release"):
		var pid := int(r["players"][0])
		assert_true(g.state.world.team_of_player(pid) == null or g.state.world.team_of_player(pid).id != int(r["team"]), "a released player left his club")


func test_the_same_seed_gives_the_same_moves() -> void:
	var a := _game(83)
	var b := _game(83)
	var target := a.state.current_date.add_days(50).to_iso()
	var clock_a := FcSeasonClock.new(a)
	for i in 50:
		clock_a.advance_until(FcSeasonClock.TARGET_DAY, {}, FcSeasonClock.NO_PAUSES)
	FcSeasonClock.new(b).advance_until(FcSeasonClock.TARGET_DATE, {"iso": target}, FcSeasonClock.NO_PAUSES)
	var strip := func(list: Array) -> Array: return list.map(func(t: Dictionary) -> String: return "%s|%s|%s" % [t["date"], t["kind"], t["text"]])
	assert_eq(strip.call(a.state.world.transactions), strip.call(b.state.world.transactions), "one day at a time and 50 days at once make the same moves")


func test_injuries_bring_a_signing_and_a_full_roster_releases_first() -> void:
	var g := _game(84)
	var w := g.state.world
	var team: FcTeam = w.teams.get_by_id(w.teams.ids()[3])
	assert_true(team.id != g.state.user_team_id)
	var rules := w.rules_of_league(g.league_id)
	var market := FcPlayerMarket.new(FcPlayerRatings.load_default())
	while team.roster.size() < rules.roster_max:   # fill the roster so the club must release someone first
		var fa: FcPlayer = FcLeagueActivity.new(w, g.league_id)._free_agents(g.state.current_season)[0]
		w.contracts.add(FcPlayerMarket.make_contract(w.ids.next_id(FcWorld.KIND_CONTRACT), fa.id, team.id, g.state.current_season, 1, rules.cap.min_player_salary, rules.cap, g.state.current_date))
		team.roster.add(fa.id)
	for i in 6:
		(w.players.get_by_id(team.roster.player_ids[i]) as FcPlayer).games_out = 30
	var activity := FcLeagueActivity.new(w, g.league_id)
	activity.human_team_ids = [g.state.user_team_id] as Array[int]
	var moves := activity.run_day(g.season(), 0, g.state.current_date, FcRng.new(5))
	assert_true(int(moves["signings"]) >= 1 and int(moves["releases"]) >= 1, str(moves))
	assert_true((moves["changed_teams"] as Array).has(team.id))
	assert_eq(team.roster.size(), rules.roster_max, "released one, signed one")
	var again := activity.run_day(g.season(), 1, g.state.current_date.add_days(1), FcRng.new(6))
	assert_true(not (again["changed_teams"] as Array).has(team.id), "no second cover signing for the same club within the gap")
	var injured_release := false
	for r in w.transactions.filter(func(t: Dictionary) -> bool: return str(t["kind"]) == "release"):
		if (w.players.get_by_id(int(r["players"][0])) as FcPlayer).games_out > 0:
			injured_release = true
	assert_true(not injured_release, "an injured player is never the one released")
	assert_true(market != null)


func test_the_career_player_is_never_traded_or_released() -> void:
	var g := _game(85)
	var w := g.state.world
	var team: FcTeam = w.teams.get_by_id(w.teams.ids()[5])
	var star := int(team.roster.player_ids[0])
	var activity := FcLeagueActivity.new(w, g.league_id)
	activity.protected_player_ids = [star] as Array[int]
	for pid in team.roster.player_ids:
		if pid != star:
			(w.players.get_by_id(pid) as FcPlayer).games_out = 40
	assert_true(not activity._release_least_valuable(team, g.state.current_season, g.state.current_date), "only the protected player is healthy: nobody can be released")
	assert_true(team.roster.contains(star))
	var trades := FcTrades.new(w)
	trades.protected_player_ids = [star] as Array[int]
	for other in w.teams.ids():
		if other != team.id:
			trades.attempt(g.league_id, team.id, other, g.state.current_season, FcRng.new(other))
			trades.attempt(g.league_id, other, team.id, g.state.current_season, FcRng.new(other + 100))
	assert_true(team.roster.contains(star), "the protected player stays with his club")


func test_the_deadline_closes_the_owners_trade_market() -> void:
	var g := _game(86)
	var s := g.season()
	var deadline := FcLeagueCalendar.deadline_day(s)
	FcSeasonClock.new(g).advance_until(FcSeasonClock.TARGET_DATE, {"iso": s.date_of_day(deadline).to_iso()}, FcSeasonClock.NO_PAUSES)
	assert_true(g.trades_open(), "deadline day itself is still open")
	var mine: FcTeam = g.state.world.teams.get_by_id(g.state.user_team_id)
	var other_id := g.state.world.teams.ids()[2]
	var other: FcTeam = g.state.world.teams.get_by_id(other_id)
	var preview := g.propose_trade(other_id, [mine.roster.player_ids[12]], [other.roster.player_ids[12]], true)
	assert_true(not str(preview["reason"]).contains("deadline"), "before the deadline the desk judges the deal itself")
	FcSeasonClock.new(g).advance_until(FcSeasonClock.TARGET_DAY, {}, FcSeasonClock.NO_PAUSES)
	assert_true(not g.trades_open())
	var after := g.propose_trade(other_id, [mine.roster.player_ids[12]], [other.roster.player_ids[12]], true)
	assert_true(not after["accepted"] and str(after["reason"]).contains("deadline"), str(after["reason"]))
	assert_eq(g.trade_offers(), [], "no AI offers after the deadline")


func test_player_of_the_week_comes_from_the_stored_result_lines_once_a_week() -> void:
	var g := _game(87)
	FcSeasonClock.new(g).advance_until(FcSeasonClock.TARGET_DATE, {"iso": g.state.current_date.add_days(14).to_iso()}, FcSeasonClock.NO_PAUSES)
	var items := g.state.world.news.filter(func(n: Dictionary) -> bool: return str(n["text"]).contains("Player of the Week"))
	assert_eq(items.size(), 2, "one award per completed week")
	assert_true(g.state.ledger_has("award:%d:week:1" % g.state.current_season) and g.state.ledger_has("award:%d:week:2" % g.state.current_season))
	var best := FcLeagueActivity.player_of_week(g.season(), 0, 6)
	assert_true(str(items[0]["text"]).begins_with(g.state.world.player_name(int(best["player"]))), "the first week's winner is the best line of days 0-6")
	assert_true(int(best["points"]) > 0 and int(best["games"]) > 0)
	var empty := FcLeagueActivity.player_of_week(g.season(), 200, 206)
	assert_eq(empty, {}, "a week without games has no award")


func test_streaks_and_career_milestones_become_news() -> void:
	var g := _played()
	var streaks := g.state.world.news.filter(func(n: Dictionary) -> bool: return str(n["kind"]) == "streak")
	var lengths: Array = (FcLeagueActivity.config()["streak_news"] as Array).map(func(n: Variant) -> int: return int(n))
	for item in streaks:
		var found := false
		for n in lengths:
			if str(item["text"]).contains(" %d in a row" % n):
				found = true
		assert_true(found, str(item["text"]))
	var standings := g.standings()
	var longest := 0
	for tid in standings.records:
		longest = maxi(longest, absi(int(standings.records[tid]["streak"])))
	assert_true(streaks.size() > 0 or longest < int(lengths[0]), "a streak of a notable length is announced")
	# a career milestone: give a player 4,990 earlier career points, then let him play
	var h := _game(88)
	var w := h.state.world
	var pid := int((w.teams.get_by_id(w.teams.ids()[0]) as FcTeam).roster.player_ids[0])
	var row: Array = [h.state.current_season - 1, 0, 70, 70 * 1800, 4990]
	for i in range(5, 18):
		row.append(0)
	w.careers[pid] = [row]
	FcSeasonClock.new(h).advance_until(FcSeasonClock.TARGET_WEEK, {}, FcSeasonClock.NO_PAUSES)
	var points := int(h.season().stats.lines.get(pid, {"points": 0})["points"])
	var milestone := w.news.filter(func(n: Dictionary) -> bool: return str(n["kind"]) == "milestone" and str(n["text"]).contains("passed 5000 career points"))
	assert_eq(milestone.size(), 1 if points >= 10 else 0, "announced exactly once when he passed 5,000 (scored %d)" % points)


func test_the_expanded_awards_follow_their_rules() -> void:
	var g := _game(89)
	FcSeasonClock.new(g).advance_until(FcSeasonClock.TARGET_SEASON_END, {}, FcSeasonClock.NO_PAUSES)
	var s := g.season()
	assert_true(not s.awards.has("roy"), "a new league's first season has no rookie class")
	for key in ["dpoy", "sixth_player", "coach_of_year_team"]:
		assert_true(s.awards.has(key), key)
	var sixth: Dictionary = s.stats.lines[int(s.awards["sixth_player"])]
	assert_true(int(sixth["gs"]) * 2 < int(sixth["gp"]), "the Sixth Player started fewer than half his games")
	var dpoy: Dictionary = s.stats.lines[int(s.awards["dpoy"])]
	assert_true(float(dpoy["seconds"]) / 60.0 >= 20.0 * float(dpoy["gp"]), "the Defensive Player plays at least 20 minutes a game")
	var standings := g.standings()
	assert_eq(int(s.awards["coach_of_year_team"]), standings.league_ranking()[0], "first season: Coach of the Year goes to the best record")
	assert_true(g.state.world.news.any(func(n: Dictionary) -> bool: return str(n["text"]).contains("Sixth Player of the Year")))
	g.start_next_season()
	FcSeasonClock.new(g).advance_until(FcSeasonClock.TARGET_SEASON_END, {}, FcSeasonClock.NO_PAUSES)
	var s2 := g.season()
	var drafted := {}
	for row in s.draft:
		drafted[int(row[3])] = true
	if s2.awards.has("roy"):
		assert_true(drafted.has(int(s2.awards["roy"])), "the Rookie of the Year was in last summer's draft")
	assert_true(s2.awards.has("mip"), "a second season has a Most Improved Player")
	var honours := FcRecords.new(g.state.world, g.league_id).honours_of(int(s2.awards["mip"]))
	assert_eq(int(honours["mip"]), 1)

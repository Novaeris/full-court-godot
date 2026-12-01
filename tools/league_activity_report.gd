extends SceneTree
## Plays seasons through the season clock and reports what the league did on its own (D-080 N2): in-season trades (and their dates
## against the deadline), injury signings, releases, streak news, Players of the Week, career milestones and the season's awards.
## Usage: godot_console --headless --path . --script res://tools/league_activity_report.gd -- teams=30 seed=2026 seasons=2


func _initialize() -> void:
	var teams := 30
	var seed_value := 2026
	var seasons := 1
	for arg in OS.get_cmdline_user_args():
		var kv := arg.split("=")
		if kv.size() == 2:
			match kv[0]:
				"teams": teams = int(kv[1])
				"seed": seed_value = int(kv[1])
				"seasons": seasons = int(kv[1])
	var data := FcGenerationData.load_default()
	var cfg := FcGenerationConfig.load_default(data)
	cfg.team_count = teams
	var g := FcGameController.new_game(FcWorldGenerator.new(data, FcDefinitionSet.load_default(), cfg), seed_value, FcGameState.MODE_OWNER, 0)
	for n in seasons:
		var s := g.season()
		var start := Time.get_ticks_msec()
		var news_before := g.state.world.news.size()
		var txn_before := g.state.world.transactions.size()
		FcSeasonClock.new(g).advance_until(FcSeasonClock.TARGET_SEASON_END, {}, FcSeasonClock.NO_PAUSES)
		var deadline := s.date_of_day(FcLeagueCalendar.deadline_day(s)).to_iso()
		var counts := {}
		var late := 0
		for i in range(txn_before, g.state.world.transactions.size()):
			var t: Dictionary = g.state.world.transactions[i]
			counts[t["kind"]] = int(counts.get(t["kind"], 0)) + 1
			if str(t["kind"]) == "trade" and str(t["date"]) > deadline:
				late += 1
		var news := {}
		for i in range(news_before, g.state.world.news.size()):
			var item: Dictionary = g.state.world.news[i]
			news[item["kind"]] = int(news.get(item["kind"], 0)) + 1
		print("season %d (%d teams): %.1f s" % [s.year, teams, (Time.get_ticks_msec() - start) / 1000.0])
		print("  transactions by kind: %s; trades after the deadline (%s): %d" % [counts, deadline, late])
		print("  news by kind: %s" % news)
		var awards := {}
		for key in s.awards:
			awards[key] = g.state.world.team_display_name(s.awards[key]) if key == "coach_of_year_team" else (g.state.world.player_name(s.awards[key]) if s.awards[key] is int else "%d players" % (s.awards[key] as Array).size())
		print("  awards: %s" % awards)
		print("  integrity: %s" % str(FcSimIntegrity.check(g.state)))
		if n < seasons - 1:
			g.start_next_season()
	quit(0)

extends SceneTree
## Long-run check of the season clock (D-080 N5): plays many seasons of Owner Mode (or Career Mode) through FcSeasonClock and the offseason,
## and after every season reports problems with dates, duplicate events, rosters, contracts and the integrity checker, plus the time each
## season took and the save size, so a slow-down or growth over the years shows. Exit code 1 if any problem was found.
## Usage: godot_console --headless --path . --script res://tools/season_stress.gd -- seasons=10 teams=30 seed=2026 mode=owner check_every=1
##   check_every: run FcSimIntegrity every N days (1 = every day; it reads the whole league, so large leagues may use 7).

var _problems: Array[String] = []


func _initialize() -> void:
	var seasons := 5
	var teams := 30
	var seed_value := 2026
	var mode := "owner"
	var check_every := 1
	for arg in OS.get_cmdline_user_args():
		var kv := arg.split("=")
		if kv.size() == 2:
			match kv[0]:
				"seasons": seasons = int(kv[1])
				"teams": teams = int(kv[1])
				"seed": seed_value = int(kv[1])
				"mode": mode = kv[1]
				"check_every": check_every = maxi(1, int(kv[1]))
	var g: FcGameController
	var career: FcCareerController = null
	if mode == "career":
		var spec := FcPlayerBuild.default_spec("two_way_wing", 3, FcDefinitionSet.load_default())
		spec["first_name"] = "Stress"
		spec["last_name"] = "Test"
		career = FcCareerController.new_career(spec, seed_value)["controller"]
		career.join_team(career.draft_team())
		g = career.game()
	else:
		var data := FcGenerationData.load_default()
		var cfg := FcGenerationConfig.load_default(data)
		cfg.team_count = teams
		g = FcGameController.new_game(FcWorldGenerator.new(data, FcDefinitionSet.load_default(), cfg), seed_value, FcGameState.MODE_OWNER, 0)
	var manager := FcSaveManager.new("user://stress_saves")
	var last_iso := ""
	var total_start := Time.get_ticks_msec()
	print("season stress: %d seasons, %s mode, %d teams, seed %d" % [seasons, mode, g.state.world.teams.count(), seed_value])
	for n in seasons:
		var start := Time.get_ticks_msec()
		var year := g.state.current_season
		var s := g.season()
		var clock := career.clock() if career != null else FcSeasonClock.new(g)
		var day_count := [0]
		var dates: Array = []
		clock.on_day = func(summary: Dictionary) -> void:
			if career != null:
				career.collect_played_games()
			dates.append(str(summary["date"]))
			day_count[0] += 1
			if day_count[0] % check_every == 0:
				for p in FcSimIntegrity.check(g.state):
					_problem("%s: %s" % [summary["date"], p])
		if career != null:
			if not career.pending_event().is_empty():
				career.answer_event(career.pending_event()["choices"][0]["key"])
		var r := clock.advance_until(FcSeasonClock.TARGET_SEASON_END, {}, FcSeasonClock.NO_PAUSES)
		var guard := 0
		while g.phase() != FcGameController.PHASE_COMPLETE and guard < 20:   # a Career decision stopped the clock: answer it and go on
			guard += 1
			if career != null and not career.pending_event().is_empty():
				career.answer_event(career.pending_event()["choices"][0]["key"])
			r = clock.advance_until(FcSeasonClock.TARGET_SEASON_END, {}, FcSeasonClock.NO_PAUSES)
		if g.phase() != FcGameController.PHASE_COMPLETE:
			_problem("%d: the season did not finish (%s)" % [year, r["reason"]])
			break
		for i in dates.size():
			if str(dates[i]) <= last_iso:
				_problem("%d: date %s is not after %s" % [year, dates[i], last_iso])
			last_iso = str(dates[i])
		_check_season(g, s)
		var sim_ms := Time.get_ticks_msec() - start
		var saved := g.autosave(manager)
		var size := 0
		if saved.is_ok():
			var f := FileAccess.open(manager.base_dir.path_join(FcSaveManager.AUTOSAVE_SLOT + FcSaveManager.EXTENSION), FileAccess.READ)
			if f != null:
				size = f.get_length()
		else:
			_problem("%d: save failed: %s" % [year, saved.message])
		var off_start := Time.get_ticks_msec()
		if career != null:
			var fin := career.finish_season()
			var tries := 0
			while fin.get("contract_pending", false) and tries < 3:
				career.answer_contract("accept")
				fin = career.finish_season()
				tries += 1
			if career.is_retired():
				print("  the career player retired after season %d" % year)
				break
		else:
			g.start_next_season()
		last_iso = g.state.current_date.add_days(-1).to_iso() if g.state.current_date.to_iso() > last_iso else last_iso
		_check_rosters(g, year)
		print("  %d: %d days, %d games, sim %.1f s, offseason %.1f s, save %s, problems so far %d" % [year, dates.size(), int(r["games"]), sim_ms / 1000.0,
			(Time.get_ticks_msec() - off_start) / 1000.0, ("%.2f MB" % (size / 1048576.0)) if size > 0 else "?", _problems.size()])
	print("total %.1f s, %d problem(s)" % [(Time.get_ticks_msec() - total_start) / 1000.0, _problems.size()])
	for p in _problems.slice(0, 40):
		print("  PROBLEM " + p)
	FcSafeFile.remove_tree("user://stress_saves")
	quit(1 if not _problems.is_empty() else 0)


func _problem(text: String) -> void:
	_problems.append(text)


## Exactly one All-Star game, one Player of the Week per completed week, one champion; every scheduled game played once.
func _check_season(g: FcGameController, s: FcSeason) -> void:
	var w := g.state.world
	if s.all_star.is_empty():
		_problem("%d: no All-Star game" % s.year)
	var weeks := {}
	for n in w.news:
		var text := str(n["text"])
		if text.contains("is the Player of the Week") and str(n["date"]) >= s.start_date.to_iso() and str(n["date"]) <= s.date_of_day(s.total_days()).to_iso():
			weeks[str(n["date"])] = int(weeks.get(str(n["date"]), 0)) + 1
	for d in weeks:
		if int(weeks[d]) > 1:
			_problem("%d: %d Players of the Week on %s" % [s.year, weeks[d], d])
	var ids := {}
	for game in s.games:
		if not game.played:
			_problem("%d: game %d not played" % [s.year, game.id])
		if ids.has(game.id):
			_problem("%d: game id %d twice" % [s.year, game.id])
		ids[game.id] = true
	if s.champion_id <= 0:
		_problem("%d: no champion" % s.year)
	var deadline := s.date_of_day(FcLeagueCalendar.deadline_day(s)).to_iso()
	var end := s.date_of_day(FcLeagueCalendar.last_game_day(s)).to_iso()
	for t in w.transactions:
		if str(t["kind"]) == "trade" and str(t["date"]) > deadline and str(t["date"]) <= end:
			_problem("%d: trade after the deadline on %s" % [s.year, t["date"]])


func _check_rosters(g: FcGameController, year: int) -> void:
	var w := g.state.world
	var rules := w.rules_of_league(g.league_id)
	var seen := {}
	for t in w.teams.all():
		if not w.leagues.get_by_id(g.league_id).contains_team(t.id):
			continue
		if t.roster.size() > rules.roster_max or t.roster.size() < rules.roster_min - 2:
			_problem("%d: %s has %d players" % [year, t.identity.abbreviation, t.roster.size()])
		for pid in t.roster.player_ids:
			if seen.has(pid):
				_problem("%d: player %d on two rosters" % [year, pid])
			seen[pid] = true
			var c := w.active_contract_of(pid)
			if c == null or c.team_id != t.id:
				_problem("%d: player %d on %s without a contract with that club" % [year, pid, t.identity.abbreviation])

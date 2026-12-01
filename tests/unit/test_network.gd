extends FcTestCase
## The Full Court Network (N3 of D-080): stories only from stored news and results, filters, importance, links to the right game, player
## and club, power rankings, the MVP race, the season archive, and the Owner and Career screens.

const SAVE_DIR := "user://test_saves_network"

var _shared: FcGameController = null


func _game(seed_value: int = 91) -> FcGameController:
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


## Thirty days into an 8-team season, shared by the read-only tests.
func _played() -> FcGameController:
	if _shared == null:
		_shared = _game()
		FcSeasonClock.new(_shared).advance_until(FcSeasonClock.TARGET_DATE, {"iso": _shared.state.current_date.add_days(30).to_iso()}, FcSeasonClock.NO_PAUSES)
	return _shared


func after_each() -> void:
	FcSafeFile.remove_tree(SAVE_DIR)


func test_every_story_comes_from_stored_news_or_a_played_game() -> void:
	var g := _played()
	var w := g.state.world
	var feed := FcNetworkFeed.new(w, g.league_id, g.state.user_team_id)
	var list := feed.stories("all", 200, g.season())
	assert_true(list.size() > 10, "a month of play makes stories")
	var texts := {}
	for n in w.news:
		texts[str(n["text"])] = true
	var games := 0
	for s in list:
		if str(s["kind"]) == "game":
			games += 1
			var game := g.season().game_by_id(int(s["game"]))
			assert_true(game != null and game.played, "a score story is a played game")
			assert_true(str(s["headline"]).contains(str(maxi(game.home_score, game.away_score))), "with its real score")
		else:
			assert_true(texts.has(str(s["headline"])), "a news story is a stored news item: %s" % s["headline"])
	assert_true(games > 0, "the latest day's results are on the Network")
	for i in range(1, list.size()):
		assert_true(str(list[i - 1]["date"]) >= str(list[i]["date"]), "newest first")


func test_filters_keep_only_their_kind_of_story() -> void:
	var g := _played()
	var feed := FcNetworkFeed.new(g.state.world, g.league_id, g.state.user_team_id)
	for s in feed.stories("mine", 200, g.season()):
		assert_true(bool(s["mine"]), "My team: %s" % s["headline"])
	for s in feed.stories("injuries", 200, g.season()):
		assert_eq(str(s["kind"]), "injury")
	for s in feed.stories("transactions", 200, g.season()):
		assert_true(str(s["kind"]) in ["signing", "trade", "release", "draft", "staff"], str(s["kind"]))
	for s in feed.stories("games", 200, g.season()):
		assert_true(str(s["kind"]) in ["game", "champion"])
	for s in feed.stories("awards", 200, g.season()):
		assert_true(str(s["kind"]) in ["award", "champion"])
	var weekly := feed.stories("awards", 200, g.season()).filter(func(s: Dictionary) -> bool: return str(s["headline"]).contains("Player of the Week"))
	assert_true(weekly.size() >= 4, "four weeks, four Players of the Week")


func test_stories_link_to_the_right_player_and_club() -> void:
	var g := _played()
	var w := g.state.world
	var feed := FcNetworkFeed.new(w, g.league_id, g.state.user_team_id)
	var txns := {}
	for t in w.transactions:
		txns[int(t["id"])] = t
	for s in feed.stories("all", 300, g.season()):
		if int(s["txn"]) > 0:
			assert_eq(s["players"], txns[int(s["txn"])]["players"], "a transaction story names the players the transaction moved")
		elif str(s["kind"]) == "award" and str(s["headline"]).contains("Player of the Week"):
			assert_eq((s["players"] as Array).size(), 1)
			assert_true(str(s["headline"]).begins_with(w.player_name(int(s["players"][0]))), "the linked player is the one named first")
		elif str(s["kind"]) == "injury" and not (s["players"] as Array).is_empty():
			assert_true(str(s["headline"]).begins_with(w.player_name(int(s["players"][0]))))
	var opened := []
	FcNetworkScreen.open_story({"game": 7, "players": [3], "team": 2}, {"open_game": func(id: int) -> void: opened.append(["game", id]), "open_player": func(id: int) -> void: opened.append(["player", id])})
	FcNetworkScreen.open_story({"game": 0, "players": [3], "team": 2}, {"open_game": func(id: int) -> void: opened.append(["game", id]), "open_player": func(id: int) -> void: opened.append(["player", id])})
	FcNetworkScreen.open_story({"game": 0, "players": [], "team": 2}, {"open_team": func(id: int) -> void: opened.append(["team", id])})
	assert_eq(opened, [["game", 7], ["player", 3], ["team", 2]], "a story opens its game, else its player, else its club")


func test_importance_puts_the_champion_first_and_raises_the_users_club() -> void:
	var g := _game(92)
	FcSeasonClock.new(g).advance_until(FcSeasonClock.TARGET_SEASON_END, {}, FcSeasonClock.NO_PAUSES)
	var feed := FcNetworkFeed.new(g.state.world, g.league_id, g.state.user_team_id)
	var list := feed.stories("all", 60, g.season())
	var top := FcNetworkFeed.lead(list)
	assert_eq(str(top["kind"]), "champion", "the title is the lead story")
	assert_eq(int(top["tier"]), FcNewsCard.TIER_LEAD)
	for s in list:
		var base := int(FcNetworkFeed.BASE_TIER.get(str(s["kind"]), 1))
		assert_eq(int(s["tier"]), mini(3, base + (1 if bool(s["mine"]) else 0)), str(s["headline"]))
	var archive := FcNetworkFeed.archive(g.state.world, g.league_id)
	assert_eq(archive.size(), 1)
	assert_eq(int(archive[0]["champion"]), g.season().champion_id)
	assert_eq(int(archive[0]["mvp"]), int(g.season().awards.get("mvp", 0)))


func test_power_rankings_and_the_mvp_race_come_from_the_standings_and_stats() -> void:
	var fresh := _game(93)
	var none := FcNetworkFeed.power_rankings(fresh.state.world, fresh.season())
	assert_eq(none.size(), 8)
	for r in none:
		assert_eq(int(r["move"]), 0, "no movement before any game")
	assert_eq(FcNetworkFeed.mvp_race(fresh.state.world, fresh.season()), [], "no race before games")
	var g := _played()
	var ranks := FcNetworkFeed.power_rankings(g.state.world, g.season())
	assert_eq(ranks.size(), 8)
	var standings := g.standings()
	for i in ranks.size():
		assert_eq(int(ranks[i]["rank"]), i + 1)
		if i > 0:
			assert_true(float(ranks[i - 1]["score"]) >= float(ranks[i]["score"]), "best first")
		var tid := int(ranks[i]["team"])
		assert_eq(str(ranks[i]["record"]), "%d-%d" % [standings.records[tid]["w"], standings.records[tid]["l"]], "the record is the standings' record")
	var race := FcNetworkFeed.mvp_race(g.state.world, g.season(), 5)
	assert_eq(race.size(), 5)
	for i in range(1, race.size()):
		assert_true(float(race[i - 1]["score"]) >= float(race[i]["score"]))
	assert_eq(float(race[0]["ppg"]), g.season().stats.per_game(int(race[0]["player"]), "points"))


func test_the_news_keeps_a_season_of_stories() -> void:
	assert_eq(FcWorld.NEWS_LIMIT, 1200)
	var g := _game(94)
	var w := g.state.world
	for i in 1300:
		w.add_news(g.state.current_date, "milestone", "story %d" % i)
	assert_eq(w.news.size(), FcWorld.NEWS_LIMIT)
	assert_eq(str(w.news[-1]["text"]), "story 1299", "the newest stay")


func test_the_owner_and_career_screens_show_the_network() -> void:
	var app := FcApp.new()
	app.preferences = FcPreferences.new("user://test_preferences_network.cfg")
	app.preferences.tutorial_done = true
	app.saves = FcSaveManager.new(SAVE_DIR)
	Engine.get_main_loop().root.add_child(app)
	app.setup()
	assert_true(app.on_create_league({"teams": 8, "conferences": 2, "divisions": 1, "free_agents": 10, "seed": "14", "name": "Network League"}))
	app.on_start_game(app._pending_state.world.teams.ids()[1])
	app.on_advance(10)
	app.navigator.open("network", {})
	var screen := app.find_child("NetworkScreen", true, false)
	assert_true(screen != null, "the Network opens from its route")
	for part in ["LeadStory", "NetworkFilter", "PowerRankings", "MvpRace", "NetworkArchive"]:
		assert_true(screen.find_child(part, true, false) != null, part)
	var stories: Array = screen.get_meta("stories")
	var game_story: Dictionary = {}
	for s in stories:
		if int(s["game"]) > 0:
			game_story = s
			break
	assert_true(not game_story.is_empty(), "the latest results are stories")
	app.navigator.replace("network", {"filter": "injuries"})
	var filtered: Array = app.find_child("NetworkScreen", true, false).get_meta("stories")
	for s in filtered:
		assert_eq(str(s["kind"]), "injury")
	app.navigator.open("game", {"id": int(game_story["game"])})
	assert_true(app.find_child("GameCenter", true, false) != null, "a score story opens its Game Center")
	Engine.get_main_loop().root.remove_child(app)
	app.free()
	# Career
	var career_app := FcApp.new()
	career_app.preferences = FcPreferences.new("user://test_preferences_network.cfg")
	career_app.preferences.tutorial_done = true
	career_app.saves = FcSaveManager.new(SAVE_DIR)
	Engine.get_main_loop().root.add_child(career_app)
	career_app.setup()
	var spec := FcPlayerBuild.default_spec("two_way_wing", 3, FcDefinitionSet.load_default())
	spec["first_name"] = "Nia"
	spec["last_name"] = "Network"
	assert_true(career_app.on_create_career(spec, 77))
	var c := career_app.career
	assert_true(c.join_team(c.state.world.teams.ids()[1])["ok"])
	c.profile().pending_event = ""
	career_app.on_career_play(8)
	career_app.show_career_network()
	assert_true(career_app.find_child("NetworkScreen", true, false) != null, "Career has the Network")
	assert_true(career_app.find_child("PowerRankings", true, false) != null)
	career_app.show_career_calendar()
	assert_true(career_app.find_child("CalendarScreen", true, false) != null, "Career has the calendar")
	Engine.get_main_loop().root.remove_child(career_app)
	career_app.free()
	DirAccess.remove_absolute("user://test_preferences_network.cfg")

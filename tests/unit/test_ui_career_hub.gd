extends FcTestCase
## The Career dashboard (D-079 U4; was the Phase G hero): the player on the stage, overall and potential badges, level with an XP bar, the points, the radar of
## attribute groups. It shows only what the career rules compute (level, XP into the level, points) and nothing invented.

func _card() -> Dictionary:
	return {"name": "Maya Okoro", "jersey": 11, "position": "SF", "secondary": "SG", "archetype": "Two-Way Wing", "age": 19, "height_cm": 201, "weight_kg": 96, "wingspan_cm": 207,
		"team": "Not signed yet", "overall": 47, "potential": 78,
		"groups": [{"name": "Offensive", "rows": [["Layups", 52, 99], ["Dunking", 40, 99]]}, {"name": "Defensive", "rows": [["Steals", 54, 99], ["Blocks", 40, 90]]},
			{"name": "Physical", "rows": [["Speed", 52, 98], ["Strength", 40, 99]]}, {"name": "Mental", "rows": [["IQ", 60, 95]]}]}


func _progress() -> Dictionary:
	return {"level": 3, "xp": 400, "into_level": 100, "needed": 250, "development_points": 4, "skill_points": 1}


func _vm() -> Dictionary:
	return {"subject": FcPlayerPresentation.subject("career_player:7", "Maya Okoro", {}, 11)}


func _texts(node: Node, out: Array = []) -> Array:
	if node is Label:
		out.append((node as Label).text)
	elif node is Button:
		out.append((node as Button).text)
	for c in node.get_children():
		_texts(c, out)
	return out


func _model() -> Dictionary:
	return {"name": "Maya Okoro", "jersey": 11, "position": "SF", "secondary": "SG", "archetype": "Two-Way Wing", "age": 19, "team": "Not signed yet",
		"overall": 47, "potential": 78, "level": 3, "xp": 400, "into_level": 100, "needed": 250, "development_points": 4, "skill_points": 1, "currency": 0,
		"signed": false, "retired": false, "season_year": 2026, "season": {}, "upcoming": [], "contract": {}, "honours": [], "achievements": [],
		"groups": [{"name": "Offensive", "value": 46, "ceiling": 99}], "relationships": {"coach_trust": 50, "chemistry": 50, "coach_label": "Neutral", "chemistry_label": "Fine"},
		"rival": {}, "body": "201 cm  ·  96 kg  ·  wingspan 207 cm"}


func _career(seed_value: int = 51) -> FcCareerController:
	var spec := FcPlayerBuild.default_spec("two_way_wing", 3, FcDefinitionSet.load_default())
	spec["first_name"] = "Maya"
	spec["last_name"] = "Okoro"
	return FcCareerController.new_career(spec, seed_value)["controller"]


func test_the_hero_shows_the_rpg_numbers_the_rules_compute() -> void:
	var hero := FcCareerDashboard.hero(_model(), _vm()["subject"], func() -> void: pass)
	var text := "
".join(_texts(hero))
	for expected in ["Level 3", "XP 400 (100 of 250 to the next level)", "Development points 4", "Skill points 1", "Overall", "Potential", "Player profile", "201 cm", "Maya Okoro   #11"]:
		assert_true(expected in text, "the hero shows: " + expected)
	hero.free()


func test_the_hero_has_the_stage_both_rating_badges_and_an_xp_bar() -> void:
	var hero := FcCareerDashboard.hero(_model(), _vm()["subject"], func() -> void: pass)
	var stages := hero.find_children("*", "FcShowcaseStage", true, false)
	assert_eq(stages.size(), 1, "the player is the centrepiece")
	var badges := hero.find_children("*", "FcRatingBadge", true, false)
	assert_eq(badges.size(), 2)
	assert_eq((badges[0] as FcRatingBadge).value, 47)
	assert_eq((badges[1] as FcRatingBadge).value, 78)
	var bars := hero.find_children("*", "FcProgress", true, false)
	assert_eq(bars.size(), 1)
	assert_eq((bars[0] as FcProgress).value, 100.0)
	assert_eq((bars[0] as FcProgress).max_value, 250.0)
	hero.free()


func test_the_profile_button_calls_back() -> void:
	var hits: Array = []
	var hero := FcCareerDashboard.hero(_model(), _vm()["subject"], func() -> void: hits.append(true))
	for b in hero.find_children("*", "Button", true, false):
		if (b as Button).text == "Player profile":
			(b as Button).pressed.emit()
	assert_eq(hits.size(), 1)
	hero.free()


func test_an_unsigned_player_gets_an_honest_dashboard() -> void:
	var c := _career()
	var m := FcCareerDashboard.model(c)
	assert_true(not m["signed"])
	assert_eq(m["upcoming"], [], "no team, no schedule")
	assert_true((m["contract"] as Dictionary).is_empty(), "no contract before a team signs him")
	assert_true((m["season"] as Dictionary).is_empty() and (m["honours"] as Array).is_empty() and (m["achievements"] as Array).is_empty())
	assert_eq((m["groups"] as Array).size(), 4, "the four attribute groups")
	var card := c.card()
	assert_eq(m["overall"], int(card["overall"]))
	assert_eq(m["level"], int(c.progress()["level"]))
	var panels := FcCareerDashboard.panels(m, c.state.world)
	var text := "
".join(_texts(panels))
	assert_true("Sign with a team to see your schedule." in text and "No contract yet" in text and "Nothing yet." in text)
	panels.free()


func test_a_signed_player_sees_his_schedule_contract_season_and_milestones_from_real_data() -> void:
	var c := _career()
	assert_true(c.join_team(c.state.world.teams.ids()[2])["ok"])
	var pending := c.pending_event()
	if not pending.is_empty():
		c.answer_event(pending["choices"][0]["key"])
	var m := FcCareerDashboard.model(c)
	assert_true(m["signed"])
	var upcoming: Array = m["upcoming"]
	assert_eq(upcoming.size(), FcCareerDashboard.UPCOMING_LIMIT)
	assert_eq(str(upcoming[0]["date"]), str(c.next_game()["date"]), "the first upcoming game is the controller's next game")
	for i in range(1, upcoming.size()):
		assert_true(str(upcoming[i - 1]["date"]) <= str(upcoming[i]["date"]), "in date order")
	var contract: Dictionary = m["contract"]
	var real := c.state.world.active_contract_of(c.profile().player_id)
	assert_eq(int(contract["salary"]), real.salary_for(c.state.current_season), "the salary is the contract's")
	assert_eq(int(contract["end"]), real.end_season())
	c.advance_days(6)
	m = FcCareerDashboard.model(c)
	var line := c.season_line()
	if int(line.get("games", 0)) > 0:
		assert_eq(int((m["season"] as Dictionary)["games"]), int(line["games"]), "the season line is the controller's")
	assert_eq((m["achievements"] as Array).size(), c.progress()["milestones"].size(), "one achievement per earned milestone")
	var panels := FcCareerDashboard.panels(m, c.state.world)
	var rows := 0
	for n in panels.find_children("*", "HBoxContainer", true, false):
		if n.has_meta("upcoming_game"):
			rows += 1
	assert_eq(rows, (m["upcoming"] as Array).size(), "one row per upcoming game")
	panels.free()


func test_the_card_tab_has_a_radar_and_every_attribute_row() -> void:
	var tab := FcCareerHub.card_tab(_card())
	var radars := tab.find_children("*", "FcRadar", true, false)
	assert_eq(radars.size(), 1)
	var radar: FcRadar = radars[0]
	assert_eq(radar.labels, ["Offensive", "Defensive", "Physical", "Mental"])
	assert_eq(radar.values[0], 46.0, "the group average of 52 and 40")
	assert_eq(radar.ceilings[0], 99.0)
	var tables := tab.find_children("*", "FcTable", true, false)
	assert_eq(tables.size(), 4, "one table per group, every attribute kept")
	assert_eq((tables[0] as FcTable).row_count(), 2)
	tab.free()


func test_a_radar_needs_three_groups_and_describes_itself_in_words() -> void:
	var too_few := FcRadar.new(["A", "B"], [10, 20])
	assert_true(not too_few.has_shape())
	assert_eq(too_few.summary(), "")
	var radar := FcRadar.new(["Shooting", "Defense", "Athletic"], [72.4, 50, 80], [80, 60, 90])
	assert_true(radar.has_shape())
	assert_eq(radar.summary(), "Shooting 72 (can reach 80), Defense 50 (can reach 60), Athletic 80 (can reach 90)")
	too_few.free()
	radar.free()

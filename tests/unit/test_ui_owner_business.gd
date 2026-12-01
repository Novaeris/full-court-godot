extends FcTestCase
## The Owner business dashboard (D-079 U6): the Finances dashboard model and view, and the Staff organisation chart. Every value must be
## the controller's or the world's own; the views draw only the model.


func _game(seed_value: int = 120, teams: int = 8) -> FcGameController:
	var data := FcGenerationData.load_default()
	var cfg := FcGenerationConfig.load_default(data)
	cfg.team_count = teams
	cfg.conference_count = 2
	cfg.divisions_per_conference = 1
	cfg.roster_size = 13
	cfg.free_agent_count = 10
	cfg.assistant_coaches = 1
	cfg.scouts = 1
	return FcGameController.new_game(FcWorldGenerator.new(data, FcDefinitionSet.load_default(), cfg), seed_value, FcGameState.MODE_OWNER, 0)


func _texts(node: Node, out: Array = []) -> Array:
	if node is Label:
		out.append((node as Label).text)
	for c in node.get_children():
		_texts(c, out)
	return out


func before_each() -> void:
	FcUiTheme.build(1)


func test_the_finances_model_is_the_controllers_own_numbers() -> void:
	var g := _game()
	g.state.user_team_id = g.state.world.teams.ids()[0]
	var m := FcOwnerBusiness.model(g)
	var b := g.business()
	assert_eq(m["cash"], b.cash)
	assert_eq(m["debt"], b.debt)
	assert_eq(m["valuation"], b.valuation)
	assert_eq(m["payroll"], g.state.world.payroll_of_team(b.id, g.state.current_season))
	assert_eq(m["fan_interest"], b.fan_interest)
	assert_eq(m["suggested_price"], g.suggested_ticket_price())
	var tickets := g.ticket_plan_preview()
	assert_eq(m["capacity"], int(tickets["capacity"]))
	assert_eq(m["expected_crowd"], mini(int(tickets["demand"]), int(tickets["capacity"])), "the crowd never exceeds the seats")
	assert_eq(m["series"], g.finance_series(), "the trend is the settled books")
	assert_eq((m["levels"] as Array).size(), 3, "suites, practice, medical")


func test_a_new_franchise_has_no_trend_yet_and_says_so() -> void:
	var g := _game()
	g.state.user_team_id = g.state.world.teams.ids()[1]
	var m := FcOwnerBusiness.model(g)
	assert_eq((m["series"] as Array).size(), 0)
	var view := FcOwnerBusiness.dashboard(m)
	var text := "\n".join(_texts(view))
	assert_true("once two seasons are settled (0 so far)" in text, "an honest empty state, no invented numbers")
	assert_true(view.find_child("MoneyChart", true, false) == null, "no chart without data")
	assert_true("Expected crowd" in text)
	view.free()


func test_after_two_settled_seasons_the_chart_shows_them() -> void:
	var g := _game(121)
	g.state.user_team_id = g.state.world.teams.ids()[0]
	for i in 2:
		g.sim_playoffs()
		g.start_next_season()
	var m := FcOwnerBusiness.model(g)
	assert_true((m["series"] as Array).size() >= 2, "two settled seasons")
	var view := FcOwnerBusiness.dashboard(m)
	var chart := view.find_child("MoneyChart", true, false) as FcLineChart
	assert_true(chart != null, "a chart of revenue and profit")
	view.free()


func test_a_started_arena_project_shows_under_operations() -> void:
	var g := _game()
	g.state.user_team_id = g.state.world.teams.ids()[0]
	g.business().cash = 900_000_000
	var options := g.arena_project_options()
	assert_true(not options.is_empty())
	assert_true(g.start_arena_project(str(options[0]["key"]))["ok"])
	var m := FcOwnerBusiness.model(g)
	assert_eq((m["projects"] as Array).size(), 1)
	assert_eq(str(m["projects"][0]["name"]), str(options[0]["name"]), "the project by its real name")


func test_the_org_chart_lists_every_staff_member_by_tier() -> void:
	var g := _game()
	var tid := g.state.world.teams.ids()[0]
	g.state.user_team_id = tid
	var o := FcOwnerBusiness.org_model(g)
	var people := 0
	for tier in o["tiers"]:
		people += (tier["people"] as Array).size()
	assert_eq(people, g.state.world.staff_contracts_of_team(tid).size(), "everyone on the staff, once")
	assert_eq((o["tiers"] as Array).size(), 3)
	var chart := FcOwnerBusiness.org_chart(o)
	var cards := 0
	for n in chart.find_children("*", "PanelContainer", true, false):
		if n.has_meta("org_person"):
			cards += 1
	assert_eq(cards, people, "one card per person")
	chart.free()

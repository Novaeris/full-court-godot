extends FcTestCase
## Smoke tests for the screens: build every screen and click through a game the way a player would.
## (They check that screens build and show real data; how they LOOK needs human eyes.)

const SAVE_DIR := "user://test_saves_ui"

var app: FcApp


func before_each() -> void:
	app = FcApp.new()
	app.preferences = FcPreferences.new("user://test_preferences.cfg")
	app.preferences.tutorial_done = true   # the tutorial has its own tests
	app.saves = FcSaveManager.new(SAVE_DIR)
	Engine.get_main_loop().root.add_child(app)
	app.setup()


func after_each() -> void:
	var dir := DirAccess.open(SAVE_DIR)
	if dir != null:
		for f in dir.get_files():
			dir.remove(f)
	DirAccess.remove_absolute(SAVE_DIR)
	if app != null:
		Engine.get_main_loop().root.remove_child(app)
		app.free()


func _trees(node: Node, out: Array = []) -> Array:
	if node is Tree:
		out.append(node)
	for c in node.get_children():
		_trees(c, out)
	return out


## The FcTable controls in a node (the Owner tabs that moved off the plain Tree).
func _tables(node: Node, out: Array = []) -> Array:
	if node is FcTable:
		out.append(node)
	for c in node.get_children():
		_tables(c, out)
	return out


func _labels_text(node: Node) -> String:
	var text := ""
	if node is Label:
		text += (node as Label).text + "\n"
	for c in node.get_children():
		text += _labels_text(c)
	return text


func _start_small_game() -> void:
	assert_true(app.on_create_league({"teams": 8, "conferences": 2, "divisions": 1, "free_agents": 10, "seed": "5", "name": "Test League"}))
	app.on_start_game(app._pending_state.world.teams.ids()[2])


func test_main_menu_builds() -> void:
	app.show_main_menu()
	assert_true(app._root.find_child("Logo", true, false) != null, "the Full Court logo heads the menu")
	assert_eq(_trees(app).size(), 0, "no tables on the menu")
	assert_eq(app._menu["save_cards"].size(), 0, "no saved games yet, so no save cards and no Continue card")
	assert_eq(app._menu["mode_cards"].size(), 3, "the three mode cards")


func test_new_league_screen_builds_with_valid_choices() -> void:
	app.show_new_league()
	var structure: OptionButton = app._form["structure"]
	assert_true(structure.item_count > 0, "a layout is offered for the default size")
	var teams: OptionButton = app._form["teams"]
	assert_true(teams.item_count >= 20)
	assert_eq(teams.get_item_text(teams.selected), "30 teams")


func test_invalid_league_is_refused_with_a_message() -> void:
	assert_true(not app.on_create_league({"teams": 31}))
	assert_true("Cannot create" in app._message.text)


func test_creating_a_league_leads_to_team_choice() -> void:
	assert_true(app.on_create_league({"teams": 8, "conferences": 2, "divisions": 1, "free_agents": 10, "seed": "7"}))
	var tables := _tables(app)
	assert_eq(tables.size(), 1)
	assert_eq((tables[0] as FcTable).row_count(), 8, "every team is listed")


func test_starting_a_game_shows_the_dashboard_with_all_tabs() -> void:
	_start_small_game()
	assert_true(app.controller != null)
	assert_eq(app._tabs.get_tab_count(), FcApp.TAB_NAMES.size())
	var text := _labels_text(app)
	assert_true("2026-10-20" in text and "Regular season" in text)


func test_every_tab_shows_data() -> void:
	_start_small_game()
	app.on_advance(14)
	for name in FcApp.TAB_NAMES:
		var tab := app.build_tab(name)
		assert_true(tab != null, name)
		var tables := _trees(tab) + _tables(tab)
		assert_true(not tables.is_empty() or name == "Overview" or name == "Trades", "%s has a table" % name)
		tab.free()
	var roster_tab := app.build_tab("Roster")
	var roster := _tables(roster_tab)[0] as FcTable
	assert_true(roster.row_count() >= 13, "the roster lists the players")
	roster_tab.free()
	var standings_tab := app.build_tab("Standings")
	assert_eq(_tables(standings_tab).size(), 2, "one table per conference")
	standings_tab.free()
	var schedule_tab := app.build_tab("Schedule")
	var schedule := _tables(schedule_tab)[0] as FcTable
	assert_true(schedule.row_count() > 10)
	assert_true(str(schedule.rows[0]["result"]) != "", "played games show a result")
	schedule_tab.free()


func test_clicking_through_a_whole_season_and_into_the_next() -> void:
	_start_small_game()
	app.on_advance(7)
	assert_true(app.controller.state.current_date.to_iso() == "2026-10-27")
	app.on_sim_regular()
	assert_eq(app.controller.phase(), FcGameController.PHASE_PLAYOFFS)
	assert_true("Playoff" in _labels_text(app))
	app.on_sim_playoffs()
	assert_eq(app.controller.phase(), FcGameController.PHASE_COMPLETE)
	assert_true("Champions" in app._message.text)
	var overview := app.build_tab("Overview")
	assert_true("Champions:" in _labels_text(overview), "the overview names the champion")
	overview.free()
	app.on_next_season()
	assert_eq(app.controller.phase(), FcGameController.PHASE_MEETING, "the owners meet first")
	assert_true("Meeting tab" in app._message.text)
	app.on_close_meeting()
	assert_eq(app.controller.phase(), FcGameController.PHASE_COMPLETE, "the meeting is over")
	assert_true("Meeting closed" in app._message.text)
	app.on_next_season()
	if app.controller.state.current_season == 2026 and app.controller.state.offseason_stage == 0:
		assert_true("LEAVE" in app._message.text, "the next press warns about players whose contracts end")
		app.on_next_season()
	assert_eq(app.controller.phase(), FcGameController.PHASE_DRAFT, "the owner gets the draft")
	assert_true("Draft tab" in app._message.text)
	app.on_draft_auto()
	assert_eq(app.controller.phase(), FcGameController.PHASE_OFFSEASON, "then a free agency window")
	assert_true("Market tab" in app._message.text)
	app.on_next_season()
	assert_eq(app.controller.state.current_season, 2027)
	assert_eq(app.controller.state.offseason_stage, 0)
	assert_true("New season" in app._message.text)
	assert_eq(app.controller.state.validate(), [] as Array[String])


func test_saving_and_loading_from_the_menu() -> void:
	_start_small_game()
	app.on_advance(10)
	app.on_save()
	assert_true("Saved" in app._message.text)
	var date_before := app.controller.state.current_date.to_iso()
	app.show_main_menu()
	assert_eq(app._menu["save_cards"].size(), 1, "the saved game is listed")
	app.on_continue()
	assert_true(app.controller != null)
	assert_eq(app.controller.state.current_date.to_iso(), date_before)
	assert_true(_labels_text(app).contains("Regular season"))


func test_owner_can_change_prices_from_the_finance_tab() -> void:
	_start_small_game()
	assert_true(app.controller.set_ticket_price(180))
	var tab := app.build_tab("Finances")
	var text := _labels_text(tab)
	assert_true("Fan interest" in text and "Payroll" in text)
	var values := []
	var stack: Array = [tab]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is SpinBox:
			values.append((n as SpinBox).value)
		stack.append_array(n.get_children())
	assert_eq(values.size(), 8, "price, marketing, season-ticket share, promotion nights, loan-amount, dividend, concession-price and playoff-price controls exist in Owner Mode")
	assert_true(values.has(180.0), "the ticket price field shows the current price")
	tab.free()


func test_spectator_mode_hides_owner_controls() -> void:
	assert_true(app.on_create_league({"teams": 8, "conferences": 2, "divisions": 1, "free_agents": 10, "seed": "5", "mode": "spectator"}))
	app.on_start_game(app._pending_state.world.teams.ids()[0])
	var tab := app.build_tab("Finances")
	var stack: Array = [tab]
	var found := 0
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is SpinBox:
			found += 1
		stack.append_array(n.get_children())
	assert_eq(found, 0)
	tab.free()


func test_staff_tab_lists_staff() -> void:
	_start_small_game()
	var tab := app.build_tab("Staff")
	var tables := _tables(tab)
	assert_true(tables.size() == 1 and (tables[0] as FcTable).row_count() >= 2, "GM and head coach are listed")
	tab.free()


func test_money_formatting() -> void:
	assert_eq(FcUiTables.money(1500000), "$1.5M")
	assert_eq(FcUiTables.money(-250000), "-$250K")
	assert_eq(FcUiTables.money(2500000000), "$2.50B")
	assert_eq(FcUiTables.money(500), "$500")


func test_player_profile_text() -> void:
	_start_small_game()
	app.on_advance(20)
	var w := app.controller.state.world
	var team: FcTeam = w.teams.get_by_id(app.controller.state.user_team_id)
	var pid: int = team.roster.player_ids[0]
	var text := app.player_profile_text(pid)
	assert_true(w.players.get_by_id(pid).identity.full_name() in text)
	for needle in ["Basketball ratings", "Personality", "Tendencies", "Contract:", "Career", "Overall"]:
		assert_true(needle in text, needle)
	assert_true("Three-Point Shooting" in text and "Loyalty" in text)
	assert_eq(app.player_profile_text(999999), "")
	var roster_tab := app.build_tab("Roster")
	assert_true(roster_tab.get_child_count() == 5, "the roster has its view switch, table, card grid (D-077 M4), a hint line and the buttons row")
	roster_tab.free()


func test_market_tab_lists_free_agents_and_draft() -> void:
	_start_small_game()
	app.controller.start_next_season()
	var tab := app.build_tab("Market")
	assert_true(tab is HBoxContainer and tab.get_child_count() == 2)
	tab.free()


func test_trades_tab_builds_and_a_trade_can_be_proposed() -> void:
	_start_small_game()
	var tab := app.build_tab("Trades")
	assert_true(tab is FcTabPages and tab.get_tab_count() == 2, "an offers page and a propose page")
	tab.free()
	var other := 1 if app.controller.state.user_team_id != 1 else 2
	var r := app.controller.propose_trade(other, [], [], true)
	assert_true(not r["accepted"])


func test_history_tab_builds() -> void:
	_start_small_game()
	app.on_advance(10)
	var tab := app.build_tab("History")
	assert_true(tab is FcTabPages and (tab as FcTabPages).get_tab_count() == FcOwnerHistory.PAGE_NAMES.size(), "the History tab has its sub-pages (Phase 3)")
	assert_true(not _tables(tab).is_empty(), "with the franchise and Hall of Fame tables")
	tab.free()


func test_market_tab_has_a_sign_button_and_signing_works() -> void:
	_start_small_game()
	var tab := app.build_tab("Market")
	var found := false
	var stack: Array = [tab]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Button and n.text == "Sign selected free agent":
			found = true
		stack.append_array(n.get_children())
	assert_true(found)
	tab.free()
	var target: FcPlayer = app.controller.free_agent_market(50).back()["player"]
	var mine: FcTeam = app.controller.state.world.teams.get_by_id(app.controller.state.user_team_id)
	assert_true(app.controller.release_player(mine.roster.player_ids[mine.roster.size() - 1])["released"])
	var r := app.controller.sign_free_agent(target.id)
	assert_true(r["signed"], r["reason"])


func test_table_alignment_follows_the_content() -> void:
	var tree := FcUiTables.table(["Team", "Pct", "Salary", "Note"], [["Hawks", "0.533", "$29.4M", "good"], ["Owls", "0.467", "$2.0M", "bad"]])
	assert_eq(tree.get_column_title_alignment(0), HORIZONTAL_ALIGNMENT_LEFT, "names are left-aligned")
	assert_eq(tree.get_column_title_alignment(1), HORIZONTAL_ALIGNMENT_RIGHT, "numbers are right-aligned")
	assert_eq(tree.get_column_title_alignment(2), HORIZONTAL_ALIGNMENT_RIGHT, "money is right-aligned")
	assert_eq(tree.get_column_title_alignment(3), HORIZONTAL_ALIGNMENT_LEFT, "words are left-aligned")
	tree.free()


func test_every_owner_lever_on_the_finance_and_staff_tabs_has_a_tooltip() -> void:
	_start_small_game()
	var missing: Array = []
	var found := 0
	for tab_name in ["Finances", "Staff"]:
		var stack: Array = [app.build_tab(tab_name)]
		while not stack.is_empty():
			var n: Node = stack.pop_back()
			if n is SpinBox or n is OptionButton or (n is CheckBox) or (n is Button and (n as Button).toggle_mode and (n as Button).theme_type_variation != "TabButton"):   # tab buttons are navigation, not levers
				found += 1
				if (n as Control).tooltip_text == "":
					missing.append(n.get_class())
			stack.append_array(n.get_children())
	assert_true(found >= 15, "the levers are there (%d)" % found)
	assert_eq(missing, [], "every spin box, choice and toggle explains itself")


## D-079 U2/U8: the Owner dashboard builds only the open section (it built all 13 tables on every advance; measured 212 ms to 24 ms
## per rebuild at 30 teams). Opening another section builds that one.
func test_the_owner_dashboard_builds_only_the_open_section() -> void:
	_start_small_game()
	var built := 0
	for i in app._tabs.get_tab_count():
		if app._tabs.is_built(i):
			built += 1
	assert_eq(built, 1, "one section built")
	app._tabs.current_tab = FcApp.TAB_NAMES.find("Finances")
	assert_true(app._tabs.is_built(FcApp.TAB_NAMES.find("Finances")), "opening a section builds it")
	app.on_advance(1)
	built = 0
	for i in app._tabs.get_tab_count():
		if app._tabs.is_built(i):
			built += 1
	assert_eq(built, 1, "after an advance, again only the open section")

extends FcTestCase
## The navigation components of the UI/UX overhaul (D-079 E): FcNavPages (rail or tabs, lazy pages, the FcTabPages reading API, paging
## actions), FcBreadcrumb and FcTopBar. Structure and behaviour only; the look is checked in the pictures.

var host: Control


func before_each() -> void:
	FcUiTheme.build(1)
	FcMotion.reduced = true
	FcUiTokens.touch_mode = false
	host = Control.new()
	host.size = Vector2(1400, 800)
	Engine.get_main_loop().root.add_child(host)


func after_each() -> void:
	FcMotion.reduced = false
	Engine.get_main_loop().root.remove_child(host)
	host.free()


func _label(text: String) -> Label:
	var l := Label.new()
	l.text = text
	return l


func test_nav_pages_keep_the_tab_pages_api() -> void:
	var pages := FcNavPages.new()
	host.add_child(pages)
	pages.add_page(_label("one"), "One", "house", "Team")
	pages.add_page(_label("two"), "Two", "users", "Team")
	pages.add_page(_label("three"), "Three", "", "League")
	assert_eq(pages.get_tab_count(), 3)
	assert_eq(pages.get_tab_title(1), "Two")
	assert_eq(pages.get_tab_title(9), "", "an unknown index has no title")
	assert_eq(pages.current_tab, 0, "the first page is open")
	pages.current_tab = 2
	assert_eq((pages.get_current_tab_control() as Label).text, "three")
	assert_true(not pages.get_current_tab_control().get_parent().get_child(0).visible, "only the open page shows")
	pages.current_tab = 99
	assert_eq(pages.current_tab, 2, "out of range is clamped")


func test_lazy_pages_are_built_only_when_opened_and_only_once() -> void:
	var pages := FcNavPages.new()
	host.add_child(pages)
	var calls := {"n": 0}
	pages.add_page(_label("home"), "Home")
	pages.add_lazy_page("Later", func() -> Control:
		calls["n"] += 1
		return _label("built"))
	assert_true(pages.is_built(0) and not pages.is_built(1), "the lazy page waits")
	assert_eq(calls["n"], 0)
	pages.current_tab = 1
	assert_eq((pages.get_current_tab_control() as Label).text, "built")
	pages.current_tab = 0
	pages.current_tab = 1
	assert_eq(calls["n"], 1, "a lazy page is built once")


func test_the_player_picking_a_page_emits_but_code_does_not() -> void:
	var pages := FcNavPages.new()
	host.add_child(pages)
	pages.add_page(_label("a"), "A")
	pages.add_page(_label("b"), "B")
	var seen: Array = []
	pages.tab_changed.connect(func(i: int) -> void: seen.append(i))
	pages.current_tab = 1
	assert_eq(seen, [], "setting current_tab is quiet")
	pages.tab_button(0).pressed.emit()
	assert_eq(seen, [0], "a press emits the index")
	assert_eq(pages.current_tab, 0)


func test_rail_on_wide_windows_tabs_on_narrow_or_touch() -> void:
	var pages := FcNavPages.new()
	host.add_child(pages)
	pages.add_page(_label("a"), "A", "house", "Group")
	pages.add_page(_label("b"), "B")
	pages.size = Vector2(1300, 700)
	assert_true(pages.rail_visible(), "a wide window shows the rail")
	assert_eq(pages.tab_button(1).name, "Rail_B", "the rail item is the button to click")
	pages.size = Vector2(800, 600)
	assert_true(not pages.rail_visible(), "a narrow window shows the tabs")
	assert_true(pages.tab_button(1) != null and not pages.tab_button(1).name.begins_with("Rail_"))
	pages.nav_layout = "rail"
	assert_true(pages.rail_visible(), "a screen can force the rail")
	FcUiTokens.touch_mode = true
	pages.nav_layout = "auto"
	pages.size = Vector2(1300, 700)
	assert_true(not pages.rail_visible(), "touch layouts always use the tab bar")
	FcUiTokens.touch_mode = false


func test_rail_groups_get_one_caption_each() -> void:
	var pages := FcNavPages.new()
	host.add_child(pages)
	pages.add_page(_label("a"), "A", "", "Franchise")
	pages.add_page(_label("b"), "B", "", "Franchise")
	pages.add_page(_label("c"), "C", "", "Business")
	assert_true(pages.find_child("Group_Franchise", true, false) != null)
	assert_true(pages.find_child("Group_Business", true, false) != null)
	var captions := 0
	for n in pages.find_children("Group_*", "Label", true, false):
		captions += 1
	assert_eq(captions, 2, "one caption per group, not per page")


func test_paging_actions_move_between_sections_and_wrap() -> void:
	var pages := FcNavPages.new()
	host.add_child(pages)
	for t in ["A", "B", "C"]:
		pages.add_page(_label(t), t)
	assert_true(InputMap.has_action(FcNavPages.ACTION_NEXT) and InputMap.has_action(FcNavPages.ACTION_PREV), "the actions exist")
	var next := InputEventAction.new()
	next.action = FcNavPages.ACTION_NEXT
	next.pressed = true
	pages._unhandled_input(next)
	assert_eq(pages.current_tab, 1)
	var prev := InputEventAction.new()
	prev.action = FcNavPages.ACTION_PREV
	prev.pressed = true
	pages._unhandled_input(prev)
	pages._unhandled_input(prev)
	assert_eq(pages.current_tab, 2, "going back from the first wraps to the last")
	var pad_mapped := false
	for e in InputMap.action_get_events(FcNavPages.ACTION_NEXT):
		if e is InputEventJoypadButton and (e as InputEventJoypadButton).button_index == JOY_BUTTON_RIGHT_SHOULDER:
			pad_mapped = true
	assert_true(pad_mapped, "the right shoulder button pages forward")


func test_breadcrumb_links_earlier_steps_and_shows_the_current_one() -> void:
	var hits := {"n": 0}
	var crumb := FcBreadcrumb.new().set_items([["Owner", func() -> void: hits["n"] += 1], ["Houston Sentinels"], ["Finances"]])
	host.add_child(crumb)
	assert_eq(crumb.path_text(), "Owner > Houston Sentinels > Finances")
	var links := crumb.find_children("*", "Button", false, false)
	assert_eq(links.size(), 1, "only steps with an action are links")
	(links[0] as Button).pressed.emit()
	assert_eq(hits["n"], 1)
	crumb.set_current("Staff")
	assert_eq(crumb.path_text(), "Owner > Houston Sentinels > Staff")


func test_top_bar_holds_breadcrumb_status_and_actions() -> void:
	var bar := FcTopBar.new().setup([["Career"], ["Maya Okoro"]], "2026-10-20  ·  Regular season")
	host.add_child(bar)
	bar.add_action(FcButton.make("Play next game", FcButton.Variant.PRIMARY))
	assert_eq(bar.status_text(), "2026-10-20  ·  Regular season")
	assert_eq(bar.actions.get_child_count(), 1)
	assert_eq(bar.breadcrumb.path_text(), "Career > Maya Okoro")
	bar.set_status("")
	assert_true(not bar.find_child("Status", true, false).visible, "an empty status hides")


func test_rail_footer_actions_stay_reachable_in_the_tab_layout() -> void:
	var pages := FcNavPages.new()
	host.add_child(pages)
	pages.add_page(_label("a"), "A")
	var save := FcButton.make("Save")
	pages.rail_footer.add_child(save)
	pages.nav_layout = "rail"
	assert_true(pages.rail_footer.vertical, "a column under the rail")
	assert_true(pages.find_child("Rail", true, false).is_ancestor_of(save))
	pages.nav_layout = "tabs"
	assert_true(not pages.rail_footer.vertical, "a row beside the tabs")
	assert_true(not pages.find_child("Rail", true, false).is_ancestor_of(save), "moved out of the hidden rail")
	assert_true(pages.rail_footer.get_parent().visible, "and its new place is shown")


func test_page_opened_fires_for_code_and_player_changes_alike() -> void:
	var pages := FcNavPages.new()
	host.add_child(pages)
	for t in ["A", "B", "C"]:
		pages.add_page(_label(t), t)
	var seen: Array = []
	pages.page_opened.connect(func(i: int) -> void: seen.append(i))
	pages.current_tab = 2
	pages.tab_button(1).pressed.emit()
	pages.current_tab = 1
	assert_eq(seen, [2, 1], "every real change, from code or a click, and no repeat for the same page")


# --- U7: banner, section header, loading card -----------------------------------------------------------------------------------

func test_a_banner_has_an_icon_per_kind_and_its_actions_work() -> void:
	var hits := {"action": 0, "dismissed": 0}
	var banner := FcBanner.new(FcBanner.Kind.WARNING, "Some content could not be loaded", "The bundled release is used.", "Retry", true)
	banner.action_pressed.connect(func() -> void: hits["action"] += 1)
	banner.dismissed.connect(func() -> void: hits["dismissed"] += 1)
	host.add_child(banner)
	assert_eq(banner.title_label.text, "Some content could not be loaded")
	assert_true(banner.body_label.visible)
	banner.action_button.pressed.emit()
	(banner.find_child("Dismiss", true, false) as Button).pressed.emit()
	assert_eq(hits, {"action": 1, "dismissed": 1})
	var icons := {}
	for k in FcBanner.ICONS:
		icons[FcBanner.ICONS[k]] = true
	assert_eq(icons.size(), 4, "each kind has its own icon, so meaning never rests on colour alone")
	assert_true(FcBanner.tone_color(FcBanner.Kind.ERROR) == FcUiTokens.DANGER)


func test_a_banner_without_body_or_buttons_stays_minimal() -> void:
	var banner := FcBanner.new(FcBanner.Kind.INFO, "Saved.")
	host.add_child(banner)
	assert_true(not banner.body_label.visible and banner.action_button == null and banner.find_child("Dismiss", true, false) == null)


func test_a_section_header_capitalises_and_offers_its_action() -> void:
	var hits := {"n": 0}
	var header := FcSectionHeader.new("Saved games", "See all", func() -> void: hits["n"] += 1)
	host.add_child(header)
	assert_eq(header.text(), "SAVED GAMES")
	assert_true(header.find_child("Rule", true, false) != null)
	header.action_button.pressed.emit()
	assert_eq(hits["n"], 1)


func test_the_loading_card_shows_a_tip_from_the_data_file() -> void:
	var tips := FcLoadingOverlay.load_tips()
	assert_true(tips.size() >= 4, "the tips file has tips")
	var overlay := FcLoadingOverlay.new("Simulating the season...", 2)
	host.add_child(overlay)
	assert_eq(overlay.tip_label.text, "Tip: " + str(tips[2]))
	assert_true(overlay.find_child("LoadingCard", true, false) != null)
	assert_eq(overlay.loading.message_label.text, "Simulating the season...")
	overlay.free()


# --- U8: motion and performance --------------------------------------------------------------------------------------------------

func test_kpi_numbers_are_parsed_for_counting_and_other_text_is_left_alone() -> void:
	assert_eq(FcKpiStrip.number_parts("$40.0M"), {"prefix": "$", "value": 40.0, "decimals": 1, "commas": false, "suffix": "M"})
	assert_eq(FcKpiStrip.number_parts("2,000")["value"], 2000.0)
	assert_true(FcKpiStrip.number_parts("2,000")["commas"])
	assert_eq(FcKpiStrip.number_parts("4.3")["decimals"], 1)
	for text in ["11-4", "#4", "W3", "Michael Hargrove", ""]:
		assert_eq(FcKpiStrip.number_parts(text), {}, "'%s' is not counted" % text)
	assert_eq(FcKpiStrip.format_number(12500.0, 0, true), "12,500")
	assert_eq(FcKpiStrip.format_number(-1234.5, 1, true), "-1,234.5")


func test_with_reduced_motion_nothing_is_left_faded_or_counting() -> void:
	var strip := FcKpiStrip.new()
	host.add_child(strip)
	strip.set_items([{"label": "Cash", "value": "$40.0M"}])
	strip.count_up()
	var panel := FcPanel.new("A")
	host.add_child(panel)
	FcMotion.stagger([panel])
	assert_eq((strip.get_child(0) as FcStatTile).value_node.text, "$40.0M", "reduced motion: the value is final at once")
	assert_eq(panel.modulate.a, 1.0, "reduced motion: no panel starts invisible")


func test_stagger_skips_nodes_that_never_reach_the_tree() -> void:
	FcMotion.reduced = false
	var loose := FcPanel.new("Loose")
	FcMotion.stagger([loose])
	await Engine.get_main_loop().process_frame
	assert_eq(loose.modulate.a, 1.0, "a panel outside the tree is never hidden")
	loose.free()
	FcMotion.reduced = true

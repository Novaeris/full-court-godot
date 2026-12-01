extends FcLiveTestCase
## The keyboard and controller walk-through of the UI/UX overhaul (D-079 U9), with real input events pushed into a 1280 x 800 screen:
## the main menu opens with focus on a button (Enter plays at once), Tab moves focus, Ctrl+Tab and the gamepad shoulder buttons page
## through the Owner sections, the breadcrumb follows, Escape goes back (closing a dialog first, then asking before leaving the game),
## and the Career hub pages the same way. A gamepad and a screen reader on real hardware are still a person's check (DEVICE_VALIDATION.md).

const PREFS := "user://test_preferences_live_keys.cfg"
const SAVES := "user://test_saves_live_keys"

var app: FcApp
var _screen: SubViewport


func before_each() -> void:
	super.before_each()
	_screen = SubViewport.new()
	_screen.size = Vector2i(1280, 800)
	host.add_child(_screen)
	DirAccess.remove_absolute(PREFS)
	FcSafeFile.remove_tree(SAVES)
	app = FcApp.new()
	app.preferences = FcPreferences.new(PREFS)
	app.preferences.tutorial_done = true
	app.preferences.layout_override = "desktop"
	app.saves = FcSaveManager.new(SAVES)
	_screen.add_child(app)
	app.setup()
	await frames(3)


func after_each() -> void:
	super.after_each()
	DirAccess.remove_absolute(PREFS)
	DirAccess.remove_absolute("user://test_ui_state_live_keys.cfg")
	FcSafeFile.remove_tree(SAVES)


func _key(code: Key, ctrl: bool = false, shift: bool = false) -> void:
	for pressed in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.ctrl_pressed = ctrl
		e.shift_pressed = shift
		e.pressed = pressed
		_screen.push_input(e)
	await frames(2)


func _pad(button: JoyButton) -> void:
	for pressed in [true, false]:
		var e := InputEventJoypadButton.new()
		e.button_index = button
		e.pressed = pressed
		_screen.push_input(e)
	await frames(2)


func _start_owner() -> void:
	app.on_create_league({"teams": 8, "conferences": 2, "divisions": 1, "free_agents": 10, "seed": "3", "name": "Keys"})
	app.on_start_game(app._pending_state.world.teams.ids()[0])
	await frames(3)


func _crumb() -> String:
	var bar := app.find_child("TopBar", true, false) as FcTopBar
	return bar.breadcrumb.path_text() if bar != null else ""


func test_the_main_menu_starts_with_focus_on_a_button_and_tab_moves_it() -> void:
	await frames(2)
	var focused := _screen.gui_get_focus_owner()
	assert_true(focused is Button, "a button holds focus when the menu opens")
	assert_eq(focused, FcMainMenu.first_focus(app._menu), "Owner Mode's button without a save")
	await _key(KEY_TAB)
	var next := _screen.gui_get_focus_owner()
	assert_true(next is Control and next != focused, "Tab moves focus to another control")


func test_ctrl_tab_and_shoulder_buttons_page_owner_sections_and_the_breadcrumb_follows() -> void:
	await _start_owner()
	assert_eq(app._tabs.current_tab, 0)
	assert_eq(_crumb().get_slice(" > ", 2), "Overview")
	await _key(KEY_TAB, true)
	assert_eq(app._tabs.current_tab, 1, "Ctrl+Tab: the next section")
	assert_eq(_crumb().get_slice(" > ", 2), FcApp.TAB_NAMES[1], "the breadcrumb follows")
	await _key(KEY_PAGEDOWN, true)
	assert_eq(app._tabs.current_tab, 2, "Ctrl+PageDown: the next section")
	await _key(KEY_TAB, true, true)
	assert_eq(app._tabs.current_tab, 1, "Ctrl+Shift+Tab: back one")
	await _pad(JOY_BUTTON_RIGHT_SHOULDER)
	assert_eq(app._tabs.current_tab, 2, "the right shoulder button pages forward")
	await _pad(JOY_BUTTON_LEFT_SHOULDER)
	await _pad(JOY_BUTTON_LEFT_SHOULDER)
	await _pad(JOY_BUTTON_LEFT_SHOULDER)
	assert_eq(app._tabs.current_tab, FcApp.TAB_NAMES.size() - 1, "and back past the first section to the last")
	var focused := _screen.gui_get_focus_owner()
	assert_eq(focused, app._tabs.tab_button(app._tabs.current_tab), "the open section's rail item holds focus, so Enter and arrows continue from there")


func test_escape_closes_a_dialog_first_then_asks_before_leaving_the_game() -> void:
	await _start_owner()
	app.host.modals.confirm("A question", "SAMPLE", func() -> void: pass)
	await frames(2)
	assert_eq(app.host.modals.count(), 1)
	await _key(KEY_ESCAPE)
	assert_eq(app.host.modals.count(), 0, "Escape closes the dialog on top")
	assert_true(app.controller != null, "and nothing else")
	await _key(KEY_ESCAPE)
	assert_eq(app.host.modals.count(), 1, "on the dashboard Escape asks before leaving for the main menu")


func test_the_career_hub_pages_the_same_way() -> void:
	var spec := FcPlayerBuild.default_spec("two_way_wing", 3, app._defs)
	spec["first_name"] = "Maya"
	spec["last_name"] = "Okoro"
	assert_true(app.on_create_career(spec, 4))
	await frames(3)
	var sections := app.find_child("CareerSections", true, false) as FcNavPages
	assert_true(sections != null)
	var start: int = sections.current_tab
	await _key(KEY_TAB, true)
	assert_eq(sections.current_tab, (start + 1) % sections.get_tab_count(), "Ctrl+Tab moves to the next Career section")
	assert_eq(app._last_career_tab, sections.current_tab, "and the hub remembers it")

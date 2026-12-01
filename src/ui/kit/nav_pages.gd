class_name FcNavPages
extends VBoxContainer
## A mode's sections with persistent navigation (D-079 E): a grouped side rail with icons on a wide window, the shared tab bar on a narrow
## or touch one. The same pages, the same order and the same reading API as FcTabPages (`current_tab`, `get_tab_count`, `get_tab_title`,
## `get_current_tab_control`, `tab_button`, `tab_changed`), so screens, tests and click tools that used FcTabPages keep working.
## Pages can be LAZY: add_lazy_page() stores a builder and the page is built the first time it is opened, so a screen with thirteen
## sections builds one table instead of thirteen each time it is shown (docs/roadmap/ui-ux-overhaul.md, gap 8).
## Paging: Ctrl+Tab / Ctrl+Shift+Tab, Ctrl+PageDown / Ctrl+PageUp and the gamepad shoulder buttons move to the next or previous section.
## Slots: `rail_header` (above the rail items), `rail_footer` (below them) and `content_top` (above the open page) take any controls.

signal tab_changed(index: int)
## Emitted whenever the open page changes, by the player or by code (a breadcrumb follows this one; tab_changed is the player's choice only).
signal page_opened(index: int)

## Below this width the rail gives way to the tab bar (Owner and Career stay usable at 800x600).
const RAIL_MIN_WIDTH := 980.0
const RAIL_WIDTH := 212
const ACTION_NEXT := "fc_page_next"
const ACTION_PREV := "fc_page_prev"

## "auto" (rail when wide enough and not touch), "rail" or "tabs".
var nav_layout: String = "auto":
	set(value):
		nav_layout = value
		_update_layout()
var current_tab: int = 0:
	set(value):
		open(value)
	get:
		return _current
var rail_header := VBoxContainer.new()
## Below the rail items on a wide window; beside the tab bar (as a row) on a narrow one, so its actions are never hidden.
var rail_footer := BoxContainer.new()
var content_top := VBoxContainer.new()

var _tabs := FcTabBar.new()
var _tab_row := HBoxContainer.new()
var _rail_box := VBoxContainer.new()
## The rail's outer column: the scrolling items above, the footer pinned below them (so Save and Main Menu never scroll out of sight).
var _rail_column := VBoxContainer.new()
var _split := HBoxContainer.new()
var _rail := PanelContainer.new()
var _rail_items := VBoxContainer.new()
var _area := FcPanel.new("", FcPanel.Variant.SURFACE)
var _group := ButtonGroup.new()
## One entry per page: {title, icon, group, builder (Callable), page (Control or null), button (Button)}.
var _entries: Array[Dictionary] = []
var _current: int = 0
var _rail_on: bool = false


func _init() -> void:
	ensure_actions()
	add_theme_constant_override("separation", FcUiTokens.SPACE_2)
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tabs.tab_selected.connect(func(id: String) -> void: open(int(id), true))
	_tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_row.add_theme_constant_override("separation", FcUiTokens.SPACE_2)
	_tab_row.add_child(_tabs)
	add_child(_tab_row)
	_split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_split.add_theme_constant_override("separation", FcUiTokens.SPACE_4)
	add_child(_split)
	_rail.theme_type_variation = "RailPanel"
	_rail.custom_minimum_size.x = RAIL_WIDTH
	_rail.name = "Rail"
	var rail_scroll := ScrollContainer.new()
	rail_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var rail_box := _rail_box
	rail_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rail_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rail_box.add_theme_constant_override("separation", FcUiTokens.SPACE_3)
	rail_header.add_theme_constant_override("separation", FcUiTokens.SPACE_1)
	_rail_items.add_theme_constant_override("separation", 2)
	_rail_items.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rail_footer.add_theme_constant_override("separation", 2)
	rail_footer.vertical = true
	rail_footer.name = "RailFooter"
	rail_box.add_child(rail_header)
	rail_box.add_child(_rail_items)
	rail_scroll.add_child(rail_box)
	rail_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_rail_column.add_theme_constant_override("separation", FcUiTokens.SPACE_3)
	_rail_column.add_child(rail_scroll)
	_rail_column.add_child(rail_footer)
	_rail.add_child(_rail_column)
	_split.add_child(_rail)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", FcUiTokens.SPACE_3)
	content_top.add_theme_constant_override("separation", FcUiTokens.SPACE_2)
	column.add_child(content_top)
	_area.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_area.body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_area.name = "PageArea"
	column.add_child(_area)
	_split.add_child(column)
	_update_layout()


## Registers the paging actions once (they live in code so the project file and its tests stay unchanged).
static func ensure_actions() -> void:
	if InputMap.has_action(ACTION_NEXT):
		return
	InputMap.add_action(ACTION_NEXT)
	InputMap.add_action(ACTION_PREV)
	for pair in [[ACTION_NEXT, KEY_TAB, false, JOY_BUTTON_RIGHT_SHOULDER, KEY_PAGEDOWN], [ACTION_PREV, KEY_TAB, true, JOY_BUTTON_LEFT_SHOULDER, KEY_PAGEUP]]:
		var key := InputEventKey.new()
		key.keycode = pair[1]
		key.ctrl_pressed = true
		key.shift_pressed = pair[2]
		InputMap.action_add_event(pair[0], key)
		var page_key := InputEventKey.new()
		page_key.keycode = pair[4]
		page_key.ctrl_pressed = true
		InputMap.action_add_event(pair[0], page_key)
		var pad := InputEventJoypadButton.new()
		pad.button_index = pair[3]
		InputMap.action_add_event(pair[0], pad)


## Adds a page that already exists. `icon` is a Lucide name; `group` is the rail section caption it sits under ("" for none).
func add_page(page: Control, title: String, icon: String = "", group: String = "") -> void:
	_add_entry(title, icon, group, Callable(), page)


## Adds a page built by `builder` (a Callable returning a Control) the first time it is opened.
func add_lazy_page(title: String, builder: Callable, icon: String = "", group: String = "") -> void:
	_add_entry(title, icon, group, builder, null)


## Opens page `index` (clamped), building it first if needed. Emits tab_changed only when the player picked it.
func open(index: int, from_player: bool = false) -> void:
	if _entries.is_empty():
		_current = 0
		return
	index = clampi(index, 0, _entries.size() - 1)
	var changed := index != _current
	_current = index
	var page := _ensure(index)
	for i in _entries.size():
		var p: Control = _entries[i]["page"]
		if p != null:
			p.visible = i == _current
	_tabs.select(str(_current))
	for i in _entries.size():
		(_entries[i]["button"] as Button).set_pressed_no_signal(i == _current)
	if changed:
		page_opened.emit(_current)
	if changed and from_player:
		FcMotion.fade_in(page, FcUiTokens.DUR_FAST)
		tab_changed.emit(_current)


func get_tab_count() -> int:
	return _entries.size()


func get_tab_title(index: int) -> String:
	return str(_entries[index]["title"]) if index >= 0 and index < _entries.size() else ""


## The open page (built now if it was lazy).
func get_current_tab_control() -> Control:
	return _ensure(_current) if _current < _entries.size() else null


## True when page `index` has been built (lazy pages are not, until opened).
func is_built(index: int) -> bool:
	return index >= 0 and index < _entries.size() and _entries[index]["page"] != null


## The button that opens page `index` in the current layout: the rail item when the rail shows, otherwise the tab.
func tab_button(index: int) -> Button:
	if index < 0 or index >= _entries.size():
		return null
	_update_layout()
	return _entries[index]["button"] if _rail_on else _tabs.button_for(str(index))


## True when the side rail is showing (false: the tab bar).
func rail_visible() -> bool:
	_update_layout()
	return _rail_on


func _add_entry(title: String, icon: String, group: String, builder: Callable, page: Control) -> void:
	var index := _entries.size()
	if group != "" and (index == 0 or str(_entries[index - 1]["group"]) != group):
		var caption := FcUiTables.label(group.to_upper(), FcUiTokens.TYPE_MICRO)
		caption.theme_type_variation = "CaptionLabel"
		caption.name = "Group_" + group
		if index > 0:
			var gap := Control.new()
			gap.custom_minimum_size.y = FcUiTokens.SPACE_2
			_rail_items.add_child(gap)
		_rail_items.add_child(caption)
	var b := Button.new()
	b.text = title
	b.toggle_mode = true
	b.button_group = _group
	b.theme_type_variation = "RailButton"
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.focus_mode = Control.FOCUS_ALL
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.custom_minimum_size.y = FcUiTokens.min_target() + 4
	b.icon = FcUiIcons.texture(icon)
	b.name = "Rail_" + title
	b.pressed.connect(func() -> void: open(index, true))
	_rail_items.add_child(b)
	_entries.append({"title": title, "icon": icon, "group": group, "builder": builder, "page": null, "button": b})
	if page != null:
		_place(index, page)
	var list: Array = []
	for i in _entries.size():
		list.append([str(i), _entries[i]["title"]])
	_tabs.set_tabs(list, str(_current))
	b.set_pressed_no_signal(index == _current)


func _ensure(index: int) -> Control:
	var entry: Dictionary = _entries[index]
	if entry["page"] == null:
		var builder: Callable = entry["builder"]
		var page: Control = builder.call() if builder.is_valid() else Control.new()
		_place(index, page)
	return entry["page"]


func _place(index: int, page: Control) -> void:
	var entry: Dictionary = _entries[index]
	page.name = str(entry["title"])
	FcTabPages.wrap_long_labels(page)
	page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	entry["page"] = page
	_area.body.add_child(page)
	page.visible = index == _current


func _update_layout() -> void:
	var on := nav_layout == "rail"
	if nav_layout == "auto":
		on = not FcUiTokens.touch_mode and size.x >= RAIL_MIN_WIDTH
	_rail_on = on
	_rail.visible = on
	_tab_row.visible = not on
	var home: Node = _rail_column if on else _tab_row
	if rail_footer.get_parent() != home:
		if rail_footer.get_parent() != null:
			rail_footer.get_parent().remove_child(rail_footer)
		home.add_child(rail_footer)
	rail_footer.vertical = on


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		var was := _rail_on
		_update_layout()
		if was != _rail_on:
			_tabs.select(str(_current))


func _unhandled_input(event: InputEvent) -> void:
	if _entries.size() < 2 or event.is_echo() or (is_inside_tree() and not is_visible_in_tree()):
		return
	var step := 0
	if event.is_action_pressed(ACTION_NEXT, false, true):
		step = 1
	elif event.is_action_pressed(ACTION_PREV, false, true):
		step = -1
	if step == 0:
		return
	open(posmod(_current + step, _entries.size()), true)
	var b := tab_button(_current)
	if b != null and b.is_visible_in_tree():
		b.grab_focus()
	if get_viewport() != null:
		get_viewport().set_input_as_handled()

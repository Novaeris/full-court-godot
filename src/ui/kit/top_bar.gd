class_name FcTopBar
extends PanelContainer
## The persistent bar along the top of a mode's screens (D-079 E): the breadcrumb on the left, a status line (date, phase, currency)
## in the middle and the screen's main actions on the right. It is the same bar in Owner, Career and Dynasty, so the player always
## finds "where am I" and "what can I do now" in the same place. Actions wrap onto a second line on a narrow window.

const ACTIONS_MIN_WIDTH := 420

var breadcrumb := FcBreadcrumb.new()
var actions := HFlowContainer.new()
var _status := Label.new()


func _init() -> void:
	theme_type_variation = "TopBarPanel"
	name = "TopBar"
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", FcUiTokens.SPACE_4)
	row.add_theme_constant_override("v_separation", FcUiTokens.SPACE_2)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 0)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_child(breadcrumb)
	_status.theme_type_variation = "MutedLabel"
	_status.add_theme_font_size_override("font_size", FcUiTokens.fs(FcUiTokens.TYPE_SMALL))
	_status.name = "Status"
	left.add_child(_status)
	row.add_child(left)
	actions.add_theme_constant_override("h_separation", FcUiTokens.SPACE_1 + 2)
	actions.add_theme_constant_override("v_separation", FcUiTokens.SPACE_1 + 2)
	actions.name = "TopActions"
	actions.alignment = FlowContainer.ALIGNMENT_END
	actions.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# wide enough for a row of buttons: on a narrow window the whole group moves below the breadcrumb instead of stacking one per line
	row.add_child(actions)
	add_child(row)


## Sets the breadcrumb items ([label] or [label, Callable]) and the status line. Returns self for chaining.
func setup(crumbs: Array, status: String = "") -> FcTopBar:
	breadcrumb.set_items(crumbs)
	set_status(status)
	return self


func set_status(text: String) -> void:
	_status.text = text
	_status.visible = text != ""


func status_text() -> String:
	return _status.text


## Adds an action control (usually an FcButton) at the right end and returns it. The action area reserves the width its buttons need, up
## to ACTIONS_MIN_WIDTH (a single Save and exit does not make the bar 420 px wide).
func add_action(control: Control) -> Control:
	actions.add_child(control)
	var need := 0.0
	for c in actions.get_children():
		need += (c as Control).get_combined_minimum_size().x + FcUiTokens.SPACE_1 + 2
	actions.custom_minimum_size.x = minf(ACTIONS_MIN_WIDTH, need)
	return control

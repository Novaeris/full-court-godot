class_name FcBanner
extends PanelContainer
## An inline notification that stays on the page until it is dealt with (D-079 U7), unlike a toast that fades: a content problem on the
## main menu, a decision that is waiting, a warning about an action. Four kinds, each with its own icon and edge colour, so the meaning
## never rests on colour alone. Optional: an action button (the fix) and a dismiss button (emits `dismissed`, then fades out).

signal dismissed
signal action_pressed

enum Kind { INFO, SUCCESS, WARNING, ERROR }

const ICONS := {Kind.INFO: "info", Kind.SUCCESS: "circle-check", Kind.WARNING: "triangle-alert", Kind.ERROR: "circle-alert"}

var kind: Kind = Kind.INFO
var title_label: Label
var body_label: Label
var action_button: FcButton = null


## `action_text` adds a button that emits action_pressed; `can_dismiss` adds a close button.
func _init(banner_kind: Kind = Kind.INFO, title: String = "", body: String = "", action_text: String = "", can_dismiss: bool = false) -> void:
	kind = banner_kind
	name = "Banner"
	var tone := tone_color(banner_kind)
	var box := StyleBoxFlat.new()
	box.bg_color = FcUiTokens.SURFACE_RAISED
	box.border_color = tone
	box.border_width_left = 4
	box.set_corner_radius_all(FcUiTokens.RADIUS_PANEL)
	box.content_margin_left = FcUiTokens.SPACE_4
	box.content_margin_right = FcUiTokens.SPACE_3
	box.content_margin_top = FcUiTokens.SPACE_3
	box.content_margin_bottom = FcUiTokens.SPACE_3
	add_theme_stylebox_override("panel", FcUiTokens.elevate(box, 1))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", FcUiTokens.SPACE_3)
	add_child(row)
	var icon := FcUiIcons.rect(ICONS[banner_kind], tone, 22)
	icon.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(icon)
	var words := VBoxContainer.new()
	words.add_theme_constant_override("separation", 2)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_label = FcUiTables.label(title, FcUiTokens.TYPE_BODY, true)
	title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title_label.visible = title != ""
	words.add_child(title_label)
	body_label = FcUiTables.label(body, FcUiTokens.TYPE_SMALL)
	body_label.theme_type_variation = "MutedLabel"
	body_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body_label.visible = body != ""
	words.add_child(body_label)
	row.add_child(words)
	if action_text != "":
		action_button = FcButton.make(action_text, FcButton.Variant.SECONDARY, func() -> void: action_pressed.emit())
		action_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(action_button)
	if can_dismiss:
		var close := FcButton.icon_only("x", "Dismiss", dismiss)
		close.name = "Dismiss"
		close.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		row.add_child(close)


## The edge and icon colour of a kind.
static func tone_color(banner_kind: Kind) -> Color:
	match banner_kind:
		Kind.SUCCESS:
			return FcUiTokens.SUCCESS
		Kind.WARNING:
			return FcUiTokens.WARNING
		Kind.ERROR:
			return FcUiTokens.DANGER
	return FcUiTokens.INFO


## Closes the banner: emits dismissed and fades it out (instant with reduced motion), then frees it.
func dismiss() -> void:
	dismissed.emit()
	FcMotion.fade_out(self, FcUiTokens.DUR_FAST, true)

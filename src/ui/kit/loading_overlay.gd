class_name FcLoadingOverlay
extends ColorRect
## A dim layer with a loading card over a screen, for work that takes a moment (simulating a season, loading a save). It blocks
## clicks while shown. Use show_on(parent, message) and dismiss(). Phase 3 uses it for long actions (the work is deferred one
## frame so the overlay is drawn first). Since D-079 U7 the card carries the Full Court mark, the spinner and message, and a short
## gameplay tip from data/ui/loading_tips.json (true of the current build).

const TIPS_FILE := "res://data/ui/loading_tips.json"

var loading: FcLoading
var tip_label: Label


func _init(message: String = "Loading...", tip_index: int = -1) -> void:
	color = FcUiTokens.SCRIM
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var card := PanelContainer.new()
	card.theme_type_variation = "ModalPanel"
	card.custom_minimum_size.x = 360
	card.name = "LoadingCard"
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", FcUiTokens.SPACE_3)
	var logo := FcBrand.logo(FcBrand.FULL_COURT, 180, "FULL COURT")
	logo.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(logo)
	loading = FcLoading.new(message)
	loading.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(loading)
	var tips := load_tips()
	tip_label = FcUiTables.label("", FcUiTokens.TYPE_SMALL)
	tip_label.theme_type_variation = "MutedLabel"
	tip_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tip_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tip_label.custom_minimum_size.x = 320
	if not tips.is_empty():
		var i := tip_index if tip_index >= 0 else int(Time.get_ticks_msec() / 1000) % tips.size()   # presentation only, never game state
		tip_label.text = "Tip: " + str(tips[posmod(i, tips.size())])
	tip_label.visible = tip_label.text != ""
	column.add_child(tip_label)
	card.add_child(column)
	center.add_child(card)


## The tips from the data file ([] when it is missing or broken: the card simply shows no tip).
static func load_tips() -> Array:
	var text := FileAccess.get_file_as_string(TIPS_FILE)
	var parsed: Variant = JSON.parse_string(text) if text != "" else null
	if parsed is Dictionary and (parsed as Dictionary).get("tips") is Array:
		return parsed["tips"]
	return []


static func show_on(parent: Node, message: String = "Loading...") -> FcLoadingOverlay:
	var o := FcLoadingOverlay.new(message)
	parent.add_child(o)
	FcMotion.fade_in(o, FcUiTokens.DUR_FAST)
	return o


func dismiss() -> void:
	FcMotion.fade_out(self, FcUiTokens.DUR_FAST, true)

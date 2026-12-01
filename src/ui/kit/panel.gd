class_name FcPanel
extends PanelContainer
## A surface that groups content. Variants: SURFACE (default), RAISED (lifted, with a soft shadow), FLAT (no border, for nesting),
## MODAL (the dialog surface). It always holds one VBox, `body`: add children there. An optional title becomes a heading row.

enum Variant { SURFACE, RAISED, FLAT, MODAL }

const VARIATIONS := {Variant.SURFACE: "", Variant.RAISED: "RaisedPanel", Variant.FLAT: "FlatPanel", Variant.MODAL: "ModalPanel"}

var body: VBoxContainer
var _title: Label


func _init(title_text: String = "", panel_variant: Variant = Variant.SURFACE) -> void:
	theme_type_variation = VARIATIONS[panel_variant]
	body = VBoxContainer.new()
	body.add_theme_constant_override("separation", FcUiTokens.SPACE_2)
	add_child(body)
	if title_text != "":
		set_title(title_text)


## Marks the panel with a coloured bar along its top edge (a mode card, a featured item). Built from tokens, so it works before the
## panel is in the tree.
func set_accent(color: Color) -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = FcUiTokens.SURFACE_RAISED
	box.border_color = color
	box.border_width_top = 4
	box.set_corner_radius_all(FcUiTokens.RADIUS_PANEL)
	box.content_margin_left = 16
	box.content_margin_right = 16
	box.content_margin_top = 14
	box.content_margin_bottom = 14
	FcUiTokens.elevate(box, 1)
	add_theme_stylebox_override("panel", box)


## The title row: a short bar in the skin's accent colour beside white display type (D-079 D), so titles organise a screen without
## every panel shouting in gold.
func set_title(title_text: String) -> void:
	if _title == null:
		var row := HBoxContainer.new()
		row.name = "TitleRow"
		row.add_theme_constant_override("separation", FcUiTokens.SPACE_2)
		var bar := ColorRect.new()
		bar.name = "AccentBar"
		bar.color = FcUiTheme.accent
		bar.custom_minimum_size = Vector2(3, 0)
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(bar)
		_title = FcUiTables.label(title_text, FcUiTokens.TYPE_H3, true)
		_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(_title)
		body.add_child(row)
		body.move_child(row, 0)
	_title.text = title_text


## The title text ("" when the panel has none).
func title_text() -> String:
	return _title.text if _title != null else ""


## Adds a child to the body and returns it (so it can be chained).
func add(child: Control) -> Control:
	body.add_child(child)
	return child

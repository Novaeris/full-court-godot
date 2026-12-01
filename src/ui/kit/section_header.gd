class_name FcSectionHeader
extends HBoxContainer
## The heading of a part of a page that is not a panel (D-079 U7): a small capitalised caption, a thin rule that runs to the edge, and an
## optional quiet action at the end ("See all", "Edit lineup"). It separates the parts of a long page (the main menu's New game and Saved
## games) without boxing everything in panels.

var caption: Label
var action_button: FcButton = null


func _init(text: String = "", action_text: String = "", on_action: Callable = Callable()) -> void:
	add_theme_constant_override("separation", FcUiTokens.SPACE_3)
	name = "SectionHeader"
	caption = FcUiTables.label(text.to_upper(), FcUiTokens.TYPE_SMALL)
	caption.theme_type_variation = "CaptionLabel"
	caption.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	add_child(caption)
	var rule := ColorRect.new()
	rule.name = "Rule"
	rule.color = FcUiTokens.BORDER
	rule.custom_minimum_size = Vector2(16, 1)
	rule.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rule.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(rule)
	if action_text != "":
		action_button = FcButton.make(action_text, FcButton.Variant.GHOST, on_action, "chevron-right")
		add_child(action_button)


## The caption as written (before capitalising), for tests and screen readers.
func text() -> String:
	return caption.text

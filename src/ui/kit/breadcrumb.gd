class_name FcBreadcrumb
extends HBoxContainer
## Where the player is: "Owner  >  Houston Sentinels  >  Finances". Earlier steps that have an action are quiet links; the last step
## is the current place in strong text. Items are [label] or [label, Callable]. Part of the persistent navigation (D-079 E).

var _labels: Array[String] = []


func _init() -> void:
	add_theme_constant_override("separation", FcUiTokens.SPACE_1)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Replaces the trail.
func set_items(items: Array) -> FcBreadcrumb:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	_labels.clear()
	for i in items.size():
		var item: Array = items[i] if items[i] is Array else [str(items[i])]
		var text := str(item[0])
		_labels.append(text)
		var last := i == items.size() - 1
		if i > 0:
			add_child(FcUiIcons.rect("chevron-right", FcUiTokens.TEXT_DISABLED, 14))
		var action: Callable = item[1] if item.size() > 1 and item[1] is Callable else Callable()
		if not last and action.is_valid():
			var link := Button.new()
			link.text = text
			link.flat = true
			link.theme_type_variation = "CrumbButton"
			link.focus_mode = Control.FOCUS_ALL
			link.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			link.pressed.connect(action)
			add_child(link)
		else:
			var label := FcUiTables.label(text, FcUiTokens.TYPE_SMALL if not last else FcUiTokens.TYPE_BODY, last)
			label.theme_type_variation = "MutedLabel" if not last else "CrumbCurrentLabel"
			label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			add_child(label)
	return self


## Replaces only the last step (the current section), keeping the rest.
func set_current(text: String) -> void:
	if _labels.is_empty():
		return
	_labels[_labels.size() - 1] = text
	var last := get_child(get_child_count() - 1)
	if last is Label:
		(last as Label).text = text


## The trail as plain text, for tests and screen readers.
func path_text() -> String:
	return " > ".join(_labels)

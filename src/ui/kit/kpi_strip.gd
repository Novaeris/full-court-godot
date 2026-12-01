class_name FcKpiStrip
extends HFlowContainer
## The Franchise dashboard's row of key numbers (cash, record, payroll, attendance): each an FcStatTile with an accent bar. Wraps to
## the width available, so it stays usable in a small window. Items are {label, value, delta (optional)}.


func _init() -> void:
	add_theme_constant_override("h_separation", FcUiTokens.SPACE_3)
	add_theme_constant_override("v_separation", FcUiTokens.SPACE_3)


func set_items(items: Array) -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	for item in items:
		var tile := FcStatTile.make(str(item.get("label", "")), str(item.get("value", "")), str(item.get("delta", "")), true)
		tile.custom_minimum_size.x = 150
		add_child(tile)


func tile_count() -> int:
	return get_child_count()


## Counts each tile's number up from zero once the strip is on screen (D-079 G): "$40.0M", "2,000", "4.3", "63" count; text such as
## "11-4" or "#4" stays as it is. Instant with reduced motion (FcMotion). The final text is always exactly the value given.
func count_up(seconds: float = 0.6) -> void:
	if FcMotion.reduced:
		return
	var run := func() -> void:
		for c in get_children():
			var tile := c as FcStatTile
			if tile == null or not tile.is_inside_tree():
				continue
			var parts := number_parts(tile.value_node.text)
			if parts.is_empty():
				continue
			var final_text := tile.value_node.text
			var decimals := int(parts["decimals"])
			var commas := bool(parts["commas"])
			var shown := func(v: float) -> void:
				tile.value_node.text = final_text if is_equal_approx(v, float(parts["value"])) else str(parts["prefix"]) + format_number(v, decimals, commas) + str(parts["suffix"])
			var tw := tile.create_tween()
			tw.tween_method(shown, 0.0, float(parts["value"]), seconds).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	run.call_deferred()


## {"prefix", "value", "decimals", "commas", "suffix"} for a value like "$40.0M", "2,000" or "4.3"; {} when the text is not one number.
static func number_parts(text: String) -> Dictionary:
	var re := RegEx.new()
	re.compile("^([$]?)(-?[0-9][0-9,]*(?:[.][0-9]+)?)([MK%]?)$")
	var m := re.search(text.strip_edges())
	if m == null:
		return {}
	var digits := m.get_string(2)
	var dot := digits.find(".")
	return {"prefix": m.get_string(1), "value": float(digits.replace(",", "")), "decimals": 0 if dot < 0 else digits.length() - dot - 1,
		"commas": digits.contains(","), "suffix": m.get_string(3)}


## A number with the given decimals, and thousands commas when asked.
static func format_number(value: float, decimals: int, commas: bool) -> String:
	var text := ("%." + str(decimals) + "f") % value
	if not commas:
		return text
	var whole := text.get_slice(".", 0)
	var rest := text.substr(whole.length())
	var negative := whole.begins_with("-")
	whole = whole.trim_prefix("-")
	var out := ""
	while whole.length() > 3:
		out = "," + whole.substr(whole.length() - 3) + out
		whole = whole.substr(0, whole.length() - 3)
	return ("-" if negative else "") + whole + out + rest

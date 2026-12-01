class_name FcCareerHub
extends RefCounted
## The Career hub's full card: the attribute-group radar and every attribute with its ceiling. Only values the career rules compute are
## shown. The hero strip and the dashboard panels above it are FcCareerDashboard (D-079 U4).

## The Card tab: a radar of the attribute groups (now, with what the player can reach) beside the grouped tables.
static func card_tab(card: Dictionary) -> Control:
	var box := HFlowContainer.new()
	box.add_theme_constant_override("h_separation", FcUiTokens.SPACE_4)
	box.add_theme_constant_override("v_separation", FcUiTokens.SPACE_4)
	var names: Array = []
	var now: Array = []
	var reach: Array = []
	for group in card["groups"]:
		var total_now := 0.0
		var total_reach := 0.0
		var count := 0
		for r in group["rows"]:
			total_now += float(r[1])
			total_reach += float(r[2])
			count += 1
		if count > 0:
			names.append(str(group["name"]))
			now.append(total_now / count)
			reach.append(total_reach / count)
	if names.size() >= 3:
		var panel := FcPanel.new("Attribute groups", FcPanel.Variant.SURFACE)
		panel.add(FcRadar.new(names, now, reach))
		var legend := FcUiTables.label("Filled: now. Gold outline: what you can reach.", FcUiTokens.TYPE_SMALL)
		legend.theme_type_variation = "MutedLabel"
		panel.add(legend)
		box.add_child(panel)
	var tables := HFlowContainer.new()
	tables.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tables.add_theme_constant_override("h_separation", FcUiTokens.SPACE_4)
	tables.add_theme_constant_override("v_separation", FcUiTokens.SPACE_3)
	for group in card["groups"]:
		var rows: Array = []
		for row in group["rows"]:
			rows.append([row[0], row[1], row[2]])
		var part := VBoxContainer.new()
		part.custom_minimum_size.x = 300
		part.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		part.add_child(FcUiTables.label(str(group["name"]), FcUiTokens.TYPE_H3, true))
		part.add_child(FcTable.from_strings(["Attribute", "Now", "Can reach"], rows, [0, 50, 80]))
		tables.add_child(part)
	box.add_child(tables)
	return box

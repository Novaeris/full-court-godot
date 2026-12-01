class_name FcDynastyHub
extends RefCounted
## The Dynasty Mode dashboard (D-079, UI/UX overhaul U5). Dynasty is the card game (no league or season calendar, D-077 K), so its hub
## shows the card game's own systems: the team identity banner (crest from the team colour, name, identity, record and team overall),
## the featured card, what to do next, the wallet, the starting five, collection and season-track progress, open challenges with their
## progress, the packs the player can open now, and recent rewards. Everything comes from FcDynastyController (hub_summary, roster_view,
## collection_rows, challenge_listing, pack_listing); FcDynastyUi supplies the actions (show_tab, show_card_detail) and the choices it
## already made (featured_card, recommended next step). Panels flow, so the hub stacks into one column on a phone.

const CHALLENGES_SHOWN := 3
const STARTERS := 5
const PHONE_BANNER_WIDTH := 300


## Builds the hub for the Dynasty screens object `ui` (FcDynastyUi).
static func build(ui: FcDynastyUi) -> Control:
	var ctl: FcDynastyController = ui.ctl
	var s := ctl.hub_summary()
	var root := VBoxContainer.new()
	root.name = "DynastyHub"
	root.add_theme_constant_override("separation", FcUiTokens.SPACE_4)
	if not s["playable"]:
		root.add_child(ui._onboarding_panel())
	root.add_child(banner(s, ctl.profile()))
	var first := _flow()
	var featured := ui.featured_card()
	if not featured.is_empty():
		first.add_child(_featured_panel(ui, featured))
	first.add_child(_next_panel(ui, s))
	root.add_child(first)
	var second := _flow()
	second.add_child(_starters_panel(ui, ctl))
	second.add_child(_progress_panel(s))
	second.add_child(_challenges_panel(ui, ctl))
	root.add_child(second)
	var third := _flow()
	third.add_child(_packs_panel(ui, ctl))
	third.add_child(_recent_panel(ui, s))
	root.add_child(third)
	FcMotion.stagger(first.get_children() + second.get_children() + third.get_children())
	var note := FcUiTables.label("Content release %s. Card ratings, attributes and badges are static: they never change from playing or duplicates." % s["release_id"], FcUiTokens.TYPE_SMALL)
	note.theme_type_variation = "MutedLabel"
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(note)
	return root


## The team identity banner: the crest drawn from the team colour, the name, its identity, the record and the team overall.
static func banner(s: Dictionary, profile: FcDynastyProfile) -> Control:
	var look := FcTeamLook.resolve(FcTeamLook.subject("dynasty:%s" % profile.profile_id, str(s["team_name"]), str(s["abbreviation"]), "#" + profile.color_hex, "#ffffff"))
	var rec: Dictionary = s["record"]
	var pills: Array = [{"label": "Record", "value": "%d-%d" % [rec["wins"], rec["losses"]]}, {"label": "Team overall", "value": str(s["overall"])}]
	var streak := streak_text(int(rec.get("streak", 0)))
	if streak != "-":
		pills.append({"label": "Streak", "value": streak})
	var identity: Array = s["identity"]
	# a phone is too narrow for the pills beside the name: the banner is drawn without them and the same values follow as a KPI strip
	var phone := FcUiTokens.touch_mode
	var header := FcTeamHeader.new().setup({"look": look, "name": str(s["team_name"]), "eyebrow": "Dynasty  ·  %s" % s["abbreviation"],
		"subtitle": ("Identity: " + ", ".join(identity)) if not identity.is_empty() else "Set a lineup to see your identity.", "pills": [] if phone else pills})
	header.custom_minimum_size = Vector2(PHONE_BANNER_WIDTH, 112)   # narrow windows drop the pills (FcTeamHeader.PILLS_MIN_WIDTH)
	header.name = "DynastyBanner"
	header.tooltip_text = "Team overall, from your 13-player roster"
	if not phone:
		return header
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", FcUiTokens.SPACE_2)
	box.add_child(header)
	var strip := FcKpiStrip.new()
	strip.set_items(pills)
	box.add_child(strip)
	return box


static func streak_text(value: int) -> String:
	if value > 0:
		return "W%d" % value
	if value < 0:
		return "L%d" % -value
	return "-"


static func _flow() -> HFlowContainer:
	var f := HFlowContainer.new()
	f.add_theme_constant_override("h_separation", FcUiTokens.SPACE_4)
	f.add_theme_constant_override("v_separation", FcUiTokens.SPACE_4)
	return f


static func _panel(title: String, node_name: String, min_width: int = 300) -> FcPanel:
	var p := FcPanel.new(title, FcPanel.Variant.RAISED)
	p.custom_minimum_size.x = min_width
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.name = node_name
	return p


static func _muted(text: String) -> Label:
	var l := FcUiTables.label(text, FcUiTokens.TYPE_SMALL)
	l.theme_type_variation = "MutedLabel"
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


static func _featured_panel(ui: FcDynastyUi, row: Dictionary) -> Control:
	var p := _panel("Featured card", "FeaturedPanel")
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", FcUiTokens.SPACE_4)
	box.add_child(FcCardView.build(row, {"size": FcCardFace.SIZE_STANDARD, "on_click": func() -> void: ui.show_card_detail(str(row["card_id"]))}))
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	words.add_child(FcUiTables.label(str(row["name"]), FcUiTokens.TYPE_H2, true))
	words.add_child(_muted("%s  ·  %s" % [row.get("edition", ""), str(row.get("rarity", "")).capitalize()]))
	words.add_child(_muted("Your highest-rated card. Click it to inspect, compare or turn it over."))
	box.add_child(words)
	p.add(box)
	return p


static func _next_panel(ui: FcDynastyUi, s: Dictionary) -> Control:
	var next := ui._recommended(s)
	var p := FcPanel.new("", FcPanel.Variant.RAISED)
	p.set_accent(FcUiTheme.accent)
	p.custom_minimum_size.x = 300
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.name = "NextPanel"
	var title := FcUiTables.label("Recommended next: %s" % next["title"], FcUiTokens.TYPE_H2, true)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	p.add(title)
	p.add(_muted(str(next["why"])))
	var go := FcButton.make(str(next["button"]), FcButton.Variant.PRIMARY, func() -> void: ui.show_tab(str(next["tab"])), "play")
	go.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	p.add(go)
	var wallet := FcKpiStrip.new()
	var b: Dictionary = s["balances"]
	wallet.set_items([{"label": "Credits", "value": FcDynastyStyle._n(int(b.get("credits", 0)))}, {"label": "Tokens", "value": FcDynastyStyle._n(int(b.get("tokens", 0)))},
		{"label": "Shards", "value": FcDynastyStyle._n(int(b.get("shards", 0)))}])
	wallet.name = "Wallet"
	p.add(wallet)
	wallet.count_up()
	return p


## The starting five as compact rows (slot, rating, name, position): the cards themselves live on the Lineup screen.
static func _starters_panel(ui: FcDynastyUi, ctl: FcDynastyController) -> Control:
	var p := _panel("Starting five", "StartersPanel")
	var rows_by_id := {}
	for row in ctl.collection_rows({"ownership": "owned"}):
		rows_by_id[str(row["card_id"])] = row
	var shown := 0
	for slot in ctl.roster_view().slice(0, STARTERS):
		var card: Dictionary = slot["card"]
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", FcUiTokens.SPACE_3)
		line.set_meta("starter", true)
		var slot_label := FcUiTables.label(str(slot["name"]), FcUiTokens.TYPE_SMALL)
		slot_label.theme_type_variation = "CaptionLabel"
		slot_label.custom_minimum_size.x = 64
		line.add_child(slot_label)
		if card.is_empty():
			line.add_child(_muted("Empty"))
		else:
			var row: Dictionary = rows_by_id.get(str(card.get("card_id", "")), card)
			line.add_child(FcRatingBadge.new(int(row.get("overall", 0)), FcRatingBadge.Size.SMALL))
			var name_label := FcUiTables.label(str(row.get("name", "")), FcUiTokens.TYPE_BODY)
			name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			name_label.clip_text = true
			name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			line.add_child(name_label)
			var pos := FcUiTables.label(str(row.get("position", "")), FcUiTokens.TYPE_SMALL)
			pos.theme_type_variation = "MutedLabel"
			line.add_child(pos)
			shown += 1
		p.add(line)
	if shown == 0:
		p.add(_muted("No starters yet. Fill your lineup to play."))
	var edit := FcButton.make("Edit lineup", FcButton.Variant.SECONDARY, func() -> void: ui.show_tab("lineup"), "users")
	edit.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	p.add(edit)
	return p


static func _progress_panel(s: Dictionary) -> Control:
	var p := _panel("Progress", "ProgressPanel")
	var col: Dictionary = s["collection"]
	p.add(FcUiTables.label("Collection", FcUiTokens.TYPE_BODY, true))
	var bar := FcProgress.new(FcProgress.Variant.GOLD)
	bar.set_progress(float(col["owned"]), float(maxi(1, int(col["total"]))))
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.add(bar)
	p.add(_muted("%d of %d cards (%d%%)" % [col["owned"], col["total"], col["percent"]]))
	var season: Dictionary = s["season"]
	p.add(FcUiTables.label("Season track", FcUiTokens.TYPE_BODY, true))
	if season.is_empty():
		p.add(_muted("The loaded release has no season yet."))
	else:
		var track := FcProgress.new()
		track.set_progress(float(season["points"]), float(maxi(1, int(season["top_milestone"]))))
		track.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		p.add(track)
		p.add(_muted("%s: %d season points" % [season["name"], season["points"]]))
	return p


static func _challenges_panel(ui: FcDynastyUi, ctl: FcDynastyController) -> Control:
	var p := _panel("Current challenges", "ChallengesPanel")
	var shown := 0
	for c in ctl.challenge_listing():
		if c["claimed"] or shown >= CHALLENGES_SHOWN:
			continue
		shown += 1
		var head := HBoxContainer.new()
		head.add_theme_constant_override("separation", FcUiTokens.SPACE_2)
		var title := FcUiTables.label(str(c["title"]), FcUiTokens.TYPE_BODY)
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		title.clip_text = true
		title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		head.add_child(title)
		if c["completed"]:
			head.add_child(FcStatusChip.make("Claim it!", FcStatusChip.Tone.SUCCESS))
		else:
			var count := FcUiTables.label("%d/%d" % [c["progress"], c["target"]], FcUiTokens.TYPE_SMALL)
			count.theme_type_variation = "NumericLabel"
			head.add_child(count)
		p.add(head)
		var bar := FcProgress.new(FcProgress.Variant.SUCCESS if c["completed"] else FcProgress.Variant.ACCENT)
		bar.set_progress(float(mini(int(c["progress"]), int(c["target"]))), float(maxi(1, int(c["target"]))))
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		p.add(bar)
	if shown == 0:
		p.add(_muted("No open challenges."))
	var open := FcButton.make("All challenges", FcButton.Variant.GHOST, func() -> void: ui.show_tab("challenges"), "target")
	open.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	p.add(open)
	return p


static func _packs_panel(ui: FcDynastyUi, ctl: FcDynastyController) -> Control:
	var p := _panel("Packs you can open", "PacksPanel", 320)
	var tiles := _flow()
	var affordable := 0
	for pack in ctl.pack_listing():
		if not pack["affordable"]:
			continue
		affordable += 1
		var tile := PanelContainer.new()
		tile.theme_type_variation = "KpiPanel"
		tile.custom_minimum_size.x = 150
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", FcUiTokens.SPACE_1)
		v.add_child(FcUiIcons.rect("package", FcUiTheme.accent, 24))
		v.add_child(FcUiTables.label(str(pack["name"]), FcUiTokens.TYPE_BODY, true))
		var price := "Free" if int(pack["amount"]) == 0 else "%s %s" % [FcDynastyStyle._n(int(pack["amount"])), pack["currency"]]
		v.add_child(_muted("%s  ·  %d cards" % [price, pack["cards_per_pack"]]))
		tile.add_child(v)
		tiles.add_child(tile)
	if affordable == 0:
		p.add(_muted("Nothing you can afford right now. Play games and finish challenges to earn credits."))
	else:
		p.add(tiles)
	var go := FcButton.make("Open Packs", FcButton.Variant.SECONDARY, func() -> void: ui.show_tab("packs"), "package")
	go.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	p.add(go)
	return p


static func _recent_panel(ui: FcDynastyUi, s: Dictionary) -> Control:
	var p := _panel("Recent rewards and purchases", "RecentPanel")
	var recent: Array = s["recent"]
	if recent.is_empty():
		p.add(_muted("Nothing yet."))
	for i in range(recent.size() - 1, -1, -1):   # newest first
		var t: Dictionary = recent[i]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", FcUiTokens.SPACE_3)
		row.add_child(FcUiIcons.rect("gift", FcUiTokens.TEXT_MUTED, 18))
		var kind := FcUiTables.label(ui._kind_name(str(t["kind"])), FcUiTokens.TYPE_BODY)
		kind.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(kind)
		var deltas := FcUiTables.label(ui._deltas_text(t["deltas"]), FcUiTokens.TYPE_SMALL)
		deltas.theme_type_variation = "NumericLabel"
		row.add_child(deltas)
		p.add(row)
	return p

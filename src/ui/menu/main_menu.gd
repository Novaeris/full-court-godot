class_name FcMainMenu
extends RefCounted
## Builds the main menu into a content box (D-079 F). Wide windows: the Full Court logo and the studio mark across the top; a main column
## with the Continue hero (the latest readable save, with its mode's picture), "New game" with the three mode cards (each with its own
## picture) and the saved games as cards; a side column with News and updates (local text, `data/ui/menu_news.json`, no network) and
## Recent activity (the newest saves, from their metadata). Narrow windows stack it all in one column. The footer holds Settings, Credits,
## Online, Quit and the small Novaeris mark. FcApp supplies what the buttons DO through `actions` and what is saved through `slots`; this
## class owns only how it looks, so the menu stays a view (docs/VISUAL_IDENTITY_PLAN.md, 5.6).
## actions: open_owner, open_career, open_dynasty, continue_latest, load(slot_id), delete(slot_id), select(slot_id), settings, credits, gallery (optional), quit.
## options: compact (bool), content_warning (String), selected_slot (String), news (Array, for tests: replaces the data file).

const WIDE_LOGO := 300
const COMPACT_LOGO := 250
const SIDE_WIDTH := 320
## The main column never gets narrower than this; when the window cannot hold it beside the side column, the side column moves below.
const MAIN_MIN_WIDTH := 600
const NEWS_FILE := "res://data/ui/menu_news.json"
const NEWS_LIMIT := 4
const RECENT_LIMIT := 4
const MODES := [
	{"kind": "owner", "title": "Owner Mode", "skin": FcModeSkin.FRANCHISE, "status": "Available", "tone": FcStatusChip.Tone.INFO, "stretch": 1.4, "min_width": 250,
		"blurb": "Run every part of a franchise for up to 50 seasons: money, people, players, the draft, the league's rules.", "action": "open_owner"},
	{"kind": "career", "title": "Career Mode", "skin": FcModeSkin.BROADCAST, "status": "Playable", "tone": FcStatusChip.Tone.SUCCESS, "stretch": 1.0, "min_width": 220,
		"blurb": "Create one player and take them through a career. Draft, contracts, teams, rivalries.", "action": "open_career"},
	{"kind": "dynasty", "title": "Dynasty Mode", "skin": FcModeSkin.COLLECTIBLE, "status": "Playable", "tone": FcStatusChip.Tone.SUCCESS, "stretch": 1.0, "min_width": 220,
		"blurb": "Collect fictional player cards, open packs, build a 13-player roster and compete in challenges and tournaments.", "action": "open_dynasty"},
]


## Fills `box`. Returns {"mode_cards": Array[FcModeCard], "save_cards": Array[FcSaveCard], "continue_button": FcButton or null,
## "news_items": int, "recent_items": int}.
static func build(box: VBoxContainer, slots: Array, actions: Dictionary, options: Dictionary = {}) -> Dictionary:
	var compact := bool(options.get("compact", false))
	var result := {"mode_cards": [], "save_cards": [], "continue_button": null, "news_items": 0, "recent_items": 0}
	var page := VBoxContainer.new()
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.add_theme_constant_override("separation", FcUiTokens.SPACE_5)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.add_child(page)
	page.name = "MenuPage"
	box.add_child(scroll)
	_header(page, compact)
	var warning := str(options.get("content_warning", ""))
	if warning != "":   # a content problem stays on the page until it is fixed (FcBanner, D-079 U7)
		var warn := FcBanner.new(FcBanner.Kind.WARNING, "Some game content could not be loaded", warning)
		warn.name = "ContentWarning"
		page.add_child(warn)
	# the two columns: the main one (play) and the side one (news, recent activity). A flow: side by side on a wide window, the side column
	# below the main one when they do not fit (and always on a compact layout)
	var columns: Container = VBoxContainer.new() if compact else HFlowContainer.new()
	columns.add_theme_constant_override("separation", FcUiTokens.SPACE_5)
	columns.add_theme_constant_override("h_separation", FcUiTokens.SPACE_5)
	columns.add_theme_constant_override("v_separation", FcUiTokens.SPACE_5)
	columns.name = "MenuColumns"
	var main := VBoxContainer.new()
	main.name = "MainColumn"
	main.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main.size_flags_stretch_ratio = 3.0
	main.add_theme_constant_override("separation", FcUiTokens.SPACE_4)
	if not compact:
		# the main column keeps MAIN_MIN_WIDTH only while the WINDOW is wide enough for it (read from the viewport, which the content cannot
		# widen); the menu may be built before a window shrinks to a phone width, so this follows every resize
		var fit := func() -> void:
			if is_instance_valid(main) and main.is_inside_tree():
				main.custom_minimum_size.x = MAIN_MIN_WIDTH if main.get_viewport_rect().size.x >= MAIN_MIN_WIDTH + 2 * FcUiTokens.SPACE_6 else 0.0
		page.resized.connect(fit)
		main.tree_entered.connect(fit)
	columns.add_child(main)
	var side := VBoxContainer.new()
	side.name = "SideColumn"
	side.add_theme_constant_override("separation", FcUiTokens.SPACE_4)
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side.size_flags_stretch_ratio = 0.01   # beside the main column it keeps its width; alone on its own line it fills it
	if not compact:
		side.custom_minimum_size.x = SIDE_WIDTH
	page.add_child(columns)
	var latest: FcSaveMetadata = null
	for m in slots:
		if m.readable:
			latest = m
			break
	if latest != null:
		result["continue_button"] = _continue_card(main, latest, actions, compact)
	main.add_child(FcSectionHeader.new("New game" if latest != null else "Choose how you want to play"))
	result["mode_cards"] = _mode_cards(main, actions, compact)
	if not slots.is_empty():
		result["save_cards"] = _saved_games(main, slots, actions, options, compact)
	var news: Array = options.get("news", load_news())
	result["news_items"] = _news(side, news)
	result["recent_items"] = _recent(side, slots)
	columns.add_child(side)
	_footer(page, actions, compact)
	return result


## The news items from the data file, newest first (an empty list when the file is missing or broken: the panel says so).
static func load_news() -> Array:
	var text := FileAccess.get_file_as_string(NEWS_FILE)
	var parsed: Variant = JSON.parse_string(text) if text != "" else null
	if not parsed is Dictionary or not (parsed as Dictionary).get("items") is Array:
		return []
	var out: Array = []
	for item in parsed["items"]:
		if item is Dictionary and str(item.get("title", "")) != "":
			out.append(item)
	return out


static func _caption(text: String) -> Label:
	var l := FcUiTables.label(text.to_upper(), FcUiTokens.TYPE_SMALL)
	l.theme_type_variation = "CaptionLabel"
	return l


static func _header(page: VBoxContainer, compact: bool) -> void:
	var row: BoxContainer = VBoxContainer.new() if compact else HBoxContainer.new()
	row.add_theme_constant_override("separation", FcUiTokens.SPACE_3)
	var brand := VBoxContainer.new()
	brand.add_theme_constant_override("separation", FcUiTokens.SPACE_1)
	brand.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var logo := FcBrand.logo(FcBrand.FULL_COURT, COMPACT_LOGO if compact else WIDE_LOGO, "FULL COURT")
	logo.size_flags_horizontal = Control.SIZE_SHRINK_CENTER if compact else Control.SIZE_SHRINK_BEGIN
	brand.add_child(logo)
	var tagline := FcUiTables.label("Basketball management simulation. Choose how you want to play.", FcUiTokens.TYPE_BODY)
	tagline.theme_type_variation = "MutedLabel"
	tagline.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if compact else HORIZONTAL_ALIGNMENT_LEFT
	tagline.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	brand.add_child(tagline)
	row.add_child(brand)
	page.add_child(row)


static func _continue_card(page: VBoxContainer, meta: FcSaveMetadata, actions: Dictionary, compact: bool) -> FcButton:
	var mode := str(meta.mode).to_lower()
	var skin: Dictionary = FcModeSkin.resolve(str(FcSaveCard.MODE_SKINS.get(mode, FcModeSkin.NEUTRAL)))
	var panel := PanelContainer.new()
	panel.theme_type_variation = "HeroPanel"
	panel.name = "ContinueCard"
	var row: BoxContainer = HBoxContainer.new() if not compact else VBoxContainer.new()
	row.add_theme_constant_override("separation", FcUiTokens.SPACE_5)
	if mode in FcModeArt.KINDS:   # the save's own mode picture, so Continue looks like the game it opens
		var art := FcModeArt.new(mode, skin["accent"])
		art.custom_minimum_size = Vector2(0 if compact else 220, 110)
		art.name = "ContinueArt"
		row.add_child(art)
	var text := VBoxContainer.new()
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	text.add_theme_constant_override("separation", FcUiTokens.SPACE_1)
	text.add_child(_caption("Continue where you left off"))
	var title := FcUiTables.label(meta.label if meta.label != "" else meta.slot_id, FcUiTokens.TYPE_H1, true)
	title.clip_text = true   # a long save name is cut with an ellipsis instead of widening the menu
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	text.add_child(title)
	var detail := FcUiTables.label(FcSaveCard.detail_text(meta), FcUiTokens.TYPE_BODY)
	detail.theme_type_variation = "MutedLabel"
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.add_child(detail)
	row.add_child(text)
	var button := FcButton.make("Continue", FcButton.Variant.PRIMARY, actions["continue_latest"], "play")
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.custom_minimum_size.x = 160
	button.name = "ContinueButton"
	row.add_child(button)
	panel.add_child(row)
	page.add_child(panel)
	return button


static func _mode_cards(page: VBoxContainer, actions: Dictionary, compact: bool) -> Array:
	# a flow: the three cards sit in one row when the window is wide (Owner widest) and wrap into a stack when it is narrow
	var holder := HFlowContainer.new()
	holder.add_theme_constant_override("h_separation", FcUiTokens.SPACE_4)
	holder.add_theme_constant_override("v_separation", FcUiTokens.SPACE_4)
	holder.name = "ModeCards"
	var cards: Array = []
	for m in MODES:
		var card := FcModeCard.new(str(m["kind"]), str(m["title"]), str(m["blurb"]), str(m["status"]), m["tone"], str(m["skin"]), 150 if compact else 170)
		card.size_flags_stretch_ratio = float(m["stretch"])
		card.custom_minimum_size.x = float(m["min_width"])
		card.chosen.connect(actions[str(m["action"])])
		holder.add_child(card)
		cards.append(card)
	page.add_child(holder)
	FcMotion.stagger(cards)   # the three modes arrive one after another (D-079 G)
	return cards


static func _saved_games(page: VBoxContainer, slots: Array, actions: Dictionary, options: Dictionary, compact: bool) -> Array:
	page.add_child(FcSectionHeader.new("Saved games"))
	var grid := HFlowContainer.new()
	grid.add_theme_constant_override("h_separation", FcUiTokens.SPACE_3)
	grid.add_theme_constant_override("v_separation", FcUiTokens.SPACE_2)
	grid.name = "SavedGames"
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var cards: Array = []
	var chosen_slot := str(options.get("selected_slot", slots[0].slot_id))
	for m in slots:
		var card := FcSaveCard.new(m)
		card.custom_minimum_size.x = 330 if compact else 380
		card.is_selected = m.slot_id == chosen_slot
		card.selected.connect(func(slot_id: String) -> void:
			for c in cards:
				c.is_selected = c.slot_id == slot_id
			actions["select"].call(slot_id))
		card.load_requested.connect(actions["load"])
		card.delete_requested.connect(actions["delete"])
		grid.add_child(card)
		cards.append(card)
	page.add_child(grid)
	return cards


## News and updates: the newest items of the local news file as small tagged entries. Returns how many were shown.
static func _news(side: VBoxContainer, items: Array) -> int:
	var panel := FcPanel.new("News and updates", FcPanel.Variant.RAISED)
	panel.name = "NewsPanel"
	var shown := 0
	for item in items.slice(0, NEWS_LIMIT):
		var entry := VBoxContainer.new()
		entry.add_theme_constant_override("separation", 2)
		entry.name = "NewsItem"
		var meta_row := HBoxContainer.new()
		meta_row.add_theme_constant_override("separation", FcUiTokens.SPACE_2)
		meta_row.add_child(FcStatusChip.make(str(item.get("tag", "Update")), FcStatusChip.Tone.INFO))
		var date := FcUiTables.label(str(item.get("date", "")), FcUiTokens.TYPE_SMALL)
		date.theme_type_variation = "MutedLabel"
		meta_row.add_child(date)
		entry.add_child(meta_row)
		var title := FcUiTables.label(str(item["title"]), FcUiTokens.TYPE_BODY, true)
		title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		entry.add_child(title)
		var body := FcUiTables.label(str(item.get("body", "")), FcUiTokens.TYPE_SMALL)
		body.theme_type_variation = "MutedLabel"
		body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		entry.add_child(body)
		if shown > 0:
			panel.add(HSeparator.new())
		panel.add(entry)
		shown += 1
	if shown == 0:
		var none := FcUiTables.label("No news in this build.", FcUiTokens.TYPE_SMALL)
		none.theme_type_variation = "MutedLabel"
		panel.add(none)
	side.add_child(panel)
	return shown


## Recent activity: when each of the newest saves was last played, from the save metadata only. Returns how many were shown.
static func _recent(side: VBoxContainer, slots: Array) -> int:
	var panel := FcPanel.new("Recent activity", FcPanel.Variant.RAISED)
	panel.name = "RecentPanel"
	var shown := 0
	for m in slots.slice(0, RECENT_LIMIT):
		var meta: FcSaveMetadata = m
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", FcUiTokens.SPACE_3)
		row.name = "RecentItem"
		var mode := str(meta.mode).to_lower()
		row.add_child(FcUiIcons.rect({"owner": "building-2", "career": "user-round", "dynasty": "layers"}.get(mode, "save"), FcUiTokens.TEXT_MUTED, 20))
		var words := VBoxContainer.new()
		words.add_theme_constant_override("separation", 0)
		words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var title := FcUiTables.label(meta.label if meta.label != "" else meta.slot_id, FcUiTokens.TYPE_BODY)
		title.clip_text = true
		title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		words.add_child(title)
		var when := FcUiTables.label(("Saved %s" % str(meta.saved_at).replace("T", " ").left(16)) if meta.readable else "Damaged save", FcUiTokens.TYPE_SMALL)
		when.theme_type_variation = "MutedLabel"
		words.add_child(when)
		row.add_child(words)
		panel.add(row)
		shown += 1
	if shown == 0:
		var none := FcUiTables.label("Nothing yet. Start a game and it will show here.", FcUiTokens.TYPE_SMALL)
		none.theme_type_variation = "MutedLabel"
		none.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		panel.add(none)
	side.add_child(panel)
	return shown


static func _footer(page: VBoxContainer, actions: Dictionary, compact: bool) -> void:
	var footer: BoxContainer = VBoxContainer.new() if compact else HBoxContainer.new()
	footer.add_theme_constant_override("separation", FcUiTokens.SPACE_2)
	footer.name = "MenuFooter"
	var buttons := HFlowContainer.new()
	buttons.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	buttons.add_theme_constant_override("h_separation", FcUiTokens.SPACE_2)
	buttons.add_child(FcButton.make("Settings", FcButton.Variant.GHOST, actions["settings"], "settings"))
	buttons.add_child(FcButton.make("Credits", FcButton.Variant.GHOST, actions["credits"], "info"))
	if actions.has("online"):
		var online := FcButton.make("Online", FcButton.Variant.GHOST, actions["online"], "user")
		online.name = "OnlineButton"
		buttons.add_child(online)
	if actions.has("gallery"):
		buttons.add_child(FcButton.make("Gallery (dev)", FcButton.Variant.GHOST, actions["gallery"], "layers"))
	if actions.has("set_sound"):   # a quick mute for the whole game (the full controls are in Settings)
		var sound := FcToggle.make("Sound", bool(actions.get("sound_on", true)), actions["set_sound"])
		sound.name = "SoundToggle"
		sound.tooltip_text = "Turn all game sound on or off (volumes are in Settings)"
		buttons.add_child(sound)
	buttons.add_child(FcButton.make("Quit", FcButton.Variant.GHOST, actions["quit"], "log-out"))
	footer.add_child(buttons)
	var studio := FcBrand.logo(FcBrand.NOVAERIS_WORDMARK, 128, "Novaeris")
	studio.modulate.a = 0.8
	studio.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	studio.size_flags_horizontal = Control.SIZE_SHRINK_CENTER if compact else Control.SIZE_SHRINK_END
	footer.add_child(studio)
	page.add_child(footer)


## The control that should hold keyboard and controller focus when the menu opens: Continue when there is a save, else the first mode.
static func first_focus(result: Dictionary) -> Control:
	if result.get("continue_button") != null:
		return result["continue_button"]
	var cards: Array = result.get("mode_cards", [])
	return (cards[0] as FcModeCard).button if not cards.is_empty() else null

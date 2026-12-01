class_name FcDynastyUi
extends RefCounted
## The Dynasty Mode shell: profile selection, the navigation bar, and the hub. The other screens are built by the
## FcDynastyScreens* classes and plug in through TABS. Screens only call FcDynastyController (never the domain services), so
## nothing here can edit a balance or grant a card.

## [id, label, icon]. On the mobile bottom bar only MOBILE_PRIMARY are shown directly; the rest are under "More".
const TABS := [
	["hub", "Hub", "house"], ["collection", "Collection", "layers"], ["lineup", "Lineup", "user"], ["packs", "Packs", "package"],
	["market", "Market", "arrow-up-down"], ["play", "Play", "play"], ["challenges", "Challenges", "star"],
	["tournament", "Tournament", "trophy"], ["season", "Season", "sparkles"],
]
const MOBILE_PRIMARY := ["hub", "collection", "packs", "play"]

var app: FcApp
var ctl: FcDynastyController
var tab: String = "hub"
## Filter and sort choices the collection screen keeps while you move around.
var collection_filters: Dictionary = {}
var collection_sort: String = "overall_desc"
var _body: VBoxContainer
var _form := {}


func _init(application: FcApp, controller: FcDynastyController) -> void:
	app = application
	ctl = controller


func say(text: String) -> void:
	app._say(text)


## Shows the result of a controller call: the failure message (an error toast), or the success text (a success toast).
func report(result: FcDynastyResult, success_text: String = "") -> bool:
	if result.ok:
		if success_text != "":
			app.notify(FcToast.Kind.SUCCESS, success_text)
	else:
		app.notify(FcToast.Kind.ERROR, result.message)
	return result.ok


# --- entry: profiles --------------------------------------------------------------------------------------------

func show_entry() -> void:
	ctl.close_profile()
	var box := app._reset("Dynasty Mode", {"id": "dynasty_entry", "skin": FcModeSkin.COLLECTIBLE, "back": app.show_main_menu, "rebuild": show_entry})
	var intro := FcDynastyUi.wl("Collect fictional player cards, open packs, build a 13-player roster and compete in simulated games, challenges and tournaments. Your collection is yours: seasons and new content never remove it.", 15)
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	intro.custom_minimum_size = Vector2(160, 0)
	box.add_child(intro)
	box.add_child(_content_status())
	if not ctl.catalog.is_playable():
		box.add_child(_onboarding_panel())
	var profiles := ctl.profiles()
	if not profiles.is_empty():
		box.add_child(FcDynastyUi.wl("Your Dynasty teams", 18, true))
		for p in profiles:
			var row := HBoxContainer.new()
			var label := FcDynastyUi.wl("%s (%s)   %d cards   %s credits   record %s" % [p["team_name"], p["abbreviation"], p["cards"], FcDynastyStyle._n(p["credits"]), p["record"]])
			label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(label)
			if p["readable"]:
				row.add_child(FcDynastyUi.btn("Open", func() -> void: open_profile(str(p["slot"]))))
			row.add_child(FcDynastyUi.btn("Delete", func() -> void: _confirm_delete(str(p["slot"]), str(p["team_name"]))))
			box.add_child(row)
	if ctl.catalog.is_playable():
		box.add_child(FcDynastyUi.wl("Start a new Dynasty team", 18, true))
		var grid := GridContainer.new()
		grid.columns = 2
		grid.add_child(FcDynastyUi.wl("Team name"))
		var name_edit := LineEdit.new()
		name_edit.text = "My Dynasty"
		name_edit.custom_minimum_size = Vector2(160, 0)
		name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(name_edit)
		grid.add_child(FcDynastyUi.wl("Abbreviation (2-4 letters)"))
		var abbr_edit := LineEdit.new()
		abbr_edit.text = "DYN"
		abbr_edit.max_length = 4
		grid.add_child(abbr_edit)
		_form["name"] = name_edit
		_form["abbr"] = abbr_edit
		box.add_child(grid)
		box.add_child(FcDynastyUi.btn("Create team and receive the starter collection", func() -> void: on_create(name_edit.text, abbr_edit.text)))
	box.add_child(FcDynastyUi.btn("Back to the main menu", app.show_main_menu))


func _content_status() -> Control:
	var l := FcDynastyUi.wl(_content_text(), 13)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(160, 0)
	l.add_theme_color_override("font_color", FcUiTheme.TEXT_MUTED)
	return l


func _content_text() -> String:
	var cat := ctl.catalog
	var report: FcContentLoadReport = ctl.content.report if ctl.content != null else null
	var text := "Content release: %s (%d cards, %d packs, %d challenges)" % [cat.release_id() if cat.release_id() != "" else "none loaded", cat.card_ids().size(), cat.packs().size(), cat.challenges().size()]
	if report != null and report.used_starter:
		text += ". This is the bundled Founding Series release; a release published from Creator Studio replaces it."
	elif report != null and report.is_degraded():
		text += ". " + report.summary()
	return text


func _onboarding_panel() -> Control:
	var panel := PanelContainer.new()
	var v := VBoxContainer.new()
	panel.add_child(v)
	v.add_child(FcDynastyUi.wl("Dynasty needs content first", 18, true))
	var text := FcDynastyUi.wl("%s\n\nOpen Creator Studio (the separate project in this repository), create players and cards, set up packs and the starter collection (a dynasty_config support file), check the draft and publish a release. Then come back here: Dynasty loads the active release automatically." % ctl.catalog.playable_problem(), 14)
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.custom_minimum_size = Vector2(160, 0)
	v.add_child(text)
	return panel


func on_create(team: String, abbr: String) -> bool:
	var r := ctl.create_profile(team, abbr)
	if not r.ok:
		say(r.message)
		return false
	show_tab("hub")
	return true


func open_profile(slot: String) -> bool:
	var r := ctl.open_profile(slot)
	if not r.ok:
		say(r.message)
		return false
	show_tab("hub")
	if str(r.data.get("recovered_from", "")) != "":
		say("Your Dynasty save was damaged; it was restored from its %s copy." % str(r.data["recovered_from"]))
	return true


func _confirm_delete(slot: String, team: String) -> void:
	app.host.modals.confirm("Delete this team?", "Delete '%s' and everything in it? This cannot be undone." % team, func() -> void:
		ctl.delete_profile(slot)
		show_entry(), true, "Delete")


# --- frame and navigation ------------------------------------------------------------------------------------------

func show_tab(tab_id: String) -> void:
	tab = tab_id
	var p := ctl.profile()
	var back: Callable = show_entry if tab_id == "hub" else func() -> void: show_tab("hub")
	var mobile := app.layout.is_mobile()
	# on desktop the top bar's breadcrumb names the team, so the plain title is left out (a phone keeps it: it has no top bar)
	var box := app._reset("Dynasty: %s" % p.team_name, {"id": "dynasty_" + tab_id, "skin": FcModeSkin.COLLECTIBLE, "back": back, "rebuild": func() -> void: show_tab(tab),
		"header": {"kind": "plain" if mobile else "none"}})
	var exit_button := FcButton.make("Save and exit", FcButton.Variant.GHOST, show_entry)
	var nav := FcNavBar.new()
	nav.setup(TABS, tab_id, mobile, MOBILE_PRIMARY)
	nav.selected.connect(func(id: String) -> void: show_tab(id))
	var money := FcDynastyUi.wl(FcDynastyStyle.currency_text(p.balances), 15, true)
	money.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if mobile:
		var top := HBoxContainer.new()   # currencies and exit on top; the navigation bar goes along the bottom edge
		top.add_child(money)
		top.add_child(exit_button)
		box.add_child(top)
	else:
		# desktop: the shared top bar (where you are, the wallet, Save and exit; D-079 E) above the Dynasty tabs
		var title := tab_id.capitalize()
		for entry in TABS:
			if str(entry[0]) == tab_id:
				title = str(entry[1])
		var top := FcTopBar.new().setup([["Dynasty", show_entry], [p.team_name], [title]], FcDynastyStyle.currency_text(p.balances))
		exit_button.icon_name = "log-out"
		top.add_action(exit_button)
		box.add_child(top)
		box.add_child(nav)
		money.free()
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 10)
	scroll.add_child(_body)
	box.add_child(scroll)
	if mobile:
		app.host.set_bottom_bar(nav)   # along the bottom edge of the window, outside the screen's own layout
	var tip := app.hints.card("dynasty_" + tab_id)
	if tip != null:
		_body.add_child(tip)
	_body.add_child(_build_tab(tab_id))


## Rebuilds the current tab (after an action) and keeps the message that was just shown.
func refresh() -> void:
	var keep: String = app._message.text if app._message != null else ""
	show_tab(tab)
	if keep != "":
		say(keep)


func _build_tab(tab_id: String) -> Control:
	match tab_id:
		"collection":
			return FcDynastyScreensCollection.build_collection(self)
		"lineup":
			return FcDynastyScreensCollection.build_lineup(self)
		"packs":
			return FcDynastyScreensPacks.build_packs(self)
		"market":
			return FcDynastyScreensPacks.build_market(self)
		"play":
			return FcDynastyScreensPlay.build_play(self)
		"challenges":
			return FcDynastyScreensPlay.build_challenges(self)
		"tournament":
			return FcDynastyScreensPlay.build_tournament(self)
		"season":
			return FcDynastyScreensPlay.build_season(self)
	return _build_hub()


# --- helpers for screens ------------------------------------------------------------------------------------------

func heading(text: String) -> Label:
	return FcDynastyUi.wl(text, 20, true)


## A text label that wraps to the width it is given (a phone, a small window) instead of forcing the screen wider. `size` is a design size.
static func wl(text: String, size: int = 0, bold: bool = false) -> Label:
	var l := FcUiTables.label(text, size, bold)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 120
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


## A button in the kit style (touch-sized on mobile layouts). `primary` makes it the screen's main action.
static func btn(text: String, on_press: Callable, primary: bool = false) -> FcButton:
	return FcButton.make(text, FcButton.Variant.PRIMARY if primary else FcButton.Variant.SECONDARY, on_press)


## A muted explanatory paragraph. `_width` is only a hint kept for older callers: the text wraps to the space available.
func note(text: String, _width: int = 520) -> Label:
	var l := wl(text, 14)
	l.add_theme_color_override("font_color", FcUiTheme.TEXT_MUTED)
	return l


func panel(children: Array) -> PanelContainer:
	var p := PanelContainer.new()
	var v := VBoxContainer.new()
	p.add_child(v)
	for c in children:
		v.add_child(c)
	return p


func progress_bar(value: int, maximum: int) -> ProgressBar:
	var bar := FcProgress.new()
	bar.set_progress(float(value), float(maxi(1, maximum)))
	bar.custom_minimum_size = Vector2(110, 14)
	return bar


## Shows a card's detail window (attributes, badges, statistics, duplicate actions).
func show_card_detail(card_id: String) -> void:
	FcDynastyScreensCollection.show_detail(self, card_id)


# --- hub -----------------------------------------------------------------------------------------------------------

## The hub: the Dynasty dashboard (FcDynastyHub, D-079 U5).
func _build_hub() -> Control:
	return FcDynastyHub.build(self)


## The card the hub shows off: the highest-rated card the player owns that the loaded release still has (ties: the lower card id).
## Chosen from existing data only; nothing is stored.
func featured_card() -> Dictionary:
	for row in ctl.collection_rows({"ownership": "owned"}, "overall_desc"):
		if bool(row["available"]):
			return row
	return {}


func _recommended(s: Dictionary) -> Dictionary:
	if not s["playable"]:
		return {"title": "Add content", "why": "Dynasty needs published cards. See the notice above.", "button": "View collection", "tab": "collection"}
	if s["pending_openings"] > 0:
		return {"title": "Finish opening your pack", "why": "A pack you bought has cards waiting to be revealed.", "button": "Go to Packs", "tab": "packs"}
	if not s["lineup_ready"]:
		return {"title": "Set your lineup", "why": "A game needs 13 valid players: 5 starters, 7 bench and 1 reserve.", "button": "Open Lineup", "tab": "lineup"}
	if s["claimable"] > 0:
		return {"title": "Claim your rewards", "why": "%d challenge reward%s ready to claim." % [s["claimable"], " is" if s["claimable"] == 1 else "s are"], "button": "Open Challenges", "tab": "challenges"}
	if not s["tournament"].is_empty():
		return {"title": "Continue your tournament", "why": "You are still in %s." % s["tournament"]["name"], "button": "Open Tournament", "tab": "tournament"}
	for p in ctl.pack_listing():
		if p["affordable"] and p["amount"] > 0:
			return {"title": "Open a pack", "why": "You can afford %s." % p["name"], "button": "Open Packs", "tab": "packs"}
	return {"title": "Play a game", "why": "Games earn credits and move your challenges forward.", "button": "Play", "tab": "play"}


func _streak(value: int) -> String:
	if value > 0:
		return "W%d" % value
	if value < 0:
		return "L%d" % -value
	return "-"


func _kind_name(kind: String) -> String:
	return kind.replace("_", " ").capitalize()


func _deltas_text(deltas: Dictionary) -> String:
	var parts: Array[String] = []
	for c in deltas:
		parts.append("%s%d %s" % ["+" if int(deltas[c]) > 0 else "", int(deltas[c]), c])
	return ", ".join(parts)

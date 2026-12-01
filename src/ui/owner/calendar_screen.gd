class_name FcCalendarScreen
extends RefCounted
## The season calendar (D-077 M6, decision H): the place to see the whole season and move through it.
##   Header:  month title, previous / next, Today, the view (Month, Week, Day), whose calendar (any team), the scope (that team, its
##            conference, the league) and filters (events, transactions, injuries, playoffs).
##   Strip:   the scoreboard of the selected day (every game in scope: final scores for played games, "Upcoming" otherwise); a game opens
##            its Game Center.
##   Main:    the month grid (FcCalendarGrid), the week (seven columns of games) or the day (its games and everything that happened).
##   Rail:    the selected day's events, transactions, injuries and returns (past days only: they come from the day logs), and the next
##            major events with a countdown.
## Every value comes from FcCalendarData / FcLeagueCalendar (the season's own records). Future dates never show a result.
## `args`: {"iso": selected date, "view": "month" | "week" | "day", "team": team id, "scope": String, "filters": Dictionary}.
## `on`: {"go": Callable(args) (show the calendar again with new arguments), "open_game": Callable(game_id), "sim_to": Callable(iso) (optional:
## runs the season clock up to the morning of that date; offered on a future date of the current season, D-080 N1)}.

const VIEWS := [["month", "Month"], ["week", "Week"], ["day", "Day"]]
const SCOPE_LABELS := [["team", "Team"], ["conference", "Conference"], ["league", "League"]]


static func defaults(c: FcGameController) -> Dictionary:
	return {"iso": c.state.current_date.to_iso(), "view": "month", "team": c.state.user_team_id, "scope": "team", "filters": FcCalendarData.DEFAULT_FILTERS.duplicate()}


static func build(ctx: FcOwnerContext, args_in: Dictionary, on: Dictionary) -> Control:
	var c := ctx.controller
	var args := defaults(c)
	args.merge(args_in, true)
	var selected := FcDate.from_iso(str(args["iso"]))
	if selected == null:
		selected = c.state.current_date
	var go := func(change: Dictionary) -> void:
		var next := args.duplicate(true)
		next.merge(change, true)
		on["go"].call(next)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", FcUiTokens.SPACE_3)
	box.add_child(_header(ctx, args, selected, go))
	var detail := FcCalendarData.day_detail(c, selected.to_iso(), int(args["team"]), str(args["scope"]))
	var strip := FcScoreboardStrip.new().set_games(detail["games"], "No games on %s" % selected.to_iso())
	strip.name = "DayScoreboard"
	strip.game_selected.connect(func(id: int) -> void: on["open_game"].call(id))
	box.add_child(strip)
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", FcUiTokens.SPACE_4)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var main := VBoxContainer.new()
	main.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main.size_flags_stretch_ratio = 2.4
	match str(args["view"]):
		"week":
			main.add_child(_week(ctx, args, selected, go, on))
		"day":
			main.add_child(_day(ctx, detail, on))
		_:
			var grid := FcCalendarGrid.new()
			var dates_probe := FcCalendarGrid.new()
			dates_probe.year = selected.year
			dates_probe.month = selected.month
			var dates := dates_probe.shown_dates()
			dates_probe.free()
			grid.setup(selected.year, selected.month, FcCalendarData.cells(c, dates, int(args["team"]), str(args["scope"]), args["filters"]), selected.to_iso(), c.state.current_date.to_iso())
			grid.name = "MonthGrid"
			grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
			grid.date_selected.connect(func(iso: String) -> void: go.call({"iso": iso}))
			main.add_child(grid)
	body.add_child(main)
	body.add_child(_rail(ctx, detail, args, on))
	box.add_child(body)
	box.set_meta("detail", detail)
	return box


static func _header(ctx: FcOwnerContext, args: Dictionary, selected: FcDate, go: Callable) -> Control:
	var c := ctx.controller
	var head := VBoxContainer.new()
	head.add_theme_constant_override("separation", FcUiTokens.SPACE_2)
	var top := HFlowContainer.new()
	top.add_theme_constant_override("h_separation", FcUiTokens.SPACE_2)
	top.add_theme_constant_override("v_separation", FcUiTokens.SPACE_2)
	var title := FcUiTables.label(FcCalendarGrid.month_title(selected.year, selected.month) if str(args["view"]) == "month" else selected.to_iso(), FcUiTokens.TYPE_DISPLAY, true)
	title.theme_type_variation = "HeadingLabel"
	title.custom_minimum_size.x = 260
	title.name = "CalendarTitle"
	top.add_child(title)
	var step: int = int({"month": 0, "week": 7, "day": 1}.get(str(args["view"]), 0))
	top.add_child(FcButton.make("Previous", FcButton.Variant.SECONDARY, func() -> void:
		go.call({"iso": (_shift_month(selected, -1) if step == 0 else selected.add_days(-step)).to_iso()}), "chevron-left"))
	top.add_child(FcButton.make("Next", FcButton.Variant.SECONDARY, func() -> void:
		go.call({"iso": (_shift_month(selected, 1) if step == 0 else selected.add_days(step)).to_iso()}), "chevron-right"))
	top.add_child(FcButton.make("Today", FcButton.Variant.PRIMARY, func() -> void: go.call({"iso": c.state.current_date.to_iso()})))
	var views := FcChoiceGroup.new()
	views.set_options(VIEWS, str(args["view"]))
	views.name = "CalendarView"
	views.selected.connect(func(id: String) -> void: go.call({"view": id}))
	top.add_child(views)
	head.add_child(top)
	var second := HFlowContainer.new()
	second.add_theme_constant_override("h_separation", FcUiTokens.SPACE_2)
	second.add_theme_constant_override("v_separation", FcUiTokens.SPACE_2)
	var teams := FcDropdown.new()
	teams.name = "CalendarTeam"
	var ids: Array = []
	var league: FcLeague = ctx.world().leagues.get_by_id(c.league_id)
	for tid in league.all_team_ids():
		ids.append(tid)
	ids.sort_custom(func(a: int, b: int) -> bool: return ctx.team_name(a) < ctx.team_name(b))
	for tid in ids:
		teams.add_item(ctx.team_name(tid) + ("  (you)" if tid == ctx.user_team_id() else ""))
	teams.selected = ids.find(int(args["team"]))
	teams.item_selected.connect(func(i: int) -> void: go.call({"team": int(ids[i])}))
	second.add_child(teams)
	var scopes := FcChoiceGroup.new()
	scopes.set_options(SCOPE_LABELS, str(args["scope"]))
	scopes.name = "CalendarScope"
	scopes.selected.connect(func(id: String) -> void: go.call({"scope": id}))
	second.add_child(scopes)
	for key in ["events", "transactions", "injuries", "playoffs"]:
		var k: String = key
		var filters: Dictionary = args["filters"]
		var toggle := FcToggle.make(k.capitalize(), bool(filters.get(k, true)), func(on_now: bool) -> void:
			var f: Dictionary = filters.duplicate()
			f[k] = on_now
			go.call({"filters": f}))
		toggle.name = "Filter_" + k
		second.add_child(toggle)
	head.add_child(second)
	return head


static func _shift_month(d: FcDate, by: int) -> FcDate:
	var m := d.month - 1 + by
	var y := d.year + floori(m / 12.0)
	m = posmod(m, 12) + 1
	return FcDate.new(y, m, mini(d.day, FcDate.days_in_month(y, m)))


static func _game_button(ctx: FcOwnerContext, g: Dictionary, on: Dictionary) -> Button:
	var b := Button.new()
	var a: Dictionary = g["away"]
	var h: Dictionary = g["home"]
	if bool(g.get("final", false)):
		b.text = "%s %d
@ %s %d" % [a["abbr"], int(a["score"]), h["abbr"], int(h["score"])]
	else:
		b.text = "%s
@ %s" % [a["abbr"], h["abbr"]]
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.tooltip_text = FcScoreboardStrip.describe(g)
	b.pressed.connect(func() -> void: on["open_game"].call(int(g["id"])))
	if bool(g.get("user", false)):
		b.theme_type_variation = "PrimaryButton"
	return b


static func _week(ctx: FcOwnerContext, args: Dictionary, selected: FcDate, go: Callable, on: Dictionary) -> Control:
	var c := ctx.controller
	var start := selected.add_days(-selected.weekday())
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", FcUiTokens.SPACE_2)
	row.name = "WeekView"
	for i in 7:
		var d := start.add_days(i)
		var col := FcPanel.new("%s %d" % [FcCalendarGrid.WEEKDAYS[i], d.day], FcPanel.Variant.FLAT if d.to_iso() != selected.to_iso() else FcPanel.Variant.RAISED)
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.custom_minimum_size.x = 120
		var detail := FcCalendarData.day_detail(c, d.to_iso(), int(args["team"]), str(args["scope"]))
		for e in detail["events"]:
			col.add(FcStatusChip.make(str(e["title"]), FcStatusChip.Tone.WARNING))
		for g in detail["games"]:
			col.add(_game_button(ctx, g, on))
		if detail["games"].is_empty() and detail["events"].is_empty():
			var none := Label.new()
			none.text = "No games"
			none.theme_type_variation = "MutedLabel"
			col.add(none)
		var pick := FcButton.make("Select", FcButton.Variant.GHOST, func() -> void: go.call({"iso": d.to_iso()}))
		col.add(pick)
		row.add_child(col)
	return row


static func _day(ctx: FcOwnerContext, detail: Dictionary, on: Dictionary) -> Control:
	var box := VBoxContainer.new()
	box.name = "DayView"
	box.add_theme_constant_override("separation", FcUiTokens.SPACE_2)
	var games: Array = detail["games"]
	if games.is_empty():
		box.add_child(FcEmptyState.new("No games", "No game in this scope on %s." % detail["iso"], FcEmptyState.Kind.EMPTY))
	for g in games:
		box.add_child(_game_button(ctx, g, on))
	return box


static func _rail(ctx: FcOwnerContext, detail: Dictionary, args: Dictionary, on: Dictionary) -> Control:
	var c := ctx.controller
	var rail := VBoxContainer.new()
	rail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rail.custom_minimum_size.x = 320
	rail.add_theme_constant_override("separation", FcUiTokens.SPACE_3)
	rail.name = "DayRail"
	var day_panel := FcPanel.new(str(detail["iso"]), FcPanel.Variant.RAISED)
	var today := c.state.current_date.to_iso()
	var status := "Today" if str(detail["iso"]) == today else ("Played" if bool(detail["past"]) else ("Coming up" if str(detail["iso"]) > today else "No games processed"))
	day_panel.add(FcStatusChip.make(status.to_upper(), FcStatusChip.Tone.INFO))
	for e in detail["events"]:
		day_panel.add(FcStatLine.make("Event", str(e["title"]), true))
	var filters: Dictionary = args["filters"]
	if bool(filters.get("transactions", true)):
		for t in detail["transactions"]:
			var line := Label.new()
			line.text = str(t["text"])
			line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			day_panel.add(line)
	if bool(filters.get("injuries", true)):
		for i in detail["injuries"]:
			day_panel.add(FcStatLine.make("Injured", "%s (%s), out %d game%s: %s" % [i["name"], ctx.world().teams.get_by_id(int(i["team"])).identity.abbreviation if int(i["team"]) > 0 else "?", i["games"], "" if int(i["games"]) == 1 else "s", i["injury"]]))
		for r in detail["returns"]:
			day_panel.add(FcStatLine.make("Back", "%s returns" % r["name"]))
	if detail["games"].is_empty() and detail["events"].is_empty() and detail["transactions"].is_empty() and detail["injuries"].is_empty():
		var quiet := Label.new()
		quiet.text = "A quiet day."
		quiet.theme_type_variation = "MutedLabel"
		day_panel.add(quiet)
	var iso := str(detail["iso"])
	if on.has("sim_to") and iso > today and FcSeasonClock.new(c).can_advance():
		var sim := FcButton.make("Sim to this date", FcButton.Variant.PRIMARY, func() -> void: on["sim_to"].call(iso), "play")
		sim.name = "SimToDate"
		sim.tooltip_text = "Plays every day up to the morning of %s. The usual pauses still apply." % iso
		day_panel.add(sim)
	rail.add_child(day_panel)
	var coming := FcPanel.new("Coming up", FcPanel.Variant.SURFACE)
	var from_day := FcCalendarData.day_of(c.season(), today)
	var upcoming := FcLeagueCalendar.upcoming(c.season(), from_day, 4)
	if upcoming.is_empty():
		var none := Label.new()
		none.text = "No more events this season."
		none.theme_type_variation = "MutedLabel"
		coming.add(none)
	for e in upcoming:
		var days := int(e["day"]) - from_day
		coming.add(FcStatLine.make(str(e["title"]), "today" if days == 0 else ("in %d day%s (%s)" % [days, "" if days == 1 else "s", e["date"]])))
	coming.name = "ComingUp"
	rail.add_child(coming)
	return rail

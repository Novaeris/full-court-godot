class_name FcNetworkScreen
extends RefCounted
## The Full Court Network (N3 of D-080): the league's news desk for Owner and Career.
##   Header:  the Network title, today's date and the filters (all, my team, scores, transactions, injuries, awards, milestones).
##   Main:    the lead story, then the stories newest first as news cards (importance sets their size); a card opens what it is about: the
##            game (Game Center or summary), the player (profile), otherwise the club (its calendar).
##   Rail:    power rankings, the MVP race, and the archive of every finished season (champions and the main awards, kept forever).
## Every story comes from FcNetworkFeed, which only reads what the league stored.
## `args`: {"filter": FcNetworkFeed.FILTERS id}. `on`: {"go": Callable(args), "open_game": Callable(id), "open_player": Callable(id),
## "open_team": Callable(id)}.

const STORY_LIMIT := 40


static func build(ctx: FcOwnerContext, args: Dictionary, on: Dictionary) -> Control:
	var c := ctx.controller
	var w := ctx.world()
	var filter := str(args.get("filter", "all"))
	var feed := FcNetworkFeed.new(w, c.league_id, ctx.user_team_id())
	var list := feed.stories(filter, STORY_LIMIT, c.season())
	var box := VBoxContainer.new()
	box.name = "NetworkScreen"
	box.add_theme_constant_override("separation", FcUiTokens.SPACE_3)
	var head := HFlowContainer.new()
	head.add_theme_constant_override("h_separation", FcUiTokens.SPACE_3)
	head.add_theme_constant_override("v_separation", FcUiTokens.SPACE_2)
	var title := FcUiTables.label("FULL COURT NETWORK", FcUiTokens.TYPE_DISPLAY, true)
	title.theme_type_variation = "HeadingLabel"
	head.add_child(title)
	var date := FcUiTables.label(c.state.current_date.to_iso(), FcUiTokens.TYPE_BODY)
	date.theme_type_variation = "MutedLabel"
	date.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(date)
	box.add_child(head)
	var filters := FcChoiceGroup.new()
	filters.set_options(FcNetworkFeed.FILTERS, filter)
	filters.name = "NetworkFilter"
	filters.selected.connect(func(id: String) -> void: on["go"].call({"filter": id}))
	box.add_child(filters)
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", FcUiTokens.SPACE_4)
	var main := VBoxContainer.new()
	main.name = "NetworkStories"
	main.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main.size_flags_stretch_ratio = 2.2
	main.add_theme_constant_override("separation", FcUiTokens.SPACE_2)
	if list.is_empty():
		main.add_child(FcEmptyState.new("No stories yet", "Stories appear as the league plays: results, transactions, injuries, awards and milestones.", FcEmptyState.Kind.EMPTY))
	var top := FcNetworkFeed.lead(list)
	if not top.is_empty():
		var lead_card := _card(ctx, top, FcNewsCard.TIER_LEAD, on)
		lead_card.name = "LeadStory"
		main.add_child(lead_card)
	for s in list:
		if str(s["id"]) == str(top.get("id", "")):
			continue
		main.add_child(_card(ctx, s, int(s["tier"]), on))
	body.add_child(main)
	body.add_child(_rail(ctx, on))
	box.add_child(body)
	box.set_meta("stories", list)
	return box


static func _card(ctx: FcOwnerContext, s: Dictionary, tier: int, on: Dictionary) -> FcNewsCard:
	var data := {"headline": str(s["headline"]), "kind": str(s["tag"]), "date": str(s["date"]), "tier": tier, "tone": "gold" if bool(s["mine"]) else ""}
	if int(s["team"]) > 0:
		data["team_look"] = ctx.team_look(int(s["team"]))
	if not (s["players"] as Array).is_empty() and str(s["kind"]) != "game":
		data["player"] = FcPlayerPresentation.subject_for_player(ctx.world(), int(s["players"][0]))
	if str(data["tone"]) == "":
		data.erase("tone")
	var card := FcNewsCard.new().setup(data)
	card.activated.connect(func() -> void: open_story(s, on))
	return card


## What a story opens: its game, else its first player, else its club.
static func open_story(s: Dictionary, on: Dictionary) -> void:
	if int(s.get("game", 0)) > 0 and on.has("open_game"):
		on["open_game"].call(int(s["game"]))
	elif not (s.get("players", []) as Array).is_empty() and on.has("open_player"):
		on["open_player"].call(int(s["players"][0]))
	elif int(s.get("team", 0)) > 0 and on.has("open_team"):
		on["open_team"].call(int(s["team"]))


static func _rail(ctx: FcOwnerContext, on: Dictionary) -> Control:
	var c := ctx.controller
	var w := ctx.world()
	var rail := VBoxContainer.new()
	rail.name = "NetworkRail"
	rail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rail.custom_minimum_size.x = 340
	rail.add_theme_constant_override("separation", FcUiTokens.SPACE_3)
	var power := FcPanel.new("Power rankings", FcPanel.Variant.RAISED)
	power.name = "PowerRankings"
	var rows: Array = []
	for r in FcNetworkFeed.power_rankings(w, c.season()).slice(0, 10):
		rows.append({"id": int(r["team"]), "name": ctx.team_name(int(r["team"])), "detail": "%s  ·  last ten %s" % [r["record"], r["last_ten"]],
			"value": "%+.1f" % float(r["diff"]), "move": int(r["move"]), "team_look": ctx.team_look(int(r["team"]))})
	var table := FcRaceTable.new().set_entries(rows, "Rankings start once games are played")
	table.entry_activated.connect(func(id: int) -> void:
		if on.has("open_team"):
			on["open_team"].call(id))
	power.add(table)
	rail.add_child(power)
	var race := FcPanel.new("MVP race  ·  points / rebounds / assists", FcPanel.Variant.SURFACE)
	race.name = "MvpRace"
	var leaders: Array = []
	var mvp := FcNetworkFeed.mvp_race(w, c.season(), 5)
	for r in mvp:
		leaders.append({"id": int(r["player"]), "name": ctx.player_name(int(r["player"])), "detail": "%s  ·  %.1f / %.1f / %.1f" % [_abbr(w, int(r["team"])), r["ppg"], r["rpg"], r["apg"]],
			"value": "%.1f" % float(r["score"]), "gap": "" if r == mvp[0] else "-%.1f" % (float(mvp[0]["score"]) - float(r["score"]))})
	var race_table := FcRaceTable.new().set_entries(leaders, "The race starts once players have enough games")
	race_table.entry_activated.connect(func(id: int) -> void:
		if on.has("open_player"):
			on["open_player"].call(id))
	race.add(race_table)
	rail.add_child(race)
	var archive := FcPanel.new("Archive", FcPanel.Variant.SURFACE)
	archive.name = "NetworkArchive"
	var seasons := FcNetworkFeed.archive(w, c.league_id)
	if seasons.is_empty():
		var none := Label.new()
		none.text = "Champions and award winners are kept here once a season is finished."
		none.theme_type_variation = "MutedLabel"
		none.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		archive.add(none)
	for a in seasons.slice(0, 12):
		archive.add(FcStatLine.make("%d-%02d" % [a["year"], (int(a["year"]) + 1) % 100], "%s  ·  MVP %s" % [ctx.team_name(int(a["champion"])), ctx.player_name(int(a["mvp"])) if int(a["mvp"]) > 0 else "-"]))
	rail.add_child(archive)
	return rail


static func _abbr(w: FcWorld, team_id: int) -> String:
	var t: FcTeam = w.teams.get_by_id(team_id)
	return t.identity.abbreviation if t != null else "-"

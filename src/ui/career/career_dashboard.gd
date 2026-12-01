class_name FcCareerDashboard
extends RefCounted
## The Career Mode dashboard (D-079, UI/UX overhaul U4): a hero strip above the Career sections (the player large on the stage, name and
## number, ratings, level and XP, points to spend) and the dashboard at the top of the Card section (this season's line, the next games,
## the contract, honours and achievements, attribute groups against their ceilings, coach, teammates and the rival).
## Every value comes from FcCareerController (card, progress, season_line, relationships, rival), the season schedule, the player's
## contract and FcRecords honours: model() gathers them into one dictionary (tested), the view functions only draw it. Nothing is invented:
## a player without a team shows "Not signed yet", an empty season shows no averages, and no honours means an honest empty line.

const UPCOMING_LIMIT := 5
const HONOURS := [["mvp", "MVP", "trophy"], ["finals_mvp", "Finals MVP", "medal"], ["titles", "Championship", "crown"],
	["all_league_first", "All-League First Team", "award"], ["scoring_titles", "Scoring title", "flame"]]


## Everything the dashboard shows, read from the career. See the class comment for where each part comes from.
static func model(career: FcCareerController) -> Dictionary:
	var card := career.card()
	var progress := career.progress()
	var state := career.state
	var m := {"name": card["name"], "jersey": int(card["jersey"]), "position": card["position"], "secondary": card["secondary"], "archetype": card["archetype"],
		"age": int(card["age"]), "team": card["team"], "overall": int(card["overall"]), "potential": int(card["potential"]),
		"level": int(progress["level"]), "xp": int(progress["xp"]), "into_level": int(progress["into_level"]), "needed": maxi(1, int(progress["needed"])),
		"development_points": int(progress["development_points"]), "skill_points": int(progress["skill_points"]), "currency": int(progress["currency"]),
		"signed": career.is_signed(), "retired": career.is_retired(), "season_year": state.current_season,
		"season": {}, "upcoming": [], "contract": {}, "honours": [], "achievements": [], "groups": [], "relationships": career.relationships(), "rival": career.rival(),
		"body": "%d cm  ·  %d kg  ·  wingspan %d cm" % [card["height_cm"], card["weight_kg"], card["wingspan_cm"]]}
	var line := career.season_line()
	if int(line.get("games", 0)) > 0:
		m["season"] = line
	m["upcoming"] = upcoming_games(career)
	var c := state.world.active_contract_of(career.profile().player_id)
	if c != null:
		var years: Array = []
		for y in c.years:
			years.append({"season": y.season, "salary": y.salary})
		m["contract"] = {"salary": c.salary_for(state.current_season), "end": c.end_season(), "years_left": maxi(0, c.end_season() - state.current_season + 1),
			"years": years, "team": state.world.team_display_name(c.team_id)}
	var g := career.game()
	if g != null:
		var honours := FcRecords.new(state.world, g.league_id).honours_of(career.profile().player_id)
		for h in HONOURS:
			if int(honours.get(h[0], 0)) > 0:
				m["honours"].append({"key": h[0], "label": h[1], "icon": h[2], "count": int(honours[h[0]])})
	var milestone_defs: Dictionary = FcCareerRules.rules().get("milestones", {})
	for key in progress["milestones"]:
		m["achievements"].append(str(milestone_defs.get(str(key), {}).get("name", str(key).replace("_", " ").capitalize())))
	for group in card["groups"]:
		var rows: Array = group["rows"]
		if rows.is_empty():
			continue
		var now := 0.0
		var ceiling := 0.0
		for r in rows:
			now += float(r[1])
			ceiling += float(r[2])
		m["groups"].append({"name": str(group["name"]), "value": roundi(now / rows.size()), "ceiling": roundi(ceiling / rows.size())})
	return m


## The career team's next unplayed games in date order: [{"date", "opponent", "opponent_id", "home"}] (at most UPCOMING_LIMIT).
static func upcoming_games(career: FcCareerController) -> Array:
	var g := career.game()
	if g == null or career.is_retired():
		return []
	var team_id := career.state.user_team_id
	var season := g.season()
	var games: Array = []
	for game in season.team_games(team_id):
		if not game.played:
			games.append(game)
	games.sort_custom(func(a: FcScheduledGame, b: FcScheduledGame) -> bool: return a.day < b.day)
	var out: Array = []
	for game in games.slice(0, UPCOMING_LIMIT):
		var home: bool = game.home_id == team_id
		var opponent_id: int = game.away_id if home else game.home_id
		out.append({"date": season.date_of_day(game.day).to_iso(), "opponent": career.state.world.team_display_name(opponent_id), "opponent_id": opponent_id, "home": home})
	return out


# --- views ----------------------------------------------------------------------------------------------------------------------

## The hero strip above the sections. `subject` is the player's look (FcPlayerPresentation.from_career(...)["subject"]).
static func hero(m: Dictionary, subject: Dictionary, open_profile: Callable) -> Control:
	var panel := PanelContainer.new()
	panel.theme_type_variation = "HeroPanel"
	panel.name = "CareerHero"
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", FcUiTokens.SPACE_6)
	row.add_theme_constant_override("v_separation", FcUiTokens.SPACE_3)
	panel.add_child(row)
	row.add_child(FcShowcaseStage.new().setup(subject, 150))
	var who := VBoxContainer.new()
	who.add_theme_constant_override("separation", FcUiTokens.SPACE_2)
	who.custom_minimum_size.x = 320
	who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	who.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var caption := FcUiTables.label(("CAREER MODE  ·  %s" % str(m["archetype"])).to_upper(), FcUiTokens.TYPE_SMALL)
	caption.theme_type_variation = "CaptionLabel"
	who.add_child(caption)
	var name_label := FcUiTables.label("%s   #%d" % [m["name"], m["jersey"]], FcUiTokens.TYPE_DISPLAY_XL, true)
	name_label.name = "PlayerName"
	who.add_child(name_label)
	var chips := HFlowContainer.new()
	chips.add_theme_constant_override("h_separation", FcUiTokens.SPACE_2)
	var position := str(m["position"]) + (("/" + str(m["secondary"])) if str(m["secondary"]) != "" else "")
	chips.add_child(FcStatusChip.make(position, FcStatusChip.Tone.NEUTRAL))
	chips.add_child(FcStatusChip.make(str(m["archetype"]), FcStatusChip.Tone.INFO))
	chips.add_child(FcStatusChip.make("Age %d" % m["age"], FcStatusChip.Tone.NEUTRAL))
	chips.add_child(FcStatusChip.make(str(m["team"]), FcStatusChip.Tone.SUCCESS if m["signed"] else FcStatusChip.Tone.WARNING))
	who.add_child(chips)
	var level_row := HBoxContainer.new()
	level_row.add_theme_constant_override("separation", FcUiTokens.SPACE_3)
	level_row.add_child(FcUiTables.label("Level %d" % m["level"], FcUiTokens.TYPE_H2, true))
	var bar := FcProgress.new(FcProgress.Variant.GOLD)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.set_progress(float(m["into_level"]), float(m["needed"]))
	bar.tooltip_text = "%d of %d XP to the next level" % [m["into_level"], m["needed"]]
	level_row.add_child(bar)
	var xp := FcUiTables.label("XP %d (%d of %d to the next level)" % [m["xp"], m["into_level"], m["needed"]], FcUiTokens.TYPE_SMALL)
	xp.theme_type_variation = "MutedLabel"
	who.add_child(level_row)
	who.add_child(xp)
	if str(m.get("body", "")) != "":
		var body := FcUiTables.label(str(m["body"]), FcUiTokens.TYPE_SMALL)
		body.theme_type_variation = "MutedLabel"
		who.add_child(body)
	row.add_child(who)
	var ratings := HBoxContainer.new()
	ratings.add_theme_constant_override("separation", FcUiTokens.SPACE_4)
	ratings.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ratings.add_child(_rating("Overall", int(m["overall"])))
	ratings.add_child(_rating("Potential", int(m["potential"])))
	row.add_child(ratings)
	var side := VBoxContainer.new()
	side.add_theme_constant_override("separation", FcUiTokens.SPACE_2)
	side.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var points := FcUiTables.label("Development points %d
Skill points %d" % [m["development_points"], m["skill_points"]], FcUiTokens.TYPE_H3, true)
	points.name = "CareerPoints"
	points.tooltip_text = "Development points raise attributes up to your potential; skill points unlock badges."
	side.add_child(points)
	var profile_button := FcButton.make("Player profile", FcButton.Variant.SECONDARY, open_profile, "user")
	profile_button.size_flags_horizontal = Control.SIZE_SHRINK_END
	side.add_child(profile_button)
	row.add_child(side)
	return panel


static func _rating(caption: String, value: int) -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", FcUiTokens.SPACE_1)
	var badge := FcRatingBadge.new(value, FcRatingBadge.Size.LARGE)
	badge.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(badge)
	var l := FcUiTables.label(caption, FcUiTokens.TYPE_SMALL)
	l.theme_type_variation = "CaptionLabel"
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(l)
	return box


## The dashboard panels at the top of the Card section. `world` resolves the opponents' crests.
static func panels(m: Dictionary, world: FcWorld) -> Control:
	var root := VBoxContainer.new()
	root.name = "CareerDashboard"
	root.add_theme_constant_override("separation", FcUiTokens.SPACE_4)
	var top := _flow()
	top.add_child(_season_panel(m))
	top.add_child(_upcoming_panel(m, world))
	root.add_child(top)
	var middle := _flow()
	middle.add_child(_contract_panel(m))
	middle.add_child(_honours_panel(m))
	middle.add_child(_groups_panel(m))
	root.add_child(middle)
	root.add_child(_people_panel(m))
	FcMotion.stagger(top.get_children() + middle.get_children())
	return root


static func _flow() -> HFlowContainer:
	var f := HFlowContainer.new()
	f.add_theme_constant_override("h_separation", FcUiTokens.SPACE_4)
	f.add_theme_constant_override("v_separation", FcUiTokens.SPACE_4)
	return f


static func _panel(title: String, min_width: int, node_name: String) -> FcPanel:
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


static func _season_panel(m: Dictionary) -> Control:
	var p := _panel("Season %d-%02d" % [m["season_year"], (int(m["season_year"]) + 1) % 100], 380, "SeasonPanel")
	var line: Dictionary = m["season"]
	if line.is_empty():
		p.add(_muted("No games played yet this season. Your averages appear after your first game."))
		return p
	var strip := FcKpiStrip.new()
	strip.set_items([{"label": "Points", "value": "%.1f" % float(line["points"])}, {"label": "Rebounds", "value": "%.1f" % float(line["rebounds"])},
		{"label": "Assists", "value": "%.1f" % float(line["assists"])}, {"label": "Minutes", "value": "%.1f" % float(line["minutes"])}])
	p.add(strip)
	strip.count_up()
	p.add(_muted("%d game%s played  ·  %.1f steals and %.1f blocks a game" % [line["games"], "" if int(line["games"]) == 1 else "s", float(line["steals"]), float(line["blocks"])]))
	return p


static func _upcoming_panel(m: Dictionary, world: FcWorld) -> Control:
	var p := _panel("Upcoming games", 340, "UpcomingPanel")
	var games: Array = m["upcoming"]
	if games.is_empty():
		p.add(_muted("Sign with a team to see your schedule." if not m["signed"] else "No games left in the regular season."))
		return p
	for game in games:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", FcUiTokens.SPACE_3)
		row.name = "UpcomingGame"
		row.set_meta("upcoming_game", true)
		var date := FcUiTables.label(str(game["date"]), FcUiTokens.TYPE_SMALL)
		date.theme_type_variation = "MutedLabel"
		date.custom_minimum_size.x = 96
		row.add_child(date)
		var where := FcUiTables.label("vs" if game["home"] else "at", FcUiTokens.TYPE_SMALL)
		where.custom_minimum_size.x = 22
		row.add_child(where)
		var team: FcTeam = world.teams.get_by_id(int(game["opponent_id"])) if world != null else null
		if team != null:
			var chip := FcTeamChip.new().setup(FcTeamLook.resolve(FcTeamLook.subject_for_team(world, team)), str(game["opponent"]), 22)
			chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(chip)
		else:
			row.add_child(FcUiTables.label(str(game["opponent"])))
		p.add(row)
	return p


static func _contract_panel(m: Dictionary) -> Control:
	var p := _panel("Contract", 300, "ContractPanel")
	var c: Dictionary = m["contract"]
	if c.is_empty():
		p.add(_muted("No contract yet. You sign one when a team drafts or signs you."))
		return p
	var strip := FcKpiStrip.new()
	strip.set_items([{"label": "This season", "value": FcUiTables.money(int(c["salary"]))}, {"label": "Years left", "value": str(c["years_left"])}])
	p.add(strip)
	if (c["years"] as Array).size() > 1:
		var bar := FcContractBar.new().setup(c["years"], int(m["season_year"]))
		bar.custom_minimum_size = Vector2(260, 96)
		p.add(bar)
	p.add(_muted("With %s through %d." % [c["team"], c["end"]]))
	return p


static func _honours_panel(m: Dictionary) -> Control:
	var p := _panel("Honours and achievements", 300, "HonoursPanel")
	var honours: Array = m["honours"]
	for h in honours:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", FcUiTokens.SPACE_2)
		row.add_child(FcUiIcons.rect(str(h["icon"]), FcUiTokens.GOLD, 20))
		row.add_child(FcUiTables.label("%s  x%d" % [h["label"], h["count"]], FcUiTokens.TYPE_BODY, true))
		p.add(row)
	var achievements: Array = m["achievements"]
	if not achievements.is_empty():
		var chips := HFlowContainer.new()
		chips.add_theme_constant_override("h_separation", FcUiTokens.SPACE_2)
		chips.add_theme_constant_override("v_separation", FcUiTokens.SPACE_2)
		for a in achievements:
			chips.add_child(FcStatusChip.make(str(a), FcStatusChip.Tone.SUCCESS))
		p.add(chips)
	if honours.is_empty() and achievements.is_empty():
		p.add(_muted("Nothing yet. League awards and career milestones (first game, a double-double, a finished season) appear here."))
	return p


static func _groups_panel(m: Dictionary) -> Control:
	var p := _panel("Attribute groups", 300, "GroupsPanel")
	for g in m["groups"]:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", FcUiTokens.SPACE_3)
		var label := FcUiTables.label(str(g["name"]), FcUiTokens.TYPE_SMALL)
		label.custom_minimum_size.x = 84
		row.add_child(label)
		var bar := FcProgress.new()
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar.set_progress(float(g["value"]), 99.0)
		bar.tooltip_text = "Average now %d; your build can reach %d" % [g["value"], g["ceiling"]]
		row.add_child(bar)
		var value := FcUiTables.label("%d / %d" % [g["value"], g["ceiling"]], FcUiTokens.TYPE_SMALL)
		value.theme_type_variation = "NumericLabel"
		value.custom_minimum_size.x = 56
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(value)
		p.add(row)
	p.add(_muted("Average now / what your build can reach."))
	return p


static func _people_panel(m: Dictionary) -> Control:
	var p := _panel("Coach, teammates and rival", 300, "PeoplePanel")
	var r: Dictionary = m["relationships"]
	var strip := FcKpiStrip.new()
	var items: Array = [{"label": "Coach trust", "value": "%d" % int(r.get("coach_trust", 0)), "delta": str(r.get("coach_label", ""))},
		{"label": "Chemistry", "value": "%d" % int(r.get("chemistry", 0)), "delta": str(r.get("chemistry_label", ""))}]
	var rival: Dictionary = m["rival"]
	if not rival.is_empty():
		items.append({"label": "Rival", "value": str(rival["name"]), "delta": "%s  ·  %d-%d against him" % [rival["team"], rival["wins"], rival["losses"]]})
	strip.set_items(items)
	p.add(strip)
	return p

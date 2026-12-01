class_name FcOwnerLeague
extends RefCounted
## The League tab: stat leaders, champions and all-time leaders.
## Moved out of FcApp unchanged in behaviour (Franchise Experience Overhaul M1, D-077); built from a FcOwnerContext like the other Owner tabs.
## Since D-080 N2 it also lists the latest season's awards.

## Player awards in the order they are shown (season engine keys).
const AWARD_NAMES := [["mvp", "Most Valuable Player"], ["finals_mvp", "Finals MVP"], ["roy", "Rookie of the Year"], ["dpoy", "Defensive Player of the Year"],
	["sixth_player", "Sixth Player of the Year"], ["mip", "Most Improved Player"], ["scoring_champion", "Scoring champion"], ["rebounding_champion", "Rebounding leader"],
	["assists_leader", "Assists leader"], ["steals_leader", "Steals leader"], ["blocks_leader", "Blocks leader"]]


static func build(ctx: FcOwnerContext) -> Control:
	var controller := ctx.controller
	var box := VBoxContainer.new()
	var w := controller.state.world
	var s := controller.season()
	var stats := s.stats
	var row := HBoxContainer.new()
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for entry in [["Points", "points"], ["Rebounds", "rebounds"], ["Assists", "ast"]]:
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_child(FcUiTables.label("%s per game" % entry[0], FcUiTokens.TYPE_H3, true))
		var rows: Array = []
		var min_games := maxi(1, floori(controller.season().next_day / 4.0)) if s.status == FcSeason.Status.REGULAR else 20
		for pid in stats.leaders(entry[1], mini(min_games, 20), 10):
			var l: Dictionary = stats.lines[pid]
			var t: FcTeam = w.teams.get_by_id(l["team"])
			rows.append([l["name"], t.identity.abbreviation if t != null else "", "%.1f" % stats.per_game(pid, entry[1])])
		col.add_child(FcTable.from_strings(["Player", "Team", entry[0]], rows, [0, 50, 60]))
		row.add_child(col)
	box.add_child(row)
	var history: Array = []
	for season in w.seasons.all():
		if season.status == FcSeason.Status.COMPLETE:
			history.append(["%d-%02d" % [season.year, (season.year + 1) % 100], ctx.team_name(season.champion_id), ctx.team_name(season.runner_up_id),
				ctx.player_name(season.awards.get("mvp", 0))])
	history.reverse()
	box.add_child(FcUiTables.label("Champions", FcUiTokens.TYPE_H3, true))
	box.add_child(FcTable.from_strings(["Season", "Champion", "Runner-up", "MVP"], history))
	box.add_child(season_awards_table(ctx))
	var all_time := HBoxContainer.new()
	all_time.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for entry in [["points", "Points"], ["rebounds", "Rebounds"], ["ast", "Assists"]]:
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_child(FcUiTables.label("All-time %s" % entry[1].to_lower(), FcUiTokens.TYPE_H3, true))
		var leader_rows: Array = []
		for pid in w.career_leaders(entry[0], 8):
			var totals := w.career_totals(pid)
			var p: FcPlayer = w.players.get_by_id(pid)
			leader_rows.append([p.identity.full_name() + ("" if p.status == FcPlayer.Status.RETIRED else " *"), totals["seasons"], totals[entry[0]]])
		col.add_child(FcTable.from_strings(["Player (* active)", "Seasons", entry[1]], leader_rows, [0, 70, 80]))
		all_time.add_child(col)
	box.add_child(all_time)
	return box


## The latest finished season's awards (D-080 N2): every award the season engine gave, with the winner and his club then.
static func season_awards_table(ctx: FcOwnerContext) -> Control:
	var box := VBoxContainer.new()
	box.name = "SeasonAwards"
	var w := ctx.world()
	var latest: FcSeason = null
	for season in w.seasons.all():
		if season.status == FcSeason.Status.COMPLETE and season.league_id == ctx.controller.league_id and (latest == null or season.year > latest.year):
			latest = season
	if latest == null:
		return box
	box.add_child(FcUiTables.label("Awards %d-%02d" % [latest.year, (latest.year + 1) % 100], FcUiTokens.TYPE_H3, true))
	var rows: Array = []
	for pair in AWARD_NAMES:
		if latest.awards.has(pair[0]):
			var pid := int(latest.awards[pair[0]])
			var team := 0
			if latest.stats.lines.has(pid):
				team = int(latest.stats.lines[pid]["team"])
			elif latest.playoff_stats.lines.has(pid):
				team = int(latest.playoff_stats.lines[pid]["team"])
			rows.append([pair[1], ctx.player_name(pid), ctx.team_name(team) if team > 0 else ""])
	if latest.awards.has("coach_of_year_team"):
		rows.append(["Coach of the Year", "Head coach", ctx.team_name(int(latest.awards["coach_of_year_team"]))])
	box.add_child(FcTable.from_strings(["Award", "Winner", "Club"], rows))
	return box


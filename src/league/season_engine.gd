class_name FcSeasonEngine
extends RefCounted
## Plays a season: builds the calendar, simulates days of the regular season,
## builds the playoff bracket from the standings, plays the series, and
## records the champion, final standings and awards.
##
## The engine never changes players or teams; it only fills in the FcSeason.
## Game style comes from the league rules' `sim_era`. Rosters are read when the
## engine is created (or after refresh_teams()), so change rosters between
## seasons, not during one.

const PLAYOFF_GAP_DAYS := 5

var _world: FcWorld
var _ratings := FcPlayerRatings.load_default()
var _sim: FcGameSimulator
var _teams: Dictionary = {}
## Teams whose owner sets prices and marketing (Owner Mode); AI teams are automatic.
var human_teams: Array[int] = []
## Teams whose box scores are kept (the owner's team) and whose events become news.
var watched_teams: Array[int] = []
## Career Mode: {player id: {composite: bonus}} for the career player's equipped badges (empty in every other mode).
var composite_bonuses: Dictionary = {}
## Career Mode: {player id: {"role_bonus", "minutes_pref", "usage_pref"}} for the career player (empty elsewhere).
var role_inputs: Dictionary = {}
## Players whose game logs are kept even when their team is not watched (the Career player).
var logged_players: Array[int] = []
# What the day being played has done (reset by play_day / play_playoff_day): the day log entry is built from these.
var _day_injuries: Array = []
var _day_returns: Array = []


func _init(world: FcWorld, era: String = "") -> void:
	_world = world
	_sim = FcGameSimulator.new({}, era)


## Engine whose game style follows the league's rules.
static func for_league(world: FcWorld, league_id: int) -> FcSeasonEngine:
	var rules := world.rules_of_league(league_id)
	return FcSeasonEngine.new(world, rules.sim_era if rules != null else "")


func refresh_teams() -> void:
	_teams.clear()


## Creates a season with its full calendar and stores it in the world.
func start_season(league_id: int, year: int, start_date: FcDate, rng: FcRng) -> FcSeason:
	var league: FcLeague = _world.leagues.get_by_id(league_id)
	var rules := _world.rules_of_league(league_id)
	var season := FcSeason.new(_world.ids.next_id(FcWorld.KIND_SEASON))
	season.league_id = league_id
	season.year = year
	season.start_date = start_date
	season.games = FcScheduleBuilder.build(league, rules.season, rng.fork("calendar"))
	for g in season.games:
		g.id = _world.ids.next_id(FcScheduledGame.KIND)
	_world.seasons.add(season)
	return season


func standings_of(season: FcSeason) -> FcStandings:
	return FcStandings.compute(_world.leagues.get_by_id(season.league_id), season.games)


# --- regular season ------------------------------------------------------------

## Plays every game of the next day on the calendar (possibly none: a rest day).
## Returns the number of games played.
func play_day(season: FcSeason, rng: FcRng) -> int:
	if season.status == FcSeason.Status.PENDING:
		season.status = FcSeason.Status.REGULAR
	if season.status != FcSeason.Status.REGULAR or season.regular_season_complete():
		return 0
	var played := 0
	_day_injuries = []
	_day_returns = []
	var ids: Array = []
	for g in season.games_on_day(season.next_day):
		if not g.played:
			_play_game(season, g, rng, false)
			played += 1
			ids.append(g.id)
	_log_day(season, season.next_day, ids, true)
	season.next_day += 1
	return played


## The day log entry of a processed day (D-077 B): the games played, new injuries, returns and (regular season) the standings checksum.
func _log_day(season: FcSeason, day: int, game_ids: Array, with_checksum: bool) -> void:
	var entry: Dictionary = season.day_log.get(day, {"g": [], "i": [], "r": [], "e": [], "t": []})
	entry["g"].append_array(game_ids)
	entry["i"].append_array(_day_injuries)
	entry["r"].append_array(_day_returns)
	if with_checksum:
		entry["c"] = FcSimIntegrity.standings_checksum(standings_of(season))
	season.day_log[day] = entry


func play_days(season: FcSeason, days: int, rng: FcRng) -> int:
	var total := 0
	for i in days:
		if season.regular_season_complete():
			break
		total += play_day(season, rng)
	return total


func play_regular_season(season: FcSeason, rng: FcRng) -> void:
	while not season.regular_season_complete():
		play_day(season, rng)


# --- playoffs --------------------------------------------------------------------

## Builds the bracket from the final standings. Requires a finished regular season.
func start_playoffs(season: FcSeason) -> FcPlayoffs:
	var league: FcLeague = _world.leagues.get_by_id(season.league_id)
	var rules := _world.rules_of_league(season.league_id)
	season.playoffs = FcPlayoffBuilder.build(league, standings_of(season), rules.playoffs)
	season.status = FcSeason.Status.PLAYOFFS
	return season.playoffs


## Plays the next game of every series that is ready. Returns how many games were played.
func play_playoff_day(season: FcSeason, rng: FcRng) -> int:
	var po := season.playoffs
	if season.status != FcSeason.Status.PLAYOFFS or po == null:
		return 0
	var day := season.next_playoff_day()
	var played := 0
	var any_finished := false
	_day_injuries = []
	_day_returns = []
	var ids: Array = []
	for s in po.ready_series():
		var home := s.next_home_team()
		var away := s.team_b if home == s.team_a else s.team_a
		var g := FcScheduledGame.new(day, home, away)
		g.series = s.number
		g.id = _world.ids.next_id(FcScheduledGame.KIND)
		ids.append(g.id)
		_play_game(season, g, rng, true)
		season.games.append(g)
		if s.record_game(g.winner_id()):
			any_finished = true
		played += 1
	if any_finished:
		FcPlayoffBuilder.advance(po)
	_log_day(season, day, ids, false)
	po.day += 1
	if po.is_complete():
		finish_season(season)
	return played


func play_playoffs(season: FcSeason, rng: FcRng) -> void:
	if season.status == FcSeason.Status.REGULAR and season.regular_season_complete():
		start_playoffs(season)
	var guard := 400
	while season.status == FcSeason.Status.PLAYOFFS and guard > 0:
		play_playoff_day(season, rng)
		guard -= 1


## Plays everything that remains and returns the champion's team id.
func play_full_season(season: FcSeason, rng: FcRng) -> int:
	play_regular_season(season, rng)
	play_playoffs(season, rng)
	return season.champion_id


func finish_season(season: FcSeason) -> void:
	var standings := standings_of(season)
	season.final_standings = []
	for t in standings.league_ranking():
		season.final_standings.append([t, standings.records[t]["w"], standings.records[t]["l"]])
	if season.playoffs != null:
		season.champion_id = season.playoffs.champion_id()
		season.runner_up_id = season.playoffs.runner_up_id()
	season.awards = compute_awards(season, standings)
	season.status = FcSeason.Status.COMPLETE
	_world.record_career(season)
	_record_ratings(season.year)
	var end_day := FcLeagueCalendar.last_game_day(season)
	var end_date := season.date_of_day(end_day)
	_world.add_news(end_date, "champion", "%s are the %d-%02d champions, beating %s" % [_world.team_display_name(season.champion_id), season.year, (season.year + 1) % 100, _world.team_display_name(season.runner_up_id)], season.champion_id)
	if season.awards.has("mvp"):
		_world.add_news(end_date, "award", "%s is the %d-%02d Most Valuable Player" % [_world.player_name(season.awards["mvp"]), season.year, (season.year + 1) % 100])
	for pair in [["roy", "Rookie of the Year"], ["dpoy", "Defensive Player of the Year"], ["sixth_player", "Sixth Player of the Year"], ["mip", "Most Improved Player"]]:
		if season.awards.has(pair[0]):
			_world.add_news(end_date, "award", "%s is the %d-%02d %s" % [_world.player_name(season.awards[pair[0]]), season.year, (season.year + 1) % 100, pair[1]])
	if season.awards.has("coach_of_year_team"):
		_world.add_news(end_date, "award", "The coach of %s is the %d-%02d Coach of the Year" % [_world.team_display_name(season.awards["coach_of_year_team"]), season.year, (season.year + 1) % 100], int(season.awards["coach_of_year_team"]))
	if season.awards.has("scoring_champion"):
		_world.add_news(end_date, "award", "%s wins the scoring title with %.1f points a game" % [_world.player_name(season.awards["scoring_champion"]), season.stats.per_game(season.awards["scoring_champion"], "points")])
	if _world.businesses.count() > 0:
		FcFinanceEngine.new(_world).settle(season.league_id, season, human_teams)


## Every active player's overall and potential at the end of the season (the profile's rating history).
func _record_ratings(year: int) -> void:
	for p in _world.players.all():
		if p.status == FcPlayer.Status.ACTIVE:
			_world.record_rating(p.id, year, roundi(_ratings.overall(p)), p.development.potential)


# --- awards ------------------------------------------------------------------------

## A simple all-around value score: per-game production, scaled by team success.
static func value_score(stats: FcSeasonStats, player_id: int) -> float:
	return stats.per_game(player_id, "points") + 1.2 * stats.per_game(player_id, "rebounds") \
		+ 1.5 * stats.per_game(player_id, "ast") + 2.0 * stats.per_game(player_id, "stl") \
		+ 2.0 * stats.per_game(player_id, "blk") - 0.8 * stats.per_game(player_id, "tov")


func compute_awards(season: FcSeason, standings: FcStandings) -> Dictionary:
	var awards := {}
	var stats := season.stats
	var min_games := maxi(1, floori(standings.games_played(standings.league_ranking()[0]) * 0.6))
	var scoring := stats.leaders("points", min_games, 1)
	if not scoring.is_empty():
		awards["scoring_champion"] = scoring[0]
	for pair in [["rebounds", "rebounding_champion"], ["ast", "assists_leader"], ["stl", "steals_leader"], ["blk", "blocks_leader"]]:
		var best := stats.leaders(pair[0], min_games, 1)
		if not best.is_empty():
			awards[pair[1]] = best[0]
	var candidates: Array[int] = []
	for pid in stats.lines:
		if stats.lines[pid]["gp"] >= min_games:
			candidates.append(int(pid))
	var scored := {}
	for pid in candidates:
		scored[pid] = value_score(stats, pid) * (0.5 + standings.win_pct(int(stats.lines[pid]["team"])))
	candidates.sort_custom(func(a: int, b: int): return scored[a] > scored[b] if scored[a] != scored[b] else a < b)
	if not candidates.is_empty():
		awards["mvp"] = candidates[0]
		awards["all_league_first"] = candidates.slice(0, 5)
		awards["all_league_second"] = candidates.slice(5, 10)
		awards["all_league_third"] = candidates.slice(10, 15)
	_expanded_awards(season, standings, candidates, awards)
	# Finals MVP: best producer on the champion's roster in the playoffs
	if season.playoffs != null and season.playoffs.champion_id() > 0:
		var champion := season.playoffs.champion_id()
		var best_id := 0
		var best_value := -INF
		for pid in season.playoff_stats.lines:
			if season.playoff_stats.lines[pid]["team"] == champion:
				var v := value_score(season.playoff_stats, int(pid))
				if v > best_value:
					best_value = v
					best_id = int(pid)
		if best_id > 0:
			awards["finals_mvp"] = best_id
	return awards


## The regular-season awards beyond the MVP (D-080 N2), every one from the season's own statistics and the stored history:
##   roy           Rookie of the Year: the best value score among the players taken in the draft before this season (a league's first
##                 season has no rookie class, so no award: generated veterans carry no "years in the league");
##   dpoy          Defensive Player: steals and blocks count double, defensive rebounds a little, per 36 minutes (at least 20 minutes a
##                 game), scaled by the team's win percentage (so it rewards defenders, not simply the busiest star);
##   sixth_player  the best value score among players who started fewer than half their games;
##   mip           Most Improved: the largest rise in value score over the player's previous season (with at least half the games then);
##   coach_of_year_team  the club whose win percentage rose most over last season (the best record in a league's first season).
## `candidates` are the players with enough games. An award is left out when nobody qualifies.
func _expanded_awards(season: FcSeason, standings: FcStandings, candidates: Array[int], awards: Dictionary) -> void:
	var stats := season.stats
	var min_games := maxi(1, floori(standings.games_played(standings.league_ranking()[0]) * 0.6))
	var best := {"roy": [0, -INF], "dpoy": [0, -INF], "sixth_player": [0, -INF], "mip": [0, 0.0]}
	var previous := _world.season_of(season.league_id, season.year - 1)
	var rookies := {}
	if previous != null:
		for row in previous.draft:
			rookies[int(row[3])] = true
	for pid in candidates:
		var l: Dictionary = stats.lines[pid]
		var value := value_score(stats, pid)
		var rows: Array = _world.careers.get(pid, [])
		var earlier: Array = rows.filter(func(r: Array) -> bool: return int(r[0]) < season.year and int(r[2]) > 0)
		if rookies.has(pid) and value > float(best["roy"][1]):
			best["roy"] = [pid, value]
		var minutes := float(l["seconds"]) / 60.0
		var defense := (2.0 * float(l["stl"]) + 2.0 * float(l["blk"]) + 0.6 * float(l["dreb"])) * 36.0 / maxf(1.0, minutes) * (0.5 + standings.win_pct(int(l["team"])))
		if minutes >= 20.0 * float(l["gp"]) and defense > float(best["dpoy"][1]):
			best["dpoy"] = [pid, defense]
		if int(l.get("gs", 0)) * 2 < int(l["gp"]) and value > float(best["sixth_player"][1]):
			best["sixth_player"] = [pid, value]
		for r in earlier:
			if int(r[0]) == season.year - 1 and int(r[2]) * 2 >= min_games:
				var last := (float(r[4]) + 1.2 * float(int(r[11]) + int(r[12])) + 1.5 * float(r[13]) + 2.0 * float(r[14]) + 2.0 * float(r[15]) - 0.8 * float(r[16])) / float(r[2])
				if value - last > float(best["mip"][1]):
					best["mip"] = [pid, value - last]
	for key in best:
		if int(best[key][0]) > 0:
			awards[key] = int(best[key][0])
	var coach_team := 0
	var coach_gain := -INF
	for tid in standings.league_ranking():
		var gain := standings.win_pct(tid)
		if previous != null and not previous.final_standings.is_empty():
			var last_pct := -1.0
			for row in previous.final_standings:
				if int(row[0]) == tid:
					last_pct = float(row[1]) / maxf(1.0, float(row[1]) + float(row[2]))
			if last_pct < 0.0:
				continue   # a club new to the league (expansion) has no last season to improve on
			gain -= last_pct
		if gain > coach_gain:
			coach_gain = gain
			coach_team = tid
	if coach_team > 0:
		awards["coach_of_year_team"] = coach_team


# --- injuries -----------------------------------------------------------------------

## Newly hurt players start missing games; every injured player of the two teams that
## just played is one game closer to returning. Severe injuries cost athleticism for good.
func _apply_injuries(box: FcBoxScore, year: int = 0) -> void:
	var fresh := {}
	for row in box.injuries:
		var p: FcPlayer = _world.players.get_by_id(row[0])
		if p == null:
			continue
		p.games_out = row[1]
		p.injury = row[2]
		fresh[p.id] = true
		var owner_team := _world.team_of_player(p.id)
		if owner_team != null:
			# good rehabilitation staff shorten injuries by up to 15%, poor staff lengthen them
			var rehab := _team(owner_team.id).tactics["rehabilitation"] as float
			var clinic: FcTeamBusiness = _world.businesses.get_by_id(owner_team.id)
			var clinic_factor := 1.0 - 0.06 * (clinic.medical_level if clinic != null else 0)
			p.games_out = maxi(1, roundi(row[1] * (1.15 - rehab / 333.0) * clinic_factor))
		_world.record_injury(p.id, year, str(row[2]), p.games_out, row[1] >= 60)
		_day_injuries.append([p.id, p.games_out, str(row[2]), owner_team.id if owner_team != null else 0])
		if row[1] >= 60:
			for key in ["speed", "agility", "vertical", "stamina"]:
				p.attributes.set_clamped(key, p.attributes.get_value(key) - severe_loss(p.id, key))
		var owner := _world.team_of_player(p.id)
		if owner != null:
			_teams.erase(owner.id)
	for side in 2:
		var team: FcTeam = _world.teams.get_by_id(box.team_ids[side])
		for pid in team.roster.player_ids:
			var q: FcPlayer = _world.players.get_by_id(pid)
			if q.games_out > 0 and not fresh.has(pid):
				q.games_out -= 1
				if q.games_out == 0:
					q.injury = ""
					_teams.erase(team.id)
					_day_returns.append([pid, team.id])


## A small, deterministic permanent loss (1-3 points) for a severe injury.
static func severe_loss(player_id: int, key: String) -> int:
	return 1 + absi(hash("%d:%s" % [player_id, key])) % 3


# --- news and box scores -----------------------------------------------------------------

func _record_news_and_box(season: FcSeason, g: FcScheduledGame, box: FcBoxScore, log: FcGameEventLog = null) -> void:
	var date := season.date_of_day(g.day)
	var watched := watched_teams.has(g.home_id) or watched_teams.has(g.away_id)
	if watched or season.followed.has(g.id):
		var entry := {"day": g.day, "series": g.series, "box": box.to_dict(),
			"events": log.to_dict() if log != null else {"rows": []}, "game_id": g.id}
		var ring: Array = season.recent_boxes if watched else season.followed_boxes
		ring.append(entry)
		if ring.size() > FcSeason.RECENT_BOX_LIMIT:
			ring.pop_front()
	for p in box.players:
		if p.seconds > 0 and (watched_teams.has(p.team_id) or logged_players.has(p.player_id)):
			if not season.game_logs.has(p.player_id):
				season.game_logs[p.player_id] = []
			var home := 1 if p.team_id == g.home_id else 0
			(season.game_logs[p.player_id] as Array).append([g.id, g.day, g.away_id if home == 1 else g.home_id, home, 1 if p.started else 0, p.seconds, p.points,
				p.rebounds(), p.ast, p.stl, p.blk, p.fgm, p.fga, p.tpm, p.tpa, p.ftm, p.fta, p.tov, p.pf, p.plus_minus])
	for p in box.players:
		if p.points >= 50:
			_world.add_news(date, "milestone", "%s scored %d points for %s (%s)" % [p.name, p.points, _world.team_display_name(p.team_id), box.summary()], p.team_id)
		elif p.points >= 40 and watched_teams.has(p.team_id):
			_world.add_news(date, "milestone", "%s scored %d points for %s" % [p.name, p.points, _world.team_display_name(p.team_id)], p.team_id)
	for row in box.injuries:
		var player: FcPlayer = _world.players.get_by_id(row[0])
		var team := _world.team_of_player(row[0])
		if player == null or team == null:
			continue
		var star := _ratings.overall(player) >= 62.0
		if star or watched_teams.has(team.id):
			_world.add_news(date, "injury", "%s (%s) suffered a %s and will miss %d game%s" % [player.identity.full_name(), team.identity.abbreviation, row[2], row[1], "" if row[1] == 1 else "s"], team.id)


# --- one game -----------------------------------------------------------------------

func _team(team_id: int) -> FcGameTeam:
	if not _teams.has(team_id):
		_teams[team_id] = FcGameTeam.from_world(_world, team_id, _ratings, composite_bonuses, role_inputs)
	return _teams[team_id]


func _play_game(season: FcSeason, g: FcScheduledGame, rng: FcRng, playoff: bool) -> void:
	# only games a watched team plays are written down play by play (the rest would cost time and save size for nobody)
	var log: FcGameEventLog = FcGameEventLog.new() if watched_teams.has(g.home_id) or watched_teams.has(g.away_id) or season.followed.has(g.id) else null
	_sim.recorder = log
	var box := _sim.simulate(_team(g.home_id), _team(g.away_id), rng)
	_sim.recorder = null
	g.played = true
	g.home_score = box.scores[0]
	g.away_score = box.scores[1]
	g.overtimes = box.overtimes
	g.line = FcScheduledGame.line_from_box(box)
	_apply_injuries(box, season.year)
	_record_news_and_box(season, g, box, log)
	if playoff:
		season.playoff_stats.add_box_score(box)
	else:
		_career_milestones(season, box, season.date_of_day(g.day))
		season.stats.add_box_score(box)


## League news when a player's regular-season career points pass a multiple of the milestone step (data/rules/league_activity.json):
## earlier seasons (FcWorld.careers) plus this season before tonight, against the same plus tonight's points (D-080 N2).
func _career_milestones(season: FcSeason, box: FcBoxScore, date: FcDate) -> void:
	var step := maxi(1, int(FcLeagueActivity.config()["career_points_step"]))
	for p in box.players:
		if p.points <= 0:
			continue
		var before := int(_world.career_totals(p.player_id)["points"])
		if season.stats.lines.has(p.player_id):
			before += int(season.stats.lines[p.player_id]["points"])
		var after := before + p.points
		if after / step > before / step:
			_world.add_news(date, "milestone", "%s passed %d career points (%s)" % [p.name, (after / step) * step, _world.team_display_name(p.team_id)], p.team_id)

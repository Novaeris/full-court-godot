class_name FcNetworkFeed
extends RefCounted
## The Full Court Network's data (N3 of D-080, decision G): stories, scores, power rankings, award races and the season archive, every one
## built from what the league stored (news items, the transaction log, game result lines, standings, statistics, finished seasons). It never
## writes text of its own beyond labelling stored facts, so the Network cannot claim anything the simulation did not do.
##
## Story: {"id": String (stable within a run), "headline", "kind" (news kind), "tag" (label), "date", "tier" (FcNewsCard tiers 0-3),
##         "team": team id or 0, "players": [player ids], "game": game id or 0, "txn": transaction id or 0, "mine": bool}.
## Links: a story names its club (always stored); its players come from the transaction record or, for player news, from matching the
## headline's leading name against the players of that club (then the whole league), so a link never points at a guess with no basis.

const FILTERS := [["all", "All"], ["mine", "My team"], ["games", "Scores"], ["transactions", "Transactions"], ["injuries", "Injuries"],
	["awards", "Awards"], ["milestones", "Milestones"]]
const TAGS := {"injury": "Injury", "milestone": "Milestone", "champion": "Champions", "award": "Award", "signing": "Transaction", "trade": "Trade",
	"release": "Transaction", "retirement": "Retirement", "draft": "Draft", "staff": "Front office", "streak": "Streak", "game": "Final"}

## Base importance of each news kind (FcNewsCard tiers: 0 brief, 1 normal, 2 major, 3 lead). The user's club adds one.
const BASE_TIER := {"champion": 3, "award": 2, "milestone": 2, "trade": 2, "draft": 1, "injury": 1, "streak": 1, "retirement": 1, "signing": 0,
	"release": 0, "staff": 0, "game": 0}

var world: FcWorld
var league_id: int
var user_team_id: int
var _names: Dictionary = {}


func _init(game_world: FcWorld, the_league_id: int, user_team: int) -> void:
	world = game_world
	league_id = the_league_id
	user_team_id = user_team


## Stories newest first. `filter`: a FILTERS id. `season` (optional) adds the result lines of its latest played day as score stories.
func stories(filter: String = "all", limit: int = 60, season: FcSeason = null) -> Array:
	var out: Array = []
	var txns := {}
	for t in world.transactions:
		txns[int(t["id"])] = t
	if season != null and (filter == "all" or filter == "games" or filter == "mine"):
		out.append_array(score_stories(season))
	for i in range(world.news.size() - 1, -1, -1):
		if out.size() >= limit * 3:
			break
		var item: Dictionary = world.news[i]
		var s := _story(item, i, txns)
		out.append(s)
	out = out.filter(func(s: Dictionary) -> bool: return _passes(s, filter))
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if str(a["date"]) != str(b["date"]):
			return str(a["date"]) > str(b["date"])
		if int(a["tier"]) != int(b["tier"]):
			return int(a["tier"]) > int(b["tier"])
		return int(BASE_TIER.get(str(a["kind"]), 1)) > int(BASE_TIER.get(str(b["kind"]), 1)))
	return out.slice(0, limit)


## The lead story: the most important of the newest day's stories (ties go to the more important kind of story: the title beats an award
## for the user's club), or {} when there is no news.
static func lead(list: Array) -> Dictionary:
	if list.is_empty():
		return {}
	var newest := str(list[0]["date"])
	var best: Dictionary = list[0]
	for s in list:
		if str(s["date"]) != newest:
			break
		if int(s["tier"]) > int(best["tier"]) or (int(s["tier"]) == int(best["tier"]) and int(BASE_TIER.get(str(s["kind"]), 1)) > int(BASE_TIER.get(str(best["kind"]), 1))):
			best = s
	return best


func _story(item: Dictionary, index: int, txns: Dictionary) -> Dictionary:
	var kind := str(item["kind"])
	var team := int(item.get("team", 0))
	var txn := int(item.get("txn", 0))
	var players: Array = []
	if txn > 0 and txns.has(txn):
		var t: Dictionary = txns[txn]
		players = (t["players"] as Array).duplicate()
		if str(t["kind"]) == "trade" or str(t["kind"]) == "release":
			kind = str(t["kind"])
	elif kind in ["award", "milestone", "injury", "retirement"]:
		var pid := _leading_player(str(item["text"]), team)
		if pid > 0:
			players = [pid]
	var mine := team == user_team_id and team > 0
	if not mine and txn > 0 and txns.has(txn):
		mine = int(txns[txn].get("other", 0)) == user_team_id and user_team_id > 0
	var tier := mini(3, int(BASE_TIER.get(kind, 1)) + (1 if mine else 0))
	return {"id": "news:%d" % index, "headline": str(item["text"]), "kind": kind, "tag": str(TAGS.get(kind, "News")), "date": str(item["date"]),
		"tier": tier, "team": team, "players": players, "game": 0, "txn": txn, "mine": mine}


## The player whose full name starts the headline: first among the club's roster and its former players named in the story, then the
## whole league. 0 when no name matches.
func _leading_player(text: String, team_id: int) -> int:
	if team_id > 0:
		var team: FcTeam = world.teams.get_by_id(team_id)
		if team != null:
			for pid in team.roster.player_ids:
				var name := world.player_name(pid)
				if text.begins_with(name + " ") or text.begins_with(name + ","):
					return pid
	if _names.is_empty():
		for p in world.players.all():
			_names[p.identity.full_name()] = p.id
	for name in _names:
		if text.begins_with(str(name) + " ") or text.begins_with(str(name) + ","):
			return int(_names[name])
	return 0


## Score stories for the latest day with played games in `season`: "AWY 101, HOM 99" with each team's best scorer from the stored line.
func score_stories(season: FcSeason) -> Array:
	var last_day := -1
	for g in season.games:
		if g.played:
			last_day = maxi(last_day, g.day)
	if last_day < 0:
		return []
	var out: Array = []
	for g in season.games:
		if not g.played or g.day != last_day:
			continue
		var top: Array = g.line.get("top", [])
		var best := ""
		var best_points := -1
		for row in top:
			if int(row[1]) > best_points:
				best_points = int(row[1])
				best = "%s %d points" % [world.player_name(int(row[0])), int(row[1])]
		var winner := g.home_id if g.home_score > g.away_score else g.away_id
		var loser := g.away_id if winner == g.home_id else g.home_id
		var headline := "%s %d, %s %d%s" % [world.team_display_name(winner), maxi(g.home_score, g.away_score), world.team_display_name(loser), mini(g.home_score, g.away_score),
			(" (%s)" % ("OT" if g.overtimes == 1 else "%dOT" % g.overtimes)) if g.overtimes > 0 else ""]
		if best != "":
			headline += ": %s" % best
		var mine := g.involves(user_team_id) and user_team_id > 0
		var players: Array = []
		if int(g.line.get("pog", 0)) > 0:
			players = [int(g.line["pog"])]
		out.append({"id": "game:%d" % g.id, "headline": headline, "kind": "game", "tag": "Playoffs" if g.series > 0 else "Final",
			"date": season.date_of_day(g.day).to_iso(), "tier": 1 if mine else 0, "team": winner, "players": players, "game": g.id, "txn": 0, "mine": mine})
	return out


func _passes(s: Dictionary, filter: String) -> bool:
	var kind := str(s["kind"])
	match filter:
		"mine":
			return bool(s["mine"])
		"games":
			return kind == "game" or kind == "champion"
		"transactions":
			return kind in ["signing", "trade", "release", "draft", "staff"]
		"injuries":
			return kind == "injury"
		"awards":
			return kind in ["award", "champion"]
		"milestones":
			return kind in ["milestone", "streak"]
	return true


## Power rankings of the league's clubs: winning percentage counts most, then point differential per game and the last ten games
## (all from the standings). [{"team", "rank", "score", "record", "diff", "last_ten", "move"}] best first; `move` compares with the
## rankings a week earlier (games up to `day` - 7), 0 when there was no earlier ranking.
static func power_rankings(world: FcWorld, season: FcSeason) -> Array:
	var league: FcLeague = world.leagues.get_by_id(season.league_id)
	var now := _rank(league, season.games.filter(func(g: FcScheduledGame) -> bool: return g.series == 0))
	var last_day := -1
	for g in season.games:
		if g.played and g.series == 0:
			last_day = maxi(last_day, g.day)
	var before := _rank(league, season.games.filter(func(g: FcScheduledGame) -> bool: return g.series == 0 and g.day <= last_day - 7))
	var earlier := {}
	for row in before:
		earlier[int(row["team"])] = int(row["rank"])
	for row in now:
		row["move"] = (int(earlier[int(row["team"])]) - int(row["rank"])) if earlier.has(int(row["team"])) and last_day >= 7 else 0
	return now


static func _rank(league: FcLeague, games: Array) -> Array:
	var standings := FcStandings.compute(league, games)
	var rows: Array = []
	for tid in league.all_team_ids():
		var gp := standings.games_played(tid)
		var ten := standings.last_ten(tid)
		var diff := float(standings.point_differential(tid)) / maxf(1.0, float(gp))
		var score := 100.0 * standings.win_pct(tid) + 1.5 * diff + 2.0 * float(ten[0] - ten[1])
		rows.append({"team": tid, "score": score, "record": "%d-%d" % [standings.records[tid]["w"], standings.records[tid]["l"]], "diff": diff,
			"last_ten": "%d-%d" % [ten[0], ten[1]], "played": gp})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["score"]) > float(b["score"]) if float(a["score"]) != float(b["score"]) else int(a["team"]) < int(b["team"]))
	for i in rows.size():
		rows[i]["rank"] = i + 1
	return rows


## The MVP race now: the season engine's own award score (value score scaled by the club's winning percentage) among players with at
## least 60% of the leader's games. [{"player", "team", "score", "ppg", "rpg", "apg"}] best first, at most `count`.
static func mvp_race(world: FcWorld, season: FcSeason, count: int = 5) -> Array:
	var league: FcLeague = world.leagues.get_by_id(season.league_id)
	var standings := FcStandings.compute(league, season.games.filter(func(g: FcScheduledGame) -> bool: return g.series == 0))
	var most := 0
	for tid in standings.records:
		most = maxi(most, standings.games_played(tid))
	var min_games := maxi(1, floori(most * 0.6))
	var rows: Array = []
	for pid in season.stats.lines:
		var l: Dictionary = season.stats.lines[pid]
		if int(l["gp"]) < min_games or not standings.records.has(int(l["team"])):
			continue
		rows.append({"player": int(pid), "team": int(l["team"]), "score": FcSeasonEngine.value_score(season.stats, int(pid)) * (0.5 + standings.win_pct(int(l["team"]))),
			"ppg": season.stats.per_game(int(pid), "points"), "rpg": season.stats.per_game(int(pid), "rebounds"), "apg": season.stats.per_game(int(pid), "ast")})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["score"]) > float(b["score"]) if float(a["score"]) != float(b["score"]) else int(a["player"]) < int(b["player"]))
	return rows.slice(0, count)


## Every finished season of the league, newest first: {"year", "champion", "runner_up", "mvp", "finals_mvp", "roy", "dpoy"} (ids; 0 when
## not given). Seasons are kept forever, so this is the Network's permanent history even after old news items have rolled off.
static func archive(world: FcWorld, the_league_id: int) -> Array:
	var out: Array = []
	for s in world.seasons.all():
		if s.league_id != the_league_id or s.status != FcSeason.Status.COMPLETE:
			continue
		out.append({"year": s.year, "champion": s.champion_id, "runner_up": s.runner_up_id, "mvp": int(s.awards.get("mvp", 0)),
			"finals_mvp": int(s.awards.get("finals_mvp", 0)), "roy": int(s.awards.get("roy", 0)), "dpoy": int(s.awards.get("dpoy", 0))})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["year"]) > int(b["year"]))
	return out

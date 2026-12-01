class_name FcCalendarData
extends RefCounted
## What the season calendar shows (D-077 M6), worked out from the season's own records: the schedule (every game, with its result once it has
## been played), the season's dated events (FcLeagueCalendar), the day logs (injuries and returns of processed days) and the transaction
## log. Read-only. Future dates show fixtures and events only, never a result; nothing is estimated.
##
## Scope (whose games): "team" (one team's games), "conference" (games involving a team of that team's conference), "league" (every game).
## Filters (what else is shown): "events", "transactions", "injuries", "playoffs" (true = show).

const SCOPES := ["team", "conference", "league"]
const DEFAULT_FILTERS := {"events": true, "transactions": true, "injuries": true, "playoffs": true}


## The season's day number of an ISO date (negative before opening night).
static func day_of(season: FcSeason, iso: String) -> int:
	var d := FcDate.from_iso(iso)
	return season.start_date.days_until_date(d) if d != null else 0


## Does a game belong to the scope seen from `team_id`?
static func in_scope(world: FcWorld, league: FcLeague, g: FcScheduledGame, team_id: int, scope: String) -> bool:
	match scope:
		"team":
			return g.involves(team_id)
		"conference":
			var conf := league.conference_of_team(team_id)
			return conf == null or league.conference_of_team(g.home_id) == conf or league.conference_of_team(g.away_id) == conf
	return true


## The games of a season grouped by day number (one pass; the calendar asks for many days).
static func games_by_day(season: FcSeason) -> Dictionary:
	var out := {}
	for g in season.games:
		if not out.has(g.day):
			out[g.day] = []
		(out[g.day] as Array).append(g)
	return out


## Cells for FcCalendarGrid for a list of ISO dates: {iso: {"user": {...}, "games": int, "events": [...], "dim": bool}}.
static func cells(c: FcGameController, dates: Array, team_id: int, scope: String, filters: Dictionary = DEFAULT_FILTERS) -> Dictionary:
	var season := c.season()
	var w := c.state.world
	var league: FcLeague = w.leagues.get_by_id(c.league_id)
	var by_day := games_by_day(season)
	var events := FcLeagueCalendar.events(season)
	var out := {}
	for iso in dates:
		var day := day_of(season, str(iso))
		var cell := {"games": 0, "events": []}
		var playoff_games := 0
		for gv in by_day.get(day, []):
			var g: FcScheduledGame = gv
			if not in_scope(w, league, g, team_id, scope):
				continue
			if g.series > 0 and not bool(filters.get("playoffs", true)):
				continue
			cell["games"] += 1
			if g.series > 0:
				playoff_games += 1
			if g.involves(team_id):
				var home := g.home_id == team_id
				var opponent := g.away_id if home else g.home_id
				var user := {"look": FcTeamLook.resolve(FcTeamLook.subject_for_team(w, w.teams.get_by_id(opponent))), "home": home,
					"opponent": w.teams.get_by_id(opponent).identity.abbreviation, "result": "", "score": "", "game_id": g.id}
				if g.played:
					var mine := g.home_score if home else g.away_score
					var theirs := g.away_score if home else g.home_score
					user["result"] = "W" if mine > theirs else "L"
					user["score"] = "%d-%d" % [mine, theirs]
				cell["user"] = user
		if bool(filters.get("events", true)):
			for e in events:
				if str(e["date"]) == str(iso):
					cell["events"].append({"text": e["title"], "tone": e["tone"]})
		if playoff_games > 0 and bool(filters.get("playoffs", true)):
			cell["events"].append({"text": "%d playoff game%s" % [playoff_games, "" if playoff_games == 1 else "s"], "tone": "gold"})
		var entry: Dictionary = season.day_log.get(day, {})
		if bool(filters.get("injuries", true)) and not entry.is_empty():
			var hurt := _scoped_rows(w, league, entry.get("i", []), team_id, scope, 3)
			if hurt > 0:
				cell["events"].append({"text": "%d injur%s" % [hurt, "y" if hurt == 1 else "ies"], "tone": "danger"})
		if bool(filters.get("transactions", true)):
			var moves := 0
			for t in w.transactions_on(str(iso)):
				if scope == "league" or int(t["team"]) == team_id or int(t.get("other", 0)) == team_id or (scope == "conference" and _same_conference(league, int(t["team"]), team_id)):
					moves += 1
			if moves > 0:
				cell["events"].append({"text": "%d transaction%s" % [moves, "" if moves == 1 else "s"], "tone": "success"})
		out[str(iso)] = cell
	return out


static func _same_conference(league: FcLeague, a: int, b: int) -> bool:
	var ca := league.conference_of_team(a)
	return ca != null and ca == league.conference_of_team(b)


## How many day-log rows (injuries [pid, games, text, team] or returns [pid, team]) fall in scope.
static func _scoped_rows(w: FcWorld, league: FcLeague, rows: Array, team_id: int, scope: String, team_index: int) -> int:
	var n := 0
	for r in rows:
		var t := int(r[team_index]) if r.size() > team_index else 0
		if scope == "league" or t == team_id or (scope == "conference" and _same_conference(league, t, team_id)):
			n += 1
	return n


## Everything about one date: {"iso", "day", "past": bool (the day has been processed), "games": [FcScoreboardStrip game dicts],
## "events": [...], "transactions": [...], "injuries": [{"player", "name", "team", "games", "injury"}], "returns": [{"player", "name", "team"}]}.
static func day_detail(c: FcGameController, iso: String, team_id: int, scope: String) -> Dictionary:
	var season := c.season()
	var w := c.state.world
	var league: FcLeague = w.leagues.get_by_id(c.league_id)
	var day := day_of(season, iso)
	var games: Array = []
	var all_played := true
	for g in season.games:
		if g.day != day or not in_scope(w, league, g, team_id, scope):
			continue
		all_played = all_played and g.played
		var away: FcTeam = w.teams.get_by_id(g.away_id)
		var home: FcTeam = w.teams.get_by_id(g.home_id)
		var note := ""
		if g.series > 0:
			note = "Playoffs"
		if g.played and g.overtimes > 0:
			note = (note + " " if note != "" else "") + ("OT" if g.overtimes == 1 else "%dOT" % g.overtimes)
		games.append({"id": g.id, "final": g.played, "note": note, "user": g.involves(c.state.user_team_id),
			"away": {"abbr": away.identity.abbreviation, "score": g.away_score, "look": FcTeamLook.resolve(FcTeamLook.subject_for_team(w, away))},
			"home": {"abbr": home.identity.abbreviation, "score": g.home_score, "look": FcTeamLook.resolve(FcTeamLook.subject_for_team(w, home))}})
	var entry: Dictionary = season.day_log.get(day, {})
	var injuries: Array = []
	for r in entry.get("i", []):
		if scope == "league" or int(r[3]) == team_id or (scope == "conference" and _same_conference(league, int(r[3]), team_id)):
			injuries.append({"player": int(r[0]), "name": w.player_name(int(r[0])), "team": int(r[3]), "games": int(r[1]), "injury": str(r[2])})
	var returns: Array = []
	for r in entry.get("r", []):
		if scope == "league" or int(r[1]) == team_id or (scope == "conference" and _same_conference(league, int(r[1]), team_id)):
			returns.append({"player": int(r[0]), "name": w.player_name(int(r[0])), "team": int(r[1])})
	return {"iso": iso, "day": day, "past": season.day_log.has(day), "games": games, "events": FcLeagueCalendar.events_on(season, iso),
		"transactions": w.transactions_on(iso), "injuries": injuries, "returns": returns}

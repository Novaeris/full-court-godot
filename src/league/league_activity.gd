class_name FcLeagueActivity
extends RefCounted
## What the AI clubs and the league do on a day of the regular season besides playing (N2 of D-080, decision E): trades between AI clubs in
## the window before the deadline, signing a free agent when injuries leave a club short (releasing its least valuable player when the
## roster is full), and news when a club's winning or losing streak reaches a notable length. Pure league code: it reads and changes the
## world only, takes its random numbers from the day's own forked stream, and every move is a transaction with a news item, so the same
## seed gives the same moves whatever the grouping of days.
##
## Human-controlled clubs (Owner Mode) are never touched, and protected players (the Career player) are never traded or released.
## Rules live in data/rules/league_activity.json.

const PATH := "res://data/rules/league_activity.json"
const DEFAULTS := {"trade_window_start_fraction": 0.12, "trade_chance_per_day": 0.45, "max_in_season_trades_per_team": 1,
	"min_healthy_players": 10, "long_injury_games": 20, "cover_gap_days": 30, "rotation_size": 8, "streak_news": [7, 10, 14], "career_points_step": 5000}

static var _config: Dictionary = {}

var world: FcWorld
var league_id: int
var human_team_ids: Array[int] = []
var protected_player_ids: Array[int] = []
var market := FcPlayerMarket.new(FcPlayerRatings.load_default())


func _init(game_world: FcWorld, the_league_id: int) -> void:
	world = game_world
	league_id = the_league_id


static func config() -> Dictionary:
	if _config.is_empty():
		var parsed = FcChecks.parse_json(FileAccess.get_file_as_string(PATH))
		_config = DEFAULTS.duplicate(true)
		if parsed is Dictionary:
			_config.merge(parsed, true)
	return _config


## The first and last day of the in-season trade window (the last is the deadline day itself).
static func trade_window(season: FcSeason) -> Vector2i:
	return Vector2i(FcLeagueCalendar.fraction_day(season, float(config()["trade_window_start_fraction"])), FcLeagueCalendar.deadline_day(season))


## Is the trade market open for the day the season is about to play (or has just played: `day`)?
static func trades_open(season: FcSeason, day: int) -> bool:
	return season.status != FcSeason.Status.PLAYOFFS and season.status != FcSeason.Status.COMPLETE and day <= FcLeagueCalendar.deadline_day(season)


## Everything the league does after the games of regular-season `day` (dated `date`). Returns {"trades", "signings", "releases",
## "streaks", "changed_teams": [team ids whose rosters changed]}.
func run_day(season: FcSeason, day: int, date: FcDate, rng: FcRng) -> Dictionary:
	var out := {"trades": 0, "signings": 0, "releases": 0, "streaks": 0, "changed_teams": []}
	var league: FcLeague = world.leagues.get_by_id(league_id)
	var rules := world.rules_of_league(league_id)
	if league == null or rules == null:
		return out
	var standings := FcStandings.compute(league, season.games)
	var window := trade_window(season)
	if day >= window.x and day <= window.y and rng.chance(float(config()["trade_chance_per_day"])):
		_try_trade(season, league, rules, standings, date, rng.fork("trade"), out)
	_cover_injuries(season, league, rules, date, out)
	_streak_news(season, day, standings, date, out)
	return out


## One attempt at a deal between an AI club near the bottom and one near the top of the current standings.
func _try_trade(season: FcSeason, league: FcLeague, rules: FcLeagueRules, standings: FcStandings, date: FcDate, rng: FcRng, out: Dictionary) -> void:
	var ranking := standings.league_ranking().filter(func(t: int) -> bool: return not human_team_ids.has(t) and _in_season_trades(season, t) < int(config()["max_in_season_trades_per_team"]))
	if ranking.size() < 2:
		return
	var third := maxi(1, floori(ranking.size() / 3.0))
	var buyer: int = ranking[rng.range_int(0, third - 1)]
	var seller: int = ranking[ranking.size() - 1 - rng.range_int(0, third - 1)]
	if buyer == seller:
		return
	var trades := FcTrades.new(world)
	trades.trade_date = date
	trades.protected_player_ids = protected_player_ids
	if trades.attempt(league_id, seller, buyer, season.year, rng):
		out["trades"] = int(out["trades"]) + 1
		(out["changed_teams"] as Array).append_array([seller, buyer])


## How many in-season trades a club has made this season: trades dated on or after opening night (offseason trades are dated in July, before
## the season starts, so the date alone tells them apart and nothing extra is saved).
func _in_season_trades(season: FcSeason, team_id: int) -> int:
	var start := season.start_date.to_iso()
	var n := 0
	for t in world.transactions:
		if str(t["kind"]) == "trade" and str(t["date"]) >= start and (int(t["team"]) == team_id or int(t.get("other", 0)) == team_id):
			n += 1
	return n


## A club signs the best free agent it can afford at the minimum salary for the rest of the season when it has too few healthy players or
## a rotation player (one of its best `rotation_size`) is out for `long_injury_games` games or more; at most once per `cover_gap_days`
## days per club. With a full roster it first releases its least valuable healthy player.
func _cover_injuries(season: FcSeason, league: FcLeague, rules: FcLeagueRules, date: FcDate, out: Dictionary) -> void:
	var cfg := config()
	var min_healthy := int(cfg["min_healthy_players"])
	var long_games := int(cfg["long_injury_games"])
	var since := date.add_days(-int(cfg["cover_gap_days"])).to_iso()
	var ratings := FcPlayerRatings.load_default()
	var pool: Array = []
	var pool_ready := false
	for team_id in league.all_team_ids():
		if human_team_ids.has(team_id):
			continue
		var team: FcTeam = world.teams.get_by_id(team_id)
		var healthy := 0
		var ranked: Array = []
		for pid in team.roster.player_ids:
			var p: FcPlayer = world.players.get_by_id(pid)
			if p.games_out <= 0:
				healthy += 1
			ranked.append([ratings.overall(p), p.games_out])
		ranked.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
		var long_out := false
		for row in ranked.slice(0, int(cfg["rotation_size"])):
			if int(row[1]) >= long_games:
				long_out = true
		if healthy >= min_healthy and not long_out:
			continue
		if _signed_since(team_id, since):
			continue
		var payroll := world.payroll_of_team(team_id, season.year)
		if not rules.cap.check_signing(payroll, rules.cap.min_player_salary, FcCapRules.SigningKind.MINIMUM).allowed:
			continue
		if not pool_ready:
			pool = _free_agents(season.year)
			pool_ready = true
		if pool.is_empty():
			return
		if team.roster.size() >= rules.roster_max:
			if not _release_least_valuable(team, season.year, date):
				continue
			out["releases"] = int(out["releases"]) + 1
		var signing: FcPlayer = pool.pop_front()
		var c := FcPlayerMarket.make_contract(world.ids.next_id(FcWorld.KIND_CONTRACT), signing.id, team_id, season.year, 1, rules.cap.min_player_salary, rules.cap, date)
		world.contracts.add(c)
		team.roster.add(signing.id)
		world.add_transaction(date, "signing", "%s sign %s for the rest of the season to cover injuries" % [world.team_display_name(team_id), signing.identity.full_name()], team_id, [signing.id])
		out["signings"] = int(out["signings"]) + 1
		(out["changed_teams"] as Array).append(team_id)


## Has the club signed anyone since `iso` (so injury cover is not signed every day for the same injury)?
func _signed_since(team_id: int, iso: String) -> bool:
	for i in range(world.transactions.size() - 1, -1, -1):
		var t: Dictionary = world.transactions[i]
		if str(t["date"]) < iso:
			return false
		if str(t["kind"]) == "signing" and int(t["team"]) == team_id:
			return true
	return false


## Free agents who could play now, most valuable first.
func _free_agents(year: int) -> Array:
	var on := {}
	for t in world.teams.all():
		for pid in t.roster.player_ids:
			on[pid] = true
	var out: Array = []
	for p in world.players.all():
		if p.status == FcPlayer.Status.ACTIVE and not on.has(p.id) and p.games_out <= 0:
			out.append(p)
	var values := {}
	for p in out:
		values[p.id] = market.value(p, p.age_on(FcDate.new(year, 12, 1)))
	out.sort_custom(func(a: FcPlayer, b: FcPlayer) -> bool: return values[a.id] > values[b.id] if values[a.id] != values[b.id] else a.id < b.id)
	return out


## Releases the club's least valuable healthy player (never a protected one); his contract is terminated. False when nobody can go.
func _release_least_valuable(team: FcTeam, year: int, date: FcDate) -> bool:
	var worst := 0
	var worst_value := INF
	for pid in team.roster.player_ids:
		var p: FcPlayer = world.players.get_by_id(pid)
		if p.games_out > 0 or protected_player_ids.has(pid):
			continue
		var v := market.value(p, p.age_on(FcDate.new(year, 12, 1)))
		if v < worst_value:
			worst_value = v
			worst = pid
	if worst == 0:
		return false
	team.roster.remove(worst)
	var contract := world.active_contract_of(worst)
	if contract != null:
		contract.status = FcContract.Status.TERMINATED
	world.add_transaction(date, "release", "%s release %s to make room on the roster" % [world.team_display_name(team.id), world.player_name(worst)], team.id, [worst])
	return true


## News when a club that played today extends a streak to one of the notable lengths.
func _streak_news(season: FcSeason, day: int, standings: FcStandings, date: FcDate, out: Dictionary) -> void:
	var lengths: Array = (config()["streak_news"] as Array).map(func(n: Variant) -> int: return int(n))   # JSON numbers load as floats
	for g in season.games_on_day(day):
		if not g.played:
			continue
		for tid in [g.home_id, g.away_id]:
			var s: int = int(standings.records[tid]["streak"])
			if lengths.has(absi(s)):
				world.add_news(date, "streak", "%s have %s %d in a row" % [world.team_display_name(tid), "won" if s > 0 else "lost", absi(s)], tid)
				out["streaks"] = int(out["streaks"]) + 1


## The Player of the Week of regular-season days [first_day, last_day]: the best total of points + 1.2 rebounds + 1.5 assists over the
## week's games, read from each game's stored top performers (the compact result line keeps each team's three best scorers), so it never
## needs data the season does not keep. Returns {"player", "team", "games", "points", "rebounds", "assists", "value"} or {} for a week
## without games.
static func player_of_week(season: FcSeason, first_day: int, last_day: int) -> Dictionary:
	var totals := {}
	for g in season.games:
		if not g.played or g.series != 0 or g.day < first_day or g.day > last_day:
			continue
		for row in g.line.get("top", []):
			var pid := int(row[0])
			if not totals.has(pid):
				totals[pid] = {"player": pid, "team": int(row[4]), "games": 0, "points": 0, "rebounds": 0, "assists": 0, "value": 0.0}
			var t: Dictionary = totals[pid]
			t["games"] += 1
			t["points"] += int(row[1])
			t["rebounds"] += int(row[2])
			t["assists"] += int(row[3])
			t["value"] = t["points"] + 1.2 * t["rebounds"] + 1.5 * t["assists"]
	var best: Dictionary = {}
	for pid in totals:
		var t: Dictionary = totals[pid]
		if best.is_empty() or float(t["value"]) > float(best["value"]) or (float(t["value"]) == float(best["value"]) and int(t["player"]) < int(best["player"])):
			best = t
	return best

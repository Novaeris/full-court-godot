class_name FcAllStar
extends RefCounted
## The All-Star game (N4 of D-080, D-077 C5): a real simulated game between the best players of each conference, played on the All-Star
## day. It is an exhibition: it never touches the standings, the season or career statistics, records, milestones or injuries. Only a
## compact summary is kept (FcSeason.all_star), in whole numbers, and it survives the season's archiving.
##
## Selection: in each conference, healthy players with at least 40% of the most games played, ranked by the season engine's award score
## (value score scaled by the club's winning percentage), ROSTER_SIZE per side. A league with one conference splits its best players
## alternately between two sides. Summary: {"day", "date", "names": [a, b], "scores": [a, b], "rosters": [[ids], [ids]],
## "top": [[player, points, rebounds, assists, side], ...] (three per side), "mvp": player id}.

const ROSTER_SIZE := 12


## Picks the two sides: {"names": [String, String], "rosters": [[player ids], [player ids]]}; empty rosters when nobody qualifies.
static func select(world: FcWorld, season: FcSeason) -> Dictionary:
	var league: FcLeague = world.leagues.get_by_id(season.league_id)
	var standings := FcStandings.compute(league, season.games.filter(func(g: FcScheduledGame) -> bool: return g.series == 0))
	var most := 0
	for tid in standings.records:
		most = maxi(most, standings.games_played(tid))
	var min_games := maxi(1, floori(most * 0.4))
	var scored: Array = []
	for pid in season.stats.lines:
		var l: Dictionary = season.stats.lines[pid]
		var p: FcPlayer = world.players.get_by_id(int(pid))
		var team := world.team_of_player(int(pid))
		if p == null or team == null or p.games_out > 0 or int(l["gp"]) < min_games or not league.contains_team(team.id):
			continue
		scored.append([FcSeasonEngine.value_score(season.stats, int(pid)) * (0.5 + standings.win_pct(team.id)), int(pid), team.id])
	scored.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0] if a[0] != b[0] else a[1] < b[1])
	var names: Array = []
	var rosters: Array = [[], []]
	if league.conferences.size() >= 2:
		var first := league.conferences[0]
		var second := league.conferences[1]
		names = ["%s All-Stars" % first.name, "%s All-Stars" % second.name]
		for row in scored:
			var conf := league.conference_of_team(int(row[2]))
			var side := 0 if conf == first else (1 if conf == second else -1)
			if side >= 0 and (rosters[side] as Array).size() < ROSTER_SIZE:
				(rosters[side] as Array).append(int(row[1]))
	else:
		names = ["Team Gold", "Team Silver"]
		for i in mini(scored.size(), ROSTER_SIZE * 2):
			(rosters[i % 2] as Array).append(int(scored[i][1]))
	return {"names": names, "rosters": rosters}


## Plays the game with `rng` (the All-Star day's own stream) and returns the summary, or {} when a side has fewer than 8 players.
static func play(world: FcWorld, season: FcSeason, day: int, rng: FcRng) -> Dictionary:
	var picked := select(world, season)
	var rosters: Array = picked["rosters"]
	if (rosters[0] as Array).size() < 8 or (rosters[1] as Array).size() < 8:
		return {}
	var ratings := FcPlayerRatings.load_default()
	var sides: Array[FcGameTeam] = []
	for side in 2:
		var t := FcGameTeam.new()
		t.team_id = -1 - side   # not a club: the box score tells the sides apart by these ids, and nothing is written to any club
		t.name = str(picked["names"][side])
		t.abbreviation = "AS%d" % (side + 1)
		for pid in rosters[side]:
			t.players.append(FcSimPlayer.new(world.players.get_by_id(int(pid)), ratings, t.team_id))
		t.sort_by_overall()
		sides.append(t)
	var rules := world.rules_of_league(season.league_id)
	var box := FcGameSimulator.new({}, rules.sim_era if rules != null else "").simulate(sides[0], sides[1], rng)
	var top: Array = []
	var mvp := 0
	var mvp_value := -INF
	var winner := 0 if box.scores[0] > box.scores[1] else 1
	for side in 2:
		var players := box.players_of(side)
		players.sort_custom(func(a: FcPlayerGameStats, b: FcPlayerGameStats) -> bool: return a.points > b.points if a.points != b.points else a.player_id < b.player_id)
		for p in players.slice(0, 3):
			top.append([p.player_id, p.points, p.rebounds(), p.ast, side])
		if side == winner:
			for p in players:
				var v := p.points + 1.2 * p.rebounds() + 1.5 * p.ast + 2.0 * (p.stl + p.blk) - p.tov
				if v > mvp_value or (v == mvp_value and p.player_id < mvp):
					mvp_value = v
					mvp = p.player_id
	return {"day": day, "date": season.date_of_day(day).to_iso(), "names": picked["names"].duplicate(), "scores": [box.scores[0], box.scores[1]],
		"rosters": [(rosters[0] as Array).duplicate(), (rosters[1] as Array).duplicate()], "top": top, "mvp": mvp}

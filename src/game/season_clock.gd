class_name FcSeasonClock
extends RefCounted
## The one way time moves (D-077 decisions A and B). Every advance button (a day, to the next game, a week, a month, to the next event, to a
## date, to the end of the regular season, to the playoffs, to the end of the season) is `advance_until(target, ...)`, and every day it
## processes goes through FcGameController.advance_day(), which plays that day with a random stream forked from the game's seed and the day
## alone. So a day has the same result whichever button, speed (Normal, Fast, Instant) or grouping got there, and replaying lost days after
## a crash gives the same league. The speeds differ only in what the screen shows between days (the clock reports each day to `on_day`).
##
## Pauses (FcGameState sim preferences): the run stops BEFORE a day on which the user's team plays (pause_user_games, pause_playoff_games, or
## auto_sim_other_games off: before any day with games) so the owner can watch or simulate that game from its Game Center; and AFTER a day that
## brought an important injury, a new trade offer, a transaction of the user's team, a major calendar event (trade deadline, All-Star) or a
## season transition (regular season over, season over). The first day of a run is always processed (pressing "Next day" on the day of
## your game plays it). A run also stops when `cancel()` is called (at the next day boundary: a day is never cut in half).
##
## Autosave: `autosave` (a Callable) is called every `autosave_days` processed days and when the run stops, always between two days.

const TARGET_DAY := "day"
const TARGET_NEXT_GAME := "next_game"
const TARGET_WEEK := "week"
const TARGET_MONTH := "month"
const TARGET_NEXT_EVENT := "next_event"
const TARGET_DATE := "date"
const TARGET_REGULAR_END := "regular_end"
const TARGET_PLAYOFFS := "playoffs"
const TARGET_SEASON_END := "season_end"
const TARGETS := [TARGET_DAY, TARGET_NEXT_GAME, TARGET_WEEK, TARGET_MONTH, TARGET_NEXT_EVENT, TARGET_DATE, TARGET_REGULAR_END, TARGET_PLAYOFFS, TARGET_SEASON_END]

const DAY_LIMIT := 400

## Why a run stopped (the `stop` of the result).
const STOP_TARGET := "target"
const STOP_USER_GAME := "user_game"
const STOP_GAME_DAY := "game_day"
const STOP_INJURY := "injury"
const STOP_TRADE_OFFER := "trade_offer"
const STOP_TRANSACTION := "transaction"
const STOP_EVENT := "event"
const STOP_TRANSITION := "transition"
const STOP_SEASON_OVER := "season_over"
const STOP_CANCELLED := "cancelled"
const STOP_NOTHING := "nothing"

## A player rated at least this much counts as important for the injury pause (the same line the season engine uses for league news).
const IMPORTANT_OVERALL := 62.0

var controller: FcGameController
## Callable(day_summary: Dictionary): called after each processed day (progress screens).
var on_day: Callable = Callable()
## Callable(): saves the game (between days only).
var autosave: Callable = Callable()
var _cancel := false
var _ratings := FcPlayerRatings.load_default()


func _init(game_controller: FcGameController) -> void:
	controller = game_controller


## Asks a running advance to stop after the day it is processing.
func cancel() -> void:
	_cancel = true


## Can time move at all? (Not once the season is over: the offseason has its own steps.)
func can_advance() -> bool:
	var p := controller.phase()
	return p == FcGameController.PHASE_REGULAR or p == FcGameController.PHASE_PLAYOFFS


## Advances toward `target` (TARGETS). `param`: {"iso": date} for TARGET_DATE. `prefs` overrides the saved sim preferences for this run.
## Returns {"target", "days": processed days, "games": games played, "stop": STOP_*, "reason": text, "from": ISO, "to": ISO,
## "day_summaries": [per day], "pause_game_id": the user's game the run stopped before (0 when none)}.
func advance_until(target: String, param: Dictionary = {}, prefs: Dictionary = {}) -> Dictionary:
	_cancel = false
	var state := controller.state
	var pref := func(key: String) -> Variant: return prefs.get(key, state.sim_pref(key))
	var result := {"target": target, "days": 0, "games": 0, "stop": STOP_NOTHING, "reason": "", "from": state.current_date.to_iso(), "to": state.current_date.to_iso(),
		"day_summaries": [], "pause_game_id": 0}
	if not TARGETS.has(target) or not can_advance():
		result["reason"] = "The season is over: the offseason comes next." if not can_advance() else "Unknown target."
		return result
	var start_date := state.current_date
	var stop_iso := _target_date(target, param, start_date)
	var phase_at_start := controller.phase()
	var since_save := 0
	var save_every := maxi(1, int(pref.call("autosave_days")))
	while result["days"] < DAY_LIMIT:
		if not can_advance():
			result["stop"] = STOP_SEASON_OVER
			result["reason"] = "The season is over."
			break
		# stop conditions checked BEFORE a day (never before the first one)
		if result["days"] > 0:
			var before := _stop_before(target, stop_iso, phase_at_start, pref)
			if not before.is_empty():
				result["stop"] = before["stop"]
				result["reason"] = before["reason"]
				result["pause_game_id"] = int(before.get("game_id", 0))
				break
		if _cancel:
			result["stop"] = STOP_CANCELLED
			result["reason"] = "Stopped."
			break
		var summary := _process_day()
		result["days"] += 1
		result["games"] += int(summary["games"])
		(result["day_summaries"] as Array).append(summary)
		since_save += 1
		if on_day.is_valid():
			on_day.call(summary)
		if since_save >= save_every and autosave.is_valid():
			autosave.call()
			since_save = 0
		# stop conditions checked AFTER a day
		var after := _stop_after(target, summary, phase_at_start, pref)
		if not after.is_empty():
			result["stop"] = after["stop"]
			result["reason"] = after["reason"]
			break
		if _cancel:
			result["stop"] = STOP_CANCELLED
			result["reason"] = "Stopped."
			break
	result["to"] = state.current_date.to_iso()
	if result["stop"] == STOP_NOTHING:
		result["stop"] = STOP_TARGET
	if since_save > 0 and autosave.is_valid():
		autosave.call()
	return result


## One day through the authoritative path, with what it brought (for reports and pauses).
func _process_day() -> Dictionary:
	var c := controller
	var s := c.season()
	var date := c.state.current_date.to_iso()
	var phase_before := c.phase()
	var day := c.season().next_day if phase_before == FcGameController.PHASE_REGULAR else s.next_playoff_day()
	var offers_before := c.trade_offers().size() if c.state.mode == FcGameState.MODE_OWNER else 0
	var txn_before := c.state.world.transactions.size()
	var games := c.advance_day()
	var entry: Dictionary = s.day_log.get(day, {})
	var user := c.state.user_team_id
	var important_injuries: Array = []
	for r in entry.get("i", []):
		var p: FcPlayer = c.state.world.players.get_by_id(int(r[0]))
		if p != null and int(r[3]) == user and (_ratings.overall(p) >= IMPORTANT_OVERALL or int(r[1]) >= 10):
			important_injuries.append({"player": p.id, "name": p.identity.full_name(), "games": int(r[1]), "injury": str(r[2])})
	var user_txns: Array = []
	for i in range(txn_before, c.state.world.transactions.size()):
		var t: Dictionary = c.state.world.transactions[i]
		if int(t["team"]) == user or int(t.get("other", 0)) == user:
			user_txns.append(t)
	var offers_after := c.trade_offers().size() if c.state.mode == FcGameState.MODE_OWNER else 0
	var events := FcLeagueCalendar.events_on(s, date)
	return {"date": date, "day": day, "games": games, "game_ids": entry.get("g", []).duplicate(), "phase_before": phase_before, "phase_after": c.phase(),
		"important_injuries": important_injuries, "user_transactions": user_txns, "new_offers": maxi(0, offers_after - offers_before), "events": events}


## The date a date-based target ends on (exclusive: the run stops before that date's games), or "" for the others.
func _target_date(target: String, param: Dictionary, start: FcDate) -> String:
	match target:
		TARGET_WEEK:
			return start.add_days(7).to_iso()
		TARGET_MONTH:
			var m := start.month % 12 + 1
			var y := start.year + (1 if start.month == 12 else 0)
			return FcDate.new(y, m, mini(start.day, FcDate.days_in_month(y, m))).to_iso()
		TARGET_DATE:
			return str(param.get("iso", start.add_days(1).to_iso()))
		TARGET_NEXT_EVENT:
			var s := controller.season()
			var from := FcCalendarData.day_of(s, start.to_iso()) + 1
			var next := FcLeagueCalendar.upcoming(s, from, 1)
			return str(next[0]["date"]) if not next.is_empty() else ""
	return ""


func _user_game_today() -> FcScheduledGame:
	var c := controller
	var s := c.season()
	if c.phase() == FcGameController.PHASE_REGULAR:
		for g in s.games_on_day(s.next_day):
			if g.involves(c.state.user_team_id) and not g.played:
				return g
		return null
	if c.phase() == FcGameController.PHASE_PLAYOFFS and s.playoffs != null:
		for series in s.playoffs.ready_series():
			if series.team_a == c.state.user_team_id or series.team_b == c.state.user_team_id:
				return FcScheduledGame.new(s.next_playoff_day(), series.next_home_team(), series.team_b if series.next_home_team() == series.team_a else series.team_a)
	return null


func _games_today() -> bool:
	var c := controller
	if c.phase() == FcGameController.PHASE_PLAYOFFS:
		return true
	return not c.season().games_on_day(c.season().next_day).is_empty()


func _stop_before(target: String, stop_iso: String, phase_at_start: String, pref: Callable) -> Dictionary:
	var c := controller
	var today := c.state.current_date.to_iso()
	if stop_iso != "" and today >= stop_iso:
		return {"stop": STOP_TARGET, "reason": "Reached %s." % today}
	if target == TARGET_DAY:
		return {"stop": STOP_TARGET, "reason": "One day played."}
	var mine := _user_game_today()
	if mine != null:
		var playoff := c.phase() == FcGameController.PHASE_PLAYOFFS
		if target == TARGET_NEXT_GAME or (playoff and bool(pref.call("pause_playoff_games"))) or (not playoff and bool(pref.call("pause_user_games"))):
			var opponent := mine.away_id if mine.home_id == c.state.user_team_id else mine.home_id
			return {"stop": STOP_USER_GAME, "reason": "Game day: %s %s." % ["vs" if mine.home_id == c.state.user_team_id else "at", c.state.world.team_display_name(opponent)], "game_id": mine.id}
	if not bool(pref.call("auto_sim_other_games")) and _games_today():
		return {"stop": STOP_GAME_DAY, "reason": "Games today (other teams' games are not simulated automatically)."}
	return {}


func _stop_after(target: String, summary: Dictionary, phase_at_start: String, pref: Callable) -> Dictionary:
	var c := controller
	var p := c.phase()
	if p != str(summary["phase_before"]):
		if p == FcGameController.PHASE_PLAYOFFS:
			if target == TARGET_REGULAR_END or target == TARGET_PLAYOFFS:
				return {"stop": STOP_TARGET, "reason": "The regular season is over: the playoffs are set."}
			if bool(pref.call("pause_season_transitions")) and target != TARGET_SEASON_END:
				return {"stop": STOP_TRANSITION, "reason": "The regular season is over: the playoffs are set."}
		if p == FcGameController.PHASE_COMPLETE:
			return {"stop": STOP_SEASON_OVER, "reason": "The season is over: %s are the champions." % c.state.world.team_display_name(c.season().champion_id)}
	if not (summary["important_injuries"] as Array).is_empty() and bool(pref.call("pause_injuries")):
		var i: Dictionary = summary["important_injuries"][0]
		return {"stop": STOP_INJURY, "reason": "%s is hurt (%s) and will miss %d game%s." % [i["name"], i["injury"], i["games"], "" if int(i["games"]) == 1 else "s"]}
	if int(summary["new_offers"]) > 0 and bool(pref.call("pause_trade_offers")):
		return {"stop": STOP_TRADE_OFFER, "reason": "New trade offers from other teams."}
	if not (summary["user_transactions"] as Array).is_empty() and bool(pref.call("pause_transactions")):
		return {"stop": STOP_TRANSACTION, "reason": str(summary["user_transactions"][0]["text"])}
	for e in summary["events"]:
		var kind := str(e["kind"])
		if (kind == FcLeagueCalendar.DEADLINE and bool(pref.call("pause_deadline"))) or (kind == FcLeagueCalendar.ALL_STAR and bool(pref.call("pause_all_star"))):
			if target != TARGET_NEXT_EVENT:
				return {"stop": STOP_EVENT, "reason": "%s: %s." % [e["title"], e["date"]]}
	if target == TARGET_NEXT_EVENT and not (summary["events"] as Array).is_empty():
		for e in summary["events"]:
			if bool(e["major"]):
				return {"stop": STOP_TARGET, "reason": "%s: %s." % [e["title"], e["date"]]}
	return {}

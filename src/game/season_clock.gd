class_name FcSeasonClock
extends RefCounted
## The one way time moves (D-077 decisions A and B, D-080 A). Every advance button of Owner and Career (a day, to the next game, a week, a
## month, to the next event, to a date, to the end of the regular season, to the playoffs, to the end of the season) is a run of this clock,
## and every day it processes goes through FcGameController.advance_day(), which plays that day with a random stream forked from the game's
## seed and the day alone. So a day has the same result whichever button, speed or grouping got there, and replaying lost days after a crash
## gives the same league. Speeds (Normal, Fast, Instant) only change what the screen shows between days.
##
## A run can be driven two ways:
##   advance_until(target, ...)       does the whole run at once (scripts, tests, the Instant speed);
##   begin(target, ...), step(), finish()   one day per step(), so a screen can draw progress and offer Stop between days.
##
## Pauses (FcGameState sim preferences):
##   BEFORE a day: the target is reached; the user's game is on that day (always for the "next game" target, otherwise pause_user_games /
##     pause_playoff_games); a consequential event falls on that day (trade deadline, All-Star: pause_deadline / pause_all_star), so the user
##     gets that day to act; any games that day when auto_sim_other_games is off; a mode blocker (`blocker`, Career decisions).
##   AFTER a day: an important injury on the user's team, new trade offers, a user-team transaction, a season transition.
## The first day of a run is always processed (pressing "Next day" on the day of your game plays it), and a run never stops halfway
## through a day (`cancel()` takes effect at the next day boundary).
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

## Labels for buttons and progress titles.
const TARGET_LABELS := {TARGET_DAY: "Next day", TARGET_NEXT_GAME: "To the next game", TARGET_WEEK: "One week", TARGET_MONTH: "One month",
	TARGET_NEXT_EVENT: "To the next event", TARGET_DATE: "To a date", TARGET_REGULAR_END: "To the end of the regular season",
	TARGET_PLAYOFFS: "To the playoffs", TARGET_SEASON_END: "To the end of the season"}

const DAY_LIMIT := 400

## Preferences for a scripted run that must cover exactly what it was asked (tests, tools, "advance N days"): nothing pauses it.
const NO_PAUSES := {"pause_user_games": false, "pause_playoff_games": false, "pause_injuries": false, "pause_trade_offers": false,
	"pause_contract_offers": false, "pause_transactions": false, "pause_deadline": false, "pause_draft": false, "pause_all_star": false,
	"pause_season_transitions": false, "auto_sim_other_games": true}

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
const STOP_BLOCKED := "blocked"
const STOP_NOTHING := "nothing"

## Calendar events that matter enough that a run never passes them silently (D-080 D): a run stops the morning of the deadline and the
## All-Star break (when the preference is on), and a screen asks before a run that would pass any of them.
const CONSEQUENTIAL := [FcLeagueCalendar.DEADLINE, FcLeagueCalendar.ALL_STAR, FcLeagueCalendar.REGULAR_END, FcLeagueCalendar.PLAYOFFS, FcLeagueCalendar.FINALS]

## A player rated at least this much counts as important for the injury pause (the same line the season engine uses for league news).
const IMPORTANT_OVERALL := 62.0

var controller: FcGameController
## Callable(day_summary: Dictionary): called after each processed day (progress screens, Career rewards).
var on_day: Callable = Callable()
## Callable(): saves the game (between days only).
var autosave: Callable = Callable()
## Callable() -> String: a reason the mode cannot move on ("" when it can), checked before every day (Career: a decision to make).
var blocker: Callable = Callable()
var _cancel := false
var _ratings := FcPlayerRatings.load_default()
var _run: Dictionary = {}


func _init(game_controller: FcGameController) -> void:
	controller = game_controller


## Asks a running advance to stop after the day it is processing.
func cancel() -> void:
	_cancel = true


## Can time move at all? (Not once the season is over: the offseason has its own steps.)
func can_advance() -> bool:
	var p := controller.phase()
	return p == FcGameController.PHASE_REGULAR or p == FcGameController.PHASE_PLAYOFFS


## The whole run at once. `param`: {"iso": date} for TARGET_DATE. `prefs` overrides the saved sim preferences for this run.
## Returns {"target", "days": processed days, "games": games played, "stop": STOP_*, "reason": text, "from": ISO, "to": ISO,
## "day_summaries": [per day], "pause_game_id": the user's game the run stopped before (0 when none)}.
func advance_until(target: String, param: Dictionary = {}, prefs: Dictionary = {}) -> Dictionary:
	begin(target, param, prefs)
	while step():
		pass
	return finish()


## Starts a run (see advance_until). Returns the result so far; step() then processes one day at a time.
func begin(target: String, param: Dictionary = {}, prefs: Dictionary = {}) -> Dictionary:
	_cancel = false
	var state := controller.state
	var pref := func(key: String) -> Variant: return prefs.get(key, state.sim_pref(key))
	var result := {"target": target, "days": 0, "games": 0, "stop": STOP_NOTHING, "reason": "", "from": state.current_date.to_iso(), "to": state.current_date.to_iso(),
		"day_summaries": [], "pause_game_id": 0}
	_run = {"result": result, "target": target, "pref": pref, "since_save": 0, "save_every": maxi(1, int(pref.call("autosave_days"))), "done": false,
		"stop_iso": "", "phase_at_start": controller.phase()}
	if not TARGETS.has(target):
		_end(STOP_NOTHING, "Unknown target.")
	elif not can_advance():
		_end(STOP_SEASON_OVER, "The season is over: the offseason comes next.")
	else:
		_run["stop_iso"] = _target_date(target, param, state.current_date)
	return result


## Is a run started with begin() still going?
func running() -> bool:
	return not _run.is_empty() and not bool(_run["done"])


## Processes at most one day of the run. Returns true while the run should continue.
func step() -> bool:
	if not running():
		return false
	var result: Dictionary = _run["result"]
	var pref: Callable = _run["pref"]
	var target: String = _run["target"]
	if int(result["days"]) >= DAY_LIMIT:
		_end(STOP_TARGET, "Day limit reached.")
		return false
	if not can_advance():
		_end(STOP_SEASON_OVER, "The season is over.")
		return false
	if blocker.is_valid():
		var why := str(blocker.call())
		if why != "":
			_end(STOP_BLOCKED, why)
			return false
	if int(result["days"]) > 0:   # stop conditions checked BEFORE a day (never before the first one)
		var before := _stop_before(target, str(_run["stop_iso"]), pref)
		if not before.is_empty():
			result["pause_game_id"] = int(before.get("game_id", 0))
			_end(str(before["stop"]), str(before["reason"]))
			return false
	if _cancel:
		_end(STOP_CANCELLED, "Stopped.")
		return false
	var summary := _process_day()
	result["days"] = int(result["days"]) + 1
	result["games"] = int(result["games"]) + int(summary["games"])
	(result["day_summaries"] as Array).append(summary)
	_run["since_save"] = int(_run["since_save"]) + 1
	if on_day.is_valid():
		on_day.call(summary)
	if int(_run["since_save"]) >= int(_run["save_every"]) and autosave.is_valid():
		autosave.call()
		_run["since_save"] = 0
	var after := _stop_after(target, summary, pref)   # stop conditions checked AFTER a day
	if not after.is_empty():
		_end(str(after["stop"]), str(after["reason"]))
		return false
	if _cancel:
		_end(STOP_CANCELLED, "Stopped.")
		return false
	return true


## Ends the run (saving if days were processed since the last save) and returns its result.
func finish() -> Dictionary:
	if _run.is_empty():
		return {}
	if not bool(_run["done"]):
		_end(STOP_CANCELLED if _cancel else STOP_TARGET, "Stopped." if _cancel else "")
	var result: Dictionary = _run["result"]
	result["to"] = controller.state.current_date.to_iso()
	if int(_run["since_save"]) > 0 and autosave.is_valid():
		autosave.call()
	_run = {}
	return result


func _end(stop: String, reason: String) -> void:
	_run["done"] = true
	var result: Dictionary = _run["result"]
	if result["stop"] == STOP_NOTHING:
		result["stop"] = stop if stop != STOP_NOTHING else STOP_TARGET
		result["reason"] = reason


## About how many days a run to `target` covers (the progress bar's length; exact for date targets, an estimate for the playoffs).
func planned_days(target: String, param: Dictionary = {}) -> int:
	var c := controller
	var s := c.season()
	var regular_left := maxi(0, s.total_days() - s.next_day) if c.phase() == FcGameController.PHASE_REGULAR else 0
	match target:
		TARGET_DAY:
			return 1
		TARGET_NEXT_GAME:
			return maxi(1, c.days_to_next_user_game())
		TARGET_REGULAR_END, TARGET_PLAYOFFS:
			return maxi(1, regular_left)
		TARGET_SEASON_END:
			return regular_left + 60
	var stop_iso := _target_date(target, param, c.state.current_date)
	if stop_iso == "":
		return 1
	return maxi(1, FcCalendarData.day_of(s, stop_iso) - FcCalendarData.day_of(s, c.state.current_date.to_iso()))


## The consequential events (CONSEQUENTIAL) a run to `target` would go past without stopping for them, in date order; a screen asks the
## user before such a run. The run stops for the deadline and the All-Star break on its own when those preferences are on, so they are
## listed only when the run would not stop for them.
func passes_events(target: String, param: Dictionary = {}, prefs: Dictionary = {}) -> Array:
	if not can_advance() or target == TARGET_DAY or target == TARGET_NEXT_EVENT or target == TARGET_NEXT_GAME:
		return []
	var c := controller
	var s := c.season()
	var today := c.state.current_date.to_iso()
	var stop_iso := _target_date(target, param, c.state.current_date)
	var pref := func(key: String) -> Variant: return prefs.get(key, c.state.sim_pref(key))
	var out: Array = []
	for e in FcLeagueCalendar.events(s):
		var kind := str(e["kind"])
		var date := str(e["date"])
		if not CONSEQUENTIAL.has(kind) or date <= today:
			continue
		if stop_iso != "" and date >= stop_iso:
			continue
		if target == TARGET_REGULAR_END or target == TARGET_PLAYOFFS:
			if kind == FcLeagueCalendar.PLAYOFFS or kind == FcLeagueCalendar.FINALS:
				continue
		if (kind == FcLeagueCalendar.DEADLINE and bool(pref.call("pause_deadline"))) or (kind == FcLeagueCalendar.ALL_STAR and bool(pref.call("pause_all_star"))):
			continue
		out.append(e)
	return out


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
		"important_injuries": important_injuries, "user_transactions": user_txns, "new_offers": maxi(0, offers_after - offers_before), "events": events,
		"results": _results_text(s, entry.get("g", []))}


## Short "AWY 101 @ HOM 99" lines of the day's games, user's team first (the progress ticker; real results only).
func _results_text(s: FcSeason, ids: Array) -> Array:
	var w := controller.state.world
	var mine: Array = []
	var rest: Array = []
	for id in ids:
		var g := s.game_by_id(int(id))
		if g == null or not g.played:
			continue
		var line := "%s %d @ %s %d" % [w.teams.get_by_id(g.away_id).identity.abbreviation, g.away_score, w.teams.get_by_id(g.home_id).identity.abbreviation, g.home_score]
		if g.involves(controller.state.user_team_id):
			mine.append(line)
		else:
			rest.append(line)
	return mine + rest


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


func _stop_before(target: String, stop_iso: String, pref: Callable) -> Dictionary:
	var c := controller
	var today := c.state.current_date.to_iso()
	if stop_iso != "" and today >= stop_iso:
		return {"stop": STOP_TARGET, "reason": "Reached %s." % today}
	if target == TARGET_DAY:
		return {"stop": STOP_TARGET, "reason": "One day played."}
	for e in FcLeagueCalendar.events_on(c.season(), today):
		var kind := str(e["kind"])
		if (kind == FcLeagueCalendar.DEADLINE and bool(pref.call("pause_deadline"))) or (kind == FcLeagueCalendar.ALL_STAR and bool(pref.call("pause_all_star"))):
			return {"stop": STOP_EVENT, "reason": "%s today (%s)%s." % [e["title"], today, ": the last day to make trades" if kind == FcLeagueCalendar.DEADLINE else ""]}
	var mine := _user_game_today()
	if mine != null:
		var playoff := c.phase() == FcGameController.PHASE_PLAYOFFS
		if target == TARGET_NEXT_GAME or (playoff and bool(pref.call("pause_playoff_games"))) or (not playoff and bool(pref.call("pause_user_games"))):
			var opponent := mine.away_id if mine.home_id == c.state.user_team_id else mine.home_id
			return {"stop": STOP_USER_GAME, "reason": "Game day: %s %s." % ["vs" if mine.home_id == c.state.user_team_id else "at", c.state.world.team_display_name(opponent)], "game_id": mine.id}
	if not bool(pref.call("auto_sim_other_games")) and _games_today():
		return {"stop": STOP_GAME_DAY, "reason": "Games today (other teams' games are not simulated automatically)."}
	return {}


func _stop_after(target: String, summary: Dictionary, pref: Callable) -> Dictionary:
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
	return {}

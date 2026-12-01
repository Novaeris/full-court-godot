class_name FcLeagueCalendar
extends RefCounted
## The dated events of a season (D-077 decision 2): training camp, opening night, the All-Star break, the trade deadline, the last day of the
## regular season, the start of the playoffs, the finals (once the bracket reaches them), the end of the season, and the offseason's draft
## lottery, draft, free agency and owners' meeting (once the season's last game is known). Pure: derived from the season's own schedule and
## `data/rules/calendar.json`, so any league size or season length works and nothing is stored. An event whose date is not known yet (the
## finals before the bracket gets there, the offseason before the last game) is simply not listed: the calendar never guesses a date.
##
## Event: {"key": String (stable, "<season year>:<kind>"), "kind": String, "title": String, "date": ISO text, "day": day number of the season
##         (may be negative before opening night), "tone": "gold" | "info" | "danger" | "success" | "primary" | "neutral", "major": bool}.

const PATH := "res://data/rules/calendar.json"

const CAMP := "training_camp"
const OPENING := "opening_night"
const ALL_STAR := "all_star"
const DEADLINE := "trade_deadline"
const REGULAR_END := "regular_season_end"
const PLAYOFFS := "playoffs_start"
const FINALS := "finals"
const SEASON_END := "season_end"
const LOTTERY := "draft_lottery"
const DRAFT := "draft"
const FREE_AGENCY := "free_agency"
const MEETING := "owners_meeting"

static var _config: Dictionary = {}


static func config() -> Dictionary:
	if _config.is_empty():
		var parsed = FcChecks.parse_json(FileAccess.get_file_as_string(PATH))
		_config = parsed if parsed is Dictionary else {}
		if not _config.has("offseason_dates"):
			_config = {"training_camp_days_before": 25, "all_star_fraction": 0.55, "trade_deadline_fraction": 0.62,
				"offseason_order": [MEETING, LOTTERY, DRAFT, FREE_AGENCY],
				"offseason_dates": {MEETING: "06-10", LOTTERY: "06-15", DRAFT: "06-25", FREE_AGENCY: "07-01"}}
	return _config


## The day number (of the regular season) a fraction of the way through it.
static func fraction_day(season: FcSeason, fraction: float) -> int:
	return clampi(roundi((season.total_days() - 1) * fraction), 0, maxi(0, season.total_days() - 1))


static func all_star_day(season: FcSeason) -> int:
	return fraction_day(season, float(config()["all_star_fraction"]))


static func deadline_day(season: FcSeason) -> int:
	return fraction_day(season, float(config()["trade_deadline_fraction"]))


## Every known event of the season, in date order.
static func events(season: FcSeason) -> Array:
	var cfg := config()
	var out: Array = []
	var add := func(kind: String, title: String, day: int, tone: String, major: bool) -> void:
		out.append({"key": "%d:%s" % [season.year, kind], "kind": kind, "title": title, "day": day, "date": season.date_of_day(day).to_iso(), "tone": tone, "major": major})
	if season.total_days() <= 0:
		return out
	add.call(CAMP, "Training camp opens", -int(cfg["training_camp_days_before"]), "info", false)
	add.call(OPENING, "Opening night", 0, "primary", true)
	add.call(ALL_STAR, "All-Star weekend", all_star_day(season), "gold", true)
	add.call(DEADLINE, "Trade deadline", deadline_day(season), "danger", true)
	add.call(REGULAR_END, "Last day of the regular season", season.total_days() - 1, "info", true)
	var playoff_start := season.total_days() + FcSeasonEngine.PLAYOFF_GAP_DAYS
	add.call(PLAYOFFS, "Playoffs begin", playoff_start, "gold", true)
	var po := season.playoffs
	if po != null:
		var final_series := po.final_series()
		if final_series != null and (final_series.team_a > 0 and final_series.team_b > 0):
			var first_final_day := -1
			for g in season.games:
				if g.series == final_series.number and (first_final_day == -1 or g.day < first_final_day):
					first_final_day = g.day
			if first_final_day >= 0:
				add.call(FINALS, "The Finals", first_final_day, "gold", true)
	if season.status == FcSeason.Status.COMPLETE:
		var end_day := last_game_day(season)
		add.call(SEASON_END, "Season ends: champions crowned", end_day, "gold", true)
		var titles := {MEETING: ["Owners' meeting", "neutral", false], LOTTERY: ["Draft lottery", "info", true], DRAFT: ["The draft", "primary", true],
			FREE_AGENCY: ["Free agency opens", "success", true]}
		var days := offseason_days(season)
		for kind in days:
			add.call(kind, str(titles[kind][0]), int(days[kind]), str(titles[kind][1]), bool(titles[kind][2]))
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["day"]) < int(b["day"]))
	return out


## The offseason events of a finished season as {kind: day number}: each on its month-day (`offseason_dates`) in the year after the season
## starts, but at least one day after the last game and after the event before it (`offseason_order`), so the order always holds.
static func offseason_days(season: FcSeason) -> Dictionary:
	var cfg := config()
	var out := {}
	var previous := last_game_day(season)
	for kind in cfg["offseason_order"]:
		var md := str(cfg["offseason_dates"].get(kind, "07-01")).split("-")
		var fixed := FcDate.new(season.year + 1, int(md[0]), int(md[1]))
		var day := maxi(previous + 1, season.start_date.days_until_date(fixed))
		out[str(kind)] = day
		previous = day
	return out


## The date of one offseason event of a finished season (null when the season is not finished or the kind is unknown).
static func offseason_date(season: FcSeason, kind: String) -> FcDate:
	if season.status != FcSeason.Status.COMPLETE:
		return null
	var days := offseason_days(season)
	return season.date_of_day(int(days[kind])) if days.has(kind) else null


## The day of the season's last played game (the regular season's last day when no game was played after it).
static func last_game_day(season: FcSeason) -> int:
	var last := season.total_days() - 1
	for g in season.games:
		if g.played:
			last = maxi(last, g.day)
	return last


## Events on one ISO date.
static func events_on(season: FcSeason, iso: String) -> Array:
	return events(season).filter(func(e: Dictionary) -> bool: return str(e["date"]) == iso)


## The next `count` major events on or after `from_day` (the calendar's countdown rail).
static func upcoming(season: FcSeason, from_day: int, count: int = 4) -> Array:
	var out: Array = []
	for e in events(season):
		if bool(e["major"]) and int(e["day"]) >= from_day:
			out.append(e)
			if out.size() == count:
				break
	return out

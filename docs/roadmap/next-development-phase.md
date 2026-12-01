# Next development phase: Owner and Career as one living basketball game (D-080)

Started 2026-12-01 from the founder's "Autonomous Development Master Plan". This document is the tracker for that plan. It replaces milestones M6 to M16 of the [Franchise Experience Overhaul](franchise-experience-overhaul.md), which covered the same ground; M0 to M5 of that programme are done and stay as built.

**How to resume after an interruption:** find the first milestone in the tracker (section 5) that is not **Done**, read its acceptance criteria, and continue.

## 1. Product direction for this phase
- Development effort goes to **Owner Mode** and **Career Mode** only.
- **Dynasty Mode and Creator Studio are frozen, not removed.** Their code, saves and tests stay and must keep passing, but this phase adds nothing to them and nothing new may depend on them. Removing them would reverse established decisions (D-029, D-042) and needs the founder's explicit approval (D-080).
- Presentation stays 2D and 2.5D (D-078). No 3D.

## 2. Audit: what is already built (checked in the code on 2026-12-01)
Evidence for every "Built" item is in [FEATURE_MATRIX.md](../FEATURE_MATRIX.md).

| Plan phase | Already built | Real gaps found |
|---|---|---|
| 2 Calendar and clock | `FcLeagueCalendar` (dated events from the schedule and `data/rules/calendar.json`), `FcCalendarData`, the Calendar screen (month, week, league views), `FcSeasonClock.advance_until` with 9 targets and pause rules, sim preferences in the save, day logs, ledger, `FcSimIntegrity` | **No screen uses the clock**: Owner and Career buttons call `advance_days` directly, so pause rules and warnings never apply. Decision B's per-day random fork is documented but **not implemented** (`play_day` draws from the shared stream). No progress view with Stop. The calendar cannot "sim to this date". Career has no calendar. |
| 3 Living league | Injuries with history, AI offseason trades, free agency, roster fill, AI trade offers to the owner, standings, playoffs, awards (MVP, stat leaders, All-League, Finals MVP), storylines, rivalries, records, franchise history, transaction log | AI teams never trade, sign or release **during** the season. The trade deadline is a calendar label only (user trades are not blocked after it). No Player of the Week, power rankings, streak or milestone-race news. No ROY, DPOY, Sixth Player, Most Improved or Coach of the Year. |
| 4 Presentation | Play-by-play recording, 2D broadcast replay (projection and flat), scorebug, shot clock model, intros, lineup cards, commentary, highlights, timeline, production shows (pregame, halftime, postgame, championship), audio, Game Center | Little: the replay is the strongest part of the game. Kept as is apart from integration fixes. |
| 5 Career | Creator, archetypes, progression, badges, contracts, events, relationships, rival, media, legacy, Career dashboard | Career time does not go through the clock; Career has no calendar view or Network. |
| 6 Owner | HQ, roster cards, profiles, finances, business dashboard, staff, draft, market, trades, meeting, objectives | Consequences are mostly in place; in-season trade deadline and AI activity are missing (phase 3). |
| 7 Network | `FcWorld.news` (dated, by kind and team), transaction log, Full Court Tonight weekly show, News tab | No single feed with importance and links to the team, player or game. |
| 8 Visual, audio | Design system (D-079), synth audio on 8 buses with volume sliders | Kept. Small additions only where a new screen needs them. |
| 10 Release | Windows export script, validator, CI | Physical-device checks and legal review are a person's job (documented in RELEASE_READINESS). |

### Documentation found out of date
- `PROGRESS_LOG.md` stops at 2026-11-22.
- `season-calendar-system.md` describes per-day forks and the clock as if wired; they were not (fixed in N1).
- The Franchise Experience tracker lists M6 as "Not started" although the calendar was committed as work in progress (848d49e).

## 3. Decisions for this phase
| Key | Decision |
|---|---|
| A | Every time control in Owner and Career goes through `FcSeasonClock`. `advance_days` stays for scripts and tests only. |
| B | Each day draws its random numbers from `rng.fork("day:<year>:<day>")` (playoff days use a separate `po:` key). Seeded results change once, on purpose; tests that pinned old numbers are updated and the reason recorded. No save change (the fork derives from the saved seed). |
| C | Long advances run one day per frame with a progress card and a Stop button (stops at the next day boundary). Instant speed runs without drawing in between. |
| D | Before a consequential event (trade deadline, end of the regular season, playoffs, end of the season) a run stops and says so; it never jumps past one silently. |
| E | In-season AI activity is decided by pure rules in `src/league/league_activity.gd` from the day's own forked random stream, so it is reproducible. Every move is a transaction with a news item. |
| F | Weekly awards and power rankings come only from stored results and stats. |
| G | The Network is a view over stored news, transactions and awards (no new invented text). |

## 4. Milestones and acceptance criteria
Every milestone must pass: the import, the unit tests, the live tests, `validate_project` (exit 0), the Creator Studio smoke test (it shares code), and its own new fixed-seed tests. After any simulation change, `tools/simulate_games` keeps its checks in range.

| # | Deliverable | Acceptance criteria |
|---|---|---|
| N0 | Audit and this roadmap | This document; D-080; stale docs corrected. |
| N1 | One clock for both modes | Per-day RNG fork (same league whether played one day at a time, a week at a time or to the end: tested). Owner top bar, HQ, Calendar and Career all advance through the clock. Progress with Stop. Warnings before consequential events (tested). Calendar "Sim to this date". Career calendar. Save keeps date and state (tested). |
| N2 | Living league | AI in-season trades before the deadline, injury-cover signings and releases (rosters always valid: tested). Trade deadline enforced for the user and AI offers (tested). Streak and milestone news. Player of the Week. Power rankings. Expanded season awards. Same seed gives the same moves (tested). |
| N3 | Full Court Network | One feed with importance tiers, filters and links to team, player and game, for Owner and Career. Built only from stored data (tested). |
| N4 | Season lifecycle | All-Star game played and stored apart from standings and stats; draft lottery and offseason steps shown as dated events; preseason camp event. Two seasons through the clock with integrity checks. |
| N5 | Integration and release readiness | Multi-season stress through the clock (no duplicates, no invalid rosters, no date errors, integrity every day). Docs, feature matrix, test totals, progress log. |

## 5. Progress tracker
| Milestone | Status | Summary | Tests | Commit |
|---|---|---|---|---|
| N0 | Done | Audit, roadmap, D-080 | docs only | see git log |
| N1 | Done | Per-day random forks; `FcSeasonClock` stepped runs (begin/step/finish), stops the morning of the All-Star break and the deadline, Career blockers, `passes_events` warning list, `NO_PAUSES` for scripts; `FcClockRunner` (progress card, Stop, Normal/Fast/Instant); Owner top bar, calendar (Sim to this date), Sim Settings dialog and Career Season tab (next day, next game, week, next event, Career calendar) all run the clock; `pause_user_games` off by default | unit 1,736/0 (`test_season_clock` 11), live 230/0, validate 0, Studio PASS; real-click tool passes every clock step (its one failure, signing a free agent at the minimum, also fails before N1: INTEGRATION_AUDIT #18) | see git log |
| N2 | Done | `FcLeagueActivity` (data in `data/rules/league_activity.json`): AI-to-AI trades in the window before the deadline through `FcTrades` (owner's club never touched, Career player protected), injury-cover signings with releases on full rosters, streak news; Player of the Week from stored result lines (ledger key per week); career-points milestone news from the box score; owner trades and AI offers closed after the deadline and in the playoffs; Rookie of the Year (last summer's draft class only), Defensive Player (per 36 minutes, 20+ minutes a game), Sixth Player, Most Improved, Coach of the Year; League tab lists the season's awards; profile honours include them; `tools/league_activity_report.gd` | unit 1,745/0 (`test_league_activity` 9), live 230/0, validate 0, Studio PASS; 30-team report: 1-7 in-season trades, 17-29 signings and releases per season, none after the deadline, integrity clean; season time unchanged (30.4 s vs 34.7 s before N2 on the same machine) | see git log |
| N3 | Done | `FcNetworkFeed` (stories from stored news, the transaction log and the latest day's result lines; importance tiers with the user's club raised; links to game, players and club; power rankings with weekly movement; MVP race; season archive) and `FcNetworkScreen` (filters, lead story, cards, rankings, race, archive) for Owner (rail entry and `network` route) and Career (Season tab); news limit 300 to 1,200 | unit 1,752/0 (`test_network` 7), live 230/0, validate 0, Studio PASS; pictures `validation/next_phase/n3_network_*.png` | see git log |
| N4 | Done | `FcAllStar`: the All-Star game, conference against conference (best players by the award score, healthy, enough games), simulated on the All-Star day from its own random stream, changing no standings, statistics, careers or injuries; summary in `FcSeason.all_star` (additive, kept when archived); All-Star MVP news. Draft lottery news (top three picks, who moved up). Offseason events in the order they happen (meeting, lottery, draft, free agency) on the month-days the offseason code uses; the game's date follows each stage and never goes back. Training camp stays a dated event only: no preseason days or exhibition games are simulated (D-077) | unit 1,757/0 (`test_season_lifecycle` 5), live 230/0, validate 0, Studio PASS | see git log |
| N5 | Done | `tools/season_stress.gd` (many seasons through the clock and the offseason: dates in order, one All-Star game and one Player of the Week per week, every game played once, no trade after the deadline, legal rosters and contracts, the integrity checker, time and save size per season); Windows release export and packaged self-test re-run; docs reconciled | Owner 30 teams x 5 seasons: 0 problems (integrity every 7 days); Career x 6 seasons: 0 problems; 50 seasons (12 teams): all OK, save 6.2 MB (limit 7.8 MB), 0.6 s write, 0.7 s read; game time flat at about 31 s per 30-team season over 3 seasons; `FullCourt.exe` 115 MB, SELFTEST OK | see git log |

## 6. What a person still has to do
- Look at the new screens (calendar Sim to this date, the progress card, Sim Settings, the Network) and judge the feel; the pictures are in `docs/validation/next_phase/`.
- Decide INTEGRATION_AUDIT #18 (the free agent's shown asking price can be below what a signing accepts): a rules decision.
- Physical-device checks (Android phone, gamepad, screen reader) and the legal review before any commercial release (`RELEASE_READINESS.md`).
- Whether Dynasty Mode and Creator Studio should be removed for good (D-080 keeps them frozen until the founder decides).

## 7. Known limits carried into this phase
- Exact shot locations are not simulated (shot charts use the three simulated shot kinds).
- Timeouts and intentional fouls are not modelled by the simulation, so the replay does not show them.
- Physical-device testing (Android, iOS, gamepads, screen readers) needs a person with the hardware.

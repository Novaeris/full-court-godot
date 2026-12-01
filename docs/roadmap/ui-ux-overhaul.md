# UI/UX Overhaul: premium sports-game presentation (D-079)

The programme that makes Full Court look and feel like a produced basketball game rather than a set of application menus, across all three modes. It is a **presentation** overhaul: no simulation, save format, pack outcome, content format or Creator Studio contract changes.

- **Started:** 2026-11-30, from the founder's brief ("Complete Godot UI/UX Overhaul"). The brief asks for autonomous work: each milestone tested, documented, pictured, committed and pushed.
- **Related:** the design system it extends ([UI_POLISH_PLAN.md](../UI_POLISH_PLAN.md), [VISUAL_IDENTITY_PLAN.md](../VISUAL_IDENTITY_PLAN.md), [LOOK_AND_FEEL.md](../LOOK_AND_FEEL.md)), the screens system ([presentation-system.md](../architecture/presentation-system.md)) and the Franchise Experience programme ([franchise-experience-overhaul.md](franchise-experience-overhaul.md)), which keeps owning Owner Mode's data and time features.
- **How to resume:** find the first milestone in the tracker (section 5) that is not **Done** and continue from its acceptance criteria.

## 1. Audit (checked in the code on 2026-11-30)

### What already exists (kept, extended, never duplicated)
| Area | What exists |
|---|---|
| Design tokens and theme | `FcUiTokens` ("Hardwood Night": navy surfaces, court orange, gold headings), `FcUiTheme` builds one Godot `Theme` with type variations, `FcModeSkin` (neutral, broadcast, collectible, franchise; whitelisted properties only), `FcUiContrast`, `FcUiFonts`, Lucide icons (`FcUiIcons`). A style lint (`tests/support/ui_style_baseline.json`) only lets literal colours and font sizes go down. |
| Motion | `FcMotion`: fade, pop, slide, nudge, press, count-up. One switch for reduced motion. Screen changes fade and slide (navigator push/pop). |
| Shell | `FcScreenHost` (backdrop per skin, overlay, toasts, bottom bar on mobile), `FcNavigator` (routes, back stack, rebuild on layout change), `FcModalHost`, `FcNotifier`, `FcLayoutProfile` (desktop / mobile), `FcHints`. Escape and the Android back button go back. |
| Kit (50 files) | Buttons, panels, tables (`FcTable`, sortable, virtual-free), tab bar and pages, nav bar (mobile bottom bar), modal, toasts, loading overlay and skeletons, KPI strip and stat tiles, charts (line, sparkline, stacked bar, radar, heat zones, mini bar), calendar grid, bracket, team header, matchup banner, score bug, lower third, letterhead, news card, contract bar, result badge, rating badge, status chip, search, filters, dropdown, slider, toggle. A development-only Component Gallery shows every one. |
| Identity | Full Court and Novaeris logos (`FcBrand`), procedural team crests and wordmarks (`src/ui/team/`), procedural mode art and arena backdrops (`src/ui/art/`), one player-look resolver with HD and illustrated 2D portraits (`src/ui/player/`). |
| Screens | Main menu, Settings, Credits, Online, New league, Team choice; Owner: HQ (rebuilt in franchise M3), 12 more tabs, calendar, Game Center, full-page player profile; Career: creator, hub (5 tabs); Dynasty: 9 tabs (hub, collection, lineup, packs, market, play, challenges, tournament, season); shared game day, post-game and 2D replay. |

### What makes it look like an application (the gaps this programme closes)
1. **Navigation.** Owner Mode is a row of eleven plain buttons above a row of thirteen text tabs; Career has a lower third, a hint and five tabs; every mode navigates differently. There is no persistent "where am I" bar, no breadcrumb and no gamepad shoulder-button paging.
2. **Palette and type hierarchy.** Navy surfaces and every panel title in gold or orange give no hierarchy: everything shouts at the same level.
3. **Main menu.** Three cards in the top half and an empty bottom half; no news or recent activity; "New Game" is implicit.
4. **Career hub.** A small figure, two numbers, a long hint and four attribute tables. No upcoming games, contract or awards at a glance.
5. **Dynasty hub.** A big bare "63", one card, plain text lists for challenges and packs, a large empty area.
6. **Owner business screens.** Finances, Staff and Market are sentences and number fields; there are no charts of money over time, attendance or fan interest.
7. **Motion.** Hover is an instant colour swap; panels appear all at once; stat values do not count.
8. **Performance.** `show_dashboard` builds all 13 Owner tabs every time it is shown (each advance button rebuilds every table even though one is visible).

### Functionality that must be preserved
Save, load and delete (Continue reads the newest readable save); Owner time controls and phases; Career play, develop, skills, contracts; Dynasty session commits, packs and reveals; game day, post-game and replay; Settings (text size, reduced motion, layout, audio); tutorial and hints; content warnings; Online foundations; Creator Studio (separate project, shares `src/content` only); the Novaeris studio mark; every keyboard shortcut and the back stack. The tests, click tools and screenshot tool reach Owner tabs through `FcApp.TAB_NAMES` and the `FcTabPages` API (`current_tab`, `get_tab_count`, `get_tab_title`, `get_current_tab_control`, `tab_button`, `tab_changed`): any replacement keeps that API.

## 2. Decisions (recorded as D-079)
| Key | Decision |
|---|---|
| A | **No 3D.** The brief's SubViewport 3D player and arena items are replaced by the existing 2D portraits (HD and illustrated), the showcase stage and the procedural arena backdrops. D-078 forbids 3D and the founder made that decision the same day. |
| B | **"Dynasty dashboard" means two things.** The brief's Dynasty list (standings, schedule, draft, free agency, calendar, trades) describes a franchise mode, which in Full Court is Owner Mode; those items go on the Owner HQ and its sections. Full Court's Dynasty Mode is the card game (no league or season, D-077 K), so its dashboard shows its own systems: team identity, lineup, collection, challenges, season track, packs, tournament and rewards. |
| C | **Palette: charcoal and gold.** Neutrals move from navy to a slightly cool charcoal; the primary accent becomes a basketball gold that sits between the logo's orange and championship gold. Token names do not change, so every screen follows. Contrast tests still enforce 4.5:1 text. |
| D | **Hierarchy: white headings with an accent bar.** Panel titles become white display type with a short accent bar instead of gold text; gold is kept for the one thing that matters on a panel (primary action, featured number). |
| E | **One navigation component.** `FcNavPages`: a grouped side rail with icons on desktop, the existing tab bar on compact or touch layouts, the same reading API as `FcTabPages`, pages built only when first opened. Owner and Career use it; Dynasty keeps its touch-first bar and gains the same page header. A shell top bar (`FcTopBar`) shows the breadcrumb, the date or status and the mode's main actions. Gamepad shoulder buttons and Ctrl+Tab / Ctrl+Shift+Tab page through sections. |
| F | **Main menu.** Over the full-screen arena backdrop: a main column with the Continue hero (the newest readable save with its mode's picture), "New game" with the three mode cards and the saved games; a side column with News and updates (`data/ui/menu_news.json`, local text, no network) and Recent activity (the newest saves, from their metadata). The side column drops below on narrow windows. Keyboard and controller focus starts on Continue (or Owner Mode). Built this way instead of a separate menu list with a mode spotlight: the mode cards already carry each mode's picture, so a spotlight would repeat them. |
| G | **Motion is restrained.** Animated hover tint, panel stagger on screen entry (max 6 panels, 40 ms apart), count-up of headline numbers, modal scale-fade. Everything goes through `FcMotion` and stops for reduced motion. |
| H | **Overlap with the franchise programme.** Business screens (Finances, Staff) are redesigned here as the Owner business dashboard; franchise M11 keeps the remaining management screens (draft board, trade machine, market, meetings, League Stat Center) and builds them on this programme's components. |

## 3. Milestones
| # | Milestone | Acceptance |
|---|---|---|
| U0 | Audit, plan, D-079, before pictures | This document; D-079; before pictures of 21 screens at 1920x1080 and 1280x720 in `docs/validation/ui_overhaul/before/`. |
| U1 | Design system refresh | Charcoal and gold tokens; heading style with accent bar; button, tab and card hover/focus/selected states animated; contrast and style-lint tests pass; gallery pictures. |
| U2 | Navigation architecture | `FcNavPages` (rail and tabs, lazy pages, same API), `FcTopBar` with breadcrumb; Owner and Career moved onto them; shoulder and keyboard paging; lazy tab build measured; click tools and live tests pass. |
| U3 | Main menu | Menu column, mode spotlight, news and updates, recent activity, keyboard and gamepad focus order tested; the old result keys (`mode_cards`, `save_cards`, `continue_button`) still returned. |
| U4 | Career dashboard | Hero with large portrait, ratings, level; upcoming games, contract, awards and achievements, season line; all from `FcCareerController` (tested). |
| U5 | Dynasty dashboard | Team identity banner, lineup strip, collection and season progress, challenges as progress cards, packs as purchasable tiles, recent rewards; all from `FcDynastyController` (tested). |
| U6 | Owner business dashboard | Finances: revenue and expense trend charts, breakdown, attendance, fan interest, arena; Staff: organisation view; all from the controller (tested). |
| U7 | Component library completion | Breadcrumb, notification banner, section header, page header, loading screen polish; each in the gallery with a test. |
| U8 | Motion and performance | Stagger, count-ups, modal transitions; frame-time benchmark within `PERFORMANCE_THRESHOLDS.md`; no processing in hidden screens. |
| U9 | Validation and handover | After pictures of every screen at two sizes; keyboard walk-through; full suites; FEATURE_MATRIX, TESTING, LOOK_AND_FEEL updated. |

## 4. What a person still has to check
Taste (colour, motion timing) can only be judged by the founder; gamepad and phone hardware are not available to the automated tests (see `docs/DEVICE_VALIDATION.md`).

## 5. Progress tracker
| # | Status | What was done | Tests | Pictures | Notes |
|---|---|---|---|---|---|
| U0 | Done | Audit, plan, D-079, before pictures | docs only | `validation/ui_overhaul/before/` | – |
| U1 | Done | Charcoal and basketball-gold tokens (same names), white display headings with an accent bar on every panel title, rail / top bar / breadcrumb / hero styles in the theme, animated hover and focus glow on every button (`FcMotion.hover`, off with reduced motion), soft top light on every backdrop, 45 more Lucide icons (0.469.0, ISC), Navigation gallery section; `FcNavPages`, `FcBreadcrumb`, `FcTopBar` built and tested (wired into screens in U2) | test_ui_navigation 8/0, UI suites 141/0, design system 24/0, style lint 3/0, validate 0 | `validation/ui_overhaul/u1/` | gallery count 16 to 17 |
| U2 | Done | Owner and Career moved onto `FcTopBar` + `FcNavPages`: breadcrumb (Owner > team > section, Career > player > section), date or level status, Owner time controls in the top bar (the phase's main action gold, at the right); Owner rail in four groups with icons, Calendar / Save / Help / Main Menu in the rail footer (moves beside the tabs on narrow windows); lazy sections (13 Owner tables were built on every advance, now one); paging keys and shoulder buttons. Fixed on the way: New League dropdowns raised a script error on every change (`FcDropdown` regression test); the click tools were stale since franchise M1/M4 and hung (repaired: sub-pages inside scroll areas, full-page profile, scrolling buttons into view, 5 Career sections); Market offer rounding | unit 1,704/0 (after the new_league baseline), live 226/0, Studio PASS, click tool 65 clicks / 1 problem (audit #18, market rules), Career click 22 / 0, validate 0 | `validation/ui_overhaul/u2/` | layout falls back to tabs below 980 px |
| U3 | Done | Main menu: Continue hero with the save's mode picture, New game caption and mode cards, saved games, News and updates (local data file, 4 newest), Recent activity (4 newest saves), first focus on Continue or Owner Mode; columns flow (side column below on narrow windows; the main column's minimum follows the window width) | test_ui_menu 20/0 (5 new), live menu 6/0, screen matrix 7/0, mode transitions 1/0, shell 34/0 + live 9/0, validate 0 | `validation/ui_overhaul/u3/` | the live menu test now measures with the game theme (the menu is never shown without it) |
| U4 | Done | Career dashboard (`FcCareerDashboard`): hero strip (stage portrait, name and number, position, archetype, age and team chips, level and XP bar, body, overall and potential badges, points, profile button) replaces the lower third; the Card section opens with Season line (KPI), Upcoming games (5, with crests), Contract (salary, years left, contract bar), Honours and achievements (FcRecords honours, career milestones), Attribute groups (now / ceiling), Coach, teammates and rival; then the full card. One tested model, all from the controller. Old `FcCareerHub.hero` removed (its tests rewritten for the new hero) | test_ui_career_hub 7/0 (4 new), career creator 13/0, progression 16/0, live career story, game day, history, transitions, screen matrix all pass, Career click 22/0, layout ratchet 2/0 | `validation/ui_overhaul/u4/` | screenshot tool: new `career_signed` shot |
| U5 | Done | Dynasty dashboard (`FcDynastyHub`): team identity banner (crest from the team colour, identity, record, team overall; on a phone the values follow as a KPI strip), featured card, Recommended next with the wallet, Starting five (compact rows), Progress (collection, season track), Current challenges with progress bars, Packs you can open (tiles), Recent rewards. Desktop Dynasty gets the shared top bar (breadcrumb, wallet, Save and exit) above its tabs. `FcTeamHeader` skips its pills below 480 px; `FcTopBar` reserves only the width its buttons need | full unit 1,711/0, live Dynasty 6/0, screen matrix 7/0, transitions 1/0 | `validation/ui_overhaul/u5/` | layout baselines: desktop Dynasty widths 300-360 (all under the 412 px phone width), noted in the baseline |
| U6 | Not started | | | | |
| U7 | Not started | | | | |
| U8 | Not started | | | | |
| U9 | Not started | | | | |

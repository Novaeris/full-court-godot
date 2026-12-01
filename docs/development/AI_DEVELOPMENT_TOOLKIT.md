# AI development toolkit for Full Court

Written 2026-11-24. This is the one place that says what tools Claude Code has for working on Full Court, why each was chosen or rejected, how to set it up on another machine, and what it costs. Details live in the companion documents: [MCP_INTEGRATIONS.md](MCP_INTEGRATIONS.md), [ASSET_PRODUCTION_PIPELINE.md](ASSET_PRODUCTION_PIPELINE.md), [PLAYER_ANIMATION_PIPELINE.md](PLAYER_ANIMATION_PIPELINE.md). Everything marked "verified" was run, and the evidence is named.

> **2026-11-30 (D-078):** all 3D work was removed: Blender, the Blender MCP, the player and animation pipeline, the model and clip validators and the 3D budget test. The sections below describe only what remains. The 2026-11-24 audit table is kept as history.

## 1. Environment audit (before any change)
| Area | Finding |
|---|---|
| Engine | Godot 4.7.2 stable, `gl_compatibility` (project.godot), command line `godot_console` (winget). Windows 11 development machine; Ubuntu in CI |
| Blender | **Not installed and never used.** No `.blend` or `.glb` files, no `assets/` 3D content: all characters were generated in code (D-072) |
| Asset workflow | Images through Godot import; brand images rebuilt by `tools/build_brand_assets.sh`; audio synthesised in code (`FcAudioSynth`, `data/ui/audio.json`); fonts and icons in `assets/` with `assets/ART_PROVENANCE.md` |
| Tests | 1,683 unit and 240 live tests (headless Godot), the Creator Studio smoke test, simulation, economy and playthrough tools; style lint; `tools/perf_benchmark.gd` for frame time (run by hand: they need a window) |
| CI | `.github/workflows/ci.yml` (unit, live, 1000-game simulation, economy), `long-checks.yml` (weekly), `release.yml` (Windows build on a version tag). No asset validation, no GDScript-error scan, no Studio smoke, no Blender |
| Claude Code configuration | No project `.claude` folder, no `.mcp.json`, no project skills. User settings: a few git permissions, model choice. One user-level MCP server (Neon, a database service, unrelated). CLAUDE.md holds the project rules |
| Tools on the machine | Node 18+, `uv`/`uvx`, ffmpeg, git, `gh`, winget, PowerShell. Python only inside another tool's virtualenv (the scripts here use the standard library) |
| Conventions kept | CLAUDE.md rules, docs updated in the same change, tests with fixed seeds, no placeholder systems, nothing pushed without being asked (this plan asked for pushes) |

## 2. What is installed now
| Integration | Version | Where it is declared | Verified by |
|---|---|---|---|
| **Godot MCP** (Coding-Solo/godot-mcp) | 0.1.1, MIT | `.mcp.json` | `python tools/mcp/probe_mcp.py godot --call get_godot_version` returned 4.7.2; 14 tools listed |
| **Project skill** `full-court-verify` | n/a | `.claude/skills/full-court-verify/SKILL.md` | read-through against the commands it names |
| **MCP probe** | n/a | `tools/mcp/probe_mcp.py` | used for the server above |
| **Project validator** | n/a | `tools/validate_project.gd`, `tests/support/project_validator.gd` | 7 unit tests prove each check; it found two real broken tools on the first run (fixed) |
| **Audio preparation** | n/a | `tools/audio/prepare_audio.ps1` | a -49.8 LUFS test tone came out at -15.96 LUFS (target -16), silence trimmed |
| **CI additions** | n/a | `ci.yml` (validate, Studio smoke) | the new CI steps pass locally and are watched on GitHub |

### Set up a new machine (reproducible)
1. Clone the repository; install Godot 4.7.2 (`winget install GodotEngine.GodotEngine`), Node 18+, `uv`.
3. Start Claude Code in the repository and approve the project MCP server it offers (`godot`), or run `claude mcp list`.
4. `python tools/mcp/probe_mcp.py godot --call get_godot_version`.
5. `godot_console --headless --path . --import --quit`, then `godot_console --headless --path . --script res://tools/validate_project.gd` (exit 0).

## 3. Evaluation of every candidate
Each entry: what it provides; how it connects to Claude Code; fit with this project; licence; cost; security; verdict.

### Godot development
**Godot MCP (Coding-Solo): INSTALLED** (details in MCP_INTEGRATIONS.md). Launch and run the project, read its debug output, create scenes and nodes. File-level, works with the stock editor, no plugin. It does not replace the headless test runner. Verdict: worthwhile.

**Other Godot MCP servers (GDAI MCP plugin, godot-ai): NOT installed.** Both add an editor plugin and overlap with the server above; GDAI's price is reported inconsistently. Revisit only if live editor control becomes necessary.

**Godot-specific Claude skills (godogen, GodotPrompter, Godot-Claude-Skills, others): NOT installed.** They are aimed at generating whole games or generic GDScript help; this project has conventions, a test suite and CLAUDE.md, and third-party skills are instructions an agent follows, which is a supply-chain risk unless reviewed line by line. **"GameDev Skills by Setcode" could not be found** in a search, so it was not evaluated. The needed knowledge is in the project skill `full-court-verify` (and CLAUDE.md), which also records Godot pitfalls already hit in this repository.

**Scene validation and automated playtesting: BUILT IN-HOUSE.** `tools/validate_project.gd` (GDScript compile errors, broken scenes, missing or unimported assets, invalid JSON and audio data; run in CI); the live tests (real scene tree, input, focus); `tools/screenshot.gd` and `tools/character_showcase.gd` (pictures of the real screens); `tools/click_test.gd` and `tools/ui_playthrough.gd` (scripted playthroughs); Godot MCP `run_project`/`get_debug_output` for ad-hoc runs. Verdict: sufficient; a gameplay bot is not justified yet.

### Audio
**ElevenLabs: NOT installed.** Text-to-speech, voice cloning and sound-effect generation by API (sound effects 0.12 dollars per generated minute; its free plan is non-commercial per third-party summaries, the Starter plan at about 6 dollars a month is the minimum for commercial licensing). Fits the commentary design: `FcCommentarySink` is a swappable interface (captions today), so recorded voice lines generated with the owner's own account could be a sink. Needs an account, an API key and a decision about synthetic voices that are not this plan's to make. Security: sends text to a third party; a key must never be committed. Verdict: not now; the path is documented (generate offline, run `prepare_audio.ps1`, add the file with a provenance line, keep the synth recipe as fallback).

**Audacity: NOT installed.** GPL audio editor for hand editing. Everything it would do for the game (trim, normalise, convert) is scripted with ffmpeg (`tools/audio/prepare_audio.ps1`), which is repeatable and can run in CI; a GUI editor is a manual step Claude Code cannot drive. Install it only if a person wants to edit by ear.

**AI-generated sound effects and music: policy.** The game makes every sound itself (`data/ui/audio.json`, `FcAudioSynth`, no unlicensed audio, decision D4). External or AI-generated audio may be added only with the founder's approval, a provenance line, a licence that allows commercial use, loudness preparation by the script, and a synth fallback so a missing file never breaks the game. The audio validator (`check_audio`) enforces buses, gain range, fallbacks and loop rules.

### Development infrastructure
**GitHub Actions: IMPROVED.** `ci.yml` also runs the project validator and the Creator Studio smoke test.

**Automated testing, build automation, asset validation: IN PLACE** (above). Not added: a frame-time gate in CI (it needs a GPU; frame time is measured by hand with `tools/perf_benchmark.gd`).

**Claude Code skills and MCP integrations:** project-scoped, committed, pinned, no credentials. One project skill was written; more are added only when a repeated task earns one.

## 4. Quality assurance now available
| Risk | Check | Where |
|---|---|---|
| GDScript errors | every `.gd` must compile | `validate_project.gd`; found two real broken dev tools |
| Broken scenes and resources | every `.tscn`/`.tres` loads, dependencies exist | same |
| Missing imported assets | every asset has an `.import` leading to an imported copy (folders with `.gdignore` are skipped, as Godot does) | same |
| Audio data | buses, gains, fallbacks, loops, volume setting per bus | `check_audio`, tests |
| Performance regressions | frame time and memory of the replay screen, measured by hand | `tools/perf_benchmark.gd` (needs a window) |
| Test regressions | unit, live, Studio smoke, simulation, economy | `ci.yml` |
| Export failures | the Windows export runs on a version tag (`release.yml`); **not** on every push (it needs 700 MB of templates) | `release.yml` |

## 5. Remaining manual setup and decisions for the owner
- Approve the project MCP server the first time Claude Code asks.
- Decisions that are NOT mine to make and were not made: paying for ElevenLabs; using AI-generated or synthetic-voice audio.

## 6. Costs
Spent: nothing. Needed: nothing. Optional: ElevenLabs from about 6 dollars a month, not recommended now.

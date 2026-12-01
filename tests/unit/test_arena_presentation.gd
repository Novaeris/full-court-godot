extends FcTestCase
## Arena presentation (Broadcast pass 2, M5): the player introductions use only the recorded starters and the lineup card's own numbers.

const SEEDS := [3, 12, 77]
var world: FcWorld
var ratings: FcPlayerRatings


func before_each() -> void:
	var data := FcGenerationData.load_default()
	var defs := FcDefinitionSet.load_default()
	var cfg := FcGenerationConfig.load_default(data)
	cfg.team_count = 4
	cfg.conference_count = 1
	cfg.divisions_per_conference = 1
	cfg.free_agent_count = 0
	world = FcWorldGenerator.new(data, defs, cfg).generate(31415)
	ratings = FcPlayerRatings.load_default()


func _timeline(seed_value: int) -> FcBroadcastTimeline:
	var ids := world.teams.ids()
	var sim := FcGameSimulator.new()
	sim.recorder = FcGameEventLog.new()
	var box := sim.simulate(FcGameTeam.from_world(world, ids[0], ratings), FcGameTeam.from_world(world, ids[1], ratings), FcRng.new(seed_value))
	return FcBroadcastTimeline.build(FcReplayModel.build(sim.recorder, box))


# --- player introductions ------------------------------------------------------------------------------------------------------------

func test_introductions_use_the_recorded_starters_and_the_lineup_cards_numbers() -> void:
	for s in SEEDS:
		var t := _timeline(s)
		var steps := FcPlayerIntroductions.plan(t)
		assert_eq(steps.size(), 10, "five starters a side")
		assert_eq(steps, FcPlayerIntroductions.plan(t), "deterministic")
		var card := FcBroadcastGraphics.lineup_card(t)
		for k in 10:
			var step: Dictionary = steps[k]
			assert_eq(int(step["side"]), 1 if k < 5 else 0, "visitors first, then the home team")
			var rows: Array = card["sides"][int(step["side"])]["rows"]
			var found := false
			for row in rows:
				if str(row[1]) == str(step["name"]):
					found = true
					assert_eq(str(row[0]), str(step["number"]) if int(step["number"]) > 0 else "", "the number is the lineup card's")
					assert_eq(str(row[2]), str(step["position"]))
			assert_true(found, "%s is on the lineup card" % step["name"])
			var shot: Dictionary = step["shot"]
			assert_true(bool(shot["critical"]) and shot["preset"] == FcCameraDirector.PRESET_CLOSEUP and FcCourtLayout.inside_court(shot["focus"]))
			assert_eq(step["spotlight"]["kind"], "introduction")
			assert_eq(FcSpotlightModel.stat_text(step["spotlight"]), "", "an introduction states no statistic")
		assert_true(is_equal_approx(FcPlayerIntroductions.total_seconds(steps), 10.0 * FcPlayerIntroductions.SECONDS_PER_PLAYER))
	assert_eq(FcPlayerIntroductions.plan(null), [])

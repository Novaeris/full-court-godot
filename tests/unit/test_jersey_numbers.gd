extends FcTestCase
## The per-game DISPLAY jersey numbers (FcJerseyNumbers, used by the broadcast graphics, commentary and player introductions): unique, in range,
## independent of listing order, never a retired number, and a clean end when every number is taken.

func test_jersey_numbers_are_unique_in_range_and_stable_for_a_roster() -> void:
	var ids: Array = []
	for i in 15:
		ids.append(1000 + i * 7)
	var a := FcJerseyNumbers.assign(ids)
	var seen := {}
	for id in ids:
		var n: int = a[id]
		assert_true(n >= FcJerseyNumbers.MIN_NUMBER and n <= FcJerseyNumbers.MAX_NUMBER, "number %d in range" % n)
		assert_true(not seen.has(n), "no two teammates share %d" % n)
		seen[n] = true


func test_jersey_numbers_do_not_depend_on_listing_order() -> void:
	var ids: Array = [5, 17, 99, 120, 4000, 4001, 4002]
	var reversed := ids.duplicate()
	reversed.reverse()
	assert_eq(FcJerseyNumbers.assign(ids), FcJerseyNumbers.assign(reversed))


func test_jersey_numbers_skip_retired_numbers() -> void:
	var ids: Array = [11, 12, 13, 14]
	var plain := FcJerseyNumbers.assign(ids)
	var retired: Array = plain.values()
	var with_retired := FcJerseyNumbers.assign(ids, retired)
	for id in ids:
		assert_true(not retired.has(with_retired[id]), "retired numbers are never issued")


func test_jersey_numbers_end_when_every_number_is_taken() -> void:
	var retired: Array = []
	for n in range(1, 100):
		retired.append(n)
	var out := FcJerseyNumbers.assign([1, 2], retired)
	assert_eq(out[1], 0, "no free number: 0 (display nothing), and the loop ends")

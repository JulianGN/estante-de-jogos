extends TestCase

const Types = preload("res://games/mastermind/logic/MastermindTypes.gd")
const Rules = preload("res://games/mastermind/logic/MastermindRules.gd")


func test_secret_generation_determinism_and_constraints() -> void:
	var easy_a: PackedInt32Array = Rules.generate_secret(4, 6, false, 1234)
	var easy_b: PackedInt32Array = Rules.generate_secret(4, 6, false, 1234)
	assert_eq(easy_a, easy_b)
	assert_true(Rules.is_valid_guess(easy_a, 4, 6, false))

	var seen: Dictionary = {}
	for sym in easy_a:
		assert_false(seen.has(sym), "Modo Fácil não deve repetir símbolos na senha.")
		seen[sym] = true

	var hard: PackedInt32Array = Rules.generate_secret(5, 8, true, 999)
	assert_true(Rules.is_valid_guess(hard, 5, 8, true))


func test_evaluate_guess_handles_duplicates_without_double_counting() -> void:
	var fb1: Dictionary = Rules.evaluate_guess(
		PackedInt32Array([0, 0, 1, 2]), PackedInt32Array([0, 3, 0, 0])
	)
	assert_eq(int(fb1["exact"]), 1)
	assert_eq(int(fb1["partial"]), 1)

	var fb2: Dictionary = Rules.evaluate_guess(
		PackedInt32Array([0, 1, 1, 2]), PackedInt32Array([1, 1, 1, 3])
	)
	assert_eq(int(fb2["exact"]), 2)
	assert_eq(int(fb2["partial"]), 0)

	var fb2_dup: Dictionary = Rules.evaluate_guess(
		PackedInt32Array([0, 1, 2, 2]), PackedInt32Array([1, 1, 1, 3])
	)
	assert_eq(int(fb2_dup["exact"]), 1)
	assert_eq(int(fb2_dup["partial"]), 0)

	var fb3: Dictionary = Rules.evaluate_guess(
		PackedInt32Array([0, 0, 0, 1]), PackedInt32Array([1, 0, 0, 0])
	)
	assert_eq(int(fb3["exact"]), 2)
	assert_eq(int(fb3["partial"]), 2)

	var fb4: Dictionary = Rules.evaluate_guess(
		PackedInt32Array([7, 7, 2, 5, 0]), PackedInt32Array([7, 2, 7, 0, 7])
	)
	assert_eq(int(fb4["exact"]), 1)
	assert_eq(int(fb4["partial"]), 3)

	var win_fb: Dictionary = Rules.evaluate_guess(
		PackedInt32Array([3, 1, 4, 2]), PackedInt32Array([3, 1, 4, 2])
	)
	assert_true(Rules.is_winning_feedback(win_fb, 4))


func test_is_valid_guess_rejects_invalid_inputs() -> void:
	assert_false(Rules.is_valid_guess(PackedInt32Array([0, 1, 2]), 4, 6, false))
	assert_false(Rules.is_valid_guess(PackedInt32Array([0, 1, 2, 6]), 4, 6, true))
	assert_false(Rules.is_valid_guess(PackedInt32Array([0, 1, -1, 2]), 4, 6, true))
	assert_false(Rules.is_valid_guess(PackedInt32Array([0, 1, 1, 2]), 4, 6, false))
	assert_true(Rules.is_valid_guess(PackedInt32Array([0, 1, 1, 2]), 4, 6, true))

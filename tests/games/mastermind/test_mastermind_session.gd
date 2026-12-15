extends TestCase

const Types = preload("res://games/mastermind/logic/MastermindTypes.gd")
const SessionScript = preload("res://games/mastermind/logic/MastermindSession.gd")


func test_easy_duplicate_guard_backspace_and_hint() -> void:
	var session: SessionScript = SessionScript.create_with_secret(
		CoreTypes.Difficulty.EASY, PackedInt32Array([2, 4, 0, 5]), 77
	)
	assert_eq(session.code_length, 4)
	assert_false(session.allow_duplicates)
	assert_false(session.has_progress())

	var p1: Dictionary = session.place_symbol(1)
	assert_true(bool(p1["ok"]))
	var dup: Dictionary = session.place_symbol(1)
	assert_false(bool(dup["ok"]))
	assert_eq(str(dup["reason"]), "duplicate")

	assert_true(session.backspace())
	assert_eq(session.current_guess[0], Types.EMPTY_SLOT)

	assert_true(bool(session.place_symbol(0)["ok"]))
	assert_true(bool(session.place_symbol(1)["ok"]))
	assert_true(bool(session.place_symbol(3)["ok"]))
	assert_false(session.can_submit())
	assert_true(bool(session.place_symbol(4)["ok"]))
	assert_true(session.can_submit())

	var sub: Dictionary = session.submit_guess()
	assert_true(bool(sub["submitted"]))
	assert_eq(int(sub["exact"]), 0)
	assert_eq(int(sub["partial"]), 2)
	assert_true(session.has_progress())

	assert_true(session.can_use_hint())
	var hint_res: Dictionary = session.use_hint()
	assert_true(bool(hint_res["used"]))
	assert_eq(int(hint_res["slot"]), 0)
	assert_eq(int(hint_res["symbol"]), 2)
	assert_eq(session.current_guess[0], 2)


func test_loss_on_max_attempts_and_serialization() -> void:
	var session: SessionScript = SessionScript.create_with_secret(
		CoreTypes.Difficulty.MEDIUM, PackedInt32Array([0, 1, 2, 3]), 55
	)
	session.elapsed_seconds = 42

	# Faz 2 tentativas erradas e valida serialização antes do fim
	for _i in range(2):
		for slot in range(4):
			session.select_slot(slot)
			session.place_symbol(5)
		assert_true(bool(session.submit_guess()["submitted"]))

	var saved: Dictionary = session.to_dict()
	var restored: SessionScript = SessionScript.from_dict(saved) as SessionScript
	assert_not_null(restored)
	assert_eq(restored.attempts.size(), 2)
	assert_eq(restored.elapsed_seconds, 42)
	assert_eq(restored.secret, PackedInt32Array([0, 1, 2, 3]))
	assert_false(restored.is_game_over())

	# Save inválido deve retornar null
	var bad_ver: Dictionary = saved.duplicate(true)
	bad_ver["version"] = 99
	assert_null(SessionScript.from_dict(bad_ver))

	var bad_secret: Dictionary = saved.duplicate(true)
	bad_secret["secret"] = [0, 1]
	assert_null(SessionScript.from_dict(bad_secret))

	# Completa as 8 tentativas restantes com erro para validar derrota
	for _j in range(8):
		for slot in range(4):
			restored.select_slot(slot)
			restored.place_symbol(5)
		assert_true(bool(restored.submit_guess()["submitted"]))

	assert_true(restored.is_lost())
	assert_true(restored.is_game_over())

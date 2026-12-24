extends TestCase

const SessionScript = preload("res://games/pipes/logic/PipesSession.gd")
const Levels = preload("res://games/pipes/logic/PipesLevels.gd")


func test_session_rotate_undo_hint_restart_and_win() -> void:
	var session: RefCounted = SessionScript.create_for_level("easy_01_nascente")
	assert_not_null(session)
	assert_eq(int(session.moves_count), 0)
	assert_false(session.can_undo())

	var hint: Dictionary = session.compute_hint(true)
	assert_true(bool(hint["found"]))
	assert_eq(int(session.hints_used), 1)
	var idx: int = int(hint["cell_idx"])

	assert_true(session.rotate_cell(idx))
	assert_eq(int(session.moves_count), 1)
	assert_true(session.can_undo())
	assert_true(session.undo())
	assert_eq(int(session.moves_count), 0)
	assert_eq(int(session.undos_used), 1)

	session.add_elapsed_second()
	assert_eq(int(session.elapsed_seconds), 1)
	session.restart()
	assert_eq(int(session.elapsed_seconds), 0)
	assert_eq(int(session.hints_used), 0)

	# Restaura via serialização e resolve perfeitamente.
	var restored: RefCounted = SessionScript.from_dict(session.to_dict())
	assert_not_null(restored)
	var guard: int = 0
	while not restored.is_won() and guard < 100:
		var h: Dictionary = restored.compute_hint(false)
		assert_true(restored.rotate_cell(int(h["cell_idx"])))
		guard += 1
	assert_true(restored.is_won())
	assert_true(restored.is_perfect_par())
	assert_false(Levels.get_next_level_id(str(restored.level_id)).is_empty())

extends TestCase

const Types = preload("res://games/klotski/logic/KlotskiTypes.gd")
const SessionScript = preload("res://games/klotski/logic/KlotskiSession.gd")
const Levels = preload("res://games/klotski/logic/KlotskiLevels.gd")


func test_session_move_undo_restart_and_hint() -> void:
	var session: RefCounted = SessionScript.create_for_level("easy_02_corredor")
	assert_not_null(session)
	assert_eq(int(session.moves_count), 0)
	assert_false(session.can_undo())

	var hint: Dictionary = session.compute_hint(true)
	assert_true(bool(hint["found"]))
	assert_eq(int(session.hints_used), 1)
	var mv: RefCounted = hint["move"] as RefCounted
	assert_true(session.apply_move(mv))
	assert_eq(int(session.moves_count), 1)
	assert_true(session.can_undo())

	assert_true(session.undo())
	assert_eq(int(session.moves_count), 0)
	assert_eq(int(session.undos_used), 1)

	assert_true(session.apply_move(mv))
	session.add_elapsed_second()
	assert_eq(int(session.elapsed_seconds), 1)
	session.restart()
	assert_eq(int(session.moves_count), 0)
	assert_eq(int(session.elapsed_seconds), 0)
	assert_eq(int(session.hints_used), 0)


func test_session_win_perfect_par_and_serialization() -> void:
	var session: RefCounted = SessionScript.create_for_level("easy_01_abertura")
	assert_not_null(session)
	var before_dict: Dictionary = session.to_dict()
	var restored: RefCounted = SessionScript.from_dict(before_dict)
	assert_not_null(restored)
	assert_eq(str(restored.level_id), "easy_01_abertura")

	var hint: Dictionary = session.compute_hint(false)
	assert_eq(int(session.hints_used), 0)
	var mv: RefCounted = hint["move"] as RefCounted
	assert_true(session.apply_move(mv))
	assert_true(session.is_won())
	assert_true(session.is_perfect_par())
	assert_false(Levels.get_next_level_id(str(session.level_id)).is_empty())
	assert_eq(Types.clamp_difficulty(99), Types.DIFFICULTY_HARD)

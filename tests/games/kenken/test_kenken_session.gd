extends TestCase

const Types = preload("res://games/kenken/logic/KenKenTypes.gd")
const SessionScript = preload("res://games/kenken/logic/KenKenSession.gd")


func test_session_moves_notes_undo_mistakes_and_serialization() -> void:
	var session: SessionScript = (
		SessionScript.create(CoreTypes.Difficulty.EASY, 42) as SessionScript
	)
	var target_cell: int = 0
	var right_digit: int = session.puzzle.solution[target_cell]
	var wrong_digit: int = 1 if right_digit != 1 else 2

	# Notas e desfazer
	assert_true(session.toggle_note(target_cell, wrong_digit))
	assert_eq(session.notes[target_cell], Types.bit(wrong_digit))
	assert_true(session.undo())
	assert_eq(session.notes[target_cell], 0)

	# Dígito errado incrementa contador de erros
	var wrong_res: Dictionary = session.set_digit(target_cell, wrong_digit)
	assert_true(bool(wrong_res["changed"]))
	assert_false(bool(wrong_res["correct"]))
	assert_eq(session.mistakes, 1)
	assert_true(session.is_cell_wrong(target_cell))

	# Dígito correto substitui o errado e limpa nota em vizinho da linha
	var peer_cell: int = 1
	assert_true(session.toggle_note(peer_cell, right_digit))
	var ok_res: Dictionary = session.set_digit(target_cell, right_digit)
	assert_true(bool(ok_res["correct"]))
	assert_true(session.is_cell_locked(target_cell))
	assert_eq(session.notes[peer_cell] & Types.bit(right_digit), 0)

	# Round-trip de serialização
	var data: Dictionary = session.to_dict()
	var restored: SessionScript = SessionScript.from_dict(data) as SessionScript
	assert_not_null(restored)
	assert_eq(restored.mistakes, 1)
	assert_eq(restored.values[target_cell], right_digit)

	# Dica e vitória
	var safety: int = 0
	while not session.is_won() and safety < 25:
		var h: Dictionary = session.use_hint()
		assert_eq(str(h["action"]), "fill")
		safety += 1
	assert_true(session.is_won())


func test_session_loses_on_three_mistakes() -> void:
	var session: SessionScript = (
		SessionScript.create(CoreTypes.Difficulty.MEDIUM, 77) as SessionScript
	)
	var cell: int = 0
	var wrong: int = 1 if session.puzzle.solution[cell] != 1 else 2
	for _i in range(Types.MAX_MISTAKES):
		var res: Dictionary = session.set_digit(cell, wrong)
		assert_true(bool(res["changed"]))
		if not session.is_lost():
			assert_true(session.erase_cell(cell))
	assert_true(session.is_lost())
	assert_true(session.is_game_over())

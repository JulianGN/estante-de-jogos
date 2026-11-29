extends TestCase

const Types = preload("res://games/sudoku/logic/SudokuTypes.gd")
const Generator = preload("res://games/sudoku/logic/SudokuGenerator.gd")
const Session = preload("res://games/sudoku/logic/SudokuSession.gd")


func test_session_moves_notes_undo_mistakes_and_win() -> void:
	var generated: Dictionary = Generator.generate(CoreTypes.Difficulty.EASY, 4242)
	var session: Variant = Session.create_from_generated(generated, 3)
	var puzzle: PackedInt32Array = generated["puzzle"] as PackedInt32Array
	var solution: PackedInt32Array = generated["solution"] as PackedInt32Array

	var given_cell: int = -1
	var empty_cell: int = -1
	for i in range(Types.CELLS):
		if puzzle[i] != 0 and given_cell == -1:
			given_cell = i
		elif puzzle[i] == 0 and empty_cell == -1:
			empty_cell = i

	assert_true(session.is_given(given_cell))
	assert_false(bool(session.place_digit(given_cell, 1)["changed"]), "Given é imutável.")

	# Notas e desfazer
	assert_true(session.toggle_note(empty_cell, 4))
	assert_true((session.notes[empty_cell] & Types.bit(4)) != 0)
	assert_true(session.can_undo())
	assert_true(session.undo())
	assert_eq(session.notes[empty_cell], 0)

	# Jogada errada conta erro e permite correção
	var wrong_digit: int = 1 if solution[empty_cell] != 1 else 2
	var wrong_res: Dictionary = session.place_digit(empty_cell, wrong_digit)
	assert_true(bool(wrong_res["changed"]))
	assert_false(bool(wrong_res["correct"]))
	assert_eq(int(session.mistakes), 1)
	assert_true(session.is_wrong(empty_cell))

	# Nota em célula errada limpa o erro e alterna a nota
	assert_true(session.toggle_note(empty_cell, solution[empty_cell]))
	assert_eq(session.values[empty_cell], 0)
	assert_true((session.notes[empty_cell] & Types.bit(solution[empty_cell])) != 0)

	# Jogada correta limpa nota nos vizinhos e trava a célula
	var peer_empty: int = -1
	for peer in Types.peers(empty_cell):
		if puzzle[peer] == 0:
			peer_empty = peer
			break
	assert_true(session.toggle_note(peer_empty, solution[empty_cell]))
	var ok_res: Dictionary = session.place_digit(empty_cell, solution[empty_cell])
	assert_true(bool(ok_res["correct"]))
	assert_eq(session.notes[empty_cell], 0)
	assert_eq(
		session.notes[peer_empty] & Types.bit(solution[empty_cell]),
		0,
		"Nota do dígito colocado deve ser limpa nos vizinhos.",
	)
	assert_true(session.is_cell_locked(empty_cell))
	assert_false(session.clear_cell(empty_cell), "Célula já correta não é apagada.")

	# Dica e conclusão
	var hint: Dictionary = session.apply_hint()
	assert_false(hint.is_empty())
	assert_eq(int(session.hints_used), 1)

	for i in range(Types.CELLS):
		if session.values[i] != solution[i]:
			session.place_digit(i, solution[i])
	assert_true(session.is_won())
	assert_true(session.is_game_over())


func test_session_loses_on_three_mistakes_and_serializes() -> void:
	var generated: Dictionary = Generator.generate(CoreTypes.Difficulty.EASY, 777)
	var session: Variant = Session.create_from_generated(generated, 3)
	var puzzle: PackedInt32Array = generated["puzzle"] as PackedInt32Array
	var solution: PackedInt32Array = generated["solution"] as PackedInt32Array

	var target: int = -1
	for i in range(Types.CELLS):
		if puzzle[i] == 0:
			target = i
			break

	session.toggle_note(target, 9)
	session.elapsed_seconds = 95
	var wrong: int = 1 if solution[target] != 1 else 2
	session.place_digit(target, wrong)

	var dict: Dictionary = session.to_dict()
	var restored: Variant = Session.from_dict(dict)
	assert_not_null(restored)
	assert_eq(int(restored.mistakes), 1)
	assert_eq(int(restored.elapsed_seconds), 95)
	assert_eq(int(restored.values[target]), wrong)

	var alt_wrong: int = 3 if solution[target] != 3 else 4
	restored.place_digit(target, alt_wrong)
	var final_res: Dictionary = restored.place_digit(target, wrong)
	assert_true(bool(final_res["lost"]))
	assert_true(restored.is_lost())
	assert_false(bool(restored.place_digit(target, solution[target])["changed"]))

extends TestCase

const SUDOKU_SCENE: PackedScene = preload("res://games/sudoku/ui/SudokuGame.tscn")
const Types = preload("res://games/sudoku/logic/SudokuTypes.gd")
const Generator = preload("res://games/sudoku/logic/SudokuGenerator.gd")
const SessionScript = preload("res://games/sudoku/logic/SudokuSession.gd")


func test_sudoku_ui_interactions_notes_hint_and_win() -> void:
	var game: GameModule = SUDOKU_SCENE.instantiate() as GameModule
	assert_not_null(game)
	game.call("set_animations_enabled", false)
	game.call("set_skip_saved_prompt_for_test", true)
	var config: GameSessionConfig = GameSessionConfig.create(
		"sudoku", CoreTypes.GameMode.SOLO, CoreTypes.Difficulty.EASY
	)
	game.setup_session(config)
	scene_tree.root.add_child(game)
	await scene_tree.process_frame

	var generated: Dictionary = Generator.generate(CoreTypes.Difficulty.EASY, 5150)
	var session: SessionScript = SessionScript.create_from_generated(generated, 3)
	game.call("load_session_for_testing", session)
	await scene_tree.process_frame

	var board: Control = game.find_child("SudokuBoard", true, false) as Control
	var keypad: Control = game.find_child("SudokuKeypad", true, false) as Control
	assert_not_null(board)
	assert_not_null(keypad)

	# Hit-test cobre todas as 81 células
	var seen_cells: Dictionary = {}
	for i in range(Types.CELLS):
		var rect: Rect2 = board.call("get_cell_rect", i) as Rect2
		var hit: int = int(board.call("hit_test_cell", rect.get_center()))
		assert_eq(hit, i)
		seen_cells[hit] = true
	assert_eq(seen_cells.size(), Types.CELLS)

	var finished_results: Array[GameResult] = []
	var fin_err: Error = game.game_finished.connect(
		func(res: GameResult) -> void: finished_results.append(res)
	)
	assert_eq(fin_err, OK)

	# Encontra duas células vazias para testar notas, erro, undo e vitória
	var empties: PackedInt32Array = PackedInt32Array()
	for i in range(Types.CELLS):
		if session.puzzle[i] == 0:
			empties.append(i)
	assert_true(empties.size() >= 2)

	var first: int = empties[0]
	game.call("tap_cell", first)
	assert_eq(int(game.call("get_selected_cell")), first)

	# Modo notas
	game.call("toggle_notes", true)
	assert_true(bool(game.call("is_notes_mode")))
	game.call("press_digit", 1)
	assert_true((session.notes[first] & Types.bit(1)) != 0)
	game.call("toggle_notes", false)

	# Jogada errada + desfazer
	var wrong: int = 1 if session.solution[first] != 1 else 2
	game.call("press_digit", wrong)
	assert_eq(int(session.mistakes), 1)
	assert_true(session.is_wrong(first))
	game.call("press_undo")
	assert_eq(int(session.values[first]), 0)

	# Dica explicada
	game.call("press_hint")
	assert_eq(int(session.hints_used), 1)
	assert_false(str(game.call("get_info_text")).is_empty())

	# Completa as restantes pela interface
	for i in range(Types.CELLS):
		if session.values[i] != session.solution[i]:
			game.call("tap_cell", i)
			game.call("press_digit", session.solution[i])
	await scene_tree.process_frame

	assert_true(session.is_won())
	assert_eq(finished_results.size(), 1)
	var res: GameResult = finished_results[0]
	assert_eq(res.game_id, "sudoku")
	assert_eq(res.mode, CoreTypes.GameMode.SOLO)
	assert_eq(res.outcome, CoreTypes.MatchOutcome.WIN)
	assert_true(res.timed)

	scene_tree.root.remove_child(game)
	game.free()
	await scene_tree.process_frame

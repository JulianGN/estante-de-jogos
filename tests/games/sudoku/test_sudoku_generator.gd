extends TestCase

const Types = preload("res://games/sudoku/logic/SudokuTypes.gd")
const Solver = preload("res://games/sudoku/logic/SudokuSolver.gd")
const Grader = preload("res://games/sudoku/logic/SudokuGrader.gd")
const Generator = preload("res://games/sudoku/logic/SudokuGenerator.gd")


func test_generator_is_deterministic_unique_and_symmetric() -> void:
	var a: Dictionary = Generator.generate(CoreTypes.Difficulty.EASY, 12345)
	var b: Dictionary = Generator.generate(CoreTypes.Difficulty.EASY, 12345)
	var puz_a: PackedInt32Array = a["puzzle"] as PackedInt32Array
	var sol_a: PackedInt32Array = a["solution"] as PackedInt32Array
	assert_eq(Types.board_to_string(puz_a), Types.board_to_string(b["puzzle"] as PackedInt32Array))
	assert_eq(
		Types.board_to_string(sol_a), Types.board_to_string(b["solution"] as PackedInt32Array)
	)
	assert_true(Solver.has_unique_solution(puz_a))
	assert_eq(Types.count_filled(sol_a), Types.CELLS)
	assert_true(Types.is_board_consistent(sol_a))

	for i in range(Types.CELLS):
		var mirror: int = Types.CELLS - 1 - i
		assert_eq(puz_a[i] != 0, puz_a[mirror] != 0, "Remoção deve ser simétrica.")


func test_generator_respects_difficulty_tiers_within_mobile_budget() -> void:
	var difficulties: Array[CoreTypes.Difficulty] = [
		CoreTypes.Difficulty.EASY,
		CoreTypes.Difficulty.MEDIUM,
		CoreTypes.Difficulty.HARD,
	]
	for idx in range(difficulties.size()):
		var diff: CoreTypes.Difficulty = difficulties[idx]
		var t0: int = Time.get_ticks_msec()
		var generated: Dictionary = Generator.generate(diff, 9000 + idx * 77)
		var elapsed: int = Time.get_ticks_msec() - t0
		var puzzle: PackedInt32Array = generated["puzzle"] as PackedInt32Array
		assert_true(
			Solver.has_unique_solution(puzzle), "Dificuldade %d deve ter solução única." % diff
		)
		var analysis: Dictionary = Grader.analyze(puzzle)
		assert_true(
			bool(analysis["solved"]), "Puzzle gerado deve ser resolvível por lógica humana."
		)
		assert_true(elapsed < 2000, "Geração de dificuldade %d levou %dms." % [diff, elapsed])

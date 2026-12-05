extends TestCase

const Types = preload("res://games/picross/logic/PicrossTypes.gd")
const PuzzleScript = preload("res://games/picross/logic/PicrossPuzzle.gd")
const Solver = preload("res://games/picross/logic/PicrossSolver.gd")
const Catalog = preload("res://games/picross/logic/PicrossCatalog.gd")


func test_deduce_line_overlap_and_zero_clue() -> void:
	var line: PackedInt32Array = PackedInt32Array([-1, -1, -1, -1, -1])
	var res: Dictionary = Solver.deduce_line(line, PackedInt32Array([4]))
	assert_true(bool(res["valid"]))
	assert_true(bool(res["changed"]))
	assert_eq(res["state"], PackedInt32Array([-1, 1, 1, 1, -1]))

	var zero_res: Dictionary = Solver.deduce_line(line, PackedInt32Array([0]))
	assert_true(bool(zero_res["valid"]))
	assert_eq(zero_res["state"], PackedInt32Array([0, 0, 0, 0, 0]))

	var bad_line: PackedInt32Array = PackedInt32Array([1, 0, 1, 0, 0])
	var bad_res: Dictionary = Solver.deduce_line(bad_line, PackedInt32Array([3]))
	assert_false(bool(bad_res["valid"]))


func test_all_catalog_levels_are_uniquely_solvable_by_pure_logic() -> void:
	var levels: Array = Catalog.get_all_levels()
	assert_true(levels.size() >= 24, "Catálogo deve conter fases 5x5, 10x10 e 15x15.")
	for level_raw: Variant in levels:
		var puzzle: PuzzleScript = level_raw as PuzzleScript
		assert_not_null(puzzle)
		var res: Dictionary = Solver.solve_logic(puzzle)
		assert_true(
			bool(res["valid"]) and bool(res["solved"]),
			(
				"Fase '%s' (%s) deve ser 100%% resolúvel por lógica (unknowns=%d)."
				% [puzzle.id, puzzle.title, int(res["unknowns"])]
			),
		)
		var solved_grid: PackedInt32Array = res["grid"] as PackedInt32Array
		for i: int in range(solved_grid.size()):
			assert_eq(solved_grid[i], int(puzzle.solution[i]))


func test_count_solutions_detects_ambiguous_checkerboard() -> void:
	var ambiguous: PuzzleScript = (
		PuzzleScript
		. from_ascii(
			"ambig",
			"Ambíguo",
			PackedStringArray(
				[
					"#....",
					".#...",
					"..###",
					"..###",
					"..###",
				]
			),
		)
	)
	assert_not_null(ambiguous)
	assert_eq(Solver.count_solutions(ambiguous, 2), 2)
	assert_false(Solver.is_uniquely_solvable(ambiguous, false))


func test_find_hint_returns_deduction_and_free_mode_error_fix() -> void:
	var puzzle: PuzzleScript = Catalog.find_by_id("easy_heart")
	assert_not_null(puzzle)
	var board: PackedByteArray = PackedByteArray()
	board.resize(25)
	board.fill(Types.CellState.EMPTY)

	var hint: Dictionary = Solver.find_hint(puzzle, board, Types.RuleMode.CHECKED)
	assert_true(bool(hint["found"]))
	assert_eq(str(hint["kind"]), "deduction")

	# Marca erro no modo livre (0,0 é vazio na solução do coração)
	board[0] = Types.CellState.FILLED
	var err_hint: Dictionary = Solver.find_hint(puzzle, board, Types.RuleMode.FREE)
	assert_true(bool(err_hint["found"]))
	assert_eq(str(err_hint["kind"]), "fix_error")
	assert_eq(int(err_hint["row"]), 0)
	assert_eq(int(err_hint["col"]), 0)

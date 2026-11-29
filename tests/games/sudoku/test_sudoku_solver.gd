extends TestCase

const Types = preload("res://games/sudoku/logic/SudokuTypes.gd")
const Solver = preload("res://games/sudoku/logic/SudokuSolver.gd")
const Grader = preload("res://games/sudoku/logic/SudokuGrader.gd")

# Arto Inkala "AI Escargot" (classico dificil de validar unicidade e velocidade do solver)
const HARD_PUZZLE: String = (
	"800000000003600000070090200" + "050007000000045700000100030" + "001000068008500010090000400"
)
# Puzzle resolvível apenas com singles básicos
const EASY_PUZZLE: String = (
	"530070000600195000098000060" + "800060003400803001700020006" + "060000280000419005000080079"
)
const EASY_SOLUTION: String = (
	"534678912672195348198342567" + "859761423426853791713924856" + "961537284287419635345286179"
)


func test_solver_solves_easy_and_hard_puzzles_with_uniqueness() -> void:
	var easy: PackedInt32Array = Types.board_from_string(EASY_PUZZLE)
	var solved_easy: PackedInt32Array = Solver.solve(easy)
	assert_eq(Types.board_to_string(solved_easy), EASY_SOLUTION)
	assert_true(Solver.has_unique_solution(easy))

	var t0: int = Time.get_ticks_msec()
	var hard: PackedInt32Array = Types.board_from_string(HARD_PUZZLE)
	var solved_hard: PackedInt32Array = Solver.solve(hard)
	var elapsed: int = Time.get_ticks_msec() - t0
	assert_eq(Types.count_filled(solved_hard), Types.CELLS)
	assert_true(Types.is_board_consistent(solved_hard))
	assert_true(Solver.has_unique_solution(hard), "Puzzle difícil deve ter solução única.")
	assert_true(elapsed < 2500, "Solver bitmask+MRV deve resolver rápido (%dms)." % elapsed)


func test_solver_detects_multiple_and_zero_solutions() -> void:
	var easy: PackedInt32Array = Types.board_from_string(EASY_PUZZLE)
	easy[0] = 0
	easy[1] = 0
	# Tabuleiro vazio tem muitas soluções -> count_solutions(limit=2) deve parar em 2
	assert_eq(Solver.count_solutions(Types.empty_board(), 2), 2)
	assert_false(Solver.has_unique_solution(Types.empty_board()))

	# Tabuleiro inconsistente -> 0 soluções
	var bad: PackedInt32Array = Types.empty_board()
	bad[0] = 5
	bad[1] = 5
	assert_eq(Solver.count_solutions(bad, 2), 0)
	assert_true(Solver.solve(bad).is_empty())

	# Tabuleiro consistente sem solução válida
	var unsolvable: PackedInt32Array = Types.board_from_string(
		"530070000600195000098000060800060003400803001700020006060000280000419005000080071"
	)
	assert_eq(Solver.count_solutions(unsolvable, 2), 0)


func test_grader_analyzes_easy_and_generates_explained_hint() -> void:
	var easy: PackedInt32Array = Types.board_from_string(EASY_PUZZLE)
	var analysis: Dictionary = Grader.analyze(easy)
	assert_true(bool(analysis["solved"]))
	assert_true(int(analysis["max_technique"]) <= Types.Technique.HIDDEN_SINGLE)
	assert_true(int(analysis["score"]) > 0)

	var solution: PackedInt32Array = Types.board_from_string(EASY_SOLUTION)
	var hint: Dictionary = Grader.find_hint(easy, solution)
	assert_false(hint.is_empty())
	var cell: int = int(hint["cell"])
	assert_eq(easy[cell], 0, "Dica deve apontar para célula vazia.")
	assert_eq(int(hint["digit"]), solution[cell], "Dica deve revelar o dígito da solução.")
	assert_false(str(hint["explanation"]).is_empty())

extends TestCase

const Types = preload("res://games/peg_solitaire/logic/PegSolitaireTypes.gd")
const BoardDef = preload("res://games/peg_solitaire/logic/PegSolitaireBoardDef.gd")
const Rules = preload("res://games/peg_solitaire/logic/PegSolitaireRules.gd")

const TRIANGULAR_SOLUTION: Array = [
	[10, 0],
	[12, 10],
	[24, 12],
	[6, 18],
	[22, 12],
	[20, 22],
	[23, 21],
	[18, 6],
	[21, 11],
	[15, 5],
	[0, 12],
	[12, 10],
	[10, 0],
]

const ENGLISH_SOLUTION: Array = [
	[10, 24],
	[15, 17],
	[2, 16],
	[4, 2],
	[23, 9],
	[2, 16],
	[37, 23],
	[28, 30],
	[14, 28],
	[31, 29],
	[28, 30],
	[33, 31],
	[46, 32],
	[44, 46],
	[25, 39],
	[46, 32],
	[11, 25],
	[20, 18],
	[31, 33],
	[34, 32],
	[25, 39],
	[27, 25],
	[17, 15],
	[15, 29],
	[29, 31],
	[18, 32],
	[39, 25],
	[24, 26],
	[38, 24],
	[23, 25],
	[26, 24],
]

const EUROPEAN_SOLUTION: Array = [
	[3, 17],
	[8, 10],
	[23, 9],
	[2, 16],
	[11, 9],
	[25, 11],
	[20, 18],
	[12, 10],
	[21, 23],
	[27, 25],
	[9, 11],
	[17, 19],
	[4, 18],
	[23, 9],
	[14, 16],
	[37, 23],
	[28, 30],
	[23, 37],
	[9, 23],
	[19, 17],
	[44, 30],
	[39, 37],
	[25, 39],
	[34, 32],
	[36, 38],
	[46, 44],
	[23, 37],
	[44, 30],
	[31, 45],
	[40, 38],
	[17, 31],
	[31, 33],
	[45, 31],
	[30, 32],
	[33, 31],
]


func test_board_definitions_counts_and_shapes() -> void:
	var tri: BoardDef = BoardDef.for_difficulty(CoreTypes.Difficulty.EASY)
	assert_eq(tri.shape, Types.BoardShape.TRIANGULAR)
	assert_eq(tri.cell_count(), 15)
	assert_eq(tri.initial_pegs_count(), 14)
	assert_eq(Rules.count_pegs(tri.create_initial_board()), 14)

	var eng: BoardDef = BoardDef.for_difficulty(CoreTypes.Difficulty.MEDIUM)
	assert_eq(eng.shape, Types.BoardShape.ENGLISH)
	assert_eq(eng.cell_count(), 33)
	assert_eq(eng.initial_pegs_count(), 32)
	assert_eq(Rules.count_pegs(eng.create_initial_board()), 32)

	var eur: BoardDef = BoardDef.for_difficulty(CoreTypes.Difficulty.HARD)
	assert_eq(eur.shape, Types.BoardShape.EUROPEAN)
	assert_eq(eur.cell_count(), 37)
	assert_eq(eur.initial_pegs_count(), 36)
	assert_eq(Rules.count_pegs(eur.create_initial_board()), 36)


func test_illegal_moves_rejected_and_status_evaluated() -> void:
	var def: BoardDef = BoardDef.for_difficulty(CoreTypes.Difficulty.MEDIUM)
	var board: PackedInt32Array = def.create_initial_board()

	# Salto inválido a partir de casa vazia, sem intermediário, para ocupado ou fora da máscara
	assert_true(Rules.find_move(board, def, 24, 22).is_empty())
	assert_true(Rules.find_move(board, def, 21, 23).is_empty())
	assert_true(Rules.find_move(board, def, 0, 2).is_empty())

	# Salto válido: (3,1)=22 -> (3,3)=24
	var valid_move: Dictionary = Rules.find_move(board, def, 22, 24)
	assert_false(valid_move.is_empty())
	assert_eq(int(valid_move["over"]), 23)
	var next_board: PackedInt32Array = Rules.apply_move(board, valid_move)
	assert_eq(next_board[22], Types.CellState.EMPTY)
	assert_eq(next_board[23], Types.CellState.EMPTY)
	assert_eq(next_board[24], Types.CellState.PEG)
	assert_eq(Rules.evaluate_status(next_board, def), Types.MatchStatus.PLAYING)

	# Derrota com 2 pinos isolados
	var dead_board: PackedInt32Array = _empty_valid_board(def)
	dead_board[def.index_of(0, 2)] = Types.CellState.PEG
	dead_board[def.index_of(6, 4)] = Types.CellState.PEG
	assert_eq(Rules.evaluate_status(dead_board, def), Types.MatchStatus.LOST)


func test_all_three_boards_are_solvable_to_perfect_target() -> void:
	_verify_solution(CoreTypes.Difficulty.EASY, TRIANGULAR_SOLUTION, 13)
	_verify_solution(CoreTypes.Difficulty.MEDIUM, ENGLISH_SOLUTION, 31)
	_verify_solution(CoreTypes.Difficulty.HARD, EUROPEAN_SOLUTION, 35)


func _verify_solution(difficulty: CoreTypes.Difficulty, steps: Array, expected_moves: int) -> void:
	var def: BoardDef = BoardDef.for_difficulty(difficulty)
	var board: PackedInt32Array = def.create_initial_board()
	assert_eq(steps.size(), expected_moves)

	for step_var: Variant in steps:
		var pair: Array = step_var as Array
		var from_idx: int = int(pair[0])
		var to_idx: int = int(pair[1])
		var move: Dictionary = Rules.find_move(board, def, from_idx, to_idx)
		assert_false(move.is_empty(), "Movimento inválido %d -> %d" % [from_idx, to_idx])
		board = Rules.apply_move(board, move)

	assert_eq(Rules.count_pegs(board), 1)
	assert_eq(Rules.evaluate_status(board, def), Types.MatchStatus.WON)
	assert_true(Rules.is_perfect_win(board, def))


func _empty_valid_board(def: BoardDef) -> PackedInt32Array:
	var board: PackedInt32Array = def.create_initial_board()
	for i in range(board.size()):
		if def.is_valid_cell(i):
			board[i] = Types.CellState.EMPTY
	return board

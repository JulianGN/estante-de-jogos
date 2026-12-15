extends RefCounted
## Regras puras do Resta Um (RefCounted puro, sem class_name).

const Types = preload("res://games/peg_solitaire/logic/PegSolitaireTypes.gd")

@warning_ignore("integer_division")
static func get_moves_from(
	board: PackedInt32Array, board_def: RefCounted, from_idx: int
) -> Array[Dictionary]:
	var moves: Array[Dictionary] = []
	if board_def == null or not bool(board_def.call("is_valid_cell", from_idx)):
		return moves
	if from_idx < 0 or from_idx >= board.size() or board[from_idx] != Types.CellState.PEG:
		return moves

	var from_row: int = int(board_def.call("row_of", from_idx))
	var from_col: int = int(board_def.call("col_of", from_idx))
	var dirs: Array = board_def.get("directions") as Array
	for dir_variant: Variant in dirs:
		var delta: Vector2i = dir_variant as Vector2i
		var over_row: int = from_row + delta.y / 2
		var over_col: int = from_col + delta.x / 2
		var to_row: int = from_row + delta.y
		var to_col: int = from_col + delta.x
		var over_idx: int = int(board_def.call("index_of", over_row, over_col))
		var to_idx: int = int(board_def.call("index_of", to_row, to_col))
		if over_idx < 0 or to_idx < 0:
			continue
		if not bool(board_def.call("is_valid_cell", over_idx)):
			continue
		if not bool(board_def.call("is_valid_cell", to_idx)):
			continue
		if board[over_idx] != Types.CellState.PEG:
			continue
		if board[to_idx] != Types.CellState.EMPTY:
			continue
		moves.append({"from": from_idx, "over": over_idx, "to": to_idx})
	return moves


static func get_all_valid_moves(
	board: PackedInt32Array, board_def: RefCounted
) -> Array[Dictionary]:
	var all_moves: Array[Dictionary] = []
	for idx in range(board.size()):
		if board[idx] == Types.CellState.PEG:
			all_moves.append_array(get_moves_from(board, board_def, idx))
	return all_moves


static func find_move(
	board: PackedInt32Array, board_def: RefCounted, from_idx: int, to_idx: int
) -> Dictionary:
	var candidates: Array[Dictionary] = get_moves_from(board, board_def, from_idx)
	for move in candidates:
		if int(move.get("to", -1)) == to_idx:
			return move
	return {}


static func apply_move(board: PackedInt32Array, move: Dictionary) -> PackedInt32Array:
	var next_board: PackedInt32Array = board.duplicate()
	if move.is_empty():
		return next_board
	var from_idx: int = int(move.get("from", -1))
	var over_idx: int = int(move.get("over", -1))
	var to_idx: int = int(move.get("to", -1))
	if from_idx < 0 or over_idx < 0 or to_idx < 0:
		return next_board
	if (
		from_idx >= next_board.size()
		or over_idx >= next_board.size()
		or to_idx >= next_board.size()
	):
		return next_board
	next_board[from_idx] = Types.CellState.EMPTY
	next_board[over_idx] = Types.CellState.EMPTY
	next_board[to_idx] = Types.CellState.PEG
	return next_board


static func count_pegs(board: PackedInt32Array) -> int:
	var count: int = 0
	for val in board:
		if val == Types.CellState.PEG:
			count += 1
	return count


static func get_remaining_peg_index(board: PackedInt32Array) -> int:
	var found_idx: int = -1
	for idx in range(board.size()):
		if board[idx] == Types.CellState.PEG:
			if found_idx != -1:
				return -1
			found_idx = idx
	return found_idx


static func evaluate_status(board: PackedInt32Array, board_def: RefCounted) -> int:
	if count_pegs(board) == 1:
		return Types.MatchStatus.WON
	if get_all_valid_moves(board, board_def).is_empty():
		return Types.MatchStatus.LOST
	return Types.MatchStatus.PLAYING


static func is_perfect_win(board: PackedInt32Array, board_def: RefCounted) -> bool:
	if board_def == null:
		return false
	var remaining_idx: int = get_remaining_peg_index(board)
	return remaining_idx != -1 and remaining_idx == int(board_def.get("perfect_target"))

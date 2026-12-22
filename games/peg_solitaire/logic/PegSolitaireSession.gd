extends RefCounted
## Estado e controle de sessão do Resta Um (RefCounted puro, sem class_name).

const Types = preload("res://games/peg_solitaire/logic/PegSolitaireTypes.gd")
const BoardDef = preload("res://games/peg_solitaire/logic/PegSolitaireBoardDef.gd")
const Rules = preload("res://games/peg_solitaire/logic/PegSolitaireRules.gd")

var difficulty: CoreTypes.Difficulty = CoreTypes.Difficulty.MEDIUM
var board_shape: int = Types.BoardShape.ENGLISH
var board_def: BoardDef
var board: PackedInt32Array = PackedInt32Array()
var moves_count: int = 0
var undos_used: int = 0
var elapsed_seconds: int = 0
var status: int = Types.MatchStatus.PLAYING
var result_reported: bool = false

var _undo_stack: Array[Dictionary] = []


static func create(p_difficulty: CoreTypes.Difficulty) -> RefCounted:
	var session: RefCounted = new()
	var def: BoardDef = BoardDef.for_difficulty(p_difficulty)
	session.set("difficulty", p_difficulty)
	session.set("board_shape", def.shape)
	session.set("board_def", def)
	session.set("board", def.create_initial_board())
	session.call("_recompute_status")
	return session


static func create_from_board(
	p_difficulty: CoreTypes.Difficulty, custom_board: PackedInt32Array
) -> RefCounted:
	var session: RefCounted = create(p_difficulty)
	var def: BoardDef = session.get("board_def") as BoardDef
	if custom_board.size() == def.rows * def.cols:
		session.set("board", custom_board.duplicate())
		session.call("_recompute_status")
	return session


func get_moves_from(from_idx: int) -> Array[Dictionary]:
	return Rules.get_moves_from(board, board_def, from_idx)


func get_all_valid_moves() -> Array[Dictionary]:
	return Rules.get_all_valid_moves(board, board_def)


func try_move(from_idx: int, to_idx: int) -> Dictionary:
	var noop: Dictionary = {
		"moved": false,
		"from": -1,
		"over": -1,
		"to": -1,
		"pegs_remaining": get_pegs_remaining(),
		"status": status,
		"perfect_win": is_perfect_win(),
	}
	if is_game_over():
		return noop

	var move: Dictionary = Rules.find_move(board, board_def, from_idx, to_idx)
	if move.is_empty():
		return noop

	_undo_stack.append(move.duplicate())
	board = Rules.apply_move(board, move)
	moves_count += 1
	_recompute_status()

	return {
		"moved": true,
		"from": int(move["from"]),
		"over": int(move["over"]),
		"to": int(move["to"]),
		"pegs_remaining": get_pegs_remaining(),
		"status": status,
		"perfect_win": is_perfect_win(),
	}


func find_coach_hint() -> Dictionary:
	var moves: Array[Dictionary] = get_all_valid_moves()
	if moves.is_empty():
		return {}
	var best_move: Dictionary = moves[0]
	var best_score: float = -1e9
	for m in moves:
		var from_i: int = int(m["from"])
		var over_i: int = int(m["over"])
		var to_i: int = int(m["to"])
		var sim: PackedInt32Array = board.duplicate()
		sim[from_i] = Types.CellState.EMPTY
		sim[over_i] = Types.CellState.EMPTY
		sim[to_i] = Types.CellState.PEG
		var next_moves: int = Rules.get_all_valid_moves(sim, board_def).size()
		var dist_center: float = board_def.normalized_pos(to_i).distance_to(Vector2(0.5, 0.5))
		var score: float = float(next_moves) * 3.0 - dist_center * 4.0
		if score > best_score:
			best_score = score
			best_move = m
	return {
		"from": int(best_move["from"]),
		"to": int(best_move["to"]),
		"message": "Salte com o pino destacado para a casa livre (mantém mais opções).",
	}


func can_undo() -> bool:
	return not is_game_over() and not _undo_stack.is_empty()


func undo() -> Dictionary:
	if not can_undo():
		return {"undone": false}
	var move: Dictionary = _undo_stack.pop_back() as Dictionary
	var from_idx: int = int(move.get("from", -1))
	var over_idx: int = int(move.get("over", -1))
	var to_idx: int = int(move.get("to", -1))
	if from_idx >= 0 and over_idx >= 0 and to_idx >= 0 and to_idx < board.size():
		board[from_idx] = Types.CellState.PEG
		board[over_idx] = Types.CellState.PEG
		board[to_idx] = Types.CellState.EMPTY
	moves_count = maxi(0, moves_count - 1)
	undos_used += 1
	_recompute_status()
	return {
		"undone": true,
		"from": from_idx,
		"over": over_idx,
		"to": to_idx,
		"pegs_remaining": get_pegs_remaining(),
		"status": status,
	}


func get_pegs_remaining() -> int:
	return Rules.count_pegs(board)


func get_initial_pegs_count() -> int:
	return board_def.initial_pegs_count() if board_def != null else 0


func has_progress() -> bool:
	return moves_count > 0


func is_won() -> bool:
	return status == Types.MatchStatus.WON


func is_lost() -> bool:
	return status == Types.MatchStatus.LOST


func is_game_over() -> bool:
	return status != Types.MatchStatus.PLAYING


func is_perfect_win() -> bool:
	return is_won() and Rules.is_perfect_win(board, board_def)


func to_dict() -> Dictionary:
	var board_arr: Array[int] = []
	for val in board:
		board_arr.append(val)
	var undo_arr: Array[Dictionary] = []
	for item in _undo_stack:
		(
			undo_arr
			. append(
				{
					"from": int(item.get("from", -1)),
					"over": int(item.get("over", -1)),
					"to": int(item.get("to", -1)),
				}
			)
		)
	return {
		"version": Types.SAVE_VERSION,
		"difficulty": CoreTypes.difficulty_to_key(difficulty),
		"shape": Types.shape_to_key(board_shape),
		"board": board_arr,
		"undo_stack": undo_arr,
		"moves_count": moves_count,
		"undos_used": undos_used,
		"elapsed_seconds": elapsed_seconds,
		"result_reported": result_reported,
	}


static func from_dict(raw: Dictionary) -> RefCounted:
	if int(raw.get("version", 0)) != Types.SAVE_VERSION:
		return null

	var diff: CoreTypes.Difficulty = CoreTypes.difficulty_from_key(
		str(raw.get("difficulty", "medium"))
	)
	var expected_shape: int = Types.board_shape_for(diff)
	var parsed_shape: int = Types.shape_from_key(
		str(raw.get("shape", Types.shape_to_key(expected_shape)))
	)
	if parsed_shape != expected_shape:
		return null

	var def: BoardDef = BoardDef.for_shape(parsed_shape)
	var parsed_board: PackedInt32Array = _parse_board(raw.get("board", []), def)
	if parsed_board.is_empty():
		return null

	var parsed_undo: Array[Dictionary] = _parse_undo_stack(raw.get("undo_stack", []), def)
	if parsed_undo.is_empty() and int(raw.get("moves_count", 0)) > 0:
		var raw_undo_var: Variant = raw.get("undo_stack", [])
		if not raw_undo_var is Array or not (raw_undo_var as Array).is_empty():
			return null

	var session: RefCounted = create_from_board(diff, parsed_board)
	session.set("moves_count", maxi(0, int(raw.get("moves_count", 0))))
	session.set("undos_used", maxi(0, int(raw.get("undos_used", 0))))
	session.set("elapsed_seconds", maxi(0, int(raw.get("elapsed_seconds", 0))))
	session.set("result_reported", bool(raw.get("result_reported", false)))
	session.set("_undo_stack", parsed_undo)
	session.call("_recompute_status")
	return session


static func _parse_board(raw_board: Variant, def: BoardDef) -> PackedInt32Array:
	if not raw_board is Array:
		return PackedInt32Array()
	var arr: Array = raw_board as Array
	var total: int = def.rows * def.cols
	if arr.size() != total:
		return PackedInt32Array()
	var parsed: PackedInt32Array = PackedInt32Array()
	var err: Error = parsed.resize(total)
	if err != OK:
		return PackedInt32Array()
	for i in range(total):
		var val: int = int(arr[i])
		if def.is_valid_cell(i):
			if val != Types.CellState.EMPTY and val != Types.CellState.PEG:
				return PackedInt32Array()
		else:
			if val != Types.CellState.INVALID:
				return PackedInt32Array()
		parsed[i] = val
	return parsed


static func _parse_undo_stack(raw_undo: Variant, def: BoardDef) -> Array[Dictionary]:
	var parsed: Array[Dictionary] = []
	if not raw_undo is Array:
		return parsed
	for item_var: Variant in raw_undo as Array:
		if not item_var is Dictionary:
			return []
		var item: Dictionary = item_var as Dictionary
		var from_idx: int = int(item.get("from", -1))
		var over_idx: int = int(item.get("over", -1))
		var to_idx: int = int(item.get("to", -1))
		if (
			not def.is_valid_cell(from_idx)
			or not def.is_valid_cell(over_idx)
			or not def.is_valid_cell(to_idx)
		):
			return []
		parsed.append({"from": from_idx, "over": over_idx, "to": to_idx})
	return parsed


func _recompute_status() -> void:
	status = Rules.evaluate_status(board, board_def)

extends RefCounted
## Sessão pura de partida de Picross (jogadas, arrastes em lote, erros, auto-X, desfazer, save).

const Types = preload("res://games/picross/logic/PicrossTypes.gd")
const PuzzleScript = preload("res://games/picross/logic/PicrossPuzzle.gd")
const Solver = preload("res://games/picross/logic/PicrossSolver.gd")
const SessionScript = preload("res://games/picross/logic/PicrossSession.gd")

var puzzle: PuzzleScript
var difficulty: CoreTypes.Difficulty = CoreTypes.Difficulty.MEDIUM
var rule_mode: Types.RuleMode = Types.RuleMode.CHECKED
var auto_cross_enabled: bool = true
var board: PackedByteArray = PackedByteArray()
var mistakes: int = 0
var max_mistakes: int = Types.DEFAULT_MAX_MISTAKES
var hints_used: int = 0
var title_revealed: bool = false
var elapsed_seconds: int = 0
var seed_value: int = 0
var status: Types.MatchStatus = Types.MatchStatus.PLAYING

var _undo_stack: Array = []
var _stroke_active: bool = false
var _pending_stroke: Array = []
var _pending_seen: Dictionary = {}


static func create(
	target_puzzle: PuzzleScript,
	match_difficulty: CoreTypes.Difficulty,
	match_rule_mode: Types.RuleMode = Types.RuleMode.CHECKED,
	auto_cross: bool = true,
	match_seed: int = 0,
) -> SessionScript:
	if target_puzzle == null:
		return null
	var session: SessionScript = SessionScript.new()
	session.puzzle = target_puzzle
	session.difficulty = match_difficulty
	session.rule_mode = match_rule_mode
	session.auto_cross_enabled = auto_cross
	session.seed_value = match_seed
	session.max_mistakes = (
		Types.DEFAULT_MAX_MISTAKES if match_rule_mode == Types.RuleMode.CHECKED else 0
	)
	session.title_revealed = (
		target_puzzle.source != Types.PuzzleSource.CATALOG
		or match_difficulty == CoreTypes.Difficulty.EASY
	)
	session.board.resize(target_puzzle.width * target_puzzle.height)
	session.board.fill(Types.CellState.EMPTY)
	return session


static func from_dict(raw: Dictionary) -> SessionScript:
	var puzzle_raw: Variant = raw.get("puzzle", {})
	if not puzzle_raw is Dictionary:
		return null
	var loaded_puzzle: PuzzleScript = PuzzleScript.from_dict(puzzle_raw as Dictionary)
	if loaded_puzzle == null:
		return null

	var diff: CoreTypes.Difficulty = CoreTypes.difficulty_from_key(
		str(raw.get("difficulty", CoreTypes.difficulty_to_key(loaded_puzzle.difficulty)))
	)
	var r_mode: Types.RuleMode = Types.rule_mode_from_key(str(raw.get("rule_mode", "checked")))
	var auto_cross: bool = bool(raw.get("auto_cross_enabled", true))
	var s_val: int = int(raw.get("seed_value", 0))
	var session: SessionScript = create(loaded_puzzle, diff, r_mode, auto_cross, s_val)
	if session == null:
		return null

	var raw_board: Variant = raw.get("board", [])
	if not raw_board is Array:
		return null
	var arr: Array = raw_board as Array
	if arr.size() != loaded_puzzle.width * loaded_puzzle.height:
		return null
	for i: int in range(arr.size()):
		var st: int = int(arr[i])
		if st < Types.CellState.EMPTY or st > Types.CellState.CROSSED:
			return null
		session.board[i] = st

	session.mistakes = maxi(0, int(raw.get("mistakes", 0)))
	session.max_mistakes = maxi(0, int(raw.get("max_mistakes", session.max_mistakes)))
	session.hints_used = maxi(0, int(raw.get("hints_used", 0)))
	session.title_revealed = bool(raw.get("title_revealed", session.title_revealed))
	session.elapsed_seconds = maxi(0, int(raw.get("elapsed_seconds", 0)))
	session._recompute_status()
	return session


func is_game_over() -> bool:
	return status != Types.MatchStatus.PLAYING


func has_progress() -> bool:
	if mistakes > 0 or hints_used > 0:
		return true
	for cell_val: int in board:
		if cell_val != Types.CellState.EMPTY:
			return true
	return false


func can_undo() -> bool:
	return not _undo_stack.is_empty() and not is_game_over()


func can_reveal_title_hint() -> bool:
	return (
		puzzle != null
		and puzzle.source == Types.PuzzleSource.CATALOG
		and not title_revealed
		and not is_game_over()
	)


func reveal_title_hint() -> bool:
	if not can_reveal_title_hint():
		return false
	title_revealed = true
	hints_used += 1
	return true


func get_cell_state(row: int, col: int) -> int:
	if puzzle == null or row < 0 or row >= puzzle.height or col < 0 or col >= puzzle.width:
		return Types.CellState.EMPTY
	return int(board[row * puzzle.width + col])


func get_filled_correct_count() -> int:
	if puzzle == null:
		return 0
	var count: int = 0
	for i: int in range(board.size()):
		if board[i] == Types.CellState.FILLED and puzzle.solution[i] == 1:
			count += 1
	return count


func get_progress_ratio() -> float:
	if puzzle == null or puzzle.filled_total <= 0:
		return 0.0
	return clampf(float(get_filled_correct_count()) / float(puzzle.filled_total), 0.0, 1.0)


func begin_stroke() -> void:
	_stroke_active = true
	_pending_stroke.clear()
	_pending_seen.clear()


func commit_stroke() -> bool:
	_stroke_active = false
	if _pending_stroke.is_empty():
		_pending_seen.clear()
		return false
	_push_undo_batch(_pending_stroke.duplicate())
	_pending_stroke.clear()
	_pending_seen.clear()
	return true


func apply_cell(
	row: int,
	col: int,
	tool: Types.ToolMode,
	locked_target_state: int = -1,
) -> Dictionary:
	var result: Dictionary = _empty_apply_result()
	if puzzle == null or is_game_over():
		return result
	if row < 0 or row >= puzzle.height or col < 0 or col >= puzzle.width:
		return result

	var idx: int = row * puzzle.width + col
	var current: int = board[idx]
	var outcome: Dictionary = _resolve_cell_transition(
		idx,
		row,
		col,
		current,
		tool,
		locked_target_state,
	)
	if not bool(outcome["changed"]):
		return result

	var next_state: int = int(outcome["next_state"])
	result["changed"] = true
	result["mistake"] = bool(outcome["mistake"])
	result["target_state"] = int(outcome["target_state"])

	var batch: Array = []
	_record_change(idx, current, next_state, batch)

	var completed_rows: PackedInt32Array = PackedInt32Array()
	var completed_cols: PackedInt32Array = PackedInt32Array()
	if next_state == Types.CellState.FILLED:
		if puzzle.row_matches_clues(board, row):
			completed_rows.append(row)
			if auto_cross_enabled:
				_auto_cross_row(row, batch)
		if puzzle.col_matches_clues(board, col):
			completed_cols.append(col)
			if auto_cross_enabled:
				_auto_cross_col(col, batch)

	result["completed_rows"] = completed_rows
	result["completed_cols"] = completed_cols

	var prev_status: Types.MatchStatus = status
	_recompute_status()
	if status == Types.MatchStatus.WON:
		_cross_remaining_empty_cells(batch)

	if not bool(outcome["mistake"]):
		if _stroke_active:
			for entry: Variant in batch:
				var vec: Vector2i = entry as Vector2i
				if not _pending_seen.has(vec.x):
					_pending_seen[vec.x] = vec.y
					_pending_stroke.append(vec)
		else:
			_push_undo_batch(batch)
	elif _stroke_active:
		commit_stroke()

	result["status_changed"] = status != prev_status
	return result


func undo() -> bool:
	if not can_undo():
		return false
	var batch: Array = _undo_stack.pop_back() as Array
	for i: int in range(batch.size() - 1, -1, -1):
		var vec: Vector2i = batch[i] as Vector2i
		board[vec.x] = vec.y
	return true


func find_coach_hint() -> Dictionary:
	if is_game_over():
		return {"found": false}
	return Solver.find_hint(puzzle, board, rule_mode)


func apply_hint() -> Dictionary:
	if puzzle == null or is_game_over():
		return {"found": false}

	var hint: Dictionary = Solver.find_hint(puzzle, board, rule_mode)
	if not bool(hint.get("found", false)):
		return hint

	var r: int = int(hint["row"])
	var c: int = int(hint["col"])
	var expected: int = int(hint["expected_state"])
	var idx: int = r * puzzle.width + c
	var prev_state: int = board[idx]
	var batch: Array = []
	_record_change(idx, prev_state, expected, batch)
	hints_used += 1

	var completed_rows: PackedInt32Array = PackedInt32Array()
	var completed_cols: PackedInt32Array = PackedInt32Array()
	if expected == Types.CellState.FILLED:
		if puzzle.row_matches_clues(board, r):
			completed_rows.append(r)
			if auto_cross_enabled:
				_auto_cross_row(r, batch)
		if puzzle.col_matches_clues(board, c):
			completed_cols.append(c)
			if auto_cross_enabled:
				_auto_cross_col(c, batch)

	var prev_status: Types.MatchStatus = status
	_recompute_status()
	if status == Types.MatchStatus.WON:
		_cross_remaining_empty_cells(batch)
	_push_undo_batch(batch)

	hint["completed_rows"] = completed_rows
	hint["completed_cols"] = completed_cols
	hint["status_changed"] = status != prev_status
	return hint


func to_dict() -> Dictionary:
	var board_arr: Array[int] = []
	board_arr.resize(board.size())
	for i: int in range(board.size()):
		board_arr[i] = int(board[i])
	return {
		"schema_version": Types.SCHEMA_VERSION,
		"difficulty": CoreTypes.difficulty_to_key(difficulty),
		"rule_mode": Types.rule_mode_to_key(rule_mode),
		"auto_cross_enabled": auto_cross_enabled,
		"mistakes": mistakes,
		"max_mistakes": max_mistakes,
		"hints_used": hints_used,
		"title_revealed": title_revealed,
		"elapsed_seconds": elapsed_seconds,
		"seed_value": seed_value,
		"puzzle": puzzle.to_dict() if puzzle != null else {},
		"board": board_arr,
	}


func _empty_apply_result() -> Dictionary:
	return {
		"changed": false,
		"mistake": false,
		"target_state": -1,
		"completed_rows": PackedInt32Array(),
		"completed_cols": PackedInt32Array(),
		"status_changed": false,
	}


func _resolve_cell_transition(
	_idx: int,
	row: int,
	col: int,
	current: int,
	tool: Types.ToolMode,
	locked_target_state: int,
) -> Dictionary:
	if rule_mode == Types.RuleMode.CHECKED:
		return _resolve_checked_transition(row, col, current, tool, locked_target_state)
	return _resolve_free_transition(current, tool, locked_target_state)


func _resolve_checked_transition(
	row: int,
	col: int,
	current: int,
	tool: Types.ToolMode,
	locked_target_state: int,
) -> Dictionary:
	if tool == Types.ToolMode.FILL:
		if current != Types.CellState.EMPTY:
			return {"changed": false}
		if puzzle.get_cell(row, col) == 1:
			return {
				"changed": true,
				"next_state": Types.CellState.FILLED,
				"mistake": false,
				"target_state": Types.CellState.FILLED,
			}
		mistakes += 1
		return {
			"changed": true,
			"next_state": Types.CellState.CROSSED,
			"mistake": true,
			"target_state": Types.CellState.CROSSED,
		}

	if current == Types.CellState.FILLED:
		return {"changed": false}
	var desired: int = locked_target_state
	if desired == -1:
		desired = (
			Types.CellState.EMPTY if current == Types.CellState.CROSSED else Types.CellState.CROSSED
		)
	if desired == current:
		return {"changed": false}
	return {
		"changed": true,
		"next_state": desired,
		"mistake": false,
		"target_state": desired,
	}


func _resolve_free_transition(
	current: int,
	tool: Types.ToolMode,
	locked_target_state: int,
) -> Dictionary:
	var active_state: int = (
		Types.CellState.FILLED if tool == Types.ToolMode.FILL else Types.CellState.CROSSED
	)
	var desired: int = locked_target_state
	if desired == -1:
		desired = Types.CellState.EMPTY if current == active_state else active_state
	if desired == current:
		return {"changed": false}
	return {
		"changed": true,
		"next_state": desired,
		"mistake": false,
		"target_state": desired,
	}


func _record_change(idx: int, prev_state: int, next_state: int, batch: Array) -> void:
	if prev_state == next_state:
		return
	board[idx] = next_state
	batch.append(Vector2i(idx, prev_state))


func _auto_cross_row(row: int, batch: Array) -> void:
	var offset: int = row * puzzle.width
	for c: int in range(puzzle.width):
		var idx: int = offset + c
		if board[idx] == Types.CellState.EMPTY:
			_record_change(idx, Types.CellState.EMPTY, Types.CellState.CROSSED, batch)


func _auto_cross_col(col: int, batch: Array) -> void:
	for r: int in range(puzzle.height):
		var idx: int = r * puzzle.width + col
		if board[idx] == Types.CellState.EMPTY:
			_record_change(idx, Types.CellState.EMPTY, Types.CellState.CROSSED, batch)


func _cross_remaining_empty_cells(batch: Array) -> void:
	for i: int in range(board.size()):
		if board[i] == Types.CellState.EMPTY:
			_record_change(i, Types.CellState.EMPTY, Types.CellState.CROSSED, batch)


func _push_undo_batch(batch: Array) -> void:
	if batch.is_empty():
		return
	_undo_stack.append(batch)
	while _undo_stack.size() > Types.MAX_UNDO_HISTORY:
		_undo_stack.pop_front()


func _recompute_status() -> void:
	if rule_mode == Types.RuleMode.CHECKED and max_mistakes > 0 and mistakes >= max_mistakes:
		status = Types.MatchStatus.LOST
		return
	if puzzle != null and puzzle.matches_all_clues(board):
		status = Types.MatchStatus.WON
		return
	status = Types.MatchStatus.PLAYING

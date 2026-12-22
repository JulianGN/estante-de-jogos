extends RefCounted
## Estado e controle da partida de 2048 (RefCounted puro, sem class_name).

const Types = preload("res://games/2048/logic/Game2048Types.gd")
const Rules = preload("res://games/2048/logic/Game2048Rules.gd")

const SAVE_VERSION: int = 1

var difficulty: CoreTypes.Difficulty = CoreTypes.Difficulty.MEDIUM
var board_size: int = Types.CLASSIC_SIZE
var target_tile: int = Types.TARGET_TILE
var max_undos: int = Types.MEDIUM_MAX_UNDOS
var undos_used: int = 0
var four_chance: float = Types.CLASSIC_FOUR_CHANCE
var seed_value: int = 0
var board: PackedInt32Array = PackedInt32Array()
var score: int = 0
var moves_count: int = 0
var elapsed_seconds: int = 0
var won: bool = false
var endless_mode: bool = false
var win_reported: bool = false
var loss_reported: bool = false

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _undo_stack: Array[Dictionary] = []


static func create(p_difficulty: CoreTypes.Difficulty, p_seed: int = 0) -> RefCounted:
	var session: RefCounted = new()
	var used_seed: int = p_seed
	if used_seed == 0:
		var temp_rng: RandomNumberGenerator = RandomNumberGenerator.new()
		temp_rng.randomize()
		used_seed = int(temp_rng.randi())
		if used_seed == 0:
			used_seed = 1

	var size: int = Types.board_size_for(p_difficulty)
	session.set("difficulty", p_difficulty)
	session.set("board_size", size)
	session.set("target_tile", Types.target_tile_for(p_difficulty))
	session.set("max_undos", Types.max_undos_for(p_difficulty))
	session.set("four_chance", Types.four_chance_for(p_difficulty))
	session.set("seed_value", used_seed)
	session.set("board", Types.empty_board(size))
	session.call("_setup_rng", used_seed)
	session.call("_spawn_tile")
	session.call("_spawn_tile")
	return session


static func create_from_board(
	p_difficulty: CoreTypes.Difficulty, custom_board: PackedInt32Array, p_seed: int = 1
) -> RefCounted:
	var session: RefCounted = new()
	var size: int = Types.board_size_for(p_difficulty)
	var valid_board: PackedInt32Array = (
		custom_board.duplicate() if custom_board.size() == size * size else Types.empty_board(size)
	)
	var used_seed: int = p_seed if p_seed != 0 else 1
	session.set("difficulty", p_difficulty)
	session.set("board_size", size)
	session.set("target_tile", Types.target_tile_for(p_difficulty))
	session.set("max_undos", Types.max_undos_for(p_difficulty))
	session.set("four_chance", Types.four_chance_for(p_difficulty))
	session.set("seed_value", used_seed)
	session.set("board", valid_board)
	session.call("_setup_rng", used_seed)
	return session


func find_coach_hint() -> Dictionary:
	if is_game_over() or is_awaiting_endless_choice():
		return {}
	var names: Dictionary = {
		Types.Direction.UP: "cima",
		Types.Direction.DOWN: "baixo",
		Types.Direction.LEFT: "esquerda",
		Types.Direction.RIGHT: "direita",
	}
	var best_dir: int = -1
	var best_score: float = -1e9
	var best_gain: int = 0
	for dir: int in [
		Types.Direction.LEFT,
		Types.Direction.DOWN,
		Types.Direction.RIGHT,
		Types.Direction.UP,
	]:
		var res: Dictionary = Rules.apply_move(board, board_size, dir)
		if not bool(res.get("moved", false)):
			continue
		var next_b: PackedInt32Array = res["board"] as PackedInt32Array
		var empties: int = 0
		var max_val: int = 0
		var max_idx: int = 0
		for i in range(next_b.size()):
			if next_b[i] == 0:
				empties += 1
			elif next_b[i] > max_val:
				max_val = next_b[i]
				max_idx = i
		var corner_bonus: float = (
			80.0
			if max_idx in [0, board_size - 1, next_b.size() - board_size, next_b.size() - 1]
			else 0.0
		)
		var gained: int = int(res.get("score_gained", 0))
		var score: float = float(gained) * 1.4 + float(empties) * 28.0 + corner_bonus
		if dir == Types.Direction.LEFT or dir == Types.Direction.DOWN:
			score += 6.0
		if score > best_score:
			best_score = score
			best_dir = dir
			best_gain = gained
	if best_dir == -1:
		return {}
	var suffix: String = " (+%d pts)" % best_gain if best_gain > 0 else " (organizar blocos)"
	return {
		"direction": best_dir,
		"message": "Deslize para %s%s." % [str(names[best_dir]), suffix],
	}


func move(direction: int) -> Dictionary:
	var noop: Dictionary = {
		"moved": false,
		"score_gained": 0,
		"movements": [],
		"merges": [],
		"spawned_index": -1,
		"spawned_value": 0,
		"just_won": false,
		"game_over": is_game_over(),
		"max_tile": get_max_tile(),
	}
	if is_game_over() or is_awaiting_endless_choice():
		return noop

	var res: Dictionary = Rules.apply_move(board, board_size, direction)
	if not bool(res.get("moved", false)):
		return noop

	if max_undos != 0:
		_push_undo()

	board = res["board"] as PackedInt32Array
	var gained: int = int(res.get("score_gained", 0))
	score += gained
	moves_count += 1

	var spawned: Dictionary = _spawn_tile()
	var max_tile: int = Rules.get_max_tile(board)
	var just_won: bool = (not won) and (max_tile >= target_tile)
	if just_won:
		won = true

	return {
		"moved": true,
		"score_gained": gained,
		"movements": res.get("movements", []),
		"merges": res.get("merges", []),
		"spawned_index": int(spawned.get("index", -1)),
		"spawned_value": int(spawned.get("value", 0)),
		"just_won": just_won,
		"game_over": is_game_over(),
		"max_tile": max_tile,
	}


func is_awaiting_endless_choice() -> bool:
	return won and not endless_mode


func enable_endless_mode() -> void:
	if won:
		endless_mode = true


func is_game_over() -> bool:
	return not Rules.has_valid_moves(board, board_size)


func has_progress() -> bool:
	return moves_count > 0


func get_max_tile() -> int:
	return Rules.get_max_tile(board)


func get_remaining_undos() -> int:
	if max_undos < 0:
		return -1
	return maxi(0, max_undos - undos_used)


func can_undo() -> bool:
	if is_game_over() or is_awaiting_endless_choice() or _undo_stack.is_empty():
		return false
	if max_undos == 0:
		return false
	if max_undos > 0 and undos_used >= max_undos:
		return false
	return true


func undo() -> bool:
	if not can_undo():
		return false
	var snap: Dictionary = _undo_stack.pop_back() as Dictionary
	board = (snap["board"] as PackedInt32Array).duplicate()
	score = int(snap["score"])
	moves_count = int(snap["moves_count"])
	won = bool(snap["won"])
	endless_mode = bool(snap["endless_mode"])
	if max_undos > 0:
		undos_used += 1
	return true


func to_dict() -> Dictionary:
	var board_arr: Array[int] = []
	for val in board:
		board_arr.append(val)
	return {
		"version": SAVE_VERSION,
		"difficulty": CoreTypes.difficulty_to_key(difficulty),
		"board_size": board_size,
		"target_tile": target_tile,
		"max_undos": max_undos,
		"undos_used": undos_used,
		"four_chance": four_chance,
		"seed": seed_value,
		"rng_state": str(_rng.state),
		"board": board_arr,
		"score": score,
		"moves_count": moves_count,
		"elapsed_seconds": elapsed_seconds,
		"won": won,
		"endless_mode": endless_mode,
		"win_reported": win_reported,
		"loss_reported": loss_reported,
	}


static func from_dict(raw: Dictionary) -> RefCounted:
	var parsed: PackedInt32Array = _validate_and_parse_board(raw)
	if parsed.is_empty():
		return null

	var diff: CoreTypes.Difficulty = CoreTypes.difficulty_from_key(
		str(raw.get("difficulty", "medium"))
	)
	var size: int = int(raw.get("board_size", Types.board_size_for(diff)))
	var seed_val: int = int(raw.get("seed", 1))
	if seed_val == 0:
		seed_val = 1

	var session: RefCounted = new()
	session.set("difficulty", diff)
	session.set("board_size", size)
	session.set("target_tile", maxi(8, int(raw.get("target_tile", Types.target_tile_for(diff)))))
	session.set("max_undos", int(raw.get("max_undos", Types.max_undos_for(diff))))
	session.set("undos_used", maxi(0, int(raw.get("undos_used", 0))))
	session.set("four_chance", clampf(float(raw.get("four_chance", 0.10)), 0.0, 1.0))
	session.set("seed_value", seed_val)
	session.set("board", parsed)
	session.set("score", maxi(0, int(raw.get("score", 0))))
	session.set("moves_count", maxi(0, int(raw.get("moves_count", 0))))
	session.set("elapsed_seconds", maxi(0, int(raw.get("elapsed_seconds", 0))))
	session.set("won", bool(raw.get("won", false)))
	session.set("endless_mode", bool(raw.get("endless_mode", false)))
	session.set("win_reported", bool(raw.get("win_reported", false)))
	session.set("loss_reported", bool(raw.get("loss_reported", false)))
	session.call("_restore_rng", seed_val, str(raw.get("rng_state", "")))
	return session


static func _validate_and_parse_board(raw: Dictionary) -> PackedInt32Array:
	if int(raw.get("version", 0)) != SAVE_VERSION:
		return PackedInt32Array()
	var size: int = int(raw.get("board_size", 0))
	if size != Types.CLASSIC_SIZE and size != Types.EASY_SIZE:
		return PackedInt32Array()
	var raw_board: Variant = raw.get("board", [])
	if not raw_board is Array:
		return PackedInt32Array()
	var arr: Array = raw_board as Array
	if arr.size() != size * size:
		return PackedInt32Array()

	var parsed: PackedInt32Array = PackedInt32Array()
	var err: Error = parsed.resize(arr.size())
	if err != OK:
		return PackedInt32Array()
	for i in range(arr.size()):
		var val: int = int(arr[i])
		if not Types.is_valid_tile_value(val):
			return PackedInt32Array()
		parsed[i] = val
	return parsed


func _setup_rng(p_seed: int) -> void:
	_rng = RandomNumberGenerator.new()
	_rng.seed = p_seed


func _restore_rng(p_seed: int, state_str: String) -> void:
	_setup_rng(p_seed)
	if not state_str.is_empty() and state_str.is_valid_int():
		_rng.state = state_str.to_int()


func _spawn_tile() -> Dictionary:
	var empties: PackedInt32Array = Rules.get_empty_cells(board)
	if empties.is_empty():
		return {"index": -1, "value": 0}
	var pick: int = _rng.randi_range(0, empties.size() - 1)
	var cell_index: int = empties[pick]
	var value: int = 4 if _rng.randf() < four_chance else 2
	board[cell_index] = value
	return {"index": cell_index, "value": value}


func _push_undo() -> void:
	(
		_undo_stack
		. append(
			{
				"board": board.duplicate(),
				"score": score,
				"moves_count": moves_count,
				"won": won,
				"endless_mode": endless_mode,
			}
		)
	)
	if _undo_stack.size() > Types.UNDO_HISTORY_LIMIT:
		_undo_stack.remove_at(0)

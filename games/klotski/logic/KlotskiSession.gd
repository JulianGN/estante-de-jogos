extends RefCounted
## Sessão pura de partida do Klotski com histórico de undo, dicas e serialização.

const SESSION_SCRIPT_PATH: String = "res://games/klotski/logic/KlotskiSession.gd"
const Types = preload("res://games/klotski/logic/KlotskiTypes.gd")
const State = preload("res://games/klotski/logic/KlotskiState.gd")
const Levels = preload("res://games/klotski/logic/KlotskiLevels.gd")
const Solver = preload("res://games/klotski/logic/KlotskiSolver.gd")

var level_id: String = ""
var level_title: String = ""
var difficulty: int = Types.DIFFICULTY_EASY
var par_moves: int = 0
var state: RefCounted
var initial_state: RefCounted
var undo_stack: Array = []
var moves_count: int = 0
var undos_used: int = 0
var hints_used: int = 0
var elapsed_seconds: int = 0
var result_reported: bool = false


static func create_for_level(p_level_id: String) -> RefCounted:
	var lvl: Dictionary = Levels.find_level(p_level_id)
	if lvl.is_empty():
		return null
	var script: GDScript = load(SESSION_SCRIPT_PATH) as GDScript
	var session: RefCounted = script.new()
	session.level_id = str(lvl["id"])
	session.level_title = str(lvl["title"])
	session.difficulty = int(lvl["difficulty"])
	session.par_moves = int(lvl["par"])
	session.initial_state = Levels.build_state(lvl)
	session.state = session.initial_state.clone()
	return session


static func create_for_difficulty(p_difficulty: int) -> RefCounted:
	var first_id: String = Levels.get_first_level_id(p_difficulty)
	return create_for_level(first_id)


func restart() -> void:
	if initial_state == null:
		return
	state = initial_state.clone()
	undo_stack.clear()
	moves_count = 0
	undos_used = 0
	hints_used = 0
	elapsed_seconds = 0
	result_reported = false


func is_won() -> bool:
	return state != null and state.is_won()


func is_game_over() -> bool:
	return is_won()


func is_perfect_par() -> bool:
	return is_won() and par_moves > 0 and moves_count <= par_moves


func can_undo() -> bool:
	return not undo_stack.is_empty() and not is_won()


func apply_move(move: RefCounted) -> bool:
	if state == null or is_won():
		return false
	var next_state: RefCounted = state.apply_move(move)
	if next_state == null:
		return false
	undo_stack.append(state.to_dict())
	state = next_state
	moves_count += 1
	return true


func undo() -> bool:
	if not can_undo():
		return false
	var prev_dict: Dictionary = undo_stack.pop_back() as Dictionary
	var restored: RefCounted = State.from_dict(prev_dict)
	if restored == null:
		return false
	state = restored
	moves_count = maxi(0, moves_count - 1)
	undos_used += 1
	return true


func compute_hint(consume_counter: bool = true) -> Dictionary:
	if state == null or is_won():
		return {"found": false, "move": null, "remaining_moves": 0, "explanation": ""}
	var hint: Dictionary = Solver.find_hint(state)
	if bool(hint.get("found", false)) and consume_counter:
		hints_used += 1
	return hint


func add_elapsed_second() -> void:
	if not is_won():
		elapsed_seconds += 1


func to_dict() -> Dictionary:
	return {
		"level_id": level_id,
		"level_title": level_title,
		"difficulty": difficulty,
		"par_moves": par_moves,
		"state": state.to_dict() if state != null else {},
		"initial_state": initial_state.to_dict() if initial_state != null else {},
		"undo_stack": undo_stack.duplicate(true),
		"moves_count": moves_count,
		"undos_used": undos_used,
		"hints_used": hints_used,
		"elapsed_seconds": elapsed_seconds,
		"result_reported": result_reported,
	}


static func from_dict(data: Dictionary) -> RefCounted:
	var lid: String = str(data.get("level_id", "")).strip_edges()
	var lvl: Dictionary = Levels.find_level(lid)
	if lvl.is_empty():
		return null
	var raw_state: Variant = data.get("state", null)
	if not (raw_state is Dictionary):
		return null
	var restored_state: RefCounted = State.from_dict(raw_state as Dictionary)
	if restored_state == null:
		return null

	var script: GDScript = load(SESSION_SCRIPT_PATH) as GDScript
	var session: RefCounted = script.new()
	session.level_id = str(lvl["id"])
	session.level_title = str(lvl["title"])
	session.difficulty = int(lvl["difficulty"])
	session.par_moves = int(lvl["par"])
	session.state = restored_state
	session.initial_state = Levels.build_state(lvl)
	var raw_undo: Variant = data.get("undo_stack", [])
	if raw_undo is Array:
		for item: Variant in raw_undo as Array:
			if item is Dictionary:
				session.undo_stack.append((item as Dictionary).duplicate(true))
	session.moves_count = maxi(0, int(data.get("moves_count", 0)))
	session.undos_used = maxi(0, int(data.get("undos_used", 0)))
	session.hints_used = maxi(0, int(data.get("hints_used", 0)))
	session.elapsed_seconds = maxi(0, int(data.get("elapsed_seconds", 0)))
	session.result_reported = bool(data.get("result_reported", false))
	return session

extends RefCounted
## Sessão pura de KenKen com notas, desfazer, limite de erros, dicas e serialização (pack-ready).

const Types = preload("res://games/kenken/logic/KenKenTypes.gd")
const PuzzleScript = preload("res://games/kenken/logic/KenKenPuzzle.gd")
const Solver = preload("res://games/kenken/logic/KenKenSolver.gd")
const Generator = preload("res://games/kenken/logic/KenKenGenerator.gd")

const MAX_SAVED_UNDO: int = 60

var difficulty: CoreTypes.Difficulty = CoreTypes.Difficulty.MEDIUM
var seed_value: int = 1
var puzzle: PuzzleScript
var values: PackedInt32Array = PackedInt32Array()
var notes: PackedInt32Array = PackedInt32Array()
var mistakes: int = 0
var max_mistakes: int = Types.MAX_MISTAKES
var elapsed_seconds: int = 0
var hints_used: int = 0
var hint_limit: int = -1
var undo_stack: Array[Dictionary] = []


static func create(target_difficulty: CoreTypes.Difficulty, target_seed: int) -> RefCounted:
	var generated: PuzzleScript = Generator.generate(target_difficulty, target_seed) as PuzzleScript
	return create_from_puzzle(generated, target_difficulty, target_seed)


static func create_from_puzzle(
	target_puzzle: PuzzleScript,
	target_difficulty: CoreTypes.Difficulty,
	target_seed: int,
) -> RefCounted:
	var script: GDScript = load("res://games/kenken/logic/KenKenSession.gd") as GDScript
	var session: RefCounted = script.new()
	session.set("difficulty", target_difficulty)
	session.set("seed_value", maxi(1, target_seed))
	session.set("puzzle", target_puzzle)
	session.set("hint_limit", Types.hint_limit_for(target_difficulty))
	var total: int = target_puzzle.cell_count()
	var vals: PackedInt32Array = PackedInt32Array()
	vals.resize(total)
	vals.fill(0)
	var note_arr: PackedInt32Array = PackedInt32Array()
	note_arr.resize(total)
	note_arr.fill(0)
	session.set("values", vals)
	session.set("notes", note_arr)
	return session


func board_size() -> int:
	return puzzle.size if puzzle != null else 4


func is_cell_locked(cell_idx: int) -> bool:
	if puzzle == null or cell_idx < 0 or cell_idx >= values.size():
		return true
	return values[cell_idx] != 0 and values[cell_idx] == puzzle.solution[cell_idx]


func is_cell_wrong(cell_idx: int) -> bool:
	if puzzle == null or cell_idx < 0 or cell_idx >= values.size():
		return false
	return values[cell_idx] != 0 and values[cell_idx] != puzzle.solution[cell_idx]


func set_digit(cell_idx: int, digit: int) -> Dictionary:
	if is_game_over() or is_cell_locked(cell_idx):
		return {"changed": false}
	var n: int = board_size()
	if digit < 1 or digit > n:
		return {"changed": false}
	if values[cell_idx] == digit:
		return {"changed": false}

	_push_undo()
	values[cell_idx] = digit
	notes[cell_idx] = 0

	var is_correct: bool = digit == puzzle.solution[cell_idx]
	var completed_cage: int = -1
	if is_correct:
		_clear_peer_notes(cell_idx, digit)
		var cage_idx: int = puzzle.get_cage_of(cell_idx)
		if cage_idx != -1 and _is_cage_solved(cage_idx):
			completed_cage = cage_idx
	else:
		mistakes += 1

	return {
		"changed": true,
		"correct": is_correct,
		"completed_cage": completed_cage,
		"won": is_won(),
		"lost": is_lost(),
	}


func toggle_note(cell_idx: int, digit: int) -> bool:
	if is_game_over() or is_cell_locked(cell_idx):
		return false
	var n: int = board_size()
	if digit < 1 or digit > n or values[cell_idx] != 0:
		return false
	_push_undo()
	notes[cell_idx] ^= Types.bit(digit)
	return true


func erase_cell(cell_idx: int) -> bool:
	if is_game_over() or is_cell_locked(cell_idx):
		return false
	if values[cell_idx] == 0 and notes[cell_idx] == 0:
		return false
	_push_undo()
	values[cell_idx] = 0
	notes[cell_idx] = 0
	return true


func can_undo() -> bool:
	return not undo_stack.is_empty() and not is_game_over()


func undo() -> bool:
	if not can_undo():
		return false
	var snap: Dictionary = undo_stack.pop_back() as Dictionary
	values = _to_int_array(snap.get("values", []))
	notes = _to_int_array(snap.get("notes", []))
	return true


func get_hints_remaining() -> int:
	if hint_limit < 0:
		return -1
	return maxi(0, hint_limit - hints_used)


func find_coach_hint() -> Dictionary:
	if is_game_over():
		return {}
	return Solver.find_hint(puzzle, values)


func use_hint() -> Dictionary:
	if is_game_over():
		return {"action": "none", "message": "Partida encerrada."}
	if hint_limit >= 0 and hints_used >= hint_limit:
		return {"action": "limit", "message": "Limite de dicas atingido."}
	var hint: Dictionary = Solver.find_hint(puzzle, values)
	if hint.is_empty():
		return {"action": "none", "message": "Nenhuma dica disponível."}
	hints_used += 1
	var cell: int = int(hint["cell"])
	var digit: int = int(hint["digit"])
	_push_undo()
	values[cell] = digit
	notes[cell] = 0
	_clear_peer_notes(cell, digit)
	return {
		"action": "fill",
		"cell": cell,
		"digit": digit,
		"message": str(hint["message"]),
		"won": is_won(),
	}


func count_remaining_for_digit(digit: int) -> int:
	if puzzle == null or digit < 1 or digit > board_size():
		return 0
	var placed: int = 0
	for i in range(values.size()):
		if values[i] == digit and puzzle.solution[i] == digit:
			placed += 1
	return maxi(0, board_size() - placed)


func is_won() -> bool:
	if puzzle == null or values.size() != puzzle.cell_count():
		return false
	for i in range(values.size()):
		if values[i] != puzzle.solution[i]:
			return false
	return true


func is_lost() -> bool:
	return mistakes >= max_mistakes


func is_game_over() -> bool:
	return is_won() or is_lost()


func has_progress() -> bool:
	if mistakes > 0 or hints_used > 0 or not undo_stack.is_empty():
		return true
	for i in range(values.size()):
		if values[i] != 0 or notes[i] != 0:
			return true
	return false


func filled_correct_count() -> int:
	var total: int = 0
	for i in range(values.size()):
		if values[i] != 0 and values[i] == puzzle.solution[i]:
			total += 1
	return total


func to_dict() -> Dictionary:
	var undo_tail: Array = []
	var start_idx: int = maxi(0, undo_stack.size() - MAX_SAVED_UNDO)
	for i in range(start_idx, undo_stack.size()):
		undo_tail.append((undo_stack[i] as Dictionary).duplicate(true))
	return {
		"schema_version": Types.SAVE_SCHEMA_VERSION,
		"difficulty": int(difficulty),
		"seed": seed_value,
		"puzzle": puzzle.to_dict(),
		"values": Array(values),
		"notes": Array(notes),
		"mistakes": mistakes,
		"elapsed_seconds": elapsed_seconds,
		"hints_used": hints_used,
		"undo_stack": undo_tail,
	}


static func from_dict(data: Dictionary) -> RefCounted:
	if int(data.get("schema_version", 0)) != Types.SAVE_SCHEMA_VERSION:
		return null
	var raw_puzzle: Variant = data.get("puzzle", {})
	if not raw_puzzle is Dictionary:
		return null
	var loaded_puzzle: PuzzleScript = (
		PuzzleScript.from_dict(raw_puzzle as Dictionary) as PuzzleScript
	)
	if loaded_puzzle == null:
		return null

	var total: int = loaded_puzzle.cell_count()
	var parsed_values: PackedInt32Array = _to_int_array(data.get("values", []))
	var parsed_notes: PackedInt32Array = _to_int_array(data.get("notes", []))
	if parsed_values.size() != total or parsed_notes.size() != total:
		return null
	for v in parsed_values:
		if v < 0 or v > loaded_puzzle.size:
			return null

	var diff: CoreTypes.Difficulty = (
		int(data.get("difficulty", CoreTypes.Difficulty.MEDIUM)) as CoreTypes.Difficulty
	)
	var session: RefCounted = create_from_puzzle(loaded_puzzle, diff, int(data.get("seed", 1)))
	session.set("values", parsed_values)
	session.set("notes", parsed_notes)
	session.set("mistakes", clampi(int(data.get("mistakes", 0)), 0, Types.MAX_MISTAKES))
	session.set("elapsed_seconds", maxi(0, int(data.get("elapsed_seconds", 0))))
	session.set("hints_used", maxi(0, int(data.get("hints_used", 0))))

	var loaded_undo: Array[Dictionary] = []
	var raw_undo: Variant = data.get("undo_stack", [])
	if raw_undo is Array:
		for item: Variant in raw_undo as Array:
			if item is Dictionary:
				loaded_undo.append((item as Dictionary).duplicate(true))
	session.set("undo_stack", loaded_undo)
	return session


func _is_cage_solved(cage_idx: int) -> bool:
	var cells: PackedInt32Array = puzzle.cages[cage_idx]["cells"] as PackedInt32Array
	for c in cells:
		if values[c] != puzzle.solution[c]:
			return false
	return true


func _clear_peer_notes(cell_idx: int, digit: int) -> void:
	var n: int = board_size()
	var mask: int = ~Types.bit(digit)
	var r: int = Types.row_of(cell_idx, n)
	var c: int = Types.col_of(cell_idx, n)
	for k in range(n):
		notes[Types.index_of(r, k, n)] &= mask
		notes[Types.index_of(k, c, n)] &= mask


func _push_undo() -> void:
	undo_stack.append({"values": Array(values), "notes": Array(notes)})


static func _to_int_array(raw: Variant) -> PackedInt32Array:
	var out: PackedInt32Array = PackedInt32Array()
	if raw is PackedInt32Array:
		return (raw as PackedInt32Array).duplicate()
	if raw is Array:
		var arr: Array = raw as Array
		out.resize(arr.size())
		for i in range(arr.size()):
			out[i] = int(arr[i])
	return out

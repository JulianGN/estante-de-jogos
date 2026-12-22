extends RefCounted
## Estado e regras da partida de Sudoku (RefCounted puro, sem class_name).
##
## Gerencia tabuleiro inicial (givens), valores do jogador, notas (bitmask 9 bits),
## histórico de desfazer, contagem de erros, dicas explicadas, tempo e serialização.

const Types = preload("res://games/sudoku/logic/SudokuTypes.gd")
const Grader = preload("res://games/sudoku/logic/SudokuGrader.gd")

const SAVE_VERSION: int = 1
const DEFAULT_MAX_MISTAKES: int = 3
const MAX_UNDO_HISTORY: int = 200

var difficulty: CoreTypes.Difficulty = CoreTypes.Difficulty.MEDIUM
var seed_value: int = 0
var puzzle: PackedInt32Array = Types.empty_board()
var solution: PackedInt32Array = Types.empty_board()
var values: PackedInt32Array = Types.empty_board()
var notes: PackedInt32Array = Types.empty_board()
var mistakes: int = 0
var max_mistakes: int = DEFAULT_MAX_MISTAKES
var hints_used: int = 0
var elapsed_seconds: int = 0
var last_hint: Dictionary = {}

var _undo_stack: Array[Dictionary] = []


static func create_from_generated(
	generated: Dictionary, p_max_mistakes: int = DEFAULT_MAX_MISTAKES
) -> RefCounted:
	var session: RefCounted = new()
	var puz: PackedInt32Array = generated.get("puzzle", Types.empty_board()) as PackedInt32Array
	var sol: PackedInt32Array = generated.get("solution", Types.empty_board()) as PackedInt32Array
	session.set("difficulty", int(generated.get("difficulty", CoreTypes.Difficulty.MEDIUM)))
	session.set("seed_value", int(generated.get("seed", 0)))
	session.set("puzzle", puz.duplicate())
	session.set("solution", sol.duplicate())
	session.set("values", puz.duplicate())
	session.set("notes", Types.empty_board())
	session.set("max_mistakes", maxi(0, p_max_mistakes))
	return session


func is_given(cell: int) -> bool:
	return _is_valid_cell(cell) and puzzle[cell] != 0


func is_correct(cell: int) -> bool:
	return _is_valid_cell(cell) and values[cell] != 0 and values[cell] == solution[cell]


func is_wrong(cell: int) -> bool:
	return _is_valid_cell(cell) and values[cell] != 0 and values[cell] != solution[cell]


func is_cell_locked(cell: int) -> bool:
	return is_given(cell) or is_correct(cell)


func is_won() -> bool:
	if solution.size() != Types.CELLS or values.size() != Types.CELLS:
		return false
	for i in range(Types.CELLS):
		if values[i] == 0 or values[i] != solution[i]:
			return false
	return true


func is_lost() -> bool:
	return max_mistakes > 0 and mistakes >= max_mistakes


func is_game_over() -> bool:
	return is_won() or is_lost()


func has_progress() -> bool:
	if mistakes > 0 or hints_used > 0:
		return true
	for i in range(Types.CELLS):
		if values[i] != puzzle[i] or notes[i] != 0:
			return true
	return false


func can_undo() -> bool:
	return not is_game_over() and not _undo_stack.is_empty()


func place_digit(cell: int, digit: int) -> Dictionary:
	var noop: Dictionary = {
		"changed": false,
		"correct": false,
		"completed_units": PackedInt32Array(),
		"won": false,
		"lost": false,
	}
	if not _is_valid_cell(cell) or digit < 1 or digit > Types.SIZE:
		return noop
	if is_game_over() or is_cell_locked(cell):
		return noop
	if values[cell] == digit:
		return noop

	_push_undo()
	values[cell] = digit
	notes[cell] = 0

	if digit == solution[cell]:
		var b: int = Types.bit(digit)
		for peer in Types.peers(cell):
			notes[peer] &= ~b
		return {
			"changed": true,
			"correct": true,
			"completed_units": _completed_units_for(cell),
			"won": is_won(),
			"lost": false,
		}

	mistakes += 1
	return {
		"changed": true,
		"correct": false,
		"completed_units": PackedInt32Array(),
		"won": false,
		"lost": is_lost(),
	}


func toggle_note(cell: int, digit: int) -> bool:
	if not _is_valid_cell(cell) or digit < 1 or digit > Types.SIZE:
		return false
	if is_game_over() or is_cell_locked(cell):
		return false

	_push_undo()
	if values[cell] != 0:
		values[cell] = 0
	notes[cell] ^= Types.bit(digit)
	return true


func clear_cell(cell: int) -> bool:
	if not _is_valid_cell(cell) or is_game_over() or is_cell_locked(cell):
		return false
	if values[cell] == 0 and notes[cell] == 0:
		return false

	_push_undo()
	values[cell] = 0
	notes[cell] = 0
	return true


func undo() -> bool:
	if not can_undo():
		return false
	var snap: Dictionary = _undo_stack.pop_back() as Dictionary
	values = (snap["values"] as PackedInt32Array).duplicate()
	notes = (snap["notes"] as PackedInt32Array).duplicate()
	return true


func find_coach_hint() -> Dictionary:
	if is_game_over():
		return {}
	return Grader.find_hint(values, solution)


func apply_hint() -> Dictionary:
	if is_game_over():
		return {}
	var hint: Dictionary = Grader.find_hint(values, solution)
	if hint.is_empty():
		return {}

	var cell: int = int(hint["cell"])
	var digit: int = int(hint["digit"])
	values[cell] = digit
	notes[cell] = 0
	var b: int = Types.bit(digit)
	for peer in Types.peers(cell):
		notes[peer] &= ~b

	hints_used += 1
	last_hint = hint.duplicate(true)
	var out: Dictionary = hint.duplicate(true)
	out["completed_units"] = _completed_units_for(cell)
	out["won"] = is_won()
	return out


func count_remaining_for_digit(digit: int) -> int:
	if digit < 1 or digit > Types.SIZE:
		return 0
	var placed: int = 0
	for i in range(Types.CELLS):
		if values[i] == digit and solution[i] == digit:
			placed += 1
	return maxi(0, Types.SIZE - placed)


func is_digit_completed(digit: int) -> bool:
	return count_remaining_for_digit(digit) == 0


func count_remaining_cells() -> int:
	var remaining: int = 0
	for i in range(Types.CELLS):
		if values[i] != solution[i]:
			remaining += 1
	return remaining


func to_dict() -> Dictionary:
	var note_list: Array[int] = []
	for mask in notes:
		note_list.append(mask)
	return {
		"version": SAVE_VERSION,
		"difficulty": CoreTypes.difficulty_to_key(difficulty),
		"seed": seed_value,
		"puzzle": Types.board_to_string(puzzle),
		"solution": Types.board_to_string(solution),
		"values": Types.board_to_string(values),
		"notes": note_list,
		"mistakes": mistakes,
		"max_mistakes": max_mistakes,
		"hints_used": hints_used,
		"elapsed_seconds": elapsed_seconds,
	}


static func from_dict(raw: Dictionary) -> RefCounted:
	if int(raw.get("version", 0)) != SAVE_VERSION:
		return null
	var puz: PackedInt32Array = Types.board_from_string(str(raw.get("puzzle", "")))
	var sol: PackedInt32Array = Types.board_from_string(str(raw.get("solution", "")))
	var val: PackedInt32Array = Types.board_from_string(str(raw.get("values", "")))
	if puz.is_empty() or sol.is_empty() or val.is_empty():
		return null
	if not Types.is_board_consistent(puz) or not Types.is_board_consistent(sol):
		return null
	if Types.count_filled(sol) != Types.CELLS:
		return null
	for i in range(Types.CELLS):
		if puz[i] != 0 and (puz[i] != sol[i] or val[i] != puz[i]):
			return null

	var loaded_notes: PackedInt32Array = Types.empty_board()
	var raw_notes: Variant = raw.get("notes", [])
	if raw_notes is Array and (raw_notes as Array).size() == Types.CELLS:
		var arr: Array = raw_notes as Array
		for i in range(Types.CELLS):
			loaded_notes[i] = int(arr[i]) & Types.ALL_MASK

	var session: RefCounted = new()
	session.set("difficulty", CoreTypes.difficulty_from_key(str(raw.get("difficulty", "medium"))))
	session.set("seed_value", int(raw.get("seed", 0)))
	session.set("puzzle", puz)
	session.set("solution", sol)
	session.set("values", val)
	session.set("notes", loaded_notes)
	session.set("mistakes", maxi(0, int(raw.get("mistakes", 0))))
	session.set("max_mistakes", maxi(0, int(raw.get("max_mistakes", DEFAULT_MAX_MISTAKES))))
	session.set("hints_used", maxi(0, int(raw.get("hints_used", 0))))
	session.set("elapsed_seconds", maxi(0, int(raw.get("elapsed_seconds", 0))))
	return session


func _push_undo() -> void:
	(
		_undo_stack
		. append(
			{
				"values": values.duplicate(),
				"notes": notes.duplicate(),
			}
		)
	)
	if _undo_stack.size() > MAX_UNDO_HISTORY:
		_undo_stack.remove_at(0)


func _completed_units_for(cell: int) -> PackedInt32Array:
	var completed: PackedInt32Array = PackedInt32Array()
	for u in Types.units_of_cell(cell):
		var all_ok: bool = true
		for idx in Types.unit(u):
			if values[idx] == 0 or values[idx] != solution[idx]:
				all_ok = false
				break
		if all_ok:
			completed.append(u)
	return completed


func _is_valid_cell(cell: int) -> bool:
	return cell >= 0 and cell < Types.CELLS

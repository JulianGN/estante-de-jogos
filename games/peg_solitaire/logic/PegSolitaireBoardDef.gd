extends RefCounted
## Definições geométricas e topológicas dos tabuleiros de Resta Um (sem class_name).

const Types = preload("res://games/peg_solitaire/logic/PegSolitaireTypes.gd")

const SQRT3_HALF: float = 0.8660254

var shape: int = Types.BoardShape.ENGLISH
var rows: int = 7
var cols: int = 7
var valid_cells: PackedInt32Array = PackedInt32Array()
var initial_empty: int = 24
var perfect_target: int = 24
var directions: Array[Vector2i] = []


static func for_difficulty(difficulty: CoreTypes.Difficulty) -> RefCounted:
	return for_shape(Types.board_shape_for(difficulty))


static func for_shape(p_shape: int) -> RefCounted:
	var def: RefCounted = new()
	def.set("shape", p_shape)
	match p_shape:
		Types.BoardShape.TRIANGULAR:
			def.call("_init_triangular")
		Types.BoardShape.EUROPEAN:
			def.call("_init_european")
		_:
			def.set("shape", Types.BoardShape.ENGLISH)
			def.call("_init_english")
	return def


func create_initial_board() -> PackedInt32Array:
	var total: int = rows * cols
	var board: PackedInt32Array = PackedInt32Array()
	var err: Error = board.resize(total)
	if err != OK:
		return PackedInt32Array()
	for i in range(total):
		if valid_cells[i] == 1:
			board[i] = Types.CellState.PEG
		else:
			board[i] = Types.CellState.INVALID
	if is_valid_cell(initial_empty):
		board[initial_empty] = Types.CellState.EMPTY
	return board


func is_valid_cell(cell_index: int) -> bool:
	if cell_index < 0 or cell_index >= valid_cells.size():
		return false
	return valid_cells[cell_index] == 1


func index_of(row: int, col: int) -> int:
	if row < 0 or row >= rows or col < 0 or col >= cols:
		return -1
	return row * cols + col


@warning_ignore("integer_division")
func row_of(cell_index: int) -> int:
	if cols <= 0 or cell_index < 0:
		return -1
	return cell_index / cols


func col_of(cell_index: int) -> int:
	if cols <= 0 or cell_index < 0:
		return -1
	return cell_index % cols


func cell_count() -> int:
	var count: int = 0
	for flag in valid_cells:
		if flag == 1:
			count += 1
	return count


func initial_pegs_count() -> int:
	return maxi(0, cell_count() - 1)


func normalized_pos(cell_index: int) -> Vector2:
	var row: int = row_of(cell_index)
	var col: int = col_of(cell_index)
	if shape == Types.BoardShape.TRIANGULAR:
		var step_x: float = 0.19
		var step_y: float = step_x * SQRT3_HALF
		var origin_y: float = 0.5 - 2.0 * step_y
		var x: float = 0.5 + (float(col) - float(row) * 0.5) * step_x
		var y: float = origin_y + float(row) * step_y
		return Vector2(x, y)
	return Vector2((float(col) + 0.5) / float(cols), (float(row) + 0.5) / float(rows))


func _init_triangular() -> void:
	rows = 5
	cols = 5
	valid_cells = _alloc_mask(rows * cols)
	for r in range(rows):
		for c in range(r + 1):
			valid_cells[r * cols + c] = 1
	initial_empty = 0
	perfect_target = 0
	directions = [
		Vector2i(0, 2),
		Vector2i(0, -2),
		Vector2i(2, 0),
		Vector2i(-2, 0),
		Vector2i(2, 2),
		Vector2i(-2, -2),
	]


func _init_english() -> void:
	rows = 7
	cols = 7
	valid_cells = _alloc_mask(rows * cols)
	for r in range(rows):
		for c in range(cols):
			if (r >= 2 and r <= 4) or (c >= 2 and c <= 4):
				valid_cells[r * cols + c] = 1
	initial_empty = 3 * cols + 3
	perfect_target = 3 * cols + 3
	directions = _orthogonal_directions()


func _init_european() -> void:
	_init_english()
	valid_cells[1 * cols + 1] = 1
	valid_cells[1 * cols + 5] = 1
	valid_cells[5 * cols + 1] = 1
	valid_cells[5 * cols + 5] = 1
	# No tabuleiro europeu de 37 casas, iniciar com (3, 3) vazio é insolúvel.
	# Iniciar em (2, 3) vazio permite solução completa até (4, 3).
	initial_empty = 2 * cols + 3
	perfect_target = 4 * cols + 3


func _alloc_mask(total: int) -> PackedInt32Array:
	var mask: PackedInt32Array = PackedInt32Array()
	var err: Error = mask.resize(total)
	if err != OK:
		return PackedInt32Array()
	mask.fill(0)
	return mask


func _orthogonal_directions() -> Array[Vector2i]:
	return [
		Vector2i(0, 2),
		Vector2i(0, -2),
		Vector2i(2, 0),
		Vector2i(-2, 0),
	]

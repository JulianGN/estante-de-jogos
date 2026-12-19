extends RefCounted
## Modelo validado de puzzle KenKen com checagem exata e parcial de jaulas (pack-ready).

const Types = preload("res://games/kenken/logic/KenKenTypes.gd")

var size: int = 4
var cages: Array[Dictionary] = []
var cell_to_cage: PackedInt32Array = PackedInt32Array()
var solution: PackedInt32Array = PackedInt32Array()


static func create(
	target_size: int,
	target_cages: Array[Dictionary],
	target_solution: PackedInt32Array,
) -> RefCounted:
	var script: GDScript = load("res://games/kenken/logic/KenKenPuzzle.gd") as GDScript
	var puzzle: RefCounted = script.new()
	puzzle.set("size", target_size)
	var copied_cages: Array[Dictionary] = []
	for cage in target_cages:
		(
			copied_cages
			. append(
				{
					"cells": (cage["cells"] as PackedInt32Array).duplicate(),
					"op": int(cage["op"]),
					"target": int(cage["target"]),
				}
			)
		)
	puzzle.set("cages", copied_cages)
	puzzle.set("solution", target_solution.duplicate())
	puzzle.call("rebuild_index")
	return puzzle


func rebuild_index() -> void:
	var total: int = size * size
	cell_to_cage = PackedInt32Array()
	cell_to_cage.resize(total)
	cell_to_cage.fill(-1)
	for cage_idx in range(cages.size()):
		var cells: PackedInt32Array = cages[cage_idx]["cells"] as PackedInt32Array
		for c in cells:
			if c >= 0 and c < total:
				cell_to_cage[c] = cage_idx


func cell_count() -> int:
	return size * size


func is_valid() -> bool:
	var ok: bool = size >= Types.MIN_SIZE and size <= Types.MAX_SIZE
	var total: int = size * size
	if ok:
		ok = solution.size() == total and cell_to_cage.size() == total
	if not ok:
		return false

	var seen: PackedByteArray = PackedByteArray()
	seen.resize(total)
	for cage_idx in range(cages.size()):
		if not _is_cage_definition_valid(cage_idx, seen, total):
			return false
	for i in range(total):
		if seen[i] != 1:
			return false
	return _is_latin_square(solution)


func _is_cage_definition_valid(cage_idx: int, seen: PackedByteArray, total: int) -> bool:
	var cage: Dictionary = cages[cage_idx]
	var cells: PackedInt32Array = cage.get("cells", PackedInt32Array())
	var op: int = int(cage.get("op", Types.Op.NONE))
	var target: int = int(cage.get("target", 0))
	var valid: bool = not cells.is_empty() and target > 0
	if valid and cells.size() == 1:
		valid = op == Types.Op.NONE
	if valid and cells.size() != 2 and (op == Types.Op.SUB or op == Types.Op.DIV):
		valid = false
	if not valid:
		return false
	for c in cells:
		if c < 0 or c >= total or seen[c] != 0:
			return false
		seen[c] = 1
	return is_cage_satisfied(cage_idx, solution)


func get_cage_of(cell_idx: int) -> int:
	if cell_idx < 0 or cell_idx >= cell_to_cage.size():
		return -1
	return cell_to_cage[cell_idx]


func get_anchor_cell(cage_idx: int) -> int:
	if cage_idx < 0 or cage_idx >= cages.size():
		return -1
	var cells: PackedInt32Array = cages[cage_idx]["cells"] as PackedInt32Array
	if cells.is_empty():
		return -1
	var best: int = cells[0]
	for i in range(1, cells.size()):
		if cells[i] < best:
			best = cells[i]
	return best


func is_cage_filled(cage_idx: int, values: PackedInt32Array) -> bool:
	var cells: PackedInt32Array = cages[cage_idx]["cells"] as PackedInt32Array
	for c in cells:
		if values[c] <= 0:
			return false
	return true


func is_cage_satisfied(cage_idx: int, values: PackedInt32Array) -> bool:
	var cage: Dictionary = cages[cage_idx]
	var cells: PackedInt32Array = cage["cells"] as PackedInt32Array
	var op: int = int(cage["op"])
	var target: int = int(cage["target"])
	for c in cells:
		if values[c] <= 0 or values[c] > size:
			return false
	return evaluate_cage_from_values(values, cells, op) == target


@warning_ignore("integer_division")
func is_cage_consistent_partial(cage_idx: int, values: PackedInt32Array) -> bool:
	var cage: Dictionary = cages[cage_idx]
	var cells: PackedInt32Array = cage["cells"] as PackedInt32Array
	var op: int = int(cage["op"])
	var target: int = int(cage["target"])
	var consistent: bool = false

	match op:
		Types.Op.NONE:
			var val: int = values[cells[0]]
			consistent = val == 0 or val == target
		Types.Op.SUB:
			consistent = _is_sub_partial_ok(cells, values, target)
		Types.Op.DIV:
			consistent = _is_div_partial_ok(cells, values, target)
		Types.Op.ADD:
			consistent = _is_add_partial_ok(cells, values, target)
		Types.Op.MUL:
			consistent = _is_mul_partial_ok(cells, values, target)
	return consistent


func _is_sub_partial_ok(cells: PackedInt32Array, values: PackedInt32Array, target: int) -> bool:
	var a: int = values[cells[0]]
	var b: int = values[cells[1]]
	if a > 0 and b > 0:
		return absi(a - b) == target
	var known: int = a if a > 0 else b
	if known == 0:
		return true
	return (known + target <= size) or (known - target >= 1)


@warning_ignore("integer_division")
func _is_div_partial_ok(cells: PackedInt32Array, values: PackedInt32Array, target: int) -> bool:
	var a: int = values[cells[0]]
	var b: int = values[cells[1]]
	if a > 0 and b > 0:
		var hi: int = maxi(a, b)
		var lo: int = mini(a, b)
		return lo > 0 and hi % lo == 0 and (hi / lo) == target
	var known: int = a if a > 0 else b
	if known == 0:
		return true
	return (known * target <= size) or (known % target == 0 and (known / target) >= 1)


func _is_add_partial_ok(cells: PackedInt32Array, values: PackedInt32Array, target: int) -> bool:
	var sum_val: int = 0
	var empties: int = 0
	for c in cells:
		if values[c] == 0:
			empties += 1
		else:
			sum_val += values[c]
	if empties == 0:
		return sum_val == target
	return sum_val + empties <= target and sum_val + empties * size >= target


@warning_ignore("integer_division")
func _is_mul_partial_ok(cells: PackedInt32Array, values: PackedInt32Array, target: int) -> bool:
	var prod: int = 1
	var empties: int = 0
	for c in cells:
		if values[c] == 0:
			empties += 1
		else:
			prod *= values[c]
			if prod > target or target % prod != 0:
				return false
	if empties == 0:
		return prod == target
	var rem: int = target / prod
	var max_rem: int = 1
	for _i in range(empties):
		max_rem *= size
		if max_rem >= rem:
			return true
	return max_rem >= rem


@warning_ignore("integer_division")
static func evaluate_cage_from_values(
	values: PackedInt32Array,
	cells: PackedInt32Array,
	op: int,
) -> int:
	if cells.is_empty():
		return -1
	if op == Types.Op.NONE:
		return values[cells[0]]
	if op == Types.Op.SUB:
		if cells.size() != 2:
			return -1
		return absi(values[cells[0]] - values[cells[1]])
	if op == Types.Op.DIV:
		if cells.size() != 2:
			return -1
		var hi: int = maxi(values[cells[0]], values[cells[1]])
		var lo: int = mini(values[cells[0]], values[cells[1]])
		if lo <= 0 or hi % lo != 0:
			return -1
		return hi / lo
	if op == Types.Op.ADD:
		var total: int = 0
		for c in cells:
			total += values[c]
		return total
	if op == Types.Op.MUL:
		var prod: int = 1
		for c in cells:
			prod *= values[c]
		return prod
	return -1


func has_row_col_conflict(values: PackedInt32Array, cell_idx: int) -> bool:
	var val: int = values[cell_idx]
	if val <= 0:
		return false
	var r: int = Types.row_of(cell_idx, size)
	var c: int = Types.col_of(cell_idx, size)
	for k in range(size):
		var r_idx: int = Types.index_of(r, k, size)
		if r_idx != cell_idx and values[r_idx] == val:
			return true
		var c_idx: int = Types.index_of(k, c, size)
		if c_idx != cell_idx and values[c_idx] == val:
			return true
	return false


func to_dict() -> Dictionary:
	var encoded_cages: Array = []
	for cage in cages:
		(
			encoded_cages
			. append(
				{
					"cells": Array(cage["cells"] as PackedInt32Array),
					"op": int(cage["op"]),
					"target": int(cage["target"]),
				}
			)
		)
	return {
		"size": size,
		"cages": encoded_cages,
		"solution": Array(solution),
	}


static func from_dict(data: Dictionary) -> RefCounted:
	var n: int = int(data.get("size", 0))
	var raw_cages: Variant = data.get("cages", [])
	var raw_sol: Variant = data.get("solution", [])
	if n < Types.MIN_SIZE or n > Types.MAX_SIZE:
		return null
	if not raw_cages is Array or not raw_sol is Array:
		return null
	var parsed_cages: Array[Dictionary] = []
	for entry: Variant in raw_cages as Array:
		if not entry is Dictionary:
			return null
		var d: Dictionary = entry as Dictionary
		var raw_cells: Variant = d.get("cells", [])
		if not raw_cells is Array:
			return null
		var cells: PackedInt32Array = _to_int_array(raw_cells)
		(
			parsed_cages
			. append(
				{
					"cells": cells,
					"op": int(d.get("op", Types.Op.NONE)),
					"target": int(d.get("target", 0)),
				}
			)
		)
	var sol: PackedInt32Array = _to_int_array(raw_sol)
	var puzzle: RefCounted = create(n, parsed_cages, sol)
	if not bool(puzzle.call("is_valid")):
		return null
	return puzzle


func _is_latin_square(grid: PackedInt32Array) -> bool:
	var full_mask: int = Types.all_mask(size)
	for r in range(size):
		var r_mask: int = 0
		var c_mask: int = 0
		for c in range(size):
			var rv: int = grid[Types.index_of(r, c, size)]
			var cv: int = grid[Types.index_of(c, r, size)]
			if rv < 1 or rv > size or cv < 1 or cv > size:
				return false
			r_mask |= Types.bit(rv)
			c_mask |= Types.bit(cv)
		if r_mask != full_mask or c_mask != full_mask:
			return false
	return true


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

extends RefCounted
## Estado lógico puro do tabuleiro do Aqueduto (pack-ready, sem class_name).

const STATE_SCRIPT_PATH: String = "res://games/pipes/logic/PipesBoardState.gd"
const Types = preload("res://games/pipes/logic/PipesTypes.gd")

var cols: int = 4
var rows: int = 4
var source_idx: int = 0
var base_masks: PackedInt32Array = PackedInt32Array()
var rotations: PackedInt32Array = PackedInt32Array()
var fixed_flags: PackedByteArray = PackedByteArray()
var terminal_flags: PackedByteArray = PackedByteArray()


static func create(
	p_cols: int,
	p_rows: int,
	p_source_idx: int,
	p_base_masks: PackedInt32Array,
	p_rotations: PackedInt32Array,
	p_fixed_flags: PackedByteArray,
	p_terminal_flags: PackedByteArray,
) -> RefCounted:
	var script: GDScript = load(STATE_SCRIPT_PATH) as GDScript
	var st: RefCounted = script.new()
	st.cols = p_cols
	st.rows = p_rows
	st.source_idx = p_source_idx
	st.base_masks = p_base_masks.duplicate()
	st.rotations = p_rotations.duplicate()
	st.fixed_flags = p_fixed_flags.duplicate()
	st.terminal_flags = p_terminal_flags.duplicate()
	return st


func clone() -> RefCounted:
	return create(cols, rows, source_idx, base_masks, rotations, fixed_flags, terminal_flags)


func cell_count() -> int:
	return cols * rows


func idx_of(col: int, row: int) -> int:
	if col < 0 or col >= cols or row < 0 or row >= rows:
		return -1
	return row * cols + col


func col_of(idx: int) -> int:
	return idx % cols


@warning_ignore("integer_division")
func row_of(idx: int) -> int:
	return idx / cols


func is_valid() -> bool:
	var n: int = cell_count()
	if cols < 2 or rows < 2 or n <= 0:
		return false
	if (
		base_masks.size() != n
		or rotations.size() != n
		or fixed_flags.size() != n
		or terminal_flags.size() != n
	):
		return false
	if source_idx < 0 or source_idx >= n or base_masks[source_idx] == 0:
		return false
	return true


func get_solution_mask(idx: int) -> int:
	if idx < 0 or idx >= base_masks.size():
		return 0
	return base_masks[idx] & 15


func get_active_mask(idx: int) -> int:
	if idx < 0 or idx >= base_masks.size():
		return 0
	return Types.rotate_mask(base_masks[idx], rotations[idx])


func is_fixed(idx: int) -> bool:
	if idx < 0 or idx >= fixed_flags.size():
		return true
	return fixed_flags[idx] != 0 or base_masks[idx] == 0


func is_terminal(idx: int) -> bool:
	if idx < 0 or idx >= terminal_flags.size():
		return false
	return terminal_flags[idx] != 0


func is_cell_aligned(idx: int) -> bool:
	return get_active_mask(idx) == get_solution_mask(idx)


func rotate_cell(idx: int, quarter_turns: int = 1) -> bool:
	if is_fixed(idx):
		return false
	rotations[idx] = posmod(rotations[idx] + quarter_turns, 4)
	return true


func get_min_remaining_turns() -> int:
	var total: int = 0
	for i in range(cell_count()):
		if base_masks[i] == 0 or fixed_flags[i] != 0:
			continue
		total += Types.min_clockwise_turns(get_active_mask(i), base_masks[i])
	return total


## Propaga água a partir de source_idx via BFS e contabiliza vazamentos/terminais.
func compute_flow() -> Dictionary:
	var n: int = cell_count()
	var water: PackedByteArray = PackedByteArray()
	water.resize(n)
	water.fill(0)

	var queue: PackedInt32Array = PackedInt32Array()
	if source_idx >= 0 and source_idx < n and base_masks[source_idx] != 0:
		water[source_idx] = 1
		queue.append(source_idx)

	var head: int = 0
	while head < queue.size():
		var cur: int = queue[head]
		head += 1
		var cur_mask: int = get_active_mask(cur)
		var cc: int = col_of(cur)
		var cr: int = row_of(cur)
		for dir_bit: int in Types.ALL_DIRS:
			if (cur_mask & dir_bit) == 0:
				continue
			var delta: Vector2i = Types.dir_delta(dir_bit)
			var nb: int = idx_of(cc + delta.x, cr + delta.y)
			if nb == -1 or water[nb] != 0 or base_masks[nb] == 0:
				continue
			var nb_mask: int = get_active_mask(nb)
			if (nb_mask & Types.opposite_dir(dir_bit)) != 0:
				water[nb] = 1
				queue.append(nb)

	var total_terminals: int = 0
	var wet_terminals: int = 0
	var wet_cells: int = 0
	var active_cells: int = 0
	var leaks: int = 0

	for i in range(n):
		if base_masks[i] == 0:
			continue
		active_cells += 1
		if terminal_flags[i] != 0:
			total_terminals += 1
			if water[i] != 0:
				wet_terminals += 1
		if water[i] != 0:
			wet_cells += 1
			var mask_i: int = get_active_mask(i)
			var ic: int = col_of(i)
			var ir: int = row_of(i)
			for dir_bit: int in Types.ALL_DIRS:
				if (mask_i & dir_bit) == 0:
					continue
				var delta: Vector2i = Types.dir_delta(dir_bit)
				var nb: int = idx_of(ic + delta.x, ir + delta.y)
				if nb == -1 or base_masks[nb] == 0:
					leaks += 1
				elif (get_active_mask(nb) & Types.opposite_dir(dir_bit)) == 0:
					leaks += 1

	return {
		"water": water,
		"wet_cells": wet_cells,
		"active_cells": active_cells,
		"wet_terminals": wet_terminals,
		"total_terminals": total_terminals,
		"leaks": leaks,
	}


func is_won() -> bool:
	var flow: Dictionary = compute_flow()
	var total_t: int = int(flow["total_terminals"])
	var wet_t: int = int(flow["wet_terminals"])
	var leaks: int = int(flow["leaks"])
	var wet_cells: int = int(flow["wet_cells"])
	var active_cells: int = int(flow["active_cells"])
	return leaks == 0 and wet_t == total_t and wet_cells == active_cells and active_cells > 0


## Retorna uma dica lógica não consumível priorizando peças vizinhas à rede com água.
func find_hint() -> Dictionary:
	var flow: Dictionary = compute_flow()
	var water: PackedByteArray = flow["water"] as PackedByteArray
	var best_idx: int = -1
	var best_score: int = -1

	for i in range(cell_count()):
		if base_masks[i] == 0 or fixed_flags[i] != 0:
			continue
		var needed: int = Types.min_clockwise_turns(get_active_mask(i), base_masks[i])
		if needed <= 0:
			continue
		var score: int = 1
		if water[i] != 0:
			score = 3
		else:
			var cc: int = col_of(i)
			var cr: int = row_of(i)
			for dir_bit: int in Types.ALL_DIRS:
				var d: Vector2i = Types.dir_delta(dir_bit)
				var nb: int = idx_of(cc + d.x, cr + d.y)
				if nb != -1 and water[nb] != 0:
					score = 2
					break
		if score > best_score:
			best_score = score
			best_idx = i

	if best_idx == -1:
		return {
			"found": false,
			"cell_idx": -1,
			"col": -1,
			"row": -1,
			"turns_needed": 0,
			"explanation": "",
		}

	var turns: int = Types.min_clockwise_turns(get_active_mask(best_idx), base_masks[best_idx])
	var hc: int = col_of(best_idx)
	var hr: int = row_of(best_idx)
	var txt: String = (
		"Gire a peça (%d, %d) %d %s para alinhar o fluxo."
		% [hc + 1, hr + 1, turns, "vez" if turns == 1 else "vezes"]
	)
	return {
		"found": true,
		"cell_idx": best_idx,
		"col": hc,
		"row": hr,
		"turns_needed": turns,
		"explanation": txt,
	}


func to_dict() -> Dictionary:
	return {
		"cols": cols,
		"rows": rows,
		"source_idx": source_idx,
		"base_masks": Array(base_masks),
		"rotations": Array(rotations),
		"fixed_flags": Array(fixed_flags),
		"terminal_flags": Array(terminal_flags),
	}


static func from_dict(data: Dictionary) -> RefCounted:
	var p_cols: int = int(data.get("cols", 0))
	var p_rows: int = int(data.get("rows", 0))
	var p_src: int = int(data.get("source_idx", -1))
	var raw_base: Variant = data.get("base_masks", null)
	var raw_rot: Variant = data.get("rotations", null)
	var raw_fix: Variant = data.get("fixed_flags", null)
	var raw_term: Variant = data.get("terminal_flags", null)
	if (
		not (raw_base is Array)
		or not (raw_rot is Array)
		or not (raw_fix is Array)
		or not (raw_term is Array)
	):
		return null
	var st: RefCounted = create(
		p_cols,
		p_rows,
		p_src,
		PackedInt32Array(raw_base as Array),
		PackedInt32Array(raw_rot as Array),
		PackedByteArray(raw_fix as Array),
		PackedByteArray(raw_term as Array),
	)
	return st if st.is_valid() else null

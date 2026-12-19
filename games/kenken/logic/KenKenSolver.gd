extends RefCounted
## Solver MRV com bitmasks de linha/coluna, poda de jaulas e dicas explicadas (pack-ready).

const Types = preload("res://games/kenken/logic/KenKenTypes.gd")
const PuzzleScript = preload("res://games/kenken/logic/KenKenPuzzle.gd")


static func count_solutions(
	puzzle: PuzzleScript,
	limit: int = 2,
	node_budget: int = 60000,
) -> int:
	var res: Dictionary = solve(puzzle, limit, node_budget)
	return int(res.get("count", 0))


static func solve(
	puzzle: PuzzleScript,
	max_solutions: int = 2,
	node_budget: int = 60000,
) -> Dictionary:
	var solutions: Array[PackedInt32Array] = []
	if puzzle == null:
		return {"solutions": solutions, "count": 0, "capped": false, "nodes": 0}

	var n: int = puzzle.size
	var total: int = n * n
	var grid: PackedInt32Array = PackedInt32Array()
	grid.resize(total)
	grid.fill(0)

	var row_used: PackedInt32Array = PackedInt32Array()
	row_used.resize(n)
	row_used.fill(0)
	var col_used: PackedInt32Array = PackedInt32Array()
	col_used.resize(n)
	col_used.fill(0)

	# Preenche pistas unitárias antes da busca.
	for cage_idx in range(puzzle.cages.size()):
		var cage: Dictionary = puzzle.cages[cage_idx]
		if int(cage["op"]) == Types.Op.NONE:
			var cell: int = (cage["cells"] as PackedInt32Array)[0]
			var digit: int = int(cage["target"])
			var r: int = Types.row_of(cell, n)
			var c: int = Types.col_of(cell, n)
			var b: int = Types.bit(digit)
			if digit < 1 or digit > n or (row_used[r] & b) != 0 or (col_used[c] & b) != 0:
				return {"solutions": solutions, "count": 0, "capped": false, "nodes": 0}
			grid[cell] = digit
			row_used[r] |= b
			col_used[c] |= b

	var state: Dictionary = {"nodes": 0, "capped": false}
	_backtrack(puzzle, grid, row_used, col_used, solutions, max_solutions, node_budget, state)
	return {
		"solutions": solutions,
		"count": solutions.size(),
		"capped": bool(state["capped"]),
		"nodes": int(state["nodes"]),
	}


static func find_hint(puzzle: PuzzleScript, current_values: PackedInt32Array) -> Dictionary:
	if puzzle == null:
		return {}
	var n: int = puzzle.size

	# 1. Pista direta (jaula de 1 célula vazia).
	for cage_idx in range(puzzle.cages.size()):
		var cage: Dictionary = puzzle.cages[cage_idx]
		if int(cage["op"]) == Types.Op.NONE:
			var cell: int = (cage["cells"] as PackedInt32Array)[0]
			if current_values[cell] != puzzle.solution[cell]:
				var d: int = puzzle.solution[cell]
				return {
					"cell": cell,
					"digit": d,
					"message": "Pista direta em %s: o valor é %d." % [Types.cell_label(cell, n), d],
				}

	# 2. Última célula faltando em uma linha ou coluna.
	for r in range(n):
		var empty_cell: int = -1
		var empties: int = 0
		for c in range(n):
			var idx: int = Types.index_of(r, c, n)
			if current_values[idx] != puzzle.solution[idx]:
				empties += 1
				empty_cell = idx
		if empties == 1 and empty_cell != -1:
			var d: int = puzzle.solution[empty_cell]
			return {
				"cell": empty_cell,
				"digit": d,
				"message":
				"Na linha %d falta apenas %d em %s." % [r + 1, d, Types.cell_label(empty_cell, n)],
			}
	for c in range(n):
		var empty_cell: int = -1
		var empties: int = 0
		for r in range(n):
			var idx: int = Types.index_of(r, c, n)
			if current_values[idx] != puzzle.solution[idx]:
				empties += 1
				empty_cell = idx
		if empties == 1 and empty_cell != -1:
			var d: int = puzzle.solution[empty_cell]
			return {
				"cell": empty_cell,
				"digit": d,
				"message":
				"Na coluna %d falta apenas %d em %s." % [c + 1, d, Types.cell_label(empty_cell, n)],
			}

	# 3. Última célula faltando em uma jaula.
	for cage_idx in range(puzzle.cages.size()):
		var cage: Dictionary = puzzle.cages[cage_idx]
		var cells: PackedInt32Array = cage["cells"] as PackedInt32Array
		var empty_cell: int = -1
		var empties: int = 0
		for idx in cells:
			if current_values[idx] != puzzle.solution[idx]:
				empties += 1
				empty_cell = idx
		if empties == 1 and empty_cell != -1:
			var d: int = puzzle.solution[empty_cell]
			var clue: String = Types.format_clue(int(cage["target"]), int(cage["op"]))
			return {
				"cell": empty_cell,
				"digit": d,
				"message":
				(
					"Para fechar a jaula %s, %s deve ser %d."
					% [clue, Types.cell_label(empty_cell, n), d]
				),
			}

	# 4. Fallback: célula vazia da jaula com menos candidatos.
	var best_cell: int = -1
	var best_count: int = n + 2
	for idx in range(n * n):
		if current_values[idx] == puzzle.solution[idx]:
			continue
		var cand_count: int = _count_simple_candidates(puzzle, current_values, idx)
		if cand_count < best_count:
			best_count = cand_count
			best_cell = idx
	if best_cell != -1:
		var cage_idx: int = puzzle.get_cage_of(best_cell)
		var cage: Dictionary = puzzle.cages[cage_idx]
		var clue: String = Types.format_clue(int(cage["target"]), int(cage["op"]))
		var d: int = puzzle.solution[best_cell]
		return {
			"cell": best_cell,
			"digit": d,
			"message":
			(
				"Pela jaula %s e restrições de linha/coluna, %s é %d."
				% [clue, Types.cell_label(best_cell, n), d]
			),
		}
	return {}


static func _backtrack(
	puzzle: PuzzleScript,
	grid: PackedInt32Array,
	row_used: PackedInt32Array,
	col_used: PackedInt32Array,
	solutions: Array[PackedInt32Array],
	max_solutions: int,
	node_budget: int,
	state: Dictionary,
) -> void:
	if solutions.size() >= max_solutions or bool(state["capped"]):
		return
	var nodes: int = int(state["nodes"]) + 1
	state["nodes"] = nodes
	if nodes > node_budget:
		state["capped"] = true
		return

	var n: int = puzzle.size
	var full: int = Types.all_mask(n)
	var best_cell: int = -1
	var best_mask: int = 0
	var best_cnt: int = n + 1

	for idx in range(n * n):
		if grid[idx] != 0:
			continue
		var r: int = Types.row_of(idx, n)
		var c: int = Types.col_of(idx, n)
		var avail: int = full & ~(row_used[r] | col_used[c])
		if avail == 0:
			return
		var cage_idx: int = puzzle.cell_to_cage[idx]
		var filtered: int = 0
		var cnt: int = 0
		for d in range(1, n + 1):
			var b: int = Types.bit(d)
			if (avail & b) == 0:
				continue
			grid[idx] = d
			var ok: bool = puzzle.is_cage_consistent_partial(cage_idx, grid)
			grid[idx] = 0
			if ok:
				filtered |= b
				cnt += 1
		if cnt == 0:
			return
		if cnt < best_cnt:
			best_cnt = cnt
			best_cell = idx
			best_mask = filtered
			if cnt == 1:
				break

	if best_cell == -1:
		solutions.append(grid.duplicate())
		return

	var br: int = Types.row_of(best_cell, n)
	var bc: int = Types.col_of(best_cell, n)
	for d in range(1, n + 1):
		var b: int = Types.bit(d)
		if (best_mask & b) == 0:
			continue
		grid[best_cell] = d
		row_used[br] |= b
		col_used[bc] |= b
		_backtrack(puzzle, grid, row_used, col_used, solutions, max_solutions, node_budget, state)
		grid[best_cell] = 0
		row_used[br] &= ~b
		col_used[bc] &= ~b
		if solutions.size() >= max_solutions or bool(state["capped"]):
			return


static func _count_simple_candidates(
	puzzle: PuzzleScript,
	values: PackedInt32Array,
	cell_idx: int,
) -> int:
	var n: int = puzzle.size
	var r: int = Types.row_of(cell_idx, n)
	var c: int = Types.col_of(cell_idx, n)
	var used: int = 0
	for k in range(n):
		var rv: int = values[Types.index_of(r, k, n)]
		var cv: int = values[Types.index_of(k, c, n)]
		if rv > 0:
			used |= Types.bit(rv)
		if cv > 0:
			used |= Types.bit(cv)
	var count: int = 0
	var cage_idx: int = puzzle.get_cage_of(cell_idx)
	var temp: PackedInt32Array = values.duplicate()
	for d in range(1, n + 1):
		if (used & Types.bit(d)) != 0:
			continue
		temp[cell_idx] = d
		if puzzle.is_cage_consistent_partial(cage_idx, temp):
			count += 1
	return count

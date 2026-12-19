extends RefCounted
## Gerador determinístico de puzzles KenKen com solução única garantida (pack-ready).

const Types = preload("res://games/kenken/logic/KenKenTypes.gd")
const PuzzleScript = preload("res://games/kenken/logic/KenKenPuzzle.gd")
const Solver = preload("res://games/kenken/logic/KenKenSolver.gd")

const MAX_PARTITION_ATTEMPTS: int = 16
const MAX_SPLITS_PER_ATTEMPT: int = 6


static func generate(difficulty: CoreTypes.Difficulty, seed_value: int) -> RefCounted:
	var n: int = Types.board_size_for(difficulty)
	var max_cage: int = Types.max_cage_size_for(difficulty)
	var allowed_ops: Array[int] = Types.allowed_ops_for(difficulty)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = maxi(1, seed_value)

	for _attempt in range(MAX_PARTITION_ATTEMPTS):
		var solution: PackedInt32Array = _build_latin_square(n, rng)
		var cages: Array[Dictionary] = _partition_into_cages(
			n, max_cage, rng, solution, allowed_ops
		)
		var puzzle: PuzzleScript = PuzzleScript.create(n, cages, solution) as PuzzleScript
		if _enforce_uniqueness(puzzle, solution, allowed_ops, rng):
			return puzzle

	# Fallback garantido (pistas unitárias + pares) caso todas as tentativas excedam o orçamento.
	var fallback_sol: PackedInt32Array = _build_latin_square(n, rng)
	var fallback_cages: Array[Dictionary] = []
	for idx in range(n * n):
		(
			fallback_cages
			. append(
				{
					"cells": PackedInt32Array([idx]),
					"op": Types.Op.NONE,
					"target": fallback_sol[idx],
				}
			)
		)
	return PuzzleScript.create(n, fallback_cages, fallback_sol)


static func _build_latin_square(n: int, rng: RandomNumberGenerator) -> PackedInt32Array:
	var rows: Array[int] = []
	var cols: Array[int] = []
	var digits: Array[int] = []
	for i in range(n):
		rows.append(i)
		cols.append(i)
		digits.append(i + 1)
	_shuffle_int_array(rows, rng)
	_shuffle_int_array(cols, rng)
	_shuffle_int_array(digits, rng)

	var grid: PackedInt32Array = PackedInt32Array()
	grid.resize(n * n)
	for r in range(n):
		for c in range(n):
			var sym_idx: int = (rows[r] + cols[c]) % n
			grid[Types.index_of(r, c, n)] = digits[sym_idx]
	return grid


static func _partition_into_cages(
	n: int,
	max_cage: int,
	rng: RandomNumberGenerator,
	solution: PackedInt32Array,
	allowed_ops: Array[int],
) -> Array[Dictionary]:
	var total: int = n * n
	var assigned: PackedByteArray = PackedByteArray()
	assigned.resize(total)
	var cages: Array[Dictionary] = []

	var order: Array[int] = []
	for i in range(total):
		order.append(i)
	_shuffle_int_array(order, rng)

	var singles_used: int = 0
	var max_singles: int = 1 if n <= 5 else 2

	for start in order:
		if assigned[start] != 0:
			continue
		var target_len: int = _pick_target_cage_len(max_cage, singles_used < max_singles, rng)
		var cells: PackedInt32Array = PackedInt32Array([start])
		assigned[start] = 1

		while cells.size() < target_len:
			var neighbors: Array[int] = _unassigned_neighbors(cells, assigned, n)
			if neighbors.is_empty():
				break
			var next_cell: int = neighbors[rng.randi_range(0, neighbors.size() - 1)]
			cells.append(next_cell)
			assigned[next_cell] = 1

		if cells.size() == 1:
			singles_used += 1
		cages.append(_make_cage(cells, solution, allowed_ops, rng))

	return cages


static func _pick_target_cage_len(
	max_cage: int,
	allow_single: bool,
	rng: RandomNumberGenerator,
) -> int:
	var roll: float = rng.randf()
	if allow_single and roll < 0.08:
		return 1
	if roll < 0.56:
		return 2
	if max_cage >= 4 and roll > 0.82:
		return 4
	return mini(3, max_cage)


static func _unassigned_neighbors(
	cells: PackedInt32Array,
	assigned: PackedByteArray,
	n: int,
) -> Array[int]:
	var seen: Dictionary = {}
	var out: Array[int] = []
	var dirs: Array[Vector2i] = [
		Vector2i(1, 0),
		Vector2i(-1, 0),
		Vector2i(0, 1),
		Vector2i(0, -1),
	]
	for c in cells:
		var r: int = Types.row_of(c, n)
		var col: int = Types.col_of(c, n)
		for d in dirs:
			var nr: int = r + d.y
			var nc: int = col + d.x
			if nr < 0 or nr >= n or nc < 0 or nc >= n:
				continue
			var n_idx: int = Types.index_of(nr, nc, n)
			if assigned[n_idx] == 0 and not seen.has(n_idx):
				seen[n_idx] = true
				out.append(n_idx)
	return out


static func _make_cage(
	cells: PackedInt32Array,
	solution: PackedInt32Array,
	allowed_ops: Array[int],
	rng: RandomNumberGenerator,
) -> Dictionary:
	var sorted_cells: PackedInt32Array = cells.duplicate()
	sorted_cells.sort()
	if sorted_cells.size() == 1:
		return {
			"cells": sorted_cells,
			"op": Types.Op.NONE,
			"target": solution[sorted_cells[0]],
		}

	var candidates: Array[int] = []
	if sorted_cells.size() == 2:
		var a: int = solution[sorted_cells[0]]
		var b: int = solution[sorted_cells[1]]
		var hi: int = maxi(a, b)
		var lo: int = mini(a, b)
		if allowed_ops.has(Types.Op.DIV) and lo > 0 and hi % lo == 0 and hi != lo:
			candidates.append(Types.Op.DIV)
			candidates.append(Types.Op.DIV)
		if allowed_ops.has(Types.Op.SUB):
			candidates.append(Types.Op.SUB)
			candidates.append(Types.Op.SUB)
		if allowed_ops.has(Types.Op.MUL):
			candidates.append(Types.Op.MUL)
		if allowed_ops.has(Types.Op.ADD):
			candidates.append(Types.Op.ADD)
	else:
		if allowed_ops.has(Types.Op.MUL):
			candidates.append(Types.Op.MUL)
		if allowed_ops.has(Types.Op.ADD):
			candidates.append(Types.Op.ADD)
			candidates.append(Types.Op.ADD)

	var op: int = (
		candidates[rng.randi_range(0, candidates.size() - 1)]
		if not candidates.is_empty()
		else Types.Op.ADD
	)
	var target: int = PuzzleScript.evaluate_cage_from_values(solution, sorted_cells, op)
	return {"cells": sorted_cells, "op": op, "target": target}


static func _enforce_uniqueness(
	puzzle: PuzzleScript,
	solution: PackedInt32Array,
	allowed_ops: Array[int],
	rng: RandomNumberGenerator,
) -> bool:
	for _split in range(MAX_SPLITS_PER_ATTEMPT + 1):
		var res: Dictionary = Solver.solve(puzzle, 2, 50000)
		if bool(res["capped"]):
			return false
		var count: int = int(res["count"])
		if count == 1:
			return true
		if count != 2 or _split == MAX_SPLITS_PER_ATTEMPT:
			return false
		var sols: Array = res["solutions"] as Array
		var alt: PackedInt32Array = (
			sols[1] as PackedInt32Array if (sols[0] as PackedInt32Array) == solution else sols[0]
		)
		if not _split_differing_cage(puzzle, solution, alt, allowed_ops, rng):
			return false
	return false


static func _split_differing_cage(
	puzzle: PuzzleScript,
	solution: PackedInt32Array,
	alt: PackedInt32Array,
	allowed_ops: Array[int],
	rng: RandomNumberGenerator,
) -> bool:
	var candidate_cages: Array[int] = []
	for i in range(puzzle.cages.size()):
		var cells: PackedInt32Array = puzzle.cages[i]["cells"] as PackedInt32Array
		if cells.size() <= 1:
			continue
		for c in cells:
			if solution[c] != alt[c]:
				candidate_cages.append(i)
				break
	if candidate_cages.is_empty():
		return false

	var pick_idx: int = candidate_cages[rng.randi_range(0, candidate_cages.size() - 1)]
	var old_cells: PackedInt32Array = puzzle.cages[pick_idx]["cells"] as PackedInt32Array
	var diff_cells: Array[int] = []
	for c in old_cells:
		if solution[c] != alt[c]:
			diff_cells.append(c)
	_shuffle_int_array(diff_cells, rng)

	var chosen_peel: int = -1
	var kept: PackedInt32Array = PackedInt32Array()
	for cand in diff_cells:
		var trial: PackedInt32Array = PackedInt32Array()
		for c in old_cells:
			if c != cand:
				trial.append(c)
		if _is_contiguous(trial, puzzle.size):
			chosen_peel = cand
			kept = trial
			break
	if chosen_peel == -1:
		return false

	puzzle.cages[pick_idx] = _make_cage(kept, solution, allowed_ops, rng)
	puzzle.cages.append(_make_cage(PackedInt32Array([chosen_peel]), solution, allowed_ops, rng))
	puzzle.rebuild_index()
	return true


static func _is_contiguous(cells: PackedInt32Array, n: int) -> bool:
	if cells.size() <= 1:
		return true
	var lookup: Dictionary = {}
	for c in cells:
		lookup[c] = true
	var visited: Dictionary = {cells[0]: true}
	var queue: Array[int] = [cells[0]]
	while not queue.is_empty():
		var cur: int = queue.pop_back() as int
		var r: int = Types.row_of(cur, n)
		var col: int = Types.col_of(cur, n)
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var nr: int = r + d.y
			var nc: int = col + d.x
			if nr < 0 or nr >= n or nc < 0 or nc >= n:
				continue
			var n_idx: int = Types.index_of(nr, nc, n)
			if lookup.has(n_idx) and not visited.has(n_idx):
				visited[n_idx] = true
				queue.append(n_idx)
	return visited.size() == cells.size()


static func _shuffle_int_array(arr: Array[int], rng: RandomNumberGenerator) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: int = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp

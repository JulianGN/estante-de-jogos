extends RefCounted
## Gerador determinístico de campos minados No-Guess (RefCounted puro, sem class_name).

const Types = preload("res://games/minesweeper/logic/MinesweeperTypes.gd")
const Solver = preload("res://games/minesweeper/logic/MinesweeperSolver.gd")

const MAX_ATTEMPTS: int = 200


static func generate(
	cols: int,
	rows: int,
	mine_count: int,
	safe_click_idx: int,
	seed_value: int,
	max_attempts: int = MAX_ATTEMPTS,
) -> Dictionary:
	var total: int = cols * rows
	var neighbors: Array[PackedInt32Array] = Types.build_neighbor_table(cols, rows)
	var excluded: Dictionary = {safe_click_idx: true}
	if safe_click_idx >= 0 and safe_click_idx < total:
		for nbr in neighbors[safe_click_idx]:
			excluded[nbr] = true

	var eligible: Array[int] = []
	for idx in range(total):
		if not excluded.has(idx):
			eligible.append(idx)

	if mine_count > eligible.size():
		eligible.clear()
		for idx in range(total):
			if idx != safe_click_idx:
				eligible.append(idx)

	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_value if seed_value != 0 else 1

	var last_mines: PackedByteArray = PackedByteArray()
	var last_counts: PackedInt32Array = PackedInt32Array()
	var attempts_limit: int = maxi(1, max_attempts)

	for attempt in range(1, attempts_limit + 1):
		var candidate: PackedByteArray = _place_mines(total, eligible, mine_count, rng)
		var counts: PackedInt32Array = Types.compute_adjacent_counts(
			cols, rows, candidate, neighbors
		)
		last_mines = candidate
		last_counts = counts
		if Solver.is_solvable_without_guessing(
			cols, rows, candidate, counts, mine_count, safe_click_idx, neighbors
		):
			return {
				"mines": candidate,
				"counts": counts,
				"no_guess": true,
				"attempts": attempt,
			}

	return {
		"mines": last_mines,
		"counts": last_counts,
		"no_guess": false,
		"attempts": attempts_limit,
	}


static func _place_mines(
	total: int, eligible: Array[int], mine_count: int, rng: RandomNumberGenerator
) -> PackedByteArray:
	var pool: Array[int] = eligible.duplicate()
	var count: int = mini(mine_count, pool.size())
	for i in range(count):
		var swap_idx: int = rng.randi_range(i, pool.size() - 1)
		var tmp: int = pool[i]
		pool[i] = pool[swap_idx]
		pool[swap_idx] = tmp

	var mines: PackedByteArray = PackedByteArray()
	var err: Error = mines.resize(total)
	if err != OK:
		return PackedByteArray()
	mines.fill(0)
	for i in range(count):
		mines[pool[i]] = 1
	return mines

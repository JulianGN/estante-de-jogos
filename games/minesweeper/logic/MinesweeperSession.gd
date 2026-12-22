extends RefCounted
## Estado e controle de sessão do Campo Minado No-Guess (RefCounted puro, sem class_name).

const Types = preload("res://games/minesweeper/logic/MinesweeperTypes.gd")
const Solver = preload("res://games/minesweeper/logic/MinesweeperSolver.gd")
const Generator = preload("res://games/minesweeper/logic/MinesweeperGenerator.gd")

var difficulty: CoreTypes.Difficulty = CoreTypes.Difficulty.MEDIUM
var cols: int = 10
var rows: int = 14
var mine_count: int = 26
var max_hints: int = 2
var seed_value: int = 1
var generated: bool = false
var mines: PackedByteArray = PackedByteArray()
var counts: PackedInt32Array = PackedInt32Array()
var revealed: PackedByteArray = PackedByteArray()
var flagged: PackedByteArray = PackedByteArray()
var revealed_safe_count: int = 0
var flags_count: int = 0
var hints_used: int = 0
var exploded_index: int = -1
var last_hint_index: int = -1
var elapsed_seconds: int = 0
var status: int = Types.MatchStatus.PLAYING
var result_reported: bool = false

var _neighbors: Array[PackedInt32Array] = []


static func create(p_difficulty: CoreTypes.Difficulty, p_seed: int = 0) -> RefCounted:
	var session: RefCounted = new()
	var used_seed: int = p_seed
	if used_seed == 0:
		var temp_rng: RandomNumberGenerator = RandomNumberGenerator.new()
		temp_rng.randomize()
		used_seed = int(temp_rng.randi())
		if used_seed == 0:
			used_seed = 1

	var cfg: Dictionary = Types.config_for(p_difficulty)
	var c: int = int(cfg["cols"])
	var r: int = int(cfg["rows"])
	var total: int = c * r

	session.set("difficulty", p_difficulty)
	session.set("cols", c)
	session.set("rows", r)
	session.set("mine_count", int(cfg["mines"]))
	session.set("max_hints", int(cfg["max_hints"]))
	session.set("seed_value", used_seed)
	session.set("generated", false)
	session.set("mines", _alloc_bytes(total))
	session.set("counts", _alloc_ints(total))
	session.set("revealed", _alloc_bytes(total))
	session.set("flagged", _alloc_bytes(total))
	session.set("_neighbors", Types.build_neighbor_table(c, r))
	return session


static func create_from_mines(
	p_difficulty: CoreTypes.Difficulty, custom_mines: PackedByteArray, p_seed: int = 1
) -> RefCounted:
	var session: RefCounted = create(p_difficulty, p_seed)
	var c: int = int(session.get("cols"))
	var r: int = int(session.get("rows"))
	var total: int = c * r
	if custom_mines.size() == total:
		var mine_total: int = 0
		for b in custom_mines:
			if b == 1:
				mine_total += 1
		var neighbors: Array[PackedInt32Array] = (
			session.get("_neighbors") as Array[PackedInt32Array]
		)
		session.set("mines", custom_mines.duplicate())
		session.set("mine_count", mine_total)
		session.set("counts", Types.compute_adjacent_counts(c, r, custom_mines, neighbors))
		session.set("generated", true)
	return session


func reveal(index: int) -> Dictionary:
	var noop: Dictionary = {
		"changed": false,
		"opened_cells": [] as Array[int],
		"exploded": false,
		"status": status,
	}
	if is_game_over() or not _is_valid_index(index):
		return noop

	if not generated:
		var gen: Dictionary = Generator.generate(cols, rows, mine_count, index, seed_value)
		mines = gen["mines"] as PackedByteArray
		counts = gen["counts"] as PackedInt32Array
		generated = true

	if flagged[index] == 1:
		return noop

	var opened_cells: Array[int] = []
	if revealed[index] == 1:
		return _chord_cell(index)

	_open_cell_or_flood(index, opened_cells)
	if is_lost():
		return {
			"changed": true,
			"opened_cells": opened_cells,
			"exploded": true,
			"status": status,
		}

	_check_victory()
	return {
		"changed": not opened_cells.is_empty(),
		"opened_cells": opened_cells,
		"exploded": false,
		"status": status,
	}


func toggle_flag(index: int) -> Dictionary:
	if not generated or is_game_over() or not _is_valid_index(index) or revealed[index] == 1:
		return {"changed": false, "flagged": false}
	if flagged[index] == 1:
		flagged[index] = 0
		flags_count = maxi(0, flags_count - 1)
		return {"changed": true, "flagged": false}
	flagged[index] = 1
	flags_count += 1
	return {"changed": true, "flagged": true}


func can_use_hint() -> bool:
	return generated and not is_game_over() and hints_used < max_hints


func find_coach_hint() -> Dictionary:
	return Solver.find_hint(cols, rows, mines, counts, revealed, flagged, mine_count, _neighbors)


func use_hint() -> Dictionary:
	if not can_use_hint():
		return {"used": false}
	var hint: Dictionary = Solver.find_hint(
		cols, rows, mines, counts, revealed, flagged, mine_count, _neighbors
	)
	if not bool(hint.get("found", false)):
		return {"used": false}

	var idx: int = int(hint["index"])
	var action: String = str(hint["action"])
	hints_used += 1
	last_hint_index = idx
	if action == "unflag":
		if flagged[idx] == 1:
			flagged[idx] = 0
			flags_count = maxi(0, flags_count - 1)
	elif action == "flag":
		if flagged[idx] == 0:
			flagged[idx] = 1
			flags_count += 1
	elif action == "reveal":
		_consume_dict(reveal(idx))

	return {
		"used": true,
		"index": idx,
		"action": action,
		"reason": str(hint["reason"]),
		"status": status,
	}


func remaining_mines() -> int:
	return mine_count - flags_count


func count_adjacent_flags(index: int) -> int:
	if not _is_valid_index(index):
		return 0
	var adj: int = 0
	for nbr in _neighbors[index]:
		if flagged[nbr] == 1:
			adj += 1
	return adj


func has_progress() -> bool:
	return generated and (revealed_safe_count > 0 or flags_count > 0)


func is_won() -> bool:
	return status == Types.MatchStatus.WON


func is_lost() -> bool:
	return status == Types.MatchStatus.LOST


func is_game_over() -> bool:
	return status != Types.MatchStatus.PLAYING


func to_dict() -> Dictionary:
	return {
		"version": Types.SAVE_VERSION,
		"difficulty": CoreTypes.difficulty_to_key(difficulty),
		"cols": cols,
		"rows": rows,
		"mine_count": mine_count,
		"seed": seed_value,
		"generated": generated,
		"mines": _bytes_to_array(mines),
		"revealed": _bytes_to_array(revealed),
		"flagged": _bytes_to_array(flagged),
		"hints_used": hints_used,
		"exploded_index": exploded_index,
		"elapsed_seconds": elapsed_seconds,
		"result_reported": result_reported,
	}


static func from_dict(raw: Dictionary) -> RefCounted:
	if int(raw.get("version", 0)) != Types.SAVE_VERSION:
		return null
	var diff: CoreTypes.Difficulty = CoreTypes.difficulty_from_key(
		str(raw.get("difficulty", "medium"))
	)
	var cfg: Dictionary = Types.config_for(diff)
	var c: int = int(cfg["cols"])
	var r: int = int(cfg["rows"])
	if int(raw.get("cols", 0)) != c or int(raw.get("rows", 0)) != r:
		return null

	var total: int = c * r
	var parsed_mines: PackedByteArray = _parse_bytes(raw.get("mines", []), total)
	var parsed_rev: PackedByteArray = _parse_bytes(raw.get("revealed", []), total)
	var parsed_flag: PackedByteArray = _parse_bytes(raw.get("flagged", []), total)
	if parsed_mines.is_empty() or parsed_rev.is_empty() or parsed_flag.is_empty():
		return null

	var session: RefCounted = create(diff, int(raw.get("seed", 1)))
	var gen_flag: bool = bool(raw.get("generated", false))
	var neighbors: Array[PackedInt32Array] = session.get("_neighbors") as Array[PackedInt32Array]
	session.set("generated", gen_flag)
	session.set("mines", parsed_mines)
	if gen_flag:
		session.set("counts", Types.compute_adjacent_counts(c, r, parsed_mines, neighbors))
	session.set("revealed", parsed_rev)
	session.set("flagged", parsed_flag)
	session.set("hints_used", maxi(0, int(raw.get("hints_used", 0))))
	session.set("exploded_index", int(raw.get("exploded_index", -1)))
	session.set("elapsed_seconds", maxi(0, int(raw.get("elapsed_seconds", 0))))
	session.set("result_reported", bool(raw.get("result_reported", false)))
	session.call("_recompute_counters_and_status")
	return session


func _chord_cell(index: int) -> Dictionary:
	var noop: Dictionary = {
		"changed": false,
		"opened_cells": [] as Array[int],
		"exploded": false,
		"status": status,
	}
	if counts[index] <= 0 or count_adjacent_flags(index) != counts[index]:
		return noop
	var opened_cells: Array[int] = []
	for nbr in _neighbors[index]:
		if revealed[nbr] == 0 and flagged[nbr] == 0:
			_open_cell_or_flood(nbr, opened_cells)
			if is_lost():
				return {
					"changed": true,
					"opened_cells": opened_cells,
					"exploded": true,
					"status": status,
				}
	_check_victory()
	return {
		"changed": not opened_cells.is_empty(),
		"opened_cells": opened_cells,
		"exploded": false,
		"status": status,
	}


func _open_cell_or_flood(start_idx: int, opened_cells: Array[int]) -> void:
	if mines[start_idx] == 1:
		revealed[start_idx] = 1
		exploded_index = start_idx
		status = Types.MatchStatus.LOST
		return
	var queue: Array[int] = [start_idx]
	while not queue.is_empty():
		var cur: int = queue.pop_back()
		if revealed[cur] == 1 or flagged[cur] == 1 or mines[cur] == 1:
			continue
		revealed[cur] = 1
		revealed_safe_count += 1
		opened_cells.append(cur)
		if counts[cur] == 0:
			for nbr in _neighbors[cur]:
				if revealed[nbr] == 0 and flagged[nbr] == 0 and mines[nbr] == 0:
					queue.append(nbr)


func _check_victory() -> void:
	if is_lost() or not generated:
		return
	var total_safe: int = (cols * rows) - mine_count
	if revealed_safe_count >= total_safe:
		status = Types.MatchStatus.WON
		for i in range(mines.size()):
			if mines[i] == 1 and flagged[i] == 0:
				flagged[i] = 1
				flags_count += 1


func _recompute_counters_and_status() -> void:
	var rev_safe: int = 0
	var f_count: int = 0
	var hit_mine: int = -1
	for i in range(mines.size()):
		if flagged[i] == 1:
			f_count += 1
		if revealed[i] == 1:
			if mines[i] == 1:
				hit_mine = i
			else:
				rev_safe += 1
	revealed_safe_count = rev_safe
	flags_count = f_count
	if hit_mine != -1 or exploded_index != -1:
		status = Types.MatchStatus.LOST
		return
	status = Types.MatchStatus.PLAYING
	_check_victory()


func _is_valid_index(index: int) -> bool:
	return index >= 0 and index < (cols * rows)


static func _alloc_bytes(total: int) -> PackedByteArray:
	var arr: PackedByteArray = PackedByteArray()
	var err: Error = arr.resize(total)
	if err != OK:
		return PackedByteArray()
	arr.fill(0)
	return arr


static func _alloc_ints(total: int) -> PackedInt32Array:
	var arr: PackedInt32Array = PackedInt32Array()
	var err: Error = arr.resize(total)
	if err != OK:
		return PackedInt32Array()
	arr.fill(0)
	return arr


static func _bytes_to_array(bytes: PackedByteArray) -> Array[int]:
	var arr: Array[int] = []
	for b in bytes:
		arr.append(b)
	return arr


static func _parse_bytes(raw_val: Variant, total: int) -> PackedByteArray:
	if not raw_val is Array:
		return PackedByteArray()
	var arr: Array = raw_val as Array
	if arr.size() != total:
		return PackedByteArray()
	var out: PackedByteArray = PackedByteArray()
	var err: Error = out.resize(total)
	if err != OK:
		return PackedByteArray()
	for i in range(total):
		var v: int = int(arr[i])
		if v != 0 and v != 1:
			return PackedByteArray()
		out[i] = v
	return out


func _consume_dict(_d: Dictionary) -> void:
	pass

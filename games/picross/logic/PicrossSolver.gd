extends RefCounted
## Resolvedor lógico de Picross (Line Solver DP O(L*k) + contagem de soluções + dicas).

const Types = preload("res://games/picross/logic/PicrossTypes.gd")

const UNKNOWN: int = -1
const EMPTY_VAL: int = 0
const FILLED_VAL: int = 1


static func deduce_line(state: PackedInt32Array, clues: PackedInt32Array) -> Dictionary:
	var length: int = state.size()
	var is_zero_clue: bool = clues.is_empty() or (clues.size() == 1 and clues[0] == 0)
	if is_zero_clue:
		return _deduce_empty_line(state)

	var k: int = clues.size()
	var prefix_ones: PackedInt32Array = PackedInt32Array()
	var prefix_zeros: PackedInt32Array = PackedInt32Array()
	prefix_ones.resize(length + 1)
	prefix_zeros.resize(length + 1)
	for i: int in range(length):
		prefix_ones[i + 1] = prefix_ones[i] + (1 if state[i] == FILLED_VAL else 0)
		prefix_zeros[i + 1] = prefix_zeros[i] + (1 if state[i] == EMPTY_VAL else 0)

	var can_prefix: Array = _compute_prefix_dp(state, clues, prefix_ones, prefix_zeros, length, k)
	if not bool(can_prefix[k][length]):
		return {"valid": false, "changed": false, "state": state.duplicate()}

	var can_suffix: Array = _compute_suffix_dp(state, clues, prefix_ones, prefix_zeros, length, k)
	return _collect_deductions(
		state,
		clues,
		prefix_ones,
		prefix_zeros,
		can_prefix,
		can_suffix,
		length,
		k,
	)


static func solve_logic(
	puzzle: Variant,
	initial_grid: PackedInt32Array = PackedInt32Array(),
) -> Dictionary:
	if puzzle == null:
		return {"valid": false, "solved": false, "unknowns": 0, "grid": PackedInt32Array()}

	var w: int = int(puzzle.width)
	var h: int = int(puzzle.height)
	var grid: PackedInt32Array = _init_grid(w * h, initial_grid)

	var in_row_q: PackedByteArray = PackedByteArray()
	var in_col_q: PackedByteArray = PackedByteArray()
	in_row_q.resize(h)
	in_col_q.resize(w)
	in_row_q.fill(1)
	in_col_q.fill(1)

	var row_q: PackedInt32Array = PackedInt32Array()
	var col_q: PackedInt32Array = PackedInt32Array()
	for r: int in range(h):
		row_q.append(r)
	for c: int in range(w):
		col_q.append(c)

	var row_head: int = 0
	var col_head: int = 0
	while row_head < row_q.size() or col_head < col_q.size():
		while row_head < row_q.size():
			var r: int = row_q[row_head]
			row_head += 1
			in_row_q[r] = 0
			var line: PackedInt32Array = _get_row(grid, w, r)
			var res: Dictionary = deduce_line(line, puzzle.row_clues[r])
			if not bool(res["valid"]):
				return {"valid": false, "solved": false, "unknowns": 0, "grid": grid}
			if bool(res["changed"]):
				var new_line: PackedInt32Array = res["state"] as PackedInt32Array
				for c: int in range(w):
					if grid[r * w + c] != new_line[c]:
						grid[r * w + c] = new_line[c]
						if in_col_q[c] == 0:
							in_col_q[c] = 1
							col_q.append(c)

		while col_head < col_q.size():
			var c: int = col_q[col_head]
			col_head += 1
			in_col_q[c] = 0
			var line: PackedInt32Array = _get_col(grid, w, h, c)
			var res: Dictionary = deduce_line(line, puzzle.col_clues[c])
			if not bool(res["valid"]):
				return {"valid": false, "solved": false, "unknowns": 0, "grid": grid}
			if bool(res["changed"]):
				var new_line: PackedInt32Array = res["state"] as PackedInt32Array
				for r: int in range(h):
					if grid[r * w + c] != new_line[r]:
						grid[r * w + c] = new_line[r]
						if in_row_q[r] == 0:
							in_row_q[r] = 1
							row_q.append(r)

	var unknowns: int = _count_unknowns(grid)
	return {"valid": true, "solved": unknowns == 0, "unknowns": unknowns, "grid": grid}


static func count_solutions(puzzle: Variant, limit: int = 2) -> int:
	if puzzle == null or limit <= 0:
		return 0
	var base: Dictionary = solve_logic(puzzle)
	if not bool(base["valid"]):
		return 0
	if bool(base["solved"]):
		return 1
	return _dfs_count(puzzle, base["grid"] as PackedInt32Array, limit)


static func is_uniquely_solvable(puzzle: Variant, require_pure_logic: bool = true) -> bool:
	if puzzle == null:
		return false
	if require_pure_logic:
		var res: Dictionary = solve_logic(puzzle)
		return bool(res["valid"]) and bool(res["solved"])
	return count_solutions(puzzle, 2) == 1


static func find_hint(puzzle: Variant, board: PackedByteArray, rule_mode: int) -> Dictionary:
	if puzzle == null or board.size() != int(puzzle.width) * int(puzzle.height):
		return {"found": false}

	if rule_mode == Types.RuleMode.FREE:
		var err_hint: Dictionary = _find_free_mode_error_hint(puzzle, board)
		if bool(err_hint.get("found", false)):
			return err_hint

	var w: int = int(puzzle.width)
	var h: int = int(puzzle.height)
	var grid: PackedInt32Array = _board_to_solver_grid(board)

	var row_hint: Dictionary = _scan_rows_for_hint(puzzle, grid, w, h)
	if bool(row_hint.get("found", false)):
		return row_hint

	var col_hint: Dictionary = _scan_cols_for_hint(puzzle, grid, w, h)
	if bool(col_hint.get("found", false)):
		return col_hint

	return _reveal_fallback_hint(puzzle, board, w, h)


static func _deduce_empty_line(state: PackedInt32Array) -> Dictionary:
	var out: PackedInt32Array = state.duplicate()
	var changed: bool = false
	for i: int in range(out.size()):
		if out[i] == FILLED_VAL:
			return {"valid": false, "changed": false, "state": state.duplicate()}
		if out[i] == UNKNOWN:
			out[i] = EMPTY_VAL
			changed = true
	return {"valid": true, "changed": changed, "state": out}


static func _compute_prefix_dp(
	state: PackedInt32Array,
	clues: PackedInt32Array,
	prefix_ones: PackedInt32Array,
	prefix_zeros: PackedInt32Array,
	length: int,
	k: int,
) -> Array:
	var dp: Array = []
	for j: int in range(k + 1):
		var row: PackedByteArray = PackedByteArray()
		row.resize(length + 1)
		dp.append(row)

	var base_dp: PackedByteArray = dp[0] as PackedByteArray
	base_dp[0] = 1
	for i: int in range(1, length + 1):
		if state[i - 1] != FILLED_VAL and base_dp[i - 1] == 1:
			base_dp[i] = 1
	dp[0] = base_dp

	for j: int in range(1, k + 1):
		var run_len: int = clues[j - 1]
		var prev_dp: PackedByteArray = dp[j - 1] as PackedByteArray
		var cur_dp: PackedByteArray = dp[j] as PackedByteArray
		for i: int in range(1, length + 1):
			var can_place: bool = false
			if state[i - 1] != FILLED_VAL and cur_dp[i - 1] == 1:
				can_place = true
			if not can_place and i >= run_len:
				var start: int = i - run_len
				var no_zeros: bool = prefix_zeros[i] - prefix_zeros[start] == 0
				if no_zeros:
					if j == 1:
						can_place = prefix_ones[start] == 0
					elif start >= 1 and state[start - 1] != FILLED_VAL:
						can_place = prev_dp[start - 1] == 1
			if can_place:
				cur_dp[i] = 1
		dp[j] = cur_dp
	return dp


static func _compute_suffix_dp(
	state: PackedInt32Array,
	clues: PackedInt32Array,
	prefix_ones: PackedInt32Array,
	prefix_zeros: PackedInt32Array,
	length: int,
	k: int,
) -> Array:
	var dp: Array = []
	for j: int in range(k + 1):
		var row: PackedByteArray = PackedByteArray()
		row.resize(length + 1)
		dp.append(row)

	var base_dp: PackedByteArray = dp[k] as PackedByteArray
	base_dp[length] = 1
	for i: int in range(length - 1, -1, -1):
		if state[i] != FILLED_VAL and base_dp[i + 1] == 1:
			base_dp[i] = 1
	dp[k] = base_dp

	for j: int in range(k - 1, -1, -1):
		var run_len: int = clues[j]
		var next_dp: PackedByteArray = dp[j + 1] as PackedByteArray
		var cur_dp: PackedByteArray = dp[j] as PackedByteArray
		for i: int in range(length - 1, -1, -1):
			var can_place: bool = false
			if state[i] != FILLED_VAL and cur_dp[i + 1] == 1:
				can_place = true
			if not can_place and i + run_len <= length:
				var end_pos: int = i + run_len
				var no_zeros: bool = prefix_zeros[end_pos] - prefix_zeros[i] == 0
				if no_zeros:
					if j == k - 1:
						can_place = prefix_ones[length] - prefix_ones[end_pos] == 0
					elif end_pos < length and state[end_pos] != FILLED_VAL:
						can_place = next_dp[end_pos + 1] == 1
			if can_place:
				cur_dp[i] = 1
		dp[j] = cur_dp
	return dp


static func _collect_deductions(
	state: PackedInt32Array,
	clues: PackedInt32Array,
	prefix_ones: PackedInt32Array,
	prefix_zeros: PackedInt32Array,
	can_prefix: Array,
	can_suffix: Array,
	length: int,
	k: int,
) -> Dictionary:
	var can_be_zero: PackedByteArray = PackedByteArray()
	var fill_diff: PackedInt32Array = PackedInt32Array()
	can_be_zero.resize(length)
	fill_diff.resize(length + 1)

	for i: int in range(length):
		if state[i] == FILLED_VAL:
			continue
		for j: int in range(k + 1):
			var p_ok: bool = (can_prefix[j] as PackedByteArray)[i] == 1
			var s_ok: bool = (can_suffix[j] as PackedByteArray)[i + 1] == 1
			if p_ok and s_ok:
				can_be_zero[i] = 1
				break

	for j: int in range(k):
		var run_len: int = clues[j]
		var prev_dp: PackedByteArray = can_prefix[j] as PackedByteArray
		var next_dp: PackedByteArray = can_suffix[j + 1] as PackedByteArray
		for start: int in range(length - run_len + 1):
			var end_pos: int = start + run_len
			if prefix_zeros[end_pos] - prefix_zeros[start] != 0:
				continue
			var left_ok: bool = false
			if j == 0:
				left_ok = prefix_ones[start] == 0
			elif start >= 1 and state[start - 1] != FILLED_VAL:
				left_ok = prev_dp[start - 1] == 1
			if not left_ok:
				continue
			var right_ok: bool = false
			if j == k - 1:
				right_ok = prefix_ones[length] - prefix_ones[end_pos] == 0
			elif end_pos < length and state[end_pos] != FILLED_VAL:
				right_ok = next_dp[end_pos + 1] == 1
			if right_ok:
				fill_diff[start] += 1
				fill_diff[end_pos] -= 1

	var out: PackedInt32Array = state.duplicate()
	var changed: bool = false
	var active_fills: int = 0
	for i: int in range(length):
		active_fills += fill_diff[i]
		var can_zero: bool = can_be_zero[i] == 1
		var can_one: bool = active_fills > 0
		if not can_zero and not can_one:
			return {"valid": false, "changed": false, "state": state.duplicate()}
		if out[i] == UNKNOWN:
			if can_one and not can_zero:
				out[i] = FILLED_VAL
				changed = true
			elif can_zero and not can_one:
				out[i] = EMPTY_VAL
				changed = true

	return {"valid": true, "changed": changed, "state": out}


static func _init_grid(total: int, initial_grid: PackedInt32Array) -> PackedInt32Array:
	if initial_grid.size() == total:
		return initial_grid.duplicate()
	var grid: PackedInt32Array = PackedInt32Array()
	grid.resize(total)
	grid.fill(UNKNOWN)
	return grid


static func _get_row(grid: PackedInt32Array, w: int, row: int) -> PackedInt32Array:
	var line: PackedInt32Array = PackedInt32Array()
	line.resize(w)
	var offset: int = row * w
	for c: int in range(w):
		line[c] = grid[offset + c]
	return line


static func _get_col(grid: PackedInt32Array, w: int, h: int, col: int) -> PackedInt32Array:
	var line: PackedInt32Array = PackedInt32Array()
	line.resize(h)
	for r: int in range(h):
		line[r] = grid[r * w + col]
	return line


static func _count_unknowns(grid: PackedInt32Array) -> int:
	var count: int = 0
	for v: int in grid:
		if v == UNKNOWN:
			count += 1
	return count


static func _dfs_count(puzzle: Variant, grid: PackedInt32Array, limit: int) -> int:
	var pick: int = _pick_branch_cell(grid, int(puzzle.width), int(puzzle.height))
	if pick == -1:
		return 1

	var found: int = 0
	for candidate: int in [FILLED_VAL, EMPTY_VAL]:
		var next_grid: PackedInt32Array = grid.duplicate()
		next_grid[pick] = candidate
		var res: Dictionary = solve_logic(puzzle, next_grid)
		if not bool(res["valid"]):
			continue
		if bool(res["solved"]):
			found += 1
		else:
			found += _dfs_count(puzzle, res["grid"] as PackedInt32Array, limit - found)
		if found >= limit:
			return found
	return found


static func _pick_branch_cell(grid: PackedInt32Array, w: int, h: int) -> int:
	var best_idx: int = -1
	var best_unknowns: int = w + 1
	for r: int in range(h):
		var unknowns: int = 0
		var first_idx: int = -1
		for c: int in range(w):
			var idx: int = r * w + c
			if grid[idx] == UNKNOWN:
				unknowns += 1
				if first_idx == -1:
					first_idx = idx
		if unknowns > 0 and unknowns < best_unknowns:
			best_unknowns = unknowns
			best_idx = first_idx
			if best_unknowns == 1:
				return best_idx
	return best_idx


static func _board_to_solver_grid(board: PackedByteArray) -> PackedInt32Array:
	var grid: PackedInt32Array = PackedInt32Array()
	grid.resize(board.size())
	for i: int in range(board.size()):
		match board[i]:
			Types.CellState.FILLED:
				grid[i] = FILLED_VAL
			Types.CellState.CROSSED:
				grid[i] = EMPTY_VAL
			_:
				grid[i] = UNKNOWN
	return grid


static func _find_free_mode_error_hint(puzzle: Variant, board: PackedByteArray) -> Dictionary:
	var w: int = int(puzzle.width)
	var h: int = int(puzzle.height)
	for r: int in range(h):
		for c: int in range(w):
			var idx: int = r * w + c
			var cell: int = board[idx]
			var sol: int = puzzle.get_cell(r, c)
			if cell == Types.CellState.FILLED and sol == 0:
				return {
					"found": true,
					"kind": "fix_error",
					"row": r,
					"col": c,
					"expected_state": Types.CellState.CROSSED,
					"is_row": true,
					"line_index": r,
				}
	return {"found": false}


static func _scan_rows_for_hint(
	puzzle: Variant,
	grid: PackedInt32Array,
	w: int,
	h: int,
) -> Dictionary:
	var cross_candidate: Dictionary = {}
	for r: int in range(h):
		var line: PackedInt32Array = _get_row(grid, w, r)
		var res: Dictionary = deduce_line(line, puzzle.row_clues[r])
		if not bool(res["valid"]) or not bool(res["changed"]):
			continue
		var next_line: PackedInt32Array = res["state"] as PackedInt32Array
		for c: int in range(w):
			if line[c] == UNKNOWN and next_line[c] == FILLED_VAL:
				return {
					"found": true,
					"kind": "deduction",
					"row": r,
					"col": c,
					"expected_state": Types.CellState.FILLED,
					"is_row": true,
					"line_index": r,
				}
			if cross_candidate.is_empty() and line[c] == UNKNOWN and next_line[c] == EMPTY_VAL:
				cross_candidate = {
					"found": true,
					"kind": "deduction",
					"row": r,
					"col": c,
					"expected_state": Types.CellState.CROSSED,
					"is_row": true,
					"line_index": r,
				}
	return cross_candidate if not cross_candidate.is_empty() else {"found": false}


static func _scan_cols_for_hint(
	puzzle: Variant,
	grid: PackedInt32Array,
	w: int,
	h: int,
) -> Dictionary:
	var cross_candidate: Dictionary = {}
	for c: int in range(w):
		var line: PackedInt32Array = _get_col(grid, w, h, c)
		var res: Dictionary = deduce_line(line, puzzle.col_clues[c])
		if not bool(res["valid"]) or not bool(res["changed"]):
			continue
		var next_line: PackedInt32Array = res["state"] as PackedInt32Array
		for r: int in range(h):
			if line[r] == UNKNOWN and next_line[r] == FILLED_VAL:
				return {
					"found": true,
					"kind": "deduction",
					"row": r,
					"col": c,
					"expected_state": Types.CellState.FILLED,
					"is_row": false,
					"line_index": c,
				}
			if cross_candidate.is_empty() and line[r] == UNKNOWN and next_line[r] == EMPTY_VAL:
				cross_candidate = {
					"found": true,
					"kind": "deduction",
					"row": r,
					"col": c,
					"expected_state": Types.CellState.CROSSED,
					"is_row": false,
					"line_index": c,
				}
	return cross_candidate if not cross_candidate.is_empty() else {"found": false}


static func _reveal_fallback_hint(
	puzzle: Variant,
	board: PackedByteArray,
	w: int,
	h: int,
) -> Dictionary:
	for r: int in range(h):
		for c: int in range(w):
			var idx: int = r * w + c
			if board[idx] == Types.CellState.EMPTY and puzzle.get_cell(r, c) == 1:
				return {
					"found": true,
					"kind": "reveal",
					"row": r,
					"col": c,
					"expected_state": Types.CellState.FILLED,
					"is_row": true,
					"line_index": r,
				}
	for r: int in range(h):
		for c: int in range(w):
			var idx: int = r * w + c
			if board[idx] == Types.CellState.EMPTY:
				var exp_state: int = (
					Types.CellState.FILLED
					if puzzle.get_cell(r, c) == 1
					else Types.CellState.CROSSED
				)
				return {
					"found": true,
					"kind": "reveal",
					"row": r,
					"col": c,
					"expected_state": exp_state,
					"is_row": true,
					"line_index": r,
				}
	return {"found": false}

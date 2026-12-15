extends RefCounted
## Motor dedutivo em camadas para Campo Minado No-Guess e geração de dicas (sem class_name).

const MAX_BACKTRACK_VARS: int = 14
const MAX_BACKTRACK_SOLUTIONS: int = 1024


static func is_solvable_without_guessing(
	cols: int,
	rows: int,
	mines: PackedByteArray,
	counts: PackedInt32Array,
	total_mines: int,
	first_click_idx: int,
	neighbors: Array[PackedInt32Array],
) -> bool:
	var total: int = cols * rows
	if first_click_idx < 0 or first_click_idx >= total or mines[first_click_idx] == 1:
		return false

	var opened: PackedByteArray = _alloc_bytes(total)
	var known_mines: PackedByteArray = _alloc_bytes(total)
	var state: Dictionary = {
		"opened_count": 0,
		"known_mine_count": 0,
	}
	_flood_open(first_click_idx, counts, opened, known_mines, neighbors, state)

	var safe_total: int = total - total_mines
	while int(state["opened_count"]) < safe_total:
		var step: Dictionary = _next_deduction_step(
			total, counts, opened, known_mines, total_mines, neighbors, true
		)
		var safe_cells: Array[int] = step["safe"] as Array[int]
		var mine_cells: Array[int] = step["mines"] as Array[int]
		if safe_cells.is_empty() and mine_cells.is_empty():
			return false

		for m_idx in mine_cells:
			if known_mines[m_idx] == 0 and opened[m_idx] == 0:
				known_mines[m_idx] = 1
				state["known_mine_count"] = int(state["known_mine_count"]) + 1
		for s_idx in safe_cells:
			if opened[s_idx] == 0 and known_mines[s_idx] == 0:
				_flood_open(s_idx, counts, opened, known_mines, neighbors, state)

	return int(state["opened_count"]) == safe_total


static func find_hint(
	cols: int,
	rows: int,
	mines: PackedByteArray,
	counts: PackedInt32Array,
	revealed: PackedByteArray,
	flagged: PackedByteArray,
	total_mines: int,
	neighbors: Array[PackedInt32Array],
) -> Dictionary:
	var total: int = cols * rows
	for idx in range(total):
		if flagged[idx] == 1 and mines[idx] == 0:
			return {
				"found": true,
				"index": idx,
				"action": "unflag",
				"reason": "Bandeira incorreta: esta casa é segura.",
			}

	var step: Dictionary = _next_deduction_step(
		total, counts, revealed, flagged, total_mines, neighbors, false
	)
	var safe_cells: Array[int] = step["safe"] as Array[int]
	if not safe_cells.is_empty():
		return {
			"found": true,
			"index": safe_cells[0],
			"action": "reveal",
			"reason": str(step.get("reason_safe", "Dedução lógica: esta casa é segura.")),
		}

	var mine_cells: Array[int] = step["mines"] as Array[int]
	if not mine_cells.is_empty():
		return {
			"found": true,
			"index": mine_cells[0],
			"action": "flag",
			"reason": str(step.get("reason_mine", "Dedução lógica: há uma mina aqui.")),
		}

	return {"found": false, "index": -1, "action": "", "reason": ""}


static func _next_deduction_step(
	total: int,
	counts: PackedInt32Array,
	opened: PackedByteArray,
	flagged: PackedByteArray,
	total_mines: int,
	neighbors: Array[PackedInt32Array],
	collect_all: bool,
) -> Dictionary:
	var constraints: Array[Dictionary] = _collect_constraints(
		total, counts, opened, flagged, neighbors
	)

	var single: Dictionary = _apply_single_cell(constraints, collect_all)
	if (
		not (single["safe"] as Array[int]).is_empty()
		or not (single["mines"] as Array[int]).is_empty()
	):
		return single

	var subset: Dictionary = _apply_subset_pairs(constraints, collect_all)
	if (
		not (subset["safe"] as Array[int]).is_empty()
		or not (subset["mines"] as Array[int]).is_empty()
	):
		return subset

	var global_step: Dictionary = _apply_global_mine_count(total, opened, flagged, total_mines)
	if (
		not (global_step["safe"] as Array[int]).is_empty()
		or not (global_step["mines"] as Array[int]).is_empty()
	):
		return global_step

	return _apply_local_backtracking(total, opened, flagged, total_mines, constraints)


static func _collect_constraints(
	total: int,
	counts: PackedInt32Array,
	opened: PackedByteArray,
	flagged: PackedByteArray,
	neighbors: Array[PackedInt32Array],
) -> Array[Dictionary]:
	var constraints: Array[Dictionary] = []
	for idx in range(total):
		if opened[idx] == 0 or counts[idx] <= 0:
			continue
		var adj_flags: int = 0
		var unknowns: Array[int] = []
		for nbr in neighbors[idx]:
			if flagged[nbr] == 1:
				adj_flags += 1
			elif opened[nbr] == 0:
				unknowns.append(nbr)
		if unknowns.is_empty():
			continue
		var rem: int = counts[idx] - adj_flags
		if rem < 0:
			continue
		constraints.append({"cell": idx, "rem": rem, "unknowns": unknowns})
	return constraints


static func _apply_single_cell(constraints: Array[Dictionary], collect_all: bool) -> Dictionary:
	var safe_set: Dictionary = {}
	var mine_set: Dictionary = {}
	for item in constraints:
		var rem: int = int(item["rem"])
		var unknowns: Array[int] = item["unknowns"] as Array[int]
		if rem == 0:
			for u in unknowns:
				safe_set[u] = true
				if not collect_all:
					break
		elif rem == unknowns.size():
			for u in unknowns:
				mine_set[u] = true
				if not collect_all:
					break
		if not collect_all and (not safe_set.is_empty() or not mine_set.is_empty()):
			break

	return {
		"safe": _keys_to_int_array(safe_set),
		"mines": _keys_to_int_array(mine_set),
		"reason_safe": "Casa segura: todas as minas ao redor já estão marcadas.",
		"reason_mine": "Mina garantida: todas as casas fechadas vizinhas são minas.",
	}


static func _apply_subset_pairs(constraints: Array[Dictionary], collect_all: bool) -> Dictionary:
	var safe_set: Dictionary = {}
	var mine_set: Dictionary = {}
	var unk_to_c: Dictionary = {}
	for ci in range(constraints.size()):
		for u in constraints[ci]["unknowns"] as Array[int]:
			if not unk_to_c.has(u):
				unk_to_c[u] = []
			(unk_to_c[u] as Array).append(ci)

	var checked_pairs: Dictionary = {}
	for ci_var: Variant in unk_to_c.values():
		var list: Array = ci_var as Array
		for a_pos in range(list.size()):
			for b_pos in range(a_pos + 1, list.size()):
				var ia: int = int(list[a_pos])
				var ib: int = int(list[b_pos])
				var pair_key: int = ia * 10000 + ib if ia < ib else ib * 10000 + ia
				if checked_pairs.has(pair_key):
					continue
				checked_pairs[pair_key] = true
				_compare_constraint_pair(constraints[ia], constraints[ib], safe_set, mine_set)
				if not collect_all and (not safe_set.is_empty() or not mine_set.is_empty()):
					return {
						"safe": _keys_to_int_array(safe_set),
						"mines": _keys_to_int_array(mine_set),
						"reason_safe": "Casa segura deduzida comparando pistas vizinhas.",
						"reason_mine": "Mina garantida deduzida comparando pistas vizinhas.",
					}

	return {
		"safe": _keys_to_int_array(safe_set),
		"mines": _keys_to_int_array(mine_set),
		"reason_safe": "Casa segura deduzida comparando pistas vizinhas.",
		"reason_mine": "Mina garantida deduzida comparando pistas vizinhas.",
	}


static func _compare_constraint_pair(
	ca: Dictionary,
	cb: Dictionary,
	safe_set: Dictionary,
	mine_set: Dictionary,
) -> void:
	var ua: Array[int] = ca["unknowns"] as Array[int]
	var ub: Array[int] = cb["unknowns"] as Array[int]
	var ma: int = int(ca["rem"])
	var mb: int = int(cb["rem"])

	var diff_ab: Array[int] = []
	for u in ua:
		if not ub.has(u):
			diff_ab.append(u)
	var diff_ba: Array[int] = []
	for u in ub:
		if not ua.has(u):
			diff_ba.append(u)

	if ma - mb == diff_ab.size():
		for u in diff_ab:
			mine_set[u] = true
		for u in diff_ba:
			safe_set[u] = true
	if mb - ma == diff_ba.size():
		for u in diff_ba:
			mine_set[u] = true
		for u in diff_ab:
			safe_set[u] = true


static func _apply_global_mine_count(
	total: int,
	opened: PackedByteArray,
	flagged: PackedByteArray,
	total_mines: int,
) -> Dictionary:
	var flag_count: int = 0
	var unknowns: Array[int] = []
	for idx in range(total):
		if flagged[idx] == 1:
			flag_count += 1
		elif opened[idx] == 0:
			unknowns.append(idx)

	var rem_total: int = total_mines - flag_count
	if unknowns.is_empty() or rem_total < 0:
		return {"safe": [] as Array[int], "mines": [] as Array[int]}

	if rem_total == 0:
		return {
			"safe": unknowns,
			"mines": [] as Array[int],
			"reason_safe": "Casa segura: todas as minas do campo já foram marcadas.",
			"reason_mine": "",
		}
	if rem_total == unknowns.size():
		return {
			"safe": [] as Array[int],
			"mines": unknowns,
			"reason_safe": "",
			"reason_mine": "Mina garantida pela contagem restante do campo.",
		}
	return {"safe": [] as Array[int], "mines": [] as Array[int]}


static func _apply_local_backtracking(
	total: int,
	opened: PackedByteArray,
	flagged: PackedByteArray,
	total_mines: int,
	constraints: Array[Dictionary],
) -> Dictionary:
	var empty_res: Dictionary = {
		"safe": [] as Array[int],
		"mines": [] as Array[int],
		"reason_safe": "Casa segura deduzida por análise da fronteira.",
		"reason_mine": "Mina garantida deduzida por análise da fronteira.",
	}
	if constraints.is_empty():
		return empty_res

	var flag_count: int = 0
	var closed_count: int = 0
	for idx in range(total):
		if flagged[idx] == 1:
			flag_count += 1
		elif opened[idx] == 0:
			closed_count += 1
	var rem_total: int = total_mines - flag_count
	if rem_total < 0:
		return empty_res

	var components: Array[Dictionary] = _build_frontier_components(constraints)
	var safe_set: Dictionary = {}
	var mine_set: Dictionary = {}

	for comp in components:
		var vars_list: Array[int] = comp["vars"] as Array[int]
		if vars_list.is_empty() or vars_list.size() > MAX_BACKTRACK_VARS:
			continue
		var outside_closed: int = closed_count - vars_list.size()
		var min_comp_mines: int = maxi(0, rem_total - outside_closed)
		var max_comp_mines: int = mini(vars_list.size(), rem_total)
		_solve_component(
			vars_list,
			comp["constraints"] as Array[Dictionary],
			min_comp_mines,
			max_comp_mines,
			safe_set,
			mine_set,
		)

	empty_res["safe"] = _keys_to_int_array(safe_set)
	empty_res["mines"] = _keys_to_int_array(mine_set)
	return empty_res


static func _build_frontier_components(constraints: Array[Dictionary]) -> Array[Dictionary]:
	var var_to_c: Dictionary = {}
	for ci in range(constraints.size()):
		for u in constraints[ci]["unknowns"] as Array[int]:
			if not var_to_c.has(u):
				var_to_c[u] = []
			(var_to_c[u] as Array).append(ci)

	var visited_c: Dictionary = {}
	var components: Array[Dictionary] = []
	for start_ci in range(constraints.size()):
		if visited_c.has(start_ci):
			continue
		var queue: Array[int] = [start_ci]
		visited_c[start_ci] = true
		var comp_c: Array[Dictionary] = []
		var var_set: Dictionary = {}
		while not queue.is_empty():
			var ci: int = queue.pop_back()
			var c_item: Dictionary = constraints[ci]
			comp_c.append(c_item)
			for u in c_item["unknowns"] as Array[int]:
				var_set[u] = true
				for other_ci: Variant in var_to_c[u] as Array:
					if not visited_c.has(other_ci):
						visited_c[other_ci] = true
						queue.append(int(other_ci))
		components.append({"vars": _keys_to_int_array(var_set), "constraints": comp_c})
	return components


static func _solve_component(
	vars_list: Array[int],
	comp_constraints: Array[Dictionary],
	min_mines: int,
	max_mines: int,
	safe_set: Dictionary,
	mine_set: Dictionary,
) -> void:
	var n_vars: int = vars_list.size()
	var var_pos: Dictionary = {}
	for i in range(n_vars):
		var_pos[vars_list[i]] = i

	var var_c_indices: Array[Array] = []
	for _i in range(n_vars):
		var_c_indices.append([])

	var local_constraints: Array[Dictionary] = []
	for ci in range(comp_constraints.size()):
		var c_item: Dictionary = comp_constraints[ci]
		var local_vars: Array[int] = []
		for u in c_item["unknowns"] as Array[int]:
			var pos: int = int(var_pos[u])
			local_vars.append(pos)
			var_c_indices[pos].append(ci)
		(
			local_constraints
			. append(
				{
					"rem": int(c_item["rem"]),
					"vars": local_vars,
					"assigned_mines": 0,
					"unassigned": local_vars.size(),
				}
			)
		)

	var assign: PackedInt32Array = PackedInt32Array()
	var err: Error = assign.resize(n_vars)
	if err != OK:
		return
	assign.fill(-1)

	var mine_hits: PackedInt32Array = PackedInt32Array()
	err = mine_hits.resize(n_vars)
	if err != OK:
		return
	mine_hits.fill(0)

	var search: Dictionary = {
		"solutions": 0,
		"aborted": false,
		"mines_placed": 0,
		"min_mines": min_mines,
		"max_mines": max_mines,
		"n_vars": n_vars,
	}
	_backtrack_var(0, assign, local_constraints, var_c_indices, mine_hits, search)
	if bool(search["aborted"]) or int(search["solutions"]) <= 0:
		return

	var total_sols: int = int(search["solutions"])
	for i in range(n_vars):
		if mine_hits[i] == 0:
			safe_set[vars_list[i]] = true
		elif mine_hits[i] == total_sols:
			mine_set[vars_list[i]] = true


static func _backtrack_var(
	depth: int,
	assign: PackedInt32Array,
	local_constraints: Array[Dictionary],
	var_c_indices: Array[Array],
	mine_hits: PackedInt32Array,
	search: Dictionary,
) -> void:
	if bool(search["aborted"]):
		return
	var n_vars: int = int(search["n_vars"])
	var placed: int = int(search["mines_placed"])
	if placed > int(search["max_mines"]) or placed + (n_vars - depth) < int(search["min_mines"]):
		return

	if depth == n_vars:
		search["solutions"] = int(search["solutions"]) + 1
		for i in range(n_vars):
			if assign[i] == 1:
				mine_hits[i] += 1
		if int(search["solutions"]) >= MAX_BACKTRACK_SOLUTIONS:
			search["aborted"] = true
		return

	for val in range(2):
		if _try_assign_var(depth, val, assign, local_constraints, var_c_indices, search):
			_backtrack_var(depth + 1, assign, local_constraints, var_c_indices, mine_hits, search)
		_undo_assign_var(depth, val, assign, local_constraints, var_c_indices, search)
		if bool(search["aborted"]):
			return


static func _try_assign_var(
	var_idx: int,
	val: int,
	assign: PackedInt32Array,
	local_constraints: Array[Dictionary],
	var_c_indices: Array[Array],
	search: Dictionary,
) -> bool:
	assign[var_idx] = val
	search["mines_placed"] = int(search["mines_placed"]) + val
	var ok: bool = true
	for ci_var: Variant in var_c_indices[var_idx]:
		var c: Dictionary = local_constraints[int(ci_var)]
		c["assigned_mines"] = int(c["assigned_mines"]) + val
		c["unassigned"] = int(c["unassigned"]) - 1
		var rem: int = int(c["rem"])
		var am: int = int(c["assigned_mines"])
		var un: int = int(c["unassigned"])
		if am > rem or am + un < rem:
			ok = false
	return ok


static func _undo_assign_var(
	var_idx: int,
	val: int,
	assign: PackedInt32Array,
	local_constraints: Array[Dictionary],
	var_c_indices: Array[Array],
	search: Dictionary,
) -> void:
	for ci_var: Variant in var_c_indices[var_idx]:
		var c: Dictionary = local_constraints[int(ci_var)]
		c["assigned_mines"] = int(c["assigned_mines"]) - val
		c["unassigned"] = int(c["unassigned"]) + 1
	search["mines_placed"] = int(search["mines_placed"]) - val
	assign[var_idx] = -1


static func _flood_open(
	start_idx: int,
	counts: PackedInt32Array,
	opened: PackedByteArray,
	known_mines: PackedByteArray,
	neighbors: Array[PackedInt32Array],
	state: Dictionary,
) -> void:
	var queue: Array[int] = [start_idx]
	while not queue.is_empty():
		var cur: int = queue.pop_back()
		if opened[cur] == 1 or known_mines[cur] == 1:
			continue
		opened[cur] = 1
		state["opened_count"] = int(state["opened_count"]) + 1
		if counts[cur] == 0:
			for nbr in neighbors[cur]:
				if opened[nbr] == 0 and known_mines[nbr] == 0:
					queue.append(nbr)


static func _alloc_bytes(total: int) -> PackedByteArray:
	var arr: PackedByteArray = PackedByteArray()
	var err: Error = arr.resize(total)
	if err != OK:
		return PackedByteArray()
	arr.fill(0)
	return arr


static func _keys_to_int_array(dict: Dictionary) -> Array[int]:
	var out: Array[int] = []
	for key_var: Variant in dict.keys():
		out.append(int(key_var))
	out.sort()
	return out

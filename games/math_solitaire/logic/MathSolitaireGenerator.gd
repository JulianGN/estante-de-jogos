extends RefCounted
## Gerador determinístico de partidas solúveis do Math Solitaire (pack-ready).

const Types = preload("res://games/math_solitaire/logic/MathSolitaireTypes.gd")
const Solver = preload("res://games/math_solitaire/logic/MathSolitaireSolver.gd")

const MAX_ATTEMPTS: int = 24
const SEED_STRIDE: int = 7919
const HARD_MOVE_MARGIN: int = 12


static func generate_deal(difficulty: CoreTypes.Difficulty, seed_value: int) -> Dictionary:
	var profile: Dictionary = Types.get_profile(difficulty)
	var move_limit: int = int(profile["move_limit"])
	var solve_budget: int = move_limit - HARD_MOVE_MARGIN if move_limit > 0 else 140

	var last_deal: Dictionary = {}
	for attempt in range(MAX_ATTEMPTS):
		var attempt_seed: int = seed_value + attempt * SEED_STRIDE
		var deal: Dictionary = _build_candidate_deal(difficulty, profile, attempt_seed, false)
		last_deal = deal
		if _is_deal_solvable(difficulty, deal, solve_budget):
			return deal

	var safe_deal: Dictionary = _build_candidate_deal(
		difficulty, profile, seed_value + MAX_ATTEMPTS * SEED_STRIDE, true
	)
	if _is_deal_solvable(difficulty, safe_deal, maxi(solve_budget, 120)):
		return safe_deal
	return last_deal


static func _build_candidate_deal(
	difficulty: CoreTypes.Difficulty,
	profile: Dictionary,
	seed_value: int,
	answer_friendly: bool,
) -> Dictionary:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_value

	var group_count: int = int(profile["group_count"])
	var eq_per_group: int = int(profile["equations_per_group"])
	var ops: PackedInt32Array = profile["ops"] as PackedInt32Array
	var min_target: int = int(profile["min_target"])
	var max_target: int = int(profile["max_target"])
	var tableau_deal: PackedInt32Array = profile["tableau_deal"] as PackedInt32Array

	var targets: PackedInt32Array = _pick_targets(rng, group_count, min_target, max_target, ops)
	var cards_by_id: Dictionary = {}
	var answer_ids: PackedInt32Array = PackedInt32Array()
	var equation_ids: PackedInt32Array = PackedInt32Array()
	var next_id: int = 0

	for target in targets:
		var ans_card: Dictionary = Types.make_card(
			next_id, Types.CardKind.ANSWER, target, "= %d" % target, Types.Op.NONE
		)
		cards_by_id[next_id] = ans_card
		answer_ids.append(next_id)
		next_id += 1

		var exprs: Array[Dictionary] = _generate_equations_for_target(
			rng, target, eq_per_group, ops
		)
		for expr_info in exprs:
			var eq_card: Dictionary = (
				Types
				. make_card(
					next_id,
					Types.CardKind.EQUATION,
					target,
					str(expr_info["expression"]),
					int(expr_info["op"]),
				)
			)
			cards_by_id[next_id] = eq_card
			equation_ids.append(next_id)
			next_id += 1

	var tableau: Array[PackedInt32Array] = []
	var face_up_from: PackedInt32Array = PackedInt32Array()
	for _col in range(Types.TABLEAU_COUNT):
		tableau.append(PackedInt32Array())
		face_up_from.append(0)

	var stock: PackedInt32Array = _distribute_cards(
		rng, answer_ids, equation_ids, tableau_deal, tableau, face_up_from, answer_friendly
	)

	return {
		"difficulty": difficulty,
		"seed_value": seed_value,
		"cards_by_id": cards_by_id,
		"tableau": tableau,
		"face_up_from": face_up_from,
		"stock": stock,
	}


static func _distribute_cards(
	rng: RandomNumberGenerator,
	answer_ids: PackedInt32Array,
	equation_ids: PackedInt32Array,
	tableau_deal: PackedInt32Array,
	tableau: Array[PackedInt32Array],
	face_up_from: PackedInt32Array,
	answer_friendly: bool,
) -> PackedInt32Array:
	var ans_pool: Array[int] = _shuffled_ids(rng, answer_ids)
	var eq_pool: Array[int] = _shuffled_ids(rng, equation_ids)

	var guaranteed_tops: int = mini(3 if answer_friendly else 2, ans_pool.size())
	var top_cols: Array[int] = [0, 1, 2, 3]
	_shuffle_int_array(rng, top_cols)
	var col_reserved_top: Dictionary = {}
	for i in range(guaranteed_tops):
		col_reserved_top[top_cols[i]] = ans_pool.pop_back()

	var remaining: Array[int] = []
	if answer_friendly:
		for cid in eq_pool:
			remaining.append(cid)
		_shuffle_int_array(rng, remaining)
	else:
		for cid in ans_pool:
			remaining.append(cid)
		for cid in eq_pool:
			remaining.append(cid)
		_shuffle_int_array(rng, remaining)

	for col in range(Types.TABLEAU_COUNT):
		var col_size: int = int(tableau_deal[col])
		var pile: PackedInt32Array = PackedInt32Array()
		var body_count: int = col_size - (1 if col_reserved_top.has(col) else 0)
		for _j in range(body_count):
			if not remaining.is_empty():
				pile.append(remaining.pop_back())
		if col_reserved_top.has(col):
			pile.append(int(col_reserved_top[col]))
		tableau[col] = pile
		face_up_from[col] = maxi(0, pile.size() - 1)

	var stock: PackedInt32Array = PackedInt32Array()
	if answer_friendly:
		for cid in ans_pool:
			stock.append(cid)
		for cid in remaining:
			stock.append(cid)
	else:
		for cid in remaining:
			stock.append(cid)
	return stock


static func _pick_targets(
	rng: RandomNumberGenerator,
	count: int,
	min_target: int,
	max_target: int,
	ops: PackedInt32Array,
) -> PackedInt32Array:
	var has_mul_or_div: bool = ops.has(Types.Op.MUL) or ops.has(Types.Op.DIV)
	var preferred: Array[int] = []
	var others: Array[int] = []
	for val in range(min_target, max_target + 1):
		if has_mul_or_div and _is_composite_friendly(val):
			preferred.append(val)
		else:
			others.append(val)
	_shuffle_int_array(rng, preferred)
	_shuffle_int_array(rng, others)

	var picked: PackedInt32Array = PackedInt32Array()
	for v in preferred:
		if picked.size() >= count:
			break
		picked.append(v)
	for v in others:
		if picked.size() >= count:
			break
		picked.append(v)
	return picked


static func _generate_equations_for_target(
	rng: RandomNumberGenerator,
	target: int,
	needed: int,
	ops: PackedInt32Array,
) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var seen_keys: Dictionary = {}
	var by_op: Dictionary = {}

	for op_val in ops:
		var pool: Array[Dictionary] = _build_op_candidates(target, op_val)
		_shuffle_dict_array(rng, pool)
		by_op[op_val] = pool

	var op_order: Array[int] = []
	for op_val in ops:
		op_order.append(op_val)
	_shuffle_int_array(rng, op_order)

	for op_val in op_order:
		if out.size() >= needed:
			break
		var pool_first: Array = by_op.get(op_val, []) as Array
		_try_take_candidate(pool_first, seen_keys, out)

	var guard: int = 0
	while out.size() < needed and guard < 40:
		guard += 1
		var added_any: bool = false
		_shuffle_int_array(rng, op_order)
		for op_val in op_order:
			if out.size() >= needed:
				break
			var pool_more: Array = by_op.get(op_val, []) as Array
			if _try_take_candidate(pool_more, seen_keys, out):
				added_any = true
		if not added_any:
			break

	return out


static func _try_take_candidate(
	pool: Array,
	seen_keys: Dictionary,
	out: Array[Dictionary],
) -> bool:
	while not pool.is_empty():
		var item: Dictionary = pool.pop_back() as Dictionary
		var key: String = str(item["key"])
		if seen_keys.has(key):
			continue
		seen_keys[key] = true
		out.append(item)
		return true
	return false


static func _build_op_candidates(target: int, op: int) -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	match op:
		Types.Op.ADD:
			for a in range(2, target - 1):
				var b: int = target - a
				if b < 2 or a > 99 or b > 99:
					continue
				var key: String = "+%d_%d" % [mini(a, b), maxi(a, b)]
				list.append({"expression": "%d + %d" % [a, b], "op": Types.Op.ADD, "key": key})
		Types.Op.SUB:
			var max_b: int = mini(36, 99 - target)
			for b in range(2, max_b + 1):
				var a: int = target + b
				if a > 99:
					continue
				(
					list
					. append(
						{
							"expression": "%d − %d" % [a, b],
							"op": Types.Op.SUB,
							"key": "-%d_%d" % [a, b],
						}
					)
				)
		Types.Op.MUL:
			for a in range(2, 13):
				if target % a != 0:
					continue
				@warning_ignore("integer_division")
				var b: int = target / a
				if b < 2 or b > 15:
					continue
				var key_m: String = "*%d_%d" % [mini(a, b), maxi(a, b)]
				list.append({"expression": "%d × %d" % [a, b], "op": Types.Op.MUL, "key": key_m})
		Types.Op.DIV:
			for b in range(2, 10):
				var a: int = target * b
				if a > 99:
					continue
				(
					list
					. append(
						{
							"expression": "%d ÷ %d" % [a, b],
							"op": Types.Op.DIV,
							"key": "/%d_%d" % [a, b],
						}
					)
				)
	return list


static func _is_composite_friendly(val: int) -> bool:
	for a in range(2, 10):
		if val % a == 0:
			@warning_ignore("integer_division")
			var b: int = val / a
			if b >= 2 and b <= 12:
				return true
	return false


static func _is_deal_solvable(
	difficulty: CoreTypes.Difficulty,
	deal: Dictionary,
	solve_budget: int,
) -> bool:
	var session_script: Script = (
		load("res://games/math_solitaire/logic/MathSolitaireSession.gd") as Script
	)
	if session_script == null:
		return false
	var profile: Dictionary = Types.get_profile(difficulty)
	var session: RefCounted = (
		(
			session_script
			. call(
				"from_dict",
				{
					"difficulty": CoreTypes.difficulty_to_key(difficulty),
					"seed_value": int(deal["seed_value"]),
					"group_count": int(profile["group_count"]),
					"equations_per_group": int(profile["equations_per_group"]),
					"foundation_slot_count": int(profile["foundation_slots"]),
					"move_limit": int(profile["move_limit"]),
					"cards_by_id": deal["cards_by_id"],
					"foundations": _empty_foundations(int(profile["foundation_slots"])),
					"completed_targets": [],
					"tableau": _pack_array_to_variant(deal["tableau"] as Array[PackedInt32Array]),
					"face_up_from": Array(deal["face_up_from"] as PackedInt32Array),
					"stock": Array(deal["stock"] as PackedInt32Array),
					"waste": [],
					"moves_count": 0,
					"score": 0,
					"elapsed_seconds": 0,
					"hints_used": 0,
					"won": false,
					"lost": false,
				}
			)
		)
		as RefCounted
	)
	if session == null:
		return false
	var sim: Dictionary = Solver.simulate_solve(session, maxi(solve_budget, 20))
	return bool(sim.get("solved", false)) and int(sim.get("moves", 9999)) <= solve_budget


static func _empty_foundations(count: int) -> Array:
	var out: Array = []
	for _i in range(count):
		out.append({})
	return out


static func _pack_array_to_variant(arr: Array[PackedInt32Array]) -> Array:
	var out: Array = []
	for pile in arr:
		out.append(Array(pile))
	return out


static func _shuffled_ids(rng: RandomNumberGenerator, ids: PackedInt32Array) -> Array[int]:
	var arr: Array[int] = []
	for v in ids:
		arr.append(v)
	_shuffle_int_array(rng, arr)
	return arr


static func _shuffle_int_array(rng: RandomNumberGenerator, arr: Array[int]) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: int = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp


static func _shuffle_dict_array(rng: RandomNumberGenerator, arr: Array[Dictionary]) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: Dictionary = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp

extends RefCounted
## Estado e controle de sessão da Senha Lógica (RefCounted puro, sem class_name).

const Types = preload("res://games/mastermind/logic/MastermindTypes.gd")
const Rules = preload("res://games/mastermind/logic/MastermindRules.gd")

var difficulty: CoreTypes.Difficulty = CoreTypes.Difficulty.MEDIUM
var code_length: int = 4
var symbol_count: int = 6
var allow_duplicates: bool = true
var max_attempts: int = 10
var max_hints: int = 1
var seed_value: int = 1
var secret: PackedInt32Array = PackedInt32Array()
var attempts: Array[Dictionary] = []
var current_guess: PackedInt32Array = PackedInt32Array()
var selected_slot: int = 0
var revealed_hints: Dictionary = {}
var hints_used: int = 0
var elapsed_seconds: int = 0
var status: int = Types.MatchStatus.PLAYING
var result_reported: bool = false


static func create(p_difficulty: CoreTypes.Difficulty, p_seed: int = 0) -> RefCounted:
	var used_seed: int = p_seed
	if used_seed == 0:
		var temp_rng: RandomNumberGenerator = RandomNumberGenerator.new()
		temp_rng.randomize()
		used_seed = int(temp_rng.randi())
		if used_seed == 0:
			used_seed = 1

	var cfg: Dictionary = Types.config_for(p_difficulty)
	var generated: PackedInt32Array = (
		Rules
		. generate_secret(
			int(cfg["code_length"]),
			int(cfg["symbol_count"]),
			bool(cfg["allow_duplicates"]),
			used_seed,
		)
	)
	return create_with_secret(p_difficulty, generated, used_seed)


static func create_with_secret(
	p_difficulty: CoreTypes.Difficulty, custom_secret: PackedInt32Array, p_seed: int = 1
) -> RefCounted:
	var session: RefCounted = new()
	var cfg: Dictionary = Types.config_for(p_difficulty)
	var length: int = int(cfg["code_length"])
	var sym_count: int = int(cfg["symbol_count"])
	var dups: bool = bool(cfg["allow_duplicates"])
	var used_seed: int = p_seed if p_seed != 0 else 1

	var valid_secret: PackedInt32Array = custom_secret.duplicate()
	if not Rules.is_valid_guess(valid_secret, length, sym_count, dups):
		valid_secret = Rules.generate_secret(length, sym_count, dups, used_seed)

	session.set("difficulty", p_difficulty)
	session.set("code_length", length)
	session.set("symbol_count", sym_count)
	session.set("allow_duplicates", dups)
	session.set("max_attempts", int(cfg["max_attempts"]))
	session.set("max_hints", int(cfg["max_hints"]))
	session.set("seed_value", used_seed)
	session.set("secret", valid_secret)
	session.set("current_guess", Types.empty_guess(length))
	session.set("selected_slot", 0)
	return session


func select_slot(slot_idx: int) -> void:
	if is_game_over():
		return
	if slot_idx >= 0 and slot_idx < code_length:
		selected_slot = slot_idx


func place_symbol(symbol_id: int) -> Dictionary:
	if is_game_over() or symbol_id < 0 or symbol_id >= symbol_count:
		return {"ok": false, "reason": "invalid"}

	var target_slot: int = clampi(selected_slot, 0, code_length - 1)
	if not allow_duplicates:
		for i in range(code_length):
			if i != target_slot and current_guess[i] == symbol_id:
				return {"ok": false, "reason": "duplicate"}

	current_guess[target_slot] = symbol_id
	_advance_slot_after(target_slot)
	return {"ok": true, "slot": target_slot, "symbol": symbol_id}


func backspace() -> bool:
	if is_game_over():
		return false
	if (
		selected_slot >= 0
		and selected_slot < code_length
		and current_guess[selected_slot] != Types.EMPTY_SLOT
	):
		current_guess[selected_slot] = Types.EMPTY_SLOT
		return true
	for i in range(code_length - 1, -1, -1):
		if current_guess[i] != Types.EMPTY_SLOT:
			current_guess[i] = Types.EMPTY_SLOT
			selected_slot = i
			return true
	return false


func can_submit() -> bool:
	if is_game_over():
		return false
	return Rules.is_valid_guess(current_guess, code_length, symbol_count, allow_duplicates)


func submit_guess() -> Dictionary:
	if not can_submit():
		return {"submitted": false}
	var guess_copy: PackedInt32Array = current_guess.duplicate()
	var feedback: Dictionary = Rules.evaluate_guess(secret, guess_copy)
	var exact: int = int(feedback["exact"])
	var partial: int = int(feedback["partial"])
	(
		attempts
		. append(
			{
				"guess": guess_copy,
				"exact": exact,
				"partial": partial,
			}
		)
	)

	if Rules.is_winning_feedback(feedback, code_length):
		status = Types.MatchStatus.WON
	elif attempts.size() >= max_attempts:
		status = Types.MatchStatus.LOST
	else:
		current_guess = Types.empty_guess(code_length)
		selected_slot = 0

	return {
		"submitted": true,
		"attempt_index": attempts.size() - 1,
		"exact": exact,
		"partial": partial,
		"status": status,
	}


func can_use_hint() -> bool:
	return not is_game_over() and hints_used < max_hints and revealed_hints.size() < code_length


func use_hint() -> Dictionary:
	if not can_use_hint():
		return {"used": false}
	var target_slot: int = -1
	for i in range(code_length):
		if not revealed_hints.has(i) and current_guess[i] != secret[i]:
			target_slot = i
			break
	if target_slot == -1:
		for i in range(code_length):
			if not revealed_hints.has(i):
				target_slot = i
				break
	if target_slot == -1:
		return {"used": false}

	var sym: int = secret[target_slot]
	revealed_hints[target_slot] = sym
	hints_used += 1

	if not allow_duplicates:
		for i in range(code_length):
			if i != target_slot and current_guess[i] == sym:
				current_guess[i] = Types.EMPTY_SLOT

	current_guess[target_slot] = sym
	_advance_slot_after(target_slot)
	return {"used": true, "slot": target_slot, "symbol": sym}


func is_symbol_used_in_current(symbol_id: int) -> bool:
	for val in current_guess:
		if val == symbol_id:
			return true
	return false


func has_progress() -> bool:
	return not attempts.is_empty() or hints_used > 0


func is_won() -> bool:
	return status == Types.MatchStatus.WON


func is_lost() -> bool:
	return status == Types.MatchStatus.LOST


func is_game_over() -> bool:
	return status != Types.MatchStatus.PLAYING


func to_dict() -> Dictionary:
	var attempts_arr: Array[Dictionary] = []
	for item in attempts:
		(
			attempts_arr
			. append(
				{
					"guess": _pack_to_array(item["guess"] as PackedInt32Array),
					"exact": int(item["exact"]),
					"partial": int(item["partial"]),
				}
			)
		)
	var hints_dict: Dictionary = {}
	for slot_var: Variant in revealed_hints.keys():
		hints_dict[str(slot_var)] = int(revealed_hints[slot_var])

	return {
		"version": Types.SAVE_VERSION,
		"difficulty": CoreTypes.difficulty_to_key(difficulty),
		"seed": seed_value,
		"secret": _pack_to_array(secret),
		"attempts": attempts_arr,
		"current_guess": _pack_to_array(current_guess),
		"selected_slot": selected_slot,
		"revealed_hints": hints_dict,
		"hints_used": hints_used,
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
	var length: int = int(cfg["code_length"])
	var sym_count: int = int(cfg["symbol_count"])
	var dups: bool = bool(cfg["allow_duplicates"])
	var max_att: int = int(cfg["max_attempts"])

	var parsed_secret: PackedInt32Array = _parse_int_array(raw.get("secret", []), length)
	if not Rules.is_valid_guess(parsed_secret, length, sym_count, dups):
		return null

	var parsed_attempts: Array[Dictionary] = _parse_attempts(
		raw.get("attempts", []), parsed_secret, length, sym_count, dups, max_att
	)
	if parsed_attempts.size() == 0 and raw.get("attempts", []) is Array:
		if not (raw.get("attempts", []) as Array).is_empty():
			return null

	var parsed_guess: PackedInt32Array = _parse_current_guess(
		raw.get("current_guess", []), length, sym_count
	)
	if parsed_guess.is_empty():
		parsed_guess = Types.empty_guess(length)

	var session: RefCounted = create_with_secret(diff, parsed_secret, int(raw.get("seed", 1)))
	session.set("attempts", parsed_attempts)
	session.set("current_guess", parsed_guess)
	session.set("selected_slot", clampi(int(raw.get("selected_slot", 0)), 0, length - 1))
	(
		session
		. set(
			"revealed_hints",
			_parse_hints(raw.get("revealed_hints", {}), length, sym_count),
		)
	)
	session.set("hints_used", maxi(0, int(raw.get("hints_used", 0))))
	session.set("elapsed_seconds", maxi(0, int(raw.get("elapsed_seconds", 0))))
	session.set("result_reported", bool(raw.get("result_reported", false)))
	session.call("_recompute_status")
	return session


static func _pack_to_array(pack: PackedInt32Array) -> Array[int]:
	var arr: Array[int] = []
	for val in pack:
		arr.append(val)
	return arr


static func _parse_int_array(raw_val: Variant, expected_len: int) -> PackedInt32Array:
	if not raw_val is Array:
		return PackedInt32Array()
	var arr: Array = raw_val as Array
	if arr.size() != expected_len:
		return PackedInt32Array()
	var out: PackedInt32Array = PackedInt32Array()
	var err: Error = out.resize(expected_len)
	if err != OK:
		return PackedInt32Array()
	for i in range(expected_len):
		out[i] = int(arr[i])
	return out


static func _parse_attempts(
	raw_attempts: Variant,
	parsed_secret: PackedInt32Array,
	length: int,
	sym_count: int,
	dups: bool,
	max_att: int,
) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not raw_attempts is Array:
		return out
	var arr: Array = raw_attempts as Array
	if arr.size() > max_att:
		return []
	for item_var: Variant in arr:
		if not item_var is Dictionary:
			return []
		var item: Dictionary = item_var as Dictionary
		var guess: PackedInt32Array = _parse_int_array(item.get("guess", []), length)
		if not Rules.is_valid_guess(guess, length, sym_count, dups):
			return []
		var feedback: Dictionary = Rules.evaluate_guess(parsed_secret, guess)
		(
			out
			. append(
				{
					"guess": guess,
					"exact": int(feedback["exact"]),
					"partial": int(feedback["partial"]),
				}
			)
		)
	return out


static func _parse_current_guess(
	raw_guess: Variant, length: int, sym_count: int
) -> PackedInt32Array:
	var parsed: PackedInt32Array = _parse_int_array(raw_guess, length)
	if parsed.is_empty():
		return PackedInt32Array()
	for val in parsed:
		if val != Types.EMPTY_SLOT and (val < 0 or val >= sym_count):
			return PackedInt32Array()
	return parsed


static func _parse_hints(raw_hints: Variant, length: int, sym_count: int) -> Dictionary:
	var out: Dictionary = {}
	if not raw_hints is Dictionary:
		return out
	var dict: Dictionary = raw_hints as Dictionary
	for k_var: Variant in dict.keys():
		var k_str: String = str(k_var)
		if not k_str.is_valid_int():
			continue
		var slot: int = k_str.to_int()
		var sym: int = int(dict[k_var])
		if slot >= 0 and slot < length and sym >= 0 and sym < sym_count:
			out[slot] = sym
	return out


func _advance_slot_after(from_slot: int) -> void:
	for offset in range(1, code_length + 1):
		var candidate: int = (from_slot + offset) % code_length
		if current_guess[candidate] == Types.EMPTY_SLOT:
			selected_slot = candidate
			return
	selected_slot = mini(code_length - 1, from_slot + 1)


func _recompute_status() -> void:
	if not attempts.is_empty():
		var last: Dictionary = attempts[attempts.size() - 1]
		if Rules.is_winning_feedback(last, code_length):
			status = Types.MatchStatus.WON
			return
	if attempts.size() >= max_attempts:
		status = Types.MatchStatus.LOST
		return
	status = Types.MatchStatus.PLAYING

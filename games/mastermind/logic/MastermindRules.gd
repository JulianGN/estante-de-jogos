extends RefCounted
## Regras puras da Senha Lógica (RefCounted puro, sem class_name).

const Types = preload("res://games/mastermind/logic/MastermindTypes.gd")


static func generate_secret(
	code_length: int, symbol_count: int, allow_duplicates: bool, seed_value: int
) -> PackedInt32Array:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_value if seed_value != 0 else 1

	var secret: PackedInt32Array = PackedInt32Array()
	var err: Error = secret.resize(maxi(0, code_length))
	if err != OK:
		return PackedInt32Array()

	if allow_duplicates:
		for i in range(code_length):
			secret[i] = rng.randi_range(0, symbol_count - 1)
		return secret

	var pool: Array[int] = []
	for sym in range(symbol_count):
		pool.append(sym)
	for i in range(pool.size() - 1, 0, -1):
		var swap_idx: int = rng.randi_range(0, i)
		var tmp: int = pool[i]
		pool[i] = pool[swap_idx]
		pool[swap_idx] = tmp
	for i in range(mini(code_length, pool.size())):
		secret[i] = pool[i]
	return secret


static func is_valid_guess(
	guess: PackedInt32Array, code_length: int, symbol_count: int, allow_duplicates: bool
) -> bool:
	if guess.size() != code_length:
		return false
	var seen: Dictionary = {}
	for sym in guess:
		if sym < 0 or sym >= symbol_count:
			return false
		if not allow_duplicates:
			if seen.has(sym):
				return false
			seen[sym] = true
	return true


static func evaluate_guess(secret: PackedInt32Array, guess: PackedInt32Array) -> Dictionary:
	var length: int = mini(secret.size(), guess.size())
	var exact: int = 0
	var secret_rem: Dictionary = {}
	var guess_rem: Dictionary = {}

	for i in range(length):
		var s_val: int = secret[i]
		var g_val: int = guess[i]
		if s_val == g_val:
			exact += 1
		else:
			secret_rem[s_val] = int(secret_rem.get(s_val, 0)) + 1
			guess_rem[g_val] = int(guess_rem.get(g_val, 0)) + 1

	var partial: int = 0
	for sym_var: Variant in guess_rem.keys():
		var g_count: int = int(guess_rem[sym_var])
		var s_count: int = int(secret_rem.get(sym_var, 0))
		partial += mini(g_count, s_count)

	return {"exact": exact, "partial": partial}


static func is_winning_feedback(feedback: Dictionary, code_length: int) -> bool:
	return code_length > 0 and int(feedback.get("exact", 0)) == code_length

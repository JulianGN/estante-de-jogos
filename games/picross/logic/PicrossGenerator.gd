extends RefCounted
## Gerador procedural determinístico de Picross com garantia de solução lógica única.

const Types = preload("res://games/picross/logic/PicrossTypes.gd")
const PuzzleScript = preload("res://games/picross/logic/PicrossPuzzle.gd")
const Solver = preload("res://games/picross/logic/PicrossSolver.gd")

const MAX_ATTEMPTS: int = 36
const MAX_REPAIR_STEPS: int = 18


static func generate(
	width: int,
	height: int,
	difficulty: CoreTypes.Difficulty,
	seed_value: int,
	source: Types.PuzzleSource = Types.PuzzleSource.PROCEDURAL,
) -> PuzzleScript:
	var w: int = clampi(width, Types.MIN_DIMENSION, Types.MAX_DIMENSION)
	var h: int = clampi(height, Types.MIN_DIMENSION, Types.MAX_DIMENSION)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	if seed_value != 0:
		rng.seed = seed_value
	else:
		rng.randomize()
		seed_value = int(rng.randi())
		rng.seed = seed_value

	var target_density: float = Types.difficulty_target_density(difficulty)
	var p_id: String = "gen_%dx%d_%d" % [w, h, seed_value]
	var p_title: String = "Aleatório %d×%d" % [w, h]

	for attempt: int in range(MAX_ATTEMPTS):
		var bits: PackedByteArray = _generate_candidate_bits(w, h, target_density, rng, attempt)
		var candidate: PuzzleScript = (
			PuzzleScript
			. from_bits(
				p_id,
				p_title,
				w,
				h,
				bits,
				difficulty,
				source,
				"Aleatório",
				"Gerador",
			)
		)
		if candidate == null:
			continue

		var res: Dictionary = Solver.solve_logic(candidate)
		if bool(res["valid"]) and bool(res["solved"]):
			return candidate

		var repaired: PuzzleScript = _repair_until_logic_solvable(
			p_id,
			p_title,
			w,
			h,
			bits,
			res,
			difficulty,
			source,
			rng,
		)
		if repaired != null:
			return repaired

	return _build_deterministic_fallback(p_id, p_title, w, h, difficulty, source, rng)


static func _generate_candidate_bits(
	w: int,
	h: int,
	density: float,
	rng: RandomNumberGenerator,
	attempt: int,
) -> PackedByteArray:
	var bits: PackedByteArray = PackedByteArray()
	bits.resize(w * h)
	var use_symmetry: bool = attempt % 3 == 0
	var half_w: int = (w + 1) / 2 if use_symmetry else w

	for r: int in range(h):
		for c: int in range(half_w):
			var p: float = density
			if c > 0 and bits[r * w + c - 1] == 1:
				p += 0.14
			if r > 0 and bits[(r - 1) * w + c] == 1:
				p += 0.14
			var val: int = 1 if rng.randf() < clampf(p, 0.2, 0.85) else 0
			bits[r * w + c] = val
			if use_symmetry:
				var mirror_c: int = w - 1 - c
				bits[r * w + mirror_c] = val

	_ensure_no_empty_lines(bits, w, h, rng)
	return bits


static func _ensure_no_empty_lines(
	bits: PackedByteArray,
	w: int,
	h: int,
	rng: RandomNumberGenerator,
) -> void:
	for r: int in range(h):
		var count: int = 0
		for c: int in range(w):
			count += bits[r * w + c]
		if count == 0:
			bits[r * w + rng.randi_range(0, w - 1)] = 1
		elif count == w and w >= 5:
			bits[r * w + rng.randi_range(0, w - 1)] = 0

	for c: int in range(w):
		var count: int = 0
		for r: int in range(h):
			count += bits[r * w + c]
		if count == 0:
			bits[rng.randi_range(0, h - 1) * w + c] = 1


static func _repair_until_logic_solvable(
	p_id: String,
	p_title: String,
	w: int,
	h: int,
	bits: PackedByteArray,
	initial_res: Dictionary,
	difficulty: CoreTypes.Difficulty,
	source: Types.PuzzleSource,
	rng: RandomNumberGenerator,
) -> PuzzleScript:
	var working: PackedByteArray = bits.duplicate()
	var res: Dictionary = initial_res

	for _step: int in range(MAX_REPAIR_STEPS):
		if not bool(res["valid"]):
			return null
		if bool(res["solved"]):
			return (
				PuzzleScript
				. from_bits(
					p_id,
					p_title,
					w,
					h,
					working,
					difficulty,
					source,
					"Aleatório",
					"Gerador",
				)
			)

		var grid: PackedInt32Array = res["grid"] as PackedInt32Array
		var unknown_indices: PackedInt32Array = PackedInt32Array()
		for idx: int in range(grid.size()):
			if grid[idx] == Solver.UNKNOWN:
				unknown_indices.append(idx)
		if unknown_indices.is_empty():
			break

		var pick: int = unknown_indices[rng.randi_range(0, unknown_indices.size() - 1)]
		working[pick] = 1 if working[pick] == 0 else 0
		_ensure_no_empty_lines(working, w, h, rng)

		var next_puzzle: PuzzleScript = (
			PuzzleScript
			. from_bits(
				p_id,
				p_title,
				w,
				h,
				working,
				difficulty,
				source,
				"Aleatório",
				"Gerador",
			)
		)
		if next_puzzle == null:
			return null
		res = Solver.solve_logic(next_puzzle)
		if bool(res["valid"]) and bool(res["solved"]):
			return next_puzzle

	return null


static func _build_deterministic_fallback(
	p_id: String,
	p_title: String,
	w: int,
	h: int,
	difficulty: CoreTypes.Difficulty,
	source: Types.PuzzleSource,
	rng: RandomNumberGenerator,
) -> PuzzleScript:
	var bits: PackedByteArray = PackedByteArray()
	bits.resize(w * h)
	var flip_h: bool = rng.randi() % 2 == 0
	var flip_v: bool = rng.randi() % 2 == 0

	for r: int in range(h):
		for c: int in range(w):
			var rr: int = (h - 1 - r) if flip_v else r
			var cc: int = (w - 1 - c) if flip_h else c
			var filled: bool = (rr + cc) <= (w + h) / 2
			if rr == 0 or cc == 0:
				filled = true
			bits[r * w + c] = 1 if filled else 0

	return (
		PuzzleScript
		. from_bits(
			p_id,
			p_title,
			w,
			h,
			bits,
			difficulty,
			source,
			"Aleatório",
			"Gerador",
		)
	)

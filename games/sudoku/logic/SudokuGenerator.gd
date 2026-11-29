extends RefCounted
## Gerador de puzzles de Sudoku com solução única e dificuldade validada pelo grader.
##
## Pipeline: grade completa aleatória (semente) -> remoção simétrica de pistas mantendo
## solução única -> classificação por técnica humana exigida -> aceita ou tenta de novo.
## Determinístico: a mesma semente e dificuldade produzem sempre o mesmo puzzle.

const Types = preload("res://games/sudoku/logic/SudokuTypes.gd")
const Solver = preload("res://games/sudoku/logic/SudokuSolver.gd")
const Grader = preload("res://games/sudoku/logic/SudokuGrader.gd")
const T = Types.Technique

const MAX_ATTEMPTS: int = 12


## Perfil de geração por dificuldade (CoreTypes.Difficulty: 0 Fácil, 1 Médio, 2 Difícil).
static func profile_for(difficulty: CoreTypes.Difficulty) -> Dictionary:
	match difficulty:
		CoreTypes.Difficulty.EASY:
			return {
				"min_clues": 36,
				"max_clues": 40,
				"min_technique": T.NONE,
				"max_technique": T.HIDDEN_SINGLE,
			}
		CoreTypes.Difficulty.HARD:
			return {
				"min_clues": 22,
				"max_clues": 28,
				"min_technique": T.POINTING,
				"max_technique": T.X_WING,
			}
	return {
		"min_clues": 29,
		"max_clues": 33,
		"min_technique": T.NONE,
		"max_technique": T.NAKED_PAIR,
	}


## Gera um puzzle. Retorna:
## { puzzle, solution, difficulty, seed, clues, max_technique, score, attempts, exact }
## `exact` = false quando, após MAX_ATTEMPTS, o melhor candidato não atendeu todo o perfil.
static func generate(difficulty: CoreTypes.Difficulty, seed_value: int) -> Dictionary:
	Types.warm_up()
	var profile: Dictionary = profile_for(difficulty)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_value

	var best: Dictionary = {}
	var best_distance: int = 1 << 30
	for attempt in range(1, MAX_ATTEMPTS + 1):
		var solution: PackedInt32Array = Solver.generate_full_grid(rng)
		var target_clues: int = rng.randi_range(
			int(profile["min_clues"]), int(profile["max_clues"])
		)
		var puzzle: PackedInt32Array = _dig_holes(solution, target_clues, rng)
		var analysis: Dictionary = Grader.analyze(puzzle)
		var candidate: Dictionary = {
			"puzzle": puzzle,
			"solution": solution,
			"difficulty": difficulty,
			"seed": seed_value,
			"clues": Types.count_filled(puzzle),
			"max_technique": int(analysis["max_technique"]),
			"score": int(analysis["score"]),
			"attempts": attempt,
			"exact": false,
		}
		var distance: int = _profile_distance(analysis, profile)
		if distance == 0:
			candidate["exact"] = true
			return candidate
		if distance < best_distance:
			best_distance = distance
			best = candidate
	return best


## Remove pistas em pares simétricos (rotação 180°) enquanto a solução continuar única,
## parando ao atingir `target_clues`.
static func _dig_holes(
	solution: PackedInt32Array, target_clues: int, rng: RandomNumberGenerator
) -> PackedInt32Array:
	var puzzle: PackedInt32Array = solution.duplicate()
	var order: PackedInt32Array = PackedInt32Array()
	for i in range(41):
		order.append(i)
	for i in range(order.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: int = order[i]
		order[i] = order[j]
		order[j] = tmp

	var clues: int = Types.CELLS
	for cell in order:
		if clues <= target_clues:
			break
		var mirror: int = Types.CELLS - 1 - cell
		var removing: int = 1 if mirror == cell else 2
		if clues - removing < target_clues - 1:
			continue
		var saved_a: int = puzzle[cell]
		var saved_b: int = puzzle[mirror]
		puzzle[cell] = 0
		puzzle[mirror] = 0
		if Solver.has_unique_solution(puzzle):
			clues -= removing
		else:
			puzzle[cell] = saved_a
			puzzle[mirror] = saved_b
	return puzzle


## 0 = atende o perfil; quanto maior, mais distante (prioriza ser resolvível por lógica).
static func _profile_distance(analysis: Dictionary, profile: Dictionary) -> int:
	if not bool(analysis["solved"]):
		return 1000
	var technique: int = int(analysis["max_technique"])
	var min_t: int = int(profile["min_technique"])
	var max_t: int = int(profile["max_technique"])
	if technique < min_t:
		return 10 * (min_t - technique)
	if technique > max_t:
		return 10 * (technique - max_t)
	return 0

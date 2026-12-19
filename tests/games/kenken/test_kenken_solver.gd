extends TestCase

const Types = preload("res://games/kenken/logic/KenKenTypes.gd")
const PuzzleScript = preload("res://games/kenken/logic/KenKenPuzzle.gd")
const Solver = preload("res://games/kenken/logic/KenKenSolver.gd")


func test_cage_evaluation_and_partial_consistency() -> void:
	var sol: PackedInt32Array = PackedInt32Array(
		[
			1,
			2,
			3,
			4,
			2,
			3,
			4,
			1,
			3,
			4,
			1,
			2,
			4,
			1,
			2,
			3,
		]
	)
	var cages: Array[Dictionary] = [
		{"cells": PackedInt32Array([0, 1]), "op": Types.Op.ADD, "target": 3},
		{"cells": PackedInt32Array([2, 3]), "op": Types.Op.SUB, "target": 1},
		{"cells": PackedInt32Array([4, 8]), "op": Types.Op.MUL, "target": 6},
		{"cells": PackedInt32Array([5, 6]), "op": Types.Op.ADD, "target": 7},
		{"cells": PackedInt32Array([7]), "op": Types.Op.NONE, "target": 1},
		{"cells": PackedInt32Array([9, 13]), "op": Types.Op.DIV, "target": 4},
		{"cells": PackedInt32Array([10, 14]), "op": Types.Op.DIV, "target": 2},
		{"cells": PackedInt32Array([11, 15]), "op": Types.Op.SUB, "target": 1},
		{"cells": PackedInt32Array([12]), "op": Types.Op.NONE, "target": 4},
	]
	var puzzle: PuzzleScript = PuzzleScript.create(4, cages, sol) as PuzzleScript
	assert_true(puzzle.is_valid())
	assert_eq(Solver.count_solutions(puzzle, 2), 1, "Puzzle 4x4 deve ter solução única.")

	# Testa consistência parcial de divisão e multiplicação
	var partial: PackedInt32Array = PackedInt32Array()
	partial.resize(16)
	partial.fill(0)
	partial[9] = 3
	assert_false(puzzle.is_cage_consistent_partial(5, partial), "3 não tem par ÷4 em 1..4.")
	partial[9] = 4
	assert_true(puzzle.is_cage_consistent_partial(5, partial))
	partial[4] = 4
	assert_false(puzzle.is_cage_consistent_partial(2, partial), "4 não divide 6.")


func test_solver_detects_multiple_solutions_and_builds_hints() -> void:
	var sol: PackedInt32Array = PackedInt32Array(
		[
			1,
			2,
			3,
			4,
			2,
			1,
			4,
			3,
			3,
			4,
			1,
			2,
			4,
			3,
			2,
			1,
		]
	)
	# Todas as jaulas de soma iguais aos pares simétricos permitem múltiplas soluções
	var cages: Array[Dictionary] = [
		{"cells": PackedInt32Array([0, 1]), "op": Types.Op.ADD, "target": 3},
		{"cells": PackedInt32Array([2, 3]), "op": Types.Op.ADD, "target": 7},
		{"cells": PackedInt32Array([4, 5]), "op": Types.Op.ADD, "target": 3},
		{"cells": PackedInt32Array([6, 7]), "op": Types.Op.ADD, "target": 7},
		{"cells": PackedInt32Array([8, 9]), "op": Types.Op.ADD, "target": 7},
		{"cells": PackedInt32Array([10, 11]), "op": Types.Op.ADD, "target": 3},
		{"cells": PackedInt32Array([12, 13]), "op": Types.Op.ADD, "target": 7},
		{"cells": PackedInt32Array([14, 15]), "op": Types.Op.ADD, "target": 3},
	]
	var ambig: PuzzleScript = PuzzleScript.create(4, cages, sol) as PuzzleScript
	assert_true(ambig.is_valid())
	assert_eq(Solver.count_solutions(ambig, 2), 2, "Deve detectar múltiplas soluções.")

	var empty_vals: PackedInt32Array = PackedInt32Array()
	empty_vals.resize(16)
	empty_vals.fill(0)
	var hint: Dictionary = Solver.find_hint(ambig, empty_vals)
	assert_false(hint.is_empty())
	assert_eq(int(hint["digit"]), sol[int(hint["cell"])])
	assert_false(str(hint["message"]).is_empty())

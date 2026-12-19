extends TestCase

const Types = preload("res://games/kenken/logic/KenKenTypes.gd")
const PuzzleScript = preload("res://games/kenken/logic/KenKenPuzzle.gd")
const Solver = preload("res://games/kenken/logic/KenKenSolver.gd")
const Generator = preload("res://games/kenken/logic/KenKenGenerator.gd")


func test_generator_is_deterministic_valid_and_unique_across_tiers() -> void:
	var p1: PuzzleScript = Generator.generate(CoreTypes.Difficulty.EASY, 101) as PuzzleScript
	var p2: PuzzleScript = Generator.generate(CoreTypes.Difficulty.EASY, 101) as PuzzleScript
	assert_eq(p1.to_dict(), p2.to_dict(), "Mesma semente deve gerar o mesmo puzzle.")

	for diff in CoreTypes.all_difficulties():
		var expected_n: int = Types.board_size_for(diff)
		for seed_val: int in [11, 42, 99]:
			var puzzle: PuzzleScript = Generator.generate(diff, seed_val) as PuzzleScript
			assert_eq(puzzle.size, expected_n)
			assert_true(puzzle.is_valid(), "Puzzle gerado deve ser válido.")
			assert_eq(
				Solver.count_solutions(puzzle, 2, 60000),
				1,
				(
					"Puzzle gerado deve ter solução única (%s seed %d)."
					% [CoreTypes.difficulty_label(diff), seed_val]
				),
			)
			# Verifica ausência de operações não permitidas na dificuldade
			var allowed: Array[int] = Types.allowed_ops_for(diff)
			for cage in puzzle.cages:
				var op: int = int(cage["op"])
				if op != Types.Op.NONE:
					assert_true(allowed.has(op), "Operação deve pertencer à dificuldade.")
				var cells: PackedInt32Array = cage["cells"] as PackedInt32Array
				assert_true(
					Generator._is_contiguous(cells, expected_n),
					"Toda jaula deve ser ortogonalmente contígua.",
				)

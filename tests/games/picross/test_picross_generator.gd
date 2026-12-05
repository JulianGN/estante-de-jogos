extends TestCase

const Types = preload("res://games/picross/logic/PicrossTypes.gd")
const PuzzleScript = preload("res://games/picross/logic/PicrossPuzzle.gd")
const Solver = preload("res://games/picross/logic/PicrossSolver.gd")
const Generator = preload("res://games/picross/logic/PicrossGenerator.gd")


func test_generator_is_deterministic_by_seed() -> void:
	var p1: PuzzleScript = Generator.generate(10, 10, CoreTypes.Difficulty.MEDIUM, 12345)
	var p2: PuzzleScript = Generator.generate(10, 10, CoreTypes.Difficulty.MEDIUM, 12345)
	assert_not_null(p1)
	assert_not_null(p2)
	assert_eq(p1.to_ascii_rows(), p2.to_ascii_rows())


func test_generated_puzzles_across_sizes_are_logic_solvable() -> void:
	var configs: Array = [
		[5, 5, CoreTypes.Difficulty.EASY, 101],
		[10, 10, CoreTypes.Difficulty.MEDIUM, 202],
		[15, 15, CoreTypes.Difficulty.HARD, 303],
		[7, 9, CoreTypes.Difficulty.MEDIUM, 404],
	]
	for cfg_raw: Variant in configs:
		var cfg: Array = cfg_raw as Array
		var w: int = int(cfg[0])
		var h: int = int(cfg[1])
		var diff: CoreTypes.Difficulty = cfg[2] as CoreTypes.Difficulty
		var seed_val: int = int(cfg[3])

		var t0: int = Time.get_ticks_msec()
		var puzzle: PuzzleScript = Generator.generate(w, h, diff, seed_val)
		var elapsed_ms: int = Time.get_ticks_msec() - t0
		assert_not_null(puzzle)
		assert_eq(puzzle.width, w)
		assert_eq(puzzle.height, h)
		assert_true(elapsed_ms < 500, "Geração %dx%d levou %dms." % [w, h, elapsed_ms])
		assert_true(
			Solver.is_uniquely_solvable(puzzle, true),
			"Puzzle gerado %dx%d (seed %d) deve ser solúvel por lógica pura." % [w, h, seed_val],
		)

extends TestCase

const Types = preload("res://games/minesweeper/logic/MinesweeperTypes.gd")
const Generator = preload("res://games/minesweeper/logic/MinesweeperGenerator.gd")
const Solver = preload("res://games/minesweeper/logic/MinesweeperSolver.gd")


func test_generator_is_deterministic_and_protects_first_click_zone() -> void:
	var cfg: Dictionary = Types.config_for(CoreTypes.Difficulty.EASY)
	var cols: int = int(cfg["cols"])
	var rows: int = int(cfg["rows"])
	var mines_count: int = int(cfg["mines"])
	var first_idx: int = Types.index_of(4, 3, cols)

	var gen_a: Dictionary = Generator.generate(cols, rows, mines_count, first_idx, 4242)
	var gen_b: Dictionary = Generator.generate(cols, rows, mines_count, first_idx, 4242)
	assert_true(bool(gen_a["no_guess"]))
	assert_eq(gen_a["mines"] as PackedByteArray, gen_b["mines"] as PackedByteArray)

	var mines: PackedByteArray = gen_a["mines"] as PackedByteArray
	var counts: PackedInt32Array = gen_a["counts"] as PackedInt32Array
	assert_eq(mines[first_idx], 0)
	assert_eq(counts[first_idx], 0, "Primeiro toque deve abrir zona 3x3 limpa.")


func test_generator_guarantees_no_guess_across_all_difficulties_in_budget() -> void:
	var total_start_ms: int = Time.get_ticks_msec()
	var diffs: Array[CoreTypes.Difficulty] = [
		CoreTypes.Difficulty.EASY,
		CoreTypes.Difficulty.MEDIUM,
		CoreTypes.Difficulty.HARD,
	]

	for diff in diffs:
		var cfg: Dictionary = Types.config_for(diff)
		var cols: int = int(cfg["cols"])
		var rows: int = int(cfg["rows"])
		var mine_count: int = int(cfg["mines"])
		var neighbors: Array[PackedInt32Array] = Types.build_neighbor_table(cols, rows)
		@warning_ignore("integer_division")
		var center_idx: int = Types.index_of(rows / 2, cols / 2, cols)

		for seed_offset in range(3):
			var seed_val: int = 1000 + int(diff) * 100 + seed_offset
			var res: Dictionary = Generator.generate(cols, rows, mine_count, center_idx, seed_val)
			assert_true(
				bool(res.get("no_guess", false)),
				"Falha No-Guess em diff=%d seed=%d" % [int(diff), seed_val],
			)
			var mines: PackedByteArray = res["mines"] as PackedByteArray
			var counts: PackedInt32Array = res["counts"] as PackedInt32Array
			assert_true(
				Solver.is_solvable_without_guessing(
					cols, rows, mines, counts, mine_count, center_idx, neighbors
				)
			)

	var elapsed_ms: int = Time.get_ticks_msec() - total_start_ms
	assert_true(
		elapsed_ms < 4000,
		"Geração de 9 tabuleiros No-Guess excedeu orçamento (%d ms)." % elapsed_ms,
	)

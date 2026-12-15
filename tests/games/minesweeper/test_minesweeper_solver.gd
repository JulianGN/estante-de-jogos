extends TestCase

const Types = preload("res://games/minesweeper/logic/MinesweeperTypes.gd")
const Solver = preload("res://games/minesweeper/logic/MinesweeperSolver.gd")


func test_single_cell_and_subset_1_2_1_deduction() -> void:
	# Grade 5x3 com minas em (0,1) e (0,3):
	# Linha 2 toda 0 -> clique inicial (2,2) abre linha 2 e linha 1 [1, 1, 2, 1, 1].
	# Comparação subset (1,0)-(1,1) deduz (0,2) seguro e resolve todo o campo sem chute.
	var cols: int = 5
	var rows: int = 3
	var neighbors: Array[PackedInt32Array] = Types.build_neighbor_table(cols, rows)
	var mines: PackedByteArray = _alloc_bytes(cols * rows)
	mines[Types.index_of(0, 1, cols)] = 1
	mines[Types.index_of(0, 3, cols)] = 1
	var counts: PackedInt32Array = Types.compute_adjacent_counts(cols, rows, mines, neighbors)

	assert_true(
		Solver.is_solvable_without_guessing(
			cols, rows, mines, counts, 2, Types.index_of(2, 2, cols), neighbors
		)
	)

	var revealed: PackedByteArray = _alloc_bytes(cols * rows)
	for r in range(1, 3):
		for c in range(cols):
			revealed[Types.index_of(r, c, cols)] = 1
	var flagged: PackedByteArray = _alloc_bytes(cols * rows)

	var hint: Dictionary = Solver.find_hint(
		cols, rows, mines, counts, revealed, flagged, 2, neighbors
	)
	assert_true(bool(hint.get("found", false)))
	var action: String = str(hint.get("action", ""))
	assert_true(action == "reveal" or action == "flag")
	if action == "reveal":
		assert_eq(mines[int(hint["index"])], 0)
	else:
		assert_eq(mines[int(hint["index"])], 1)


func test_global_mine_count_and_unflag_hint() -> void:
	var cols: int = 4
	var rows: int = 4
	var neighbors: Array[PackedInt32Array] = Types.build_neighbor_table(cols, rows)
	var mines: PackedByteArray = _alloc_bytes(cols * rows)
	mines[Types.index_of(3, 3, cols)] = 1
	var counts: PackedInt32Array = Types.compute_adjacent_counts(cols, rows, mines, neighbors)

	# Todas abertas menos (3,3) e (0,3) sem números tocando (0,3): contagem global fecha!
	var revealed: PackedByteArray = _alloc_bytes(cols * rows)
	for i in range(cols * rows):
		if i != Types.index_of(3, 3, cols):
			revealed[i] = 1
	var flagged: PackedByteArray = _alloc_bytes(cols * rows)

	# Coloca bandeira errada em (0,0) -> find_hint deve apontar unflag primeiro
	flagged[0] = 1
	revealed[0] = 0
	var bad_flag_hint: Dictionary = Solver.find_hint(
		cols, rows, mines, counts, revealed, flagged, 1, neighbors
	)
	assert_true(bool(bad_flag_hint["found"]))
	assert_eq(str(bad_flag_hint["action"]), "unflag")
	assert_eq(int(bad_flag_hint["index"]), 0)

	# Remove bandeira errada -> (3,3) sobra como única casa fechada com 1 mina restante
	flagged[0] = 0
	revealed[0] = 1
	var global_hint: Dictionary = Solver.find_hint(
		cols, rows, mines, counts, revealed, flagged, 1, neighbors
	)
	assert_true(bool(global_hint["found"]))
	assert_eq(str(global_hint["action"]), "flag")
	assert_eq(int(global_hint["index"]), Types.index_of(3, 3, cols))


func test_ambiguous_50_50_requires_guessing() -> void:
	# 3x3 com 1 mina no canto (2,2), mas (2,1) e (2,2) isoladas? Não, 2x2 com 1 mina isolado:
	# Em 4x2: (0,0)=0, (1,0)=0; (0,1)=1, (1,1)=1 e (0,2)=mina? Não, (0,2) e (1,2) com 1 mina
	# onde (0,0),(1,0),(0,1),(1,1),(0,3),(1,3) dão exatamente 1 mina para {(0,2),(1,2)} -> 50/50!
	var cols: int = 4
	var rows: int = 2
	var neighbors: Array[PackedInt32Array] = Types.build_neighbor_table(cols, rows)
	var mines: PackedByteArray = _alloc_bytes(cols * rows)
	mines[Types.index_of(0, 2, cols)] = 1
	var counts: PackedInt32Array = Types.compute_adjacent_counts(cols, rows, mines, neighbors)

	assert_false(
		Solver.is_solvable_without_guessing(
			cols, rows, mines, counts, 1, Types.index_of(0, 0, cols), neighbors
		),
		"Configuração 50/50 pura deve ser rejeitada pelo solver No-Guess.",
	)


func _alloc_bytes(total: int) -> PackedByteArray:
	var arr: PackedByteArray = PackedByteArray()
	var err: Error = arr.resize(total)
	assert_eq(err, OK)
	arr.fill(0)
	return arr

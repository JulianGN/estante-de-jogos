extends TestCase

const Types = preload("res://games/2048/logic/Game2048Types.gd")
const Rules = preload("res://games/2048/logic/Game2048Rules.gd")


func test_double_merge_and_no_cascade() -> void:
	# [2, 2, 2, 2] -> [4, 4, 0, 0] (+8)
	var b1: PackedInt32Array = PackedInt32Array(
		[
			2,
			2,
			2,
			2,
			0,
			0,
			0,
			0,
			0,
			0,
			0,
			0,
			0,
			0,
			0,
			0,
		]
	)
	var r1: Dictionary = Rules.apply_move(b1, 4, Types.Direction.LEFT)
	assert_true(bool(r1["moved"]))
	assert_eq(int(r1["score_gained"]), 8)
	assert_eq(
		r1["board"] as PackedInt32Array,
		PackedInt32Array([4, 4, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]),
	)
	assert_eq((r1["merges"] as Array).size(), 2)

	# Não-cascata: [2, 2, 4, 0] -> [4, 4, 0, 0], nunca [8, 0, 0, 0]
	var b2: PackedInt32Array = PackedInt32Array(
		[
			2,
			2,
			4,
			0,
			4,
			2,
			2,
			0,
			0,
			0,
			0,
			0,
			0,
			0,
			0,
			0,
		]
	)
	var r2: Dictionary = Rules.apply_move(b2, 4, Types.Direction.LEFT)
	assert_true(bool(r2["moved"]))
	assert_eq(int(r2["score_gained"]), 8)
	assert_eq(
		r2["board"] as PackedInt32Array,
		PackedInt32Array([4, 4, 0, 0, 4, 4, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]),
	)


func test_all_four_directions_and_movement_metadata() -> void:
	var board: PackedInt32Array = PackedInt32Array(
		[
			0,
			2,
			0,
			2,
			0,
			0,
			4,
			0,
			0,
			0,
			4,
			0,
			8,
			0,
			0,
			8,
		]
	)

	var right: Dictionary = Rules.apply_move(board, 4, Types.Direction.RIGHT)
	assert_true(bool(right["moved"]))
	assert_eq(int(right["score_gained"]), 20)
	var right_b: PackedInt32Array = right["board"] as PackedInt32Array
	assert_eq(right_b[3], 4)
	assert_eq(right_b[7], 4)
	assert_eq(right_b[11], 4)
	assert_eq(right_b[15], 16)

	var up: Dictionary = Rules.apply_move(board, 4, Types.Direction.UP)
	assert_true(bool(up["moved"]))
	assert_eq(int(up["score_gained"]), 8)
	var up_b: PackedInt32Array = up["board"] as PackedInt32Array
	assert_eq(up_b[0], 8)
	assert_eq(up_b[1], 2)
	assert_eq(up_b[2], 8)
	assert_eq(up_b[3], 2)
	assert_eq(up_b[7], 8)

	var down: Dictionary = Rules.apply_move(board, 4, Types.Direction.DOWN)
	assert_true(bool(down["moved"]))
	assert_eq(int(down["score_gained"]), 8)
	var down_b: PackedInt32Array = down["board"] as PackedInt32Array
	assert_eq(down_b[12], 8)
	assert_eq(down_b[13], 2)
	assert_eq(down_b[14], 8)
	assert_eq(down_b[15], 8)
	assert_eq(down_b[11], 2)

	var moves_meta: Array = down["movements"] as Array
	assert_eq(moves_meta.size(), 6, "Todas as 6 peças originais devem ter registro de movimento.")


func test_five_by_five_and_noop_move() -> void:
	var b5: PackedInt32Array = Types.empty_board(5)
	b5[0] = 2
	b5[4] = 2
	b5[20] = 4
	var res: Dictionary = Rules.apply_move(b5, 5, Types.Direction.LEFT)
	assert_true(bool(res["moved"]))
	var out5: PackedInt32Array = res["board"] as PackedInt32Array
	assert_eq(out5[0], 4)
	assert_eq(out5[4], 0)
	assert_eq(out5[20], 4)

	# Movimento sem efeito retorna moved=false e score_gained=0
	var noop_res: Dictionary = Rules.apply_move(out5, 5, Types.Direction.LEFT)
	assert_false(bool(noop_res["moved"]))
	assert_eq(int(noop_res["score_gained"]), 0)


func test_has_valid_moves_detection() -> void:
	var locked: PackedInt32Array = PackedInt32Array(
		[
			2,
			4,
			8,
			16,
			16,
			8,
			4,
			2,
			2,
			4,
			8,
			16,
			16,
			8,
			4,
			2,
		]
	)
	assert_false(Rules.has_valid_moves(locked, 4))

	var horizontal_pair: PackedInt32Array = locked.duplicate()
	horizontal_pair[1] = 2
	assert_true(Rules.has_valid_moves(horizontal_pair, 4))

	var vertical_pair: PackedInt32Array = locked.duplicate()
	vertical_pair[4] = 2
	assert_true(Rules.has_valid_moves(vertical_pair, 4))

	var with_zero: PackedInt32Array = locked.duplicate()
	with_zero[15] = 0
	assert_true(Rules.has_valid_moves(with_zero, 4))

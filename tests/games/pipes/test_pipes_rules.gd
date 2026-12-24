extends TestCase

const Types = preload("res://games/pipes/logic/PipesTypes.gd")
const BoardState = preload("res://games/pipes/logic/PipesBoardState.gd")


func test_mask_rotation_and_kind_classification() -> void:
	assert_eq(Types.rotate_mask(Types.DIR_TOP, 1), Types.DIR_RIGHT)
	assert_eq(Types.rotate_mask(Types.DIR_RIGHT, 1), Types.DIR_BOTTOM)
	assert_eq(Types.rotate_mask(Types.DIR_BOTTOM, 1), Types.DIR_LEFT)
	assert_eq(Types.rotate_mask(Types.DIR_LEFT, 1), Types.DIR_TOP)
	assert_eq(
		Types.rotate_mask(Types.DIR_TOP | Types.DIR_BOTTOM, 1), Types.DIR_LEFT | Types.DIR_RIGHT
	)

	assert_eq(Types.kind_from_mask(0), Types.PipeKind.EMPTY)
	assert_eq(Types.kind_from_mask(Types.DIR_TOP), Types.PipeKind.END)
	assert_eq(Types.kind_from_mask(Types.DIR_LEFT | Types.DIR_RIGHT), Types.PipeKind.STRAIGHT)
	assert_eq(Types.kind_from_mask(Types.DIR_TOP | Types.DIR_RIGHT), Types.PipeKind.CORNER)
	assert_eq(
		Types.kind_from_mask(Types.DIR_TOP | Types.DIR_RIGHT | Types.DIR_BOTTOM),
		Types.PipeKind.TEE,
	)
	assert_eq(Types.kind_from_mask(15), Types.PipeKind.CROSS)

	assert_eq(
		Types.min_clockwise_turns(
			Types.DIR_LEFT | Types.DIR_RIGHT, Types.DIR_TOP | Types.DIR_BOTTOM
		),
		1,
	)
	assert_eq(Types.min_clockwise_turns(15, 15), 0)


func test_flow_propagation_leaks_and_win_detection() -> void:
	# 2x2 simples: fonte em (0,0) -> direita (1,0) -> baixo (1,1) -> esquerda (0,1)
	var base: PackedInt32Array = PackedInt32Array(
		[
			Types.DIR_RIGHT,
			Types.DIR_LEFT | Types.DIR_BOTTOM,
			Types.DIR_RIGHT,
			Types.DIR_TOP | Types.DIR_LEFT,
		]
	)
	var fixed: PackedByteArray = PackedByteArray([1, 0, 0, 0])
	var terms: PackedByteArray = PackedByteArray([0, 0, 1, 0])
	var solved_rot: PackedInt32Array = PackedInt32Array([0, 0, 0, 0])

	var solved: RefCounted = BoardState.create(2, 2, 0, base, solved_rot, fixed, terms)
	assert_true(solved.is_valid())
	assert_true(solved.is_won())
	var flow_ok: Dictionary = solved.compute_flow()
	assert_eq(int(flow_ok["leaks"]), 0)
	assert_eq(int(flow_ok["wet_terminals"]), 1)

	# Gira (1,0) uma vez: quebra a conexão e gera vazamento.
	assert_true(solved.rotate_cell(1, 1))
	assert_false(solved.is_won())
	var flow_bad: Dictionary = solved.compute_flow()
	assert_true(int(flow_bad["leaks"]) > 0)
	assert_eq(int(flow_bad["wet_terminals"]), 0)
	# Peça fixa (fonte) não pode girar.
	assert_false(solved.rotate_cell(0, 1))


func test_board_state_serialization_roundtrip() -> void:
	var base: PackedInt32Array = PackedInt32Array(
		[Types.DIR_RIGHT, Types.DIR_LEFT | Types.DIR_BOTTOM, 0, Types.DIR_TOP]
	)
	var rot: PackedInt32Array = PackedInt32Array([0, 2, 0, 1])
	var fixed: PackedByteArray = PackedByteArray([1, 0, 0, 0])
	var terms: PackedByteArray = PackedByteArray([0, 0, 0, 1])
	var orig: RefCounted = BoardState.create(2, 2, 0, base, rot, fixed, terms)
	var restored: RefCounted = BoardState.from_dict(orig.to_dict())
	assert_not_null(restored)
	assert_eq(int(restored.get_active_mask(1)), int(orig.get_active_mask(1)))
	assert_null(BoardState.from_dict({"cols": 1, "rows": 1}))

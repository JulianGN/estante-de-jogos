extends TestCase

const Types = preload("res://games/klotski/logic/KlotskiTypes.gd")
const Piece = preload("res://games/klotski/logic/KlotskiPiece.gd")
const Move = preload("res://games/klotski/logic/KlotskiMove.gd")
const State = preload("res://games/klotski/logic/KlotskiState.gd")
const Levels = preload("res://games/klotski/logic/KlotskiLevels.gd")


func test_state_validation_detects_overlap_and_missing_goal() -> void:
	var overlap: RefCounted = (
		State
		. create(
			[
				Piece.create(0, Types.PieceKind.GOAL, 1, 0),
				Piece.create(1, Types.PieceKind.SINGLE, 1, 0),
			]
		)
	)
	assert_false(overlap.is_valid(), "Peças sobrepostas devem invalidar o estado.")

	var no_goal: RefCounted = (
		State
		. create(
			[
				Piece.create(0, Types.PieceKind.SINGLE, 0, 0),
				Piece.create(1, Types.PieceKind.VERTICAL, 2, 0),
			]
		)
	)
	assert_false(no_goal.is_valid(), "Tabuleiro sem bloco principal deve ser inválido.")

	var out_of_bounds: RefCounted = (
		State
		. create(
			[
				Piece.create(0, Types.PieceKind.GOAL, 3, 0),
			]
		)
	)
	assert_false(out_of_bounds.is_valid(), "Bloco principal fora da grade deve ser inválido.")


func test_opening_level_legal_moves_and_win_detection() -> void:
	var lvl: Dictionary = Levels.find_level("easy_01_abertura")
	assert_false(lvl.is_empty())
	var state: RefCounted = Levels.build_state(lvl)
	assert_true(state.is_valid())
	assert_false(state.is_won())

	var goal: RefCounted = state.get_goal_piece()
	assert_not_null(goal)
	var mv_down: RefCounted = Move.create(int(goal.id), 1, 2, 1, 3)
	assert_true(state.is_legal_move(mv_down))

	var won_state: RefCounted = state.apply_move(mv_down)
	assert_not_null(won_state)
	assert_true(won_state.is_won())
	assert_false(state.is_won(), "Aplicar movimento não deve mutar o estado original.")


func test_multi_step_slide_and_collision_blocking() -> void:
	var state: RefCounted = (
		State
		. create(
			[
				Piece.create(0, Types.PieceKind.GOAL, 0, 0),
				Piece.create(1, Types.PieceKind.SINGLE, 0, 2),
			]
		)
	)
	assert_true(state.is_valid())
	# Peça 1 pode deslizar 1, 2 ou 3 casas para a direita na linha 2.
	var max_r: int = int(state.get_max_slide_distance(1, Vector2i(1, 0)))
	assert_eq(max_r, 3)
	var slide_3: RefCounted = Move.create(1, 0, 2, 3, 2)
	assert_true(state.is_legal_move(slide_3))
	# Movimento diagonal é sempre inválido.
	var diag: RefCounted = Move.create(1, 0, 2, 1, 3)
	assert_false(state.is_legal_move(diag))
	# Bloco principal não pode descer atravessando a peça 1.
	var blocked: RefCounted = Move.create(0, 0, 0, 0, 2)
	assert_false(state.is_legal_move(blocked))


func test_canonical_key_matches_horizontal_mirror() -> void:
	var left_state: RefCounted = (
		State
		. create(
			[
				Piece.create(0, Types.PieceKind.GOAL, 0, 0),
				Piece.create(1, Types.PieceKind.VERTICAL, 2, 0),
				Piece.create(2, Types.PieceKind.HORIZONTAL, 0, 2),
			]
		)
	)
	var right_state: RefCounted = (
		State
		. create(
			[
				Piece.create(0, Types.PieceKind.GOAL, 2, 0),
				Piece.create(1, Types.PieceKind.VERTICAL, 1, 0),
				Piece.create(2, Types.PieceKind.HORIZONTAL, 2, 2),
			]
		)
	)
	assert_eq(
		left_state.canonical_key(true),
		right_state.canonical_key(true),
		"Estados espelhados horizontalmente devem compartilhar chave canônica.",
	)


func test_state_serialization_roundtrip_and_rejection() -> void:
	var lvl: Dictionary = Levels.find_level("hard_03_classico")
	var original: RefCounted = Levels.build_state(lvl)
	var restored: RefCounted = State.from_dict(original.to_dict())
	assert_not_null(restored)
	assert_eq(original.canonical_key(false), restored.canonical_key(false))
	assert_null(State.from_dict({"pieces": "invalido"}))
	assert_null(State.from_dict({"pieces": [{"id": 0, "kind": "single", "col": 9, "row": 0}]}))

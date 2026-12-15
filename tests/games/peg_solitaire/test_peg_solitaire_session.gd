extends TestCase

const Types = preload("res://games/peg_solitaire/logic/PegSolitaireTypes.gd")
const BoardDef = preload("res://games/peg_solitaire/logic/PegSolitaireBoardDef.gd")
const Rules = preload("res://games/peg_solitaire/logic/PegSolitaireRules.gd")
const SessionScript = preload("res://games/peg_solitaire/logic/PegSolitaireSession.gd")


func test_create_initial_state_and_undo() -> void:
	var session: SessionScript = SessionScript.create(CoreTypes.Difficulty.MEDIUM)
	assert_eq(session.board_shape, Types.BoardShape.ENGLISH)
	assert_eq(session.get_pegs_remaining(), 32)
	assert_eq(session.moves_count, 0)
	assert_false(session.has_progress())
	assert_false(session.can_undo())

	# Primeiro salto válido no Inglês: (3,1)=22 -> (3,3)=24
	var move_res: Dictionary = session.try_move(22, 24)
	assert_true(bool(move_res.get("moved", false)))
	assert_eq(int(move_res.get("over", -1)), 23)
	assert_eq(session.get_pegs_remaining(), 31)
	assert_eq(session.moves_count, 1)
	assert_true(session.has_progress())
	assert_true(session.can_undo())

	# Segundo salto: (1,2)=9 -> (3,2)=23
	var second_res: Dictionary = session.try_move(9, 23)
	assert_true(bool(second_res.get("moved", false)))
	assert_eq(session.get_pegs_remaining(), 30)
	assert_eq(session.moves_count, 2)

	# Desfaz ambos e verifica retorno exato ao estado inicial
	var undo_one: Dictionary = session.undo()
	assert_true(bool(undo_one.get("undone", false)))
	assert_eq(session.get_pegs_remaining(), 31)
	assert_eq(session.moves_count, 1)
	assert_eq(session.undos_used, 1)

	var undo_two: Dictionary = session.undo()
	assert_true(bool(undo_two.get("undone", false)))
	assert_eq(session.get_pegs_remaining(), 32)
	assert_eq(session.moves_count, 0)
	assert_false(session.has_progress())
	assert_false(session.can_undo())


func test_undo_blocked_after_game_over() -> void:
	var def: BoardDef = BoardDef.for_difficulty(CoreTypes.Difficulty.MEDIUM)
	var board: PackedInt32Array = _empty_valid_board(def)
	board[def.index_of(3, 2)] = Types.CellState.PEG
	board[def.index_of(3, 3)] = Types.CellState.PEG

	var session: SessionScript = SessionScript.create_from_board(CoreTypes.Difficulty.MEDIUM, board)
	assert_false(session.is_game_over())
	var res: Dictionary = session.try_move(def.index_of(3, 2), def.index_of(3, 4))
	assert_true(bool(res.get("moved", false)))
	assert_true(session.is_won())
	assert_true(session.is_game_over())
	assert_false(session.can_undo(), "Não deve permitir desfazer após concluir a partida.")
	assert_false(bool(session.undo().get("undone", false)))


func test_serialization_roundtrip_and_validation() -> void:
	var session: SessionScript = SessionScript.create(CoreTypes.Difficulty.EASY)
	session.elapsed_seconds = 37
	assert_true(bool(session.try_move(10, 0).get("moved", false)))
	assert_true(bool(session.try_move(12, 10).get("moved", false)))

	var saved: Dictionary = session.to_dict()
	var restored: SessionScript = SessionScript.from_dict(saved) as SessionScript
	assert_not_null(restored)
	assert_eq(restored.difficulty, CoreTypes.Difficulty.EASY)
	assert_eq(restored.board_shape, Types.BoardShape.TRIANGULAR)
	assert_eq(restored.elapsed_seconds, 37)
	assert_eq(restored.moves_count, 2)
	assert_eq(restored.get_pegs_remaining(), 12)
	assert_true(restored.can_undo())

	assert_true(bool(restored.undo().get("undone", false)))
	assert_eq(restored.get_pegs_remaining(), 13)

	# Save inválido (versão errada / forma incompatível / tamanho inválido) deve retornar null
	var bad_version: Dictionary = saved.duplicate(true)
	bad_version["version"] = 99
	assert_null(SessionScript.from_dict(bad_version))

	var bad_shape: Dictionary = saved.duplicate(true)
	bad_shape["shape"] = "european"
	assert_null(SessionScript.from_dict(bad_shape))

	var bad_board: Dictionary = saved.duplicate(true)
	bad_board["board"] = [1, 0, 1]
	assert_null(SessionScript.from_dict(bad_board))


func _empty_valid_board(def: BoardDef) -> PackedInt32Array:
	var board: PackedInt32Array = def.create_initial_board()
	for i in range(board.size()):
		if def.is_valid_cell(i):
			board[i] = Types.CellState.EMPTY
	return board

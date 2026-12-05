extends TestCase

const Types = preload("res://games/2048/logic/Game2048Types.gd")
const SessionScript = preload("res://games/2048/logic/Game2048Session.gd")


func test_deterministic_seed_and_difficulty_configs() -> void:
	var s1: SessionScript = SessionScript.create(CoreTypes.Difficulty.MEDIUM, 777)
	var s2: SessionScript = SessionScript.create(CoreTypes.Difficulty.MEDIUM, 777)
	assert_eq(s1.board, s2.board)
	assert_eq(s1.board_size, 4)
	assert_eq(s1.max_undos, 3)

	var non_zero: int = 0
	for v in s1.board:
		if v != 0:
			non_zero += 1
	assert_eq(non_zero, 2, "Partida inicial deve começar com 2 blocos.")

	var easy: SessionScript = SessionScript.create(CoreTypes.Difficulty.EASY, 10)
	assert_eq(easy.board_size, 5)
	assert_eq(easy.board.size(), 25)
	assert_eq(easy.max_undos, -1)
	assert_eq(easy.get_remaining_undos(), -1)

	var hard: SessionScript = SessionScript.create(CoreTypes.Difficulty.HARD, 10)
	assert_eq(hard.board_size, 4)
	assert_eq(hard.max_undos, 0)
	assert_eq(hard.get_remaining_undos(), 0)
	assert_eq(hard.four_chance, Types.HARD_FOUR_CHANCE)


func test_undo_limits_across_difficulties() -> void:
	# Médio: máximo 3 undos
	var med_board: PackedInt32Array = PackedInt32Array(
		[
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
			0,
			0,
		]
	)
	var med: SessionScript = SessionScript.create_from_board(
		CoreTypes.Difficulty.MEDIUM, med_board, 123
	)
	var dirs: Array[int] = [
		Types.Direction.LEFT,
		Types.Direction.RIGHT,
		Types.Direction.DOWN,
		Types.Direction.UP,
	]
	for d in dirs:
		assert_true(bool(med.move(d)["moved"]))

	assert_true(med.undo())
	assert_true(med.undo())
	assert_true(med.undo())
	assert_eq(med.get_remaining_undos(), 0)
	assert_false(med.can_undo(), "Médio deve bloquear o 4º undo.")
	assert_false(med.undo())

	# Difícil: undo desabilitado
	var hard: SessionScript = SessionScript.create_from_board(
		CoreTypes.Difficulty.HARD, med_board, 123
	)
	assert_true(bool(hard.move(Types.Direction.LEFT)["moved"]))
	assert_false(hard.can_undo())
	assert_false(hard.undo())

	# Fácil: undo restaura tabuleiro e pontos
	var easy_board: PackedInt32Array = Types.empty_board(5)
	easy_board[0] = 4
	easy_board[1] = 4
	var easy: SessionScript = SessionScript.create_from_board(
		CoreTypes.Difficulty.EASY, easy_board, 99
	)
	assert_false(easy.has_progress())
	assert_true(bool(easy.move(Types.Direction.LEFT)["moved"]))
	assert_true(easy.has_progress())
	assert_eq(easy.score, 8)
	assert_true(easy.undo())
	assert_false(easy.has_progress())
	assert_eq(easy.score, 0)
	assert_eq(easy.board[0], 4)
	assert_eq(easy.board[1], 4)


func test_victory_and_endless_mode_transition() -> void:
	var board: PackedInt32Array = PackedInt32Array(
		[
			1024,
			1024,
			0,
			0,
			2048,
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
	# Caso sem 2048 prévio: atinge 2048 no movimento
	board[4] = 0
	var session: SessionScript = SessionScript.create_from_board(
		CoreTypes.Difficulty.MEDIUM, board, 42
	)
	var res: Dictionary = session.move(Types.Direction.LEFT)
	assert_true(bool(res["moved"]))
	assert_true(bool(res["just_won"]))
	assert_eq(int(res["score_gained"]), 2048)
	assert_true(session.won)
	assert_true(session.is_awaiting_endless_choice())

	# Bloqueia movimentos enquanto aguarda escolha de modo infinito
	assert_false(bool(session.move(Types.Direction.RIGHT)["moved"]))

	# Ativa modo infinito e alcança 4096 sem re-disparar just_won
	session.enable_endless_mode()
	assert_false(session.is_awaiting_endless_choice())
	session.board[1] = 2048
	var res2: Dictionary = session.move(Types.Direction.LEFT)
	assert_true(bool(res2["moved"]))
	assert_false(bool(res2["just_won"]))
	assert_eq(session.get_max_tile(), 4096)


func test_serialization_roundtrip_and_validation() -> void:
	var session: SessionScript = SessionScript.create(CoreTypes.Difficulty.EASY, 555)
	assert_true(bool(session.move(Types.Direction.LEFT)["moved"]))
	session.elapsed_seconds = 95
	session.win_reported = true
	session.won = true
	session.endless_mode = true

	var raw: Dictionary = session.to_dict()
	var restored: SessionScript = SessionScript.from_dict(raw)
	assert_not_null(restored)
	assert_eq(restored.difficulty, CoreTypes.Difficulty.EASY)
	assert_eq(restored.board_size, 5)
	assert_eq(restored.board, session.board)
	assert_eq(restored.score, session.score)
	assert_eq(restored.moves_count, session.moves_count)
	assert_eq(restored.elapsed_seconds, 95)
	assert_true(restored.won)
	assert_true(restored.endless_mode)
	assert_true(restored.win_reported)

	# Rejeita payloads inválidos
	var bad_version: Dictionary = raw.duplicate(true)
	bad_version["version"] = 99
	assert_null(SessionScript.from_dict(bad_version))

	var bad_tile: Dictionary = raw.duplicate(true)
	var arr: Array = (bad_tile["board"] as Array).duplicate()
	arr[0] = 3
	bad_tile["board"] = arr
	assert_null(SessionScript.from_dict(bad_tile))

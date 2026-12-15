extends TestCase

const Types = preload("res://games/minesweeper/logic/MinesweeperTypes.gd")
const SessionScript = preload("res://games/minesweeper/logic/MinesweeperSession.gd")


func test_first_click_generation_flood_flags_chording_and_win() -> void:
	var session: SessionScript = SessionScript.create(CoreTypes.Difficulty.EASY, 321)
	assert_false(session.generated)
	assert_false(session.has_progress())

	var first_res: Dictionary = session.reveal(27)
	assert_true(bool(first_res["changed"]))
	assert_false(bool(first_res["exploded"]))
	assert_true(session.generated)
	assert_true((first_res["opened_cells"] as Array).size() >= 9)
	assert_true(session.has_progress())

	# Usa dica após geração
	assert_true(session.can_use_hint())
	var hint_res: Dictionary = session.use_hint()
	assert_true(bool(hint_res["used"]))
	assert_eq(session.hints_used, 1)

	# Testa chording seguro e vitória em campo controlado 8x10
	var custom_mines: PackedByteArray = _alloc_bytes(80)
	custom_mines[0] = 1
	var win_sess: SessionScript = SessionScript.create_from_mines(
		CoreTypes.Difficulty.EASY, custom_mines, 5
	)
	assert_true(bool(win_sess.toggle_flag(0)["flagged"]))
	assert_eq(win_sess.remaining_mines(), 0)
	# Toca em (0,1)=1 que já tem 1 bandeira adjacente -> chord abre tudo e vence!
	assert_true(bool(win_sess.reveal(1)["changed"]))
	assert_true(bool(win_sess.reveal(1)["changed"]) == false or win_sess.is_won())
	assert_true(win_sess.is_won())


func test_loss_and_serialization_roundtrip() -> void:
	var custom_mines: PackedByteArray = _alloc_bytes(80)
	custom_mines[0] = 1
	custom_mines[79] = 1
	var session: SessionScript = SessionScript.create_from_mines(
		CoreTypes.Difficulty.EASY, custom_mines, 99
	)
	session.elapsed_seconds = 18
	assert_true(bool(session.toggle_flag(0)["changed"]))

	var saved: Dictionary = session.to_dict()
	var restored: SessionScript = SessionScript.from_dict(saved) as SessionScript
	assert_not_null(restored)
	assert_eq(restored.elapsed_seconds, 18)
	assert_eq(restored.flags_count, 1)
	assert_false(restored.is_game_over())

	# Save inválido deve retornar null
	var bad_ver: Dictionary = saved.duplicate(true)
	bad_ver["version"] = 99
	assert_null(SessionScript.from_dict(bad_ver))

	var bad_dims: Dictionary = saved.duplicate(true)
	bad_dims["cols"] = 99
	assert_null(SessionScript.from_dict(bad_dims))

	# Detonar mina restante encerra como derrota
	var boom: Dictionary = restored.reveal(79)
	assert_true(bool(boom["exploded"]))
	assert_true(restored.is_lost())
	assert_eq(restored.exploded_index, 79)


func _alloc_bytes(total: int) -> PackedByteArray:
	var arr: PackedByteArray = PackedByteArray()
	var err: Error = arr.resize(total)
	assert_eq(err, OK)
	arr.fill(0)
	return arr

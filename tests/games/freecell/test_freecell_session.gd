extends TestCase

const Types = preload("res://games/freecell/logic/FreeCellTypes.gd")
const SessionScript = preload("res://games/freecell/logic/FreeCellSession.gd")


func test_basic_moves_free_cells_foundations_and_undo() -> void:
	var session: SessionScript = _make_empty_session(CoreTypes.Difficulty.MEDIUM)
	var ace_spades: int = CardTypes.make_card(CardTypes.Suit.SPADES, 1)
	var two_spades: int = CardTypes.make_card(CardTypes.Suit.SPADES, 2)
	var red_five: int = CardTypes.make_card(CardTypes.Suit.HEARTS, 5)
	var black_six: int = CardTypes.make_card(CardTypes.Suit.CLUBS, 6)

	session.tableau[0] = PackedInt32Array([two_spades, ace_spades])
	session.tableau[1] = PackedInt32Array([red_five])
	session.tableau[2] = PackedInt32Array([black_six])

	# Move A♠ para célula livre e depois para fundação
	var r1: Dictionary = session.move_cards(Types.Zone.TABLEAU, 0, 1, Types.Zone.FREE_CELL, 0)
	assert_true(bool(r1["moved"]))
	assert_eq(session.free_cells[0], ace_spades)
	assert_eq(session.moves_count, 1)

	var r2: Dictionary = session.move_cards(Types.Zone.FREE_CELL, 0, 0, Types.Zone.FOUNDATION, 0)
	assert_true(bool(r2["moved"]))
	assert_eq(session.score, SessionScript.SCORE_TO_FOUNDATION)
	assert_eq(session.free_cells[0], Types.EMPTY_CELL)

	# 2♠ agora pode ir à fundação
	var r3: Dictionary = session.move_cards(Types.Zone.TABLEAU, 0, 0, Types.Zone.FOUNDATION, 0)
	assert_true(bool(r3["moved"]))
	assert_eq(session.get_foundation_count(), 2)

	# 5♥ sobre 6♣ válido; desfazer restaura estado
	var r4: Dictionary = session.move_cards(Types.Zone.TABLEAU, 1, 0, Types.Zone.TABLEAU, 2)
	assert_true(bool(r4["moved"]))
	assert_eq(session.tableau[2].size(), 2)
	assert_true(session.undo())
	assert_eq(session.tableau[1].size(), 1)
	assert_eq(session.tableau[2].size(), 1)


func test_supermove_capacity_and_hard_locked_cell() -> void:
	var hard: SessionScript = _make_empty_session(CoreTypes.Difficulty.HARD)
	assert_eq(hard.free_cell_count, 3)
	assert_false(hard.is_free_cell_unlocked(3))
	assert_false(hard.can_move_to_free_cell(CardTypes.make_card(CardTypes.Suit.SPADES, 4), 3))

	# Ocupa colunas 1..7 e preenche col 0 -> 0 colunas vazias e 3 células livres vazias -> max = 4
	for col in range(1, Types.TABLEAU_COUNT):
		hard.tableau[col] = PackedInt32Array([CardTypes.make_card(CardTypes.Suit.SPADES, 10)])
	var run4: PackedInt32Array = PackedInt32Array(
		[
			CardTypes.make_card(CardTypes.Suit.HEARTS, 9),
			CardTypes.make_card(CardTypes.Suit.CLUBS, 8),
			CardTypes.make_card(CardTypes.Suit.DIAMONDS, 7),
			CardTypes.make_card(CardTypes.Suit.SPADES, 6),
		]
	)
	hard.tableau[0] = run4
	assert_eq(hard.max_supermove_count(false), 4)
	var ok_move: Dictionary = hard.move_cards(Types.Zone.TABLEAU, 0, 0, Types.Zone.TABLEAU, 1)
	assert_true(bool(ok_move["moved"]), "Com 3 células livres, supermove de 4 deve passar.")

	# Reduz para 2 células livres -> max = 3, então mover 4 deve falhar
	assert_true(hard.undo())
	hard.free_cells[0] = CardTypes.make_card(CardTypes.Suit.HEARTS, 2)
	assert_eq(hard.max_supermove_count(false), 3)
	var fail_move: Dictionary = hard.move_cards(Types.Zone.TABLEAU, 0, 0, Types.Zone.TABLEAU, 1)
	assert_false(bool(fail_move["moved"]), "Supermove acima da capacidade deve ser bloqueado.")

	var diag_large: Dictionary = hard.diagnose_tableau_selection(0, 0)
	assert_eq(str(diag_large["status"]), "too_large")
	assert_eq(int(diag_large["run_len"]), 4)
	assert_eq(int(diag_large["max_move"]), 3)
	assert_true(str(diag_large["message"]).contains("4 cartas"))
	assert_true(str(diag_large["message"]).contains("3"))

	var diag_ok: Dictionary = hard.diagnose_tableau_selection(0, 1)
	assert_eq(str(diag_ok["status"]), "ok")

	hard.tableau[0] = PackedInt32Array(
		[
			CardTypes.make_card(CardTypes.Suit.HEARTS, 9),
			CardTypes.make_card(CardTypes.Suit.DIAMONDS, 8),
		]
	)
	var diag_invalid: Dictionary = hard.diagnose_tableau_selection(0, 0)
	assert_eq(str(diag_invalid["status"]), "invalid")


func test_supermove_empty_column_discount() -> void:
	var session: SessionScript = _make_empty_session(CoreTypes.Difficulty.MEDIUM)
	# Ocupa colunas 2..7 e preenche col 0; deixa 3 células ocupadas (1 vazia) e col 1 vazia
	for col in range(2, Types.TABLEAU_COUNT):
		session.tableau[col] = PackedInt32Array([CardTypes.make_card(CardTypes.Suit.SPADES, 12)])
	session.free_cells[0] = CardTypes.make_card(CardTypes.Suit.HEARTS, 12)
	session.free_cells[1] = CardTypes.make_card(CardTypes.Suit.DIAMONDS, 12)
	session.free_cells[2] = CardTypes.make_card(CardTypes.Suit.CLUBS, 12)
	session.tableau[0] = PackedInt32Array(
		[
			CardTypes.make_card(CardTypes.Suit.HEARTS, 8),
			CardTypes.make_card(CardTypes.Suit.SPADES, 7),
			CardTypes.make_card(CardTypes.Suit.DIAMONDS, 6),
		]
	)
	assert_eq(session.max_supermove_count(false), 4)
	assert_eq(session.max_supermove_count(true), 2)
	var blocked: Dictionary = session.move_cards(Types.Zone.TABLEAU, 0, 0, Types.Zone.TABLEAU, 1)
	assert_false(bool(blocked["moved"]), "Coluna destino vazia não conta como espaço auxiliar.")


func test_auto_complete_hints_safe_foundation_and_serialization() -> void:
	var session: SessionScript = _make_empty_session(CoreTypes.Difficulty.MEDIUM)
	var suits: Array[CardTypes.Suit] = CardTypes.all_suits()
	for s_idx in range(4):
		var fpile: PackedInt32Array = PackedInt32Array()
		for r in range(1, 12):
			fpile.append(CardTypes.make_card(suits[s_idx], r))
		session.foundations[s_idx] = fpile
		session.tableau[s_idx] = PackedInt32Array(
			[
				CardTypes.make_card(suits[s_idx], 13),
				CardTypes.make_card(suits[s_idx], 12),
			]
		)

	assert_true(session.is_safe_to_auto_foundation(CardTypes.make_card(CardTypes.Suit.SPADES, 12)))
	assert_true(session.can_auto_complete())

	var hint: Dictionary = session.find_hint(true)
	assert_eq(str(hint["action"]), "move")
	assert_eq(int(hint["target_zone"]), Types.Zone.FOUNDATION)
	assert_eq(session.get_hints_remaining(), 2)

	var safety: int = 0
	while not session.is_won() and safety < 20:
		var step: Dictionary = session.next_auto_complete_move()
		assert_false(step.is_empty())
		var res: Dictionary = (
			session
			. move_cards(
				int(step["source_zone"]),
				int(step["source_index"]),
				int(step["card_pos"]),
				int(step["target_zone"]),
				int(step["target_index"]),
			)
		)
		assert_true(bool(res["moved"]))
		safety += 1
	assert_true(session.is_won())

	# Round-trip de serialização com conservação de 52 cartas
	var fresh: SessionScript = SessionScript.create(CoreTypes.Difficulty.HARD, 777) as SessionScript
	var fc_res: Dictionary = fresh.move_cards(Types.Zone.TABLEAU, 0, 6, Types.Zone.FREE_CELL, 0)
	assert_true(bool(fc_res["moved"]))
	var data: Dictionary = fresh.to_dict()
	var restored: SessionScript = SessionScript.from_dict(data) as SessionScript
	assert_not_null(restored)
	assert_eq(restored.free_cell_count, 3)
	assert_eq(restored.moves_count, 1)
	assert_eq(restored.free_cells[0], fresh.free_cells[0])

	# Save corrompido (carta no slot bloqueado no modo Difícil) deve ser rejeitado
	var bad_data: Dictionary = data.duplicate(true)
	var bad_fc: Array = (bad_data["free_cells"] as Array).duplicate()
	bad_fc[3] = bad_fc[0]
	bad_fc[0] = Types.EMPTY_CELL
	bad_data["free_cells"] = bad_fc
	assert_null(SessionScript.from_dict(bad_data))


func _make_empty_session(diff: CoreTypes.Difficulty) -> SessionScript:
	var deal_tab: Array = []
	for _c in range(Types.TABLEAU_COUNT):
		deal_tab.append(PackedInt32Array())
	return (
		(
			SessionScript
			. create_from_deal(
				{
					"difficulty": int(diff),
					"seed": 1,
					"free_cell_count": Types.free_cell_count_for(diff),
					"tableau": deal_tab,
				}
			)
		)
		as SessionScript
	)

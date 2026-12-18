extends TestCase

const Types = preload("res://games/solitaire/logic/SolitaireTypes.gd")
const SessionScript = preload("res://games/solitaire/logic/SolitaireSession.gd")


func test_foundation_and_tableau_move_rules() -> void:
	var session: SessionScript = _build_empty_session(CoreTypes.Difficulty.MEDIUM)
	var ace_spades: int = CardTypes.make_card(CardTypes.Suit.SPADES, 1)
	var two_spades: int = CardTypes.make_card(CardTypes.Suit.SPADES, 2)
	var two_hearts: int = CardTypes.make_card(CardTypes.Suit.HEARTS, 2)
	var king_clubs: int = CardTypes.make_card(CardTypes.Suit.CLUBS, 13)
	var queen_hearts: int = CardTypes.make_card(CardTypes.Suit.HEARTS, 12)
	var jack_spades: int = CardTypes.make_card(CardTypes.Suit.SPADES, 11)

	session.waste = PackedInt32Array([two_spades, ace_spades])
	session.tableau[0] = PackedInt32Array([king_clubs, queen_hearts])
	session.face_up_from[0] = 0
	session.tableau[1] = PackedInt32Array([two_hearts, jack_spades])
	session.face_up_from[1] = 1

	# Só Ás pode ir para fundação vazia
	assert_true(session.can_move_to_foundation(ace_spades, 0))
	assert_false(session.can_move_to_foundation(two_spades, 0))

	var move_ace: Dictionary = session.move_cards(Types.Zone.WASTE, 0, 1, Types.Zone.FOUNDATION, 0)
	assert_true(bool(move_ace["moved"]))
	assert_eq(session.score, 10)
	assert_true(session.can_move_to_foundation(two_spades, 0))
	assert_false(session.can_move_to_foundation(two_hearts, 0), "Naipe diferente deve falhar.")

	# Subpilha só pode ir para o tableau, nunca para a fundação
	session.tableau[2] = PackedInt32Array([king_clubs])
	session.face_up_from[2] = 0
	session.tableau[0] = PackedInt32Array([queen_hearts, jack_spades])
	session.face_up_from[0] = 0
	var dests_stack: Array[Dictionary] = session.get_valid_destinations(Types.Zone.TABLEAU, 0, 0)
	assert_eq(dests_stack.size(), 1)
	assert_eq(int(dests_stack[0]["zone"]), Types.Zone.TABLEAU)
	assert_eq(int(dests_stack[0]["index"]), 2)

	var move_stack: Dictionary = session.move_cards(Types.Zone.TABLEAU, 0, 0, Types.Zone.TABLEAU, 2)
	assert_true(bool(move_stack["moved"]))
	assert_eq((session.tableau[2] as PackedInt32Array).size(), 3)
	assert_true((session.tableau[0] as PackedInt32Array).is_empty())

	# Só Rei pode ocupar coluna vazia do tableau
	assert_false(session.can_move_to_tableau(two_hearts, 0))
	session.waste = PackedInt32Array([CardTypes.make_card(CardTypes.Suit.DIAMONDS, 13)])
	assert_true(session.can_move_to_tableau(session.waste[0], 0))


func test_stock_draw_and_exact_recycle_order_for_draw_three() -> void:
	var session: SessionScript = _build_empty_session(CoreTypes.Difficulty.HARD)
	assert_eq(session.draw_count, 3)

	var c1: int = CardTypes.make_card(CardTypes.Suit.SPADES, 1)
	var c2: int = CardTypes.make_card(CardTypes.Suit.SPADES, 2)
	var c3: int = CardTypes.make_card(CardTypes.Suit.SPADES, 3)
	var c4: int = CardTypes.make_card(CardTypes.Suit.SPADES, 4)
	# Topo do stock é o último índice (c4, c3, c2, c1)
	session.stock = PackedInt32Array([c1, c2, c3, c4])

	var draw1: Dictionary = session.draw_or_recycle_stock()
	assert_eq(str(draw1["action"]), "draw")
	assert_eq(draw1["cards"] as PackedInt32Array, PackedInt32Array([c4, c3, c2]))
	assert_eq(session.stock, PackedInt32Array([c1]))
	assert_eq(session.waste, PackedInt32Array([c4, c3, c2]))

	var draw2: Dictionary = session.draw_or_recycle_stock()
	assert_eq(draw2["cards"] as PackedInt32Array, PackedInt32Array([c1]))
	assert_true(session.stock.is_empty())

	var recycle: Dictionary = session.draw_or_recycle_stock()
	assert_eq(str(recycle["action"]), "recycle")
	assert_eq(session.stock, PackedInt32Array([c1, c2, c3, c4]))
	assert_true(session.waste.is_empty())


func test_quick_move_and_hidden_card_auto_flip() -> void:
	var session: SessionScript = _build_empty_session(CoreTypes.Difficulty.EASY)
	var hidden_ace: int = CardTypes.make_card(CardTypes.Suit.CLUBS, 1)
	var seven_hearts: int = CardTypes.make_card(CardTypes.Suit.HEARTS, 7)
	var eight_spades: int = CardTypes.make_card(CardTypes.Suit.SPADES, 8)
	var ace_diamonds: int = CardTypes.make_card(CardTypes.Suit.DIAMONDS, 1)

	session.tableau[0] = PackedInt32Array([hidden_ace, seven_hearts])
	session.face_up_from[0] = 1
	session.tableau[1] = PackedInt32Array([eight_spades])
	session.face_up_from[1] = 0
	session.waste = PackedInt32Array([ace_diamonds])

	# Quick move no Ás prioriza fundação
	var q_ace: Dictionary = session.find_quick_move(Types.Zone.WASTE, 0, 0)
	assert_eq(int(q_ace["zone"]), Types.Zone.FOUNDATION)

	# Mover 7♥ para 8♠ vira automaticamente o Ás oculto abaixo
	var move_res: Dictionary = session.move_cards(Types.Zone.TABLEAU, 0, 1, Types.Zone.TABLEAU, 1)
	assert_true(bool(move_res["moved"]))
	assert_true(bool(move_res["flipped"]))
	assert_eq(session.face_up_from[0], 0)
	assert_eq(session.score, 5)


func _build_empty_session(difficulty: CoreTypes.Difficulty) -> SessionScript:
	var deal: Dictionary = {
		"seed": 1,
		"difficulty": int(difficulty),
		"tableau":
		[
			PackedInt32Array(),
			PackedInt32Array(),
			PackedInt32Array(),
			PackedInt32Array(),
			PackedInt32Array(),
			PackedInt32Array(),
			PackedInt32Array(),
		],
		"face_up_from": PackedInt32Array([0, 0, 0, 0, 0, 0, 0]),
		"stock": PackedInt32Array(),
	}
	return SessionScript.create_from_deal(deal) as SessionScript

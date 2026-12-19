extends TestCase

const Types = preload("res://games/buraco/logic/BuracoTypes.gd")
const MeldScript = preload("res://games/buraco/logic/BuracoMeld.gd")
const StateScript = preload("res://games/buraco/logic/BuracoState.gd")
const Rules = preload("res://games/buraco/logic/BuracoRules.gd")


func _card(suit: CardTypes.Suit, rank: int, deck_idx: int = 0) -> int:
	return CardTypes.make_card(suit, rank) + deck_idx * CardTypes.DECK_SIZE


func test_initial_deal_conserves_104_cards() -> void:
	var state: StateScript = StateScript.create_initial(Types.Variant.OPEN, 123)
	assert_eq(state.total_card_count(), Types.TOTAL_CARDS)
	assert_eq(state.get_hand(Types.Seat.PLAYER).size(), Types.HAND_SIZE)
	assert_eq(state.get_hand(Types.Seat.AI).size(), Types.HAND_SIZE)
	assert_eq(state.mortos.size(), Types.MORTO_COUNT)
	assert_eq(state.discard_pile.size(), 1)
	assert_eq(state.stock.size(), 104 - 11 - 11 - 22 - 1)


func test_closed_variant_requires_justification_on_discard_pickup() -> void:
	var state: StateScript = StateScript.create_initial(Types.Variant.CLOSED, 7)
	var hand: PackedInt32Array = PackedInt32Array(
		[
			_card(CardTypes.Suit.SPADES, 4),
			_card(CardTypes.Suit.SPADES, 5),
			_card(CardTypes.Suit.HEARTS, 9),
		]
	)
	state.set_hand(Types.Seat.PLAYER, hand)
	state.discard_pile = PackedInt32Array([_card(CardTypes.Suit.CLUBS, 10)])
	assert_false(Rules.can_draw_discard(state), "Sem encaixe não pode comprar no Fechado.")

	state.discard_pile = PackedInt32Array([_card(CardTypes.Suit.SPADES, 6)])
	assert_true(Rules.can_draw_discard(state))
	var taken: PackedInt32Array = Rules.apply_draw_discard(state)
	assert_eq(taken.size(), 1)
	assert_true(state.must_justify_discard)
	assert_false(
		Rules.can_discard(state, Types.Seat.PLAYER, _card(CardTypes.Suit.HEARTS, 9)),
		"Não pode descartar antes de justificar o lixo no Fechado.",
	)
	var meld_cards: PackedInt32Array = PackedInt32Array(
		[
			_card(CardTypes.Suit.SPADES, 4),
			_card(CardTypes.Suit.SPADES, 5),
			_card(CardTypes.Suit.SPADES, 6),
		]
	)
	assert_true(Rules.apply_create_meld(state, Types.Seat.PLAYER, meld_cards))
	assert_false(state.must_justify_discard)
	assert_true(Rules.can_discard(state, Types.Seat.PLAYER, _card(CardTypes.Suit.HEARTS, 9)))


func test_morto_and_batida_require_clean_canasta() -> void:
	var state: StateScript = StateScript.create_initial(Types.Variant.OPEN, 42)
	state.phase = Types.Phase.PLAY
	state.set_hand(Types.Seat.PLAYER, PackedInt32Array([_card(CardTypes.Suit.HEARTS, 8)]))
	state.took_morto[int(Types.Seat.PLAYER)] = true

	# Sem canastra limpa, não pode bater descartando a última carta.
	assert_false(Rules.can_discard(state, Types.Seat.PLAYER, _card(CardTypes.Suit.HEARTS, 8)))

	# Adiciona uma canastra limpa para o jogador.
	var clean: MeldScript = (
		MeldScript
		. create(
			Types.Seat.PLAYER,
			PackedInt32Array(
				[
					_card(CardTypes.Suit.DIAMONDS, 3),
					_card(CardTypes.Suit.DIAMONDS, 4),
					_card(CardTypes.Suit.DIAMONDS, 5),
					_card(CardTypes.Suit.DIAMONDS, 6),
					_card(CardTypes.Suit.DIAMONDS, 7),
					_card(CardTypes.Suit.DIAMONDS, 8),
					_card(CardTypes.Suit.DIAMONDS, 9),
				]
			),
		)
	)
	state.melds.append(clean)
	assert_true(Rules.apply_discard(state, Types.Seat.PLAYER, _card(CardTypes.Suit.HEARTS, 8)))
	assert_eq(state.phase, Types.Phase.GAME_OVER)
	assert_eq(state.end_reason, Types.EndReason.BATIDA)
	assert_eq(state.batida_seat, int(Types.Seat.PLAYER))

	var p_score: Dictionary = Rules.compute_seat_score(state, Types.Seat.PLAYER)
	assert_eq(int(p_score["batida_bonus"]), Types.SCORE_BATIDA)
	assert_eq(int(p_score["clean_canastas"]), 1)

	var ai_score: Dictionary = Rules.compute_seat_score(state, Types.Seat.AI)
	assert_eq(int(ai_score["morto_penalty"]), Types.PENALTY_NO_MORTO)


func test_direct_morto_pickup_on_empty_hand() -> void:
	var state: StateScript = StateScript.create_initial(Types.Variant.OPEN, 99)
	state.phase = Types.Phase.PLAY
	var seq: PackedInt32Array = PackedInt32Array(
		[
			_card(CardTypes.Suit.CLUBS, 3),
			_card(CardTypes.Suit.CLUBS, 4),
			_card(CardTypes.Suit.CLUBS, 5),
		]
	)
	state.set_hand(Types.Seat.PLAYER, seq)
	assert_eq(state.mortos.size(), 2)
	assert_true(Rules.apply_create_meld(state, Types.Seat.PLAYER, seq))
	assert_true(state.has_took_morto(Types.Seat.PLAYER))
	assert_eq(state.mortos.size(), 1)
	assert_eq(state.get_hand(Types.Seat.PLAYER).size(), Types.MORTO_SIZE)
	assert_eq(state.phase, Types.Phase.PLAY)


func test_state_serialization_roundtrip() -> void:
	var state: StateScript = StateScript.create_initial(
		Types.Variant.CLOSED, 555, Types.Seat.AI, 1500
	)
	state.elapsed_seconds = 123
	var restored: StateScript = StateScript.from_dict(state.to_dict())
	assert_not_null(restored)
	assert_eq(restored.variant, Types.Variant.CLOSED)
	assert_eq(restored.target_score, 1500)
	assert_eq(restored.current_turn, Types.Seat.AI)
	assert_eq(restored.elapsed_seconds, 123)
	assert_eq(restored.total_card_count(), Types.TOTAL_CARDS)

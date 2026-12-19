extends TestCase

const Types = preload("res://games/buraco/logic/BuracoTypes.gd")
const MeldScript = preload("res://games/buraco/logic/BuracoMeld.gd")


func _card(suit: CardTypes.Suit, rank: int, deck_idx: int = 0) -> int:
	return CardTypes.make_card(suit, rank) + deck_idx * CardTypes.DECK_SIZE


func test_clean_sequence_and_natural_two() -> void:
	var seq: PackedInt32Array = PackedInt32Array(
		[
			_card(CardTypes.Suit.SPADES, 1),
			_card(CardTypes.Suit.SPADES, 2),
			_card(CardTypes.Suit.SPADES, 3),
			_card(CardTypes.Suit.SPADES, 4),
			_card(CardTypes.Suit.SPADES, 5),
			_card(CardTypes.Suit.SPADES, 6),
			_card(CardTypes.Suit.SPADES, 7),
		]
	)
	var meld: MeldScript = MeldScript.create(Types.Seat.PLAYER, seq)
	assert_not_null(meld)
	assert_true(meld.is_clean(), "Sequência A-2-3-4-5-6-7 do mesmo naipe deve ser limpa.")
	assert_eq(meld.get_canasta_type(), Types.CanastaType.CLEAN)
	assert_eq(meld.compute_score(), 15 + 10 + 5 * 5 + Types.SCORE_CANASTA_CLEAN)


func test_dirty_canasta_with_foreign_two() -> void:
	var seq: PackedInt32Array = PackedInt32Array(
		[
			_card(CardTypes.Suit.HEARTS, 3),
			_card(CardTypes.Suit.HEARTS, 4),
			_card(CardTypes.Suit.HEARTS, 5),
			_card(CardTypes.Suit.CLUBS, 2),
			_card(CardTypes.Suit.HEARTS, 7),
			_card(CardTypes.Suit.HEARTS, 8),
			_card(CardTypes.Suit.HEARTS, 9),
		]
	)
	var meld: MeldScript = MeldScript.create(Types.Seat.PLAYER, seq)
	assert_not_null(meld)
	assert_true(meld.is_dirty())
	assert_eq(meld.get_canasta_type(), Types.CanastaType.DIRTY)
	assert_eq(meld.compute_score(), 5 * 4 + 10 + 10 * 2 + Types.SCORE_CANASTA_DIRTY)


func test_ace_high_valid_and_wrap_invalid() -> void:
	var high: PackedInt32Array = PackedInt32Array(
		[
			_card(CardTypes.Suit.DIAMONDS, 12),
			_card(CardTypes.Suit.DIAMONDS, 13),
			_card(CardTypes.Suit.DIAMONDS, 1),
		]
	)
	var high_meld: MeldScript = MeldScript.create(Types.Seat.PLAYER, high)
	assert_not_null(high_meld)
	assert_true(high_meld.is_clean(), "Q-K-A do mesmo naipe deve ser limpo.")

	# K-A-2 não pode ser sequência limpa (apenas suja com 2 substituindo Q).
	var king_ace_two: PackedInt32Array = PackedInt32Array(
		[
			_card(CardTypes.Suit.DIAMONDS, 13),
			_card(CardTypes.Suit.DIAMONDS, 1),
			_card(CardTypes.Suit.DIAMONDS, 2),
		]
	)
	var ka2_meld: MeldScript = MeldScript.create(Types.Seat.PLAYER, king_ace_two)
	assert_not_null(ka2_meld)
	assert_true(ka2_meld.is_dirty(), "K-A-2 só vale como jogo sujo (2 no lugar de Q).")

	# Volta real K-A-2-3 é sempre inválida.
	var wrap: PackedInt32Array = PackedInt32Array(
		[
			_card(CardTypes.Suit.DIAMONDS, 13),
			_card(CardTypes.Suit.DIAMONDS, 1),
			_card(CardTypes.Suit.DIAMONDS, 2),
			_card(CardTypes.Suit.DIAMONDS, 3),
		]
	)
	assert_false(MeldScript.is_valid_cards(wrap), "Não é permitido dar a volta K-A-2-3.")


func test_two_wilds_rejected() -> void:
	var bad: PackedInt32Array = PackedInt32Array(
		[
			_card(CardTypes.Suit.CLUBS, 5),
			_card(CardTypes.Suit.HEARTS, 2),
			_card(CardTypes.Suit.SPADES, 2),
		]
	)
	assert_false(MeldScript.is_valid_cards(bad))


func test_dirty_becomes_clean_when_two_returns_natural() -> void:
	var initial: PackedInt32Array = PackedInt32Array(
		[
			_card(CardTypes.Suit.SPADES, 3),
			_card(CardTypes.Suit.SPADES, 4),
			_card(CardTypes.Suit.SPADES, 2),
		]
	)
	var meld: MeldScript = MeldScript.create(Types.Seat.PLAYER, initial)
	assert_not_null(meld)
	# Em 2♠-3♠-4♠ o 2♠ já está no lugar natural!
	assert_true(meld.is_clean())

	# Agora adiciona A♠ e verifica que continua limpo.
	assert_true(meld.try_add_cards(PackedInt32Array([_card(CardTypes.Suit.SPADES, 1)])))
	assert_true(meld.is_clean())


func test_extend_and_roundtrip_dict() -> void:
	var base: PackedInt32Array = PackedInt32Array(
		[
			_card(CardTypes.Suit.CLUBS, 6),
			_card(CardTypes.Suit.CLUBS, 7),
			_card(CardTypes.Suit.CLUBS, 8),
		]
	)
	var meld: MeldScript = MeldScript.create(Types.Seat.AI, base)
	assert_not_null(meld)
	assert_true(meld.try_add_cards(PackedInt32Array([_card(CardTypes.Suit.CLUBS, 9)])))
	assert_eq(meld.card_count(), 4)
	assert_false(meld.can_add_cards(PackedInt32Array([_card(CardTypes.Suit.HEARTS, 10)])))

	var restored: MeldScript = MeldScript.from_dict(meld.to_dict())
	assert_not_null(restored)
	assert_eq(restored.owner, Types.Seat.AI)
	assert_eq(restored.card_count(), 4)
	assert_eq(restored.compute_score(), meld.compute_score())

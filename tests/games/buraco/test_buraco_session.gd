extends TestCase

const Types = preload("res://games/buraco/logic/BuracoTypes.gd")
const SessionScript = preload("res://games/buraco/logic/BuracoSession.gd")


func _card(suit: CardTypes.Suit, rank: int, deck_idx: int = 0) -> int:
	return CardTypes.make_card(suit, rank) + deck_idx * CardTypes.DECK_SIZE


func test_session_turn_undo_and_sort() -> void:
	var session: SessionScript = SessionScript.create(
		CoreTypes.Difficulty.MEDIUM, Types.Variant.OPEN, 321
	)
	assert_true(session.is_player_turn())
	assert_false(session.can_undo())

	# Injeta mão controlada para validar baixa + undo dentro do turno.
	var seq: PackedInt32Array = PackedInt32Array(
		[
			_card(CardTypes.Suit.SPADES, 3),
			_card(CardTypes.Suit.SPADES, 4),
			_card(CardTypes.Suit.SPADES, 5),
			_card(CardTypes.Suit.HEARTS, 9),
		]
	)
	session.state.set_hand(Types.Seat.PLAYER, seq)
	var drawn: int = session.draw_from_stock()
	assert_true(drawn >= 0)
	assert_eq(session.state.phase, Types.Phase.PLAY)

	var meld_cards: PackedInt32Array = PackedInt32Array(
		[
			_card(CardTypes.Suit.SPADES, 3),
			_card(CardTypes.Suit.SPADES, 4),
			_card(CardTypes.Suit.SPADES, 5),
		]
	)
	assert_true(session.create_meld(meld_cards))
	assert_eq(session.state.melds.size(), 1)
	assert_true(session.can_undo())

	assert_true(session.undo())
	assert_eq(session.state.melds.size(), 0)
	assert_false(session.can_undo())

	assert_eq(session.toggle_sort_mode(), Types.SortMode.BY_RANK)
	assert_eq(session.toggle_sort_mode(), Types.SortMode.BY_SUIT)

	var hint: Dictionary = session.get_hint()
	assert_true(not str(hint.get("message", "")).is_empty())

	assert_true(session.discard_card(_card(CardTypes.Suit.HEARTS, 9)))
	assert_eq(session.state.current_turn, Types.Seat.AI)


func test_session_serialization_roundtrip() -> void:
	var session: SessionScript = SessionScript.create(
		CoreTypes.Difficulty.HARD, Types.Variant.CLOSED, 789
	)
	session.state.elapsed_seconds = 65
	var restored: SessionScript = SessionScript.from_dict(session.to_dict())
	assert_not_null(restored)
	assert_eq(restored.difficulty, CoreTypes.Difficulty.HARD)
	assert_eq(restored.state.variant, Types.Variant.CLOSED)
	assert_eq(restored.state.elapsed_seconds, 65)

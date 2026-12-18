extends TestCase

const Types = preload("res://games/solitaire/logic/SolitaireTypes.gd")
const SessionScript = preload("res://games/solitaire/logic/SolitaireSession.gd")


func test_undo_restores_flipped_card_and_score() -> void:
	var session: SessionScript = _build_empty_session(CoreTypes.Difficulty.MEDIUM)
	var hidden: int = CardTypes.make_card(CardTypes.Suit.CLUBS, 4)
	var seven_h: int = CardTypes.make_card(CardTypes.Suit.HEARTS, 7)
	var eight_s: int = CardTypes.make_card(CardTypes.Suit.SPADES, 8)
	session.tableau[0] = PackedInt32Array([hidden, seven_h])
	session.face_up_from[0] = 1
	session.tableau[1] = PackedInt32Array([eight_s])
	session.face_up_from[1] = 0

	assert_false(session.can_undo())
	var moved: Dictionary = session.move_cards(Types.Zone.TABLEAU, 0, 1, Types.Zone.TABLEAU, 1)
	assert_true(bool(moved["moved"]))
	assert_eq(session.face_up_from[0], 0)
	assert_eq(session.score, 5)
	assert_eq(session.moves_count, 1)
	assert_true(session.can_undo())

	assert_true(session.undo())
	assert_eq(session.tableau[0], PackedInt32Array([hidden, seven_h]))
	assert_eq(session.face_up_from[0], 1)
	assert_eq(session.tableau[1], PackedInt32Array([eight_s]))
	assert_eq(session.score, 0)
	assert_eq(session.moves_count, 0)


func test_hints_and_auto_complete_progression() -> void:
	var session: SessionScript = _build_empty_session(CoreTypes.Difficulty.HARD)
	assert_eq(session.get_hints_remaining(), 1)
	var ace_c: int = CardTypes.make_card(CardTypes.Suit.CLUBS, 1)
	session.waste = PackedInt32Array([ace_c])

	var hint: Dictionary = session.find_hint(true)
	assert_eq(str(hint["action"]), "move")
	assert_eq(int(hint["target_zone"]), Types.Zone.FOUNDATION)
	assert_eq(session.get_hints_remaining(), 0)

	var blocked_hint: Dictionary = session.find_hint(true)
	assert_eq(str(blocked_hint["action"]), "limit")

	# Prepara uma mesa com todas as cartas reveladas para autocompletar
	var auto_sess: SessionScript = (
		SessionScript.create(CoreTypes.Difficulty.EASY, 101) as SessionScript
	)
	for f in range(Types.FOUNDATION_COUNT):
		auto_sess.foundations[f] = PackedInt32Array()
	for col in range(Types.TABLEAU_COUNT):
		auto_sess.tableau[col] = PackedInt32Array()
		auto_sess.face_up_from[col] = 0
	auto_sess.stock = PackedInt32Array()
	auto_sess.waste = PackedInt32Array()

	var suits: Array[CardTypes.Suit] = CardTypes.all_suits()
	for s_idx in range(4):
		var fpile: PackedInt32Array = PackedInt32Array()
		for r in range(1, 13):
			fpile.append(CardTypes.make_card(suits[s_idx], r))
		auto_sess.foundations[s_idx] = fpile
		auto_sess.tableau[s_idx] = PackedInt32Array([CardTypes.make_card(suits[s_idx], 13)])
		auto_sess.face_up_from[s_idx] = 0

	assert_true(auto_sess.can_auto_complete())
	var step_count: int = 0
	while not auto_sess.is_won() and step_count < 16:
		step_count += 1
		var step: Dictionary = auto_sess.next_auto_complete_move()
		assert_eq(str(step.get("action", "")), "move")
		var res: Dictionary = (
			auto_sess
			. move_cards(
				int(step["source_zone"]),
				int(step["source_index"]),
				int(step["card_pos"]),
				int(step["target_zone"]),
				int(step["target_index"]),
			)
		)
		assert_true(bool(res["moved"]))
	assert_true(auto_sess.is_won())


func test_serialization_roundtrip_and_corruption_rejection() -> void:
	var session: SessionScript = (
		SessionScript.create(CoreTypes.Difficulty.MEDIUM, 888) as SessionScript
	)
	var draw_res: Dictionary = session.draw_or_recycle_stock()
	assert_eq(str(draw_res["action"]), "draw")
	session.elapsed_seconds = 142
	session.hints_used = 1

	var data: Dictionary = session.to_dict()
	var restored: SessionScript = SessionScript.from_dict(data) as SessionScript
	assert_not_null(restored)
	assert_eq(restored.seed_value, 888)
	assert_eq(restored.elapsed_seconds, 142)
	assert_eq(restored.hints_used, 1)
	assert_eq(restored.stock, session.stock)
	assert_eq(restored.waste, session.waste)
	assert_eq(restored.moves_count, session.moves_count)

	# Rejeita versão incorreta e carta duplicada/faltante
	var bad_ver: Dictionary = data.duplicate(true)
	bad_ver["schema_version"] = 99
	assert_null(SessionScript.from_dict(bad_ver))

	var bad_cards: Dictionary = data.duplicate(true)
	bad_cards["stock"] = []
	assert_null(SessionScript.from_dict(bad_cards))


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

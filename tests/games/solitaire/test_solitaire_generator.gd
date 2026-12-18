extends TestCase

const Types = preload("res://games/solitaire/logic/SolitaireTypes.gd")
const Generator = preload("res://games/solitaire/logic/SolitaireGenerator.gd")
const SessionScript = preload("res://games/solitaire/logic/SolitaireSession.gd")


func test_generator_determinism_and_card_conservation_across_difficulties() -> void:
	for diff: CoreTypes.Difficulty in CoreTypes.all_difficulties():
		var deal_a: Dictionary = Generator.generate(diff, 777)
		var deal_b: Dictionary = Generator.generate(diff, 777)
		assert_eq(deal_a["stock"] as PackedInt32Array, deal_b["stock"] as PackedInt32Array)

		var session: SessionScript = SessionScript.create_from_deal(deal_a) as SessionScript
		assert_eq(session.draw_count, Types.draw_count_for(diff))
		assert_eq(session.stock.size(), Types.STOCK_INITIAL_CARDS)

		var seen: PackedByteArray = PackedByteArray()
		seen.resize(Types.TOTAL_CARDS)
		var total: int = 0
		for card_id in session.stock:
			assert_true(CardTypes.is_valid_card(card_id))
			assert_eq(seen[card_id], 0)
			seen[card_id] = 1
			total += 1
		for col in range(Types.TABLEAU_COUNT):
			var pile: PackedInt32Array = session.tableau[col]
			assert_eq(pile.size(), col + 1)
			assert_eq(session.face_up_from[col], col)
			for card_id in pile:
				assert_true(CardTypes.is_valid_card(card_id))
				assert_eq(seen[card_id], 0)
				seen[card_id] = 1
				total += 1
		assert_eq(total, Types.TOTAL_CARDS)


func test_easy_deals_are_always_solvable_across_twenty_seeds() -> void:
	for seed_val in range(1, 21):
		var session: SessionScript = (
			SessionScript.create(CoreTypes.Difficulty.EASY, seed_val * 97) as SessionScript
		)
		var steps: int = 0
		while not session.is_won() and steps < 1800:
			steps += 1
			if _try_send_any_card_to_foundation(session):
				continue
			var draw_res: Dictionary = session.draw_or_recycle_stock()
			assert_true(str(draw_res["action"]) != "none")
		assert_true(
			session.is_won(),
			(
				"Semente Fácil %d deve ser 100%% solúvel (ficou em %d/52)."
				% [seed_val, session.get_foundation_count()]
			),
		)


func _try_send_any_card_to_foundation(session: SessionScript) -> bool:
	if not session.waste.is_empty():
		var w_pos: int = session.waste.size() - 1
		var w_card: int = session.waste[w_pos]
		for f in range(Types.FOUNDATION_COUNT):
			if session.can_move_to_foundation(w_card, f):
				var res: Dictionary = session.move_cards(
					Types.Zone.WASTE, 0, w_pos, Types.Zone.FOUNDATION, f
				)
				return bool(res["moved"])

	for col in range(Types.TABLEAU_COUNT):
		var pile: PackedInt32Array = session.tableau[col]
		if pile.is_empty():
			continue
		var top_pos: int = pile.size() - 1
		var card_id: int = pile[top_pos]
		for f in range(Types.FOUNDATION_COUNT):
			if session.can_move_to_foundation(card_id, f):
				var res: Dictionary = session.move_cards(
					Types.Zone.TABLEAU, col, top_pos, Types.Zone.FOUNDATION, f
				)
				return bool(res["moved"])
	return false

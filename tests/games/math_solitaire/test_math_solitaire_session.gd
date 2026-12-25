extends TestCase

const Types = preload("res://games/math_solitaire/logic/MathSolitaireTypes.gd")
const SessionScript = preload("res://games/math_solitaire/logic/MathSolitaireSession.gd")


func test_foundation_rules_group_completion_and_win() -> void:
	var session: RefCounted = _build_small_session(CoreTypes.Difficulty.EASY, 0)
	# Tentar abrir bandeja vazia com equação deve falhar
	var bad_open: Dictionary = (
		session.call("move_cards", Types.Zone.TABLEAU, 1, 0, Types.Zone.FOUNDATION, 0) as Dictionary
	)
	assert_false(bool(bad_open["moved"]))
	assert_eq(str(bad_open["reason"]), "open_requires_answer")

	# Abrir bandeja com carta ANSWER (= 10)
	var open_res: Dictionary = (
		session.call("move_cards", Types.Zone.TABLEAU, 0, 0, Types.Zone.FOUNDATION, 0) as Dictionary
	)
	assert_true(bool(open_res["moved"]))
	assert_false(bool(open_res["completed_group"]))

	# Equação errada (= 12) na bandeja (= 10) deve falhar com math_mismatch
	var bad_eq: Dictionary = (
		session.call("move_cards", Types.Zone.TABLEAU, 2, 0, Types.Zone.FOUNDATION, 0) as Dictionary
	)
	assert_false(bool(bad_eq["moved"]))
	assert_eq(str(bad_eq["reason"]), "math_mismatch")

	# Enviar duas equações de valor 10 (bloco) e completar o grupo
	var grp_res: Dictionary = (
		session.call("move_cards", Types.Zone.TABLEAU, 1, 0, Types.Zone.FOUNDATION, 0) as Dictionary
	)
	assert_true(bool(grp_res["moved"]))
	assert_true(bool(grp_res["completed_group"]))
	assert_eq(int(grp_res["completed_value"]), 10)
	assert_true(((session.get("foundations") as Array)[0] as Dictionary).is_empty())
	assert_true(bool(session.call("is_won")))


func test_tableau_stacking_quick_move_and_undo() -> void:
	var session: RefCounted = _build_small_session(CoreTypes.Difficulty.EASY, 0)
	# Empilhar equação = 10 da coluna 1 sobre ANSWER = 10 da coluna 0
	var stack_ok: Dictionary = (
		session.call("move_cards", Types.Zone.TABLEAU, 1, 1, Types.Zone.TABLEAU, 0) as Dictionary
	)
	assert_true(bool(stack_ok["moved"]))
	assert_eq(((session.get("tableau") as Array)[0] as PackedInt32Array).size(), 2)

	# quick_move só funciona para ANSWER
	var q_eq: Dictionary = session.call("find_quick_move", Types.Zone.TABLEAU, 1, 0) as Dictionary
	assert_true(q_eq.is_empty(), "Equação não deve ter quick_move para não entregar resposta.")
	var q_ans: Dictionary = session.call("find_quick_move", Types.Zone.TABLEAU, 0, 0) as Dictionary
	assert_eq(int(q_ans["zone"]), Types.Zone.FOUNDATION)

	# Desfazer restaura estado anterior
	assert_true(bool(session.call("undo")))
	assert_eq(((session.get("tableau") as Array)[0] as PackedInt32Array).size(), 1)
	assert_eq(int(session.get("moves_count")), 0)


func test_stock_draw_recycle_and_serialization() -> void:
	var session: RefCounted = _build_small_session(CoreTypes.Difficulty.MEDIUM, 0)
	session.set("stock", PackedInt32Array([1, 2]))
	session.set("waste", PackedInt32Array())

	var d1: Dictionary = session.call("draw_or_recycle_stock") as Dictionary
	assert_eq(str(d1["action"]), "draw")
	assert_eq(int(d1["card_id"]), 2)
	var d2: Dictionary = session.call("draw_or_recycle_stock") as Dictionary
	assert_eq(str(d2["action"]), "draw")
	assert_eq(int(d2["card_id"]), 1)

	var rec: Dictionary = session.call("draw_or_recycle_stock") as Dictionary
	assert_eq(str(rec["action"]), "recycle")
	assert_eq((session.get("stock") as PackedInt32Array).size(), 2)
	assert_eq((session.get("waste") as PackedInt32Array).size(), 0)

	var roundtrip: RefCounted = SessionScript.from_dict(session.call("to_dict") as Dictionary)
	assert_not_null(roundtrip)
	assert_eq(int(roundtrip.get("moves_count")), int(session.get("moves_count")))
	assert_eq(
		(roundtrip.get("stock") as PackedInt32Array).size(),
		(session.get("stock") as PackedInt32Array).size(),
	)


func test_hard_move_limit_triggers_loss_only_in_hard() -> void:
	var easy_s: RefCounted = _build_small_session(CoreTypes.Difficulty.EASY, 0)
	assert_eq(int(easy_s.call("get_moves_remaining")), -1)
	var hard_s: RefCounted = _build_small_session(CoreTypes.Difficulty.HARD, 2)
	assert_eq(int(hard_s.call("get_moves_remaining")), 2)

	var d1: Dictionary = hard_s.call("draw_or_recycle_stock") as Dictionary
	assert_eq(str(d1["action"]), "draw")
	assert_false(bool(hard_s.call("is_lost")))
	assert_eq(int(hard_s.call("get_moves_remaining")), 1)

	var d2: Dictionary = hard_s.call("draw_or_recycle_stock") as Dictionary
	assert_eq(str(d2["action"]), "recycle")
	assert_true(bool(hard_s.call("is_lost")))
	assert_eq(int(hard_s.call("get_moves_remaining")), 0)
	assert_false(bool(hard_s.call("undo")), "Após derrota não deve permitir undo.")


func test_peek_hint_does_not_consume_hints() -> void:
	var hard_s: RefCounted = _build_small_session(CoreTypes.Difficulty.HARD, 100)
	assert_eq(int(hard_s.call("get_hints_remaining")), 1)
	var peek: Dictionary = hard_s.call("peek_hint") as Dictionary
	assert_eq(str(peek["action"]), "move")
	assert_eq(int(hard_s.call("get_hints_remaining")), 1, "peek_hint não deve consumir dica.")
	var used: Dictionary = hard_s.call("request_hint") as Dictionary
	assert_eq(str(used["action"]), "move")
	assert_eq(int(hard_s.call("get_hints_remaining")), 0)
	var blocked: Dictionary = hard_s.call("request_hint") as Dictionary
	assert_eq(str(blocked["action"]), "none")


func _build_small_session(diff: CoreTypes.Difficulty, p_move_limit: int) -> RefCounted:
	var cards: Dictionary = {
		0: Types.make_card(0, Types.CardKind.ANSWER, 10, "= 10", Types.Op.NONE),
		1: Types.make_card(1, Types.CardKind.EQUATION, 10, "6 + 4", Types.Op.ADD),
		2: Types.make_card(2, Types.CardKind.EQUATION, 10, "15 − 5", Types.Op.SUB),
		3: Types.make_card(3, Types.CardKind.EQUATION, 12, "3 × 4", Types.Op.MUL),
	}
	return (
		SessionScript
		. from_dict(
			{
				"difficulty": CoreTypes.difficulty_to_key(diff),
				"seed_value": 1,
				"group_count": 1,
				"equations_per_group": 2,
				"foundation_slot_count": 3,
				"move_limit": p_move_limit,
				"cards_by_id": cards,
				"foundations": [{}, {}, {}],
				"completed_targets": [],
				"tableau": [[0], [1, 2], [3], []],
				"face_up_from": [0, 0, 0, 0],
				"stock": [3],
				"waste": [],
				"moves_count": 0,
				"score": 0,
				"elapsed_seconds": 0,
				"hints_used": 0,
				"won": false,
				"lost": false,
			}
		)
	)

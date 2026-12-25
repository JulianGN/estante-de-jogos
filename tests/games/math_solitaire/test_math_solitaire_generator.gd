extends TestCase

const Types = preload("res://games/math_solitaire/logic/MathSolitaireTypes.gd")
const Generator = preload("res://games/math_solitaire/logic/MathSolitaireGenerator.gd")
const SessionScript = preload("res://games/math_solitaire/logic/MathSolitaireSession.gd")
const Solver = preload("res://games/math_solitaire/logic/MathSolitaireSolver.gd")


func test_generator_determinism_and_card_counts() -> void:
	var expected_counts: Dictionary = {
		CoreTypes.Difficulty.EASY: 20,
		CoreTypes.Difficulty.MEDIUM: 35,
		CoreTypes.Difficulty.HARD: 45,
	}
	for diff: CoreTypes.Difficulty in CoreTypes.all_difficulties():
		var deal_a: Dictionary = Generator.generate_deal(diff, 1234)
		var deal_b: Dictionary = Generator.generate_deal(diff, 1234)
		var cards_a: Dictionary = deal_a["cards_by_id"] as Dictionary
		var cards_b: Dictionary = deal_b["cards_by_id"] as Dictionary
		assert_eq(cards_a.size(), int(expected_counts[diff]))
		assert_eq(cards_a.size(), cards_b.size())
		assert_eq(int(deal_a["seed_value"]), int(deal_b["seed_value"]))
		assert_eq(
			deal_a["stock"] as PackedInt32Array,
			deal_b["stock"] as PackedInt32Array,
		)


func test_generated_equations_are_arithmetically_exact_and_valid() -> void:
	for diff: CoreTypes.Difficulty in CoreTypes.all_difficulties():
		var profile: Dictionary = Types.get_profile(diff)
		var allowed_ops: PackedInt32Array = profile["ops"] as PackedInt32Array
		var deal: Dictionary = Generator.generate_deal(diff, 4242)
		var cards: Dictionary = deal["cards_by_id"] as Dictionary
		var answer_values: Dictionary = {}
		var seen_exprs: Dictionary = {}

		for cid_var: Variant in cards.keys():
			var card: Dictionary = cards[cid_var] as Dictionary
			assert_true(Types.is_valid_card_dict(card))
			var expr: String = str(card["expression"])
			var val: int = int(card["value"])
			assert_false(seen_exprs.has(expr), "Expressão duplicada: %s" % expr)
			seen_exprs[expr] = true

			if int(card["kind"]) == Types.CardKind.ANSWER:
				assert_eq(expr, "= %d" % val)
				assert_false(answer_values.has(val))
				answer_values[val] = true
			else:
				var op: int = int(card["op"])
				assert_true(allowed_ops.has(op), "Operação não permitida em %s" % expr)
				var evaluated: int = _eval_expression(expr, op)
				assert_eq(evaluated, val, "Expressão '%s' deveria resultar em %d" % [expr, val])

		assert_eq(answer_values.size(), int(profile["group_count"]))


func test_generated_deals_are_solvable_within_budget() -> void:
	for diff: CoreTypes.Difficulty in CoreTypes.all_difficulties():
		var profile: Dictionary = Types.get_profile(diff)
		var move_limit: int = int(profile["move_limit"])
		var budget: int = move_limit if move_limit > 0 else 140
		for seed_idx in range(1, 6):
			var session: RefCounted = SessionScript.create(diff, seed_idx * 97)
			var sim: Dictionary = Solver.simulate_solve(session, budget)
			assert_true(
				bool(sim.get("solved", false)),
				"Seed %d (%s) deveria ser solúvel." % [seed_idx * 97, str(diff)],
			)
			if move_limit > 0:
				assert_true(
					int(sim.get("moves", 9999)) <= move_limit,
					(
						"Seed %d no Difícil deve caber no limite de %d jogadas."
						% [seed_idx * 97, move_limit]
					),
				)


func _eval_expression(expr: String, op: int) -> int:
	var sym: String = Types.op_symbol(op)
	var parts: PackedStringArray = expr.split(" %s " % sym)
	assert_eq(parts.size(), 2, "Formato inválido: %s" % expr)
	var a: int = int(parts[0])
	var b: int = int(parts[1])
	match op:
		Types.Op.ADD:
			return a + b
		Types.Op.SUB:
			return a - b
		Types.Op.MUL:
			return a * b
		Types.Op.DIV:
			assert_eq(a % b, 0, "Divisão deve ser exata: %s" % expr)
			@warning_ignore("integer_division")
			return a / b
	return -99999

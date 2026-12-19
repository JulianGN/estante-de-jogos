extends TestCase

const Types = preload("res://games/buraco/logic/BuracoTypes.gd")
const StateScript = preload("res://games/buraco/logic/BuracoState.gd")
const AI = preload("res://games/buraco/logic/BuracoAI.gd")


func test_ai_vs_ai_finishes_cleanly_in_open_and_closed() -> void:
	for variant: Types.Variant in [Types.Variant.OPEN, Types.Variant.CLOSED]:
		var state: StateScript = StateScript.create_initial(variant, 2026 + int(variant))
		var rng: RandomNumberGenerator = RandomNumberGenerator.new()
		rng.seed = 404 + int(variant)
		var guard: int = 0
		while state.phase != Types.Phase.GAME_OVER and guard < 240:
			var seat: Types.Seat = state.current_turn
			var diff: CoreTypes.Difficulty = (
				CoreTypes.Difficulty.HARD
				if seat == Types.Seat.PLAYER
				else CoreTypes.Difficulty.EASY
			)
			var actions: Array[Dictionary] = AI.play_full_turn(state, seat, diff, rng)
			assert_true(actions.size() >= 1, "IA deve realizar ao menos uma ação por turno.")
			assert_eq(
				state.total_card_count(),
				Types.TOTAL_CARDS,
				"Conservação de 104 cartas violada no turno %d." % guard,
			)
			guard += 1
		assert_eq(
			state.phase,
			Types.Phase.GAME_OVER,
			"Partida IA vs IA (%s) deve terminar sem loop." % Types.variant_label(variant),
		)


func test_ai_all_difficulties_produce_legal_turns() -> void:
	for diff: CoreTypes.Difficulty in CoreTypes.all_difficulties():
		var state: StateScript = StateScript.create_initial(Types.Variant.OPEN, 77 + int(diff))
		var rng: RandomNumberGenerator = RandomNumberGenerator.new()
		rng.seed = 900 + int(diff)
		var actions: Array[Dictionary] = AI.play_full_turn(state, Types.Seat.PLAYER, diff, rng)
		assert_true(actions.size() >= 2, "Turno deve conter compra e descarte.")
		assert_eq(state.total_card_count(), Types.TOTAL_CARDS)
		assert_true(
			state.phase == Types.Phase.GAME_OVER or state.current_turn == Types.Seat.AI,
			"Após turno completo da IA, vez deve passar ao oponente ou encerrar.",
		)

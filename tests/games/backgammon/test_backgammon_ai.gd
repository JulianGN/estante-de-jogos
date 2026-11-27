extends TestCase


func test_evaluate_state_is_zero_sum_and_symmetric() -> void:
	var initial: BackgammonState = BackgammonState.create_initial()
	assert_true(
		is_zero_approx(BackgammonAI.evaluate_state(initial, BackgammonTypes.Player.PLAYER_ONE)),
		"Posição inicial deve avaliar 0.0 para Jogador 1.",
	)
	assert_true(
		is_zero_approx(BackgammonAI.evaluate_state(initial, BackgammonTypes.Player.PLAYER_TWO)),
		"Posição inicial deve avaliar 0.0 para Jogador 2.",
	)

	var contact: BackgammonState = BackgammonState.create_empty()
	contact.bar_player = 1
	contact.points[21] = 2
	contact.points[12] = 4
	contact.points[5] = 4
	contact.points[4] = 3
	contact.points[3] = 1
	contact.points[0] = -2
	contact.points[18] = -2
	contact.points[19] = -3
	contact.points[20] = -3
	contact.points[10] = -4
	contact.points[8] = -1
	assert_true(contact.is_valid())

	var eval_p1: float = BackgammonAI.evaluate_state(contact, BackgammonTypes.Player.PLAYER_ONE)
	var eval_p2: float = BackgammonAI.evaluate_state(contact, BackgammonTypes.Player.PLAYER_TWO)
	assert_true(absf(eval_p1 + eval_p2) < 0.001, "Avaliação de contato deve ter soma zero.")

	var race: BackgammonState = BackgammonState.create_empty()
	race.points[2] = 3
	race.points[1] = 2
	race.off_player = 10
	race.points[20] = -4
	race.points[22] = -3
	race.off_ai = 8
	assert_true(race.is_valid())

	var race_p1: float = BackgammonAI.evaluate_state(race, BackgammonTypes.Player.PLAYER_ONE)
	var race_p2: float = BackgammonAI.evaluate_state(race, BackgammonTypes.Player.PLAYER_TWO)
	assert_true(absf(race_p1 + race_p2) < 0.001, "Avaliação de corrida deve ter soma zero.")


func test_race_detection_and_terminal_ordering() -> void:
	var initial: BackgammonState = BackgammonState.create_initial()
	assert_false(BackgammonAI.is_race_position(initial))

	var with_bar: BackgammonState = BackgammonState.create_empty()
	with_bar.bar_ai = 1
	with_bar.points[2] = 15
	with_bar.points[21] = -14
	assert_false(BackgammonAI.is_race_position(with_bar))

	var pure_race: BackgammonState = BackgammonState.create_empty()
	pure_race.points[5] = 5
	pure_race.off_player = 10
	pure_race.points[18] = -5
	pure_race.off_ai = 10
	assert_true(BackgammonAI.is_race_position(pure_race))

	var win_bg: BackgammonState = BackgammonState.create_empty()
	win_bg.off_ai = 15
	win_bg.bar_player = 1
	win_bg.points[10] = 14

	var win_gammon: BackgammonState = BackgammonState.create_empty()
	win_gammon.off_ai = 15
	win_gammon.points[10] = 15

	var win_single: BackgammonState = BackgammonState.create_empty()
	win_single.off_ai = 15
	win_single.off_player = 1
	win_single.points[2] = 14

	var loss_single: BackgammonState = BackgammonState.create_empty()
	loss_single.off_player = 15
	loss_single.off_ai = 2
	loss_single.points[20] = -13

	var ai: BackgammonTypes.Player = BackgammonTypes.Player.PLAYER_TWO
	assert_true(
		BackgammonAI.evaluate_state(win_bg, ai) > BackgammonAI.evaluate_state(win_gammon, ai)
	)
	assert_true(
		BackgammonAI.evaluate_state(win_gammon, ai) > BackgammonAI.evaluate_state(win_single, ai)
	)
	assert_true(
		BackgammonAI.evaluate_state(win_single, ai) > BackgammonAI.evaluate_state(pure_race, ai)
	)
	assert_true(
		BackgammonAI.evaluate_state(pure_race, ai) > BackgammonAI.evaluate_state(loss_single, ai)
	)


func test_heuristic_values_hits_blocks_and_safety() -> void:
	# Posição forte para IA: oponente na barra, home board fechado em 18..21 e sem blots.
	var strong_ai: BackgammonState = BackgammonState.create_empty()
	strong_ai.bar_player = 1
	strong_ai.points[10] = 14
	strong_ai.points[18] = -3
	strong_ai.points[19] = -3
	strong_ai.points[20] = -3
	strong_ai.points[21] = -3
	strong_ai.points[12] = -3

	# Posição fraca para IA: vários blots em tiro direto e oponente livre.
	var weak_ai: BackgammonState = BackgammonState.create_empty()
	weak_ai.points[19] = 2
	weak_ai.points[10] = 13
	weak_ai.points[18] = -1
	weak_ai.points[16] = -1
	weak_ai.points[14] = -1
	weak_ai.points[12] = -12

	var score_strong: float = BackgammonAI.evaluate_state(
		strong_ai, BackgammonTypes.Player.PLAYER_TWO
	)
	var score_weak: float = BackgammonAI.evaluate_state(weak_ai, BackgammonTypes.Player.PLAYER_TWO)
	assert_true(score_strong > score_weak + 40.0)

	# Em corrida pura, vantagem de pips pontua claramente positivo.
	var race_ahead: BackgammonState = BackgammonState.create_empty()
	race_ahead.points[2] = 5
	race_ahead.off_player = 10
	race_ahead.points[22] = -5
	race_ahead.off_ai = 10
	assert_true(BackgammonAI.evaluate_state(race_ahead, BackgammonTypes.Player.PLAYER_TWO) > 0.0)


func test_choose_sequence_handles_blocked_and_difficulty_tiers() -> void:
	var blocked: BackgammonState = BackgammonState.create_empty(BackgammonTypes.Player.PLAYER_TWO)
	blocked.bar_ai = 1
	blocked.points[18] = -14
	blocked.points[2] = 2
	blocked.points[4] = 2
	blocked.points[23] = 11
	assert_null(
		BackgammonAI.choose_turn_sequence(
			blocked, PackedInt32Array([3, 5]), CoreTypes.Difficulty.HARD
		),
		"Sem jogada legal, IA deve retornar null.",
	)

	var state: BackgammonState = BackgammonState.create_initial(BackgammonTypes.Player.PLAYER_TWO)
	var dice: PackedInt32Array = PackedInt32Array([3, 1])
	var ranked: Array[BackgammonAI.ScoredSequence] = BackgammonAI.rank_turn_sequences(state, dice)
	assert_true(ranked.size() >= 6, "Abertura 3-1 deve gerar pelo menos 6 jogadas distintas.")

	var hard_pick: BackgammonTurnSequence = BackgammonAI.choose_turn_sequence(
		state, dice, CoreTypes.Difficulty.HARD
	)
	assert_not_null(hard_pick)
	assert_eq(hard_pick.to_key(), ranked[0].sequence.to_key())

	var top3_keys: PackedStringArray = PackedStringArray()
	for i in range(3):
		top3_keys.append(ranked[i].sequence.to_key())

	var bottom_keys: PackedStringArray = PackedStringArray()
	for i in range(ranked.size() / 2, ranked.size()):
		bottom_keys.append(ranked[i].sequence.to_key())

	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 4242
	for _sample in range(25):
		var med_pick: BackgammonTurnSequence = BackgammonAI.choose_turn_sequence(
			state, dice, CoreTypes.Difficulty.MEDIUM, rng
		)
		assert_true(
			top3_keys.has(med_pick.to_key()),
			"Nível Médio deve escolher apenas entre as top 3 jogadas.",
		)
		var easy_pick: BackgammonTurnSequence = BackgammonAI.choose_turn_sequence(
			state, dice, CoreTypes.Difficulty.EASY, rng
		)
		assert_true(
			bottom_keys.has(easy_pick.to_key()),
			"Nível Fácil deve escolher apenas na metade mediana/inferior.",
		)


func test_hard_ai_beats_easy_ai_and_meets_mobile_latency() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 987654321

	var hard_wins: int = 0
	var easy_wins: int = 0
	var total_ai_decisions: int = 0
	var total_ai_usec: int = 0

	for game_idx in range(16):
		var hard_player: BackgammonTypes.Player = (
			BackgammonTypes.Player.PLAYER_ONE
			if game_idx % 2 == 0
			else BackgammonTypes.Player.PLAYER_TWO
		)
		var start_player: BackgammonTypes.Player = (
			BackgammonTypes.Player.PLAYER_ONE
			if (game_idx / 2) % 2 == 0
			else BackgammonTypes.Player.PLAYER_TWO
		)
		var state: BackgammonState = BackgammonState.create_initial(start_player)
		var turns: int = 0

		while not BackgammonRules.is_game_over(state) and turns < 300:
			var roll: PackedInt32Array = BackgammonRules.roll_dice(rng)
			var diff: CoreTypes.Difficulty = (
				CoreTypes.Difficulty.HARD
				if state.current_turn == hard_player
				else CoreTypes.Difficulty.EASY
			)
			var started_usec: int = Time.get_ticks_usec()
			var picked: BackgammonTurnSequence = BackgammonAI.choose_turn_sequence(
				state, roll, diff, rng
			)
			total_ai_usec += Time.get_ticks_usec() - started_usec
			total_ai_decisions += 1

			if picked != null:
				state = picked.resulting_state
				assert_true(state.is_valid())
			if not BackgammonRules.is_game_over(state):
				state.switch_turn()
			turns += 1

		assert_true(
			BackgammonRules.is_game_over(state),
			"Partida IA vs IA #%d não deve travar." % game_idx,
		)
		if BackgammonRules.get_winner(state) == hard_player:
			hard_wins += 1
		else:
			easy_wins += 1

	assert_true(
		hard_wins >= 11,
		"IA Difícil deve vencer amplamente a IA Fácil (%d vs %d)." % [hard_wins, easy_wins],
	)
	var avg_ms: float = float(total_ai_usec) / float(maxi(1, total_ai_decisions)) / 1000.0
	print(
		(
			"Torneio IA HARD vs EASY: %d-%d | Latência média: %.2f ms/turno"
			% [hard_wins, easy_wins, avg_ms]
		)
	)
	assert_true(
		avg_ms < 50.0, "Latência média da IA deve ficar abaixo de 50 ms (%.2f ms)." % avg_ms
	)

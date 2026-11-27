extends TestCase


func test_opening_roll_3_1_makes_point_5_and_keeps_invariants() -> void:
	var state: BackgammonState = BackgammonState.create_initial()
	var sequences: Array[BackgammonTurnSequence] = BackgammonRules.get_all_legal_turn_sequences(
		state, PackedInt32Array([3, 1])
	)
	assert_true(sequences.size() > 0)

	var found_make_5: bool = false
	for seq in sequences:
		assert_eq(seq.get_move_count(), 2)
		assert_true(seq.resulting_state.is_valid())
		if seq.resulting_state.points[4] == 2:
			found_make_5 = true
	assert_true(found_make_5, "Abertura 3-1 deve permitir fazer o ponto 5 (índice 4).")


func test_bar_entry_is_mandatory_and_symmetric() -> void:
	var state: BackgammonState = BackgammonState.create_empty(BackgammonTypes.Player.PLAYER_ONE)
	state.bar_player = 1
	state.points[10] = 14
	state.points[18] = -2
	state.points[19] = -1
	state.points[0] = -12

	var seqs: Array[BackgammonTurnSequence] = BackgammonRules.get_all_legal_turn_sequences(
		state, PackedInt32Array([5, 6])
	)
	assert_eq(seqs.size(), 2)
	for seq in seqs:
		assert_eq(seq.get_move_count(), 2)
		assert_eq(seq.moves[0].from_point, BackgammonTypes.BAR_POINT)
		assert_eq(seq.moves[0].to_point, 19)
		assert_true(seq.moves[0].is_hit, "Entrada em blot inimigo deve capturar.")
		assert_eq(seq.resulting_state.bar_player, 0)
		assert_eq(seq.resulting_state.bar_ai, 1)

	# Entrada totalmente bloqueada para Player 2
	var p2_blocked: BackgammonState = BackgammonState.create_empty(
		BackgammonTypes.Player.PLAYER_TWO
	)
	p2_blocked.bar_ai = 1
	p2_blocked.points[18] = -14
	p2_blocked.points[2] = 2
	p2_blocked.points[4] = 2
	p2_blocked.points[23] = 11
	var p2_seqs: Array[BackgammonTurnSequence] = BackgammonRules.get_all_legal_turn_sequences(
		p2_blocked, PackedInt32Array([3, 5])
	)
	assert_eq(p2_seqs.size(), 0, "Sem saída da barra, turno não tem jogadas.")


func test_two_on_bar_requires_clearing_bar_before_board_moves() -> void:
	var state: BackgammonState = BackgammonState.create_empty(BackgammonTypes.Player.PLAYER_ONE)
	state.bar_player = 2
	state.points[10] = 13
	state.points[0] = -15

	var seqs: Array[BackgammonTurnSequence] = BackgammonRules.get_all_legal_turn_sequences(
		state, PackedInt32Array([1, 2])
	)
	assert_true(seqs.size() > 0)
	for seq in seqs:
		assert_eq(seq.get_move_count(), 2)
		assert_eq(seq.moves[0].from_point, BackgammonTypes.BAR_POINT)
		assert_eq(seq.moves[1].from_point, BackgammonTypes.BAR_POINT)
		assert_eq(seq.resulting_state.bar_player, 0)


func test_preserves_intermediate_hit_difference_with_same_destination() -> void:
	var state: BackgammonState = BackgammonState.create_empty(BackgammonTypes.Player.PLAYER_ONE)
	state.points[10] = 1
	state.off_player = 14
	state.points[8] = -1
	state.points[1] = -14

	var seqs: Array[BackgammonTurnSequence] = BackgammonRules.get_all_legal_turn_sequences(
		state, PackedInt32Array([2, 3])
	)
	assert_eq(seqs.size(), 2, "Caminho com captura e caminho sem captura devem ser distintos.")

	var hit_bars: Array[int] = []
	for seq in seqs:
		hit_bars.append(seq.resulting_state.bar_ai)
	hit_bars.sort()
	assert_eq(hit_bars, [0, 1])


func test_doubles_expand_to_four_and_handle_partial_blocks() -> void:
	var state: BackgammonState = BackgammonState.create_empty(BackgammonTypes.Player.PLAYER_ONE)
	state.points[20] = 2
	state.off_player = 13
	state.points[10] = -15

	var seqs: Array[BackgammonTurnSequence] = BackgammonRules.get_all_legal_turn_sequences(
		state, PackedInt32Array([4, 4])
	)
	assert_eq(seqs.size(), 3)
	var found_both_at_12: bool = false
	for seq in seqs:
		assert_eq(seq.get_move_count(), 4)
		if seq.resulting_state.points[12] == 2:
			found_both_at_12 = true
	assert_true(found_both_at_12, "Deve incluir mover ambas as peças até a casa 12.")

	# Bloqueio em 12 restringe a dupla para apenas 2 movimentos (20->16 com ambas)
	var blocked: BackgammonState = state.clone()
	blocked.points[12] = -2
	blocked.points[10] = -13
	var partial_seqs: Array[BackgammonTurnSequence] = BackgammonRules.get_all_legal_turn_sequences(
		blocked, PackedInt32Array([4, 4])
	)
	assert_eq(partial_seqs.size(), 1)
	assert_eq(partial_seqs[0].get_move_count(), 2)
	assert_eq(partial_seqs[0].resulting_state.points[16], 2)


func test_bear_off_rules_overshoot_and_dynamic_unlock() -> void:
	# Proibido bear-off com peça fora do quadrante interno
	var outside: BackgammonState = BackgammonState.create_empty(BackgammonTypes.Player.PLAYER_ONE)
	outside.points[6] = 1
	outside.points[2] = 1
	outside.off_player = 13
	outside.points[23] = -15
	var outside_moves: Array[BackgammonMove] = BackgammonRules.get_single_die_moves(
		outside, 3, BackgammonTypes.Player.PLAYER_ONE
	)
	for move in outside_moves:
		assert_false(move.is_bear_off(), "Não pode retirar com peça fora do quadrante interno.")

	# Overshoot proibido na casa 1 enquanto casa 4 tem peça, mas desbloqueia após retirar casa 4
	var home: BackgammonState = BackgammonState.create_empty(BackgammonTypes.Player.PLAYER_ONE)
	home.points[4] = 1
	home.points[1] = 1
	home.off_player = 13
	home.points[23] = -15

	var single_six: Array[BackgammonMove] = BackgammonRules.get_single_die_moves(
		home, 6, BackgammonTypes.Player.PLAYER_ONE
	)
	assert_eq(single_six.size(), 1)
	assert_eq(single_six[0].from_point, 4)
	assert_true(single_six[0].is_bear_off())

	var turn_seqs: Array[BackgammonTurnSequence] = BackgammonRules.get_all_legal_turn_sequences(
		home, PackedInt32Array([5, 6])
	)
	var found_double_bear_off: bool = false
	for seq in turn_seqs:
		if seq.resulting_state.off_player == 15:
			found_double_bear_off = true
	assert_true(found_double_bear_off, "Retirar ponto 5 com 5 deve desbloquear overshoot com 6.")

	# Bear-off simétrico para Player 2 (quadrante 18..23)
	var p2_home: BackgammonState = BackgammonState.create_empty(BackgammonTypes.Player.PLAYER_TWO)
	p2_home.points[21] = -1
	p2_home.off_ai = 14
	p2_home.points[0] = 15
	var p2_seqs: Array[BackgammonTurnSequence] = BackgammonRules.get_all_legal_turn_sequences(
		p2_home, PackedInt32Array([6, 6])
	)
	assert_eq(p2_seqs.size(), 1)
	assert_eq(p2_seqs[0].get_move_count(), 1, "Vitória encerra o turno sem exigir dados extras.")
	assert_true(BackgammonRules.is_game_over(p2_seqs[0].resulting_state))
	assert_eq(
		BackgammonRules.get_winner(p2_seqs[0].resulting_state),
		BackgammonTypes.Player.PLAYER_TWO,
	)


func test_must_maximize_dice_and_play_higher_die_when_only_one_fits() -> void:
	# Com [2, 4], peças em 10 e 5 (e 13 peças em 2 bloqueadas em 0):
	# - 5->3(2) vira dead-end de 1 dado, pois 3->-1 é inválido e 5->1(4) está bloqueado.
	# - 10->8(2) seguido de 8->4(4) usa ambos os dados (única sequência legal).
	var state: BackgammonState = BackgammonState.create_empty(BackgammonTypes.Player.PLAYER_ONE)
	state.points[10] = 1
	state.points[5] = 1
	state.points[2] = 13
	state.points[6] = -2
	state.points[1] = -2
	state.points[0] = -11
	var seqs: Array[BackgammonTurnSequence] = BackgammonRules.get_all_legal_turn_sequences(
		state, PackedInt32Array([2, 4])
	)
	assert_eq(seqs.size(), 1)
	assert_eq(seqs[0].get_move_count(), 2)
	assert_eq(seqs[0].moves[0].from_point, 10)
	assert_eq(seqs[0].moves[0].to_point, 8)
	assert_eq(seqs[0].moves[1].from_point, 8)
	assert_eq(seqs[0].moves[1].to_point, 4)

	# Tap-to-move não deve oferecer o dead-end 5->3
	var moves_from_5: Array[BackgammonMove] = BackgammonRules.get_legal_moves_from(
		state, PackedInt32Array([2, 4]), 5
	)
	assert_eq(moves_from_5.size(), 0, "Movimento dead-end não deve ser oferecido no Tap-to-Move.")

	# Regra do maior dado quando apenas 1 de [2, 5] pode ser jogado:
	var single_only: BackgammonState = BackgammonState.create_empty(
		BackgammonTypes.Player.PLAYER_ONE
	)
	single_only.points[10] = 1
	single_only.points[11] = 14
	single_only.points[9] = -2  # 11-2=9 bloqueado
	single_only.points[6] = -2  # 11-5=6 bloqueado
	single_only.points[3] = -2  # 10-2=8 -> 8-5=3 bloqueado; 10-5=5 -> 5-2=3 bloqueado
	single_only.points[0] = -9
	# 10->8(2) possível (1 mov), 10->5(5) possível (1 mov), nenhum permite 2º dado!
	var one_die_seqs: Array[BackgammonTurnSequence] = BackgammonRules.get_all_legal_turn_sequences(
		single_only, PackedInt32Array([2, 5])
	)
	assert_eq(one_die_seqs.size(), 1)
	assert_eq(one_die_seqs[0].get_move_count(), 1)
	assert_eq(one_die_seqs[0].moves[0].die_value, 5, "Deve obrigar uso do maior dado (5).")


func test_tap_to_move_midturn_doubles_do_not_reexpand() -> void:
	var state: BackgammonState = BackgammonState.create_empty(BackgammonTypes.Player.PLAYER_ONE)
	state.points[20] = 1
	state.off_player = 14
	state.points[0] = -15
	state.remaining_dice = PackedInt32Array([4, 4])

	var seqs: Array[BackgammonTurnSequence] = BackgammonRules.get_all_legal_turn_sequences(
		state, state.remaining_dice, false, false
	)
	assert_eq(seqs.size(), 1)
	assert_eq(seqs[0].get_move_count(), 2, "2 quatros restantes não devem re-expandir para 4.")

	var first_moves: Array[BackgammonMove] = BackgammonRules.get_legal_moves_from(
		state, state.remaining_dice, 20
	)
	assert_eq(first_moves.size(), 1)
	assert_eq(first_moves[0].to_point, 16)


func test_victory_types_single_gammon_backgammon_symmetric() -> void:
	var ongoing: BackgammonState = BackgammonState.create_initial()
	assert_false(BackgammonRules.is_game_over(ongoing))
	assert_eq(BackgammonRules.get_victory_type(ongoing), BackgammonTypes.VictoryType.NONE)

	# SINGLE para Player 1
	var single_p1: BackgammonState = BackgammonState.create_empty()
	single_p1.off_player = 15
	single_p1.off_ai = 1
	single_p1.points[22] = -14
	assert_eq(BackgammonRules.get_victory_type(single_p1), BackgammonTypes.VictoryType.SINGLE)
	assert_eq(BackgammonTypes.victory_multiplier(BackgammonTypes.VictoryType.SINGLE), 1)

	# GAMMON para Player 1 (P2 com 0 off, fora da barra e fora de 0..5)
	var gammon_p1: BackgammonState = BackgammonState.create_empty()
	gammon_p1.off_player = 15
	gammon_p1.points[10] = -15
	assert_eq(BackgammonRules.get_victory_type(gammon_p1), BackgammonTypes.VictoryType.GAMMON)
	assert_eq(BackgammonTypes.victory_multiplier(BackgammonTypes.VictoryType.GAMMON), 2)

	# BACKGAMMON para Player 1 por peça na barra
	var bg_bar: BackgammonState = gammon_p1.clone()
	bg_bar.points[10] = -14
	bg_bar.bar_ai = 1
	assert_eq(BackgammonRules.get_victory_type(bg_bar), BackgammonTypes.VictoryType.BACKGAMMON)
	assert_eq(BackgammonTypes.victory_multiplier(BackgammonTypes.VictoryType.BACKGAMMON), 3)

	# BACKGAMMON para Player 2 por peça de Player 1 em 18..23
	var bg_p2: BackgammonState = BackgammonState.create_empty()
	bg_p2.off_ai = 15
	bg_p2.points[18] = 1
	bg_p2.points[10] = 14
	assert_eq(BackgammonRules.get_winner(bg_p2), BackgammonTypes.Player.PLAYER_TWO)
	assert_eq(BackgammonRules.get_victory_type(bg_p2), BackgammonTypes.VictoryType.BACKGAMMON)


func test_deterministic_random_games_always_valid_and_terminate() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 20261126

	for game_idx in range(10):
		var start_p: BackgammonTypes.Player = (
			BackgammonTypes.Player.PLAYER_ONE
			if game_idx % 2 == 0
			else BackgammonTypes.Player.PLAYER_TWO
		)
		var state: BackgammonState = BackgammonState.create_initial(start_p)
		var turns: int = 0

		while not BackgammonRules.is_game_over(state) and turns < 400:
			var roll: PackedInt32Array = BackgammonRules.roll_dice(rng)
			state.remaining_dice = BackgammonRules.expand_dice(roll[0], roll[1])
			var seqs: Array[BackgammonTurnSequence] = BackgammonRules.get_all_legal_turn_sequences(
				state, roll
			)
			if not seqs.is_empty():
				var picked: BackgammonTurnSequence = seqs[rng.randi_range(0, seqs.size() - 1)]
				state = picked.resulting_state
				assert_true(
					state.is_valid(),
					"Estado inválido na partida %d turno %d." % [game_idx, turns],
				)
			if not BackgammonRules.is_game_over(state):
				state.switch_turn()
			turns += 1

		assert_true(
			BackgammonRules.is_game_over(state),
			"Partida %d deve encerrar em menos de 400 turnos." % game_idx,
		)
		assert_ne(
			BackgammonRules.get_victory_type(state),
			BackgammonTypes.VictoryType.NONE,
		)

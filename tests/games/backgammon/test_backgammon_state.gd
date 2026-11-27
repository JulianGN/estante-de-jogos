extends TestCase


func test_initial_state_setup_and_pips() -> void:
	var state: BackgammonState = BackgammonState.create_initial()
	assert_true(state.is_valid(), "Estado inicial deve ser válido.")
	assert_eq(state.get_total_checkers(BackgammonTypes.Player.PLAYER_ONE), 15)
	assert_eq(state.get_total_checkers(BackgammonTypes.Player.PLAYER_TWO), 15)
	assert_eq(state.get_pip_count(BackgammonTypes.Player.PLAYER_ONE), 167)
	assert_eq(state.get_pip_count(BackgammonTypes.Player.PLAYER_TWO), 167)
	assert_eq(state.get_checker_count(23, BackgammonTypes.Player.PLAYER_ONE), 2)
	assert_eq(state.get_checker_count(0, BackgammonTypes.Player.PLAYER_TWO), 2)
	assert_false(state.all_checkers_in_home_board(BackgammonTypes.Player.PLAYER_ONE))
	assert_false(state.all_checkers_in_home_board(BackgammonTypes.Player.PLAYER_TWO))


func test_clone_is_deep_and_independent() -> void:
	var original: BackgammonState = BackgammonState.create_initial()
	original.remaining_dice = PackedInt32Array([3, 5])
	var copy: BackgammonState = original.clone()

	copy.points[23] = 0
	copy.bar_player = 2
	copy.off_ai = 1
	copy.current_turn = BackgammonTypes.Player.PLAYER_TWO
	copy.remaining_dice[0] = 6

	assert_eq(original.points[23], 2)
	assert_eq(original.bar_player, 0)
	assert_eq(original.off_ai, 0)
	assert_eq(original.current_turn, BackgammonTypes.Player.PLAYER_ONE)
	assert_eq(original.remaining_dice[0], 3)


func test_pip_count_with_bar_and_borne_off() -> void:
	var state: BackgammonState = BackgammonState.create_empty()
	state.bar_player = 1
	state.points[0] = 2
	state.points[5] = 2
	state.off_player = 10

	state.bar_ai = 2
	state.points[23] = -3
	state.off_ai = 10

	assert_true(state.is_valid())
	# P1: 1*25 + 2*1 + 2*6 = 39
	assert_eq(state.get_pip_count(BackgammonTypes.Player.PLAYER_ONE), 39)
	# P2: 2*25 + 3*1 = 53
	assert_eq(state.get_pip_count(BackgammonTypes.Player.PLAYER_TWO), 53)
	assert_false(state.all_checkers_in_home_board(BackgammonTypes.Player.PLAYER_ONE))

	state.bar_player = 0
	state.points[0] = 3
	assert_true(state.all_checkers_in_home_board(BackgammonTypes.Player.PLAYER_ONE))


func test_validation_rejects_invalid_states() -> void:
	var bad_count: BackgammonState = BackgammonState.create_initial()
	bad_count.points[23] = 1
	assert_false(bad_count.is_valid(), "Total != 15 deve falhar.")

	var negative_bar: BackgammonState = BackgammonState.create_initial()
	negative_bar.bar_player = -1
	assert_false(negative_bar.is_valid(), "Barra negativa deve falhar.")

	var bad_die: BackgammonState = BackgammonState.create_initial()
	bad_die.remaining_dice = PackedInt32Array([0, 7])
	assert_false(bad_die.is_valid(), "Dado fora de 1..6 deve falhar.")


func test_state_key_and_switch_turn() -> void:
	var s1: BackgammonState = BackgammonState.create_initial()
	var s2: BackgammonState = s1.clone()
	assert_eq(s1.get_state_key(), s2.get_state_key())

	s2.switch_turn(PackedInt32Array([4, 2]))
	assert_eq(s2.current_turn, BackgammonTypes.Player.PLAYER_TWO)
	assert_eq(s2.remaining_dice, PackedInt32Array([4, 2]))
	assert_ne(s1.get_state_key(), s2.get_state_key())

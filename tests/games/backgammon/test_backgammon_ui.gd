extends TestCase

const BOARD_SCENE: PackedScene = preload("res://games/backgammon/ui/BackgammonBoard.tscn")
const GAME_SCENE: PackedScene = preload("res://games/backgammon/ui/BackgammonGame.tscn")


func test_board_hit_test_covers_all_24_points_bar_and_bear_off() -> void:
	var board: BackgammonBoard = BOARD_SCENE.instantiate() as BackgammonBoard
	assert_not_null(board)
	board.size = Vector2(1000.0, 1280.0)
	board.render_state(BackgammonState.create_initial())

	for point_idx in range(BackgammonTypes.BOARD_SIZE):
		var player: BackgammonTypes.Player = (
			BackgammonTypes.Player.PLAYER_ONE
			if point_idx < 12
			else BackgammonTypes.Player.PLAYER_TWO
		)
		var center: Vector2 = board.get_point_center(point_idx, player)
		assert_eq(
			board.hit_test_point(center),
			point_idx,
			"Hit test falhou para casa %d." % point_idx,
		)

	var bar_p1: Vector2 = board.get_point_center(
		BackgammonTypes.BAR_POINT, BackgammonTypes.Player.PLAYER_ONE
	)
	assert_eq(board.hit_test_point(bar_p1), BackgammonTypes.BAR_POINT)

	var off_p1: Vector2 = board.get_point_center(
		BackgammonTypes.BEAR_OFF_POINT, BackgammonTypes.Player.PLAYER_ONE
	)
	assert_eq(board.hit_test_point(off_p1), BackgammonTypes.BEAR_OFF_POINT)
	board.free()


func test_tap_to_move_undo_confirm_and_ai_turn() -> void:
	var game: BackgammonGame = GAME_SCENE.instantiate() as BackgammonGame
	game.set_animations_enabled(false)
	game.set_rng_seed(12345)
	game.setup_session(
		GameSessionConfig.create(
			"backgammon", CoreTypes.GameMode.VS_AI, CoreTypes.Difficulty.MEDIUM
		)
	)
	scene_tree.root.add_child(game)
	await scene_tree.process_frame

	assert_eq(game.get_turn_phase(), BackgammonGame.TurnPhase.WAITING_FOR_ROLL)
	assert_contains(game.get_pips_text(), "167")
	assert_null(
		game.find_child("TurnPanel", true, false),
		"Barra superior de status do turno deve ter sido removida.",
	)
	assert_null(
		game.find_child("TurnStatusLabel", true, false),
		"TurnStatusLabel não deve mais existir.",
	)
	assert_true(game.is_roll_prompt_active(), "Rolar Dados deve estar em estado pulsante.")

	var auto_btn: Button = game.get_auto_button()
	assert_not_null(auto_btn)
	assert_eq(auto_btn.text, "", "Botão Auto deve exibir apenas ícone.")
	assert_not_null(auto_btn.icon)
	var hud: BaseGameHUD = game.find_child("BaseGameHUD", true, false) as BaseGameHUD
	assert_not_null(hud)
	assert_true(auto_btn.get_parent() == hud.get_extra_slot())

	game.trigger_roll(PackedInt32Array([3, 1]))
	assert_eq(game.get_turn_phase(), BackgammonGame.TurnPhase.PLAYER_MOVING)
	assert_false(game.is_roll_prompt_active(), "Pulso de Rolar Dados deve parar após rolar.")

	# Move 7 -> 4 e desfaz
	game.handle_point_tap(7)
	game.handle_point_tap(4)
	assert_eq(game.get_state().points[7], 2)
	assert_eq(game.get_state().points[4], 1)

	game.undo_last_move()
	assert_eq(game.get_state().points[7], 3)
	assert_eq(game.get_state().points[4], 0)
	assert_eq(game.get_state().get_pip_count(BackgammonTypes.Player.PLAYER_ONE), 167)

	# Faz o ponto 5 (7->4 e 5->4)
	game.handle_point_tap(7)
	game.handle_point_tap(4)
	game.handle_point_tap(5)
	game.handle_point_tap(4)
	assert_eq(game.get_state().points[4], 2)
	assert_eq(game.get_turn_phase(), BackgammonGame.TurnPhase.WAITING_CONFIRM)

	# Confirmar dispara turno da IA (síncrono com animations_enabled=false) e retorna ao Jogador 1
	game.confirm_turn()
	assert_true(game.get_state().is_valid())
	assert_eq(game.get_state().current_turn, BackgammonTypes.Player.PLAYER_ONE)
	assert_eq(game.get_turn_phase(), BackgammonGame.TurnPhase.WAITING_FOR_ROLL)

	game.set_animations_enabled(true)
	assert_eq(game.get_turn_phase(), BackgammonGame.TurnPhase.WAITING_FOR_ROLL)
	await scene_tree.process_frame
	game.set_animations_enabled(false)

	scene_tree.root.remove_child(game)
	game.free()
	await scene_tree.process_frame


func test_two_players_local_alternates_without_ai() -> void:
	var game: BackgammonGame = GAME_SCENE.instantiate() as BackgammonGame
	game.set_animations_enabled(false)
	game.setup_session(GameSessionConfig.create("backgammon", CoreTypes.GameMode.LOCAL_TWO_PLAYERS))
	scene_tree.root.add_child(game)
	await scene_tree.process_frame

	game.trigger_roll(PackedInt32Array([3, 1]))
	game.handle_point_tap(7)
	game.handle_point_tap(4)
	game.handle_point_tap(5)
	game.handle_point_tap(4)
	game.confirm_turn()

	assert_eq(game.get_state().current_turn, BackgammonTypes.Player.PLAYER_TWO)
	assert_eq(game.get_turn_phase(), BackgammonGame.TurnPhase.WAITING_FOR_ROLL)

	game.trigger_roll(PackedInt32Array([3, 4]))
	game.handle_point_tap(0)
	game.handle_point_tap(3)
	assert_eq(game.get_state().get_checker_count(3, BackgammonTypes.Player.PLAYER_TWO), 1)

	scene_tree.root.remove_child(game)
	game.free()
	await scene_tree.process_frame


func test_real_bear_off_gammon_emits_game_result() -> void:
	var game: BackgammonGame = GAME_SCENE.instantiate() as BackgammonGame
	game.set_animations_enabled(false)
	game.setup_session(
		GameSessionConfig.create("backgammon", CoreTypes.GameMode.VS_AI, CoreTypes.Difficulty.HARD)
	)
	scene_tree.root.add_child(game)
	await scene_tree.process_frame

	var captured_results: Array[GameResult] = []
	var conn_err: Error = game.game_finished.connect(
		func(res: GameResult) -> void: captured_results.append(res)
	)
	assert_eq(conn_err, OK)

	var near_win: BackgammonState = BackgammonState.create_empty(BackgammonTypes.Player.PLAYER_ONE)
	near_win.points[0] = 1
	near_win.off_player = 14
	near_win.points[10] = -15
	game.load_state_for_testing(near_win)

	game.trigger_roll(PackedInt32Array([1, 2]))
	game.handle_point_tap(0)
	game.handle_point_tap(BackgammonTypes.BEAR_OFF_POINT)

	assert_eq(game.get_turn_phase(), BackgammonGame.TurnPhase.GAME_OVER)
	assert_eq(captured_results.size(), 1)
	assert_eq(captured_results[0].outcome, CoreTypes.MatchOutcome.WIN)
	assert_eq(captured_results[0].score_multiplier, 2)
	assert_eq(captured_results[0].score_label, "Gammon")

	scene_tree.root.remove_child(game)
	game.free()
	await scene_tree.process_frame


func test_auto_play_finishes_won_endgame_and_resets_on_replay() -> void:
	var game: BackgammonGame = GAME_SCENE.instantiate() as BackgammonGame
	game.set_animations_enabled(false)
	game.set_rng_seed(777)
	game.setup_session(
		GameSessionConfig.create("backgammon", CoreTypes.GameMode.VS_AI, CoreTypes.Difficulty.EASY)
	)
	scene_tree.root.add_child(game)
	await scene_tree.process_frame

	var results: Array[GameResult] = []
	var conn_err: Error = game.game_finished.connect(
		func(res: GameResult) -> void: results.append(res)
	)
	assert_eq(conn_err, OK)

	# Final claro de bear-off: 4 peças de P1 no quadrante interno e 15 de P2 longe em 10.
	var endgame: BackgammonState = BackgammonState.create_empty(BackgammonTypes.Player.PLAYER_ONE)
	endgame.points[0] = 2
	endgame.points[1] = 2
	endgame.off_player = 11
	endgame.points[10] = -15
	game.load_state_for_testing(endgame)

	game.set_auto_play(true)
	assert_eq(game.get_turn_phase(), BackgammonGame.TurnPhase.GAME_OVER)
	assert_false(game.is_auto_play_enabled(), "Auto-play deve desligar ao terminar a partida.")
	assert_eq(results.size(), 1)
	assert_eq(results[0].outcome, CoreTypes.MatchOutcome.WIN)

	scene_tree.root.remove_child(game)
	game.free()
	await scene_tree.process_frame


func test_auto_play_completes_midturn_player_moving() -> void:
	var game: BackgammonGame = GAME_SCENE.instantiate() as BackgammonGame
	game.set_animations_enabled(false)
	game.set_rng_seed(555)
	game.setup_session(GameSessionConfig.create("backgammon", CoreTypes.GameMode.LOCAL_TWO_PLAYERS))
	scene_tree.root.add_child(game)
	await scene_tree.process_frame

	game.trigger_roll(PackedInt32Array([3, 1]))
	game.handle_point_tap(7)
	game.handle_point_tap(4)
	assert_eq(game.get_turn_phase(), BackgammonGame.TurnPhase.PLAYER_MOVING)

	game.set_auto_play(true)
	assert_eq(game.get_turn_phase(), BackgammonGame.TurnPhase.GAME_OVER)
	assert_true(game.get_state().is_valid())
	assert_true(BackgammonRules.is_game_over(game.get_state()))

	scene_tree.root.remove_child(game)
	game.free()
	await scene_tree.process_frame


func test_board_keeps_fixed_aspect_ratio_and_smooth_anim_constants() -> void:
	var host: Control = Control.new()
	host.size = Vector2(1080.0, 2400.0)
	var game: BackgammonGame = GAME_SCENE.instantiate() as BackgammonGame
	game.set_animations_enabled(false)
	game.setup_session(
		GameSessionConfig.create(
			"backgammon", CoreTypes.GameMode.VS_AI, CoreTypes.Difficulty.MEDIUM
		)
	)
	host.add_child(game)
	scene_tree.root.add_child(host)
	await scene_tree.process_frame
	await scene_tree.process_frame

	var aspect: AspectRatioContainer = (
		game.find_child("BoardAspectContainer", true, false) as AspectRatioContainer
	)
	var board: BackgammonBoard = game.find_child("BackgammonBoard", true, false) as BackgammonBoard
	assert_not_null(aspect)
	assert_not_null(board)
	assert_true(board.get_parent() == aspect)
	assert_true(is_equal_approx(aspect.ratio, 1.08))
	assert_eq(aspect.stretch_mode, AspectRatioContainer.STRETCH_FIT)
	assert_true(board.size.x > 500.0 and board.size.y > 400.0)

	var actual_ratio: float = board.size.x / board.size.y
	assert_true(
		absf(actual_ratio - 1.08) < 0.03,
		"Tabuleiro deve manter proporção fixa (~1.08), obtido: %.3f" % actual_ratio,
	)

	assert_true(BackgammonGame.HUMAN_MOVE_ANIM_DURATION >= 0.35)
	assert_true(BackgammonGame.AI_MOVE_ANIM_DURATION >= 0.40)
	assert_true(BackgammonGame.AUTO_MOVE_ANIM_DURATION >= 0.15)

	scene_tree.root.remove_child(host)
	host.free()
	await scene_tree.process_frame


func test_backgammon_ui_help_legend_and_collapsible_header() -> void:
	var game: BackgammonGame = GAME_SCENE.instantiate() as BackgammonGame
	game.set_animations_enabled(false)
	game.setup_session(
		GameSessionConfig.create("backgammon", CoreTypes.GameMode.VS_AI, CoreTypes.Difficulty.EASY)
	)
	scene_tree.root.add_child(game)
	await scene_tree.process_frame

	var help: HelpModal = game.find_child("HelpModal", true, false) as HelpModal
	var hud: BaseGameHUD = game.find_child("BaseGameHUD", true, false) as BaseGameHUD
	assert_not_null(help)
	assert_eq(help.get_icon_legend_count(), 7)

	game.open_help()
	assert_true(help.is_open())
	assert_true(game.handle_back_request())
	assert_false(help.is_open())

	var tour: GuidedTourOverlay = (
		game.find_child("GuidedTourOverlay", true, false) as GuidedTourOverlay
	)
	assert_not_null(tour)
	assert_true(game.start_guided_tour())
	assert_true(tour.is_active())
	assert_true(game.handle_back_request())
	assert_false(tour.is_active())

	hud.set_header_collapsed(true)
	assert_true(hud.is_header_collapsed())
	hud.set_header_collapsed(false)
	assert_false(hud.is_header_collapsed())

	scene_tree.root.remove_child(game)
	game.free()
	await scene_tree.process_frame

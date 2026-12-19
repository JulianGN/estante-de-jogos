extends TestCase

const GAME_SCENE: PackedScene = preload("res://games/peg_solitaire/ui/PegSolitaireGame.tscn")
const Types = preload("res://games/peg_solitaire/logic/PegSolitaireTypes.gd")
const BoardDef = preload("res://games/peg_solitaire/logic/PegSolitaireBoardDef.gd")
const SessionScript = preload("res://games/peg_solitaire/logic/PegSolitaireSession.gd")
const TEST_RESUME_SAVE_PATH: String = "user://test_peg_solitaire_resume_save.json"


func test_peg_solitaire_ui_tap_undo_and_win_results() -> void:
	var game: GameModule = GAME_SCENE.instantiate() as GameModule
	assert_not_null(game)
	game.call("set_animations_enabled", false)
	game.call("set_skip_saved_prompt_for_test", true)
	var config: GameSessionConfig = GameSessionConfig.create(
		"peg_solitaire", CoreTypes.GameMode.SOLO, CoreTypes.Difficulty.MEDIUM
	)
	game.setup_session(config)
	scene_tree.root.add_child(game)
	await scene_tree.process_frame

	var board_view: Control = game.find_child("PegSolitaireBoard", true, false) as Control
	assert_not_null(board_view)
	assert_eq(str(game.call("get_pegs_text")), "32")
	assert_eq(str(game.call("get_moves_text")), "0")

	var results: Array[GameResult] = []
	var conn_err: Error = game.game_finished.connect(
		func(res: GameResult) -> void: results.append(res)
	)
	assert_eq(conn_err, OK)

	# Tap no pino (3,1)=22 seleciona e destaca (3,3)=24
	game.call("handle_cell_tap", 22)
	assert_eq(int(board_view.call("get_selected_cell")), 22)
	var targets: Array = board_view.call("get_valid_targets") as Array
	assert_true(targets.has(24))

	# Tap no destino executa salto
	game.call("handle_cell_tap", 24)
	assert_eq(str(game.call("get_pegs_text")), "31")
	assert_eq(str(game.call("get_moves_text")), "1")

	# Desfazer restaura 32 pinos e 0 jogadas
	game.call("press_undo")
	assert_eq(str(game.call("get_pegs_text")), "32")
	assert_eq(str(game.call("get_moves_text")), "0")

	# Vitória Perfeita no alvo central (3,3)=24
	var def: BoardDef = BoardDef.for_difficulty(CoreTypes.Difficulty.MEDIUM)
	var perfect_board: PackedInt32Array = _empty_valid_board(def)
	perfect_board[def.index_of(3, 1)] = Types.CellState.PEG
	perfect_board[def.index_of(3, 2)] = Types.CellState.PEG
	var perfect_session: SessionScript = SessionScript.create_from_board(
		CoreTypes.Difficulty.MEDIUM, perfect_board
	)
	perfect_session.elapsed_seconds = 55
	game.call("load_session_for_testing", perfect_session)
	await scene_tree.process_frame

	assert_true(bool(game.call("perform_move", def.index_of(3, 1), def.index_of(3, 3))))
	assert_eq(results.size(), 1)
	assert_eq(results[0].game_id, "peg_solitaire")
	assert_eq(results[0].outcome, CoreTypes.MatchOutcome.WIN)
	assert_eq(results[0].score_label, "Vitória Perfeita")
	assert_true(results[0].timed)

	# Vitória normal fora do alvo
	var normal_board: PackedInt32Array = _empty_valid_board(def)
	normal_board[def.index_of(3, 2)] = Types.CellState.PEG
	normal_board[def.index_of(3, 3)] = Types.CellState.PEG
	var normal_session: SessionScript = SessionScript.create_from_board(
		CoreTypes.Difficulty.MEDIUM, normal_board
	)
	normal_session.elapsed_seconds = 30
	game.call("load_session_for_testing", normal_session)
	await scene_tree.process_frame

	assert_true(bool(game.call("perform_move", def.index_of(3, 2), def.index_of(3, 4))))
	assert_eq(results.size(), 2)
	assert_eq(results[1].outcome, CoreTypes.MatchOutcome.WIN)
	assert_eq(results[1].score_label, "Resta Um")
	assert_true(results[1].timed)

	scene_tree.root.remove_child(game)
	game.free()
	await scene_tree.process_frame


func test_peg_solitaire_ui_loss_and_resume_cycle() -> void:
	_cleanup_resume_test_file()
	var save_manager: SaveManagerService = SaveManagerService.new()
	save_manager.save_file_path = TEST_RESUME_SAVE_PATH
	save_manager.load_data()

	var config: GameSessionConfig = GameSessionConfig.create(
		"peg_solitaire", CoreTypes.GameMode.SOLO, CoreTypes.Difficulty.EASY
	)

	# Primeira abertura não pode exibir retomada
	var first_game: GameModule = GAME_SCENE.instantiate() as GameModule
	first_game.call("set_animations_enabled", false)
	first_game.call("set_save_manager", save_manager)
	scene_tree.root.add_child(first_game)
	first_game.setup_session(config)
	await scene_tree.process_frame

	assert_false(bool(first_game.call("is_resume_overlay_open")))
	var empty_matches: Dictionary = (
		save_manager.get_game_custom_data("peg_solitaire").get("active_matches", {}) as Dictionary
	)
	assert_true(empty_matches.is_empty())

	# Faz 1 jogada no Triangular (10 -> 0) e confirma save automático
	assert_true(bool(first_game.call("perform_move", 10, 0)))
	var saved_matches: Dictionary = (
		save_manager.get_game_custom_data("peg_solitaire").get("active_matches", {}) as Dictionary
	)
	assert_true(saved_matches.has("easy"))

	scene_tree.root.remove_child(first_game)
	first_game.free()
	await scene_tree.process_frame

	# Reabre e valida overlay de retomada
	var second_game: GameModule = GAME_SCENE.instantiate() as GameModule
	second_game.call("set_animations_enabled", false)
	second_game.call("set_save_manager", save_manager)
	scene_tree.root.add_child(second_game)
	second_game.setup_session(config)
	await scene_tree.process_frame
	assert_true(bool(second_game.call("is_resume_overlay_open")))

	# LaunchIntent.RESUME pula o ResumeOverlay e restaura jogadas
	var direct_resume: GameModule = GAME_SCENE.instantiate() as GameModule
	direct_resume.call("set_animations_enabled", false)
	direct_resume.call("set_save_manager", save_manager)
	scene_tree.root.add_child(direct_resume)
	direct_resume.setup_session(
		(
			GameSessionConfig
			. create("peg_solitaire", CoreTypes.GameMode.SOLO, CoreTypes.Difficulty.EASY)
			. with_launch_intent(CoreTypes.LaunchIntent.RESUME)
		)
	)
	await scene_tree.process_frame
	assert_false(bool(direct_resume.call("is_resume_overlay_open")))
	assert_eq(int((direct_resume.call("get_session") as SessionScript).moves_count), 1)
	scene_tree.root.remove_child(direct_resume)
	direct_resume.free()
	await scene_tree.process_frame

	# LaunchIntent.NEW_GAME limpa o save e inicia novo sem ResumeOverlay
	var direct_new: GameModule = GAME_SCENE.instantiate() as GameModule
	direct_new.call("set_animations_enabled", false)
	direct_new.call("set_save_manager", save_manager)
	scene_tree.root.add_child(direct_new)
	direct_new.setup_session(
		(
			GameSessionConfig
			. create("peg_solitaire", CoreTypes.GameMode.SOLO, CoreTypes.Difficulty.EASY)
			. with_launch_intent(CoreTypes.LaunchIntent.NEW_GAME)
		)
	)
	await scene_tree.process_frame
	assert_false(bool(direct_new.call("is_resume_overlay_open")))
	assert_eq(int((direct_new.call("get_session") as SessionScript).moves_count), 0)
	scene_tree.root.remove_child(direct_new)
	direct_new.free()
	await scene_tree.process_frame

	# Testa derrota com 2 pinos isolados após 1 salto
	var results: Array[GameResult] = []
	var conn_err: Error = second_game.game_finished.connect(
		func(res: GameResult) -> void: results.append(res)
	)
	assert_eq(conn_err, OK)

	var def: BoardDef = BoardDef.for_difficulty(CoreTypes.Difficulty.EASY)
	var loss_board: PackedInt32Array = _empty_valid_board(def)
	loss_board[def.index_of(2, 0)] = Types.CellState.PEG
	loss_board[def.index_of(1, 0)] = Types.CellState.PEG
	loss_board[def.index_of(4, 4)] = Types.CellState.PEG
	var loss_session: SessionScript = SessionScript.create_from_board(
		CoreTypes.Difficulty.EASY, loss_board
	)
	second_game.call("load_session_for_testing", loss_session)
	await scene_tree.process_frame

	assert_true(bool(second_game.call("perform_move", def.index_of(2, 0), def.index_of(0, 0))))
	assert_true(loss_session.is_lost())
	assert_eq(results.size(), 1)
	assert_eq(results[0].outcome, CoreTypes.MatchOutcome.LOSS)
	assert_false(results[0].timed)
	assert_eq(str(second_game.call("get_best_pegs_text")), "2 pinos")

	scene_tree.root.remove_child(second_game)
	second_game.free()
	save_manager.free()
	await scene_tree.process_frame
	_cleanup_resume_test_file()


func test_peg_solitaire_ui_help_legend_confirm_restart_and_collapse() -> void:
	var game: GameModule = GAME_SCENE.instantiate() as GameModule
	game.call("set_animations_enabled", false)
	game.call("set_skip_saved_prompt_for_test", true)
	scene_tree.root.add_child(game)
	game.setup_session(
		GameSessionConfig.create(
			"peg_solitaire", CoreTypes.GameMode.SOLO, CoreTypes.Difficulty.EASY
		)
	)
	await scene_tree.process_frame

	var help: HelpModal = game.find_child("HelpModal", true, false) as HelpModal
	var confirm: ConfirmModal = game.find_child("ConfirmModal", true, false) as ConfirmModal
	var hud: BaseGameHUD = game.find_child("BaseGameHUD", true, false) as BaseGameHUD
	var stats_row: Control = game.find_child("StatsRow", true, false) as Control
	assert_not_null(help)
	assert_not_null(confirm)
	assert_eq(help.get_icon_legend_count(), 5)

	game.call("open_help")
	assert_true(help.is_open())
	assert_true(game.handle_back_request())
	assert_false(help.is_open())

	game.call("open_restart_confirmation")
	assert_true(confirm.is_open())
	assert_true(game.handle_back_request())
	assert_false(confirm.is_open())

	hud.set_header_collapsed(true)
	assert_false(stats_row.visible)
	hud.set_header_collapsed(false)
	assert_true(stats_row.visible)

	scene_tree.root.remove_child(game)
	game.free()
	await scene_tree.process_frame


func _empty_valid_board(def: BoardDef) -> PackedInt32Array:
	var board: PackedInt32Array = def.create_initial_board()
	for i in range(board.size()):
		if def.is_valid_cell(i):
			board[i] = Types.CellState.EMPTY
	return board


func _cleanup_resume_test_file() -> void:
	if FileAccess.file_exists(TEST_RESUME_SAVE_PATH):
		var err: Error = DirAccess.remove_absolute(
			ProjectSettings.globalize_path(TEST_RESUME_SAVE_PATH)
		)
		assert_eq(err, OK)

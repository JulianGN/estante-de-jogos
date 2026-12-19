extends TestCase

const GAME_2048_SCENE: PackedScene = preload("res://games/2048/ui/Game2048.tscn")
const Types = preload("res://games/2048/logic/Game2048Types.gd")
const SessionScript = preload("res://games/2048/logic/Game2048Session.gd")
const TEST_RESUME_SAVE_PATH: String = "user://test_2048_resume_save.json"


func test_2048_ui_win_endless_undo_and_swipe() -> void:
	var game: GameModule = GAME_2048_SCENE.instantiate() as GameModule
	assert_not_null(game)
	game.call("set_animations_enabled", false)
	game.call("set_skip_saved_prompt_for_test", true)
	var config: GameSessionConfig = GameSessionConfig.create(
		"2048", CoreTypes.GameMode.SOLO, CoreTypes.Difficulty.MEDIUM
	)
	game.setup_session(config)
	scene_tree.root.add_child(game)
	await scene_tree.process_frame

	var board_view: Control = game.find_child("Board2048", true, false) as Control
	assert_not_null(board_view)
	var first_rect: Rect2 = board_view.call("get_cell_rect", 0) as Rect2
	assert_true(first_rect.size.x > 0.0)

	var results: Array[GameResult] = []
	var conn_err: Error = game.game_finished.connect(
		func(res: GameResult) -> void: results.append(res)
	)
	assert_eq(conn_err, OK)

	# Testa swipe simulado + desfazer
	var undo_board: PackedInt32Array = PackedInt32Array(
		[
			0,
			4,
			0,
			4,
			0,
			0,
			0,
			0,
			0,
			0,
			0,
			0,
			0,
			0,
			0,
			0,
		]
	)
	var undo_session: SessionScript = SessionScript.create_from_board(
		CoreTypes.Difficulty.MEDIUM, undo_board, 10
	)
	game.call("load_session_for_testing", undo_session)
	await scene_tree.process_frame

	var press_evt: InputEventMouseButton = InputEventMouseButton.new()
	press_evt.button_index = MOUSE_BUTTON_LEFT
	press_evt.pressed = true
	press_evt.position = Vector2(300, 300)
	board_view.call("_gui_input", press_evt)

	var motion_evt: InputEventMouseMotion = InputEventMouseMotion.new()
	motion_evt.position = Vector2(180, 305)
	board_view.call("_gui_input", motion_evt)

	assert_eq(undo_session.score, 8)
	assert_eq(str(game.call("get_score_text")), "8")
	game.call("press_undo")
	assert_eq(undo_session.score, 0)

	# Testa vitória ao formar 2048 -> Modo Infinito -> travamento sem duplicar game_finished
	var near_win_board: PackedInt32Array = PackedInt32Array(
		[
			1024,
			1024,
			0,
			0,
			0,
			0,
			0,
			0,
			0,
			0,
			0,
			0,
			0,
			0,
			0,
			0,
		]
	)
	var win_session: SessionScript = SessionScript.create_from_board(
		CoreTypes.Difficulty.MEDIUM, near_win_board, 77
	)
	win_session.elapsed_seconds = 45
	game.call("load_session_for_testing", win_session)
	await scene_tree.process_frame

	assert_true(bool(game.call("perform_move", Types.Direction.LEFT)))
	assert_true(bool(game.call("is_victory_overlay_open")))
	assert_eq(results.size(), 1)
	assert_eq(results[0].game_id, "2048")
	assert_eq(results[0].outcome, CoreTypes.MatchOutcome.WIN)
	assert_eq(results[0].score_label, "Bloco 2048")
	assert_true(results[0].timed)

	game.call("continue_endless_mode")
	assert_false(bool(game.call("is_victory_overlay_open")))
	assert_true(win_session.endless_mode)

	# Força travamento no modo infinito e confirma que não emite derrota nem nova vitória
	var locked_endless: PackedInt32Array = PackedInt32Array(
		[
			2048,
			4,
			8,
			16,
			16,
			8,
			4,
			2,
			32,
			4,
			8,
			16,
			16,
			64,
			32,
			0,
		]
	)
	win_session.board = locked_endless
	assert_true(bool(game.call("perform_move", Types.Direction.RIGHT)))
	assert_true(win_session.is_game_over())
	assert_eq(results.size(), 1, "Modo Infinito não deve emitir segundo resultado ao travar.")

	scene_tree.root.remove_child(game)
	game.free()
	await scene_tree.process_frame


func test_2048_ui_loss_emits_loss_result() -> void:
	var game: GameModule = GAME_2048_SCENE.instantiate() as GameModule
	assert_not_null(game)
	game.call("set_animations_enabled", false)
	game.call("set_skip_saved_prompt_for_test", true)
	var config: GameSessionConfig = GameSessionConfig.create(
		"2048", CoreTypes.GameMode.SOLO, CoreTypes.Difficulty.HARD
	)
	game.setup_session(config)
	scene_tree.root.add_child(game)
	await scene_tree.process_frame

	var results: Array[GameResult] = []
	var conn_err: Error = game.game_finished.connect(
		func(res: GameResult) -> void: results.append(res)
	)
	assert_eq(conn_err, OK)

	# Trava após mover à direita independentemente de spawnar 2 ou 4 na posição 12
	var near_loss: PackedInt32Array = PackedInt32Array(
		[
			2,
			4,
			8,
			16,
			16,
			8,
			4,
			2,
			32,
			4,
			8,
			16,
			16,
			64,
			32,
			0,
		]
	)
	var session: SessionScript = SessionScript.create_from_board(
		CoreTypes.Difficulty.HARD, near_loss, 5
	)
	game.call("load_session_for_testing", session)
	await scene_tree.process_frame

	assert_true(bool(game.call("perform_move", Types.Direction.RIGHT)))
	assert_true(session.is_game_over())
	assert_eq(results.size(), 1)
	assert_eq(results[0].outcome, CoreTypes.MatchOutcome.LOSS)
	assert_false(results[0].timed)

	scene_tree.root.remove_child(game)
	game.free()
	await scene_tree.process_frame


func test_2048_first_launch_and_resume_requires_progress() -> void:
	_cleanup_resume_test_file()
	var save_manager: SaveManagerService = SaveManagerService.new()
	save_manager.save_file_path = TEST_RESUME_SAVE_PATH
	save_manager.load_data()

	var config: GameSessionConfig = GameSessionConfig.create(
		"2048", CoreTypes.GameMode.SOLO, CoreTypes.Difficulty.MEDIUM
	)

	# 1. Primeira abertura seguindo a ordem do SceneRouter (add_child -> setup_session)
	var first_game: GameModule = GAME_2048_SCENE.instantiate() as GameModule
	first_game.call("set_animations_enabled", false)
	first_game.call("set_save_manager", save_manager)
	scene_tree.root.add_child(first_game)
	first_game.setup_session(config)
	await scene_tree.process_frame

	assert_false(
		bool(first_game.call("is_resume_overlay_open")),
		"Primeira abertura não pode exibir overlay de partida em andamento.",
	)
	var custom_empty: Dictionary = save_manager.get_game_custom_data("2048")
	var matches_empty: Dictionary = custom_empty.get("active_matches", {}) as Dictionary
	assert_true(matches_empty.is_empty(), "Partida sem jogadas não deve ser salva.")

	# 2. Faz 1 movimento válido e confirma gravação do progresso
	var moved: bool = false
	for dir: int in [
		Types.Direction.LEFT,
		Types.Direction.RIGHT,
		Types.Direction.UP,
		Types.Direction.DOWN,
	]:
		if bool(first_game.call("perform_move", dir)):
			moved = true
			break
	assert_true(moved)

	var matches_saved: Dictionary = (
		save_manager.get_game_custom_data("2048").get("active_matches", {}) as Dictionary
	)
	assert_true(matches_saved.has("medium"))

	scene_tree.root.remove_child(first_game)
	first_game.free()
	await scene_tree.process_frame

	# 3. Reabre com progresso real -> deve oferecer retomada
	var second_game: GameModule = GAME_2048_SCENE.instantiate() as GameModule
	second_game.call("set_animations_enabled", false)
	second_game.call("set_save_manager", save_manager)
	scene_tree.root.add_child(second_game)
	second_game.setup_session(config)
	await scene_tree.process_frame
	assert_true(bool(second_game.call("is_resume_overlay_open")))

	scene_tree.root.remove_child(second_game)
	second_game.free()
	await scene_tree.process_frame

	# 3b. LaunchIntent.RESUME retoma direto sem abrir ResumeOverlay
	var direct_resume: GameModule = GAME_2048_SCENE.instantiate() as GameModule
	direct_resume.call("set_animations_enabled", false)
	direct_resume.call("set_save_manager", save_manager)
	scene_tree.root.add_child(direct_resume)
	direct_resume.setup_session(
		(
			GameSessionConfig
			. create("2048", CoreTypes.GameMode.SOLO, CoreTypes.Difficulty.MEDIUM)
			. with_launch_intent(CoreTypes.LaunchIntent.RESUME)
		)
	)
	await scene_tree.process_frame
	assert_false(bool(direct_resume.call("is_resume_overlay_open")))
	assert_true((direct_resume.call("get_session") as SessionScript).has_progress())

	scene_tree.root.remove_child(direct_resume)
	direct_resume.free()
	await scene_tree.process_frame

	# 3c. LaunchIntent.NEW_GAME descarta o save e inicia limpo sem ResumeOverlay
	var direct_new: GameModule = GAME_2048_SCENE.instantiate() as GameModule
	direct_new.call("set_animations_enabled", false)
	direct_new.call("set_save_manager", save_manager)
	scene_tree.root.add_child(direct_new)
	direct_new.setup_session(
		(
			GameSessionConfig
			. create("2048", CoreTypes.GameMode.SOLO, CoreTypes.Difficulty.MEDIUM)
			. with_launch_intent(CoreTypes.LaunchIntent.NEW_GAME)
		)
	)
	await scene_tree.process_frame
	assert_false(bool(direct_new.call("is_resume_overlay_open")))
	assert_false((direct_new.call("get_session") as SessionScript).has_progress())
	var after_new_matches: Dictionary = (
		save_manager.get_game_custom_data("2048").get("active_matches", {}) as Dictionary
	)
	assert_false(after_new_matches.has("medium"))

	scene_tree.root.remove_child(direct_new)
	direct_new.free()
	await scene_tree.process_frame

	# 4. Save legado com 0 jogadas deve ser descartado sem abrir ResumeOverlay
	var zero_session: SessionScript = SessionScript.create(CoreTypes.Difficulty.MEDIUM, 88)
	var stale_data: Dictionary = {"active_matches": {"medium": zero_session.to_dict()}}
	assert_eq(save_manager.set_game_custom_data("2048", stale_data), OK)

	var third_game: GameModule = GAME_2048_SCENE.instantiate() as GameModule
	third_game.call("set_animations_enabled", false)
	third_game.call("set_save_manager", save_manager)
	scene_tree.root.add_child(third_game)
	third_game.setup_session(config)
	await scene_tree.process_frame
	assert_false(
		bool(third_game.call("is_resume_overlay_open")),
		"Save legado com 0 jogadas deve ser ignorado e limpo.",
	)
	var cleaned_matches: Dictionary = (
		save_manager.get_game_custom_data("2048").get("active_matches", {}) as Dictionary
	)
	assert_false(cleaned_matches.has("medium"))

	scene_tree.root.remove_child(third_game)
	third_game.free()
	save_manager.free()
	await scene_tree.process_frame
	_cleanup_resume_test_file()


func test_2048_ui_help_legend_confirm_restart_and_collapse() -> void:
	var game: GameModule = GAME_2048_SCENE.instantiate() as GameModule
	game.call("set_animations_enabled", false)
	game.call("set_skip_saved_prompt_for_test", true)
	scene_tree.root.add_child(game)
	game.setup_session(
		GameSessionConfig.create("2048", CoreTypes.GameMode.SOLO, CoreTypes.Difficulty.EASY)
	)
	await scene_tree.process_frame

	var help: HelpModal = game.find_child("HelpModal", true, false) as HelpModal
	var confirm: ConfirmModal = game.find_child("ConfirmModal", true, false) as ConfirmModal
	var hud: BaseGameHUD = game.find_child("BaseGameHUD", true, false) as BaseGameHUD
	var score_row: Control = game.find_child("ScoreRow", true, false) as Control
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
	assert_false(score_row.visible)
	hud.set_header_collapsed(false)
	assert_true(score_row.visible)

	scene_tree.root.remove_child(game)
	game.free()
	await scene_tree.process_frame


func _cleanup_resume_test_file() -> void:
	if FileAccess.file_exists(TEST_RESUME_SAVE_PATH):
		var err: Error = DirAccess.remove_absolute(
			ProjectSettings.globalize_path(TEST_RESUME_SAVE_PATH)
		)
		assert_eq(err, OK)

extends TestCase

const GAME_SCENE: PackedScene = preload("res://games/minesweeper/ui/MinesweeperGame.tscn")
const Types = preload("res://games/minesweeper/logic/MinesweeperTypes.gd")
const SessionScript = preload("res://games/minesweeper/logic/MinesweeperSession.gd")
const TEST_RESUME_SAVE_PATH: String = "user://test_minesweeper_resume_save.json"


func test_minesweeper_ui_tools_hint_win_and_loss() -> void:
	var game: GameModule = GAME_SCENE.instantiate() as GameModule
	assert_not_null(game)
	game.call("set_animations_enabled", false)
	game.call("set_skip_saved_prompt_for_test", true)
	var config: GameSessionConfig = GameSessionConfig.create(
		"minesweeper", CoreTypes.GameMode.SOLO, CoreTypes.Difficulty.EASY
	)
	game.setup_session(config)
	scene_tree.root.add_child(game)
	await scene_tree.process_frame

	var results: Array[GameResult] = []
	var conn_err: Error = game.game_finished.connect(
		func(res: GameResult) -> void: results.append(res)
	)
	assert_eq(conn_err, OK)

	# Vitória sem dicas com 1 mina em (0,0) e clique seguro no canto oposto
	var mines_win: PackedByteArray = _alloc_bytes(80)
	mines_win[0] = 1
	var win_sess: SessionScript = SessionScript.create_from_mines(
		CoreTypes.Difficulty.EASY, mines_win, 10
	)
	win_sess.elapsed_seconds = 14
	game.call("load_session_for_testing", win_sess)
	await scene_tree.process_frame

	game.call("handle_cell_tap", 79)
	assert_eq(results.size(), 1)
	assert_eq(results[0].game_id, "minesweeper")
	assert_eq(results[0].outcome, CoreTypes.MatchOutcome.WIN)
	assert_eq(results[0].score_label, "Sem Dicas")
	assert_true(results[0].timed)

	# Derrota ao clicar na mina
	var mines_loss: PackedByteArray = _alloc_bytes(80)
	mines_loss[0] = 1
	mines_loss[79] = 1
	var loss_sess: SessionScript = SessionScript.create_from_mines(
		CoreTypes.Difficulty.EASY, mines_loss, 20
	)
	game.call("load_session_for_testing", loss_sess)
	await scene_tree.process_frame

	# Alterna ferramenta para Bandeira e marca (0,0)
	game.call("set_tool_mode", Types.ToolMode.FLAG)
	game.call("handle_cell_tap", 0)
	assert_eq(str(game.call("get_mines_text")), "1")

	# Volta para Abrir e detona (79)
	game.call("set_tool_mode", Types.ToolMode.REVEAL)
	game.call("handle_cell_tap", 79)
	assert_eq(results.size(), 2)
	assert_eq(results[1].outcome, CoreTypes.MatchOutcome.LOSS)
	assert_false(results[1].timed)

	scene_tree.root.remove_child(game)
	game.free()
	await scene_tree.process_frame


func test_minesweeper_ui_restart_and_resume_cycle() -> void:
	_cleanup_resume_test_file()
	var save_manager: SaveManagerService = SaveManagerService.new()
	save_manager.save_file_path = TEST_RESUME_SAVE_PATH
	save_manager.load_data()

	var config: GameSessionConfig = GameSessionConfig.create(
		"minesweeper", CoreTypes.GameMode.SOLO, CoreTypes.Difficulty.MEDIUM
	)

	var first_game: GameModule = GAME_SCENE.instantiate() as GameModule
	first_game.call("set_animations_enabled", false)
	first_game.call("set_save_manager", save_manager)
	scene_tree.root.add_child(first_game)
	first_game.setup_session(config)
	await scene_tree.process_frame

	assert_false(bool(first_game.call("is_resume_overlay_open")))
	first_game.call("handle_cell_tap", 64)
	var saved_matches: Dictionary = (
		save_manager.get_game_custom_data("minesweeper").get("active_matches", {}) as Dictionary
	)
	assert_true(saved_matches.has("medium"))

	# Reiniciar limpa o save e gera nova sessão limpa
	first_game.call("press_restart")
	var cleared_matches: Dictionary = (
		save_manager.get_game_custom_data("minesweeper").get("active_matches", {}) as Dictionary
	)
	assert_false(cleared_matches.has("medium"))
	assert_false((first_game.call("get_session") as SessionScript).has_progress())

	# Reabre após jogada + long press para testar retomada
	first_game.call("handle_cell_tap", 64)
	first_game.call("handle_cell_long_press", 0)
	scene_tree.root.remove_child(first_game)
	first_game.free()
	await scene_tree.process_frame

	var second_game: GameModule = GAME_SCENE.instantiate() as GameModule
	second_game.call("set_animations_enabled", false)
	second_game.call("set_save_manager", save_manager)
	scene_tree.root.add_child(second_game)
	second_game.setup_session(config)
	await scene_tree.process_frame
	assert_true(bool(second_game.call("is_resume_overlay_open")))

	scene_tree.root.remove_child(second_game)
	second_game.free()
	await scene_tree.process_frame

	# LaunchIntent.RESUME retoma direto sem ResumeOverlay
	var direct_resume: GameModule = GAME_SCENE.instantiate() as GameModule
	direct_resume.call("set_animations_enabled", false)
	direct_resume.call("set_save_manager", save_manager)
	scene_tree.root.add_child(direct_resume)
	direct_resume.setup_session(
		(
			GameSessionConfig
			. create("minesweeper", CoreTypes.GameMode.SOLO, CoreTypes.Difficulty.MEDIUM)
			. with_launch_intent(CoreTypes.LaunchIntent.RESUME)
		)
	)
	await scene_tree.process_frame
	assert_false(bool(direct_resume.call("is_resume_overlay_open")))
	assert_true((direct_resume.call("get_session") as SessionScript).has_progress())
	scene_tree.root.remove_child(direct_resume)
	direct_resume.free()
	await scene_tree.process_frame

	# LaunchIntent.NEW_GAME descarta save e inicia limpo sem ResumeOverlay
	var direct_new: GameModule = GAME_SCENE.instantiate() as GameModule
	direct_new.call("set_animations_enabled", false)
	direct_new.call("set_save_manager", save_manager)
	scene_tree.root.add_child(direct_new)
	direct_new.setup_session(
		(
			GameSessionConfig
			. create("minesweeper", CoreTypes.GameMode.SOLO, CoreTypes.Difficulty.MEDIUM)
			. with_launch_intent(CoreTypes.LaunchIntent.NEW_GAME)
		)
	)
	await scene_tree.process_frame
	assert_false(bool(direct_new.call("is_resume_overlay_open")))
	assert_false((direct_new.call("get_session") as SessionScript).has_progress())
	scene_tree.root.remove_child(direct_new)
	direct_new.free()
	save_manager.free()
	await scene_tree.process_frame
	_cleanup_resume_test_file()


func _alloc_bytes(total: int) -> PackedByteArray:
	var arr: PackedByteArray = PackedByteArray()
	var err: Error = arr.resize(total)
	assert_eq(err, OK)
	arr.fill(0)
	return arr


func _cleanup_resume_test_file() -> void:
	if FileAccess.file_exists(TEST_RESUME_SAVE_PATH):
		var err: Error = DirAccess.remove_absolute(
			ProjectSettings.globalize_path(TEST_RESUME_SAVE_PATH)
		)
		assert_eq(err, OK)

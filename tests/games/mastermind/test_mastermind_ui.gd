extends TestCase

const GAME_SCENE: PackedScene = preload("res://games/mastermind/ui/MastermindGame.tscn")
const SessionScript = preload("res://games/mastermind/logic/MastermindSession.gd")
const TEST_RESUME_SAVE_PATH: String = "user://test_mastermind_resume_save.json"


func test_mastermind_ui_gameplay_win_and_loss_results() -> void:
	var game: GameModule = GAME_SCENE.instantiate() as GameModule
	assert_not_null(game)
	game.call("set_animations_enabled", false)
	game.call("set_skip_saved_prompt_for_test", true)
	var config: GameSessionConfig = GameSessionConfig.create(
		"mastermind", CoreTypes.GameMode.SOLO, CoreTypes.Difficulty.MEDIUM
	)
	game.setup_session(config)
	scene_tree.root.add_child(game)
	await scene_tree.process_frame

	var results: Array[GameResult] = []
	var conn_err: Error = game.game_finished.connect(
		func(res: GameResult) -> void: results.append(res)
	)
	assert_eq(conn_err, OK)

	# Vitória em 1 tentativa -> Mente Brilhante
	var win_session: SessionScript = SessionScript.create_with_secret(
		CoreTypes.Difficulty.MEDIUM, PackedInt32Array([0, 2, 4, 1]), 11
	)
	win_session.elapsed_seconds = 28
	game.call("load_session_for_testing", win_session)
	await scene_tree.process_frame

	game.call("press_symbol", 0)
	game.call("press_symbol", 2)
	game.call("press_symbol", 5)
	game.call("press_backspace")
	game.call("press_symbol", 4)
	game.call("press_symbol", 1)
	assert_true(bool(game.call("press_submit")))

	assert_eq(results.size(), 1)
	assert_eq(results[0].game_id, "mastermind")
	assert_eq(results[0].outcome, CoreTypes.MatchOutcome.WIN)
	assert_eq(results[0].score_label, "Mente Brilhante")
	assert_true(results[0].timed)
	assert_eq(str(game.call("get_best_text")), "1 tent.")

	# Derrota na 10ª tentativa no modo Difícil/Médio
	var near_loss: SessionScript = SessionScript.create_with_secret(
		CoreTypes.Difficulty.MEDIUM, PackedInt32Array([0, 1, 2, 3]), 22
	)
	for _i in range(9):
		for slot in range(4):
			near_loss.select_slot(slot)
			near_loss.place_symbol(5)
		near_loss.submit_guess()

	game.call("load_session_for_testing", near_loss)
	await scene_tree.process_frame
	for _slot in range(4):
		game.call("press_symbol", 4)
	assert_true(bool(game.call("press_submit")))

	assert_eq(results.size(), 2)
	assert_eq(results[1].outcome, CoreTypes.MatchOutcome.LOSS)
	assert_false(results[1].timed)

	scene_tree.root.remove_child(game)
	game.free()
	await scene_tree.process_frame


func test_mastermind_ui_first_launch_and_resume_cycle() -> void:
	_cleanup_resume_test_file()
	var save_manager: SaveManagerService = SaveManagerService.new()
	save_manager.save_file_path = TEST_RESUME_SAVE_PATH
	save_manager.load_data()

	var config: GameSessionConfig = GameSessionConfig.create(
		"mastermind", CoreTypes.GameMode.SOLO, CoreTypes.Difficulty.HARD
	)

	var first_game: GameModule = GAME_SCENE.instantiate() as GameModule
	first_game.call("set_animations_enabled", false)
	first_game.call("set_save_manager", save_manager)
	scene_tree.root.add_child(first_game)
	first_game.setup_session(config)
	await scene_tree.process_frame

	assert_false(bool(first_game.call("is_resume_overlay_open")))
	var empty_matches: Dictionary = (
		save_manager.get_game_custom_data("mastermind").get("active_matches", {}) as Dictionary
	)
	assert_true(empty_matches.is_empty())

	# Usa dica no modo Difícil (5 pinos, 8 símbolos) e confirma autosave
	assert_true(bool(first_game.call("press_hint")))
	var saved_matches: Dictionary = (
		save_manager.get_game_custom_data("mastermind").get("active_matches", {}) as Dictionary
	)
	assert_true(saved_matches.has("hard"))

	# Reiniciar pede confirmação: cancelar preserva save e tentativa
	first_game.call("press_restart")
	var confirm_modal: ConfirmModal = (
		first_game.find_child("ConfirmModal", true, false) as ConfirmModal
	)
	assert_not_null(confirm_modal)
	assert_true(confirm_modal.is_open())
	assert_true(first_game.handle_back_request())
	assert_false(confirm_modal.is_open())
	assert_true(
		(
			(
				save_manager.get_game_custom_data("mastermind").get("active_matches", {})
				as Dictionary
			)
			. has("hard")
		)
	)
	assert_true((first_game.call("get_session") as SessionScript).has_progress())

	# Confirmar reinício limpa o progresso, remove o save ativo e inicia nova partida limpa
	first_game.call("press_restart")
	confirm_modal.confirm_modal()
	var cleared_matches: Dictionary = (
		save_manager.get_game_custom_data("mastermind").get("active_matches", {}) as Dictionary
	)
	assert_false(cleared_matches.has("hard"))
	assert_eq(str(first_game.call("get_attempts_text")), "1 / 12")
	var restarted_session: SessionScript = first_game.call("get_session") as SessionScript
	assert_not_null(restarted_session)
	assert_false(restarted_session.has_progress())

	# Usa dica novamente para testar retomada na reabertura
	assert_true(bool(first_game.call("press_hint")))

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
			. create("mastermind", CoreTypes.GameMode.SOLO, CoreTypes.Difficulty.HARD)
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
			. create("mastermind", CoreTypes.GameMode.SOLO, CoreTypes.Difficulty.HARD)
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


func test_mastermind_ui_help_legend_and_collapsible_header() -> void:
	var game: GameModule = GAME_SCENE.instantiate() as GameModule
	game.call("set_animations_enabled", false)
	game.call("set_skip_saved_prompt_for_test", true)
	scene_tree.root.add_child(game)
	game.setup_session(
		GameSessionConfig.create("mastermind", CoreTypes.GameMode.SOLO, CoreTypes.Difficulty.MEDIUM)
	)
	await scene_tree.process_frame

	var help: HelpModal = game.find_child("HelpModal", true, false) as HelpModal
	var hud: BaseGameHUD = game.find_child("BaseGameHUD", true, false) as BaseGameHUD
	var stats_row: Control = game.find_child("StatsRow", true, false) as Control
	assert_not_null(help)
	assert_eq(help.get_icon_legend_count(), 7)

	game.call("open_help")
	assert_true(help.is_open())
	assert_true(game.handle_back_request())
	assert_false(help.is_open())

	hud.set_header_collapsed(true)
	assert_false(stats_row.visible)
	hud.set_header_collapsed(false)
	assert_true(stats_row.visible)

	scene_tree.root.remove_child(game)
	game.free()
	await scene_tree.process_frame


func _cleanup_resume_test_file() -> void:
	if FileAccess.file_exists(TEST_RESUME_SAVE_PATH):
		var err: Error = DirAccess.remove_absolute(
			ProjectSettings.globalize_path(TEST_RESUME_SAVE_PATH)
		)
		assert_eq(err, OK)

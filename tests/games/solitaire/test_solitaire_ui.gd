extends TestCase

const SOLITAIRE_SCENE: PackedScene = preload("res://games/solitaire/ui/SolitaireGame.tscn")
const Types = preload("res://games/solitaire/logic/SolitaireTypes.gd")
const SessionScript = preload("res://games/solitaire/logic/SolitaireSession.gd")
const TEST_SAVE_PATH: String = "user://test_solitaire_resume_save.json"


func test_solitaire_ui_hit_test_hint_undo_and_autocomplete_win() -> void:
	var game: GameModule = SOLITAIRE_SCENE.instantiate() as GameModule
	assert_not_null(game)
	game.call("set_animations_enabled", false)
	game.call("set_skip_saved_prompt_for_test", true)
	game.setup_session(
		GameSessionConfig.create("solitaire", CoreTypes.GameMode.SOLO, CoreTypes.Difficulty.EASY)
	)
	scene_tree.root.add_child(game)
	await scene_tree.process_frame

	var board: Control = game.find_child("SolitaireBoard", true, false) as Control
	assert_not_null(board)
	var stock_rect: Rect2 = board.call("get_stock_rect") as Rect2
	var stock_hit: Dictionary = board.call("hit_test", stock_rect.get_center()) as Dictionary
	assert_eq(int(stock_hit["zone"]), Types.Zone.STOCK)

	# Compra do monte + desfazer
	assert_true(bool(game.call("trigger_stock_draw")))
	assert_eq(str(game.call("get_moves_text")), "1")
	game.call("press_undo")
	assert_eq(str(game.call("get_moves_text")), "0")

	# Dica
	game.call("press_hint")
	assert_false(str(game.call("get_info_text")).is_empty())

	# Carrega mesa pronta para autocompletar e verifica GameResult
	var finished_results: Array[GameResult] = []
	var err: Error = game.game_finished.connect(
		func(res: GameResult) -> void: finished_results.append(res)
	)
	assert_eq(err, OK)

	var near_win: SessionScript = (
		SessionScript.create(CoreTypes.Difficulty.EASY, 55) as SessionScript
	)
	var suits: Array[CardTypes.Suit] = CardTypes.all_suits()
	for s_idx in range(4):
		var fpile: PackedInt32Array = PackedInt32Array()
		for r in range(1, 13):
			fpile.append(CardTypes.make_card(suits[s_idx], r))
		near_win.foundations[s_idx] = fpile
		near_win.tableau[s_idx] = PackedInt32Array([CardTypes.make_card(suits[s_idx], 13)])
		near_win.face_up_from[s_idx] = 0
	for col in range(4, Types.TABLEAU_COUNT):
		near_win.tableau[col] = PackedInt32Array()
		near_win.face_up_from[col] = 0
	near_win.stock = PackedInt32Array()
	near_win.waste = PackedInt32Array()

	game.call("load_session_for_testing", near_win)
	await scene_tree.process_frame
	assert_eq(str(game.call("get_foundations_text")), "48/52")

	game.call("press_auto_complete")
	await scene_tree.process_frame
	assert_true(near_win.is_won())
	assert_eq(str(game.call("get_foundations_text")), "52/52")
	assert_eq(finished_results.size(), 1)
	assert_eq(finished_results[0].game_id, "solitaire")
	assert_eq(finished_results[0].outcome, CoreTypes.MatchOutcome.WIN)
	assert_true(finished_results[0].timed)
	assert_false(finished_results[0].record_special_win)
	assert_true(finished_results[0].duration_seconds >= 1)

	scene_tree.root.remove_child(game)
	game.free()
	await scene_tree.process_frame


func test_solitaire_ui_autosave_and_launch_intents() -> void:
	_cleanup_save()
	var save_manager: SaveManagerService = SaveManagerService.new()
	save_manager.save_file_path = TEST_SAVE_PATH
	save_manager.load_data()

	var game: GameModule = SOLITAIRE_SCENE.instantiate() as GameModule
	game.call("set_animations_enabled", false)
	game.call("set_save_manager", save_manager)
	scene_tree.root.add_child(game)
	game.setup_session(
		GameSessionConfig.create("solitaire", CoreTypes.GameMode.SOLO, CoreTypes.Difficulty.MEDIUM)
	)
	await scene_tree.process_frame
	game.call("start_new_game", 3030)
	await scene_tree.process_frame

	var empty_matches: Dictionary = (
		save_manager.get_game_custom_data("solitaire").get("active_matches", {}) as Dictionary
	)
	assert_true(empty_matches.is_empty(), "Sem jogadas não deve salvar pendência.")

	assert_true(bool(game.call("trigger_stock_draw")))
	var saved_matches: Dictionary = (
		save_manager.get_game_custom_data("solitaire").get("active_matches", {}) as Dictionary
	)
	assert_true(saved_matches.has("medium"))

	scene_tree.root.remove_child(game)
	game.free()
	await scene_tree.process_frame

	var resumed: GameModule = SOLITAIRE_SCENE.instantiate() as GameModule
	resumed.call("set_animations_enabled", false)
	resumed.call("set_save_manager", save_manager)
	scene_tree.root.add_child(resumed)
	resumed.setup_session(
		(
			GameSessionConfig
			. create("solitaire", CoreTypes.GameMode.SOLO, CoreTypes.Difficulty.MEDIUM)
			. with_launch_intent(CoreTypes.LaunchIntent.RESUME)
		)
	)
	await scene_tree.process_frame
	assert_false(bool(resumed.call("is_resume_overlay_open")))
	var restored: SessionScript = resumed.call("get_session") as SessionScript
	assert_not_null(restored)
	assert_eq(restored.moves_count, 1)

	scene_tree.root.remove_child(resumed)
	resumed.free()
	await scene_tree.process_frame

	var new_game: GameModule = SOLITAIRE_SCENE.instantiate() as GameModule
	new_game.call("set_animations_enabled", false)
	new_game.call("set_save_manager", save_manager)
	scene_tree.root.add_child(new_game)
	new_game.setup_session(
		(
			GameSessionConfig
			. create("solitaire", CoreTypes.GameMode.SOLO, CoreTypes.Difficulty.MEDIUM)
			. with_launch_intent(CoreTypes.LaunchIntent.NEW_GAME)
		)
	)
	await scene_tree.process_frame
	var cleared_matches: Dictionary = (
		save_manager.get_game_custom_data("solitaire").get("active_matches", {}) as Dictionary
	)
	assert_false(cleared_matches.has("medium"))

	scene_tree.root.remove_child(new_game)
	new_game.free()
	save_manager.free()
	await scene_tree.process_frame
	_cleanup_save()


func test_solitaire_ui_help_legend_confirm_restart_and_collapse() -> void:
	var game: GameModule = SOLITAIRE_SCENE.instantiate() as GameModule
	game.call("set_animations_enabled", false)
	game.call("set_skip_saved_prompt_for_test", true)
	scene_tree.root.add_child(game)
	game.setup_session(
		GameSessionConfig.create("solitaire", CoreTypes.GameMode.SOLO, CoreTypes.Difficulty.EASY)
	)
	await scene_tree.process_frame

	var help: HelpModal = game.find_child("HelpModal", true, false) as HelpModal
	var confirm: ConfirmModal = game.find_child("ConfirmModal", true, false) as ConfirmModal
	var hud: BaseGameHUD = game.find_child("BaseGameHUD", true, false) as BaseGameHUD
	var stats_row: Control = game.find_child("StatsRow", true, false) as Control
	assert_not_null(help)
	assert_not_null(confirm)
	assert_eq(help.get_icon_legend_count(), 7)

	game.call("open_help")
	assert_true(help.is_open())
	assert_true(game.handle_back_request())
	assert_false(help.is_open())

	assert_true(bool(game.call("trigger_stock_draw")))
	assert_eq(str(game.call("get_moves_text")), "1")
	game.call("open_restart_confirmation")
	assert_true(confirm.is_open())
	confirm.cancel_modal()
	assert_eq(str(game.call("get_moves_text")), "1")

	game.call("open_restart_confirmation")
	confirm.confirm_modal()
	assert_eq(str(game.call("get_moves_text")), "0")

	hud.set_header_collapsed(true)
	assert_false(stats_row.visible)
	hud.set_header_collapsed(false)
	assert_true(stats_row.visible)

	scene_tree.root.remove_child(game)
	game.free()
	await scene_tree.process_frame


func test_solitaire_ui_forfeit_on_restart_and_new_game_over_saved() -> void:
	_cleanup_save()
	var save_manager: SaveManagerService = SaveManagerService.new()
	save_manager.save_file_path = TEST_SAVE_PATH
	save_manager.load_data()

	var game: GameModule = SOLITAIRE_SCENE.instantiate() as GameModule
	game.call("set_animations_enabled", false)
	game.call("set_save_manager", save_manager)
	var results: Array[GameResult] = []
	var err: Error = game.game_finished.connect(
		func(res: GameResult) -> void:
			results.append(res)
			save_manager.record_game_result(res)
	)
	assert_eq(err, OK)
	scene_tree.root.add_child(game)
	game.setup_session(
		GameSessionConfig.create("solitaire", CoreTypes.GameMode.SOLO, CoreTypes.Difficulty.MEDIUM)
	)
	await scene_tree.process_frame
	game.call("start_new_game", 6161)
	await scene_tree.process_frame

	# Sem jogadas, reiniciar não contabiliza desistência
	game.call("confirm_restart")
	assert_eq(results.size(), 0)

	# Com progresso, reiniciar contabiliza desistência
	assert_true(bool(game.call("trigger_stock_draw")))
	game.call("confirm_restart")
	assert_eq(results.size(), 1)
	assert_eq(results[0].outcome, CoreTypes.MatchOutcome.FORFEIT)

	# Novo progresso salvo + reabertura com NEW_GAME também contabiliza desistência
	assert_true(bool(game.call("trigger_stock_draw")))
	scene_tree.root.remove_child(game)
	game.free()
	await scene_tree.process_frame

	var second: GameModule = SOLITAIRE_SCENE.instantiate() as GameModule
	second.call("set_animations_enabled", false)
	second.call("set_save_manager", save_manager)
	var err2: Error = second.game_finished.connect(
		func(res: GameResult) -> void:
			results.append(res)
			save_manager.record_game_result(res)
	)
	assert_eq(err2, OK)
	scene_tree.root.add_child(second)
	second.setup_session(
		(
			GameSessionConfig
			. create("solitaire", CoreTypes.GameMode.SOLO, CoreTypes.Difficulty.MEDIUM)
			. with_launch_intent(CoreTypes.LaunchIntent.NEW_GAME)
		)
	)
	await scene_tree.process_frame
	assert_eq(results.size(), 2)
	assert_eq(results[1].outcome, CoreTypes.MatchOutcome.FORFEIT)
	assert_eq(int(save_manager.get_game_stats("solitaire")["forfeits"]), 2)

	scene_tree.root.remove_child(second)
	second.free()
	save_manager.free()
	await scene_tree.process_frame
	_cleanup_save()


func _cleanup_save() -> void:
	if FileAccess.file_exists(TEST_SAVE_PATH):
		var err: Error = DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE_PATH))
		assert_eq(err, OK)

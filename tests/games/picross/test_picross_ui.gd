extends TestCase

const PICROSS_SCENE: PackedScene = preload("res://games/picross/ui/PicrossGame.tscn")
const Types = preload("res://games/picross/logic/PicrossTypes.gd")
const Catalog = preload("res://games/picross/logic/PicrossCatalog.gd")
const PuzzleScript = preload("res://games/picross/logic/PicrossPuzzle.gd")
const SessionScript = preload("res://games/picross/logic/PicrossSession.gd")
const TEST_SAVE_PATH: String = "user://test_picross_ui_save.json"


func test_picross_ui_tools_hint_undo_setup_and_win() -> void:
	_cleanup_save()
	var save_manager: SaveManagerService = SaveManagerService.new()
	save_manager.save_file_path = TEST_SAVE_PATH
	save_manager.load_data()

	var game: GameModule = PICROSS_SCENE.instantiate() as GameModule
	assert_not_null(game)
	game.set_animations_enabled(false)
	game.set_skip_saved_prompt_for_test(true)
	game.set_save_manager(save_manager)
	game.setup_session(
		GameSessionConfig.create("picross", CoreTypes.GameMode.SOLO, CoreTypes.Difficulty.EASY)
	)
	scene_tree.root.add_child(game)
	await scene_tree.process_frame

	var finished_results: Array = []
	var conn_err: Error = game.game_finished.connect(
		func(res: GameResult) -> void: finished_results.append(res)
	)
	assert_eq(conn_err, OK)

	assert_true(game.start_catalog_level("easy_heart"))
	var session: SessionScript = game.get_session()
	assert_not_null(session)
	assert_eq(session.puzzle.id, "easy_heart")

	# Testa dica e desfazer
	game.press_hint()
	assert_eq(session.hints_used, 1)
	assert_true(session.can_undo())
	game.press_undo()

	# Testa modal de fases / personalizado e handle_back_request
	game.open_setup_overlay()
	assert_true(game.is_setup_overlay_open())
	assert_true(game.handle_back_request())
	assert_false(game.is_setup_overlay_open())

	# Testa modo livre e geração personalizada síncrona (7x8)
	game.set_rule_mode(Types.RuleMode.FREE)
	game.start_random_game_sync(7, 8, 777)
	session = game.get_session()
	assert_eq(session.puzzle.width, 7)
	assert_eq(session.puzzle.height, 8)
	assert_eq(session.rule_mode, Types.RuleMode.FREE)

	# Volta para easy_arrow em modo checked para validar vitória e GameResult
	game.set_rule_mode(Types.RuleMode.CHECKED)
	assert_true(game.start_catalog_level("easy_arrow"))
	session = game.get_session()
	var puzzle: PuzzleScript = Catalog.find_by_id("easy_arrow")
	for r: int in range(puzzle.height):
		for c: int in range(puzzle.width):
			if puzzle.get_cell(r, c) == 1:
				game.tap_cell(r, c)

	assert_eq(session.status, Types.MatchStatus.WON)
	assert_eq(finished_results.size(), 1)
	var win_res: GameResult = finished_results[0] as GameResult
	assert_eq(win_res.game_id, "picross")
	assert_eq(win_res.outcome, CoreTypes.MatchOutcome.WIN)
	assert_eq(win_res.score_label, "Sem Erros")

	var custom: Dictionary = save_manager.get_game_custom_data("picross")
	var completed: Dictionary = custom.get("completed_levels", {}) as Dictionary
	assert_true(completed.has("easy_arrow"))

	scene_tree.root.remove_child(game)
	game.free()
	save_manager.free()
	await scene_tree.process_frame
	_cleanup_save()


func test_picross_ui_checked_loss_on_three_mistakes() -> void:
	_cleanup_save()
	var save_manager: SaveManagerService = SaveManagerService.new()
	save_manager.save_file_path = TEST_SAVE_PATH
	save_manager.load_data()

	var game: GameModule = PICROSS_SCENE.instantiate() as GameModule
	game.set_animations_enabled(false)
	game.set_skip_saved_prompt_for_test(true)
	game.set_save_manager(save_manager)
	game.setup_session(
		GameSessionConfig.create("picross", CoreTypes.GameMode.SOLO, CoreTypes.Difficulty.EASY)
	)
	scene_tree.root.add_child(game)
	await scene_tree.process_frame

	var results: Array = []
	var conn_err: Error = game.game_finished.connect(
		func(res: GameResult) -> void: results.append(res)
	)
	assert_eq(conn_err, OK)

	assert_true(game.start_catalog_level("easy_heart"))
	game.set_rule_mode(Types.RuleMode.CHECKED)
	game.tap_cell(0, 0)
	game.tap_cell(0, 2)
	game.tap_cell(0, 4)

	var session: SessionScript = game.get_session()
	assert_eq(session.status, Types.MatchStatus.LOST)
	assert_eq(results.size(), 1)
	assert_eq((results[0] as GameResult).outcome, CoreTypes.MatchOutcome.LOSS)
	assert_true(game.is_result_overlay_open())

	# Visualização do desenho pronto no final da derrota
	var board: Control = game.find_child("PicrossBoard", true, false) as Control
	assert_not_null(board)
	assert_false(bool(board.call("is_reveal_solution_mode")))
	game.show_solution_preview()
	assert_false(game.is_result_overlay_open())
	assert_true(bool(board.call("is_reveal_solution_mode")))
	assert_true(game.get_info_text().contains("Coração"))

	scene_tree.root.remove_child(game)
	game.free()
	save_manager.free()
	await scene_tree.process_frame
	_cleanup_save()


func test_picross_ui_hides_medium_title_until_hint_or_end() -> void:
	_cleanup_save()
	var save_manager: SaveManagerService = SaveManagerService.new()
	save_manager.save_file_path = TEST_SAVE_PATH
	save_manager.load_data()

	var game: GameModule = PICROSS_SCENE.instantiate() as GameModule
	game.set_animations_enabled(false)
	game.set_skip_saved_prompt_for_test(true)
	game.set_save_manager(save_manager)
	game.setup_session(
		GameSessionConfig.create("picross", CoreTypes.GameMode.SOLO, CoreTypes.Difficulty.MEDIUM)
	)
	scene_tree.root.add_child(game)
	await scene_tree.process_frame

	assert_true(game.start_catalog_level("med_mushroom"))
	assert_false(game.get_info_text().contains("Cogumelo"))
	assert_true(game.get_info_text().contains("Forma oculta"))

	# Lista de fases não deve revelar nomes pendentes no nível Médio e não deve travar scroll touch
	game.open_setup_overlay()
	var levels_scroll: ScrollContainer = (
		game.find_child("LevelsScroll", true, false) as ScrollContainer
	)
	assert_not_null(levels_scroll)
	assert_eq(levels_scroll.horizontal_scroll_mode, ScrollContainer.SCROLL_MODE_DISABLED)
	var levels_list: VBoxContainer = game.find_child("LevelsList", true, false) as VBoxContainer
	assert_not_null(levels_list)
	var first_row: HBoxContainer = levels_list.get_child(0) as HBoxContainer
	var first_preview: Control = first_row.get_child(0) as Control
	var first_btn: Button = first_row.get_child(1) as Button
	assert_eq(first_row.mouse_filter, Control.MOUSE_FILTER_PASS)
	assert_eq(first_preview.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	assert_eq(first_btn.mouse_filter, Control.MOUSE_FILTER_PASS)
	assert_false(first_btn.text.contains("Cogumelo"))
	assert_true(game.handle_back_request())

	# Dica específica revela o nome da forma
	assert_true(game.press_reveal_title_hint())
	assert_true(game.get_info_text().contains("Cogumelo"))
	assert_false(game.press_reveal_title_hint())

	scene_tree.root.remove_child(game)
	game.free()
	save_manager.free()
	await scene_tree.process_frame
	_cleanup_save()


func test_picross_random_catalog_draw_avoids_repeats_until_exhausted() -> void:
	_cleanup_save()
	var save_manager: SaveManagerService = SaveManagerService.new()
	save_manager.save_file_path = TEST_SAVE_PATH
	save_manager.load_data()

	var med_levels: Array = Catalog.get_levels_for_difficulty(CoreTypes.Difficulty.MEDIUM)
	assert_eq(med_levels.size(), 8)

	var seen_ids: Dictionary = {}
	var last_id: String = ""
	for _i: int in range(med_levels.size()):
		var game: GameModule = PICROSS_SCENE.instantiate() as GameModule
		game.set_animations_enabled(false)
		game.set_skip_saved_prompt_for_test(true)
		game.set_save_manager(save_manager)
		game.setup_session(
			GameSessionConfig.create(
				"picross", CoreTypes.GameMode.SOLO, CoreTypes.Difficulty.MEDIUM
			)
		)
		scene_tree.root.add_child(game)
		await scene_tree.process_frame

		var session: SessionScript = game.get_session()
		assert_not_null(session)
		assert_not_null(session.puzzle)
		assert_false(
			seen_ids.has(session.puzzle.id),
			"Desenho '%s' não deveria repetir antes de esgotar o baralho." % session.puzzle.id,
		)
		seen_ids[session.puzzle.id] = true
		last_id = session.puzzle.id

		scene_tree.root.remove_child(game)
		game.free()
		await scene_tree.process_frame

	assert_eq(seen_ids.size(), 8)

	# Ao esgotar todas as opções, reinicia o ciclo sem repetir o último sorteado imediatamente
	var game_next: GameModule = PICROSS_SCENE.instantiate() as GameModule
	game_next.set_animations_enabled(false)
	game_next.set_skip_saved_prompt_for_test(true)
	game_next.set_save_manager(save_manager)
	game_next.setup_session(
		GameSessionConfig.create("picross", CoreTypes.GameMode.SOLO, CoreTypes.Difficulty.MEDIUM)
	)
	scene_tree.root.add_child(game_next)
	await scene_tree.process_frame
	var next_session: SessionScript = game_next.get_session()
	assert_not_null(next_session)
	assert_ne(next_session.puzzle.id, last_id)

	scene_tree.root.remove_child(game_next)
	game_next.free()
	save_manager.free()
	await scene_tree.process_frame
	_cleanup_save()


func test_picross_autosave_requires_progress_and_launch_intents() -> void:
	_cleanup_save()
	var save_manager: SaveManagerService = SaveManagerService.new()
	save_manager.save_file_path = TEST_SAVE_PATH
	save_manager.load_data()

	var game: GameModule = PICROSS_SCENE.instantiate() as GameModule
	game.set_animations_enabled(false)
	game.set_save_manager(save_manager)
	scene_tree.root.add_child(game)
	game.setup_session(
		GameSessionConfig.create("picross", CoreTypes.GameMode.SOLO, CoreTypes.Difficulty.EASY)
	)
	await scene_tree.process_frame
	assert_true(game.start_catalog_level("easy_heart"))

	# Sem jogadas, não deve criar pendência
	var empty_matches: Dictionary = (
		save_manager.get_game_custom_data("picross").get("active_matches", {}) as Dictionary
	)
	assert_true(empty_matches.is_empty())

	# Marca uma célula válida para gerar progresso
	var puzzle: PuzzleScript = Catalog.find_by_id("easy_heart")
	var mark_r: int = 0
	var mark_c: int = 1
	assert_eq(puzzle.get_cell(mark_r, mark_c), 1)
	game.tap_cell(mark_r, mark_c)

	var saved_matches: Dictionary = (
		save_manager.get_game_custom_data("picross").get("active_matches", {}) as Dictionary
	)
	assert_true(saved_matches.has("easy"))

	scene_tree.root.remove_child(game)
	game.free()
	await scene_tree.process_frame

	# RESUME restaura direto sem abrir ResumeOverlay
	var resumed: GameModule = PICROSS_SCENE.instantiate() as GameModule
	resumed.set_animations_enabled(false)
	resumed.set_save_manager(save_manager)
	scene_tree.root.add_child(resumed)
	resumed.setup_session(
		(
			GameSessionConfig
			. create("picross", CoreTypes.GameMode.SOLO, CoreTypes.Difficulty.EASY)
			. with_launch_intent(CoreTypes.LaunchIntent.RESUME)
		)
	)
	await scene_tree.process_frame
	assert_false(resumed.is_resume_overlay_open())
	var restored: SessionScript = resumed.get_session()
	assert_not_null(restored)
	assert_eq(restored.get_cell_state(mark_r, mark_c), Types.CellState.FILLED)

	scene_tree.root.remove_child(resumed)
	resumed.free()
	await scene_tree.process_frame

	# NEW_GAME limpa pendência e inicia fase nova direto
	var fresh: GameModule = PICROSS_SCENE.instantiate() as GameModule
	fresh.set_animations_enabled(false)
	fresh.set_save_manager(save_manager)
	scene_tree.root.add_child(fresh)
	fresh.setup_session(
		(
			GameSessionConfig
			. create("picross", CoreTypes.GameMode.SOLO, CoreTypes.Difficulty.EASY)
			. with_launch_intent(CoreTypes.LaunchIntent.NEW_GAME)
		)
	)
	await scene_tree.process_frame
	assert_false(fresh.is_resume_overlay_open())
	var cleared_matches: Dictionary = (
		save_manager.get_game_custom_data("picross").get("active_matches", {}) as Dictionary
	)
	assert_false(cleared_matches.has("easy"))

	scene_tree.root.remove_child(fresh)
	fresh.free()
	save_manager.free()
	await scene_tree.process_frame
	_cleanup_save()


func test_picross_ui_help_legend_and_collapsible_header() -> void:
	var game: GameModule = PICROSS_SCENE.instantiate() as GameModule
	game.set_animations_enabled(false)
	game.set_skip_saved_prompt_for_test(true)
	scene_tree.root.add_child(game)
	game.setup_session(
		GameSessionConfig.create("picross", CoreTypes.GameMode.SOLO, CoreTypes.Difficulty.EASY)
	)
	await scene_tree.process_frame

	var help: HelpModal = game.find_child("HelpModal", true, false) as HelpModal
	var hud: BaseGameHUD = game.find_child("BaseGameHUD", true, false) as BaseGameHUD
	var info_panel: Control = game.find_child("InfoPanel", true, false) as Control
	assert_not_null(help)
	assert_eq(help.get_icon_legend_count(), 10)

	game.call("open_help")
	assert_true(help.is_open())
	assert_true(game.handle_back_request())
	assert_false(help.is_open())

	hud.set_header_collapsed(true)
	assert_false(info_panel.visible)
	hud.set_header_collapsed(false)
	assert_true(info_panel.visible)

	scene_tree.root.remove_child(game)
	game.free()
	await scene_tree.process_frame


func _cleanup_save() -> void:
	if FileAccess.file_exists(TEST_SAVE_PATH):
		var err: Error = DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE_PATH))
		assert_eq(err, OK)

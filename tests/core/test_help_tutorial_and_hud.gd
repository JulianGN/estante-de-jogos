extends TestCase

const HELP_SCENE: PackedScene = preload("res://core/ui/components/HelpModal.tscn")
const TOAST_SCENE: PackedScene = preload("res://core/ui/components/TutorialToast.tscn")
const HUD_SCENE: PackedScene = preload("res://core/ui/BaseGameHUD.tscn")
const CONFIRM_SCENE: PackedScene = preload("res://core/ui/components/ConfirmModal.tscn")
const TOUR_SCENE: PackedScene = preload("res://core/ui/components/GuidedTourOverlay.tscn")
const TEST_SAVE_PATH: String = "user://test_help_hud_save.json"


func test_help_modal_and_tutorial_persistence() -> void:
	_cleanup()
	var save_manager: SaveManagerService = SaveManagerService.new()
	save_manager.save_file_path = TEST_SAVE_PATH
	save_manager.load_data()

	var help: HelpModal = HELP_SCENE.instantiate() as HelpModal
	assert_not_null(help)
	scene_tree.root.add_child(help)
	await scene_tree.process_frame

	help.set_save_manager(save_manager)
	help.configure("sample_game", "Ajuda", PackedStringArray(["Regra 1", "Regra 2"]))
	(
		help
		. configure_icon_legend(
			[
				{"icon": null, "label": "Dica", "description": "Mostra uma jogada sugerida."},
				{"icon": null, "label": "Desfazer", "description": "Volta a última ação."},
			]
		)
	)
	assert_eq(help.get_icon_legend_count(), 2)
	assert_false(help.is_tutorial_enabled(), "Tutorial deve iniciar desligado por padrão.")

	var switch_btn: CheckButton = help.find_child("TutorialCheckButton", true, false) as CheckButton
	assert_not_null(switch_btn)
	assert_true(switch_btn.get_theme_stylebox("normal") is StyleBoxEmpty)
	assert_not_null(switch_btn.get_theme_icon("checked"))
	assert_not_null(switch_btn.get_theme_icon("unchecked"))

	help.open_modal()
	assert_true(help.is_open())
	help.set_tutorial_enabled(true)
	assert_true(help.is_tutorial_enabled())
	assert_true(help.handle_back_request(), "Voltar deve fechar o HelpModal.")
	assert_false(help.is_open())

	# Verifica persistência no SaveManager
	var reloaded: SaveManagerService = SaveManagerService.new()
	reloaded.save_file_path = TEST_SAVE_PATH
	reloaded.load_data()
	assert_true(bool(reloaded.get_setting("tutorial_enabled_sample_game", false)))

	scene_tree.root.remove_child(help)
	help.free()
	save_manager.free()
	reloaded.free()
	await scene_tree.process_frame
	_cleanup()


func test_tutorial_toast_show_and_hide() -> void:
	var toast: TutorialToast = TOAST_SCENE.instantiate() as TutorialToast
	scene_tree.root.add_child(toast)
	await scene_tree.process_frame

	assert_false(toast.visible)
	toast.show_message("Toque no monte para comprar.", 5.0, "step1")
	assert_true(toast.visible)
	assert_eq(toast.get_message_text(), "Toque no monte para comprar.")
	toast.hide_toast()
	assert_false(toast.visible)

	scene_tree.root.remove_child(toast)
	toast.free()
	await scene_tree.process_frame


func test_base_game_hud_collapsible_header_and_help_button() -> void:
	var hud: BaseGameHUD = HUD_SCENE.instantiate() as BaseGameHUD
	scene_tree.root.add_child(hud)
	await scene_tree.process_frame

	var help_btn: Button = hud.find_child("HelpButton", true, false) as Button
	var collapse_btn: Button = hud.find_child("CollapseHeaderButton", true, false) as Button
	var expand_btn: Button = hud.find_child("ExpandHeaderButton", true, false) as Button
	var top_bar: Control = hud.find_child("TopBar", true, false) as Control
	assert_false(help_btn.visible, "HelpButton é opt-in e deve iniciar oculto.")
	assert_false(collapse_btn.visible, "CollapseHeaderButton é opt-in.")

	hud.set_help_button_visible(true)
	hud.set_header_collapsible(true)
	assert_true(help_btn.visible)
	assert_true(collapse_btn.visible)
	assert_true(top_bar.visible)

	hud.set_header_collapsed(true)
	assert_true(hud.is_header_collapsed())
	assert_false(top_bar.visible)
	assert_true(expand_btn.visible)

	hud.toggle_header_collapsed()
	assert_false(hud.is_header_collapsed())
	assert_true(top_bar.visible)
	assert_false(expand_btn.visible)

	var record_res: GameResult = (
		GameResult
		. create(
			"sudoku",
			CoreTypes.GameMode.SOLO,
			CoreTypes.MatchOutcome.WIN,
			CoreTypes.Difficulty.EASY,
			"",
			1,
			"",
			95,
			{},
			true,
		)
	)
	record_res.is_new_best_time = true
	record_res.previous_best_time_seconds = 120
	hud.show_result_dialog(record_res)
	var details_lbl: Label = hud.find_child("ResultDetailsLabel", true, false) as Label
	assert_not_null(details_lbl)
	assert_contains(details_lbl.text, "Novo recorde de tempo! (anterior: 02:00)")
	hud.hide_overlays()

	scene_tree.root.remove_child(hud)
	hud.free()
	await scene_tree.process_frame


func test_confirm_modal_cancel_confirm_and_back() -> void:
	var modal: ConfirmModal = CONFIRM_SCENE.instantiate() as ConfirmModal
	scene_tree.root.add_child(modal)
	await scene_tree.process_frame

	var counts: Dictionary = {"confirmed": 0, "cancelled": 0}
	modal.confirmed.connect(func() -> void: counts["confirmed"] = int(counts["confirmed"]) + 1)
	modal.cancelled.connect(func() -> void: counts["cancelled"] = int(counts["cancelled"]) + 1)

	modal.configure(
		"Reiniciar partida?", "O progresso atual será perdido.", "Reiniciar", "Cancelar"
	)
	assert_false(modal.is_open())

	modal.open_modal()
	assert_true(modal.is_open())
	assert_true(modal.handle_back_request(), "Voltar deve cancelar e fechar o ConfirmModal.")
	assert_false(modal.is_open())
	assert_eq(int(counts["cancelled"]), 1)
	assert_eq(int(counts["confirmed"]), 0)

	modal.open_modal()
	modal.confirm_modal()
	assert_false(modal.is_open())
	assert_eq(int(counts["confirmed"]), 1)

	scene_tree.root.remove_child(modal)
	modal.free()
	await scene_tree.process_frame


func test_guided_tour_overlay_navigation_skip_and_persistence() -> void:
	_cleanup()
	var save_manager: SaveManagerService = SaveManagerService.new()
	save_manager.save_file_path = TEST_SAVE_PATH
	save_manager.load_data()

	var host: Control = Control.new()
	host.size = Vector2(1080, 1920)
	scene_tree.root.add_child(host)

	var visible_target: Control = Control.new()
	visible_target.position = Vector2(100, 200)
	visible_target.size = Vector2(300, 120)
	host.add_child(visible_target)

	var hidden_target: Control = Control.new()
	hidden_target.visible = false
	host.add_child(hidden_target)

	var tour: GuidedTourOverlay = TOUR_SCENE.instantiate() as GuidedTourOverlay
	tour.animations_enabled = false
	host.add_child(tour)
	await scene_tree.process_frame

	tour.set_save_manager(save_manager)
	var steps: Array[GuidedTourStep] = [
		GuidedTourStep.create("s1", "Etapa 1", "Alvo visível.", visible_target),
		GuidedTourStep.create("s_hidden", "Oculta", "Deve ser ignorada.", hidden_target),
		GuidedTourStep.create("s2", "Etapa 2", "Etapa final sem alvo.", null),
	]
	tour.configure("tour_sample", steps)
	assert_eq(tour.get_configured_step_count(), 3)
	assert_false(tour.is_tour_completed())

	var results: Array[bool] = []
	tour.tour_finished.connect(func(done: bool) -> void: results.append(done))

	assert_true(tour.start_tour())
	assert_true(tour.is_active())
	assert_eq(tour.get_active_step_count(), 2, "Etapa com alvo invisível deve ser pulada.")
	assert_eq(tour.get_current_step_index(), 0)

	tour.next_step()
	assert_eq(tour.get_current_step_index(), 1)
	tour.prev_step()
	assert_eq(tour.get_current_step_index(), 0)

	# Voltar cancela o tour sem marcar como concluído
	assert_true(tour.handle_back_request())
	assert_false(tour.is_active())
	assert_eq(results.size(), 1)
	assert_false(results[0])
	assert_false(tour.is_tour_completed())

	# Concluir marca persistência no SaveManager
	assert_true(tour.start_tour())
	tour.next_step()
	tour.next_step()
	assert_false(tour.is_active())
	assert_true(tour.is_tour_completed())

	var reloaded: SaveManagerService = SaveManagerService.new()
	reloaded.save_file_path = TEST_SAVE_PATH
	reloaded.load_data()
	assert_true(bool(reloaded.get_setting("tour_completed_tour_sample", false)))

	scene_tree.root.remove_child(host)
	host.free()
	save_manager.free()
	reloaded.free()
	await scene_tree.process_frame
	_cleanup()


func test_guided_tour_configured_in_all_games() -> void:
	var game_scenes: Array[String] = [
		"res://games/2048/ui/Game2048.tscn",
		"res://games/backgammon/ui/BackgammonGame.tscn",
		"res://games/buraco/ui/BuracoGame.tscn",
		"res://games/freecell/ui/FreeCellGame.tscn",
		"res://games/kenken/ui/KenKenGame.tscn",
		"res://games/klotski/ui/KlotskiGame.tscn",
		"res://games/mastermind/ui/MastermindGame.tscn",
		"res://games/math_solitaire/ui/MathSolitaireGame.tscn",
		"res://games/minesweeper/ui/MinesweeperGame.tscn",
		"res://games/peg_solitaire/ui/PegSolitaireGame.tscn",
		"res://games/picross/ui/PicrossGame.tscn",
		"res://games/pipes/ui/PipesGame.tscn",
		"res://games/solitaire/ui/SolitaireGame.tscn",
		"res://games/sudoku/ui/SudokuGame.tscn",
	]
	for path in game_scenes:
		var packed: PackedScene = load(path) as PackedScene
		assert_not_null(packed, "Cena deve carregar: %s" % path)
		var inst: Node = packed.instantiate()
		if inst.has_method("set_animations_enabled"):
			inst.call("set_animations_enabled", false)
		if inst.has_method("set_skip_saved_prompt_for_test"):
			inst.call("set_skip_saved_prompt_for_test", true)
		scene_tree.root.add_child(inst)
		await scene_tree.process_frame

		var tour: GuidedTourOverlay = (
			inst.find_child("GuidedTourOverlay", true, false) as GuidedTourOverlay
		)
		var help: HelpModal = inst.find_child("HelpModal", true, false) as HelpModal
		assert_not_null(tour, "GuidedTourOverlay ausente em %s" % path)
		assert_not_null(help, "HelpModal ausente em %s" % path)
		assert_true(
			tour.get_configured_step_count() >= 3,
			"Tour precisa de ao menos 3 etapas em %s" % path,
		)
		assert_true(bool(inst.call("start_guided_tour")), "Tour deve iniciar em %s" % path)
		assert_true(tour.is_active())
		assert_true(inst.call("handle_back_request"))
		assert_false(tour.is_active())

		assert_true(tour.is_coach_available(), "Coach deve estar disponível em %s" % path)
		inst.call("start_coach_mode")
		assert_true(tour.is_coach_active(), "Modo Coach deve ativar em %s" % path)
		assert_eq(tour.mouse_filter, Control.MOUSE_FILTER_IGNORE)
		assert_false(tour.get_coach_message().is_empty(), "Coach precisa exibir dica em %s" % path)
		tour.exit_coach()
		assert_false(tour.is_coach_active())

		scene_tree.root.remove_child(inst)
		inst.free()
		await scene_tree.process_frame


func test_coach_mode_sandbox_and_unlimited_apply() -> void:
	_cleanup()
	var save_manager: SaveManagerService = SaveManagerService.new()
	save_manager.save_file_path = TEST_SAVE_PATH
	save_manager.load_data()

	var packed: PackedScene = load("res://games/mastermind/ui/MastermindGame.tscn") as PackedScene
	var game: GameModule = packed.instantiate() as GameModule
	game.call("set_animations_enabled", false)
	game.call("set_save_manager", save_manager)
	scene_tree.root.add_child(game)
	game.setup_session(
		GameSessionConfig.create("mastermind", CoreTypes.GameMode.SOLO, CoreTypes.Difficulty.EASY)
	)
	await scene_tree.process_frame

	var finished: Array[GameResult] = []
	game.game_finished.connect(func(res: GameResult) -> void: finished.append(res))

	var tour: GuidedTourOverlay = (
		game.find_child("GuidedTourOverlay", true, false) as GuidedTourOverlay
	)
	game.call("start_coach_mode")
	assert_true(tour.is_coach_active())

	# Aplica dicas ilimitadas até decifrar a senha inteira sem emitir game_finished nem salvar!
	var guard: int = 0
	while guard < 12 and not bool(game.call("get_session").call("is_game_over")):
		tour.coach_apply_requested.emit()
		guard += 1
	assert_true(bool(game.call("get_session").call("is_won")))
	assert_true(finished.is_empty(), "Coach em sandbox não deve emitir game_finished.")
	assert_true(save_manager.get_game_custom_data("mastermind").is_empty())
	assert_true(tour.is_tour_completed())

	tour.exit_coach()
	assert_false(tour.is_coach_active())

	scene_tree.root.remove_child(game)
	game.free()
	save_manager.free()
	await scene_tree.process_frame
	_cleanup()


func _cleanup() -> void:
	if FileAccess.file_exists(TEST_SAVE_PATH):
		var err: Error = DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE_PATH))
		assert_eq(err, OK)

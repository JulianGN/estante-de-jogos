extends TestCase

const GAME_SCENE: PackedScene = preload("res://games/klotski/ui/KlotskiGame.tscn")
const TEST_SAVE_PATH: String = "user://test_klotski_ui_save.json"


func test_klotski_ui_level_map_completion_and_coach_sandbox() -> void:
	_cleanup()
	var save_manager: SaveManagerService = SaveManagerService.new()
	save_manager.save_file_path = TEST_SAVE_PATH
	save_manager.load_data()

	var game: GameModule = GAME_SCENE.instantiate() as GameModule
	assert_not_null(game)
	game.call("set_animations_enabled", false)
	game.call("set_save_manager", save_manager)
	scene_tree.root.add_child(game)
	game.setup_session(
		(
			GameSessionConfig
			. create("klotski", CoreTypes.GameMode.SOLO, CoreTypes.Difficulty.EASY)
			. with_launch_intent(CoreTypes.LaunchIntent.NEW_GAME)
		)
	)
	await scene_tree.process_frame

	# Deve abrir diretamente no Mapa de Fases na entrada de novo jogo.
	assert_true(bool(game.call("is_levels_map_open")), "Klotski deve abrir no Mapa de Fases.")
	var exit_calls: Array[int] = [0]
	game.exit_requested.connect(func() -> void: exit_calls[0] += 1)
	assert_true(game.handle_back_request())
	assert_eq(exit_calls[0], 1, "Voltar no mapa inicial deve sair para a Estante.")

	var finished: Array[GameResult] = []
	game.game_finished.connect(func(res: GameResult) -> void: finished.append(res))

	# Testa Coach Mode em sandbox: fecha o mapa, resolve easy_01_abertura sem salvar nem emitir.
	var tour: GuidedTourOverlay = (
		game.find_child("GuidedTourOverlay", true, false) as GuidedTourOverlay
	)
	assert_not_null(tour)
	game.call("start_coach_mode")
	assert_true(tour.is_coach_active())
	tour.coach_apply_requested.emit()
	await scene_tree.process_frame
	assert_true(bool(game.call("get_session").call("is_won")))
	assert_true(finished.is_empty(), "Coach Mode não deve emitir game_finished.")
	assert_true(tour.is_tour_completed())
	tour.exit_coach()
	assert_false(tour.is_coach_active())
	assert_false(bool(game.call("get_session").call("is_won")))

	# Resolve de verdade a fase easy_01_abertura usando dica + movimento.
	game.call("start_new_game", "easy_01_abertura")
	assert_false(bool(game.call("is_levels_map_open")))
	game.call("press_hint")
	var hint: Dictionary = game.call("get_session").call("compute_hint", false)
	game.call("_on_board_move_requested", hint["move"])
	await scene_tree.process_frame
	assert_eq(finished.size(), 1)
	assert_eq(finished[0].outcome, CoreTypes.MatchOutcome.WIN)
	assert_true(
		bool(game.call("is_complete_overlay_open")),
		"Ao concluir uma fase deve abrir o modal próprio de conclusão.",
	)
	assert_true(
		bool(game.call("is_next_level_button_visible")),
		"Antes da última fase o botão Próxima fase deve estar visível.",
	)

	# Garante que o botão Reiniciar usa fundo claro (não PrimaryButton).
	var restart_btn: Button = game.find_child("RestartButton", true, false) as Button
	assert_not_null(restart_btn)
	assert_ne(restart_btn.theme_type_variation, &"PrimaryButton")

	# Testa botão Tentar novamente (Repetir) no modal de conclusão.
	game.call("_on_complete_retry_pressed")
	await scene_tree.process_frame
	assert_false(bool(game.call("is_complete_overlay_open")))
	assert_eq(str(game.call("get_session").level_id), "easy_01_abertura")
	assert_eq(int(game.call("get_session").moves_count), 0)

	# Testa botão Sair do topo com o modal de conclusão aberto -> sai direto para a Estante.
	game.call("_show_level_complete_overlay", 1, 1, true, "easy_02_corredor")
	var exit_btn: Button = game.find_child("ExitButton", true, false) as Button
	assert_not_null(exit_btn)
	var before_exit_count: int = exit_calls[0]
	exit_btn.pressed.emit()
	assert_eq(
		exit_calls[0],
		before_exit_count + 1,
		"Sair no topo com modal de conclusão aberto deve ir direto para a Estante.",
	)

	# Avança para a próxima fase pelo botão do modal.
	game.call("_show_level_complete_overlay", 1, 1, true, "easy_02_corredor")
	game.call("_on_complete_next_pressed")
	await scene_tree.process_frame
	assert_false(bool(game.call("is_complete_overlay_open")))
	assert_eq(str(game.call("get_session").level_id), "easy_02_corredor")

	# Na última fase, o botão Próxima fase deve ficar oculto.
	game.call("_show_level_complete_overlay", 110, 110, true, "")
	assert_true(bool(game.call("is_complete_overlay_open")))
	assert_false(
		bool(game.call("is_next_level_button_visible")),
		"Na última fase o botão Próxima fase não deve aparecer.",
	)
	game.call("_on_complete_levels_pressed")
	assert_false(bool(game.call("is_complete_overlay_open")))
	assert_true(bool(game.call("is_levels_map_open")))

	# Confirma marcação de concluída e par perfeito no Mapa de Fases.
	var level_map: Control = game.call("get_levels_map") as Control
	assert_not_null(level_map)
	assert_eq(int(level_map.call("get_completed_count")), 1)
	assert_eq(int(level_map.call("get_perfect_count")), 1)
	assert_true(bool(level_map.call("is_level_completed", "easy_01_abertura")))
	assert_not_null(level_map.call("get_level_button", "easy_01_abertura"))
	game.call("open_levels_overlay", false)
	game.set_anchors_preset(Control.PRESET_TOP_LEFT)
	game.size = Vector2(1080, 1920)
	await scene_tree.process_frame
	await scene_tree.process_frame
	assert_eq(
		int(level_map.call("get_column_count")),
		1,
		"Em portrait o Mapa de Fases deve usar 1 card por linha.",
	)
	assert_true(game.handle_back_request(), "Voltar no mapa aberto da partida fecha o mapa.")
	assert_false(bool(game.call("is_levels_map_open")))

	scene_tree.root.remove_child(game)
	game.free()
	save_manager.free()
	await scene_tree.process_frame
	_cleanup()


func _cleanup() -> void:
	if FileAccess.file_exists(TEST_SAVE_PATH):
		var err: Error = DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE_PATH))
		assert_eq(err, OK)

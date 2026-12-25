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


func test_klotski_drag_release_animates_from_release_offset_and_ignores_duplicate_touch() -> void:
	_cleanup()
	var save_manager: SaveManagerService = SaveManagerService.new()
	save_manager.save_file_path = TEST_SAVE_PATH
	save_manager.load_data()

	var game: GameModule = GAME_SCENE.instantiate() as GameModule
	assert_not_null(game)
	game.call("set_animations_enabled", true)
	game.call("set_save_manager", save_manager)
	scene_tree.root.add_child(game)
	game.set_anchors_preset(Control.PRESET_TOP_LEFT)
	game.size = Vector2(1080, 1920)
	game.setup_session(
		(
			GameSessionConfig
			. create("klotski", CoreTypes.GameMode.SOLO, CoreTypes.Difficulty.EASY)
			. with_launch_intent(CoreTypes.LaunchIntent.NEW_GAME)
		)
	)
	game.call("start_new_game", "easy_01_abertura")
	await scene_tree.process_frame
	await scene_tree.process_frame

	var board: Control = game.find_child("KlotskiBoard", true, false) as Control
	assert_not_null(board)
	var session: RefCounted = game.call("get_session") as RefCounted
	assert_not_null(session)
	var state: RefCounted = session.get("state") as RefCounted
	assert_not_null(state)

	var piece_id: int = int(state.call("get_piece_id_at", 0, 2))
	assert_true(piece_id >= 0, "Deve haver uma peça simples em (0, 2).")
	var c02: Vector2 = board.call("cell_center", 0, 2) as Vector2
	var c03: Vector2 = board.call("cell_center", 0, 3) as Vector2
	var cell_size: float = c03.y - c02.y

	# Cenário 1: arraste parcial de 70% de (0, 2) para (0, 3).
	_send_mouse_drag(board, c02, c02 + Vector2(0.0, cell_size * 0.7))
	assert_eq(int(session.get("moves_count")), 1)
	assert_eq(int(board.get("_anim_piece_id")), piece_id)
	var partial_offset: Vector2 = board.get("_anim_offset_cells") as Vector2
	assert_true(
		absf(partial_offset.y - (-0.3)) < 0.05,
		"Arraste parcial deve animar apenas o restante (-0.3), obtido: %s" % partial_offset,
	)

	# Cenário 2: arraste completo de 100% de volta para (0, 2) sem tween residual.
	_send_mouse_drag(board, c03, c02)
	assert_eq(int(session.get("moves_count")), 2)
	assert_eq(int(board.get("_anim_piece_id")), -1)
	var full_offset: Vector2 = board.get("_anim_offset_cells") as Vector2
	assert_true(full_offset.length() < 0.001, "Arraste completo não deve criar pulo/tween.")

	# Cenário 3: arraste curto (20%) cancelado volta suavemente a partir de 0.2.
	_send_mouse_drag(board, c02, c02 + Vector2(0.0, cell_size * 0.2))
	assert_eq(int(session.get("moves_count")), 2)
	assert_eq(int(board.get("_anim_piece_id")), piece_id)
	var cancel_offset: Vector2 = board.get("_anim_offset_cells") as Vector2
	assert_true(
		absf(cancel_offset.y - 0.2) < 0.05,
		"Arraste cancelado deve retornar suavemente de 0.2, obtido: %s" % cancel_offset,
	)

	# Cenário 4: Tap-to-Move com eventos duplicados Android (ScreenTouch + MouseButton).
	_send_touch_and_mouse_tap(board, c02)
	assert_eq(int(board.call("get_selected_piece_id")), piece_id)
	_send_touch_and_mouse_tap(board, c03)
	assert_eq(int(session.get("moves_count")), 3)
	assert_eq(
		int(board.call("get_selected_piece_id")),
		-1,
		"Toque duplicado não deve re-selecionar a peça após Tap-to-Move.",
	)

	scene_tree.root.remove_child(game)
	game.free()
	save_manager.free()
	await scene_tree.process_frame
	_cleanup()


func _send_mouse_drag(board: Control, from_pos: Vector2, to_pos: Vector2) -> void:
	var down_evt: InputEventMouseButton = InputEventMouseButton.new()
	down_evt.button_index = MOUSE_BUTTON_LEFT
	down_evt.pressed = true
	down_evt.position = from_pos
	var move_evt: InputEventMouseMotion = InputEventMouseMotion.new()
	move_evt.position = to_pos
	var up_evt: InputEventMouseButton = InputEventMouseButton.new()
	up_evt.button_index = MOUSE_BUTTON_LEFT
	up_evt.pressed = false
	up_evt.position = to_pos
	board.call("_gui_input", down_evt)
	board.call("_gui_input", move_evt)
	board.call("_gui_input", up_evt)


func _send_touch_and_mouse_tap(board: Control, pos: Vector2) -> void:
	var touch_down: InputEventScreenTouch = InputEventScreenTouch.new()
	touch_down.pressed = true
	touch_down.position = pos
	var mouse_down: InputEventMouseButton = InputEventMouseButton.new()
	mouse_down.button_index = MOUSE_BUTTON_LEFT
	mouse_down.pressed = true
	mouse_down.position = pos
	var touch_up: InputEventScreenTouch = InputEventScreenTouch.new()
	touch_up.pressed = false
	touch_up.position = pos
	var mouse_up: InputEventMouseButton = InputEventMouseButton.new()
	mouse_up.button_index = MOUSE_BUTTON_LEFT
	mouse_up.pressed = false
	mouse_up.position = pos
	board.call("_gui_input", touch_down)
	board.call("_gui_input", mouse_down)
	board.call("_gui_input", touch_up)
	board.call("_gui_input", mouse_up)


func _cleanup() -> void:
	if FileAccess.file_exists(TEST_SAVE_PATH):
		var err: Error = DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE_PATH))
		assert_eq(err, OK)

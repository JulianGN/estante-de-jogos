extends TestCase

const GAME_SCENE: PackedScene = preload("res://games/pipes/ui/PipesGame.tscn")
const TEST_SAVE_PATH: String = "user://test_pipes_ui_save.json"


func test_pipes_ui_level_map_complete_modal_and_coach_sandbox() -> void:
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
			. create("pipes", CoreTypes.GameMode.SOLO, CoreTypes.Difficulty.EASY)
			. with_launch_intent(CoreTypes.LaunchIntent.NEW_GAME)
		)
	)
	await scene_tree.process_frame

	# Abre direto no Mapa de Fases na entrada de novo jogo.
	assert_true(bool(game.call("is_levels_map_open")), "Aqueduto deve abrir no Mapa de Fases.")
	var exit_calls: Array[int] = [0]
	game.exit_requested.connect(func() -> void: exit_calls[0] += 1)
	assert_true(game.handle_back_request())
	assert_eq(exit_calls[0], 1, "Voltar no mapa inicial deve sair para a Estante.")

	var finished: Array[GameResult] = []
	game.game_finished.connect(func(res: GameResult) -> void: finished.append(res))

	# Testa Coach Mode em sandbox: resolve a fase inteira sem salvar nem emitir resultado.
	var tour: GuidedTourOverlay = (
		game.find_child("GuidedTourOverlay", true, false) as GuidedTourOverlay
	)
	assert_not_null(tour)
	game.call("start_coach_mode")
	assert_true(tour.is_coach_active())
	var guard: int = 0
	while not bool(game.call("get_session").call("is_won")) and guard < 80:
		tour.coach_apply_requested.emit()
		guard += 1
	assert_true(bool(game.call("get_session").call("is_won")))
	assert_true(finished.is_empty(), "Coach Mode não deve emitir game_finished.")
	assert_true(tour.is_tour_completed())
	tour.exit_coach()
	assert_false(tour.is_coach_active())
	assert_false(bool(game.call("get_session").call("is_won")))

	# Resolve de verdade a primeira fase e verifica o modal de conclusão.
	game.call("start_new_game", "easy_01_nascente")
	assert_false(bool(game.call("is_levels_map_open")))
	guard = 0
	while not bool(game.call("get_session").call("is_won")) and guard < 80:
		var h: Dictionary = game.call("get_session").call("compute_hint", false)
		game.call("_on_board_cell_tapped", int(h["cell_idx"]))
		guard += 1
	await scene_tree.process_frame
	assert_eq(finished.size(), 1)
	assert_eq(finished[0].outcome, CoreTypes.MatchOutcome.WIN)
	assert_true(bool(game.call("is_complete_overlay_open")))
	assert_true(bool(game.call("is_next_level_button_visible")))

	# Garante que o botão Reiniciar usa fundo claro (não PrimaryButton).
	var restart_btn: Button = game.find_child("RestartButton", true, false) as Button
	assert_not_null(restart_btn)
	assert_ne(restart_btn.theme_type_variation, &"PrimaryButton")

	# Testa botão Tentar novamente (Repetir) no modal de conclusão.
	game.call("_on_complete_retry_pressed")
	await scene_tree.process_frame
	assert_false(bool(game.call("is_complete_overlay_open")))
	assert_eq(str(game.call("get_session").level_id), "easy_01_nascente")
	assert_eq(int(game.call("get_session").moves_count), 0)

	# Testa botão Sair do topo com o modal de conclusão aberto -> sai direto para a Estante.
	game.call("_show_level_complete_overlay", 5, 5, true, "easy_02_ramo")
	var exit_btn: Button = game.find_child("ExitButton", true, false) as Button
	assert_not_null(exit_btn)
	var before_exit_count: int = exit_calls[0]
	exit_btn.pressed.emit()
	assert_eq(
		exit_calls[0],
		before_exit_count + 1,
		"Sair no topo com modal de conclusão aberto deve ir direto para a Estante.",
	)

	# Avança para a segunda fase.
	game.call("_show_level_complete_overlay", 5, 5, true, "easy_02_ramo")
	game.call("_on_complete_next_pressed")
	await scene_tree.process_frame
	assert_eq(str(game.call("get_session").level_id), "easy_02_ramo")

	# Na última fase, oculta o botão Próxima fase.
	game.call("_show_level_complete_overlay", 20, 20, true, "")
	assert_false(bool(game.call("is_next_level_button_visible")))
	game.call("_on_complete_levels_pressed")
	assert_true(bool(game.call("is_levels_map_open")))

	var level_map: Control = game.call("get_levels_map") as Control
	assert_eq(int(level_map.call("get_completed_count")), 1)
	assert_eq(int(level_map.call("get_perfect_count")), 1)
	assert_true(bool(level_map.call("is_level_completed", "easy_01_nascente")))

	game.set_anchors_preset(Control.PRESET_TOP_LEFT)
	game.size = Vector2(1080, 1920)
	await scene_tree.process_frame
	await scene_tree.process_frame
	assert_eq(int(level_map.call("get_column_count")), 1)

	scene_tree.root.remove_child(game)
	game.free()
	save_manager.free()
	await scene_tree.process_frame
	_cleanup()


func test_pipes_touch_and_emulated_mouse_rotates_only_once() -> void:
	_cleanup()
	var save_manager: SaveManagerService = SaveManagerService.new()
	save_manager.save_file_path = TEST_SAVE_PATH
	save_manager.load_data()

	var game: GameModule = GAME_SCENE.instantiate() as GameModule
	assert_not_null(game)
	game.call("set_animations_enabled", false)
	game.call("set_save_manager", save_manager)
	scene_tree.root.add_child(game)
	game.set_anchors_preset(Control.PRESET_TOP_LEFT)
	game.size = Vector2(1080, 1920)
	game.setup_session(
		(
			GameSessionConfig
			. create("pipes", CoreTypes.GameMode.SOLO, CoreTypes.Difficulty.EASY)
			. with_launch_intent(CoreTypes.LaunchIntent.NEW_GAME)
		)
	)
	game.call("start_new_game", "easy_01_nascente")
	await scene_tree.process_frame
	await scene_tree.process_frame

	var board: Control = game.find_child("PipesBoard", true, false) as Control
	assert_not_null(board)
	var session: RefCounted = game.call("get_session") as RefCounted
	assert_not_null(session)
	var state: RefCounted = session.get("state") as RefCounted
	assert_not_null(state)

	var hint: Dictionary = session.call("compute_hint", false) as Dictionary
	assert_true(bool(hint.get("found", false)))
	var cell_idx: int = int(hint["cell_idx"])
	var tap_pos: Vector2 = board.call("cell_to_local_center", cell_idx) as Vector2
	assert_eq(int(board.call("pos_to_cell_idx", tap_pos)), cell_idx)

	var before_rotations: PackedInt32Array = state.get("rotations") as PackedInt32Array
	var before_rot: int = int(before_rotations[cell_idx])
	assert_eq(int(session.get("moves_count")), 0)

	# Simula um toque no Android: InputEventScreenTouch + InputEventMouseButton emulado.
	var touch_evt: InputEventScreenTouch = InputEventScreenTouch.new()
	touch_evt.pressed = true
	touch_evt.position = tap_pos
	var mouse_evt: InputEventMouseButton = InputEventMouseButton.new()
	mouse_evt.button_index = MOUSE_BUTTON_LEFT
	mouse_evt.pressed = true
	mouse_evt.position = tap_pos

	board.call("_gui_input", touch_evt)
	board.call("_gui_input", mouse_evt)

	var after_rotations: PackedInt32Array = state.get("rotations") as PackedInt32Array
	var after_rot: int = int(after_rotations[cell_idx])
	assert_eq(
		int(session.get("moves_count")),
		1,
		"Toque acompanhado de mouse emulado deve contar apenas 1 giro.",
	)
	assert_eq(
		after_rot,
		posmod(before_rot + 1, 4),
		"Toque acompanhado de mouse emulado deve girar apenas 90 graus.",
	)

	# Um segundo toque deve girar novamente exatamente 1 vez (total 2 giros).
	board.call("_gui_input", touch_evt)
	board.call("_gui_input", mouse_evt)
	var second_rotations: PackedInt32Array = state.get("rotations") as PackedInt32Array
	var second_rot: int = int(second_rotations[cell_idx])
	assert_eq(int(session.get("moves_count")), 2)
	assert_eq(second_rot, posmod(before_rot + 2, 4))

	scene_tree.root.remove_child(game)
	game.free()
	save_manager.free()
	await scene_tree.process_frame
	_cleanup()


func _cleanup() -> void:
	if FileAccess.file_exists(TEST_SAVE_PATH):
		var err: Error = DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE_PATH))
		assert_eq(err, OK)

extends TestCase

const SUDOKU_SCENE: PackedScene = preload("res://games/sudoku/ui/SudokuGame.tscn")
const Types = preload("res://games/sudoku/logic/SudokuTypes.gd")
const Generator = preload("res://games/sudoku/logic/SudokuGenerator.gd")
const SessionScript = preload("res://games/sudoku/logic/SudokuSession.gd")
const TEST_RESUME_SAVE_PATH: String = "user://test_sudoku_resume_save.json"


func test_sudoku_ui_interactions_notes_hint_and_win() -> void:
	var game: GameModule = SUDOKU_SCENE.instantiate() as GameModule
	assert_not_null(game)
	game.call("set_animations_enabled", false)
	game.call("set_skip_saved_prompt_for_test", true)
	var config: GameSessionConfig = GameSessionConfig.create(
		"sudoku", CoreTypes.GameMode.SOLO, CoreTypes.Difficulty.EASY
	)
	game.setup_session(config)
	scene_tree.root.add_child(game)
	await scene_tree.process_frame

	var generated: Dictionary = Generator.generate(CoreTypes.Difficulty.EASY, 5150)
	var session: SessionScript = SessionScript.create_from_generated(generated, 3)
	game.call("load_session_for_testing", session)
	await scene_tree.process_frame

	var board: Control = game.find_child("SudokuBoard", true, false) as Control
	var keypad: Control = game.find_child("SudokuKeypad", true, false) as Control
	assert_not_null(board)
	assert_not_null(keypad)

	var undo_btn: Button = keypad.call("get_undo_button") as Button
	var erase_btn: Button = keypad.call("get_erase_button") as Button
	var notes_btn: Button = keypad.call("get_notes_button") as Button
	var hint_btn: Button = keypad.call("get_hint_button") as Button
	assert_not_null(undo_btn)
	assert_not_null(erase_btn)
	assert_not_null(notes_btn)
	assert_not_null(hint_btn)
	assert_true(undo_btn.custom_minimum_size.y >= 104.0)
	assert_eq(hint_btn.theme_type_variation, &"PrimaryButton")
	for action_btn: Button in [undo_btn, erase_btn, notes_btn, hint_btn]:
		assert_false(
			action_btn.has_theme_stylebox_override("normal"),
			"Botões do Sudoku devem herdar estante_theme.tres sem stylebox override.",
		)
	for d: int in range(1, Types.SIZE + 1):
		var digit_btn: Button = keypad.call("get_digit_button", d) as Button
		assert_not_null(digit_btn)
		assert_true(digit_btn.custom_minimum_size.y >= 140.0)
		assert_false(
			digit_btn.has_theme_stylebox_override("normal"),
			"Botão de dígito %d deve herdar estante_theme.tres sem stylebox override." % d,
		)

	# Hit-test cobre todas as 81 células
	var seen_cells: Dictionary = {}
	for i in range(Types.CELLS):
		var rect: Rect2 = board.call("get_cell_rect", i) as Rect2
		var hit: int = int(board.call("hit_test_cell", rect.get_center()))
		assert_eq(hit, i)
		seen_cells[hit] = true
	assert_eq(seen_cells.size(), Types.CELLS)

	var finished_results: Array[GameResult] = []
	var fin_err: Error = game.game_finished.connect(
		func(res: GameResult) -> void: finished_results.append(res)
	)
	assert_eq(fin_err, OK)

	# Encontra duas células vazias para testar notas, erro, undo e vitória
	var empties: PackedInt32Array = PackedInt32Array()
	for i in range(Types.CELLS):
		if session.puzzle[i] == 0:
			empties.append(i)
	assert_true(empties.size() >= 2)

	var first: int = empties[0]
	game.call("tap_cell", first)
	assert_eq(int(game.call("get_selected_cell")), first)

	# Modo notas
	game.call("toggle_notes", true)
	assert_true(bool(game.call("is_notes_mode")))
	assert_eq(notes_btn.theme_type_variation, &"PrimaryButton")
	assert_false(notes_btn.has_theme_stylebox_override("normal"))
	game.call("press_digit", 1)
	assert_true((session.notes[first] & Types.bit(1)) != 0)
	game.call("toggle_notes", false)
	assert_eq(notes_btn.theme_type_variation, &"")
	assert_false(notes_btn.has_theme_stylebox_override("normal"))

	# Jogada errada + desfazer
	var wrong: int = 1 if session.solution[first] != 1 else 2
	game.call("press_digit", wrong)
	assert_eq(int(session.mistakes), 1)
	assert_true(session.is_wrong(first))
	game.call("press_undo")
	assert_eq(int(session.values[first]), 0)

	# Dica explicada
	game.call("press_hint")
	assert_eq(int(session.hints_used), 1)
	assert_false(str(game.call("get_info_text")).is_empty())

	# Completa as restantes pela interface
	for i in range(Types.CELLS):
		if session.values[i] != session.solution[i]:
			game.call("tap_cell", i)
			game.call("press_digit", session.solution[i])
	await scene_tree.process_frame

	assert_true(session.is_won())
	assert_eq(finished_results.size(), 1)
	var res: GameResult = finished_results[0]
	assert_eq(res.game_id, "sudoku")
	assert_eq(res.mode, CoreTypes.GameMode.SOLO)
	assert_eq(res.outcome, CoreTypes.MatchOutcome.WIN)
	assert_true(res.timed)

	scene_tree.root.remove_child(game)
	game.free()
	await scene_tree.process_frame


func test_sudoku_ui_autosave_requires_progress_and_launch_intents() -> void:
	_cleanup_resume_save()
	var save_manager: SaveManagerService = SaveManagerService.new()
	save_manager.save_file_path = TEST_RESUME_SAVE_PATH
	save_manager.load_data()

	var game: GameModule = SUDOKU_SCENE.instantiate() as GameModule
	game.call("set_animations_enabled", false)
	game.call("set_save_manager", save_manager)
	scene_tree.root.add_child(game)
	game.setup_session(
		GameSessionConfig.create("sudoku", CoreTypes.GameMode.SOLO, CoreTypes.Difficulty.EASY)
	)
	await scene_tree.process_frame
	game.call("start_new_game_sync", 6060)
	await scene_tree.process_frame

	# Sem jogadas, não deve criar pendência
	var empty_matches: Dictionary = (
		save_manager.get_game_custom_data("sudoku").get("active_matches", {}) as Dictionary
	)
	assert_true(empty_matches.is_empty())

	var session: SessionScript = game.call("get_session") as SessionScript
	var target: int = -1
	for i: int in range(Types.CELLS):
		if session.puzzle[i] == 0:
			target = i
			break
	assert_true(target >= 0)
	game.call("tap_cell", target)
	game.call("press_digit", session.solution[target])

	var saved_matches: Dictionary = (
		save_manager.get_game_custom_data("sudoku").get("active_matches", {}) as Dictionary
	)
	assert_true(saved_matches.has("easy"))
	assert_false((saved_matches["easy"] as Dictionary).get("hub_summary", "").is_empty())

	scene_tree.root.remove_child(game)
	game.free()
	await scene_tree.process_frame

	# LaunchIntent.RESUME abre a partida salva direto sem exibir ResumeOverlay
	var resumed_game: GameModule = SUDOKU_SCENE.instantiate() as GameModule
	resumed_game.call("set_animations_enabled", false)
	resumed_game.call("set_save_manager", save_manager)
	scene_tree.root.add_child(resumed_game)
	resumed_game.setup_session(
		(
			GameSessionConfig
			. create("sudoku", CoreTypes.GameMode.SOLO, CoreTypes.Difficulty.EASY)
			. with_launch_intent(CoreTypes.LaunchIntent.RESUME)
		)
	)
	await scene_tree.process_frame
	assert_false(bool(resumed_game.call("is_resume_overlay_open")))
	var restored: SessionScript = resumed_game.call("get_session") as SessionScript
	assert_not_null(restored)
	assert_eq(restored.values[target], session.solution[target])

	scene_tree.root.remove_child(resumed_game)
	resumed_game.free()
	await scene_tree.process_frame

	# LaunchIntent.NEW_GAME limpa o save pendente antes de iniciar nova partida
	var new_game: GameModule = SUDOKU_SCENE.instantiate() as GameModule
	new_game.call("set_animations_enabled", false)
	new_game.call("set_save_manager", save_manager)
	scene_tree.root.add_child(new_game)
	new_game.setup_session(
		(
			GameSessionConfig
			. create("sudoku", CoreTypes.GameMode.SOLO, CoreTypes.Difficulty.EASY)
			. with_launch_intent(CoreTypes.LaunchIntent.NEW_GAME)
		)
	)
	await scene_tree.process_frame
	assert_false(bool(new_game.call("is_resume_overlay_open")))
	var cleared_matches: Dictionary = (
		save_manager.get_game_custom_data("sudoku").get("active_matches", {}) as Dictionary
	)
	assert_false(cleared_matches.has("easy"))

	scene_tree.root.remove_child(new_game)
	new_game.free()
	save_manager.free()
	await scene_tree.process_frame
	_cleanup_resume_save()


func test_sudoku_ui_help_legend_confirm_restart_and_collapse() -> void:
	var game: GameModule = SUDOKU_SCENE.instantiate() as GameModule
	game.call("set_animations_enabled", false)
	game.call("set_skip_saved_prompt_for_test", true)
	scene_tree.root.add_child(game)
	game.setup_session(
		GameSessionConfig.create("sudoku", CoreTypes.GameMode.SOLO, CoreTypes.Difficulty.EASY)
	)
	await scene_tree.process_frame
	game.call("start_new_game_sync", 42)
	await scene_tree.process_frame

	var help: HelpModal = game.find_child("HelpModal", true, false) as HelpModal
	var confirm: ConfirmModal = game.find_child("ConfirmModal", true, false) as ConfirmModal
	var hud: BaseGameHUD = game.find_child("BaseGameHUD", true, false) as BaseGameHUD
	assert_not_null(help)
	assert_not_null(confirm)
	assert_eq(help.get_icon_legend_count(), 8)

	game.call("open_help")
	assert_true(help.is_open())
	assert_true(game.handle_back_request())
	assert_false(help.is_open())

	game.call("open_restart_confirmation")
	assert_true(confirm.is_open())
	assert_true(game.handle_back_request())
	assert_false(confirm.is_open())

	hud.set_header_collapsed(true)
	assert_true(hud.is_header_collapsed())
	hud.set_header_collapsed(false)
	assert_false(hud.is_header_collapsed())

	scene_tree.root.remove_child(game)
	game.free()
	await scene_tree.process_frame


func _cleanup_resume_save() -> void:
	if FileAccess.file_exists(TEST_RESUME_SAVE_PATH):
		var err: Error = DirAccess.remove_absolute(
			ProjectSettings.globalize_path(TEST_RESUME_SAVE_PATH)
		)
		assert_eq(err, OK)

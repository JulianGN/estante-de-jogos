extends TestCase

const KENKEN_SCENE: PackedScene = preload("res://games/kenken/ui/KenKenGame.tscn")
const SessionScript = preload("res://games/kenken/logic/KenKenSession.gd")
const TEST_SAVE_PATH: String = "user://test_kenken_resume_save.json"


func test_kenken_ui_input_hint_undo_and_win() -> void:
	var game: GameModule = KENKEN_SCENE.instantiate() as GameModule
	assert_not_null(game)
	game.call("set_animations_enabled", false)
	game.call("set_skip_saved_prompt_for_test", true)
	game.setup_session(
		GameSessionConfig.create("kenken", CoreTypes.GameMode.SOLO, CoreTypes.Difficulty.EASY)
	)
	scene_tree.root.add_child(game)
	await scene_tree.process_frame
	game.call("start_new_game", 101, true)
	await scene_tree.process_frame

	var session: SessionScript = game.call("get_session") as SessionScript
	assert_not_null(session)
	var board: Control = game.find_child("KenKenBoard", true, false) as Control
	assert_not_null(board)
	var cell_rect: Rect2 = board.call("get_cell_rect", 0) as Rect2
	assert_eq(int(board.call("hit_test_cell", cell_rect.get_center())), 0)

	# Digita errado e depois desfaz
	var wrong: int = 1 if session.puzzle.solution[0] != 1 else 2
	game.call("select_cell", 0)
	assert_true(bool(game.call("press_digit", wrong)))
	assert_eq(str(game.call("get_mistakes_text")), "1/3")
	game.call("press_undo")
	assert_eq(session.values[0], 0)

	# Conclui por dicas e verifica GameResult
	var results: Array[GameResult] = []
	var err: Error = game.game_finished.connect(func(r: GameResult) -> void: results.append(r))
	assert_eq(err, OK)
	var safety: int = 0
	while not session.is_won() and safety < 25:
		game.call("press_hint")
		safety += 1
	assert_true(session.is_won())
	assert_eq(results.size(), 1)
	assert_eq(results[0].game_id, "kenken")
	assert_eq(results[0].outcome, CoreTypes.MatchOutcome.WIN)
	assert_true(results[0].timed)

	scene_tree.root.remove_child(game)
	game.free()
	await scene_tree.process_frame


func test_kenken_ui_autosave_and_resume() -> void:
	_cleanup_save()
	var save_manager: SaveManagerService = SaveManagerService.new()
	save_manager.save_file_path = TEST_SAVE_PATH
	save_manager.load_data()

	var game: GameModule = KENKEN_SCENE.instantiate() as GameModule
	game.call("set_animations_enabled", false)
	game.call("set_save_manager", save_manager)
	scene_tree.root.add_child(game)
	game.setup_session(
		GameSessionConfig.create("kenken", CoreTypes.GameMode.SOLO, CoreTypes.Difficulty.MEDIUM)
	)
	await scene_tree.process_frame
	game.call("start_new_game", 202, true)
	await scene_tree.process_frame

	var session: SessionScript = game.call("get_session") as SessionScript
	game.call("select_cell", 0)
	assert_true(bool(game.call("press_digit", session.puzzle.solution[0])))
	var matches: Dictionary = (
		save_manager.get_game_custom_data("kenken").get("active_matches", {}) as Dictionary
	)
	assert_true(matches.has("medium"))

	scene_tree.root.remove_child(game)
	game.free()
	await scene_tree.process_frame

	var resumed: GameModule = KENKEN_SCENE.instantiate() as GameModule
	resumed.call("set_animations_enabled", false)
	resumed.call("set_save_manager", save_manager)
	scene_tree.root.add_child(resumed)
	resumed.setup_session(
		(
			GameSessionConfig
			. create("kenken", CoreTypes.GameMode.SOLO, CoreTypes.Difficulty.MEDIUM)
			. with_launch_intent(CoreTypes.LaunchIntent.RESUME)
		)
	)
	await scene_tree.process_frame
	assert_false(bool(resumed.call("is_resume_overlay_open")))
	var r_session: SessionScript = resumed.call("get_session") as SessionScript
	assert_eq(r_session.filled_correct_count(), 1)

	scene_tree.root.remove_child(resumed)
	resumed.free()
	save_manager.free()
	await scene_tree.process_frame
	_cleanup_save()


func test_kenken_ui_help_legend_and_collapsible_header() -> void:
	var game: GameModule = KENKEN_SCENE.instantiate() as GameModule
	game.call("set_animations_enabled", false)
	game.call("set_skip_saved_prompt_for_test", true)
	scene_tree.root.add_child(game)
	game.setup_session(
		GameSessionConfig.create("kenken", CoreTypes.GameMode.SOLO, CoreTypes.Difficulty.EASY)
	)
	await scene_tree.process_frame

	var help: HelpModal = game.find_child("HelpModal", true, false) as HelpModal
	var hud: BaseGameHUD = game.find_child("BaseGameHUD", true, false) as BaseGameHUD
	assert_not_null(help)
	assert_eq(help.get_icon_legend_count(), 7)

	game.call("open_help")
	assert_true(help.is_open())
	assert_true(game.handle_back_request())
	assert_false(help.is_open())

	hud.set_header_collapsed(true)
	assert_true(hud.is_header_collapsed())
	hud.set_header_collapsed(false)
	assert_false(hud.is_header_collapsed())

	scene_tree.root.remove_child(game)
	game.free()
	await scene_tree.process_frame


func _cleanup_save() -> void:
	if FileAccess.file_exists(TEST_SAVE_PATH):
		var err: Error = DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE_PATH))
		assert_eq(err, OK)

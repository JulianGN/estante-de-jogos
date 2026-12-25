extends TestCase

const SCENE: PackedScene = preload("res://games/math_solitaire/ui/MathSolitaireGame.tscn")
const Types = preload("res://games/math_solitaire/logic/MathSolitaireTypes.gd")
const SessionScript = preload("res://games/math_solitaire/logic/MathSolitaireSession.gd")
const TEST_SAVE_PATH: String = "user://test_math_solitaire_ui_save.json"


func test_ui_hit_test_draw_undo_hint_and_autocomplete_win() -> void:
	var game: GameModule = SCENE.instantiate() as GameModule
	assert_not_null(game)
	game.call("set_animations_enabled", false)
	game.call("set_skip_saved_prompt_for_test", true)
	game.setup_session(
		GameSessionConfig.create(
			"math_solitaire", CoreTypes.GameMode.SOLO, CoreTypes.Difficulty.EASY
		)
	)
	scene_tree.root.add_child(game)
	await scene_tree.process_frame

	var board: Control = game.find_child("MathSolitaireBoard", true, false) as Control
	assert_not_null(board)
	var stock_rect: Rect2 = board.call("get_stock_rect") as Rect2
	var waste_rect: Rect2 = board.call("get_waste_top_rect") as Rect2
	assert_true(
		stock_rect.position.x > waste_rect.position.x,
		"Monte deve ficar à direita do descarte na bandeja inferior.",
	)
	assert_true(
		stock_rect.size.y >= stock_rect.size.x,
		"Cartas devem manter proporção vertical confortável.",
	)
	var tab_rect: Rect2 = board.call("get_tableau_card_rect", 0, 0) as Rect2
	assert_true(
		tab_rect.size.y > tab_rect.size.x,
		"Cartas do tableau devem ter altura maior que a largura.",
	)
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

	# Mesa pronta para autocompletar
	var finished_results: Array[GameResult] = []
	var err: Error = game.game_finished.connect(
		func(res: GameResult) -> void: finished_results.append(res)
	)
	assert_eq(err, OK)

	var near_win: RefCounted = _build_near_win_session(CoreTypes.Difficulty.EASY, 0)
	game.call("load_session_for_testing", near_win)
	await scene_tree.process_frame
	game.call("press_auto_complete")
	await scene_tree.process_frame

	assert_true(bool(near_win.call("is_won")))
	assert_eq(str(game.call("get_groups_text")), "1/1")
	assert_eq(finished_results.size(), 1)
	assert_eq(finished_results[0].game_id, "math_solitaire")
	assert_eq(finished_results[0].outcome, CoreTypes.MatchOutcome.WIN)
	assert_true(finished_results[0].timed)
	assert_false(finished_results[0].record_special_win)

	scene_tree.root.remove_child(game)
	game.free()
	await scene_tree.process_frame


func test_ui_hard_loss_autosave_resume_and_coach_sandbox() -> void:
	_cleanup_save()
	var save_manager: SaveManagerService = SaveManagerService.new()
	save_manager.save_file_path = TEST_SAVE_PATH
	save_manager.load_data()

	var game: GameModule = SCENE.instantiate() as GameModule
	game.call("set_animations_enabled", false)
	game.call("set_save_manager", save_manager)
	scene_tree.root.add_child(game)
	game.setup_session(
		GameSessionConfig.create(
			"math_solitaire", CoreTypes.GameMode.SOLO, CoreTypes.Difficulty.HARD
		)
	)
	await scene_tree.process_frame
	game.call("start_new_game", 2026)
	await scene_tree.process_frame

	assert_true(bool(game.call("trigger_stock_draw")))
	var saved_matches: Dictionary = (
		save_manager.get_game_custom_data("math_solitaire").get("active_matches", {}) as Dictionary
	)
	assert_true(saved_matches.has("hard"))

	# Retomada via LaunchIntent.RESUME
	scene_tree.root.remove_child(game)
	game.free()
	await scene_tree.process_frame

	var resumed: GameModule = SCENE.instantiate() as GameModule
	resumed.call("set_animations_enabled", false)
	resumed.call("set_save_manager", save_manager)
	scene_tree.root.add_child(resumed)
	resumed.setup_session(
		(
			GameSessionConfig
			. create("math_solitaire", CoreTypes.GameMode.SOLO, CoreTypes.Difficulty.HARD)
			. with_launch_intent(CoreTypes.LaunchIntent.RESUME)
		)
	)
	await scene_tree.process_frame
	assert_false(bool(resumed.call("is_resume_overlay_open")))
	assert_eq(str(resumed.call("get_moves_text")), "99/100")

	# Testa Coach em sandbox: não altera save nem emite game_finished
	var finished_results: Array[GameResult] = []
	var err: Error = resumed.game_finished.connect(
		func(res: GameResult) -> void: finished_results.append(res)
	)
	assert_eq(err, OK)

	var tour: GuidedTourOverlay = (
		resumed.find_child("GuidedTourOverlay", true, false) as GuidedTourOverlay
	)
	resumed.call("start_coach_mode")
	assert_true(tour.is_coach_active())
	tour.coach_apply_requested.emit()
	assert_true(finished_results.is_empty())
	tour.exit_coach()
	assert_false(tour.is_coach_active())
	assert_eq(str(resumed.call("get_moves_text")), "99/100")

	# Testa derrota ao esgotar o limite de jogadas no Difícil
	var near_loss: RefCounted = _build_near_win_session(CoreTypes.Difficulty.HARD, 1)
	resumed.call("load_session_for_testing", near_loss)
	await scene_tree.process_frame
	assert_true(bool(resumed.call("trigger_stock_draw")))
	assert_true(bool(near_loss.call("is_lost")))
	assert_eq(finished_results.size(), 1)
	assert_eq(finished_results[0].outcome, CoreTypes.MatchOutcome.LOSS)
	assert_false(finished_results[0].timed)

	scene_tree.root.remove_child(resumed)
	resumed.free()
	save_manager.free()
	await scene_tree.process_frame
	_cleanup_save()


func _build_near_win_session(diff: CoreTypes.Difficulty, move_limit: int) -> RefCounted:
	var cards: Dictionary = {
		0: Types.make_card(0, Types.CardKind.ANSWER, 10, "= 10", Types.Op.NONE),
		1: Types.make_card(1, Types.CardKind.EQUATION, 10, "6 + 4", Types.Op.ADD),
		2: Types.make_card(2, Types.CardKind.EQUATION, 10, "15 − 5", Types.Op.SUB),
	}
	return (
		SessionScript
		. from_dict(
			{
				"difficulty": CoreTypes.difficulty_to_key(diff),
				"seed_value": 1,
				"group_count": 1,
				"equations_per_group": 2,
				"foundation_slot_count": 3,
				"move_limit": move_limit,
				"cards_by_id": cards,
				"foundations": [{"target_value": 10, "answer_id": 0, "equation_ids": [1]}, {}, {}],
				"completed_targets": [],
				"tableau": [[2], [], [], []],
				"face_up_from": [0, 0, 0, 0],
				"stock": [2],
				"waste": [],
				"moves_count": 0,
				"score": 0,
				"elapsed_seconds": 0,
				"hints_used": 0,
				"won": false,
				"lost": false,
			}
		)
	)


func _cleanup_save() -> void:
	if FileAccess.file_exists(TEST_SAVE_PATH):
		var err: Error = DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE_PATH))
		assert_eq(err, OK)

extends TestCase

const TEST_SAVE_PATH: String = "user://test_estante_save.json"


func test_save_manager_records_and_persists_isolated_stats() -> void:
	_cleanup_test_file()
	var manager: SaveManagerService = SaveManagerService.new()
	manager.save_file_path = TEST_SAVE_PATH
	manager.load_data()

	var initial: Dictionary = manager.get_game_stats("backgammon")
	assert_eq(int(initial["matches_played"]), 0)
	assert_eq(int(initial["wins"]), 0)

	assert_true(
		(
			manager
			. record_game_result(
				(
					GameResult
					. create(
						"backgammon",
						CoreTypes.GameMode.VS_AI,
						CoreTypes.MatchOutcome.WIN,
						CoreTypes.Difficulty.HARD,
						"Você",
						2,
						"Gammon",
					)
				)
			)
		)
	)
	assert_true(
		(
			manager
			. record_game_result(
				(
					GameResult
					. create(
						"backgammon",
						CoreTypes.GameMode.VS_AI,
						CoreTypes.MatchOutcome.WIN,
						CoreTypes.Difficulty.MEDIUM,
						"Você",
						1,
						"Simples",
					)
				)
			)
		)
	)
	assert_true(
		(
			manager
			. record_game_result(
				(
					GameResult
					. create(
						"backgammon",
						CoreTypes.GameMode.LOCAL_TWO_PLAYERS,
						CoreTypes.MatchOutcome.LOSS,
					)
				)
			)
		)
	)
	assert_true(
		(
			manager
			. record_game_result(
				(
					GameResult
					. create(
						"backgammon",
						CoreTypes.GameMode.LOCAL_TWO_PLAYERS,
						CoreTypes.MatchOutcome.DRAW,
					)
				)
			)
		)
	)
	assert_false(
		(
			manager
			. record_game_result(
				(
					GameResult
					. create(
						"backgammon",
						CoreTypes.GameMode.VS_AI,
						CoreTypes.MatchOutcome.ABORTED,
					)
				)
			)
		),
		"Partidas abortadas não devem ser contabilizadas.",
	)

	assert_eq(manager.set_game_custom_data("backgammon", {"board_theme": "walnut"}), OK)
	manager.set_setting("sfx_enabled", false)

	var reloaded: SaveManagerService = SaveManagerService.new()
	reloaded.save_file_path = TEST_SAVE_PATH
	reloaded.load_data()

	var stats: Dictionary = reloaded.get_game_stats("backgammon")
	assert_eq(int(stats["matches_played"]), 4)
	assert_eq(int(stats["wins"]), 2)
	assert_eq(int(stats["losses"]), 1)
	assert_eq(int(stats["draws"]), 1)
	assert_eq(int(stats["current_streak"]), 0)
	assert_eq(int(stats["best_streak"]), 2)

	var by_diff: Dictionary = stats["by_difficulty"] as Dictionary
	assert_eq(int((by_diff["hard"] as Dictionary)["wins"]), 1)
	assert_eq(int((by_diff["medium"] as Dictionary)["wins"]), 1)

	var special_wins: Dictionary = stats["special_wins"] as Dictionary
	assert_eq(int(special_wins["Gammon"]), 1)
	assert_eq(int(special_wins["Simples"]), 1)

	var bg_custom: Dictionary = reloaded.get_game_custom_data("backgammon")
	assert_eq(bg_custom.get("board_theme", ""), "walnut")
	assert_eq(reloaded.get_game_custom_data("chess").size(), 0)
	assert_false(bool(reloaded.get_setting("sfx_enabled", true)))

	manager.free()
	reloaded.free()
	_cleanup_test_file()


func test_compute_win_rate_and_reset_stats_isolation() -> void:
	_cleanup_test_file()
	assert_eq(SaveManagerService.compute_win_rate({}), 0)
	assert_eq(SaveManagerService.compute_win_rate({"matches_played": 4, "wins": 3}), 75)

	var manager: SaveManagerService = SaveManagerService.new()
	manager.save_file_path = TEST_SAVE_PATH
	manager.load_data()

	assert_true(
		manager.record_game_result(
			GameResult.create("backgammon", CoreTypes.GameMode.VS_AI, CoreTypes.MatchOutcome.WIN)
		)
	)
	assert_true(
		manager.record_game_result(
			GameResult.create("chess", CoreTypes.GameMode.VS_AI, CoreTypes.MatchOutcome.LOSS)
		)
	)
	assert_eq(manager.set_game_custom_data("backgammon", {"theme": "oak"}), OK)
	manager.set_setting("sfx_enabled", false)

	manager.reset_game_stats("backgammon")
	assert_eq(int(manager.get_game_stats("backgammon")["matches_played"]), 0)
	assert_eq(int(manager.get_game_stats("chess")["matches_played"]), 1)
	assert_eq(manager.get_game_custom_data("backgammon").get("theme", ""), "oak")

	manager.reset_all_stats()
	assert_eq(int(manager.get_game_stats("chess")["matches_played"]), 0)
	assert_eq(manager.get_game_custom_data("backgammon").get("theme", ""), "oak")
	assert_false(bool(manager.get_setting("sfx_enabled", true)))

	manager.free()
	_cleanup_test_file()


func test_pending_matches_discovery_sorting_and_filtering() -> void:
	_cleanup_test_file()
	var manager: SaveManagerService = SaveManagerService.new()
	manager.save_file_path = TEST_SAVE_PATH
	manager.load_data()

	var sudoku_meta: GameMetadata = GameCatalog.find_by_id("sudoku")
	assert_not_null(sudoku_meta)
	assert_false(manager.has_pending_matches(sudoku_meta))
	assert_true(manager.get_pending_matches(sudoku_meta).is_empty())

	var raw_custom: Dictionary = {
		"active_matches":
		{
			"easy":
			{
				"elapsed_seconds": 45,
				"saved_at": 100,
				"hub_summary": "Faltam 20",
			},
			"hard":
			{
				"elapsed_seconds": 120,
				"saved_at": 250,
				"hub_summary": "Faltam 40",
				"mode": "solo",
			},
			"invalid_key": {"elapsed_seconds": 10},
			"medium": {},
		},
	}
	assert_eq(manager.set_game_custom_data("sudoku", raw_custom), OK)
	assert_true(manager.has_pending_matches(sudoku_meta))

	var pending: Array[Dictionary] = manager.get_pending_matches(sudoku_meta)
	assert_eq(pending.size(), 2)
	assert_eq(int(pending[0]["difficulty"]), CoreTypes.Difficulty.HARD)
	assert_eq(int(pending[0]["elapsed_seconds"]), 120)
	assert_eq(str(pending[0]["summary"]), "Faltam 40")
	assert_eq(int(pending[0]["mode"]), CoreTypes.GameMode.SOLO)
	assert_eq(int(pending[1]["difficulty"]), CoreTypes.Difficulty.EASY)
	assert_eq(int(pending[1]["elapsed_seconds"]), 45)

	# Save legado sem saved_at nem mode ordena por dificuldade (EASY antes de MEDIUM)
	assert_eq(
		(
			manager
			. set_game_custom_data(
				"2048",
				{
					"active_matches":
					{
						"medium": {"elapsed_seconds": 30},
						"easy": {"elapsed_seconds": 15},
					},
				},
			)
		),
		OK,
	)
	var meta_2048: GameMetadata = GameCatalog.find_by_id("2048")
	var pending_2048: Array[Dictionary] = manager.get_pending_matches(meta_2048)
	assert_eq(pending_2048.size(), 2)
	assert_eq(int(pending_2048[0]["difficulty"]), CoreTypes.Difficulty.EASY)
	assert_eq(int(pending_2048[1]["difficulty"]), CoreTypes.Difficulty.MEDIUM)

	manager.free()
	_cleanup_test_file()


func test_forfeit_timed_metrics_and_legacy_v1_normalization() -> void:
	_cleanup_test_file()
	var manager: SaveManagerService = SaveManagerService.new()
	manager.save_file_path = TEST_SAVE_PATH
	manager.load_data()

	# 1ª vitória no Fácil: novo recorde sem anterior
	var win1: GameResult = (
		GameResult
		. create(
			"freecell",
			CoreTypes.GameMode.SOLO,
			CoreTypes.MatchOutcome.WIN,
			CoreTypes.Difficulty.EASY,
			"Você",
			1,
			"150 pts",
			120,
			{},
			true,
		)
		. with_record_special_win(false)
	)
	assert_true(manager.record_game_result(win1))
	assert_true(win1.is_new_best_time)
	assert_eq(win1.previous_best_time_seconds, 0)

	# 2ª vitória mais lenta no Fácil: não é recorde
	var win2: GameResult = (
		GameResult
		. create(
			"freecell",
			CoreTypes.GameMode.SOLO,
			CoreTypes.MatchOutcome.WIN,
			CoreTypes.Difficulty.EASY,
			"Você",
			1,
			"110 pts",
			180,
			{},
			true,
		)
		. with_record_special_win(false)
	)
	assert_true(manager.record_game_result(win2))
	assert_false(win2.is_new_best_time)
	assert_eq(win2.previous_best_time_seconds, 0)

	# Desistência no Fácil quebra sequência e entra em forfeits / matches_played
	var forfeit: GameResult = (
		GameResult
		. create(
			"freecell",
			CoreTypes.GameMode.SOLO,
			CoreTypes.MatchOutcome.FORFEIT,
			CoreTypes.Difficulty.EASY,
			"",
			1,
			"",
			40,
			{},
			false,
		)
	)
	assert_true(manager.record_game_result(forfeit))

	# 3ª vitória mais rápida no Fácil: novo recorde com anterior = 120
	var win3: GameResult = (
		GameResult
		. create(
			"freecell",
			CoreTypes.GameMode.SOLO,
			CoreTypes.MatchOutcome.WIN,
			CoreTypes.Difficulty.EASY,
			"Você",
			1,
			"220 pts",
			90,
			{},
			true,
		)
		. with_record_special_win(false)
	)
	assert_true(manager.record_game_result(win3))
	assert_true(win3.is_new_best_time)
	assert_eq(win3.previous_best_time_seconds, 120)

	var stats: Dictionary = manager.get_game_stats("freecell")
	assert_eq(int(stats["matches_played"]), 4)
	assert_eq(int(stats["wins"]), 3)
	assert_eq(int(stats["forfeits"]), 1)
	assert_eq(int(stats["current_streak"]), 1)
	assert_eq(int(stats["best_streak"]), 2)
	assert_eq(int(stats["timed_wins"]), 3)
	assert_eq(int(stats["total_win_time_seconds"]), 390)
	assert_eq(int(stats["best_time_seconds"]), 90)
	assert_eq(manager.get_best_time("freecell", CoreTypes.Difficulty.EASY), 90)
	assert_eq(manager.get_average_time("freecell", CoreTypes.Difficulty.EASY), 130)
	assert_eq(manager.get_overall_average_time("freecell"), 130)
	assert_eq((stats["special_wins"] as Dictionary).size(), 0)
	assert_eq(SaveManagerService.compute_win_rate(stats), 75)

	# Verifica normalização de save legado v1 sem campos novos
	var legacy_json: String = (
		JSON
		. stringify(
			{
				"schema_version": 1,
				"settings": {},
				"games":
				{
					"sudoku":
					{
						"stats":
						{
							"matches_played": 2,
							"wins": 2,
							"losses": 0,
							"draws": 0,
							"current_streak": 2,
							"best_streak": 2,
							"by_difficulty":
							{
								"easy": {"matches_played": 1, "wins": 1, "losses": 0, "draws": 0},
								"hard": {"matches_played": 1, "wins": 1, "losses": 0, "draws": 0},
							},
							"best_time_by_difficulty": {"easy": 145, "hard": 420},
						},
						"custom_data": {},
					}
				},
			}
		)
	)
	var f: FileAccess = FileAccess.open(TEST_SAVE_PATH, FileAccess.WRITE)
	assert_not_null(f)
	assert_true(f.store_string(legacy_json))
	f.close()

	var legacy: SaveManagerService = SaveManagerService.new()
	legacy.save_file_path = TEST_SAVE_PATH
	legacy.load_data()
	var s_stats: Dictionary = legacy.get_game_stats("sudoku")
	assert_eq(int(s_stats["forfeits"]), 0)
	assert_eq(int(s_stats["timed_wins"]), 0)
	assert_eq(int(s_stats["total_win_time_seconds"]), 0)
	assert_eq(int(s_stats["best_time_seconds"]), 145)
	var s_easy: Dictionary = (s_stats["by_difficulty"] as Dictionary)["easy"] as Dictionary
	assert_eq(int(s_easy["forfeits"]), 0)
	assert_eq(int(s_easy["best_time_seconds"]), 145)

	manager.free()
	legacy.free()
	_cleanup_test_file()


func _cleanup_test_file() -> void:
	if FileAccess.file_exists(TEST_SAVE_PATH):
		var err: Error = DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE_PATH))
		assert_eq(err, OK, "Limpeza do arquivo temporário de save deve funcionar.")

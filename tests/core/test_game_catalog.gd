extends TestCase


func test_normalize_resource_path_handles_android_remap() -> void:
	assert_eq(
		GameCatalog.normalize_resource_path("res://core/catalog", "backgammon.tres"),
		"res://core/catalog/backgammon.tres",
	)
	assert_eq(
		GameCatalog.normalize_resource_path("res://core/catalog/", "backgammon.tres.remap"),
		"res://core/catalog/backgammon.tres",
	)
	assert_eq(
		GameCatalog.normalize_resource_path("res://core/catalog", "GameCatalog.gd"),
		"",
	)


func test_load_all_and_find_by_id_returns_backgammon() -> void:
	var entries: Array[GameMetadata] = GameCatalog.load_all()
	assert_true(entries.size() >= 1, "Catálogo deve conter ao menos o Gamão.")

	var backgammon: GameMetadata = GameCatalog.find_by_id("backgammon")
	assert_not_null(backgammon, "Gamão deve ser encontrado no catálogo.")
	assert_eq(backgammon.title, "Gamão")
	assert_true(backgammon.supports_ai)
	assert_true(backgammon.supports_local_multiplayer)
	assert_true(backgammon.supports_difficulty(CoreTypes.Difficulty.EASY))
	assert_true(backgammon.supports_difficulty(CoreTypes.Difficulty.MEDIUM))
	assert_true(backgammon.supports_difficulty(CoreTypes.Difficulty.HARD))
	assert_eq(backgammon.category, CoreTypes.GameCategory.BOARD)
	assert_true(backgammon.has_mood(CoreTypes.GameMood.STRATEGIC))
	assert_true(backgammon.has_mood(CoreTypes.GameMood.CHALLENGING))
	assert_null(GameCatalog.find_by_id("jogo_inexistente"))


func test_catalog_taxonomy_and_filters() -> void:
	var entries: Array[GameMetadata] = GameCatalog.load_all()
	assert_eq(entries.size(), 14, "Catálogo deve conter os 14 jogos atuais.")

	var peg: GameMetadata = GameCatalog.find_by_id("peg_solitaire")
	assert_not_null(peg)
	assert_eq(peg.category, CoreTypes.GameCategory.BOARD)

	var solitaire: GameMetadata = GameCatalog.find_by_id("solitaire")
	assert_not_null(solitaire)
	assert_eq(solitaire.category, CoreTypes.GameCategory.CARDS)

	var freecell: GameMetadata = GameCatalog.find_by_id("freecell")
	assert_not_null(freecell)
	assert_eq(freecell.category, CoreTypes.GameCategory.CARDS)
	assert_true(freecell.has_mood(CoreTypes.GameMood.STRATEGIC))
	assert_true(freecell.has_mood(CoreTypes.GameMood.RELAXING))

	var buraco: GameMetadata = GameCatalog.find_by_id("buraco")
	assert_not_null(buraco)
	assert_eq(buraco.category, CoreTypes.GameCategory.CARDS)
	assert_true(buraco.supports_ai)
	assert_true(buraco.has_mood(CoreTypes.GameMood.STRATEGIC))

	var math_sol: GameMetadata = GameCatalog.find_by_id("math_solitaire")
	assert_not_null(math_sol)
	assert_eq(math_sol.category, CoreTypes.GameCategory.CARDS)
	assert_true(math_sol.has_mood(CoreTypes.GameMood.RELAXING))
	assert_true(math_sol.has_mood(CoreTypes.GameMood.CHALLENGING))

	for logic_id: String in [
		"sudoku", "2048", "picross", "mastermind", "minesweeper", "kenken", "klotski", "pipes"
	]:
		var meta: GameMetadata = GameCatalog.find_by_id(logic_id)
		assert_not_null(meta)
		assert_eq(meta.category, CoreTypes.GameCategory.LOGIC)

	var available_cats: Array[CoreTypes.GameCategory] = GameCatalog.get_available_categories(
		entries
	)
	assert_eq(
		available_cats,
		(
			[
				CoreTypes.GameCategory.BOARD,
				CoreTypes.GameCategory.CARDS,
				CoreTypes.GameCategory.LOGIC,
			]
			as Array[CoreTypes.GameCategory]
		),
	)

	var available_moods: Array[CoreTypes.GameMood] = GameCatalog.get_available_moods(entries)
	assert_eq(available_moods, CoreTypes.all_moods())

	var board_games: Array[GameMetadata] = GameCatalog.filter_games(
		entries, CoreTypes.GameCategory.BOARD, CoreTypes.FILTER_NONE
	)
	assert_eq(board_games.size(), 2)

	var fast_games: Array[GameMetadata] = GameCatalog.filter_games(
		entries, CoreTypes.FILTER_NONE, CoreTypes.GameMood.FAST
	)
	assert_eq(fast_games.size(), 4)

	var board_strategic: Array[GameMetadata] = GameCatalog.filter_games(
		entries, CoreTypes.GameCategory.BOARD, CoreTypes.GameMood.STRATEGIC
	)
	assert_eq(board_strategic.size(), 1)
	assert_eq(board_strategic[0].id, "backgammon")

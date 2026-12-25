extends TestCase

const TEST_SAVE_PATH: String = "user://test_scene_smoke_save.json"
const APP_ROOT_SCENE: PackedScene = preload("res://core/ui/AppRoot.tscn")


func test_hub_and_backgammon_navigation_smoke() -> void:
	_cleanup_test_file()
	var save_manager: SaveManagerService = SaveManagerService.new()
	save_manager.save_file_path = TEST_SAVE_PATH
	save_manager.load_data()

	var app_root: AppRoot = APP_ROOT_SCENE.instantiate() as AppRoot
	assert_not_null(app_root)
	scene_tree.root.add_child(app_root)
	await scene_tree.process_frame

	var router: SceneRouter = app_root.get_scene_router()
	router.save_manager = save_manager
	assert_eq(router.show_main_menu(), OK)
	await scene_tree.process_frame

	var menu: MainMenu = router.get_current_scene() as MainMenu
	assert_not_null(menu, "AppRoot deve iniciar exibindo o MainMenu.")
	var catalog_items: Array[GameMetadata] = menu.get_loaded_metadata()
	assert_true(catalog_items.size() >= 1)

	var backgammon_meta: GameMetadata = GameCatalog.find_by_id("backgammon")
	assert_not_null(backgammon_meta)

	menu.open_launch_modal(backgammon_meta)
	assert_true(menu.is_modal_open())
	assert_true(router.handle_back_request(), "Back deve fechar modal antes de sair.")
	assert_false(menu.is_modal_open())

	menu.open_launch_modal(backgammon_meta)
	menu.select_mode(CoreTypes.GameMode.VS_AI)
	menu.select_difficulty(CoreTypes.Difficulty.HARD)
	menu.confirm_launch()
	await scene_tree.process_frame

	assert_eq(router.get_active_game_id(), "backgammon")
	var game_node: BackgammonGame = router.get_current_scene() as BackgammonGame
	assert_not_null(game_node)
	game_node.set_animations_enabled(false)

	var near_win: BackgammonState = BackgammonState.create_empty(BackgammonTypes.Player.PLAYER_ONE)
	near_win.points[0] = 1
	near_win.off_player = 14
	near_win.points[10] = -15
	game_node.load_state_for_testing(near_win)
	game_node.trigger_roll(PackedInt32Array([1, 2]))
	game_node.handle_point_tap(0)
	game_node.handle_point_tap(BackgammonTypes.BEAR_OFF_POINT)
	await scene_tree.process_frame

	var stats: Dictionary = save_manager.get_game_stats("backgammon")
	assert_eq(int(stats["matches_played"]), 1)
	assert_eq(int(stats["wins"]), 1)

	assert_true(router.handle_back_request(), "Back no overlay de resultado retorna ao menu.")
	await scene_tree.process_frame
	assert_eq(router.get_active_game_id(), "")
	assert_true(router.get_current_scene() is MainMenu)

	var menu_again: MainMenu = router.get_current_scene() as MainMenu
	menu_again.open_launch_modal(backgammon_meta)
	menu_again.select_mode(CoreTypes.GameMode.LOCAL_TWO_PLAYERS)
	menu_again.confirm_launch()
	await scene_tree.process_frame
	assert_eq(router.get_active_game_id(), "backgammon")

	assert_true(router.handle_back_request(), "Primeiro Back no jogo abre confirmação.")
	assert_eq(router.get_active_game_id(), "backgammon")

	# Também valida lançamento do Sudoku (modo Solo) pela estante
	assert_eq(router.show_main_menu(), OK)
	await scene_tree.process_frame
	var menu_sudoku: MainMenu = router.get_current_scene() as MainMenu
	var sudoku_meta: GameMetadata = GameCatalog.find_by_id("sudoku")
	assert_not_null(sudoku_meta, "Sudoku deve constar no catálogo.")
	menu_sudoku.open_launch_modal(sudoku_meta)
	menu_sudoku.select_difficulty(CoreTypes.Difficulty.EASY)
	menu_sudoku.confirm_launch()
	await scene_tree.process_frame
	assert_eq(router.get_active_game_id(), "sudoku")
	var sudoku_node: GameModule = router.get_current_scene() as GameModule
	assert_not_null(sudoku_node)
	sudoku_node.call("set_animations_enabled", false)
	sudoku_node.call("start_new_game_sync", 99)
	await scene_tree.process_frame
	assert_true(router.handle_back_request(), "Back no Sudoku abre confirmação.")
	assert_eq(router.get_active_game_id(), "sudoku")

	# Também valida lançamento do 2048 (modo Solo) pela estante
	assert_eq(router.show_main_menu(), OK)
	await scene_tree.process_frame
	var menu_2048: MainMenu = router.get_current_scene() as MainMenu
	var meta_2048: GameMetadata = GameCatalog.find_by_id("2048")
	assert_not_null(meta_2048, "2048 deve constar no catálogo.")
	menu_2048.open_launch_modal(meta_2048)
	menu_2048.select_difficulty(CoreTypes.Difficulty.MEDIUM)
	menu_2048.confirm_launch()
	await scene_tree.process_frame
	assert_eq(router.get_active_game_id(), "2048")
	var node_2048: GameModule = router.get_current_scene() as GameModule
	assert_not_null(node_2048)
	node_2048.call("set_animations_enabled", false)
	node_2048.call("start_new_game", 42)
	await scene_tree.process_frame
	assert_true(router.handle_back_request(), "Back no 2048 abre confirmação.")
	assert_eq(router.get_active_game_id(), "2048")

	# Também valida lançamento do Picross (modo Solo) pela estante
	assert_eq(router.show_main_menu(), OK)
	await scene_tree.process_frame
	var menu_picross: MainMenu = router.get_current_scene() as MainMenu
	var meta_picross: GameMetadata = GameCatalog.find_by_id("picross")
	assert_not_null(meta_picross, "Picross deve constar no catálogo.")
	menu_picross.open_launch_modal(meta_picross)
	menu_picross.select_difficulty(CoreTypes.Difficulty.EASY)
	menu_picross.confirm_launch()
	await scene_tree.process_frame
	assert_eq(router.get_active_game_id(), "picross")
	var node_picross: GameModule = router.get_current_scene() as GameModule
	assert_not_null(node_picross)
	node_picross.call("set_animations_enabled", false)
	node_picross.call("start_catalog_level", "easy_heart")
	await scene_tree.process_frame
	assert_true(router.handle_back_request(), "Back no Picross abre confirmação.")
	assert_eq(router.get_active_game_id(), "picross")

	# Também valida lançamento do Resta Um (modo Solo) pela estante
	assert_eq(router.show_main_menu(), OK)
	await scene_tree.process_frame
	var menu_peg: MainMenu = router.get_current_scene() as MainMenu
	var meta_peg: GameMetadata = GameCatalog.find_by_id("peg_solitaire")
	assert_not_null(meta_peg, "Resta Um deve constar no catálogo.")
	menu_peg.open_launch_modal(meta_peg)
	menu_peg.select_difficulty(CoreTypes.Difficulty.MEDIUM)
	menu_peg.confirm_launch()
	await scene_tree.process_frame
	assert_eq(router.get_active_game_id(), "peg_solitaire")
	var node_peg: GameModule = router.get_current_scene() as GameModule
	assert_not_null(node_peg)
	node_peg.call("set_animations_enabled", false)
	node_peg.call("start_new_game")
	await scene_tree.process_frame
	assert_true(router.handle_back_request(), "Back no Resta Um abre confirmação.")
	assert_eq(router.get_active_game_id(), "peg_solitaire")

	# Também valida lançamento da Senha Lógica (modo Solo) pela estante
	assert_eq(router.show_main_menu(), OK)
	await scene_tree.process_frame
	var menu_mm: MainMenu = router.get_current_scene() as MainMenu
	var meta_mm: GameMetadata = GameCatalog.find_by_id("mastermind")
	assert_not_null(meta_mm, "Senha Lógica deve constar no catálogo.")
	menu_mm.open_launch_modal(meta_mm)
	menu_mm.select_difficulty(CoreTypes.Difficulty.EASY)
	menu_mm.confirm_launch()
	await scene_tree.process_frame
	assert_eq(router.get_active_game_id(), "mastermind")
	var node_mm: GameModule = router.get_current_scene() as GameModule
	assert_not_null(node_mm)
	node_mm.call("set_animations_enabled", false)
	node_mm.call("start_new_game", 33)
	await scene_tree.process_frame
	assert_true(router.handle_back_request(), "Back na Senha Lógica abre confirmação.")
	assert_eq(router.get_active_game_id(), "mastermind")

	# Também valida lançamento do Campo Minado (modo Solo) pela estante
	assert_eq(router.show_main_menu(), OK)
	await scene_tree.process_frame
	var menu_mine: MainMenu = router.get_current_scene() as MainMenu
	var meta_mine: GameMetadata = GameCatalog.find_by_id("minesweeper")
	assert_not_null(meta_mine, "Campo Minado deve constar no catálogo.")
	menu_mine.open_launch_modal(meta_mine)
	menu_mine.select_difficulty(CoreTypes.Difficulty.EASY)
	menu_mine.confirm_launch()
	await scene_tree.process_frame
	assert_eq(router.get_active_game_id(), "minesweeper")
	var node_mine: GameModule = router.get_current_scene() as GameModule
	assert_not_null(node_mine)
	node_mine.call("set_animations_enabled", false)
	node_mine.call("start_new_game", 55)
	await scene_tree.process_frame
	assert_true(router.handle_back_request(), "Back no Campo Minado abre confirmação.")
	assert_eq(router.get_active_game_id(), "minesweeper")

	# Também valida lançamento do Paciência (modo Solo, Baralho) pela estante
	assert_eq(router.show_main_menu(), OK)
	await scene_tree.process_frame
	var menu_solitaire: MainMenu = router.get_current_scene() as MainMenu
	var meta_solitaire: GameMetadata = GameCatalog.find_by_id("solitaire")
	assert_not_null(meta_solitaire, "Paciência deve constar no catálogo.")
	menu_solitaire.open_launch_modal(meta_solitaire)
	menu_solitaire.select_difficulty(CoreTypes.Difficulty.EASY)
	menu_solitaire.confirm_launch()
	await scene_tree.process_frame
	assert_eq(router.get_active_game_id(), "solitaire")
	var node_solitaire: GameModule = router.get_current_scene() as GameModule
	assert_not_null(node_solitaire)
	node_solitaire.call("set_animations_enabled", false)
	node_solitaire.call("start_new_game", 77)
	await scene_tree.process_frame
	assert_true(router.handle_back_request(), "Back no Paciência abre confirmação.")
	assert_eq(router.get_active_game_id(), "solitaire")

	# Também valida lançamento do FreeCell (modo Solo, Baralho) pela estante
	assert_eq(router.show_main_menu(), OK)
	await scene_tree.process_frame
	var menu_freecell: MainMenu = router.get_current_scene() as MainMenu
	var meta_freecell: GameMetadata = GameCatalog.find_by_id("freecell")
	assert_not_null(meta_freecell, "FreeCell deve constar no catálogo.")
	menu_freecell.open_launch_modal(meta_freecell)
	menu_freecell.select_difficulty(CoreTypes.Difficulty.EASY)
	menu_freecell.confirm_launch()
	await scene_tree.process_frame
	assert_eq(router.get_active_game_id(), "freecell")
	var node_freecell: GameModule = router.get_current_scene() as GameModule
	assert_not_null(node_freecell)
	node_freecell.call("set_animations_enabled", false)
	node_freecell.call("start_new_game", 88)
	await scene_tree.process_frame
	assert_true(router.handle_back_request(), "Back no FreeCell abre confirmação.")
	assert_eq(router.get_active_game_id(), "freecell")

	# Também valida lançamento do KenKen (modo Solo, Lógica) pela estante
	assert_eq(router.show_main_menu(), OK)
	await scene_tree.process_frame
	var menu_kenken: MainMenu = router.get_current_scene() as MainMenu
	var meta_kenken: GameMetadata = GameCatalog.find_by_id("kenken")
	assert_not_null(meta_kenken, "KenKen deve constar no catálogo.")
	menu_kenken.open_launch_modal(meta_kenken)
	menu_kenken.select_difficulty(CoreTypes.Difficulty.EASY)
	menu_kenken.confirm_launch()
	await scene_tree.process_frame
	assert_eq(router.get_active_game_id(), "kenken")
	var node_kenken: GameModule = router.get_current_scene() as GameModule
	assert_not_null(node_kenken)
	node_kenken.call("set_animations_enabled", false)
	node_kenken.call("start_new_game", 99, true)
	await scene_tree.process_frame
	assert_true(router.handle_back_request(), "Back no KenKen abre confirmação.")
	assert_eq(router.get_active_game_id(), "kenken")

	# Também valida lançamento do Buraco (modo Contra IA, Baralho) pela estante
	assert_eq(router.show_main_menu(), OK)
	await scene_tree.process_frame
	var menu_buraco: MainMenu = router.get_current_scene() as MainMenu
	var meta_buraco: GameMetadata = GameCatalog.find_by_id("buraco")
	assert_not_null(meta_buraco, "Buraco deve constar no catálogo.")
	menu_buraco.open_launch_modal(meta_buraco)
	menu_buraco.select_difficulty(CoreTypes.Difficulty.MEDIUM)
	menu_buraco.confirm_launch()
	await scene_tree.process_frame
	assert_eq(router.get_active_game_id(), "buraco")
	var node_buraco: GameModule = router.get_current_scene() as GameModule
	assert_not_null(node_buraco)
	node_buraco.call("set_animations_enabled", false)
	node_buraco.call("start_new_game", 101)
	await scene_tree.process_frame
	assert_true(router.handle_back_request(), "Back no Buraco abre confirmação.")
	assert_eq(router.get_active_game_id(), "buraco")

	# Também valida lançamento do Klotski (modo Solo, Lógica) pela estante
	assert_eq(router.show_main_menu(), OK)
	await scene_tree.process_frame
	var menu_klotski: MainMenu = router.get_current_scene() as MainMenu
	var meta_klotski: GameMetadata = GameCatalog.find_by_id("klotski")
	assert_not_null(meta_klotski, "Klotski deve constar no catálogo.")
	menu_klotski.open_launch_modal(meta_klotski)
	await scene_tree.process_frame
	assert_eq(
		router.get_active_game_id(),
		"klotski",
		"Klotski (solo sem seletor de dificuldade) deve abrir direto sem modal intermediário.",
	)
	var node_klotski: GameModule = router.get_current_scene() as GameModule
	assert_not_null(node_klotski)
	node_klotski.call("set_animations_enabled", false)
	assert_true(
		bool(node_klotski.call("is_levels_map_open")),
		"Klotski deve abrir diretamente no Mapa de Fases.",
	)
	node_klotski.call("start_new_game", "easy_01_abertura")
	await scene_tree.process_frame
	assert_true(router.handle_back_request(), "Back no Klotski abre confirmação.")
	assert_eq(router.get_active_game_id(), "klotski")

	# Também valida lançamento do Aqueduto (solo direto no Mapa de Fases) pela estante
	assert_eq(router.show_main_menu(), OK)
	await scene_tree.process_frame
	var menu_pipes: MainMenu = router.get_current_scene() as MainMenu
	var meta_pipes: GameMetadata = GameCatalog.find_by_id("pipes")
	assert_not_null(meta_pipes, "Aqueduto deve constar no catálogo.")
	menu_pipes.open_launch_modal(meta_pipes)
	await scene_tree.process_frame
	assert_eq(
		router.get_active_game_id(),
		"pipes",
		"Aqueduto deve abrir direto sem modal intermediário.",
	)
	var node_pipes: GameModule = router.get_current_scene() as GameModule
	assert_not_null(node_pipes)
	node_pipes.call("set_animations_enabled", false)
	assert_true(
		bool(node_pipes.call("is_levels_map_open")),
		"Aqueduto deve abrir diretamente no Mapa de Fases.",
	)
	node_pipes.call("start_new_game", "easy_01_nascente")
	await scene_tree.process_frame
	assert_true(router.handle_back_request(), "Back no Aqueduto abre confirmação.")
	assert_eq(router.get_active_game_id(), "pipes")

	# Também valida lançamento do Math Solitaire (modo Solo, Baralho) pela estante
	assert_eq(router.show_main_menu(), OK)
	await scene_tree.process_frame
	var menu_math: MainMenu = router.get_current_scene() as MainMenu
	var meta_math: GameMetadata = GameCatalog.find_by_id("math_solitaire")
	assert_not_null(meta_math, "Math Solitaire deve constar no catálogo.")
	menu_math.open_launch_modal(meta_math)
	menu_math.select_difficulty(CoreTypes.Difficulty.EASY)
	menu_math.confirm_launch()
	await scene_tree.process_frame
	assert_eq(router.get_active_game_id(), "math_solitaire")
	var node_math: GameModule = router.get_current_scene() as GameModule
	assert_not_null(node_math)
	node_math.call("set_animations_enabled", false)
	node_math.call("start_new_game", 141)
	await scene_tree.process_frame
	assert_true(router.handle_back_request(), "Back no Math Solitaire abre confirmação.")
	assert_eq(router.get_active_game_id(), "math_solitaire")

	scene_tree.root.remove_child(app_root)
	app_root.free()
	save_manager.free()
	await scene_tree.process_frame
	_cleanup_test_file()


func _cleanup_test_file() -> void:
	if FileAccess.file_exists(TEST_SAVE_PATH):
		var err: Error = DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE_PATH))
		assert_eq(err, OK)

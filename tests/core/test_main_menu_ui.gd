extends TestCase

const TEST_SAVE_PATH: String = "user://test_main_menu_ui_save.json"
const MAIN_MENU_SCENE: PackedScene = preload("res://core/ui/MainMenu.tscn")


func test_main_menu_clean_header_and_icon_buttons() -> void:
	_cleanup_test_file()
	var save_manager: SaveManagerService = SaveManagerService.new()
	save_manager.save_file_path = TEST_SAVE_PATH
	save_manager.load_data()

	var menu: MainMenu = MAIN_MENU_SCENE.instantiate() as MainMenu
	menu.set_save_manager(save_manager)
	scene_tree.root.add_child(menu)
	await scene_tree.process_frame

	var app_title: Label = menu.find_child("AppTitle", true, false) as Label
	assert_not_null(app_title, "MainMenu deve exibir o título principal.")
	assert_eq(app_title.text, "Estante de Jogos")
	assert_null(
		menu.find_child("AppSubtitle", true, false),
		"Subtítulo deve ficar apenas na página Sobre.",
	)

	var ranking_btn: Button = menu.find_child("RankingButton", true, false) as Button
	var sfx_btn: Button = menu.find_child("SfxToggleButton", true, false) as Button
	var about_btn: Button = menu.find_child("AboutButton", true, false) as Button
	assert_not_null(ranking_btn)
	assert_not_null(sfx_btn)
	assert_not_null(about_btn)

	assert_eq(ranking_btn.text, "", "Botão de ranking deve usar apenas ícone.")
	assert_eq(sfx_btn.text, "", "Botão de som deve usar apenas ícone.")
	assert_eq(about_btn.text, "", "Botão Sobre deve usar apenas ícone.")
	assert_not_null(ranking_btn.icon)
	assert_not_null(sfx_btn.icon)
	assert_not_null(about_btn.icon)

	var icon_on: Texture2D = sfx_btn.icon
	assert_eq(sfx_btn.tooltip_text, "Som ativado")
	sfx_btn.pressed.emit()
	await scene_tree.process_frame
	var icon_off: Texture2D = sfx_btn.icon
	assert_not_null(icon_off)
	assert_true(icon_off != icon_on, "Alternar som deve trocar o ícone para desligado.")
	assert_eq(sfx_btn.tooltip_text, "Som desativado")
	assert_eq(sfx_btn.text, "")

	sfx_btn.pressed.emit()
	await scene_tree.process_frame
	assert_true(sfx_btn.icon == icon_on, "Alternar novamente deve restaurar o ícone de som ligado.")
	assert_eq(sfx_btn.tooltip_text, "Som ativado")

	scene_tree.root.remove_child(menu)
	menu.free()
	save_manager.free()
	await scene_tree.process_frame
	_cleanup_test_file()


func test_about_modal_and_optional_game_descriptions() -> void:
	_cleanup_test_file()
	var save_manager: SaveManagerService = SaveManagerService.new()
	save_manager.save_file_path = TEST_SAVE_PATH
	save_manager.load_data()

	var menu: MainMenu = MAIN_MENU_SCENE.instantiate() as MainMenu
	menu.set_save_manager(save_manager)
	scene_tree.root.add_child(menu)
	await scene_tree.process_frame

	assert_false(menu.is_about_open())
	menu.open_about_modal()
	assert_true(menu.is_about_open())
	var about_modal: AboutModal = menu.get_about_modal()
	assert_not_null(about_modal)
	assert_eq(about_modal.get_subtitle_text(), "Jogos clássicos em um só lugar")
	assert_true(menu.handle_back_request(), "Back deve fechar o modal Sobre.")
	assert_false(menu.is_about_open())

	var cards: Array[GameCard] = menu.get_game_cards()
	assert_true(cards.size() >= 1, "Estante deve listar ao menos um GameCard.")
	var first_card: GameCard = cards[0]
	assert_false(
		first_card.is_description_visible(),
		"Descrição do card deve iniciar recolhida para focar na imagem.",
	)
	var play_btn: Button = first_card.get_play_button()
	var info_btn: Button = first_card.get_info_button()
	assert_not_null(play_btn)
	assert_not_null(info_btn)
	assert_eq(play_btn.text, "", "Botão Jogar do card deve usar apenas ícone.")
	assert_not_null(play_btn.icon)
	assert_true(play_btn.custom_minimum_size.y >= 110.0, "Botão Jogar deve ser maior.")
	assert_eq(info_btn.text, "", "Área de toque de detalhes não deve ter texto próprio.")
	assert_null(
		first_card.find_child("AccentStripe", true, false),
		"Borda laranja à esquerda deve ter sido removida.",
	)
	assert_null(
		first_card.find_child("CoverStage", true, false),
		"Capa do card deve ficar direta no painel principal sem bloco escuro atrás.",
	)
	assert_eq(
		info_btn.theme_type_variation,
		&"GhostIconButton",
		"Área de informações deve usar estilo discreto sem fundo.",
	)

	var desc_panel: Control = first_card.find_child("DescriptionPanel", true, false) as Control
	var modes_lbl: Label = first_card.find_child("ModesLabel", true, false) as Label
	var stats_lbl: Label = first_card.find_child("StatsLabel", true, false) as Label
	assert_not_null(desc_panel)
	assert_not_null(modes_lbl)
	assert_not_null(stats_lbl)
	assert_true(desc_panel.is_ancestor_of(modes_lbl))
	assert_true(desc_panel.is_ancestor_of(stats_lbl))
	assert_false(desc_panel.visible)

	info_btn.pressed.emit()
	await scene_tree.process_frame
	assert_true(first_card.is_description_visible())
	assert_false(
		menu.is_modal_open(),
		"Tocar na imagem/texto deve abrir detalhes e não iniciar partida.",
	)
	info_btn.pressed.emit()
	await scene_tree.process_frame
	assert_false(first_card.is_description_visible())

	play_btn.pressed.emit()
	await scene_tree.process_frame
	assert_true(menu.is_modal_open(), "Botão Jogar deve abrir o modal da partida.")
	assert_false(
		menu.is_modal_description_visible(),
		"Descrição no modal de partida também deve iniciar opcional/oculta.",
	)
	menu.toggle_modal_description()
	assert_true(menu.is_modal_description_visible())
	assert_true(menu.handle_back_request())
	assert_false(menu.is_modal_open())

	scene_tree.root.remove_child(menu)
	menu.free()
	save_manager.free()
	await scene_tree.process_frame
	_cleanup_test_file()


func test_launch_modal_inverts_question_order_when_pending_matches_exist() -> void:
	_cleanup_test_file()
	var save_manager: SaveManagerService = SaveManagerService.new()
	save_manager.save_file_path = TEST_SAVE_PATH
	save_manager.load_data()

	var sudoku_meta: GameMetadata = GameCatalog.find_by_id("sudoku")
	assert_not_null(sudoku_meta)
	var launched: Array[GameSessionConfig] = []

	# 1. Sem pendência: abre direto na escolha de dificuldade e emite NEW_GAME
	var menu: MainMenu = MAIN_MENU_SCENE.instantiate() as MainMenu
	menu.set_save_manager(save_manager)
	scene_tree.root.add_child(menu)
	await scene_tree.process_frame
	var conn_err: Error = menu.launch_requested.connect(
		func(_meta: GameMetadata, cfg: GameSessionConfig) -> void: launched.append(cfg)
	)
	assert_eq(conn_err, OK)

	menu.open_launch_modal(sudoku_meta)
	assert_true(menu.is_modal_open())
	assert_false(menu.is_pending_step_open())
	var setup_section: Control = menu.find_child("SetupSection", true, false) as Control
	var pending_section: Control = menu.find_child("PendingSection", true, false) as Control
	assert_true(setup_section.visible)
	assert_false(pending_section.visible)
	menu.select_difficulty(CoreTypes.Difficulty.HARD)
	menu.confirm_launch()
	assert_eq(launched.size(), 1)
	assert_eq(launched[0].get_launch_intent(), CoreTypes.LaunchIntent.NEW_GAME)
	assert_eq(launched[0].difficulty, CoreTypes.Difficulty.HARD)

	# 2. Com 1 pendência no Fácil: pergunta primeiro se deseja continuar ou novo jogo
	assert_eq(
		(
			save_manager
			. set_game_custom_data(
				"sudoku",
				{
					"active_matches":
					{
						"easy":
						{
							"elapsed_seconds": 95,
							"saved_at": 1000,
							"hub_summary": "Faltam 14 • Erros 1/3",
						},
					},
				},
			)
		),
		OK,
	)
	menu.open_launch_modal(sudoku_meta)
	assert_true(menu.is_pending_step_open())
	assert_true(pending_section.visible)
	assert_false(setup_section.visible)

	var pending_box: VBoxContainer = (
		menu.find_child("PendingButtonsBox", true, false) as VBoxContainer
	)
	assert_eq(pending_box.get_child_count(), 1)
	var resume_btn: Button = pending_box.get_child(0) as Button
	resume_btn.pressed.emit()
	assert_eq(launched.size(), 2)
	assert_eq(launched[1].get_launch_intent(), CoreTypes.LaunchIntent.RESUME)
	assert_eq(launched[1].difficulty, CoreTypes.Difficulty.EASY)

	# 3. Fluxo Novo jogo -> seleção de dificuldade -> Voltar ao passo pendente -> fechar
	menu.open_launch_modal(sudoku_meta)
	assert_true(menu.is_pending_step_open())
	var new_btn: Button = menu.find_child("PendingNewGameButton", true, false) as Button
	new_btn.pressed.emit()
	assert_false(menu.is_pending_step_open())
	assert_true(setup_section.visible)
	var cancel_setup_btn: Button = menu.find_child("CancelModalButton", true, false) as Button
	assert_eq(cancel_setup_btn.text, "Voltar")
	assert_true(menu.handle_back_request())
	assert_true(menu.is_pending_step_open())
	assert_true(menu.handle_back_request())
	assert_false(menu.is_modal_open())

	# 4. Com múltiplas pendências: lista um botão para cada pendência em ordem
	assert_eq(
		(
			save_manager
			. set_game_custom_data(
				"sudoku",
				{
					"active_matches":
					{
						"easy": {"elapsed_seconds": 60, "saved_at": 100},
						"hard": {"elapsed_seconds": 240, "saved_at": 500},
					},
				},
			)
		),
		OK,
	)
	menu.open_launch_modal(sudoku_meta)
	assert_true(menu.is_pending_step_open())
	assert_eq(pending_box.get_child_count(), 2)
	var second_btn: Button = pending_box.get_child(1) as Button
	second_btn.pressed.emit()
	assert_eq(launched.size(), 3)
	assert_eq(launched[2].get_launch_intent(), CoreTypes.LaunchIntent.RESUME)
	assert_eq(launched[2].difficulty, CoreTypes.Difficulty.EASY)

	# Escolher Novo jogo e confirmar Difícil emite NEW_GAME
	menu.open_launch_modal(sudoku_meta)
	menu.show_new_game_setup()
	menu.select_difficulty(CoreTypes.Difficulty.HARD)
	menu.confirm_launch()
	assert_eq(launched.size(), 4)
	assert_eq(launched[3].get_launch_intent(), CoreTypes.LaunchIntent.NEW_GAME)
	assert_eq(launched[3].difficulty, CoreTypes.Difficulty.HARD)

	scene_tree.root.remove_child(menu)
	menu.free()
	save_manager.free()
	await scene_tree.process_frame
	_cleanup_test_file()


func test_catalog_filters_by_category_and_shows_moods() -> void:
	_cleanup_test_file()
	var save_manager: SaveManagerService = SaveManagerService.new()
	save_manager.save_file_path = TEST_SAVE_PATH
	save_manager.load_data()

	var menu: MainMenu = MAIN_MENU_SCENE.instantiate() as MainMenu
	menu.set_save_manager(save_manager)
	scene_tree.root.add_child(menu)
	await scene_tree.process_frame

	var initial_cards: Array[GameCard] = menu.get_game_cards()
	assert_eq(initial_cards.size(), 14, "Estante deve listar inicialmente os 14 jogos.")
	var first_cat_lbl: Label = initial_cards[0].find_child("CategoryLabel", true, false) as Label
	var first_moods_lbl: Label = initial_cards[0].find_child("MoodsLabel", true, false) as Label
	assert_not_null(first_cat_lbl)
	assert_not_null(first_moods_lbl)
	assert_eq(first_cat_lbl.text, "TABULEIRO")
	assert_eq(first_moods_lbl.text, "Estratégico • Desafiador")

	var filter_bar: CatalogFilterBar = menu.get_filter_bar()
	assert_not_null(filter_bar)
	assert_null(
		filter_bar.find_child("MoodRow", true, false),
		"Filtro de clima deve permanecer desabilitado por enquanto.",
	)
	var cat_buttons: Dictionary = filter_bar.get_category_buttons()
	assert_true(cat_buttons.has(CoreTypes.FILTER_NONE), "Chip 'Todos' deve existir.")
	assert_true(
		cat_buttons.has(int(CoreTypes.GameCategory.BOARD)), "Chip 'Tabuleiro' deve existir."
	)
	assert_true(cat_buttons.has(int(CoreTypes.GameCategory.CARDS)), "Chip 'Baralho' deve existir.")
	assert_true(cat_buttons.has(int(CoreTypes.GameCategory.LOGIC)), "Chip 'Lógica' deve existir.")

	var all_btn: Button = cat_buttons[CoreTypes.FILTER_NONE] as Button
	var board_btn: Button = cat_buttons[int(CoreTypes.GameCategory.BOARD)] as Button
	var cards_btn: Button = cat_buttons[int(CoreTypes.GameCategory.CARDS)] as Button
	var logic_btn: Button = cat_buttons[int(CoreTypes.GameCategory.LOGIC)] as Button
	assert_true(board_btn.custom_minimum_size.y >= 76.0, "Chip de categoria deve ter altura ampla.")

	board_btn.pressed.emit()
	await scene_tree.process_frame
	var board_cards: Array[GameCard] = menu.get_game_cards()
	assert_eq(board_cards.size(), 2, "Tabuleiro deve exibir Gamão e Resta Um.")
	assert_eq(board_cards[0].get_metadata().id, "backgammon")
	assert_eq(board_cards[1].get_metadata().id, "peg_solitaire")

	cards_btn.pressed.emit()
	await scene_tree.process_frame
	var cards_list: Array[GameCard] = menu.get_game_cards()
	assert_eq(
		cards_list.size(), 4, "Baralho deve exibir Paciência, FreeCell, Buraco e Math Solitaire."
	)
	assert_eq(cards_list[0].get_metadata().id, "solitaire")
	assert_eq(cards_list[1].get_metadata().id, "freecell")
	assert_eq(cards_list[2].get_metadata().id, "buraco")
	assert_eq(cards_list[3].get_metadata().id, "math_solitaire")

	logic_btn.pressed.emit()
	await scene_tree.process_frame
	assert_eq(menu.get_game_cards().size(), 8, "Lógica deve exibir os 8 jogos de lógica.")

	all_btn.pressed.emit()
	await scene_tree.process_frame
	assert_eq(menu.get_game_cards().size(), 14, "Chip Todos deve restaurar os 14 jogos.")

	board_btn.pressed.emit()
	await scene_tree.process_frame
	assert_eq(menu.get_game_cards().size(), 2)
	filter_bar.clear_filters()
	await scene_tree.process_frame
	assert_eq(menu.get_game_cards().size(), 14, "clear_filters deve restaurar todos os jogos.")

	scene_tree.root.remove_child(menu)
	menu.free()
	save_manager.free()
	await scene_tree.process_frame
	_cleanup_test_file()


func test_catalog_scroll_children_do_not_block_touch_drag() -> void:
	_cleanup_test_file()
	var deadzone: int = int(ProjectSettings.get_setting("gui/common/default_scroll_deadzone", 0))
	assert_true(
		deadzone >= 12, "default_scroll_deadzone deve permitir distinguir toque de arraste."
	)

	var save_manager: SaveManagerService = SaveManagerService.new()
	save_manager.save_file_path = TEST_SAVE_PATH
	save_manager.load_data()

	var menu: MainMenu = MAIN_MENU_SCENE.instantiate() as MainMenu
	menu.set_save_manager(save_manager)
	scene_tree.root.add_child(menu)
	await scene_tree.process_frame

	var catalog_scroll: ScrollContainer = (
		menu.find_child("CatalogScroll", true, false) as ScrollContainer
	)
	assert_not_null(catalog_scroll)
	assert_true(catalog_scroll.scroll_deadzone >= 12)

	var games_list: Control = menu.find_child("GamesList", true, false) as Control
	assert_not_null(games_list)
	_assert_no_mouse_filter_stop(games_list)

	scene_tree.root.remove_child(menu)
	menu.free()
	save_manager.free()
	await scene_tree.process_frame
	_cleanup_test_file()


func _assert_no_mouse_filter_stop(node: Control) -> void:
	assert_true(
		node.mouse_filter != Control.MOUSE_FILTER_STOP,
		"Controle '%s' dentro do ScrollContainer não pode usar MOUSE_FILTER_STOP." % node.name,
	)
	for child in node.get_children():
		if child is Control:
			_assert_no_mouse_filter_stop(child as Control)


func _cleanup_test_file() -> void:
	if FileAccess.file_exists(TEST_SAVE_PATH):
		var err: Error = DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE_PATH))
		assert_eq(err, OK)

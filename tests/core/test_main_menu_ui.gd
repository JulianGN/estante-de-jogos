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


func _cleanup_test_file() -> void:
	if FileAccess.file_exists(TEST_SAVE_PATH):
		var err: Error = DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE_PATH))
		assert_eq(err, OK)

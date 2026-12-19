extends TestCase

const HELP_SCENE: PackedScene = preload("res://core/ui/components/HelpModal.tscn")
const TOAST_SCENE: PackedScene = preload("res://core/ui/components/TutorialToast.tscn")
const HUD_SCENE: PackedScene = preload("res://core/ui/BaseGameHUD.tscn")
const TEST_SAVE_PATH: String = "user://test_help_hud_save.json"


func test_help_modal_and_tutorial_persistence() -> void:
	_cleanup()
	var save_manager: SaveManagerService = SaveManagerService.new()
	save_manager.save_file_path = TEST_SAVE_PATH
	save_manager.load_data()

	var help: HelpModal = HELP_SCENE.instantiate() as HelpModal
	assert_not_null(help)
	scene_tree.root.add_child(help)
	await scene_tree.process_frame

	help.set_save_manager(save_manager)
	help.configure("sample_game", "Ajuda", PackedStringArray(["Regra 1", "Regra 2"]))
	(
		help
		. configure_icon_legend(
			[
				{"icon": null, "label": "Dica", "description": "Mostra uma jogada sugerida."},
				{"icon": null, "label": "Desfazer", "description": "Volta a última ação."},
			]
		)
	)
	assert_eq(help.get_icon_legend_count(), 2)
	assert_false(help.is_tutorial_enabled(), "Tutorial deve iniciar desligado por padrão.")

	help.open_modal()
	assert_true(help.is_open())
	help.set_tutorial_enabled(true)
	assert_true(help.is_tutorial_enabled())
	assert_true(help.handle_back_request(), "Voltar deve fechar o HelpModal.")
	assert_false(help.is_open())

	# Verifica persistência no SaveManager
	var reloaded: SaveManagerService = SaveManagerService.new()
	reloaded.save_file_path = TEST_SAVE_PATH
	reloaded.load_data()
	assert_true(bool(reloaded.get_setting("tutorial_enabled_sample_game", false)))

	scene_tree.root.remove_child(help)
	help.free()
	save_manager.free()
	reloaded.free()
	await scene_tree.process_frame
	_cleanup()


func test_tutorial_toast_show_and_hide() -> void:
	var toast: TutorialToast = TOAST_SCENE.instantiate() as TutorialToast
	scene_tree.root.add_child(toast)
	await scene_tree.process_frame

	assert_false(toast.visible)
	toast.show_message("Toque no monte para comprar.", 5.0, "step1")
	assert_true(toast.visible)
	assert_eq(toast.get_message_text(), "Toque no monte para comprar.")
	toast.hide_toast()
	assert_false(toast.visible)

	scene_tree.root.remove_child(toast)
	toast.free()
	await scene_tree.process_frame


func test_base_game_hud_collapsible_header_and_help_button() -> void:
	var hud: BaseGameHUD = HUD_SCENE.instantiate() as BaseGameHUD
	scene_tree.root.add_child(hud)
	await scene_tree.process_frame

	var help_btn: Button = hud.find_child("HelpButton", true, false) as Button
	var collapse_btn: Button = hud.find_child("CollapseHeaderButton", true, false) as Button
	var expand_btn: Button = hud.find_child("ExpandHeaderButton", true, false) as Button
	var top_bar: Control = hud.find_child("TopBar", true, false) as Control
	assert_false(help_btn.visible, "HelpButton é opt-in e deve iniciar oculto.")
	assert_false(collapse_btn.visible, "CollapseHeaderButton é opt-in.")

	hud.set_help_button_visible(true)
	hud.set_header_collapsible(true)
	assert_true(help_btn.visible)
	assert_true(collapse_btn.visible)
	assert_true(top_bar.visible)

	hud.set_header_collapsed(true)
	assert_true(hud.is_header_collapsed())
	assert_false(top_bar.visible)
	assert_true(expand_btn.visible)

	hud.toggle_header_collapsed()
	assert_false(hud.is_header_collapsed())
	assert_true(top_bar.visible)
	assert_false(expand_btn.visible)

	scene_tree.root.remove_child(hud)
	hud.free()
	await scene_tree.process_frame


func _cleanup() -> void:
	if FileAccess.file_exists(TEST_SAVE_PATH):
		var err: Error = DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE_PATH))
		assert_eq(err, OK)

extends TestCase

const BURACO_SCENE: PackedScene = preload("res://games/buraco/ui/BuracoGame.tscn")
const Types = preload("res://games/buraco/logic/BuracoTypes.gd")
const TEST_SAVE_PATH: String = "user://test_buraco_ui_save.json"


func test_buraco_ui_mount_and_basic_flow() -> void:
	_cleanup()
	var save_manager: SaveManagerService = SaveManagerService.new()
	save_manager.save_file_path = TEST_SAVE_PATH
	save_manager.load_data()

	var game: GameModule = BURACO_SCENE.instantiate() as GameModule
	assert_not_null(game)
	game.call("set_save_manager", save_manager)
	game.call("set_animations_enabled", false)
	var cfg: GameSessionConfig = GameSessionConfig.create(
		"buraco", CoreTypes.GameMode.VS_AI, CoreTypes.Difficulty.MEDIUM
	)
	game.setup_session(cfg)
	scene_tree.root.add_child(game)
	await scene_tree.process_frame

	# Sem nenhuma jogada realizada, não deve persistir partida salva.
	var meta: GameMetadata = GameCatalog.find_by_id("buraco")
	assert_not_null(meta)
	assert_false(
		save_manager.has_pending_matches(meta),
		"Partida recém-aberta sem jogadas não deve gerar 'Continuar partida'.",
	)

	assert_eq(game.call("get_session").state.variant, Types.Variant.OPEN)
	assert_true(game.call("press_draw_stock"))

	# Trocar variante reinicia a partida em modo Fechado
	game.call("start_new_game", 55, int(Types.Variant.CLOSED))
	await scene_tree.process_frame
	assert_eq(game.call("get_session").state.variant, Types.Variant.CLOSED)
	assert_true(game.call("press_draw_stock"))

	# Valida que o SaveManager detecta a partida salva pelo Hub após progresso real.
	assert_true(save_manager.has_pending_matches(meta))

	# Valida recolher/expandir barra superior e inferior
	var hud: BaseGameHUD = game.find_child("BaseGameHUD", true, false) as BaseGameHUD
	hud.set_header_collapsed(true)
	assert_true(hud.is_header_collapsed())
	var stats_row: Control = game.find_child("StatsRow", true, false) as Control
	assert_false(stats_row.visible)
	hud.set_header_collapsed(false)
	assert_true(stats_row.visible)

	game.call("set_footer_collapsed", true)
	assert_true(game.call("is_footer_collapsed"))
	game.call("set_footer_collapsed", false)
	assert_false(game.call("is_footer_collapsed"))

	# Valida diálogo de Nova Partida (Aberto / Fechado) e cancelamento seguro
	game.call("open_new_game_dialog")
	assert_true(game.call("is_new_game_dialog_open"))
	assert_true(game.handle_back_request(), "Voltar deve fechar o diálogo de Nova Partida.")
	assert_false(game.call("is_new_game_dialog_open"))
	assert_eq(game.call("get_session").state.variant, Types.Variant.CLOSED)

	game.call("open_new_game_dialog")
	game.call("start_new_game_with_variant", Types.Variant.OPEN)
	assert_false(game.call("is_new_game_dialog_open"))
	assert_eq(game.call("get_session").state.variant, Types.Variant.OPEN)

	# Valida Central de Ajuda + dicionário de ícones + tutorial e back request
	game.call("open_help")
	var help_modal: HelpModal = game.find_child("HelpModal", true, false) as HelpModal
	assert_true(help_modal.is_open())
	assert_true(help_modal.get_icon_legend_count() >= 10)
	help_modal.set_tutorial_enabled(true)
	assert_true(help_modal.is_tutorial_enabled())
	assert_true(game.handle_back_request(), "Voltar deve fechar a Central de Ajuda primeiro.")
	assert_false(help_modal.is_open())

	assert_true(game.handle_back_request(), "Voltar deve abrir confirmação de saída.")

	scene_tree.root.remove_child(game)
	game.free()
	save_manager.free()
	await scene_tree.process_frame
	_cleanup()


func _cleanup() -> void:
	if FileAccess.file_exists(TEST_SAVE_PATH):
		var err: Error = DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE_PATH))
		assert_eq(err, OK)

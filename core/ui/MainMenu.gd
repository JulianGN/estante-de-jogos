class_name MainMenu
extends Control

signal launch_requested(metadata: GameMetadata, config: GameSessionConfig)

const GAME_CARD_SCENE: PackedScene = preload("res://core/ui/components/GameCard.tscn")
const ICON_SOUND_ON: Texture2D = preload("res://core/assets/icons/icon_sound_on.svg")
const ICON_SOUND_OFF: Texture2D = preload("res://core/assets/icons/icon_sound_off.svg")

var _catalog_dir: String = GameCatalog.DEFAULT_CATALOG_DIR
var _save_manager: SaveManagerService
var _loaded_metadata: Array[GameMetadata] = []
var _selected_metadata: GameMetadata
var _selected_mode: CoreTypes.GameMode = CoreTypes.GameMode.VS_AI
var _selected_difficulty: CoreTypes.Difficulty = CoreTypes.Difficulty.MEDIUM
var _mode_buttons: Dictionary = {}
var _difficulty_buttons: Dictionary = {}
var _pending_matches: Array[Dictionary] = []
var _in_pending_step: bool = false

@onready var _ranking_button: Button = %RankingButton
@onready var _sfx_toggle_button: Button = %SfxToggleButton
@onready var _about_button: Button = %AboutButton
@onready var _games_list: VBoxContainer = %GamesList
@onready var _filter_bar: CatalogFilterBar = %CatalogFilterBar
@onready var _empty_state_box: VBoxContainer = %EmptyStateBox
@onready var _empty_state_label: Label = %EmptyStateLabel
@onready var _clear_filters_button: Button = %ClearFiltersButton
@onready var _catalog_scroll: ScrollContainer = %CatalogScroll
@onready var _mode_modal_overlay: ColorRect = %ModeModalOverlay
@onready var _modal_title_label: Label = %ModalTitleLabel
@onready var _modal_info_button: Button = %ModalInfoButton
@onready var _modal_description_label: Label = %ModalDescriptionLabel
@onready var _modal_stats_label: Label = %ModalStatsLabel
@onready var _pending_section: VBoxContainer = %PendingSection
@onready var _pending_title_label: Label = %PendingTitleLabel
@onready var _pending_details_label: Label = %PendingDetailsLabel
@onready var _pending_buttons_box: VBoxContainer = %PendingButtonsBox
@onready var _pending_cancel_button: Button = %PendingCancelButton
@onready var _pending_new_game_button: Button = %PendingNewGameButton
@onready var _setup_section: VBoxContainer = %SetupSection
@onready var _mode_buttons_box: HBoxContainer = %ModeButtonsBox
@onready var _difficulty_section: VBoxContainer = %DifficultySection
@onready var _difficulty_buttons_box: HBoxContainer = %DifficultyButtonsBox
@onready var _cancel_modal_button: Button = %CancelModalButton
@onready var _start_match_button: Button = %StartMatchButton
@onready var _ranking_modal: LocalRankingModal = %LocalRankingModal
@onready var _about_modal: AboutModal = %AboutModal


func _ready() -> void:
	var conns: Array[Error] = [
		_ranking_button.pressed.connect(open_ranking_modal),
		_sfx_toggle_button.pressed.connect(_on_sfx_toggle_pressed),
		_about_button.pressed.connect(open_about_modal),
		_modal_info_button.pressed.connect(toggle_modal_description),
		_cancel_modal_button.pressed.connect(_on_cancel_setup_pressed),
		_start_match_button.pressed.connect(confirm_launch),
		_pending_cancel_button.pressed.connect(_close_modal),
		_pending_new_game_button.pressed.connect(show_new_game_setup),
		_ranking_modal.stats_changed.connect(reload_catalog),
		_filter_bar.filter_changed.connect(_on_filter_changed),
		_clear_filters_button.pressed.connect(_on_clear_filters_pressed),
	]
	for err: Error in conns:
		if err != OK:
			push_warning("MainMenu: falha ao conectar botões (%d)." % err)

	_mode_modal_overlay.visible = false
	_refresh_sfx_button()
	reload_catalog()


func set_save_manager(manager: SaveManagerService) -> void:
	_save_manager = manager
	if is_node_ready():
		_refresh_sfx_button()
		reload_catalog()


func set_catalog_dir(dir_path: String) -> void:
	_catalog_dir = dir_path
	if is_node_ready():
		reload_catalog()


func reload_catalog() -> void:
	_loaded_metadata = GameCatalog.load_all(_catalog_dir)
	if not is_node_ready():
		return

	_filter_bar.configure(_loaded_metadata)
	_rebuild_game_cards()


func get_filter_bar() -> CatalogFilterBar:
	return _filter_bar


func get_loaded_metadata() -> Array[GameMetadata]:
	return _loaded_metadata.duplicate()


func get_game_cards() -> Array[GameCard]:
	var cards: Array[GameCard] = []
	if not is_node_ready() or _games_list == null:
		return cards
	for child in _games_list.get_children():
		if child is GameCard:
			cards.append(child as GameCard)
	return cards


func open_launch_modal(metadata: GameMetadata) -> void:
	if metadata == null or not metadata.is_valid():
		return
	if not GamePackService.is_installed(metadata):
		return

	_play_ui_click()
	if _ranking_modal != null and _ranking_modal.is_open():
		_ranking_modal.close_ranking()
	if _about_modal != null and _about_modal.is_open():
		_about_modal.close_about()

	_selected_metadata = metadata
	var supported_modes: Array[CoreTypes.GameMode] = metadata.get_supported_modes()
	_selected_mode = supported_modes[0]
	_selected_difficulty = metadata.get_default_difficulty()
	var manager: SaveManagerService = _resolve_save_manager()
	_pending_matches = (
		manager.get_pending_matches(metadata) if manager != null else [] as Array[Dictionary]
	)
	_in_pending_step = not _pending_matches.is_empty()

	if (
		not _in_pending_step
		and supported_modes.size() == 1
		and metadata.supported_difficulties.size() <= 1
	):
		_emit_direct_launch(metadata)
		return

	if not is_node_ready():
		return

	_modal_title_label.text = metadata.title
	_modal_description_label.text = metadata.description
	_modal_info_button.visible = not metadata.description.strip_edges().is_empty()
	_set_modal_description_visible(false)
	_update_modal_stats(metadata.id)
	_rebuild_mode_buttons(supported_modes)
	_rebuild_difficulty_buttons(metadata.supported_difficulties)
	_refresh_modal_selection_ui()
	if _in_pending_step:
		_show_pending_step()
	else:
		_show_setup_step()
	_mode_modal_overlay.visible = true


func toggle_modal_description() -> void:
	_set_modal_description_visible(not is_modal_description_visible())
	_play_ui_click()


func is_modal_description_visible() -> bool:
	if not is_node_ready() or _modal_description_label == null:
		return false
	return _modal_description_label.visible


func select_mode(mode: CoreTypes.GameMode) -> void:
	if _selected_metadata == null or not _selected_metadata.supports_mode(mode):
		return
	_selected_mode = mode
	if is_node_ready():
		_refresh_modal_selection_ui()


func select_difficulty(difficulty: CoreTypes.Difficulty) -> void:
	if _selected_metadata == null or not _selected_metadata.supports_difficulty(difficulty):
		return
	_selected_difficulty = difficulty
	if is_node_ready():
		_refresh_modal_selection_ui()


func confirm_launch() -> void:
	if _selected_metadata == null:
		return

	var config: GameSessionConfig = (
		GameSessionConfig
		. create(
			_selected_metadata.id,
			_selected_mode,
			_selected_difficulty,
		)
		. with_launch_intent(CoreTypes.LaunchIntent.NEW_GAME)
	)
	if not config.is_valid_for(_selected_metadata):
		push_warning("MainMenu: configuração de sessão inválida para '%s'." % _selected_metadata.id)
		return

	_play_ui_click()
	var metadata: GameMetadata = _selected_metadata
	_close_modal()
	launch_requested.emit(metadata, config)


func is_pending_step_open() -> bool:
	return _selected_metadata != null and _in_pending_step


func show_new_game_setup() -> void:
	if _selected_metadata == null:
		return
	_play_ui_click()
	if (
		_selected_metadata.get_supported_modes().size() == 1
		and _selected_metadata.supported_difficulties.size() <= 1
	):
		var metadata: GameMetadata = _selected_metadata
		_close_modal()
		_emit_direct_launch(metadata)
		return
	_show_setup_step()


func _emit_direct_launch(metadata: GameMetadata) -> void:
	var direct_config: GameSessionConfig = (
		GameSessionConfig
		. create(metadata.id, _selected_mode, _selected_difficulty)
		. with_launch_intent(CoreTypes.LaunchIntent.NEW_GAME)
	)
	if not direct_config.is_valid_for(metadata):
		push_warning("MainMenu: configuração direta inválida para '%s'." % metadata.id)
		return
	_selected_metadata = null
	_pending_matches.clear()
	_in_pending_step = false
	launch_requested.emit(metadata, direct_config)


func confirm_resume_match(index: int = 0) -> void:
	if _selected_metadata == null or index < 0 or index >= _pending_matches.size():
		return
	var entry: Dictionary = _pending_matches[index]
	var mode: CoreTypes.GameMode = int(entry.get("mode", _selected_mode)) as CoreTypes.GameMode
	var diff: CoreTypes.Difficulty = (
		int(entry.get("difficulty", _selected_difficulty)) as CoreTypes.Difficulty
	)
	var config: GameSessionConfig = (
		GameSessionConfig
		. create(_selected_metadata.id, mode, diff)
		. with_launch_intent(CoreTypes.LaunchIntent.RESUME)
	)
	if not config.is_valid_for(_selected_metadata):
		push_warning("MainMenu: configuração pendente inválida para '%s'." % _selected_metadata.id)
		return

	_play_ui_click()
	var metadata: GameMetadata = _selected_metadata
	_close_modal()
	launch_requested.emit(metadata, config)


func open_ranking_modal() -> void:
	if not is_node_ready() or _ranking_modal == null:
		return
	_play_ui_click()
	if _about_modal != null and _about_modal.is_open():
		_about_modal.close_about()
	_close_modal()
	_ranking_modal.open_ranking(_loaded_metadata, _resolve_save_manager())


func is_ranking_open() -> bool:
	return _ranking_modal != null and _ranking_modal.is_open()


func get_ranking_modal() -> LocalRankingModal:
	return _ranking_modal


func open_about_modal() -> void:
	if not is_node_ready() or _about_modal == null:
		return
	_play_ui_click()
	if _ranking_modal != null and _ranking_modal.is_open():
		_ranking_modal.close_ranking()
	_close_modal()
	_about_modal.open_about()


func is_about_open() -> bool:
	return _about_modal != null and _about_modal.is_open()


func get_about_modal() -> AboutModal:
	return _about_modal


func is_modal_open() -> bool:
	return _selected_metadata != null


func handle_back_request() -> bool:
	if _about_modal != null and _about_modal.handle_back_request():
		return true
	if _ranking_modal != null and _ranking_modal.handle_back_request():
		return true
	if _selected_metadata != null:
		if not _in_pending_step and not _pending_matches.is_empty():
			_show_pending_step()
			return true
		_close_modal()
		return true
	return false


func _close_modal() -> void:
	_selected_metadata = null
	_pending_matches.clear()
	_in_pending_step = false
	if is_node_ready():
		_set_modal_description_visible(false)
		_clear_children(_pending_buttons_box)
		_mode_modal_overlay.visible = false


func _on_cancel_setup_pressed() -> void:
	_play_ui_click()
	if not _in_pending_step and not _pending_matches.is_empty():
		_show_pending_step()
		return
	_close_modal()


func _show_pending_step() -> void:
	_in_pending_step = true
	if not is_node_ready() or _selected_metadata == null:
		return
	_pending_section.visible = true
	_setup_section.visible = false
	_clear_children(_pending_buttons_box)

	if _pending_matches.size() == 1:
		_pending_title_label.text = "Partida em andamento"
		_pending_details_label.text = _format_pending_details(
			_selected_metadata, _pending_matches[0]
		)
		var btn: Button = _create_pending_button("Continuar partida", 104, 0)
		_pending_buttons_box.add_child(btn)
		return

	_pending_title_label.text = "Partidas em andamento"
	_pending_details_label.text = "Escolha qual partida deseja retomar ou comece um novo jogo."
	for idx: int in range(_pending_matches.size()):
		var entry: Dictionary = _pending_matches[idx]
		var btn_label: String = _format_pending_button_text(_selected_metadata, entry)
		var btn: Button = _create_pending_button(btn_label, 96, idx)
		_pending_buttons_box.add_child(btn)


func _show_setup_step() -> void:
	_in_pending_step = false
	if not is_node_ready():
		return
	_pending_section.visible = false
	_setup_section.visible = true
	_cancel_modal_button.text = "Voltar" if not _pending_matches.is_empty() else "Cancelar"


func _create_pending_button(label_text: String, min_height: int, index: int) -> Button:
	var btn: Button = Button.new()
	btn.text = label_text
	btn.custom_minimum_size = Vector2(0, min_height)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.theme_type_variation = &"PrimaryButton"
	var err: Error = btn.pressed.connect(confirm_resume_match.bind(index))
	if err != OK:
		push_warning("MainMenu: falha ao conectar botão de retomada (%d)." % err)
	return btn


func _format_pending_details(metadata: GameMetadata, entry: Dictionary) -> String:
	var head: String = _format_pending_header(metadata, entry)
	var summary: String = str(entry.get("summary", "")).strip_edges()
	if summary.is_empty():
		return head
	return "%s\n%s" % [head, summary]


func _format_pending_button_text(metadata: GameMetadata, entry: Dictionary) -> String:
	return "Continuar %s" % _format_pending_header(metadata, entry)


func _format_pending_header(metadata: GameMetadata, entry: Dictionary) -> String:
	var parts: PackedStringArray = PackedStringArray()
	var mode: CoreTypes.GameMode = (
		int(entry.get("mode", CoreTypes.GameMode.SOLO)) as CoreTypes.GameMode
	)
	if metadata != null and metadata.get_supported_modes().size() > 1:
		parts.append(CoreTypes.game_mode_label(mode))
	if CoreTypes.mode_uses_difficulty(mode):
		var diff: CoreTypes.Difficulty = (
			int(entry.get("difficulty", CoreTypes.Difficulty.MEDIUM)) as CoreTypes.Difficulty
		)
		parts.append(CoreTypes.difficulty_label(diff))
	var elapsed: int = int(entry.get("elapsed_seconds", 0))
	parts.append(CoreTypes.format_duration(elapsed))
	return " • ".join(parts)


func _set_modal_description_visible(visible_state: bool) -> void:
	if not is_node_ready():
		return
	var has_text: bool = not _modal_description_label.text.strip_edges().is_empty()
	var effective_state: bool = visible_state and has_text
	_modal_description_label.visible = effective_state
	_modal_info_button.set_pressed_no_signal(effective_state)
	_modal_info_button.theme_type_variation = (
		&"IconButton" if effective_state else &"GhostIconButton"
	)
	_modal_info_button.modulate = Color(1.0, 1.0, 1.0, 1.0)
	_modal_info_button.tooltip_text = (
		"Ocultar descrição" if effective_state else "Ver descrição do jogo"
	)


func _update_modal_stats(game_id: String) -> void:
	var manager: SaveManagerService = _resolve_save_manager()
	if manager == null:
		_modal_stats_label.text = "Estatísticas locais indisponíveis"
		return
	var stats: Dictionary = manager.get_game_stats(game_id)
	var played: int = int(stats.get("matches_played", 0))
	var wins: int = int(stats.get("wins", 0))
	var draws: int = int(stats.get("draws", 0))
	var losses: int = int(stats.get("losses", 0))
	var win_rate: int = SaveManagerService.compute_win_rate(stats)
	_modal_stats_label.text = (
		"%d partidas • %dV %dE %dD (%d%%)" % [played, wins, draws, losses, win_rate]
	)


func _rebuild_mode_buttons(modes: Array[CoreTypes.GameMode]) -> void:
	_clear_children(_mode_buttons_box)
	_mode_buttons.clear()
	for mode in modes:
		var btn: Button = Button.new()
		btn.text = CoreTypes.game_mode_label(mode)
		btn.custom_minimum_size = Vector2(0, 96)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var mode_err: Error = btn.pressed.connect(select_mode.bind(mode))
		if mode_err != OK:
			push_warning("MainMenu: falha ao conectar botão de modo (%d)." % mode_err)
		_mode_buttons_box.add_child(btn)
		_mode_buttons[mode] = btn


func _rebuild_difficulty_buttons(difficulties: Array[CoreTypes.Difficulty]) -> void:
	_clear_children(_difficulty_buttons_box)
	_difficulty_buttons.clear()
	for difficulty in difficulties:
		var btn: Button = Button.new()
		btn.text = CoreTypes.difficulty_label(difficulty)
		btn.custom_minimum_size = Vector2(0, 96)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var diff_err: Error = btn.pressed.connect(select_difficulty.bind(difficulty))
		if diff_err != OK:
			push_warning("MainMenu: falha ao conectar botão de dificuldade (%d)." % diff_err)
		_difficulty_buttons_box.add_child(btn)
		_difficulty_buttons[difficulty] = btn


func _refresh_modal_selection_ui() -> void:
	var show_difficulty: bool = (
		CoreTypes.mode_uses_difficulty(_selected_mode)
		and _selected_metadata != null
		and _selected_metadata.supported_difficulties.size() > 1
	)
	_difficulty_section.visible = show_difficulty

	for mode_key: Variant in _mode_buttons.keys():
		var btn: Button = _mode_buttons[mode_key] as Button
		var active: bool = int(mode_key) == _selected_mode
		btn.theme_type_variation = &"PrimaryButton" if active else &""
		btn.modulate = Color(1.0, 1.0, 1.0, 1.0)

	for diff_key: Variant in _difficulty_buttons.keys():
		var btn: Button = _difficulty_buttons[diff_key] as Button
		var active: bool = int(diff_key) == _selected_difficulty
		btn.theme_type_variation = &"PrimaryButton" if active else &""
		btn.modulate = Color(1.0, 1.0, 1.0, 1.0)


func _is_sfx_enabled() -> bool:
	var audio: AudioControllerService = _resolve_audio_controller()
	if audio != null:
		return audio.is_sfx_enabled()
	var manager: SaveManagerService = _resolve_save_manager()
	if manager != null:
		return bool(manager.get_setting("sfx_enabled", true))
	return true


func _refresh_sfx_button() -> void:
	var enabled: bool = _is_sfx_enabled()
	_sfx_toggle_button.text = ""
	_sfx_toggle_button.icon = ICON_SOUND_ON if enabled else ICON_SOUND_OFF
	_sfx_toggle_button.tooltip_text = "Som ativado" if enabled else "Som desativado"
	_sfx_toggle_button.modulate = (
		Color(1.0, 1.0, 1.0, 1.0) if enabled else Color(0.85, 0.80, 0.75, 0.90)
	)


func _on_sfx_toggle_pressed() -> void:
	var audio: AudioControllerService = _resolve_audio_controller()
	if audio != null:
		audio.set_sfx_enabled(not audio.is_sfx_enabled())
		if audio.is_sfx_enabled():
			audio.play_preset(AudioControllerService.SfxId.UI_CLICK)
		_refresh_sfx_button()
		return
	var manager: SaveManagerService = _resolve_save_manager()
	if manager != null:
		var enabled: bool = bool(manager.get_setting("sfx_enabled", true))
		manager.set_setting("sfx_enabled", not enabled)
	_refresh_sfx_button()


func _play_ui_click() -> void:
	var audio: AudioControllerService = _resolve_audio_controller()
	if audio != null:
		audio.play_preset(AudioControllerService.SfxId.UI_CLICK)


func _resolve_save_manager() -> SaveManagerService:
	if _save_manager != null:
		return _save_manager
	var node: Node = get_node_or_null("/root/SaveManager")
	if node is SaveManagerService:
		return node as SaveManagerService
	return null


func _resolve_audio_controller() -> AudioControllerService:
	var node: Node = get_node_or_null("/root/AudioController")
	if node is AudioControllerService:
		return node as AudioControllerService
	return null


func _clear_children(container: Node) -> void:
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()


func _rebuild_game_cards() -> void:
	_clear_children(_games_list)

	var filtered: Array[GameMetadata] = (
		GameCatalog
		. filter_games(
			_loaded_metadata,
			_filter_bar.get_selected_category(),
			CoreTypes.FILTER_NONE,
		)
	)

	if _loaded_metadata.is_empty():
		_empty_state_label.text = "Nenhum jogo habilitado no catálogo no momento."
		_clear_filters_button.visible = false
		_empty_state_box.visible = true
		_catalog_scroll.visible = false
		return

	if filtered.is_empty():
		_empty_state_label.text = "Nenhum jogo encontrado para os filtros selecionados."
		_clear_filters_button.visible = true
		_empty_state_box.visible = true
		_catalog_scroll.visible = false
		return

	_empty_state_box.visible = false
	_clear_filters_button.visible = false
	_catalog_scroll.visible = true

	var manager: SaveManagerService = _resolve_save_manager()
	for metadata in filtered:
		var card: GameCard = GAME_CARD_SCENE.instantiate() as GameCard
		var stats: Dictionary = {}
		if manager != null:
			stats = manager.get_game_stats(metadata.id)
		_games_list.add_child(card)
		card.configure(metadata, stats, GamePackService.is_installed(metadata))
		var card_err: Error = card.play_requested.connect(open_launch_modal)
		if card_err != OK:
			push_warning("MainMenu: falha ao conectar card '%s' (%d)." % [metadata.id, card_err])


func _on_filter_changed(_category: int) -> void:
	_rebuild_game_cards()


func _on_clear_filters_pressed() -> void:
	_play_ui_click()
	_filter_bar.clear_filters()

class_name GameCard
extends PanelContainer

signal play_requested(metadata: GameMetadata)

var _metadata: GameMetadata
var _stats: Dictionary = {}
var _installed: bool = true

@onready var _icon_rect: TextureRect = %IconRect
@onready var _title_label: Label = %TitleLabel
@onready var _category_label: Label = %CategoryLabel
@onready var _moods_label: Label = %MoodsLabel
@onready var _description_panel: PanelContainer = %DescriptionPanel
@onready var _description_label: Label = %DescriptionLabel
@onready var _modes_label: Label = %ModesLabel
@onready var _stats_label: Label = %StatsLabel
@onready var _info_button: Button = %CardInfoButton
@onready var _play_button: Button = %PlayButton


func _ready() -> void:
	var play_err: Error = _play_button.pressed.connect(_on_play_button_pressed)
	var info_err: Error = _info_button.pressed.connect(toggle_description)
	if play_err != OK or info_err != OK:
		push_warning("GameCard: falha ao conectar botões do card.")
	_refresh_ui()


func configure(metadata: GameMetadata, stats: Dictionary = {}, installed: bool = true) -> void:
	_metadata = metadata
	_stats = stats.duplicate(true)
	_installed = installed
	if is_node_ready():
		_refresh_ui()


func is_installed() -> bool:
	return _installed


func get_metadata() -> GameMetadata:
	return _metadata


func toggle_description() -> void:
	set_description_visible(not is_description_visible())
	_play_ui_click()


func set_description_visible(visible_state: bool) -> void:
	if not is_node_ready():
		return
	_description_panel.visible = visible_state
	_info_button.set_pressed_no_signal(visible_state)
	_info_button.tooltip_text = (
		"Toque para ocultar detalhes" if visible_state else "Toque para ver detalhes do jogo"
	)


func is_description_visible() -> bool:
	if not is_node_ready() or _description_panel == null:
		return false
	return _description_panel.visible


func get_play_button() -> Button:
	return _play_button


func get_info_button() -> Button:
	return _info_button


func _refresh_ui() -> void:
	if _metadata == null:
		return

	_icon_rect.texture = _metadata.icon
	_icon_rect.visible = _metadata.icon != null
	_title_label.text = _metadata.title
	_category_label.text = _metadata.get_category_label().to_upper()
	var mood_labels: PackedStringArray = _metadata.get_mood_labels()
	_moods_label.text = " • ".join(mood_labels)
	_moods_label.visible = not mood_labels.is_empty()
	_description_label.text = _metadata.description
	_description_label.visible = not _metadata.description.strip_edges().is_empty()
	_info_button.visible = true
	set_description_visible(false)

	var mode_labels: PackedStringArray = PackedStringArray()
	for mode in _metadata.get_supported_modes():
		mode_labels.append(CoreTypes.game_mode_label(mode))
	_modes_label.text = "Modos: %s" % " • ".join(mode_labels)

	var matches_played: int = int(_stats.get("matches_played", 0))
	var wins: int = int(_stats.get("wins", 0))
	var draws: int = int(_stats.get("draws", 0))
	var losses: int = int(_stats.get("losses", 0))
	if matches_played <= 0:
		_stats_label.text = "Placar: 0V • 0E • 0D"
	else:
		var win_rate: int = SaveManagerService.compute_win_rate(_stats)
		_stats_label.text = "Placar: %dV • %dE • %dD (%d%%)" % [wins, draws, losses, win_rate]

	_play_button.disabled = not _installed
	_play_button.tooltip_text = "Jogar" if _installed else "Jogo não instalado neste aparelho"
	modulate = Color(1.0, 1.0, 1.0, 1.0) if _installed else Color(0.72, 0.68, 0.64, 0.85)


func _on_play_button_pressed() -> void:
	if _metadata != null and _installed:
		play_requested.emit(_metadata)


func _play_ui_click() -> void:
	var audio_node: Node = get_node_or_null("/root/AudioController")
	if audio_node is AudioControllerService:
		var audio: AudioControllerService = audio_node as AudioControllerService
		audio.play_preset(AudioControllerService.SfxId.UI_CLICK)

class_name GameCard
extends PanelContainer

signal play_requested(metadata: GameMetadata)

var _metadata: GameMetadata
var _stats: Dictionary = {}

@onready var _accent_stripe: ColorRect = %AccentStripe
@onready var _icon_rect: TextureRect = %IconRect
@onready var _title_label: Label = %TitleLabel
@onready var _category_label: Label = %CategoryLabel
@onready var _description_panel: PanelContainer = %DescriptionPanel
@onready var _description_label: Label = %DescriptionLabel
@onready var _modes_label: Label = %ModesLabel
@onready var _stats_label: Label = %StatsLabel
@onready var _info_button: Button = %InfoButton
@onready var _play_button: Button = %PlayButton


func _ready() -> void:
	var play_err: Error = _play_button.pressed.connect(_on_play_button_pressed)
	var info_err: Error = _info_button.pressed.connect(toggle_description)
	if play_err != OK or info_err != OK:
		push_warning("GameCard: falha ao conectar botões do card.")
	_refresh_ui()


func configure(metadata: GameMetadata, stats: Dictionary = {}) -> void:
	_metadata = metadata
	_stats = stats.duplicate(true)
	if is_node_ready():
		_refresh_ui()


func get_metadata() -> GameMetadata:
	return _metadata


func toggle_description() -> void:
	set_description_visible(not is_description_visible())
	_play_ui_click()


func set_description_visible(visible_state: bool) -> void:
	if not is_node_ready():
		return
	var has_text: bool = not _description_label.text.strip_edges().is_empty()
	var effective_state: bool = visible_state and has_text
	_description_panel.visible = effective_state
	_info_button.set_pressed_no_signal(effective_state)
	_info_button.modulate = (
		Color(1.0, 0.88, 0.62, 1.0) if effective_state else Color(1.0, 1.0, 1.0, 1.0)
	)
	_info_button.tooltip_text = "Ocultar descrição" if effective_state else "Ver descrição do jogo"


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

	_accent_stripe.color = _metadata.accent_color
	_icon_rect.texture = _metadata.icon
	_icon_rect.visible = _metadata.icon != null
	_title_label.text = _metadata.title
	_category_label.text = _metadata.category.to_upper()
	_description_label.text = _metadata.description
	_info_button.visible = not _metadata.description.strip_edges().is_empty()
	set_description_visible(false)

	var mode_labels: PackedStringArray = PackedStringArray()
	for mode in _metadata.get_supported_modes():
		mode_labels.append(CoreTypes.game_mode_label(mode))
	_modes_label.text = " • ".join(mode_labels)

	var matches_played: int = int(_stats.get("matches_played", 0))
	var wins: int = int(_stats.get("wins", 0))
	var draws: int = int(_stats.get("draws", 0))
	var losses: int = int(_stats.get("losses", 0))
	if matches_played <= 0:
		_stats_label.text = "0V • 0E • 0D"
	else:
		var win_rate: int = SaveManagerService.compute_win_rate(_stats)
		_stats_label.text = "%dV • %dE • %dD  (%d%%)" % [wins, draws, losses, win_rate]


func _on_play_button_pressed() -> void:
	if _metadata != null:
		play_requested.emit(_metadata)


func _play_ui_click() -> void:
	var audio_node: Node = get_node_or_null("/root/AudioController")
	if audio_node is AudioControllerService:
		var audio: AudioControllerService = audio_node as AudioControllerService
		audio.play_preset(AudioControllerService.SfxId.UI_CLICK)

class_name BaseGameHUD
extends Control

signal exit_confirmed
signal replay_requested
signal header_collapsed_changed(collapsed: bool)
signal help_requested

var _title: String = ""
var _subtitle: String = ""
var _header_collapsible: bool = false
var _header_collapsed: bool = false
var _help_visible: bool = false
var _exit_bypasses_confirmation: bool = false

@onready var _top_bar: PanelContainer = %TopBar
@onready var _exit_button: Button = %ExitButton
@onready var _title_label: Label = %TitleLabel
@onready var _subtitle_label: Label = %SubtitleLabel
@onready var _extra_slot: HBoxContainer = %ExtraSlot
@onready var _help_button: Button = %HelpButton
@onready var _collapse_button: Button = %CollapseHeaderButton
@onready var _expand_button: Button = %ExpandHeaderButton
@onready var _exit_confirm_overlay: ColorRect = %ExitConfirmOverlay
@onready var _continue_button: Button = %ContinueButton
@onready var _confirm_exit_button: Button = %ConfirmExitButton
@onready var _result_overlay: ColorRect = %ResultOverlay
@onready var _result_title_label: Label = %ResultTitleLabel
@onready var _result_details_label: Label = %ResultDetailsLabel
@onready var _replay_button: Button = %ReplayButton
@onready var _result_exit_button: Button = %ResultExitButton


func _ready() -> void:
	var e1: Error = _exit_button.pressed.connect(_on_exit_button_pressed)
	var e2: Error = _continue_button.pressed.connect(hide_overlays)
	var e3: Error = _confirm_exit_button.pressed.connect(_on_confirm_exit_pressed)
	var e4: Error = _replay_button.pressed.connect(_on_replay_pressed)
	var e5: Error = _result_exit_button.pressed.connect(_on_confirm_exit_pressed)
	var e6: Error = _help_button.pressed.connect(_on_help_pressed)
	var e7: Error = _collapse_button.pressed.connect(toggle_header_collapsed)
	var e8: Error = _expand_button.pressed.connect(toggle_header_collapsed)
	if e1 != OK or e2 != OK or e3 != OK or e4 != OK or e5 != OK or e6 != OK or e7 != OK or e8 != OK:
		push_warning("BaseGameHUD: falha ao conectar sinais dos botões.")

	_exit_confirm_overlay.visible = false
	_result_overlay.visible = false
	_refresh_header()
	_refresh_header_controls()


func configure_header(title: String, subtitle: String) -> void:
	_title = title
	_subtitle = subtitle
	if is_node_ready():
		_refresh_header()


func get_extra_slot() -> HBoxContainer:
	return _extra_slot


func set_help_button_visible(p_visible: bool) -> void:
	_help_visible = p_visible
	if is_node_ready():
		_refresh_header_controls()


func set_header_collapsible(enabled: bool) -> void:
	_header_collapsible = enabled
	if not enabled:
		_header_collapsed = false
	if is_node_ready():
		_refresh_header_controls()


func set_header_collapsed(collapsed: bool) -> void:
	var target: bool = collapsed and _header_collapsible
	if target == _header_collapsed:
		return
	_header_collapsed = target
	if is_node_ready():
		_refresh_header_controls()
	header_collapsed_changed.emit(_header_collapsed)


func toggle_header_collapsed() -> void:
	set_header_collapsed(not _header_collapsed)


func is_header_collapsed() -> bool:
	return _header_collapsed


func set_exit_bypasses_confirmation(enabled: bool) -> void:
	_exit_bypasses_confirmation = enabled


func request_exit_confirmation() -> void:
	if is_node_ready():
		_result_overlay.visible = false
		_exit_confirm_overlay.visible = true


func show_result_dialog(result: GameResult) -> void:
	if result == null or not is_node_ready():
		return

	_exit_confirm_overlay.visible = false
	_result_title_label.text = "%s!" % CoreTypes.outcome_label(result.outcome)

	var detail_lines: PackedStringArray = PackedStringArray()
	if not result.winner_label.is_empty():
		detail_lines.append("Vencedor: %s" % result.winner_label)
	if not result.score_label.is_empty():
		if result.score_multiplier > 1:
			detail_lines.append(
				"Pontuação: %s (%dx)" % [result.score_label, result.score_multiplier]
			)
		else:
			detail_lines.append("Pontuação: %s" % result.score_label)
	if result.duration_seconds > 0:
		detail_lines.append("Duração: %s" % CoreTypes.format_duration(result.duration_seconds))
	var record_line: String = RankingFormatter.format_new_record_line(result)
	if not record_line.is_empty():
		detail_lines.append(record_line)
	for line in result.summary_lines:
		if not line.strip_edges().is_empty():
			detail_lines.append(line)
	if detail_lines.is_empty():
		detail_lines.append("Partida concluída e registrada.")

	_result_details_label.text = "\n".join(detail_lines)
	_result_overlay.visible = true


func hide_overlays() -> void:
	if is_node_ready():
		_exit_confirm_overlay.visible = false
		_result_overlay.visible = false


func is_overlay_open() -> bool:
	if not is_node_ready():
		return false
	return _exit_confirm_overlay.visible or _result_overlay.visible


func handle_back_request() -> bool:
	if not is_node_ready():
		return false
	if _exit_confirm_overlay.visible:
		_exit_confirm_overlay.visible = false
		return true
	if _result_overlay.visible:
		_result_overlay.visible = false
		exit_confirmed.emit()
		return true
	_exit_confirm_overlay.visible = true
	return true


func _refresh_header() -> void:
	_title_label.text = _title
	_subtitle_label.text = _subtitle


func _refresh_header_controls() -> void:
	_help_button.visible = _help_visible
	_collapse_button.visible = _header_collapsible
	_top_bar.visible = not _header_collapsed
	_expand_button.visible = _header_collapsible and _header_collapsed


func _on_exit_button_pressed() -> void:
	if _exit_bypasses_confirmation:
		hide_overlays()
		exit_confirmed.emit()
		return
	request_exit_confirmation()


func _on_help_pressed() -> void:
	help_requested.emit()


func _on_confirm_exit_pressed() -> void:
	hide_overlays()
	exit_confirmed.emit()


func _on_replay_pressed() -> void:
	hide_overlays()
	replay_requested.emit()

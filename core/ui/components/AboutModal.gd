class_name AboutModal
extends ColorRect

signal closed

@onready var _subtitle_label: Label = %AboutSubtitleLabel
@onready var _version_label: Label = %VersionLabel
@onready var _close_button: Button = %CloseAboutButton


func _ready() -> void:
	var close_err: Error = _close_button.pressed.connect(close_about)
	if close_err != OK:
		push_warning("AboutModal: falha ao conectar botão Fechar (%d)." % close_err)

	var app_version: String = str(
		ProjectSettings.get_setting("application/config/version", "1.0.0")
	)
	if app_version.strip_edges().is_empty():
		app_version = "1.0.0"
	_version_label.text = "Versão %s" % app_version
	visible = false


func open_about() -> void:
	visible = true


func close_about() -> void:
	visible = false
	closed.emit()


func is_open() -> bool:
	return visible


func get_subtitle_text() -> String:
	if _subtitle_label == null:
		return ""
	return _subtitle_label.text


func get_version_text() -> String:
	if _version_label == null:
		return ""
	return _version_label.text


func handle_back_request() -> bool:
	if not visible:
		return false
	close_about()
	return true

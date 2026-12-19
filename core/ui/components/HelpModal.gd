class_name HelpModal
extends ColorRect
## Central de Ajuda reutilizável de alto contraste com chave de Modo Tutorial guiado.

signal closed
signal tutorial_toggled(enabled: bool)

var _game_id: String = ""
var _save_manager: SaveManagerService

@onready var _title_label: Label = %HelpTitleLabel
@onready var _content_label: Label = %HelpContentLabel
@onready var _tutorial_check: CheckButton = %TutorialCheckButton
@onready var _close_button: Button = %CloseHelpButton


func _ready() -> void:
	visible = false
	var e1: Error = _close_button.pressed.connect(close_modal)
	var e2: Error = _tutorial_check.toggled.connect(_on_tutorial_toggled)
	if e1 != OK or e2 != OK:
		push_warning("HelpModal: falha ao conectar sinais.")


func set_save_manager(manager: SaveManagerService) -> void:
	_save_manager = manager
	if is_node_ready() and not _game_id.is_empty():
		_tutorial_check.set_pressed_no_signal(is_tutorial_enabled())


func configure(game_id: String, title: String, sections: PackedStringArray) -> void:
	_game_id = game_id.strip_edges()
	if not is_node_ready():
		return
	_title_label.text = title
	_content_label.text = "\n\n".join(sections)
	_tutorial_check.set_pressed_no_signal(is_tutorial_enabled())


func open_modal() -> void:
	if not is_node_ready():
		return
	_tutorial_check.set_pressed_no_signal(is_tutorial_enabled())
	visible = true


func close_modal() -> void:
	if visible:
		visible = false
		closed.emit()


func is_open() -> bool:
	return visible


func is_tutorial_enabled() -> bool:
	if _game_id.is_empty():
		return false
	var manager: SaveManagerService = _resolve_save_manager()
	if manager == null:
		return false
	return bool(manager.get_setting(_setting_key(_game_id), false))


func set_tutorial_enabled(enabled: bool) -> void:
	if _game_id.is_empty():
		return
	var manager: SaveManagerService = _resolve_save_manager()
	if manager != null:
		manager.set_setting(_setting_key(_game_id), enabled)
	if is_node_ready():
		_tutorial_check.set_pressed_no_signal(enabled)
	tutorial_toggled.emit(enabled)


func handle_back_request() -> bool:
	if not visible:
		return false
	close_modal()
	return true


func _on_tutorial_toggled(toggled_on: bool) -> void:
	if _game_id.is_empty():
		return
	var manager: SaveManagerService = _resolve_save_manager()
	if manager != null:
		manager.set_setting(_setting_key(_game_id), toggled_on)
	tutorial_toggled.emit(toggled_on)


func _resolve_save_manager() -> SaveManagerService:
	if _save_manager != null:
		return _save_manager
	var node: Node = get_node_or_null("/root/SaveManager")
	return node as SaveManagerService if node is SaveManagerService else null


static func _setting_key(game_id: String) -> String:
	return "tutorial_enabled_%s" % game_id.strip_edges().to_lower()

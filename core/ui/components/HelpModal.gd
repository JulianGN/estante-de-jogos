class_name HelpModal
extends ColorRect
## Central de Ajuda reutilizável de alto contraste com chave de Modo Tutorial guiado.

signal closed
signal tutorial_toggled(enabled: bool)
signal tour_requested

var _game_id: String = ""
var _save_manager: SaveManagerService
var _tour_available: bool = false

@onready var _title_label: Label = %HelpTitleLabel
@onready var _content_label: Label = %HelpContentLabel
@onready var _legend_section: VBoxContainer = %IconLegendSection
@onready var _legend_list: VBoxContainer = %IconLegendList
@onready var _tutorial_check: CheckButton = %TutorialCheckButton
@onready var _start_tour_button: Button = %StartTourButton
@onready var _close_button: Button = %CloseHelpButton


func _ready() -> void:
	visible = false
	var e1: Error = _close_button.pressed.connect(close_modal)
	var e2: Error = _tutorial_check.toggled.connect(_on_tutorial_toggled)
	var e3: Error = _start_tour_button.pressed.connect(_on_start_tour_pressed)
	if e1 != OK or e2 != OK or e3 != OK:
		push_warning("HelpModal: falha ao conectar sinais.")
	_start_tour_button.visible = _tour_available


func set_tour_available(available: bool) -> void:
	_tour_available = available
	if is_node_ready():
		_start_tour_button.visible = available


func _on_start_tour_pressed() -> void:
	visible = false
	tour_requested.emit()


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


func configure_icon_legend(entries: Array[Dictionary]) -> void:
	if not is_node_ready():
		return
	for child in _legend_list.get_children():
		child.queue_free()
	var valid_count: int = 0
	for entry in entries:
		var label_txt: String = str(entry.get("label", "")).strip_edges()
		if label_txt.is_empty():
			continue
		var desc_txt: String = str(entry.get("description", "")).strip_edges()
		var tex: Texture2D = entry.get("icon", null) as Texture2D
		_legend_list.add_child(_build_legend_row(tex, label_txt, desc_txt))
		valid_count += 1
	_legend_section.visible = valid_count > 0


func get_icon_legend_count() -> int:
	return _legend_list.get_child_count() if is_node_ready() else 0


func _build_legend_row(tex: Texture2D, label_txt: String, desc_txt: String) -> Control:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)

	var icon_rect: TextureRect = TextureRect.new()
	icon_rect.custom_minimum_size = Vector2(54, 54)
	icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon_rect.texture = tex
	row.add_child(icon_rect)

	var text_col: VBoxContainer = VBoxContainer.new()
	text_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_col.add_theme_constant_override("separation", 2)

	var name_lbl: Label = Label.new()
	name_lbl.text = label_txt
	name_lbl.add_theme_font_size_override("font_size", 28)
	name_lbl.add_theme_color_override("font_color", Color(0.14, 0.08, 0.04, 1.0))
	text_col.add_child(name_lbl)

	if not desc_txt.is_empty():
		var desc_lbl: Label = Label.new()
		desc_lbl.text = desc_txt
		desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc_lbl.add_theme_font_size_override("font_size", 25)
		desc_lbl.add_theme_color_override("font_color", Color(0.32, 0.21, 0.12, 1.0))
		text_col.add_child(desc_lbl)

	row.add_child(text_col)
	return row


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

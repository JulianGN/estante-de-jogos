class_name CatalogFilterBar
extends VBoxContainer

signal filter_changed(category_filter: int)

var _selected_category: int = CoreTypes.FILTER_NONE
var _available_categories: Array[CoreTypes.GameCategory] = []
var _category_buttons: Dictionary = {}

@onready var _category_row: HBoxContainer = %CategoryRow


func _ready() -> void:
	_rebuild_chips()


func configure(catalog: Array[GameMetadata]) -> void:
	_available_categories = GameCatalog.get_available_categories(catalog)

	if (
		_selected_category != CoreTypes.FILTER_NONE
		and not _available_categories.has(_selected_category as CoreTypes.GameCategory)
	):
		_selected_category = CoreTypes.FILTER_NONE

	if is_node_ready():
		_rebuild_chips()


func select_category(category: int) -> void:
	if (
		category != CoreTypes.FILTER_NONE
		and not _available_categories.has(category as CoreTypes.GameCategory)
	):
		return
	if _selected_category == category:
		return
	_selected_category = category
	if is_node_ready():
		_refresh_chip_styles()
	filter_changed.emit(_selected_category)


func clear_filters() -> void:
	if _selected_category == CoreTypes.FILTER_NONE:
		return
	_selected_category = CoreTypes.FILTER_NONE
	if is_node_ready():
		_refresh_chip_styles()
	filter_changed.emit(_selected_category)


func get_selected_category() -> int:
	return _selected_category


func has_active_filter() -> bool:
	return _selected_category != CoreTypes.FILTER_NONE


func get_category_buttons() -> Dictionary:
	return _category_buttons.duplicate()


func _rebuild_chips() -> void:
	_clear_children(_category_row)
	_category_buttons.clear()

	var show_categories: bool = _available_categories.size() >= 2
	_category_row.visible = show_categories
	if show_categories:
		var all_btn: Button = _create_chip_button("Todos")
		var all_err: Error = all_btn.pressed.connect(
			_on_category_chip_pressed.bind(CoreTypes.FILTER_NONE)
		)
		if all_err != OK:
			push_warning("CatalogFilterBar: falha ao conectar chip 'Todos' (%d)." % all_err)
		_category_row.add_child(all_btn)
		_category_buttons[CoreTypes.FILTER_NONE] = all_btn

		for cat in _available_categories:
			var cat_btn: Button = _create_chip_button(CoreTypes.category_label(cat))
			var cat_err: Error = cat_btn.pressed.connect(_on_category_chip_pressed.bind(int(cat)))
			if cat_err != OK:
				push_warning(
					"CatalogFilterBar: falha ao conectar chip de categoria (%d)." % cat_err
				)
			_category_row.add_child(cat_btn)
			_category_buttons[int(cat)] = cat_btn

	visible = show_categories
	_refresh_chip_styles()


func _refresh_chip_styles() -> void:
	for cat_key: Variant in _category_buttons.keys():
		var btn: Button = _category_buttons[cat_key] as Button
		var active: bool = int(cat_key) == _selected_category
		btn.theme_type_variation = &"FilterChipActive" if active else &"FilterChip"


func _create_chip_button(label_text: String) -> Button:
	var btn: Button = Button.new()
	btn.text = label_text
	btn.custom_minimum_size = Vector2(0, 80)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.theme_type_variation = &"FilterChip"
	return btn


func _on_category_chip_pressed(category: int) -> void:
	_play_ui_click()
	select_category(category)


func _play_ui_click() -> void:
	var node: Node = get_node_or_null("/root/AudioController")
	if node is AudioControllerService:
		(node as AudioControllerService).play_preset(AudioControllerService.SfxId.UI_CLICK)


func _clear_children(container: Node) -> void:
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()

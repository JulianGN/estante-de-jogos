extends PanelContainer
## Mapa visual de fases do Klotski com progresso, selos de conclusão e par perfeito (pack-ready).
## Padronizado com tipografia, cores e proporções dos cards do menu principal (GameCard).

signal level_selected(level_id: String)
signal back_requested

const Types = preload("res://games/klotski/logic/KlotskiTypes.gd")
const Levels = preload("res://games/klotski/logic/KlotskiLevels.gd")

const ICON_CHECK: Texture2D = preload("res://core/assets/icons/icon_check.svg")
const ICON_TROPHY: Texture2D = preload("res://core/assets/icons/icon_trophy.svg")

# Paleta alinhada ao GameCard do menu principal
const COLOR_CATEGORY: Color = Color(0.72, 0.31, 0.05, 1.0)
const COLOR_TITLE: Color = Color(0.14, 0.08, 0.04, 1.0)
const COLOR_MUTED: Color = Color(0.42, 0.29, 0.17, 1.0)
const COLOR_DONE_TEXT: Color = Color(0.14, 0.36, 0.20, 1.0)
const COLOR_PERFECT_TEXT: Color = Color(0.64, 0.38, 0.04, 1.0)

const COLOR_CARD_IDLE_BG: Color = Color(0.985, 0.96, 0.91, 1.0)
const COLOR_CARD_IDLE_BORDER: Color = Color(0.72, 0.56, 0.37, 1.0)
const COLOR_CARD_DONE_BG: Color = Color(0.90, 0.97, 0.91, 1.0)
const COLOR_CARD_DONE_BORDER: Color = Color(0.24, 0.60, 0.33, 1.0)
const COLOR_CARD_PERFECT_BG: Color = Color(1.0, 0.955, 0.82, 1.0)
const COLOR_CARD_PERFECT_BORDER: Color = Color(0.84, 0.58, 0.14, 1.0)
const COLOR_CARD_ACTIVE_BORDER: Color = Color(0.74, 0.24, 0.14, 1.0)

const COLOR_BADGE_IDLE: Color = Color(0.45, 0.30, 0.18, 1.0)
const COLOR_BADGE_DONE: Color = Color(0.18, 0.58, 0.29, 1.0)
const COLOR_BADGE_PERFECT: Color = Color(0.78, 0.50, 0.08, 1.0)

var _title_label: Label
var _progress_label: Label
var _progress_bar: ProgressBar
var _sections_box: VBoxContainer
var _back_button: Button
var _level_buttons: Dictionary = {}
var _level_grids: Array[GridContainer] = []
var _completed_count: int = 0
var _perfect_count: int = 0
var _best_by_level: Dictionary = {}


func _ready() -> void:
	_build_shell()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_refresh_grid_columns()


func populate(
	best_by_level: Dictionary,
	current_level_id: String,
	saved_level_id: String,
	can_return_to_match: bool,
) -> void:
	if _sections_box == null:
		_build_shell()
	_best_by_level = best_by_level.duplicate(true)
	_level_buttons.clear()
	_level_grids.clear()
	for child: Node in _sections_box.get_children():
		child.queue_free()

	var all_levels: Array[Dictionary] = Levels.get_all_levels()
	_completed_count = 0
	_perfect_count = 0

	for lvl: Dictionary in all_levels:
		var lid: String = str(lvl["id"])
		var best: int = int(_best_by_level.get(lid, 0))
		if best > 0:
			_completed_count += 1
			if best <= int(lvl["par"]):
				_perfect_count += 1

	_progress_label.text = (
		"%d de %d concluídas  •  %d com par perfeito"
		% [_completed_count, all_levels.size(), _perfect_count]
	)
	_progress_bar.max_value = maxf(1.0, float(all_levels.size()))
	_progress_bar.value = float(_completed_count)
	_back_button.text = "Voltar à partida" if can_return_to_match else "Voltar à Estante"

	var groups: Array[Dictionary] = [
		{"diff": Types.DIFFICULTY_EASY, "label": "Iniciante · Fácil"},
		{"diff": Types.DIFFICULTY_MEDIUM, "label": "Intermediário · Médio"},
		{"diff": Types.DIFFICULTY_HARD, "label": "Clássico · Difícil"},
	]

	var cols: int = _desired_column_count()
	var global_number: int = 1
	for group: Dictionary in groups:
		var diff_id: int = int(group["diff"])
		var section_levels: Array[Dictionary] = Levels.get_levels_by_difficulty(diff_id)
		if section_levels.is_empty():
			continue

		var done_in_group: int = 0
		for lvl: Dictionary in section_levels:
			if int(_best_by_level.get(str(lvl["id"]), 0)) > 0:
				done_in_group += 1

		var header_row: HBoxContainer = HBoxContainer.new()
		header_row.add_theme_constant_override("separation", 12)
		var sec_lbl: Label = Label.new()
		sec_lbl.text = str(group["label"]).to_upper()
		sec_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sec_lbl.add_theme_font_size_override("font_size", 30)
		sec_lbl.add_theme_color_override("font_color", COLOR_CATEGORY)
		header_row.add_child(sec_lbl)

		var sec_count: Label = Label.new()
		sec_count.text = "%d/%d" % [done_in_group, section_levels.size()]
		sec_count.add_theme_font_size_override("font_size", 28)
		sec_count.add_theme_color_override("font_color", COLOR_MUTED)
		header_row.add_child(sec_count)
		_sections_box.add_child(header_row)

		var grid: GridContainer = GridContainer.new()
		grid.columns = cols
		grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_theme_constant_override("h_separation", 16)
		grid.add_theme_constant_override("v_separation", 16)

		for lvl: Dictionary in section_levels:
			var lid: String = str(lvl["id"])
			var card: Button = _create_level_card(
				lvl,
				global_number,
				int(_best_by_level.get(lid, 0)),
				lid == current_level_id,
				lid == saved_level_id,
			)
			grid.add_child(card)
			_level_buttons[lid] = card
			global_number += 1

		_level_grids.append(grid)
		_sections_box.add_child(grid)


func get_completed_count() -> int:
	return _completed_count


func get_perfect_count() -> int:
	return _perfect_count


func is_level_completed(level_id: String) -> bool:
	return int(_best_by_level.get(level_id, 0)) > 0


func get_level_button(level_id: String) -> Button:
	return _level_buttons.get(level_id, null) as Button


func get_column_count() -> int:
	if not _level_grids.is_empty():
		return _level_grids[0].columns
	return _desired_column_count()


func _desired_column_count() -> int:
	var vp_size: Vector2 = size
	if vp_size.x <= 1.0 or vp_size.y <= 1.0:
		vp_size = get_viewport_rect().size
	return 2 if vp_size.x > vp_size.y and vp_size.x >= 900.0 else 1


func _refresh_grid_columns() -> void:
	var cols: int = _desired_column_count()
	for grid: GridContainer in _level_grids:
		if is_instance_valid(grid):
			grid.columns = cols


func _build_shell() -> void:
	if _sections_box != null:
		return
	var root_col: VBoxContainer = VBoxContainer.new()
	root_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_col.add_theme_constant_override("separation", 18)
	add_child(root_col)

	_title_label = Label.new()
	_title_label.text = "Mapa de Fases · Klotski"
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_label.add_theme_font_size_override("font_size", 46)
	_title_label.add_theme_color_override("font_color", COLOR_CATEGORY)
	root_col.add_child(_title_label)

	_progress_label = Label.new()
	_progress_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_progress_label.add_theme_font_size_override("font_size", 28)
	_progress_label.add_theme_color_override("font_color", COLOR_MUTED)
	root_col.add_child(_progress_label)

	_progress_bar = ProgressBar.new()
	_progress_bar.custom_minimum_size = Vector2(0, 20)
	_progress_bar.show_percentage = false
	var bar_bg: StyleBoxFlat = StyleBoxFlat.new()
	bar_bg.bg_color = Color(0.84, 0.76, 0.64, 1.0)
	bar_bg.set_corner_radius_all(10)
	var bar_fill: StyleBoxFlat = StyleBoxFlat.new()
	bar_fill.bg_color = Color(0.24, 0.60, 0.33, 1.0)
	bar_fill.set_corner_radius_all(10)
	_progress_bar.add_theme_stylebox_override("background", bar_bg)
	_progress_bar.add_theme_stylebox_override("fill", bar_fill)
	root_col.add_child(_progress_bar)

	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root_col.add_child(scroll)

	_sections_box = VBoxContainer.new()
	_sections_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sections_box.add_theme_constant_override("separation", 20)
	scroll.add_child(_sections_box)

	_back_button = Button.new()
	_back_button.name = "LevelsMapBackButton"
	_back_button.custom_minimum_size = Vector2(0, 102)
	_back_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_back_button.focus_mode = Control.FOCUS_NONE
	_back_button.add_theme_font_size_override("font_size", 32)
	_back_button.text = "Voltar à Estante"
	_back_button.pressed.connect(func() -> void: back_requested.emit())
	root_col.add_child(_back_button)


func _create_level_card(
	lvl: Dictionary,
	number: int,
	best_moves: int,
	is_current: bool,
	is_saved: bool,
) -> Button:
	var lid: String = str(lvl["id"])
	var par_val: int = int(lvl["par"])
	var completed: bool = best_moves > 0
	var perfect: bool = completed and best_moves <= par_val

	var bg: Color = COLOR_CARD_IDLE_BG
	var border: Color = COLOR_CARD_IDLE_BORDER
	var badge_bg: Color = COLOR_BADGE_IDLE
	var status_color: Color = COLOR_MUTED
	var status_text: String = ""

	if perfect:
		bg = COLOR_CARD_PERFECT_BG
		border = COLOR_CARD_PERFECT_BORDER
		badge_bg = COLOR_BADGE_PERFECT
		status_color = COLOR_PERFECT_TEXT
		status_text = "Par perfeito · %d mov." % best_moves
	elif completed:
		bg = COLOR_CARD_DONE_BG
		border = COLOR_CARD_DONE_BORDER
		badge_bg = COLOR_BADGE_DONE
		status_color = COLOR_DONE_TEXT
		status_text = "Feita · %d mov." % best_moves
	elif is_saved:
		status_text = "Em andamento"
		status_color = COLOR_CATEGORY

	if is_current:
		border = COLOR_CARD_ACTIVE_BORDER

	var btn: Button = Button.new()
	btn.name = "LevelCard_%s" % lid
	btn.custom_minimum_size = Vector2(0, 176)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_filter = Control.MOUSE_FILTER_PASS
	btn.tooltip_text = "%s (Par %d)" % [str(lvl["title"]), par_val]

	var style_normal: StyleBoxFlat = _make_card_style(bg, border, 4 if is_current else 3)
	var style_hover: StyleBoxFlat = _make_card_style(bg.lightened(0.03), border, 4)
	var style_pressed: StyleBoxFlat = _make_card_style(bg.darkened(0.06), border, 4)
	btn.add_theme_stylebox_override("normal", style_normal)
	btn.add_theme_stylebox_override("hover", style_hover)
	btn.add_theme_stylebox_override("pressed", style_pressed)

	var margin: MarginContainer = MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_top", 20)
	margin.add_theme_constant_override("margin_right", 28)
	margin.add_theme_constant_override("margin_bottom", 20)
	btn.add_child(margin)

	var row: HBoxContainer = HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 24)
	margin.add_child(row)

	var badge: PanelContainer = PanelContainer.new()
	badge.custom_minimum_size = Vector2(114, 114)
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var badge_style: StyleBoxFlat = StyleBoxFlat.new()
	badge_style.bg_color = badge_bg
	badge_style.set_corner_radius_all(22)
	badge.add_theme_stylebox_override("panel", badge_style)
	var num_lbl: Label = Label.new()
	num_lbl.text = "%02d" % number
	num_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	num_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	num_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	num_lbl.add_theme_font_size_override("font_size", 50)
	num_lbl.add_theme_color_override("font_color", Color(1.0, 0.97, 0.92, 1.0))
	badge.add_child(num_lbl)
	row.add_child(badge)

	var text_col: VBoxContainer = VBoxContainer.new()
	text_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	text_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text_col.add_theme_constant_override("separation", 6)
	row.add_child(text_col)

	var par_lbl: Label = Label.new()
	par_lbl.text = "PAR %d" % par_val
	par_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	par_lbl.add_theme_font_size_override("font_size", 28)
	par_lbl.add_theme_color_override("font_color", COLOR_CATEGORY)
	text_col.add_child(par_lbl)

	var title_lbl: Label = Label.new()
	title_lbl.text = str(lvl["title"])
	title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_lbl.add_theme_font_size_override("font_size", 46)
	title_lbl.add_theme_color_override("font_color", COLOR_TITLE)
	title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text_col.add_child(title_lbl)

	if not status_text.is_empty():
		var status_lbl: Label = Label.new()
		status_lbl.text = status_text
		status_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		status_lbl.add_theme_font_size_override("font_size", 26)
		status_lbl.add_theme_color_override("font_color", status_color)
		text_col.add_child(status_lbl)

	if completed:
		var icon_rect: TextureRect = TextureRect.new()
		icon_rect.custom_minimum_size = Vector2(58, 58)
		icon_rect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon_rect.texture = ICON_TROPHY if perfect else ICON_CHECK
		icon_rect.modulate = COLOR_BADGE_PERFECT if perfect else COLOR_BADGE_DONE
		row.add_child(icon_rect)

	btn.pressed.connect(func() -> void: level_selected.emit(lid))
	return btn


func _make_card_style(bg: Color, border: Color, border_w: int) -> StyleBoxFlat:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = border
	box.set_border_width_all(border_w)
	box.set_corner_radius_all(22)
	box.anti_aliasing = true
	return box

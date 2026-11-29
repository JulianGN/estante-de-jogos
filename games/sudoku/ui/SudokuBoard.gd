extends Control
## Tabuleiro 9x9 de Sudoku desenhado proceduralmente via _draw (sem 81 nós filhos).
## Mantém a estética de madeira + pergaminho da Estante de Jogos.

signal cell_tapped(cell_index: int)

const Types = preload("res://games/sudoku/logic/SudokuTypes.gd")
const SessionScript = preload("res://games/sudoku/logic/SudokuSession.gd")

const COLOR_FRAME: Color = Color(0.18, 0.11, 0.07, 1.0)
const COLOR_FRAME_BORDER: Color = Color(0.47, 0.33, 0.21, 1.0)
const COLOR_CELL_LIGHT: Color = Color(0.95, 0.90, 0.81, 1.0)
const COLOR_CELL_ALT: Color = Color(0.90, 0.84, 0.74, 1.0)
const COLOR_PEER_BG: Color = Color(0.84, 0.74, 0.56, 0.52)
const COLOR_MATCH_BG: Color = Color(0.88, 0.68, 0.34, 0.44)
const COLOR_SELECTED_BG: Color = Color(0.96, 0.78, 0.38, 0.65)
const COLOR_WRONG_BG: Color = Color(0.88, 0.28, 0.24, 0.28)
const COLOR_HINT_BG: Color = Color(0.38, 0.76, 0.52, 0.34)
const COLOR_FLASH_BG: Color = Color(0.45, 0.82, 0.48, 0.52)
const COLOR_GRID_THIN: Color = Color(0.62, 0.52, 0.40, 0.78)
const COLOR_GRID_BOX: Color = Color(0.24, 0.14, 0.08, 1.0)
const THIN_LINE_WIDTH: float = 3.0
const BOX_LINE_WIDTH: float = 5.0
const OUTER_LINE_WIDTH: float = 6.0
const COLOR_SELECTED_BORDER: Color = Color(0.76, 0.45, 0.12, 1.0)
const COLOR_GIVEN_INK: Color = Color(0.16, 0.10, 0.06, 1.0)
const COLOR_PLAYER_INK: Color = Color(0.12, 0.37, 0.60, 1.0)
const COLOR_WRONG_INK: Color = Color(0.76, 0.15, 0.13, 1.0)
const COLOR_NOTE_INK: Color = Color(0.38, 0.29, 0.21, 0.88)
const COLOR_NOTE_MATCH_INK: Color = Color(0.12, 0.37, 0.60, 1.0)

var animations_enabled: bool = true

var _session: SessionScript
var _selected_cell: int = -1
var _hint_cell: int = -1
var _flash_cells: Dictionary = {}
var _flash_alpha: float = 0.0
var _flash_tween: Tween


func _init() -> void:
	custom_minimum_size = Vector2(540, 540)
	mouse_filter = Control.MOUSE_FILTER_STOP


func _exit_tree() -> void:
	_stop_flash_tween()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mouse_evt: InputEventMouseButton = event as InputEventMouseButton
		if mouse_evt.pressed and mouse_evt.button_index == MOUSE_BUTTON_LEFT:
			var tapped: int = hit_test_cell(mouse_evt.position)
			if tapped != -1:
				cell_tapped.emit(tapped)
				accept_event()


func set_session(session: SessionScript) -> void:
	_session = session
	queue_redraw()


func set_selected_cell(cell_index: int) -> void:
	_selected_cell = cell_index if (cell_index >= 0 and cell_index < Types.CELLS) else -1
	queue_redraw()


func set_hint_cell(cell_index: int) -> void:
	_hint_cell = cell_index if (cell_index >= 0 and cell_index < Types.CELLS) else -1
	queue_redraw()


func flash_units(unit_indices: PackedInt32Array) -> void:
	if unit_indices.is_empty():
		return
	_flash_cells.clear()
	for u in unit_indices:
		for cell in Types.unit(u):
			_flash_cells[cell] = true
	_start_flash_animation(0.45)


func flash_victory_wave() -> void:
	_flash_cells.clear()
	for i in range(Types.CELLS):
		_flash_cells[i] = true
	_start_flash_animation(0.75)


func hit_test_cell(local_pos: Vector2) -> int:
	var grid_rect: Rect2 = _get_grid_rect()
	if not grid_rect.has_point(local_pos):
		return -1
	var cell_size: float = grid_rect.size.x / float(Types.SIZE)
	if cell_size <= 0.0:
		return -1
	var col: int = clampi(int((local_pos.x - grid_rect.position.x) / cell_size), 0, 8)
	var row: int = clampi(int((local_pos.y - grid_rect.position.y) / cell_size), 0, 8)
	return Types.index_of(row, col)


func get_cell_rect(cell_index: int) -> Rect2:
	var grid_rect: Rect2 = _get_grid_rect()
	var cell_size: float = grid_rect.size.x / float(Types.SIZE)
	var row: int = Types.row_of(cell_index)
	var col: int = Types.col_of(cell_index)
	return Rect2(
		grid_rect.position + Vector2(float(col) * cell_size, float(row) * cell_size),
		Vector2(cell_size, cell_size),
	)


func _draw() -> void:
	var eff: Vector2 = _effective_size()
	var grid_rect: Rect2 = _get_grid_rect()
	var outer_rect: Rect2 = Rect2(
		grid_rect.position - Vector2(14.0, 14.0),
		grid_rect.size + Vector2(28.0, 28.0),
	)
	_draw_frame(outer_rect, eff)
	_draw_cells(grid_rect)
	_draw_grid_lines(grid_rect)
	_draw_selection_border(grid_rect)


func _draw_frame(outer_rect: Rect2, _eff: Vector2) -> void:
	var frame_box: StyleBoxFlat = StyleBoxFlat.new()
	frame_box.bg_color = COLOR_FRAME
	frame_box.border_width_left = 3
	frame_box.border_width_top = 3
	frame_box.border_width_right = 3
	frame_box.border_width_bottom = 6
	frame_box.border_color = COLOR_FRAME_BORDER
	frame_box.border_blend = true
	frame_box.set_corner_radius_all(20)
	frame_box.shadow_color = Color(0.03, 0.015, 0.005, 0.48)
	frame_box.shadow_size = 10
	frame_box.shadow_offset = Vector2(0, 5)
	draw_style_box(frame_box, outer_rect)


@warning_ignore("integer_division")
func _draw_cells(grid_rect: Rect2) -> void:
	var cell_size: float = grid_rect.size.x / float(Types.SIZE)
	var font: Font = get_theme_default_font()
	var digit_font_size: int = maxi(18, int(round(cell_size * 0.56)))
	var note_font_size: int = maxi(10, int(round(cell_size * 0.23)))

	var selected_digit: int = 0
	var peers_map: Dictionary = {}
	if _selected_cell != -1:
		for peer in Types.peers(_selected_cell):
			peers_map[peer] = true
		if _session != null:
			selected_digit = _session.values[_selected_cell]

	for i in range(Types.CELLS):
		var rect: Rect2 = get_cell_rect(i)
		var box_row: int = Types.row_of(i) / Types.BOX
		var box_col: int = Types.col_of(i) / Types.BOX
		var alt_box: bool = ((box_row + box_col) % 2) == 1
		draw_rect(rect, COLOR_CELL_ALT if alt_box else COLOR_CELL_LIGHT)

		if peers_map.has(i):
			draw_rect(rect, COLOR_PEER_BG)
		if _session != null and selected_digit != 0 and _session.values[i] == selected_digit:
			draw_rect(rect, COLOR_MATCH_BG)
		if i == _hint_cell:
			draw_rect(rect, COLOR_HINT_BG)
		if i == _selected_cell:
			draw_rect(rect, COLOR_SELECTED_BG)
		if _session != null and _session.is_wrong(i):
			draw_rect(rect, COLOR_WRONG_BG)
		if _flash_alpha > 0.01 and _flash_cells.has(i):
			var fc: Color = COLOR_FLASH_BG
			fc.a *= _flash_alpha
			draw_rect(rect, fc)

		if _session == null or font == null:
			continue

		var val: int = _session.values[i]
		if val != 0:
			var ink: Color = COLOR_GIVEN_INK
			if not _session.is_given(i):
				ink = COLOR_WRONG_INK if _session.is_wrong(i) else COLOR_PLAYER_INK
			_draw_centered_text(font, rect, str(val), digit_font_size, ink)
		elif _session.notes[i] != 0:
			_draw_cell_notes(font, rect, _session.notes[i], note_font_size, selected_digit)


@warning_ignore("integer_division")
func _draw_cell_notes(
	font: Font, rect: Rect2, note_mask: int, font_size: int, highlight_digit: int
) -> void:
	var pad: float = rect.size.x * 0.06
	var sub: float = (rect.size.x - pad * 2.0) / 3.0
	for d in range(1, Types.SIZE + 1):
		if not (note_mask & Types.bit(d)):
			continue
		var sub_row: int = (d - 1) / 3
		var sub_col: int = (d - 1) % 3
		var sub_rect: Rect2 = Rect2(
			rect.position + Vector2(pad + float(sub_col) * sub, pad + float(sub_row) * sub),
			Vector2(sub, sub),
		)
		var ink: Color = COLOR_NOTE_MATCH_INK if d == highlight_digit else COLOR_NOTE_INK
		_draw_centered_text(font, sub_rect, str(d), font_size, ink)


func _draw_centered_text(
	font: Font, rect: Rect2, text: String, font_size: int, color: Color
) -> void:
	var ascent: float = font.get_ascent(font_size)
	var descent: float = font.get_descent(font_size)
	var baseline_y: float = rect.position.y + (rect.size.y + ascent - descent) * 0.5
	draw_string(
		font,
		Vector2(rect.position.x, baseline_y),
		text,
		HORIZONTAL_ALIGNMENT_CENTER,
		rect.size.x,
		font_size,
		color,
	)


func _draw_grid_lines(grid_rect: Rect2) -> void:
	# Usa draw_rect com espessura >= 3 px lógicos para não sumir sob downscale (ex.: 450x800).
	var cell_size: float = grid_rect.size.x / float(Types.SIZE)
	for i in range(1, Types.SIZE):
		if i % Types.BOX == 0:
			continue
		var offset: float = float(i) * cell_size
		_draw_grid_bar(grid_rect, offset, THIN_LINE_WIDTH, COLOR_GRID_THIN)

	for i in range(0, Types.SIZE + 1, Types.BOX):
		var offset: float = float(i) * cell_size
		var width: float = OUTER_LINE_WIDTH if (i == 0 or i == Types.SIZE) else BOX_LINE_WIDTH
		_draw_grid_bar(grid_rect, offset, width, COLOR_GRID_BOX)


func _draw_grid_bar(grid_rect: Rect2, offset: float, width: float, color: Color) -> void:
	var half: float = width * 0.5
	draw_rect(
		Rect2(grid_rect.position.x + offset - half, grid_rect.position.y, width, grid_rect.size.y),
		color,
	)
	draw_rect(
		Rect2(grid_rect.position.x, grid_rect.position.y + offset - half, grid_rect.size.x, width),
		color,
	)


func _draw_selection_border(grid_rect: Rect2) -> void:
	if _selected_cell == -1 or not grid_rect.has_area():
		return
	var rect: Rect2 = get_cell_rect(_selected_cell).grow(-2.0)
	draw_rect(rect, COLOR_SELECTED_BORDER, false, 4.0)


func _get_grid_rect() -> Rect2:
	var eff: Vector2 = _effective_size()
	var margin: float = 16.0
	var raw_side: float = maxf(90.0, minf(eff.x, eff.y) - margin * 2.0)
	var side: float = floorf(raw_side / float(Types.SIZE)) * float(Types.SIZE)
	var origin: Vector2 = Vector2(roundf((eff.x - side) * 0.5), roundf((eff.y - side) * 0.5))
	return Rect2(origin, Vector2(side, side))


func _effective_size() -> Vector2:
	if size.x > 32.0 and size.y > 32.0:
		return size
	return custom_minimum_size


func _start_flash_animation(duration: float) -> void:
	_stop_flash_tween()
	if not animations_enabled or not is_inside_tree():
		_flash_alpha = 0.0
		_flash_cells.clear()
		queue_redraw()
		return
	_flash_alpha = 1.0
	queue_redraw()
	_flash_tween = create_tween()
	var tw: MethodTweener = _flash_tween.tween_method(_set_flash_alpha, 1.0, 0.0, duration)
	if tw != null:
		_consume_tweener(tw.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT))
	var cb: CallbackTweener = _flash_tween.tween_callback(_clear_flash)
	if cb != null:
		_consume_tweener(cb)


func _set_flash_alpha(alpha: float) -> void:
	_flash_alpha = alpha
	queue_redraw()


func _clear_flash() -> void:
	_flash_alpha = 0.0
	_flash_cells.clear()
	queue_redraw()


func _stop_flash_tween() -> void:
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	_flash_tween = null


func _consume_tweener(_tw: Tweener) -> void:
	pass

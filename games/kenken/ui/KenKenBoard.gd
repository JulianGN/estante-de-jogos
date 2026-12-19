extends Control
## Tabuleiro procedural de KenKen via _draw com jaulas reforçadas e notas (pack-ready).

signal cell_tapped(cell_index: int)

const Types = preload("res://games/kenken/logic/KenKenTypes.gd")
const SessionScript = preload("res://games/kenken/logic/KenKenSession.gd")
const PuzzleScript = preload("res://games/kenken/logic/KenKenPuzzle.gd")

const COLOR_FRAME: Color = Color(0.46, 0.28, 0.15, 1.0)
const COLOR_FRAME_BORDER: Color = Color(0.75, 0.49, 0.24, 1.0)
const COLOR_CELL_BG: Color = Color(1.0, 0.985, 0.95, 1.0)
const COLOR_CAGE_ALT_BG: Color = Color(0.955, 0.915, 0.84, 1.0)
const COLOR_PEER_BG: Color = Color(0.92, 0.82, 0.66, 0.48)
const COLOR_SAME_CAGE_BG: Color = Color(0.96, 0.85, 0.60, 0.42)
const COLOR_MATCH_BG: Color = Color(0.94, 0.72, 0.36, 0.46)
const COLOR_SELECTED_BG: Color = Color(0.98, 0.78, 0.42, 0.72)
const COLOR_WRONG_BG: Color = Color(0.88, 0.28, 0.24, 0.26)
const COLOR_HINT_BG: Color = Color(0.32, 0.74, 0.48, 0.36)
const COLOR_FLASH_BG: Color = Color(0.40, 0.80, 0.45, 0.50)
const COLOR_GRID_THIN: Color = Color(0.66, 0.54, 0.42, 0.65)
const COLOR_CAGE_BORDER: Color = Color(0.22, 0.13, 0.07, 1.0)
const COLOR_SELECTED_BORDER: Color = Color(0.78, 0.35, 0.07, 1.0)
const COLOR_CLUE_INK: Color = Color(0.28, 0.16, 0.08, 0.96)
const COLOR_DIGIT_INK: Color = Color(0.06, 0.32, 0.62, 1.0)
const COLOR_GIVEN_INK: Color = Color(0.12, 0.07, 0.03, 1.0)
const COLOR_WRONG_INK: Color = Color(0.74, 0.11, 0.10, 1.0)
const COLOR_NOTE_INK: Color = Color(0.30, 0.20, 0.12, 0.90)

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
	if _session == null:
		return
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
	var max_cells: int = _session.puzzle.cell_count() if (_session and _session.puzzle) else 0
	_selected_cell = cell_index if (cell_index >= 0 and cell_index < max_cells) else -1
	queue_redraw()


func set_hint_cell(cell_index: int) -> void:
	var max_cells: int = _session.puzzle.cell_count() if (_session and _session.puzzle) else 0
	_hint_cell = cell_index if (cell_index >= 0 and cell_index < max_cells) else -1
	queue_redraw()


func flash_cage(cage_idx: int) -> void:
	if _session == null or _session.puzzle == null:
		return
	if cage_idx < 0 or cage_idx >= _session.puzzle.cages.size():
		return
	_flash_cells.clear()
	var cells: PackedInt32Array = _session.puzzle.cages[cage_idx]["cells"] as PackedInt32Array
	for c in cells:
		_flash_cells[c] = true
	_start_flash_animation(0.45)


func flash_victory_wave() -> void:
	if _session == null or _session.puzzle == null:
		return
	_flash_cells.clear()
	for i in range(_session.puzzle.cell_count()):
		_flash_cells[i] = true
	_start_flash_animation(0.75)


func hit_test_cell(local_pos: Vector2) -> int:
	if _session == null or _session.puzzle == null:
		return -1
	var grid_rect: Rect2 = _get_grid_rect()
	if not grid_rect.has_point(local_pos):
		return -1
	var n: int = _session.board_size()
	var cell_size: float = grid_rect.size.x / float(n)
	if cell_size <= 0.0:
		return -1
	var col: int = clampi(int((local_pos.x - grid_rect.position.x) / cell_size), 0, n - 1)
	var row: int = clampi(int((local_pos.y - grid_rect.position.y) / cell_size), 0, n - 1)
	return Types.index_of(row, col, n)


func get_cell_rect(cell_index: int) -> Rect2:
	var grid_rect: Rect2 = _get_grid_rect()
	var n: int = _session.board_size() if (_session and _session.puzzle) else 4
	var cell_size: float = grid_rect.size.x / float(n)
	var row: int = Types.row_of(cell_index, n)
	var col: int = Types.col_of(cell_index, n)
	return Rect2(
		grid_rect.position + Vector2(float(col) * cell_size, float(row) * cell_size),
		Vector2(cell_size, cell_size),
	)


func _draw() -> void:
	var grid_rect: Rect2 = _get_grid_rect()
	var outer_rect: Rect2 = Rect2(
		grid_rect.position - Vector2(14.0, 14.0),
		grid_rect.size + Vector2(28.0, 28.0),
	)
	_draw_frame(outer_rect)
	if _session == null or _session.puzzle == null:
		return
	var font: Font = get_theme_default_font()
	_draw_cells(grid_rect, font)
	_draw_cage_borders(grid_rect)
	_draw_cage_clues(grid_rect, font)
	_draw_selection_border(grid_rect)


func _draw_frame(outer_rect: Rect2) -> void:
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


func _draw_cells(grid_rect: Rect2, font: Font) -> void:
	var puzzle: PuzzleScript = _session.puzzle
	var n: int = puzzle.size
	var cell_size: float = grid_rect.size.x / float(n)
	var sel_row: int = Types.row_of(_selected_cell, n) if _selected_cell >= 0 else -1
	var sel_col: int = Types.col_of(_selected_cell, n) if _selected_cell >= 0 else -1
	var sel_cage: int = puzzle.get_cage_of(_selected_cell) if _selected_cell >= 0 else -1
	var sel_val: int = _session.values[_selected_cell] if _selected_cell >= 0 else 0

	for row in range(n):
		for col in range(n):
			var idx: int = Types.index_of(row, col, n)
			var rect: Rect2 = Rect2(
				grid_rect.position + Vector2(float(col) * cell_size, float(row) * cell_size),
				Vector2(cell_size, cell_size),
			)
			var cage_idx: int = puzzle.get_cage_of(idx)
			var base_color: Color = COLOR_CAGE_ALT_BG if (cage_idx % 2 == 1) else COLOR_CELL_BG
			draw_rect(rect, base_color, true)

			if cage_idx == sel_cage and sel_cage != -1 and idx != _selected_cell:
				draw_rect(rect, COLOR_SAME_CAGE_BG, true)
			elif (
				_selected_cell >= 0 and (row == sel_row or col == sel_col) and idx != _selected_cell
			):
				draw_rect(rect, COLOR_PEER_BG, true)

			var val: int = _session.values[idx]
			if sel_val > 0 and val == sel_val and idx != _selected_cell:
				draw_rect(rect, COLOR_MATCH_BG, true)
			if idx == _hint_cell:
				draw_rect(rect, COLOR_HINT_BG, true)
			if idx == _selected_cell:
				draw_rect(rect, COLOR_SELECTED_BG, true)
			if _session.is_cell_wrong(idx):
				draw_rect(rect, COLOR_WRONG_BG, true)
			if _flash_alpha > 0.01 and _flash_cells.has(idx):
				var flash_col: Color = COLOR_FLASH_BG
				flash_col.a *= _flash_alpha
				draw_rect(rect, flash_col, true)

			if val > 0:
				var is_single_clue: bool = (
					cage_idx != -1 and int(puzzle.cages[cage_idx]["op"]) == Types.Op.NONE
				)
				var ink: Color = COLOR_DIGIT_INK
				if _session.is_cell_wrong(idx):
					ink = COLOR_WRONG_INK
				elif is_single_clue:
					ink = COLOR_GIVEN_INK
				var fsize: int = maxi(28, int(round(cell_size * 0.44)))
				var center_offset: Vector2 = Vector2(0.0, cell_size * 0.10)
				_draw_centered_text(
					font,
					Rect2(rect.position + center_offset, rect.size - center_offset),
					str(val),
					fsize,
					ink,
				)
			else:
				_draw_notes(rect, _session.notes[idx], n, font)


func _draw_notes(rect: Rect2, note_mask: int, n: int, font: Font) -> void:
	if note_mask == 0 or font == null:
		return
	var cols: int = 2 if n <= 4 else 3
	var rows: int = 2
	var top_pad: float = rect.size.y * 0.28
	var side_pad: float = rect.size.x * 0.08
	var area: Rect2 = Rect2(
		rect.position + Vector2(side_pad, top_pad),
		Vector2(rect.size.x - side_pad * 2.0, rect.size.y - top_pad - side_pad),
	)
	var sub_w: float = area.size.x / float(cols)
	var sub_h: float = area.size.y / float(rows)
	var fsize: int = maxi(16, int(round(minf(sub_w, sub_h) * 0.62)))
	for d in range(1, n + 1):
		if (note_mask & Types.bit(d)) == 0:
			continue
		var slot: int = d - 1
		@warning_ignore("integer_division")
		var sr: int = slot / cols
		var sc: int = slot % cols
		var sub_rect: Rect2 = Rect2(
			area.position + Vector2(float(sc) * sub_w, float(sr) * sub_h),
			Vector2(sub_w, sub_h),
		)
		_draw_centered_text(font, sub_rect, str(d), fsize, COLOR_NOTE_INK)


func _draw_cage_borders(grid_rect: Rect2) -> void:
	var puzzle: PuzzleScript = _session.puzzle
	var n: int = puzzle.size
	var cell_size: float = grid_rect.size.x / float(n)
	var thin_w: float = 2.0
	var thick_w: float = 6.0

	# Linhas internas finas primeiro
	for i in range(1, n):
		var x: float = grid_rect.position.x + float(i) * cell_size
		var y: float = grid_rect.position.y + float(i) * cell_size
		draw_line(
			Vector2(x, grid_rect.position.y),
			Vector2(x, grid_rect.position.y + grid_rect.size.y),
			COLOR_GRID_THIN,
			thin_w,
		)
		draw_line(
			Vector2(grid_rect.position.x, y),
			Vector2(grid_rect.position.x + grid_rect.size.x, y),
			COLOR_GRID_THIN,
			thin_w,
		)

	# Divisas grossas entre jaulas distintas
	for r in range(n):
		for c in range(n):
			var idx: int = Types.index_of(r, c, n)
			var cage_idx: int = puzzle.get_cage_of(idx)
			var x0: float = grid_rect.position.x + float(c) * cell_size
			var y0: float = grid_rect.position.y + float(r) * cell_size
			if c + 1 < n and puzzle.get_cage_of(Types.index_of(r, c + 1, n)) != cage_idx:
				draw_line(
					Vector2(x0 + cell_size, y0 - thick_w * 0.5),
					Vector2(x0 + cell_size, y0 + cell_size + thick_w * 0.5),
					COLOR_CAGE_BORDER,
					thick_w,
				)
			if r + 1 < n and puzzle.get_cage_of(Types.index_of(r + 1, c, n)) != cage_idx:
				draw_line(
					Vector2(x0 - thick_w * 0.5, y0 + cell_size),
					Vector2(x0 + cell_size + thick_w * 0.5, y0 + cell_size),
					COLOR_CAGE_BORDER,
					thick_w,
				)

	# Moldura externa da grade
	draw_rect(grid_rect, COLOR_CAGE_BORDER, false, 8.0)


func _draw_cage_clues(grid_rect: Rect2, font: Font) -> void:
	if font == null:
		return
	var puzzle: PuzzleScript = _session.puzzle
	var n: int = puzzle.size
	var cell_size: float = grid_rect.size.x / float(n)
	var fsize: int = maxi(18, int(round(cell_size * 0.21)))
	var pad_x: float = maxf(8.0, cell_size * 0.08)
	var pad_y: float = maxf(5.0, cell_size * 0.05)

	for cage_idx in range(puzzle.cages.size()):
		var cage: Dictionary = puzzle.cages[cage_idx]
		var anchor: int = puzzle.get_anchor_cell(cage_idx)
		if anchor == -1:
			continue
		var r: int = Types.row_of(anchor, n)
		var c: int = Types.col_of(anchor, n)
		var clue: String = Types.format_clue(int(cage["target"]), int(cage["op"]))
		var pos: Vector2 = (
			grid_rect.position
			+ Vector2(
				float(c) * cell_size + pad_x,
				float(r) * cell_size + pad_y + font.get_ascent(fsize),
			)
		)
		draw_string(
			font,
			pos,
			clue,
			HORIZONTAL_ALIGNMENT_LEFT,
			cell_size - pad_x * 2.0,
			fsize,
			COLOR_CLUE_INK
		)


func _draw_selection_border(grid_rect: Rect2) -> void:
	if _selected_cell < 0 or _session == null or _session.puzzle == null:
		return
	var n: int = _session.board_size()
	var cell_size: float = grid_rect.size.x / float(n)
	var r: int = Types.row_of(_selected_cell, n)
	var c: int = Types.col_of(_selected_cell, n)
	var rect: Rect2 = (
		Rect2(
			grid_rect.position + Vector2(float(c) * cell_size, float(r) * cell_size),
			Vector2(cell_size, cell_size),
		)
		. grow(-3.0)
	)
	draw_rect(rect, COLOR_SELECTED_BORDER, false, 6.0)


func _draw_centered_text(
	font: Font,
	rect: Rect2,
	text: String,
	font_size: int,
	color: Color,
) -> void:
	if font == null:
		return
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


func _get_grid_rect() -> Rect2:
	var eff: Vector2 = _effective_size()
	var margin: float = 20.0
	var side: float = maxf(240.0, minf(eff.x - margin * 2.0, eff.y - margin * 2.0))
	var origin: Vector2 = Vector2(
		floorf((eff.x - side) * 0.5),
		floorf((eff.y - side) * 0.5),
	)
	return Rect2(origin, Vector2(side, side))


func _effective_size() -> Vector2:
	if size.x > 64.0 and size.y > 64.0:
		return size
	return custom_minimum_size


func _start_flash_animation(duration: float) -> void:
	_stop_flash_tween()
	if not animations_enabled or not is_inside_tree():
		_flash_cells.clear()
		_flash_alpha = 0.0
		queue_redraw()
		return
	_flash_alpha = 1.0
	_flash_tween = create_tween()
	var tw: MethodTweener = _flash_tween.tween_method(_set_flash_alpha, 1.0, 0.0, duration)
	if tw != null:
		_consume_tweener(tw.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT))
	var cb: CallbackTweener = _flash_tween.tween_callback(_finish_flash)
	if cb != null:
		_consume_tweener(cb)


func _set_flash_alpha(val: float) -> void:
	_flash_alpha = val
	queue_redraw()


func _finish_flash() -> void:
	_flash_cells.clear()
	_flash_alpha = 0.0
	queue_redraw()


func _stop_flash_tween() -> void:
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	_flash_tween = null
	_flash_alpha = 0.0


func _consume_tweener(_tw: Tweener) -> void:
	pass

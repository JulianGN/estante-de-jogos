extends Control
## Tabuleiro procedural de Picross com pistas em nogueira/pergaminho e arraste travado por eixo.

signal stroke_started(row: int, col: int, tool_override: int)
signal stroke_cell_entered(row: int, col: int)
signal stroke_ended

enum DragAxis { NONE, HORIZONTAL, VERTICAL }

const Types = preload("res://games/picross/logic/PicrossTypes.gd")
const PuzzleScript = preload("res://games/picross/logic/PicrossPuzzle.gd")
const SessionScript = preload("res://games/picross/logic/PicrossSession.gd")
const GridDrawer = preload("res://shared/board/BoardGridDrawer.gd")

const COLOR_FRAME: Color = Color(0.46, 0.28, 0.15, 1.0)
const COLOR_FRAME_BORDER: Color = Color(0.75, 0.49, 0.24, 1.0)
const COLOR_CLUE_PANEL: Color = Color(0.94, 0.89, 0.80, 1.0)
const COLOR_CLUE_PANEL_ALT: Color = Color(0.89, 0.82, 0.71, 1.0)
const COLOR_CLUE_ACTIVE: Color = Color(0.97, 0.78, 0.55, 1.0)
const COLOR_CLUE_TEXT: Color = Color(0.13, 0.07, 0.03, 1.0)
const COLOR_CLUE_DONE: Color = Color(0.62, 0.54, 0.45, 0.72)
const COLOR_CELL_LIGHT: Color = Color(1.0, 0.985, 0.955, 1.0)
const COLOR_CELL_ALT: Color = Color(0.95, 0.91, 0.84, 1.0)
const COLOR_GUIDE_BG: Color = Color(0.94, 0.74, 0.42, 0.28)
const COLOR_FILLED_INK: Color = Color(0.20, 0.12, 0.06, 1.0)
const COLOR_FILLED_HIGHLIGHT: Color = Color(0.35, 0.22, 0.12, 1.0)
const COLOR_CROSS_INK: Color = Color(0.74, 0.34, 0.08, 0.92)
const COLOR_GRID_THIN: Color = Color(0.62, 0.50, 0.38, 0.85)
const COLOR_GRID_MAJOR: Color = Color(0.24, 0.14, 0.08, 1.0)
const COLOR_HINT_BG: Color = Color(0.32, 0.74, 0.48, 0.42)
const COLOR_ERROR_BG: Color = Color(0.86, 0.22, 0.18, 0.55)
const COLOR_FLASH_BG: Color = Color(0.40, 0.80, 0.45, 0.46)

var animations_enabled: bool = true

var _session: SessionScript
var _dragging: bool = false
var _stroke_cancelled: bool = false
var _drag_axis: DragAxis = DragAxis.NONE
var _anchor_cell: Vector2i = Vector2i(-1, -1)
var _last_cell: Vector2i = Vector2i(-1, -1)
var _active_cell: Vector2i = Vector2i(-1, -1)
var _hint_cell: Vector2i = Vector2i(-1, -1)
var _error_cell: Vector2i = Vector2i(-1, -1)
var _flash_cells: Dictionary = {}
var _flash_alpha: float = 0.0
var _flash_tween: Tween
var _error_alpha: float = 0.0
var _error_tween: Tween
var _reveal_solution_mode: bool = false


func _init() -> void:
	custom_minimum_size = Vector2(540, 540)
	mouse_filter = Control.MOUSE_FILTER_STOP


func _exit_tree() -> void:
	_stop_flash_tween()
	_stop_error_tween()


func _gui_input(event: InputEvent) -> void:
	if _session == null or _session.puzzle == null:
		return

	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index != MOUSE_BUTTON_LEFT and mb.button_index != MOUSE_BUTTON_RIGHT:
			return
		if mb.pressed:
			var hit: Vector2i = hit_test_cell(mb.position)
			if hit.x != -1:
				var override: int = (
					Types.ToolMode.CROSS if mb.button_index == MOUSE_BUTTON_RIGHT else -1
				)
				_begin_pointer_stroke(hit, override)
				accept_event()
		elif _dragging:
			_finish_pointer_stroke()
			accept_event()
		return

	if event is InputEventMouseMotion and _dragging:
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		if not _stroke_cancelled:
			var hit: Vector2i = hit_test_cell(mm.position)
			if hit.x != -1:
				_update_pointer_stroke(hit)
		accept_event()


func _draw() -> void:
	var layout: Dictionary = _compute_layout()
	var outer_rect: Rect2 = layout["outer_rect"] as Rect2
	_draw_frame(outer_rect)
	if _session == null or _session.puzzle == null:
		return

	var grid_rect: Rect2 = layout["grid_rect"] as Rect2
	var cell_size: float = float(layout["cell_size"])
	var clue_step: float = float(layout["clue_step"])
	_draw_clues(grid_rect, cell_size, clue_step)
	_draw_cells(grid_rect, cell_size)
	_draw_grid_lines(grid_rect)


func set_session(session: SessionScript) -> void:
	_session = session
	_dragging = false
	_stroke_cancelled = false
	_active_cell = Vector2i(-1, -1)
	_hint_cell = Vector2i(-1, -1)
	_error_cell = Vector2i(-1, -1)
	_flash_cells.clear()
	_reveal_solution_mode = false
	queue_redraw()


func set_reveal_solution_mode(enabled: bool) -> void:
	_reveal_solution_mode = enabled
	if enabled:
		_dragging = false
		_stroke_cancelled = false
		_active_cell = Vector2i(-1, -1)
		_hint_cell = Vector2i(-1, -1)
		_error_cell = Vector2i(-1, -1)
	queue_redraw()


func is_reveal_solution_mode() -> bool:
	return _reveal_solution_mode


func set_hint_cell(row: int, col: int) -> void:
	_hint_cell = Vector2i(col, row) if (row >= 0 and col >= 0) else Vector2i(-1, -1)
	queue_redraw()


func cancel_active_stroke() -> void:
	_stroke_cancelled = true


func flash_completed_lines(rows: PackedInt32Array, cols: PackedInt32Array) -> void:
	if _session == null or _session.puzzle == null:
		return
	if rows.is_empty() and cols.is_empty():
		return
	_flash_cells.clear()
	for r: int in rows:
		for c: int in range(_session.puzzle.width):
			_flash_cells[Vector2i(c, r)] = true
	for c: int in cols:
		for r: int in range(_session.puzzle.height):
			_flash_cells[Vector2i(c, r)] = true
	_start_flash_animation(0.38)


func flash_error_cell(row: int, col: int) -> void:
	_error_cell = Vector2i(col, row)
	_stop_error_tween()
	if not animations_enabled or not is_inside_tree():
		_error_alpha = 0.0
		_error_cell = Vector2i(-1, -1)
		queue_redraw()
		return
	_error_alpha = 1.0
	queue_redraw()
	_error_tween = create_tween()
	var tw: MethodTweener = _error_tween.tween_method(_set_error_alpha, 1.0, 0.0, 0.45)
	if tw != null:
		_consume_tweener(tw.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT))
	var cb: CallbackTweener = _error_tween.tween_callback(_clear_error_flash)
	if cb != null:
		_consume_tweener(cb)


func flash_victory_wave() -> void:
	if _session == null or _session.puzzle == null:
		return
	_flash_cells.clear()
	for r: int in range(_session.puzzle.height):
		for c: int in range(_session.puzzle.width):
			if _session.puzzle.get_cell(r, c) == 1:
				_flash_cells[Vector2i(c, r)] = true
	_start_flash_animation(0.70)


func hit_test_cell(local_pos: Vector2) -> Vector2i:
	if _session == null or _session.puzzle == null:
		return Vector2i(-1, -1)
	var layout: Dictionary = _compute_layout()
	var grid_rect: Rect2 = layout["grid_rect"] as Rect2
	if not grid_rect.has_point(local_pos):
		return Vector2i(-1, -1)
	var cell_size: float = float(layout["cell_size"])
	var col: int = clampi(
		int((local_pos.x - grid_rect.position.x) / cell_size),
		0,
		_session.puzzle.width - 1,
	)
	var row: int = clampi(
		int((local_pos.y - grid_rect.position.y) / cell_size),
		0,
		_session.puzzle.height - 1,
	)
	return Vector2i(col, row)


func get_cell_rect(row: int, col: int) -> Rect2:
	var layout: Dictionary = _compute_layout()
	var grid_rect: Rect2 = layout["grid_rect"] as Rect2
	var cell_size: float = float(layout["cell_size"])
	return Rect2(
		grid_rect.position + Vector2(float(col) * cell_size, float(row) * cell_size),
		Vector2(cell_size, cell_size),
	)


func _begin_pointer_stroke(cell: Vector2i, tool_override: int) -> void:
	_dragging = true
	_stroke_cancelled = false
	_drag_axis = DragAxis.NONE
	_anchor_cell = cell
	_last_cell = cell
	_active_cell = cell
	queue_redraw()
	stroke_started.emit(cell.y, cell.x, tool_override)


func _update_pointer_stroke(raw_cell: Vector2i) -> void:
	if raw_cell == _last_cell:
		return
	if _drag_axis == DragAxis.NONE:
		var dx: int = absi(raw_cell.x - _anchor_cell.x)
		var dy: int = absi(raw_cell.y - _anchor_cell.y)
		if dx == 0 and dy == 0:
			return
		_drag_axis = DragAxis.HORIZONTAL if dx >= dy else DragAxis.VERTICAL

	var target: Vector2i = raw_cell
	if _drag_axis == DragAxis.HORIZONTAL:
		target = Vector2i(raw_cell.x, _anchor_cell.y)
	elif _drag_axis == DragAxis.VERTICAL:
		target = Vector2i(_anchor_cell.x, raw_cell.y)

	if target == _last_cell:
		return

	var step_dir: Vector2i = Vector2i(
		signi(target.x - _last_cell.x),
		signi(target.y - _last_cell.y),
	)
	var cursor: Vector2i = _last_cell
	while cursor != target and not _stroke_cancelled:
		cursor += step_dir
		_last_cell = cursor
		_active_cell = cursor
		stroke_cell_entered.emit(cursor.y, cursor.x)
	queue_redraw()


func _finish_pointer_stroke() -> void:
	_dragging = false
	_stroke_cancelled = false
	_drag_axis = DragAxis.NONE
	_active_cell = Vector2i(-1, -1)
	queue_redraw()
	stroke_ended.emit()


func _compute_layout() -> Dictionary:
	var eff: Vector2 = size if (size.x > 40.0 and size.y > 40.0) else custom_minimum_size
	var pad: float = 14.0
	var avail: Vector2 = Vector2(maxf(120.0, eff.x - pad * 2.0), maxf(120.0, eff.y - pad * 2.0))

	if _session == null or _session.puzzle == null:
		var side: float = minf(avail.x, avail.y)
		var origin: Vector2 = Vector2((eff.x - side) * 0.5, (eff.y - side) * 0.5)
		return {
			"outer_rect": Rect2(origin, Vector2(side, side)),
			"grid_rect": Rect2(origin, Vector2(side, side)),
			"cell_size": side / 5.0,
			"clue_step": side / 10.0,
		}

	var p: PuzzleScript = _session.puzzle
	var clue_ratio: float = 0.68 if maxi(p.width, p.height) <= 10 else 0.82
	var denom_x: float = float(p.width) + float(p.max_row_clue_count) * clue_ratio
	var denom_y: float = float(p.height) + float(p.max_col_clue_count) * clue_ratio
	var cell_size: float = floorf(minf(avail.x / denom_x, avail.y / denom_y))
	cell_size = maxf(18.0, cell_size)
	var clue_step: float = maxf(14.0, floorf(cell_size * clue_ratio))

	var row_panel_w: float = float(p.max_row_clue_count) * clue_step
	var col_panel_h: float = float(p.max_col_clue_count) * clue_step
	var grid_w: float = float(p.width) * cell_size
	var grid_h: float = float(p.height) * cell_size
	var total_w: float = row_panel_w + grid_w
	var total_h: float = col_panel_h + grid_h

	var origin_x: float = roundf((eff.x - total_w) * 0.5)
	var origin_y: float = roundf((eff.y - total_h) * 0.5)
	var outer_rect: Rect2 = Rect2(
		Vector2(origin_x - 8.0, origin_y - 8.0),
		Vector2(total_w + 16.0, total_h + 16.0),
	)
	var grid_rect: Rect2 = Rect2(
		Vector2(origin_x + row_panel_w, origin_y + col_panel_h),
		Vector2(grid_w, grid_h),
	)
	return {
		"outer_rect": outer_rect,
		"grid_rect": grid_rect,
		"cell_size": cell_size,
		"clue_step": clue_step,
	}


func _draw_frame(outer_rect: Rect2) -> void:
	var frame_box: StyleBoxFlat = StyleBoxFlat.new()
	frame_box.bg_color = COLOR_FRAME
	frame_box.border_color = COLOR_FRAME_BORDER
	frame_box.set_border_width_all(3)
	frame_box.set_corner_radius_all(12)
	frame_box.shadow_color = Color(0.02, 0.01, 0.005, 0.45)
	frame_box.shadow_size = 10
	frame_box.shadow_offset = Vector2(0, 5)
	draw_style_box(frame_box, outer_rect)


func _draw_clues(grid_rect: Rect2, cell_size: float, clue_step: float) -> void:
	var p: PuzzleScript = _session.puzzle
	var font: Font = get_theme_default_font()
	var clue_font_size: int = clampi(int(round(clue_step * 0.72)), 16, 36)

	var corner_rect: Rect2 = Rect2(
		grid_rect.position.x - float(p.max_row_clue_count) * clue_step,
		grid_rect.position.y - float(p.max_col_clue_count) * clue_step,
		float(p.max_row_clue_count) * clue_step,
		float(p.max_col_clue_count) * clue_step,
	)
	draw_rect(corner_rect, COLOR_CLUE_PANEL_ALT)

	for r: int in range(p.height):
		var strip_w: float = float(p.max_row_clue_count) * clue_step
		var strip_rect: Rect2 = Rect2(
			grid_rect.position.x - strip_w,
			grid_rect.position.y + float(r) * cell_size,
			strip_w,
			cell_size,
		)
		var bg: Color = COLOR_CLUE_PANEL if (r % 2 == 0) else COLOR_CLUE_PANEL_ALT
		if _active_cell.y == r:
			bg = COLOR_CLUE_ACTIVE
		draw_rect(strip_rect, bg)
		if font == null:
			continue
		var clues: PackedInt32Array = p.row_clues[r]
		var completion: PackedByteArray = p.get_row_clue_completion(_session.board, r)
		var pad_count: int = p.max_row_clue_count - clues.size()
		for k: int in range(clues.size()):
			var slot_rect: Rect2 = Rect2(
				strip_rect.position.x + float(pad_count + k) * clue_step,
				strip_rect.position.y,
				clue_step,
				cell_size,
			)
			var is_done: bool = k < completion.size() and completion[k] == 1
			var col_text: Color = COLOR_CLUE_DONE if is_done else COLOR_CLUE_TEXT
			_draw_centered_text(font, slot_rect, str(clues[k]), clue_font_size, col_text)

	for c: int in range(p.width):
		var strip_h: float = float(p.max_col_clue_count) * clue_step
		var strip_rect: Rect2 = Rect2(
			grid_rect.position.x + float(c) * cell_size,
			grid_rect.position.y - strip_h,
			cell_size,
			strip_h,
		)
		var bg: Color = COLOR_CLUE_PANEL if (c % 2 == 0) else COLOR_CLUE_PANEL_ALT
		if _active_cell.x == c:
			bg = COLOR_CLUE_ACTIVE
		draw_rect(strip_rect, bg)
		if font == null:
			continue
		var clues: PackedInt32Array = p.col_clues[c]
		var completion: PackedByteArray = p.get_col_clue_completion(_session.board, c)
		var pad_count: int = p.max_col_clue_count - clues.size()
		for k: int in range(clues.size()):
			var slot_rect: Rect2 = Rect2(
				strip_rect.position.x,
				strip_rect.position.y + float(pad_count + k) * clue_step,
				cell_size,
				clue_step,
			)
			var is_done: bool = k < completion.size() and completion[k] == 1
			var col_text: Color = COLOR_CLUE_DONE if is_done else COLOR_CLUE_TEXT
			_draw_centered_text(font, slot_rect, str(clues[k]), clue_font_size, col_text)

	var div_w: float = GridDrawer.MIN_LINE_WIDTH
	var half_div: float = div_w * 0.5
	var row_strip_w: float = float(p.max_row_clue_count) * clue_step
	for r: int in range(5, p.height, 5):
		var y: float = roundf(grid_rect.position.y + float(r) * cell_size)
		draw_rect(
			Rect2(grid_rect.position.x - row_strip_w, y - half_div, row_strip_w, div_w),
			COLOR_FRAME,
		)
	var col_strip_h: float = float(p.max_col_clue_count) * clue_step
	for c: int in range(5, p.width, 5):
		var x: float = roundf(grid_rect.position.x + float(c) * cell_size)
		draw_rect(
			Rect2(x - half_div, grid_rect.position.y - col_strip_h, div_w, col_strip_h),
			COLOR_FRAME,
		)


func _draw_cells(grid_rect: Rect2, cell_size: float) -> void:
	var p: PuzzleScript = _session.puzzle
	for r: int in range(p.height):
		for c: int in range(p.width):
			var rect: Rect2 = Rect2(
				grid_rect.position + Vector2(float(c) * cell_size, float(r) * cell_size),
				Vector2(cell_size, cell_size),
			)
			var checker: bool = ((r / 5) + (c / 5)) % 2 == 1
			draw_rect(rect, COLOR_CELL_ALT if checker else COLOR_CELL_LIGHT)

			if _reveal_solution_mode:
				if p.get_cell(r, c) == 1:
					_draw_filled_cell(rect)
			else:
				if _active_cell.x == c or _active_cell.y == r:
					draw_rect(rect, COLOR_GUIDE_BG)
				if _hint_cell == Vector2i(c, r):
					draw_rect(rect, COLOR_HINT_BG)

				var st: int = _session.get_cell_state(r, c)
				if st == Types.CellState.FILLED:
					_draw_filled_cell(rect)
				elif st == Types.CellState.CROSSED and _session.status != Types.MatchStatus.WON:
					_draw_cross_cell(rect)

			var coord: Vector2i = Vector2i(c, r)
			if _flash_alpha > 0.01 and _flash_cells.has(coord):
				var fc: Color = COLOR_FLASH_BG
				fc.a *= _flash_alpha
				draw_rect(rect, fc)
			if _error_alpha > 0.01 and _error_cell == coord:
				var ec: Color = COLOR_ERROR_BG
				ec.a *= _error_alpha
				draw_rect(rect, ec)


func _draw_filled_cell(rect: Rect2) -> void:
	var inset: float = maxf(2.0, rect.size.x * 0.08)
	var inner: Rect2 = rect.grow(-inset)
	draw_rect(inner, COLOR_FILLED_INK)
	var shine: Rect2 = Rect2(
		inner.position,
		Vector2(inner.size.x, maxf(2.0, inner.size.y * 0.22)),
	)
	draw_rect(shine, COLOR_FILLED_HIGHLIGHT)


func _draw_cross_cell(rect: Rect2) -> void:
	var pad: float = maxf(4.0, rect.size.x * 0.26)
	var tl: Vector2 = rect.position + Vector2(pad, pad)
	var br: Vector2 = rect.position + rect.size - Vector2(pad, pad)
	var tr: Vector2 = Vector2(br.x, tl.y)
	var bl: Vector2 = Vector2(tl.x, br.y)
	var thickness: float = GridDrawer.clamp_line_width(rect.size.x * 0.09)
	draw_line(tl, br, COLOR_CROSS_INK, thickness)
	draw_line(tr, bl, COLOR_CROSS_INK, thickness)


func _draw_grid_lines(grid_rect: Rect2) -> void:
	var p: PuzzleScript = _session.puzzle
	(
		GridDrawer
		. draw_grid(
			self,
			grid_rect,
			p.width,
			p.height,
			5,
			{
				"thin_color": COLOR_GRID_THIN,
				"major_color": COLOR_GRID_MAJOR,
			},
		)
	)


func _draw_centered_text(
	font: Font,
	rect: Rect2,
	text: String,
	font_size: int,
	color: Color,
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


func _set_error_alpha(alpha: float) -> void:
	_error_alpha = alpha
	queue_redraw()


func _clear_error_flash() -> void:
	_error_alpha = 0.0
	_error_cell = Vector2i(-1, -1)
	queue_redraw()


func _stop_flash_tween() -> void:
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	_flash_tween = null


func _stop_error_tween() -> void:
	if _error_tween != null and _error_tween.is_valid():
		_error_tween.kill()
	_error_tween = null


func _consume_tweener(_tw: Tweener) -> void:
	pass

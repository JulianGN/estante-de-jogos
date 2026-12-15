extends Control
## Tabuleiro procedural do Campo Minado via _draw (pack-ready, sem class_name).

signal cell_tapped(cell_index: int)
signal cell_long_pressed(cell_index: int)

const Types = preload("res://games/minesweeper/logic/MinesweeperTypes.gd")
const SessionScript = preload("res://games/minesweeper/logic/MinesweeperSession.gd")

const LONG_PRESS_SEC: float = 0.32
const FRAME_PADDING: float = 12.0
const COLOR_FRAME: Color = Color(0.42, 0.25, 0.13, 1.0)
const COLOR_BRASS: Color = Color(0.84, 0.62, 0.28, 1.0)
const COLOR_GRID_BG: Color = Color(0.28, 0.17, 0.09, 1.0)
const COLOR_CLOSED_FILL: Color = Color(0.79, 0.65, 0.47, 1.0)
const COLOR_CLOSED_LIGHT: Color = Color(0.91, 0.80, 0.64, 1.0)
const COLOR_CLOSED_DARK: Color = Color(0.56, 0.41, 0.25, 1.0)
const COLOR_OPEN_FILL: Color = Color(0.95, 0.91, 0.83, 1.0)
const COLOR_OPEN_BORDER: Color = Color(0.79, 0.71, 0.59, 1.0)
const COLOR_EXPLODED_BG: Color = Color(0.76, 0.22, 0.18, 1.0)
const COLOR_FLAG_RED: Color = Color(0.78, 0.18, 0.17, 1.0)
const COLOR_MINE_DARK: Color = Color(0.16, 0.11, 0.08, 1.0)
const COLOR_HINT_RING: Color = Color(0.98, 0.75, 0.22, 0.95)

const NUMBER_COLORS: Dictionary = {
	1: Color(0.14, 0.38, 0.72, 1.0),
	2: Color(0.16, 0.50, 0.26, 1.0),
	3: Color(0.75, 0.20, 0.18, 1.0),
	4: Color(0.35, 0.20, 0.56, 1.0),
	5: Color(0.58, 0.22, 0.10, 1.0),
	6: Color(0.12, 0.50, 0.52, 1.0),
	7: Color(0.18, 0.12, 0.08, 1.0),
	8: Color(0.42, 0.36, 0.30, 1.0),
}

var animations_enabled: bool = true

var _session: SessionScript
var _hint_cell: int = -1
var _pressed_cell: int = -1
var _press_pos: Vector2 = Vector2.ZERO
var _long_press_triggered: bool = false
var _long_press_timer: Timer

var _anim_cells: Dictionary = {}
var _anim_progress: float = 1.0
var _anim_tween: Tween


func _init() -> void:
	custom_minimum_size = Vector2(540, 680)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_long_press_timer = Timer.new()
	_long_press_timer.one_shot = true
	_long_press_timer.wait_time = LONG_PRESS_SEC
	add_child(_long_press_timer)
	var err: Error = _long_press_timer.timeout.connect(_on_long_press_timeout)
	if err != OK:
		push_warning("MinesweeperBoard: falha ao conectar timer (%d)." % err)


func _exit_tree() -> void:
	_stop_animation()


func _gui_input(event: InputEvent) -> void:
	if _session == null or _session.is_game_over():
		return
	if event is InputEventMouseButton:
		var mouse_evt: InputEventMouseButton = event as InputEventMouseButton
		if mouse_evt.button_index == MOUSE_BUTTON_RIGHT and mouse_evt.pressed:
			var r_cell: int = get_cell_at_position(mouse_evt.position)
			if r_cell != -1:
				cell_long_pressed.emit(r_cell)
			accept_event()
			return
		if mouse_evt.button_index != MOUSE_BUTTON_LEFT:
			return
		if mouse_evt.pressed:
			_pressed_cell = get_cell_at_position(mouse_evt.position)
			_press_pos = mouse_evt.position
			_long_press_triggered = false
			if _pressed_cell != -1:
				_long_press_timer.start()
		else:
			_long_press_timer.stop()
			var release_cell: int = get_cell_at_position(mouse_evt.position)
			if not _long_press_triggered and _pressed_cell != -1 and release_cell == _pressed_cell:
				cell_tapped.emit(release_cell)
			_pressed_cell = -1
			_long_press_triggered = false
		accept_event()
		return

	if event is InputEventMouseMotion and _pressed_cell != -1:
		var motion_evt: InputEventMouseMotion = event as InputEventMouseMotion
		if motion_evt.position.distance_to(_press_pos) > 22.0:
			_long_press_timer.stop()
			_pressed_cell = -1


func set_session(session: SessionScript) -> void:
	_stop_animation()
	_session = session
	_hint_cell = -1
	_pressed_cell = -1
	_long_press_triggered = false
	queue_redraw()


func set_hint_cell(cell_index: int) -> void:
	_hint_cell = cell_index
	queue_redraw()


func play_reveal_animation(opened_cells: Array[int]) -> void:
	_stop_animation()
	if not animations_enabled or not is_inside_tree() or opened_cells.is_empty():
		queue_redraw()
		return
	_anim_cells.clear()
	for idx in opened_cells:
		_anim_cells[idx] = true
	_anim_progress = 0.0
	queue_redraw()
	_anim_tween = create_tween()
	var tw: MethodTweener = _anim_tween.tween_method(_set_anim_progress, 0.0, 1.0, 0.14)
	if tw != null:
		_consume_tweener(tw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT))
	var cb: CallbackTweener = _anim_tween.tween_callback(_finish_animation)
	if cb != null:
		_consume_tweener(cb)


func flush_animation() -> void:
	_stop_animation()
	queue_redraw()


func get_grid_rect() -> Rect2:
	var eff: Vector2 = _effective_size()
	var cols: int = _cols()
	var rows: int = _rows()
	var avail_w: float = maxf(180.0, eff.x - FRAME_PADDING * 2.0 - 16.0)
	var avail_h: float = maxf(180.0, eff.y - FRAME_PADDING * 2.0 - 16.0)
	var cell_side: float = floorf(minf(avail_w / float(cols), avail_h / float(rows)))
	var grid_w: float = cell_side * float(cols)
	var grid_h: float = cell_side * float(rows)
	var origin: Vector2 = Vector2(roundf((eff.x - grid_w) * 0.5), roundf((eff.y - grid_h) * 0.5))
	return Rect2(origin, Vector2(grid_w, grid_h))


func get_cell_rect(cell_index: int) -> Rect2:
	var grid: Rect2 = get_grid_rect()
	var cols: int = _cols()
	var cell_side: float = grid.size.x / float(cols)
	var row: int = Types.row_of(cell_index, cols)
	var col: int = Types.col_of(cell_index, cols)
	var pos: Vector2 = grid.position + Vector2(float(col) * cell_side, float(row) * cell_side)
	return Rect2(pos, Vector2(cell_side, cell_side))


func get_cell_at_position(pos: Vector2) -> int:
	if _session == null:
		return -1
	var grid: Rect2 = get_grid_rect()
	if not grid.has_point(pos):
		return -1
	var cell_side: float = grid.size.x / float(_session.cols)
	var col: int = clampi(int((pos.x - grid.position.x) / cell_side), 0, _session.cols - 1)
	var row: int = clampi(int((pos.y - grid.position.y) / cell_side), 0, _session.rows - 1)
	return Types.index_of(row, col, _session.cols)


func _draw() -> void:
	var grid: Rect2 = get_grid_rect()
	var outer: Rect2 = Rect2(
		grid.position - Vector2(12.0, 12.0),
		grid.size + Vector2(24.0, 24.0),
	)
	_draw_frame(outer, grid)
	if _session == null:
		return
	var font: Font = get_theme_default_font()
	var total: int = _session.cols * _session.rows
	for idx in range(total):
		_draw_cell(idx, get_cell_rect(idx), font)
	if _hint_cell >= 0 and _hint_cell < total:
		var hint_rect: Rect2 = get_cell_rect(_hint_cell).grow(-2.0)
		draw_rect(hint_rect, COLOR_HINT_RING, false, 4.0)


func _draw_frame(outer: Rect2, grid: Rect2) -> void:
	var frame_box: StyleBoxFlat = StyleBoxFlat.new()
	frame_box.bg_color = COLOR_FRAME
	frame_box.border_width_left = 3
	frame_box.border_width_top = 3
	frame_box.border_width_right = 3
	frame_box.border_width_bottom = 5
	frame_box.border_color = COLOR_BRASS
	frame_box.border_blend = true
	frame_box.set_corner_radius_all(18)
	frame_box.shadow_color = Color(0.03, 0.015, 0.005, 0.44)
	frame_box.shadow_size = 10
	frame_box.shadow_offset = Vector2(0, 5)
	draw_style_box(frame_box, outer)

	var inner: StyleBoxFlat = StyleBoxFlat.new()
	inner.bg_color = COLOR_GRID_BG
	inner.set_corner_radius_all(8)
	draw_style_box(inner, grid.grow(4.0))


func _draw_cell(idx: int, raw_rect: Rect2, font: Font) -> void:
	var cell_rect: Rect2 = raw_rect.grow(-1.0)
	var is_rev: bool = _session.revealed[idx] == 1
	var is_flag: bool = _session.flagged[idx] == 1
	var is_mine: bool = _session.generated and _session.mines[idx] == 1
	var show_lost: bool = _session.is_lost()

	if is_rev:
		if is_mine:
			_draw_open_mine_cell(cell_rect, idx == _session.exploded_index)
		else:
			_draw_open_number_cell(idx, cell_rect, font)
		return

	if show_lost and is_mine and not is_flag:
		_draw_open_mine_cell(cell_rect, false)
		return

	_draw_closed_cell(cell_rect)
	if is_flag:
		_draw_flag(cell_rect)
		if show_lost and not is_mine:
			_draw_wrong_flag_cross(cell_rect)


func _draw_closed_cell(rect: Rect2) -> void:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = COLOR_CLOSED_FILL
	box.border_width_left = 2
	box.border_width_top = 2
	box.border_width_right = 2
	box.border_width_bottom = 3
	box.border_color = COLOR_CLOSED_DARK
	box.set_corner_radius_all(4)
	draw_style_box(box, rect)
	draw_line(
		rect.position + Vector2(3.0, 2.0),
		Vector2(rect.end.x - 3.0, rect.position.y + 2.0),
		COLOR_CLOSED_LIGHT,
		2.0,
	)


func _draw_open_number_cell(idx: int, rect: Rect2, font: Font) -> void:
	var draw_rect_box: Rect2 = rect
	if _anim_cells.has(idx) and _anim_progress < 1.0:
		var scale_v: float = lerpf(0.75, 1.0, _anim_progress)
		var center: Vector2 = rect.get_center()
		draw_rect_box = Rect2(center - rect.size * scale_v * 0.5, rect.size * scale_v)

	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = COLOR_OPEN_FILL
	box.border_width_left = 1
	box.border_width_top = 1
	box.border_width_right = 1
	box.border_width_bottom = 1
	box.border_color = COLOR_OPEN_BORDER
	box.set_corner_radius_all(3)
	draw_style_box(box, draw_rect_box)

	var count: int = _session.counts[idx]
	if count <= 0 or font == null:
		return
	var color: Color = NUMBER_COLORS.get(count, COLOR_MINE_DARK) as Color
	if _session.count_adjacent_flags(idx) > count:
		color = COLOR_EXPLODED_BG
	var fsize: int = maxi(14, int(round(draw_rect_box.size.x * 0.56)))
	var baseline_y: float = (
		draw_rect_box.position.y
		+ (draw_rect_box.size.y + font.get_ascent(fsize) - font.get_descent(fsize)) * 0.5
	)
	draw_string(
		font,
		Vector2(draw_rect_box.position.x, baseline_y),
		str(count),
		HORIZONTAL_ALIGNMENT_CENTER,
		draw_rect_box.size.x,
		fsize,
		color,
	)


func _draw_open_mine_cell(rect: Rect2, exploded: bool) -> void:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = COLOR_EXPLODED_BG if exploded else COLOR_OPEN_FILL
	box.border_width_left = 1
	box.border_width_top = 1
	box.border_width_right = 1
	box.border_width_bottom = 1
	box.border_color = COLOR_OPEN_BORDER
	box.set_corner_radius_all(3)
	draw_style_box(box, rect)

	var center: Vector2 = rect.get_center()
	var r: float = rect.size.x * 0.25
	var spike_r: float = r * 1.45
	for i in range(4):
		var angle: float = float(i) * PI * 0.25
		var delta: Vector2 = Vector2(cos(angle), sin(angle)) * spike_r
		draw_line(center - delta, center + delta, COLOR_MINE_DARK, maxf(2.0, r * 0.26))
	draw_circle(center, r, COLOR_MINE_DARK)
	draw_circle(center - Vector2(r * 0.28, r * 0.28), r * 0.24, Color(0.95, 0.92, 0.86, 0.80))


func _draw_flag(rect: Rect2) -> void:
	var c: Vector2 = rect.get_center()
	var s: float = rect.size.x * 0.30
	var pole_x: float = c.x - s * 0.22
	draw_line(
		Vector2(pole_x, c.y + s * 0.82),
		Vector2(pole_x, c.y - s * 0.85),
		COLOR_MINE_DARK,
		maxf(2.0, s * 0.20),
	)
	draw_line(
		Vector2(c.x - s * 0.58, c.y + s * 0.84),
		Vector2(c.x + s * 0.45, c.y + s * 0.84),
		COLOR_MINE_DARK,
		maxf(2.5, s * 0.24),
	)
	var banner: PackedVector2Array = PackedVector2Array(
		[
			Vector2(pole_x, c.y - s * 0.82),
			Vector2(c.x + s * 0.78, c.y - s * 0.35),
			Vector2(pole_x, c.y + s * 0.12),
		]
	)
	draw_colored_polygon(banner, COLOR_FLAG_RED)


func _draw_wrong_flag_cross(rect: Rect2) -> void:
	var pad: float = rect.size.x * 0.18
	draw_line(
		rect.position + Vector2(pad, pad),
		rect.end - Vector2(pad, pad),
		COLOR_EXPLODED_BG,
		3.0,
	)
	draw_line(
		Vector2(rect.end.x - pad, rect.position.y + pad),
		Vector2(rect.position.x + pad, rect.end.y - pad),
		COLOR_EXPLODED_BG,
		3.0,
	)


func _on_long_press_timeout() -> void:
	if _pressed_cell == -1 or _session == null or _session.is_game_over():
		return
	_long_press_triggered = true
	var cell: int = _pressed_cell
	_pressed_cell = -1
	cell_long_pressed.emit(cell)


func _cols() -> int:
	return _session.cols if _session != null else 10


func _rows() -> int:
	return _session.rows if _session != null else 14


func _effective_size() -> Vector2:
	if size.x > 32.0 and size.y > 32.0:
		return size
	return custom_minimum_size


func _set_anim_progress(val: float) -> void:
	_anim_progress = val
	queue_redraw()


func _finish_animation() -> void:
	_anim_cells.clear()
	_anim_progress = 1.0
	_anim_tween = null
	queue_redraw()


func _stop_animation() -> void:
	if _anim_tween != null and _anim_tween.is_valid():
		_anim_tween.kill()
	_anim_tween = null
	_anim_cells.clear()
	_anim_progress = 1.0


func _consume_tweener(_tw: Tweener) -> void:
	pass

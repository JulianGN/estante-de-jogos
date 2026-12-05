extends Control
## Tabuleiro procedural do 2048 via _draw (pack-ready, sem class_name).
## Estética em nogueira, marfim e latão com suporte a swipe e animações Tween.

signal swipe_detected(direction: int)

const Types = preload("res://games/2048/logic/Game2048Types.gd")
const SessionScript = preload("res://games/2048/logic/Game2048Session.gd")

const SWIPE_THRESHOLD: float = 40.0
const FRAME_PADDING: float = 14.0
const GRID_INSET: float = 12.0
const TILE_GAP_RATIO: float = 0.085

const COLOR_FRAME: Color = Color(0.18, 0.11, 0.07, 1.0)
const COLOR_FRAME_BORDER: Color = Color(0.47, 0.33, 0.21, 1.0)
const COLOR_GRID_BG: Color = Color(0.20, 0.12, 0.07, 1.0)
const COLOR_EMPTY_CELL: Color = Color(0.29, 0.18, 0.11, 1.0)
const COLOR_TEXT_DARK: Color = Color(0.16, 0.10, 0.06, 1.0)
const COLOR_TEXT_LIGHT: Color = Color(0.99, 0.96, 0.91, 1.0)

const TILE_PALETTE: Dictionary = {
	2: {"bg": Color(0.96, 0.91, 0.82, 1.0), "border": Color(0.82, 0.72, 0.58, 1.0), "dark": true},
	4: {"bg": Color(0.93, 0.84, 0.70, 1.0), "border": Color(0.78, 0.65, 0.48, 1.0), "dark": true},
	8: {"bg": Color(0.89, 0.63, 0.36, 1.0), "border": Color(0.96, 0.76, 0.50, 1.0), "dark": false},
	16: {"bg": Color(0.85, 0.48, 0.22, 1.0), "border": Color(0.94, 0.64, 0.38, 1.0), "dark": false},
	32: {"bg": Color(0.80, 0.36, 0.18, 1.0), "border": Color(0.91, 0.52, 0.34, 1.0), "dark": false},
	64: {"bg": Color(0.72, 0.24, 0.15, 1.0), "border": Color(0.88, 0.41, 0.31, 1.0), "dark": false},
	128: {"bg": Color(0.87, 0.69, 0.33, 1.0), "border": Color(0.97, 0.83, 0.50, 1.0), "dark": true},
	256: {"bg": Color(0.86, 0.64, 0.24, 1.0), "border": Color(0.98, 0.80, 0.44, 1.0), "dark": true},
	512:
	{"bg": Color(0.84, 0.58, 0.17, 1.0), "border": Color(0.99, 0.77, 0.38, 1.0), "dark": false},
	1024:
	{"bg": Color(0.78, 0.50, 0.12, 1.0), "border": Color(0.99, 0.78, 0.36, 1.0), "dark": false},
	2048:
	{"bg": Color(0.93, 0.75, 0.30, 1.0), "border": Color(1.00, 0.92, 0.64, 1.0), "dark": true},
}

var animations_enabled: bool = true

var _session: SessionScript
var _dragging: bool = false
var _swipe_consumed: bool = false
var _drag_start: Vector2 = Vector2.ZERO

var _anim_phase: int = 0
var _slide_progress: float = 0.0
var _pop_progress: float = 1.0
var _anim_movements: Array[Dictionary] = []
var _anim_merges: Dictionary = {}
var _anim_spawn_index: int = -1
var _anim_tween: Tween


func _init() -> void:
	custom_minimum_size = Vector2(540, 540)
	mouse_filter = Control.MOUSE_FILTER_STOP


func _exit_tree() -> void:
	_stop_animation()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mouse_evt: InputEventMouseButton = event as InputEventMouseButton
		if mouse_evt.button_index != MOUSE_BUTTON_LEFT:
			return
		if mouse_evt.pressed:
			_dragging = true
			_swipe_consumed = false
			_drag_start = mouse_evt.position
			accept_event()
		else:
			if _dragging and not _swipe_consumed:
				_try_emit_swipe(mouse_evt.position - _drag_start)
			_dragging = false
			_swipe_consumed = false
			accept_event()
		return

	if event is InputEventMouseMotion and _dragging and not _swipe_consumed:
		var motion_evt: InputEventMouseMotion = event as InputEventMouseMotion
		if _try_emit_swipe(motion_evt.position - _drag_start):
			_swipe_consumed = true
			_dragging = false
			accept_event()


func set_session(session: SessionScript) -> void:
	_stop_animation()
	_session = session
	queue_redraw()


func play_move_animation(move_result: Dictionary) -> void:
	_stop_animation()
	if not animations_enabled or not is_inside_tree():
		queue_redraw()
		return

	_anim_movements.clear()
	var raw_moves: Variant = move_result.get("movements", [])
	if raw_moves is Array:
		for item: Variant in raw_moves as Array:
			if item is Dictionary:
				_anim_movements.append(item as Dictionary)

	_anim_merges.clear()
	var raw_merges: Variant = move_result.get("merges", [])
	if raw_merges is Array:
		for m: Variant in raw_merges as Array:
			if m is Dictionary:
				_anim_merges[int((m as Dictionary).get("index", -1))] = true

	_anim_spawn_index = int(move_result.get("spawned_index", -1))

	if _anim_movements.is_empty():
		_anim_phase = 2
		_pop_progress = 0.0
	else:
		_anim_phase = 1
		_slide_progress = 0.0
		_pop_progress = 0.0

	queue_redraw()
	_anim_tween = create_tween()
	if _anim_phase == 1:
		var slide_tw: MethodTweener = _anim_tween.tween_method(_set_slide_progress, 0.0, 1.0, 0.085)
		if slide_tw != null:
			_consume_tweener(slide_tw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT))
		var phase_cb: CallbackTweener = _anim_tween.tween_callback(_enter_pop_phase)
		if phase_cb != null:
			_consume_tweener(phase_cb)

	var pop_tw: MethodTweener = _anim_tween.tween_method(_set_pop_progress, 0.0, 1.0, 0.11)
	if pop_tw != null:
		_consume_tweener(pop_tw.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT))
	var end_cb: CallbackTweener = _anim_tween.tween_callback(_finish_animation)
	if end_cb != null:
		_consume_tweener(end_cb)


func flush_animation() -> void:
	_stop_animation()
	queue_redraw()


func get_grid_rect() -> Rect2:
	var eff: Vector2 = _effective_size()
	var margin: float = FRAME_PADDING
	var side: float = maxf(180.0, minf(eff.x, eff.y) - margin * 2.0)
	var origin: Vector2 = Vector2(roundf((eff.x - side) * 0.5), roundf((eff.y - side) * 0.5))
	return Rect2(origin, Vector2(side, side))


func get_cell_rect(cell_index: int) -> Rect2:
	var grid_rect: Rect2 = get_grid_rect()
	var board_size: int = _current_board_size()
	var inner_side: float = maxf(64.0, grid_rect.size.x - GRID_INSET * 2.0)
	var gap: float = maxf(6.0, roundf(inner_side * TILE_GAP_RATIO / float(board_size)))
	var total_gaps: float = gap * float(maxi(0, board_size - 1))
	var cell_side: float = (inner_side - total_gaps) / float(board_size)
	var row: int = Types.row_of(cell_index, board_size)
	var col: int = Types.col_of(cell_index, board_size)
	var pos: Vector2 = (
		grid_rect.position
		+ Vector2(GRID_INSET, GRID_INSET)
		+ Vector2(float(col) * (cell_side + gap), float(row) * (cell_side + gap))
	)
	return Rect2(pos, Vector2(cell_side, cell_side))


func _draw() -> void:
	var grid_rect: Rect2 = get_grid_rect()
	var outer_rect: Rect2 = Rect2(
		grid_rect.position - Vector2(FRAME_PADDING, FRAME_PADDING),
		grid_rect.size + Vector2(FRAME_PADDING * 2.0, FRAME_PADDING * 2.0),
	)
	_draw_frame(outer_rect, grid_rect)
	_draw_empty_cells()
	_draw_tiles()


func _draw_frame(outer_rect: Rect2, grid_rect: Rect2) -> void:
	var frame_box: StyleBoxFlat = StyleBoxFlat.new()
	frame_box.bg_color = COLOR_FRAME
	frame_box.border_width_left = 3
	frame_box.border_width_top = 3
	frame_box.border_width_right = 3
	frame_box.border_width_bottom = 6
	frame_box.border_color = COLOR_FRAME_BORDER
	frame_box.border_blend = true
	frame_box.set_corner_radius_all(22)
	frame_box.shadow_color = Color(0.03, 0.015, 0.005, 0.48)
	frame_box.shadow_size = 10
	frame_box.shadow_offset = Vector2(0, 5)
	draw_style_box(frame_box, outer_rect)

	var inner_box: StyleBoxFlat = StyleBoxFlat.new()
	inner_box.bg_color = COLOR_GRID_BG
	inner_box.set_corner_radius_all(16)
	draw_style_box(inner_box, grid_rect)


func _draw_empty_cells() -> void:
	var board_size: int = _current_board_size()
	var total: int = board_size * board_size
	var empty_box: StyleBoxFlat = StyleBoxFlat.new()
	empty_box.bg_color = COLOR_EMPTY_CELL
	empty_box.set_corner_radius_all(12 if board_size <= 4 else 10)
	for i in range(total):
		draw_style_box(empty_box, get_cell_rect(i))


func _draw_tiles() -> void:
	if _session == null:
		return
	var font: Font = get_theme_default_font()
	if _anim_phase == 1:
		for move_info in _anim_movements:
			var from_idx: int = int(move_info.get("from", 0))
			var to_idx: int = int(move_info.get("to", 0))
			var val: int = int(move_info.get("value", 0))
			if val <= 0:
				continue
			var from_rect: Rect2 = get_cell_rect(from_idx)
			var to_rect: Rect2 = get_cell_rect(to_idx)
			var interp_pos: Vector2 = from_rect.position.lerp(to_rect.position, _slide_progress)
			var rect: Rect2 = Rect2(interp_pos, from_rect.size)
			_draw_tile(rect, val, 1.0, font)
		return

	var total: int = _session.board.size()
	for idx in range(total):
		var val: int = _session.board[idx]
		if val <= 0:
			continue
		var tile_scale: float = 1.0
		if _anim_phase == 2:
			if idx == _anim_spawn_index:
				tile_scale = lerpf(0.25, 1.0, _pop_progress)
			elif _anim_merges.has(idx):
				tile_scale = 1.0 + 0.14 * sin(clampf(_pop_progress, 0.0, 1.0) * PI)
		_draw_tile(get_cell_rect(idx), val, tile_scale, font)


func _draw_tile(base_rect: Rect2, value: int, tile_scale: float, font: Font) -> void:
	var center: Vector2 = base_rect.get_center()
	var scaled_size: Vector2 = base_rect.size * tile_scale
	var rect: Rect2 = Rect2(center - scaled_size * 0.5, scaled_size)
	var style_info: Dictionary = _tile_style(value)

	var tile_box: StyleBoxFlat = StyleBoxFlat.new()
	tile_box.bg_color = style_info["bg"] as Color
	tile_box.border_width_left = 2
	tile_box.border_width_top = 2
	tile_box.border_width_right = 2
	tile_box.border_width_bottom = 4
	tile_box.border_color = style_info["border"] as Color
	tile_box.set_corner_radius_all(12 if _current_board_size() <= 4 else 10)
	if value >= 2048:
		tile_box.shadow_color = Color(0.95, 0.78, 0.35, 0.35)
		tile_box.shadow_size = 8
	draw_style_box(tile_box, rect)

	if font == null:
		return

	var text: String = str(value)
	var ratio: float = 0.48
	if text.length() == 3:
		ratio = 0.40
	elif text.length() == 4:
		ratio = 0.32
	elif text.length() >= 5:
		ratio = 0.25

	var font_size: int = maxi(14, int(round(rect.size.x * ratio)))
	var text_color: Color = COLOR_TEXT_DARK if bool(style_info["dark"]) else COLOR_TEXT_LIGHT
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
		text_color,
	)


func _tile_style(value: int) -> Dictionary:
	if TILE_PALETTE.has(value):
		return TILE_PALETTE[value] as Dictionary
	return {
		"bg": Color(0.15, 0.11, 0.09, 1.0),
		"border": Color(0.92, 0.73, 0.34, 1.0),
		"dark": false,
	}


func _try_emit_swipe(delta: Vector2) -> bool:
	if delta.length() < SWIPE_THRESHOLD:
		return false
	var dir: int
	if absf(delta.x) >= absf(delta.y):
		dir = Types.Direction.RIGHT if delta.x > 0.0 else Types.Direction.LEFT
	else:
		dir = Types.Direction.DOWN if delta.y > 0.0 else Types.Direction.UP
	swipe_detected.emit(dir)
	return true


func _current_board_size() -> int:
	if _session != null and _session.board_size > 0:
		return _session.board_size
	return Types.CLASSIC_SIZE


func _effective_size() -> Vector2:
	if size.x > 32.0 and size.y > 32.0:
		return size
	return custom_minimum_size


func _set_slide_progress(val: float) -> void:
	_slide_progress = val
	queue_redraw()


func _enter_pop_phase() -> void:
	_anim_phase = 2
	_pop_progress = 0.0
	queue_redraw()


func _set_pop_progress(val: float) -> void:
	_pop_progress = val
	queue_redraw()


func _finish_animation() -> void:
	_anim_phase = 0
	_slide_progress = 0.0
	_pop_progress = 1.0
	_anim_movements.clear()
	_anim_merges.clear()
	_anim_spawn_index = -1
	_anim_tween = null
	queue_redraw()


func _stop_animation() -> void:
	if _anim_tween != null and _anim_tween.is_valid():
		_anim_tween.kill()
	_anim_tween = null
	_anim_phase = 0
	_slide_progress = 0.0
	_pop_progress = 1.0
	_anim_movements.clear()
	_anim_merges.clear()
	_anim_spawn_index = -1


func _consume_tweener(_tw: Tweener) -> void:
	pass

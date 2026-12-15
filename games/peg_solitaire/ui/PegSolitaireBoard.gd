extends Control
## Tabuleiro procedural do Resta Um via _draw (pack-ready, sem class_name).
## Estética em nogueira, marfim e latão com Tap-to-Move, arraste e Tween de salto.

signal cell_tapped(cell_index: int)
signal move_requested(from_index: int, to_index: int)

const Types = preload("res://games/peg_solitaire/logic/PegSolitaireTypes.gd")
const BoardDef = preload("res://games/peg_solitaire/logic/PegSolitaireBoardDef.gd")
const SessionScript = preload("res://games/peg_solitaire/logic/PegSolitaireSession.gd")

const FRAME_PADDING: float = 16.0
const COLOR_WOOD_OUTER: Color = Color(0.36, 0.21, 0.11, 1.0)
const COLOR_WOOD_INNER: Color = Color(0.49, 0.30, 0.16, 1.0)
const COLOR_BRASS: Color = Color(0.84, 0.62, 0.28, 1.0)
const COLOR_SHADOW: Color = Color(0.03, 0.015, 0.005, 0.42)
const COLOR_HOLE_FILL: Color = Color(0.18, 0.10, 0.05, 1.0)
const COLOR_HOLE_RIM: Color = Color(0.32, 0.19, 0.10, 1.0)
const COLOR_TARGET_GOLD: Color = Color(0.95, 0.78, 0.36, 0.90)
const COLOR_PEG_BASE: Color = Color(0.95, 0.90, 0.80, 1.0)
const COLOR_PEG_RIM: Color = Color(0.70, 0.56, 0.40, 1.0)
const COLOR_PEG_SHINE: Color = Color(1.0, 0.98, 0.94, 0.80)
const COLOR_SELECTED_GLOW: Color = Color(0.98, 0.76, 0.26, 0.95)
const COLOR_VALID_TARGET: Color = Color(0.95, 0.78, 0.32, 0.92)
const COLOR_VALID_TARGET_FILL: Color = Color(0.95, 0.78, 0.32, 0.22)

var animations_enabled: bool = true

var _session: SessionScript
var _selected_cell: int = -1
var _valid_targets: Array[int] = []

var _pressed_cell: int = -1
var _dragging_from: int = -1
var _drag_pos: Vector2 = Vector2.ZERO
var _drag_moved: bool = false

var _anim_active: bool = false
var _anim_from: int = -1
var _anim_over: int = -1
var _anim_to: int = -1
var _anim_progress: float = 0.0
var _anim_tween: Tween


func _init() -> void:
	custom_minimum_size = Vector2(540, 540)
	mouse_filter = Control.MOUSE_FILTER_STOP


func _exit_tree() -> void:
	_stop_animation()


func _gui_input(event: InputEvent) -> void:
	if _session == null or _session.is_game_over():
		return
	if event is InputEventMouseButton:
		var mouse_evt: InputEventMouseButton = event as InputEventMouseButton
		if mouse_evt.button_index != MOUSE_BUTTON_LEFT:
			return
		if mouse_evt.pressed:
			_handle_pointer_press(mouse_evt.position)
		else:
			_handle_pointer_release(mouse_evt.position)
		accept_event()
		return

	if event is InputEventMouseMotion and _pressed_cell != -1:
		var motion_evt: InputEventMouseMotion = event as InputEventMouseMotion
		if (
			motion_evt.position.distance_to(get_cell_center(_pressed_cell))
			> get_cell_radius() * 0.65
		):
			_drag_moved = true
		_drag_pos = motion_evt.position
		if _dragging_from != -1 and _drag_moved:
			queue_redraw()
		accept_event()


func set_session(session: SessionScript) -> void:
	_stop_animation()
	_session = session
	_selected_cell = -1
	_valid_targets.clear()
	_pressed_cell = -1
	_dragging_from = -1
	_drag_moved = false
	queue_redraw()


func set_selected_cell(cell_index: int, valid_targets: Array[int]) -> void:
	_selected_cell = cell_index
	_valid_targets = valid_targets.duplicate()
	queue_redraw()


func get_selected_cell() -> int:
	return _selected_cell


func get_valid_targets() -> Array[int]:
	return _valid_targets.duplicate()


func get_board_rect() -> Rect2:
	var eff: Vector2 = _effective_size()
	var side: float = maxf(200.0, minf(eff.x, eff.y) - FRAME_PADDING * 2.0)
	var origin: Vector2 = Vector2(roundf((eff.x - side) * 0.5), roundf((eff.y - side) * 0.5))
	return Rect2(origin, Vector2(side, side))


func get_cell_center(cell_index: int) -> Vector2:
	var rect: Rect2 = get_board_rect()
	var def: BoardDef = _current_def()
	if def == null or not def.is_valid_cell(cell_index):
		return rect.get_center()
	var inset: float = rect.size.x * 0.11
	var inner: Rect2 = Rect2(
		rect.position + Vector2(inset, inset),
		rect.size - Vector2(inset * 2.0, inset * 2.0),
	)
	var norm: Vector2 = def.normalized_pos(cell_index)
	return inner.position + Vector2(norm.x * inner.size.x, norm.y * inner.size.y)


func get_cell_radius() -> float:
	var rect: Rect2 = get_board_rect()
	var def: BoardDef = _current_def()
	if def != null and def.shape == Types.BoardShape.TRIANGULAR:
		return rect.size.x * 0.056
	return rect.size.x * 0.045


func get_cell_at_position(pos: Vector2) -> int:
	var def: BoardDef = _current_def()
	if def == null:
		return -1
	var hit_radius: float = get_cell_radius() * 1.45
	var best_idx: int = -1
	var best_dist: float = hit_radius
	var total: int = def.rows * def.cols
	for idx in range(total):
		if not def.is_valid_cell(idx):
			continue
		var dist: float = pos.distance_to(get_cell_center(idx))
		if dist <= best_dist:
			best_dist = dist
			best_idx = idx
	return best_idx


func play_jump_animation(move_res: Dictionary) -> void:
	_stop_animation()
	if not animations_enabled or not is_inside_tree():
		queue_redraw()
		return
	_anim_from = int(move_res.get("from", -1))
	_anim_over = int(move_res.get("over", -1))
	_anim_to = int(move_res.get("to", -1))
	if _anim_from < 0 or _anim_over < 0 or _anim_to < 0:
		queue_redraw()
		return
	_anim_active = true
	_anim_progress = 0.0
	queue_redraw()
	_anim_tween = create_tween()
	var tw: MethodTweener = _anim_tween.tween_method(_set_anim_progress, 0.0, 1.0, 0.18)
	if tw != null:
		_consume_tweener(tw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT))
	var cb: CallbackTweener = _anim_tween.tween_callback(_finish_animation)
	if cb != null:
		_consume_tweener(cb)


func flush_animation() -> void:
	_stop_animation()
	queue_redraw()


func _draw() -> void:
	var board_rect: Rect2 = get_board_rect()
	var def: BoardDef = _current_def()
	if def == null:
		return
	_draw_board_frame(board_rect, def)
	_draw_holes_and_targets(def)
	_draw_pegs(def)


func _draw_board_frame(board_rect: Rect2, def: BoardDef) -> void:
	if def.shape == Types.BoardShape.TRIANGULAR:
		_draw_triangular_frame(board_rect, def)
		return
	var center: Vector2 = board_rect.get_center()
	var radius: float = board_rect.size.x * 0.50
	draw_circle(center + Vector2(0.0, 7.0), radius + 4.0, COLOR_SHADOW)
	draw_circle(center, radius + 3.0, COLOR_BRASS)
	draw_circle(center, radius - 2.0, COLOR_WOOD_OUTER)
	draw_circle(center, radius - 14.0, COLOR_WOOD_INNER)
	draw_arc(center, radius - 14.0, 0.0, TAU, 72, Color(0.27, 0.15, 0.08, 0.65), 3.0, true)


func _draw_triangular_frame(board_rect: Rect2, def: BoardDef) -> void:
	var top_pt: Vector2 = get_cell_center(def.index_of(0, 0))
	var bl_pt: Vector2 = get_cell_center(def.index_of(4, 0))
	var br_pt: Vector2 = get_cell_center(def.index_of(4, 4))
	var centroid: Vector2 = (top_pt + bl_pt + br_pt) / 3.0
	var pad: float = board_rect.size.x * 0.165
	var outer_pts: PackedVector2Array = PackedVector2Array(
		[
			top_pt + (top_pt - centroid).normalized() * pad,
			br_pt + (br_pt - centroid).normalized() * pad,
			bl_pt + (bl_pt - centroid).normalized() * pad,
		]
	)
	var shadow_pts: PackedVector2Array = PackedVector2Array()
	for pt in outer_pts:
		shadow_pts.append(pt + Vector2(0.0, 8.0))
	draw_colored_polygon(shadow_pts, COLOR_SHADOW)
	draw_colored_polygon(outer_pts, COLOR_WOOD_OUTER)
	var inner_pts: PackedVector2Array = PackedVector2Array()
	for pt in outer_pts:
		inner_pts.append(centroid + (pt - centroid) * 0.93)
	draw_colored_polygon(inner_pts, COLOR_WOOD_INNER)
	var closed_outer: PackedVector2Array = outer_pts.duplicate()
	closed_outer.append(outer_pts[0])
	draw_polyline(closed_outer, COLOR_BRASS, 5.0, true)


func _draw_holes_and_targets(def: BoardDef) -> void:
	var peg_r: float = get_cell_radius()
	var hole_r: float = peg_r * 0.84
	var total: int = def.rows * def.cols
	for idx in range(total):
		if not def.is_valid_cell(idx):
			continue
		var center: Vector2 = get_cell_center(idx)
		draw_circle(center, hole_r + 2.5, COLOR_HOLE_RIM)
		draw_circle(center, hole_r, COLOR_HOLE_FILL)
		if idx == def.perfect_target:
			draw_arc(center, hole_r + 4.5, 0.0, TAU, 32, COLOR_TARGET_GOLD, 2.2, true)
		if _valid_targets.has(idx):
			draw_circle(center, peg_r * 0.92, COLOR_VALID_TARGET_FILL)
			draw_arc(center, peg_r * 0.96, 0.0, TAU, 36, COLOR_VALID_TARGET, 4.0, true)


func _draw_pegs(def: BoardDef) -> void:
	if _session == null:
		return
	var peg_r: float = get_cell_radius()
	var total: int = _session.board.size()
	for idx in range(total):
		if not def.is_valid_cell(idx):
			continue
		if _anim_active and (idx == _anim_to or idx == _anim_over):
			continue
		if _session.board[idx] != Types.CellState.PEG:
			continue
		var pos: Vector2 = get_cell_center(idx)
		var is_sel: bool = idx == _selected_cell
		if _dragging_from == idx and _drag_moved:
			pos = _drag_pos
		_draw_single_peg(pos, peg_r, is_sel)

	if _anim_active:
		var over_pos: Vector2 = get_cell_center(_anim_over)
		var over_scale: float = maxf(0.0, 1.0 - _anim_progress * 1.35)
		if over_scale > 0.05:
			_draw_single_peg(over_pos, peg_r * over_scale, false)
		var from_pos: Vector2 = get_cell_center(_anim_from)
		var to_pos: Vector2 = get_cell_center(_anim_to)
		var arc_lift: float = sin(_anim_progress * PI) * peg_r * 1.15
		var jump_pos: Vector2 = from_pos.lerp(to_pos, _anim_progress) - Vector2(0.0, arc_lift)
		_draw_single_peg(jump_pos, peg_r * (1.0 + 0.14 * sin(_anim_progress * PI)), false)


func _draw_single_peg(center: Vector2, radius: float, selected: bool) -> void:
	if selected:
		draw_circle(center, radius + 6.5, Color(0.98, 0.76, 0.26, 0.28))
		draw_arc(center, radius + 5.5, 0.0, TAU, 36, COLOR_SELECTED_GLOW, 4.0, true)
	draw_circle(center + Vector2(0.0, radius * 0.18), radius * 0.96, COLOR_SHADOW)
	draw_circle(center, radius, COLOR_PEG_RIM)
	draw_circle(center - Vector2(0.0, radius * 0.06), radius * 0.87, COLOR_PEG_BASE)
	draw_circle(
		center - Vector2(radius * 0.26, radius * 0.28),
		radius * 0.28,
		COLOR_PEG_SHINE,
	)


func _handle_pointer_press(pos: Vector2) -> void:
	var cell: int = get_cell_at_position(pos)
	_pressed_cell = cell
	_drag_pos = pos
	_drag_moved = false
	if (
		cell != -1
		and _session.board[cell] == Types.CellState.PEG
		and not _session.get_moves_from(cell).is_empty()
	):
		_dragging_from = cell
	else:
		_dragging_from = -1


func _handle_pointer_release(pos: Vector2) -> void:
	var release_cell: int = get_cell_at_position(pos)
	var drag_source: int = _dragging_from
	var was_drag: bool = _drag_moved
	_pressed_cell = -1
	_dragging_from = -1
	_drag_moved = false

	if (
		was_drag
		and drag_source != -1
		and release_cell != -1
		and release_cell != drag_source
		and not _session.get_moves_from(drag_source).is_empty()
	):
		for move in _session.get_moves_from(drag_source):
			if int(move.get("to", -1)) == release_cell:
				move_requested.emit(drag_source, release_cell)
				queue_redraw()
				return

	queue_redraw()
	if release_cell != -1:
		cell_tapped.emit(release_cell)


func _current_def() -> BoardDef:
	if _session != null and _session.board_def != null:
		return _session.board_def
	return BoardDef.for_difficulty(CoreTypes.Difficulty.MEDIUM)


func _effective_size() -> Vector2:
	if size.x > 32.0 and size.y > 32.0:
		return size
	return custom_minimum_size


func _set_anim_progress(val: float) -> void:
	_anim_progress = val
	queue_redraw()


func _finish_animation() -> void:
	_anim_active = false
	_anim_from = -1
	_anim_over = -1
	_anim_to = -1
	_anim_progress = 0.0
	_anim_tween = null
	queue_redraw()


func _stop_animation() -> void:
	if _anim_tween != null and _anim_tween.is_valid():
		_anim_tween.kill()
	_anim_tween = null
	_anim_active = false
	_anim_from = -1
	_anim_over = -1
	_anim_to = -1
	_anim_progress = 0.0


func _consume_tweener(_tw: Tweener) -> void:
	pass

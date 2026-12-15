extends Control
## Tabuleiro procedural da Senha Lógica via _draw (pack-ready, sem class_name).

signal slot_tapped(slot_index: int)

const Types = preload("res://games/mastermind/logic/MastermindTypes.gd")
const SessionScript = preload("res://games/mastermind/logic/MastermindSession.gd")
const PegDrawer = preload("res://games/mastermind/ui/MastermindPegDrawer.gd")

const FRAME_PADDING: float = 10.0
const COLOR_FRAME: Color = Color(0.42, 0.25, 0.13, 1.0)
const COLOR_BRASS: Color = Color(0.84, 0.62, 0.28, 1.0)
const COLOR_BOARD_BG: Color = Color(0.28, 0.17, 0.09, 1.0)
const COLOR_SECRET_COVER: Color = Color(0.20, 0.12, 0.06, 1.0)
const COLOR_ROW_BG: Color = Color(0.35, 0.22, 0.12, 1.0)
const COLOR_ROW_ACTIVE: Color = Color(0.50, 0.32, 0.17, 1.0)
const COLOR_HOLE_FILL: Color = Color(0.15, 0.08, 0.04, 1.0)
const COLOR_HOLE_RIM: Color = Color(0.27, 0.16, 0.09, 1.0)
const COLOR_SLOT_SELECTED: Color = Color(0.98, 0.78, 0.28, 0.95)
const COLOR_EXACT_PIN: Color = Color(0.95, 0.76, 0.28, 1.0)
const COLOR_PARTIAL_PIN: Color = Color(0.95, 0.91, 0.83, 1.0)
const COLOR_TEXT_MUTED: Color = Color(0.84, 0.74, 0.60, 0.90)

var animations_enabled: bool = true

var _session: SessionScript
var _anim_attempt: int = -1
var _anim_progress: float = 1.0
var _anim_tween: Tween


func _init() -> void:
	custom_minimum_size = Vector2(540, 620)
	mouse_filter = Control.MOUSE_FILTER_STOP


func _exit_tree() -> void:
	_stop_animation()


func _gui_input(event: InputEvent) -> void:
	if _session == null or _session.is_game_over():
		return
	if event is InputEventMouseButton:
		var mouse_evt: InputEventMouseButton = event as InputEventMouseButton
		if mouse_evt.button_index == MOUSE_BUTTON_LEFT and mouse_evt.pressed:
			var slot: int = get_slot_at_position(mouse_evt.position)
			if slot != -1:
				slot_tapped.emit(slot)
			accept_event()


func set_session(session: SessionScript) -> void:
	_stop_animation()
	_session = session
	queue_redraw()


func get_active_slot_center(slot_index: int) -> Vector2:
	if _session == null:
		return Vector2.ZERO
	var active_row: int = _active_row_index()
	if active_row < 0:
		return Vector2.ZERO
	var row_rect: Rect2 = _row_rect(active_row)
	return _slot_center_in_row(row_rect, slot_index)


func get_slot_at_position(pos: Vector2) -> int:
	if _session == null or _session.is_game_over():
		return -1
	var active_row: int = _active_row_index()
	if active_row < 0:
		return -1
	var row_rect: Rect2 = _row_rect(active_row)
	if pos.y < row_rect.position.y - 6.0 or pos.y > row_rect.end.y + 6.0:
		return -1
	var hit_radius: float = _peg_radius(row_rect) * 1.45
	var best_slot: int = -1
	var best_dist: float = hit_radius
	for slot in range(_session.code_length):
		var dist: float = pos.distance_to(_slot_center_in_row(row_rect, slot))
		if dist <= best_dist:
			best_dist = dist
			best_slot = slot
	return best_slot


func play_reveal_animation(attempt_idx: int) -> void:
	_stop_animation()
	if not animations_enabled or not is_inside_tree():
		queue_redraw()
		return
	_anim_attempt = attempt_idx
	_anim_progress = 0.0
	queue_redraw()
	_anim_tween = create_tween()
	var tw: MethodTweener = _anim_tween.tween_method(_set_anim_progress, 0.0, 1.0, 0.22)
	if tw != null:
		_consume_tweener(tw.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT))
	var cb: CallbackTweener = _anim_tween.tween_callback(_finish_animation)
	if cb != null:
		_consume_tweener(cb)


func flush_animation() -> void:
	_stop_animation()
	queue_redraw()


func _draw() -> void:
	var board_rect: Rect2 = _board_rect()
	_draw_frame(board_rect)
	if _session == null:
		return
	_draw_secret_row()
	var font: Font = get_theme_default_font()
	var active_row: int = _active_row_index()
	for row_idx in range(_session.max_attempts):
		_draw_attempt_row(row_idx, row_idx == active_row, font)


func _draw_frame(rect: Rect2) -> void:
	var outer: StyleBoxFlat = StyleBoxFlat.new()
	outer.bg_color = COLOR_FRAME
	outer.border_width_left = 3
	outer.border_width_top = 3
	outer.border_width_right = 3
	outer.border_width_bottom = 5
	outer.border_color = COLOR_BRASS
	outer.border_blend = true
	outer.set_corner_radius_all(20)
	outer.shadow_color = Color(0.03, 0.015, 0.005, 0.44)
	outer.shadow_size = 10
	outer.shadow_offset = Vector2(0, 5)
	draw_style_box(outer, rect)

	var inner_rect: Rect2 = Rect2(
		rect.position + Vector2(10.0, 10.0),
		rect.size - Vector2(20.0, 20.0),
	)
	var inner: StyleBoxFlat = StyleBoxFlat.new()
	inner.bg_color = COLOR_BOARD_BG
	inner.set_corner_radius_all(14)
	draw_style_box(inner, inner_rect)


func _draw_secret_row() -> void:
	var rect: Rect2 = _secret_rect()
	var revealed: bool = _session.is_game_over()
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = COLOR_ROW_ACTIVE if revealed else COLOR_SECRET_COVER
	box.border_width_left = 2
	box.border_width_top = 2
	box.border_width_right = 2
	box.border_width_bottom = 2
	box.border_color = COLOR_BRASS
	box.set_corner_radius_all(10)
	draw_style_box(box, rect)

	var font: Font = get_theme_default_font()
	var peg_r: float = _peg_radius(rect) * 0.94
	for slot in range(_session.code_length):
		var center: Vector2 = _slot_center_in_row(rect, slot)
		if revealed:
			PegDrawer.draw_peg(self, center, peg_r, _session.secret[slot], false, false)
		elif _session.revealed_hints.has(slot):
			PegDrawer.draw_peg(self, center, peg_r, int(_session.revealed_hints[slot]), false, true)
		else:
			draw_circle(center, peg_r * 0.92, COLOR_HOLE_RIM)
			draw_circle(center, peg_r * 0.80, COLOR_HOLE_FILL)
			if font != null:
				var fsize: int = maxi(14, int(round(peg_r * 1.1)))
				var baseline_y: float = (
					center.y + (font.get_ascent(fsize) - font.get_descent(fsize)) * 0.5
				)
				draw_string(
					font,
					Vector2(center.x - peg_r, baseline_y),
					"?",
					HORIZONTAL_ALIGNMENT_CENTER,
					peg_r * 2.0,
					fsize,
					COLOR_BRASS,
				)


func _draw_attempt_row(row_idx: int, is_active: bool, font: Font) -> void:
	var rect: Rect2 = _row_rect(row_idx)
	var row_box: StyleBoxFlat = StyleBoxFlat.new()
	row_box.bg_color = COLOR_ROW_ACTIVE if is_active else COLOR_ROW_BG
	if is_active:
		row_box.border_width_left = 2
		row_box.border_width_top = 2
		row_box.border_width_right = 2
		row_box.border_width_bottom = 2
		row_box.border_color = COLOR_BRASS
	row_box.set_corner_radius_all(10)
	draw_style_box(row_box, rect)

	if font != null:
		var num_w: float = rect.size.x * 0.11
		var fsize: int = clampi(int(round(rect.size.y * 0.44)), 14, 24)
		var baseline_y: float = (
			rect.get_center().y + (font.get_ascent(fsize) - font.get_descent(fsize)) * 0.5
		)
		draw_string(
			font,
			Vector2(rect.position.x + 6.0, baseline_y),
			str(row_idx + 1),
			HORIZONTAL_ALIGNMENT_CENTER,
			num_w,
			fsize,
			COLOR_BRASS if is_active else COLOR_TEXT_MUTED,
		)

	var peg_r: float = _peg_radius(rect)
	var has_attempt: bool = row_idx < _session.attempts.size()
	var guess: PackedInt32Array = PackedInt32Array()
	var exact: int = 0
	var partial: int = 0
	if has_attempt:
		var att: Dictionary = _session.attempts[row_idx]
		guess = att["guess"] as PackedInt32Array
		exact = int(att["exact"])
		partial = int(att["partial"])
	elif is_active:
		guess = _session.current_guess

	for slot in range(_session.code_length):
		var center: Vector2 = _slot_center_in_row(rect, slot)
		draw_circle(center, peg_r * 0.88, COLOR_HOLE_RIM)
		draw_circle(center, peg_r * 0.76, COLOR_HOLE_FILL)
		if is_active and slot == _session.selected_slot:
			draw_arc(center, peg_r + 3.5, 0.0, TAU, 32, COLOR_SLOT_SELECTED, 3.0, true)
		if slot < guess.size() and guess[slot] != Types.EMPTY_SLOT:
			var scale_val: float = 1.0
			if row_idx == _anim_attempt:
				scale_val = lerpf(0.6, 1.0, _anim_progress)
			PegDrawer.draw_peg(self, center, peg_r * scale_val, guess[slot], false, false)

	_draw_feedback_cluster(rect, exact, partial, row_idx == _anim_attempt)


func _draw_feedback_cluster(row_rect: Rect2, exact: int, partial: int, animating: bool) -> void:
	var count: int = _session.code_length
	var cluster_w: float = row_rect.size.x * 0.19
	var cluster_x: float = row_rect.end.x - cluster_w - 8.0
	var center_y: float = row_rect.get_center().y
	var cols_top: int = 2 if count <= 4 else 3
	var cols_bot: int = count - cols_top
	var pin_r: float = minf(row_rect.size.y * 0.16, cluster_w / float(cols_top * 3))
	var gap_x: float = pin_r * 2.55
	var gap_y: float = pin_r * 2.45
	var scale_val: float = lerpf(0.35, 1.0, _anim_progress) if animating else 1.0

	for idx in range(count):
		var is_top: bool = idx < cols_top
		var row_cols: int = cols_top if is_top else cols_bot
		var col_idx: int = idx if is_top else idx - cols_top
		var start_x: float = cluster_x + cluster_w * 0.5 - float(row_cols - 1) * gap_x * 0.5
		var pos_x: float = start_x + float(col_idx) * gap_x
		var pos_y: float = center_y + (-gap_y * 0.5 if is_top else gap_y * 0.5)
		var pt: Vector2 = Vector2(pos_x, pos_y)
		draw_circle(pt, pin_r * 0.95, COLOR_HOLE_FILL)
		if idx < exact:
			draw_circle(pt, pin_r * scale_val, COLOR_EXACT_PIN)
		elif idx < exact + partial:
			draw_circle(pt, pin_r * scale_val, COLOR_PARTIAL_PIN)


func _board_rect() -> Rect2:
	var eff: Vector2 = _effective_size()
	var width: float = minf(eff.x - FRAME_PADDING * 2.0, 960.0)
	var height: float = eff.y - FRAME_PADDING * 2.0
	var pos: Vector2 = Vector2(roundf((eff.x - width) * 0.5), FRAME_PADDING)
	return Rect2(pos, Vector2(maxf(260.0, width), maxf(320.0, height)))


func _inner_rect() -> Rect2:
	var b: Rect2 = _board_rect()
	return Rect2(b.position + Vector2(16.0, 14.0), b.size - Vector2(32.0, 28.0))


func _row_stride() -> float:
	var inner: Rect2 = _inner_rect()
	var total_rows: int = (_session.max_attempts if _session != null else 10) + 1
	return inner.size.y / float(total_rows)


func _secret_rect() -> Rect2:
	var inner: Rect2 = _inner_rect()
	var stride: float = _row_stride()
	var gap: float = clampf(stride * 0.14, 3.0, 7.0)
	return Rect2(inner.position, Vector2(inner.size.x, stride - gap))


func _row_rect(row_idx: int) -> Rect2:
	var inner: Rect2 = _inner_rect()
	var stride: float = _row_stride()
	var gap: float = clampf(stride * 0.14, 3.0, 7.0)
	var pos_y: float = inner.position.y + float(row_idx + 1) * stride
	return Rect2(Vector2(inner.position.x, pos_y), Vector2(inner.size.x, stride - gap))


func _slot_center_in_row(row_rect: Rect2, slot_index: int) -> Vector2:
	var count: int = _session.code_length if _session != null else 4
	var left_pad: float = row_rect.size.x * 0.13
	var right_pad: float = row_rect.size.x * 0.22
	var area_w: float = maxf(80.0, row_rect.size.x - left_pad - right_pad)
	var step: float = area_w / float(count)
	var x: float = row_rect.position.x + left_pad + (float(slot_index) + 0.5) * step
	return Vector2(x, row_rect.get_center().y)


func _peg_radius(row_rect: Rect2) -> float:
	var count: int = _session.code_length if _session != null else 4
	var area_w: float = row_rect.size.x * 0.65
	var by_width: float = (area_w / float(count)) * 0.36
	var by_height: float = row_rect.size.y * 0.38
	return maxf(8.0, minf(by_width, by_height))


func _active_row_index() -> int:
	if _session == null or _session.is_game_over():
		return -1
	return mini(_session.attempts.size(), _session.max_attempts - 1)


func _effective_size() -> Vector2:
	if size.x > 32.0 and size.y > 32.0:
		return size
	return custom_minimum_size


func _set_anim_progress(val: float) -> void:
	_anim_progress = val
	queue_redraw()


func _finish_animation() -> void:
	_anim_attempt = -1
	_anim_progress = 1.0
	_anim_tween = null
	queue_redraw()


func _stop_animation() -> void:
	if _anim_tween != null and _anim_tween.is_valid():
		_anim_tween.kill()
	_anim_tween = null
	_anim_attempt = -1
	_anim_progress = 1.0


func _consume_tweener(_tw: Tweener) -> void:
	pass

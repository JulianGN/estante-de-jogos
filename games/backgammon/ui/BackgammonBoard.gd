class_name BackgammonBoard
extends Control

signal point_tapped(point_index: int)

const COLOR_FRAME: Color = Color(0.46, 0.28, 0.15, 1.0)
const COLOR_FRAME_BORDER: Color = Color(0.75, 0.49, 0.24, 1.0)
const COLOR_FELT: Color = Color(0.94, 0.89, 0.80, 1.0)
const COLOR_BAR: Color = Color(0.54, 0.34, 0.19, 1.0)
const COLOR_TRAY: Color = Color(0.87, 0.79, 0.68, 1.0)
const COLOR_TRI_LIGHT: Color = Color(0.80, 0.43, 0.16, 1.0)
const COLOR_TRI_DARK: Color = Color(0.42, 0.26, 0.15, 1.0)
const COLOR_P1_FILL: Color = Color(0.99, 0.97, 0.92, 1.0)
const COLOR_P1_RING: Color = Color(0.48, 0.35, 0.22, 1.0)
const COLOR_P2_FILL: Color = Color(0.16, 0.11, 0.08, 1.0)
const COLOR_P2_RING: Color = Color(0.76, 0.56, 0.34, 1.0)
const COLOR_HIGHLIGHT_ORIGIN: Color = Color(0.85, 0.45, 0.08, 0.92)
const COLOR_HIGHLIGHT_SELECTED: Color = Color(0.95, 0.55, 0.06, 1.0)
const COLOR_HIGHLIGHT_DEST: Color = Color(0.14, 0.58, 0.28, 0.95)
const COLOR_HIGHLIGHT_HIT: Color = Color(0.82, 0.16, 0.14, 0.95)

var animations_enabled: bool = true

var _state: BackgammonState = BackgammonState.create_initial()
var _movable_origins: PackedInt32Array = PackedInt32Array()
var _selected_origin: int = -99
var _valid_destinations: PackedInt32Array = PackedInt32Array()
var _hit_destinations: PackedInt32Array = PackedInt32Array()
var _hidden_origin_point: int = -99
var _hidden_origin_player: BackgammonTypes.Player = BackgammonTypes.Player.PLAYER_ONE


class CheckerToken:
	extends Control
	var is_player_one: bool = true
	var radius: float = 20.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var center: Vector2 = size * 0.5
		BackgammonBoard.draw_checker_glossy(self, center, radius, is_player_one)


func _init() -> void:
	custom_minimum_size = Vector2(324, 300)
	mouse_filter = Control.MOUSE_FILTER_STOP


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mouse_evt: InputEventMouseButton = event as InputEventMouseButton
		if mouse_evt.pressed and mouse_evt.button_index == MOUSE_BUTTON_LEFT:
			var tapped: int = hit_test_point(mouse_evt.position)
			if tapped != -99:
				point_tapped.emit(tapped)
				accept_event()


func render_state(state: BackgammonState) -> void:
	_state = state.clone() if state != null else BackgammonState.create_initial()
	queue_redraw()


func set_highlights(
	movable_origins: PackedInt32Array,
	selected_origin: int,
	valid_destinations: PackedInt32Array,
	hit_destinations: PackedInt32Array,
) -> void:
	_movable_origins = movable_origins.duplicate()
	_selected_origin = selected_origin
	_valid_destinations = valid_destinations.duplicate()
	_hit_destinations = hit_destinations.duplicate()
	queue_redraw()


func clear_highlights() -> void:
	_movable_origins = PackedInt32Array()
	_selected_origin = -99
	_valid_destinations = PackedInt32Array()
	_hit_destinations = PackedInt32Array()
	queue_redraw()


func hit_test_point(local_pos: Vector2) -> int:
	if _get_bar_rect().has_point(local_pos):
		return BackgammonTypes.BAR_POINT
	if _get_bear_off_rect().has_point(local_pos):
		return BackgammonTypes.BEAR_OFF_POINT
	for point_idx in range(BackgammonTypes.BOARD_SIZE):
		if _get_point_rect(point_idx).has_point(local_pos):
			return point_idx
	return -99


func get_point_center(point_index: int, player: BackgammonTypes.Player) -> Vector2:
	if point_index == BackgammonTypes.BAR_POINT:
		var bar_rect: Rect2 = _get_bar_rect()
		var bar_y_factor: float = 0.30 if player == BackgammonTypes.Player.PLAYER_ONE else 0.70
		return Vector2(
			bar_rect.position.x + bar_rect.size.x * 0.5,
			bar_rect.position.y + bar_rect.size.y * bar_y_factor
		)
	if point_index == BackgammonTypes.BEAR_OFF_POINT:
		var tray_rect: Rect2 = _get_bear_off_rect()
		var tray_y_factor: float = 0.76 if player == BackgammonTypes.Player.PLAYER_ONE else 0.24
		return Vector2(
			tray_rect.position.x + tray_rect.size.x * 0.5,
			tray_rect.position.y + tray_rect.size.y * tray_y_factor,
		)

	var rect: Rect2 = _get_point_rect(point_index)
	var is_top: bool = point_index >= 12
	var radius: float = get_checker_radius()
	var count: int = maxi(1, _state.get_checker_count(point_index, player))
	var stack_idx: int = mini(4, count - 1)
	return _checker_center_in_rect(rect, is_top, radius, stack_idx)


func get_checker_radius() -> float:
	var metrics: Dictionary = _compute_metrics()
	var col_w: float = float(metrics["col_w"])
	var felt_h: float = float(metrics["felt_h"])
	return clampf(minf(col_w * 0.41, felt_h * 0.041), 12.0, 40.0)


func animate_move(
	before_state: BackgammonState,
	move: BackgammonMove,
	player: BackgammonTypes.Player,
	duration: float = 0.42,
) -> void:
	if move == null or before_state == null:
		return
	if not animations_enabled or not is_inside_tree():
		return

	_state = before_state.clone()
	_hidden_origin_point = move.from_point
	_hidden_origin_player = player
	queue_redraw()

	var radius: float = get_checker_radius()
	var token: CheckerToken = CheckerToken.new()
	token.is_player_one = (player == BackgammonTypes.Player.PLAYER_ONE)
	token.radius = radius
	token.size = Vector2(radius * 2.2, radius * 2.2)
	add_child(token)

	var start_center: Vector2 = get_point_center(move.from_point, player)
	var end_center: Vector2 = _target_center_for_animation(before_state, move, player)
	var half_size: Vector2 = token.size * 0.5
	var tween: Tween = PieceAnimator.slide_control(
		self, token, start_center - half_size, end_center - half_size, duration
	)
	if tween != null:
		await tween.finished

	if is_instance_valid(token):
		token.queue_free()
	_hidden_origin_point = -99
	queue_redraw()


func _draw() -> void:
	var eff: Vector2 = _effective_size()
	var metrics: Dictionary = _compute_metrics()
	var felt: Rect2 = metrics["felt_rect"] as Rect2
	var bar_rect: Rect2 = _get_bar_rect()
	var tray_rect: Rect2 = _get_bear_off_rect()

	_draw_wooden_frame(eff, felt, bar_rect, tray_rect)
	_draw_all_points(metrics)
	_draw_bar_checkers(bar_rect)
	_draw_bear_off_tray(tray_rect)
	_draw_highlights(bar_rect, tray_rect)


func _draw_wooden_frame(
	eff: Vector2,
	felt: Rect2,
	bar_rect: Rect2,
	tray_rect: Rect2,
) -> void:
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
	draw_style_box(frame_box, Rect2(Vector2.ZERO, eff))

	draw_rect(felt, COLOR_FELT)
	draw_rect(felt, COLOR_FRAME_BORDER, false, 2.0)

	draw_rect(bar_rect, COLOR_BAR)
	draw_line(
		Vector2(bar_rect.position.x, bar_rect.position.y),
		Vector2(bar_rect.position.x, bar_rect.end.y),
		COLOR_FRAME_BORDER,
		2.0,
	)
	draw_line(
		Vector2(bar_rect.end.x, bar_rect.position.y),
		Vector2(bar_rect.end.x, bar_rect.end.y),
		COLOR_FRAME_BORDER,
		2.0,
	)

	draw_rect(tray_rect, COLOR_TRAY)
	draw_rect(tray_rect, COLOR_FRAME_BORDER, false, 2.0)
	var mid_y: float = tray_rect.position.y + tray_rect.size.y * 0.5
	draw_line(
		Vector2(tray_rect.position.x + 6.0, mid_y),
		Vector2(tray_rect.end.x - 6.0, mid_y),
		COLOR_FRAME_BORDER,
		2.0,
	)


func _draw_all_points(metrics: Dictionary) -> void:
	var felt_h: float = float(metrics["felt_h"])
	var tri_height: float = felt_h * 0.42
	var radius: float = get_checker_radius()

	for point_idx in range(BackgammonTypes.BOARD_SIZE):
		var rect: Rect2 = _get_point_rect(point_idx)
		var is_top: bool = point_idx >= 12
		var tri_color: Color = COLOR_TRI_LIGHT if point_idx % 2 == 0 else COLOR_TRI_DARK
		_draw_triangle(rect, is_top, tri_height, tri_color)

		var p1_count: int = _state.get_checker_count(point_idx, BackgammonTypes.Player.PLAYER_ONE)
		var p2_count: int = _state.get_checker_count(point_idx, BackgammonTypes.Player.PLAYER_TWO)
		if _hidden_origin_point == point_idx:
			if _hidden_origin_player == BackgammonTypes.Player.PLAYER_ONE:
				p1_count = maxi(0, p1_count - 1)
			else:
				p2_count = maxi(0, p2_count - 1)

		if p1_count > 0:
			_draw_checker_stack(rect, is_top, radius, p1_count, true)
		elif p2_count > 0:
			_draw_checker_stack(rect, is_top, radius, p2_count, false)


func _draw_triangle(
	rect: Rect2,
	is_top: bool,
	tri_height: float,
	color: Color,
) -> void:
	var pad_x: float = rect.size.x * 0.07
	var left_x: float = rect.position.x + pad_x
	var right_x: float = rect.end.x - pad_x
	var mid_x: float = rect.position.x + rect.size.x * 0.5

	var pts: PackedVector2Array
	if is_top:
		pts = PackedVector2Array(
			[
				Vector2(left_x, rect.position.y),
				Vector2(right_x, rect.position.y),
				Vector2(mid_x, rect.position.y + tri_height),
			]
		)
	else:
		pts = PackedVector2Array(
			[
				Vector2(left_x, rect.end.y),
				Vector2(right_x, rect.end.y),
				Vector2(mid_x, rect.end.y - tri_height),
			]
		)
	draw_colored_polygon(pts, color)
	var closed: PackedVector2Array = PackedVector2Array([pts[0], pts[1], pts[2], pts[0]])
	draw_polyline(closed, color, 2.0, true)
	draw_circle(pts[2], 1.2, color, true, -1.0, true)


func _draw_checker_stack(
	rect: Rect2,
	is_top: bool,
	radius: float,
	count: int,
	is_player_one: bool,
) -> void:
	var visible_count: int = mini(5, count)
	for idx in range(visible_count):
		var center: Vector2 = _checker_center_in_rect(rect, is_top, radius, idx)
		_draw_single_checker(center, radius, is_player_one)

	if count > 5:
		var top_center: Vector2 = _checker_center_in_rect(rect, is_top, radius, 4)
		var font: Font = ThemeDB.fallback_font
		var font_size: int = int(clampf(radius * 1.15, 20.0, 32.0))
		var text_color: Color = (
			Color(0.16, 0.1, 0.06, 1.0) if is_player_one else Color(0.98, 0.95, 0.88, 1.0)
		)
		var text: String = str(count)
		var text_size: Vector2 = font.get_string_size(
			text, HORIZONTAL_ALIGNMENT_CENTER, -1, font_size
		)
		var pos: Vector2 = Vector2(
			top_center.x - text_size.x * 0.5,
			top_center.y + text_size.y * 0.3,
		)
		draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, text_color)


func _draw_single_checker(center: Vector2, radius: float, is_player_one: bool) -> void:
	draw_checker_glossy(self, center, radius, is_player_one)


static func draw_checker_glossy(
	canvas: CanvasItem, center: Vector2, radius: float, is_player_one: bool
) -> void:
	var fill_color: Color = COLOR_P1_FILL if is_player_one else COLOR_P2_FILL
	var ring_color: Color = COLOR_P1_RING if is_player_one else COLOR_P2_RING
	var shine_color: Color = (
		Color(1.0, 0.99, 0.96, 0.78) if is_player_one else Color(0.86, 0.72, 0.56, 0.28)
	)
	var shadow_color: Color = Color(0.03, 0.015, 0.005, 0.42)
	canvas.draw_circle(
		center + Vector2(0.0, radius * 0.18), radius * 0.96, shadow_color, true, -1.0, true
	)
	canvas.draw_circle(center, radius, ring_color, true, -1.0, true)
	canvas.draw_circle(
		center - Vector2(0.0, radius * 0.06), radius * 0.87, fill_color, true, -1.0, true
	)
	(
		canvas
		. draw_circle(
			center - Vector2(radius * 0.26, radius * 0.28),
			radius * 0.28,
			shine_color,
			true,
			-1.0,
			true,
		)
	)


func _draw_bar_checkers(bar_rect: Rect2) -> void:
	var radius: float = minf(bar_rect.size.x * 0.38, get_checker_radius() * 0.88)
	var p1_bar: int = _state.bar_player
	var p2_bar: int = _state.bar_ai
	if _hidden_origin_point == BackgammonTypes.BAR_POINT:
		if _hidden_origin_player == BackgammonTypes.Player.PLAYER_ONE:
			p1_bar = maxi(0, p1_bar - 1)
		else:
			p2_bar = maxi(0, p2_bar - 1)

	if p1_bar > 0:
		var c1: Vector2 = Vector2(
			bar_rect.position.x + bar_rect.size.x * 0.5,
			bar_rect.position.y + bar_rect.size.y * 0.30,
		)
		_draw_single_checker(c1, radius, true)
		if p1_bar > 1:
			_draw_centered_badge(c1, str(p1_bar), radius, Color(0.16, 0.1, 0.06, 1.0))

	if p2_bar > 0:
		var c2: Vector2 = Vector2(
			bar_rect.position.x + bar_rect.size.x * 0.5,
			bar_rect.position.y + bar_rect.size.y * 0.70,
		)
		_draw_single_checker(c2, radius, false)
		if p2_bar > 1:
			_draw_centered_badge(c2, str(p2_bar), radius, Color(0.96, 0.92, 0.84, 1.0))


func _draw_bear_off_tray(tray_rect: Rect2) -> void:
	_draw_tray_half(
		Rect2(tray_rect.position, Vector2(tray_rect.size.x, tray_rect.size.y * 0.5)),
		_state.off_ai,
		false,
	)
	_draw_tray_half(
		Rect2(
			Vector2(tray_rect.position.x, tray_rect.position.y + tray_rect.size.y * 0.5),
			Vector2(tray_rect.size.x, tray_rect.size.y * 0.5),
		),
		_state.off_player,
		true,
	)


func _draw_tray_half(half_rect: Rect2, count: int, is_player_one: bool) -> void:
	var font: Font = ThemeDB.fallback_font
	var font_size: int = int(clampf(half_rect.size.x * 0.30, 22.0, 32.0))
	var label_color: Color = Color(0.16, 0.09, 0.04, 1.0)
	var label_y: float = (
		half_rect.end.y - 16.0 if is_player_one else half_rect.position.y + font_size + 12.0
	)
	draw_string(
		font,
		Vector2(half_rect.position.x + 6.0, label_y),
		"%d/15" % count,
		HORIZONTAL_ALIGNMENT_CENTER,
		half_rect.size.x - 12.0,
		font_size,
		label_color,
	)

	var chip_w: float = half_rect.size.x * 0.68
	var chip_h: float = clampf((half_rect.size.y - 68.0) / 17.0, 6.0, 18.0)
	var gap: float = 2.0
	var chip_color: Color = COLOR_P1_FILL if is_player_one else COLOR_P2_FILL
	var border_color: Color = COLOR_P1_RING if is_player_one else COLOR_P2_RING
	var x: float = half_rect.position.x + (half_rect.size.x - chip_w) * 0.5

	for idx in range(mini(15, count)):
		var y: float = (
			half_rect.position.y + 18.0 + float(idx) * (chip_h + gap)
			if is_player_one
			else half_rect.end.y - 24.0 - chip_h - float(idx) * (chip_h + gap)
		)
		var chip_rect: Rect2 = Rect2(x, y, chip_w, chip_h)
		draw_rect(chip_rect, chip_color)
		draw_rect(chip_rect, border_color, false, 1.5)


func _draw_highlights(bar_rect: Rect2, tray_rect: Rect2) -> void:
	for origin_pt in _movable_origins:
		if origin_pt == _selected_origin:
			continue
		_draw_marker_on_point(origin_pt, COLOR_HIGHLIGHT_ORIGIN, false, bar_rect, tray_rect)

	if _selected_origin != -99:
		_draw_marker_on_point(_selected_origin, COLOR_HIGHLIGHT_SELECTED, true, bar_rect, tray_rect)

	for dest_pt in _valid_destinations:
		var is_hit: bool = _hit_destinations.has(dest_pt)
		var col: Color = COLOR_HIGHLIGHT_HIT if is_hit else COLOR_HIGHLIGHT_DEST
		_draw_marker_on_point(dest_pt, col, true, bar_rect, tray_rect)


func _draw_marker_on_point(
	point_idx: int,
	color: Color,
	strong: bool,
	bar_rect: Rect2,
	tray_rect: Rect2,
) -> void:
	if point_idx == BackgammonTypes.BAR_POINT:
		draw_rect(bar_rect.grow(-4.0), color, false, 4.0 if strong else 2.5)
		return
	if point_idx == BackgammonTypes.BEAR_OFF_POINT:
		var half_y: float = (
			tray_rect.position.y + tray_rect.size.y * 0.5
			if _state.current_turn == BackgammonTypes.Player.PLAYER_ONE
			else tray_rect.position.y
		)
		var target_half: Rect2 = Rect2(
			Vector2(tray_rect.position.x + 4.0, half_y + 4.0),
			Vector2(tray_rect.size.x - 8.0, tray_rect.size.y * 0.5 - 8.0),
		)
		draw_rect(target_half, color, false, 4.5)
		return

	var rect: Rect2 = _get_point_rect(point_idx)
	var is_top: bool = point_idx >= 12
	var center_x: float = rect.position.x + rect.size.x * 0.5
	var edge_y: float = rect.position.y + 12.0 if is_top else rect.end.y - 12.0
	var marker_r: float = clampf(rect.size.x * 0.24, 6.0, 14.0)
	if strong:
		draw_rect(rect.grow(-3.0), Color(color.r, color.g, color.b, 0.22), true)
		draw_circle(Vector2(center_x, edge_y), marker_r, color)
	else:
		draw_arc(Vector2(center_x, edge_y), marker_r * 0.85, 0.0, TAU, 20, color, 3.0, true)


func _draw_centered_badge(center: Vector2, text: String, radius: float, color: Color) -> void:
	var font: Font = ThemeDB.fallback_font
	var font_size: int = int(clampf(radius * 1.15, 20.0, 32.0))
	var text_size: Vector2 = font.get_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, -1, font_size)
	draw_string(
		font,
		Vector2(center.x - text_size.x * 0.5, center.y + text_size.y * 0.3),
		text,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		font_size,
		color,
	)


func _target_center_for_animation(
	before_state: BackgammonState,
	move: BackgammonMove,
	player: BackgammonTypes.Player,
) -> Vector2:
	if move.is_bear_off():
		return get_point_center(BackgammonTypes.BEAR_OFF_POINT, player)
	var rect: Rect2 = _get_point_rect(move.to_point)
	var is_top: bool = move.to_point >= 12
	var radius: float = get_checker_radius()
	var existing: int = before_state.get_checker_count(move.to_point, player)
	var stack_idx: int = mini(4, existing)
	return _checker_center_in_rect(rect, is_top, radius, stack_idx)


func _checker_center_in_rect(
	rect: Rect2,
	is_top: bool,
	radius: float,
	stack_idx: int,
) -> Vector2:
	var x: float = rect.position.x + rect.size.x * 0.5
	var spacing: float = minf(radius * 1.92, (rect.size.y * 0.82) / 5.0)
	var y: float = (
		rect.position.y + radius + 8.0 + float(stack_idx) * spacing
		if is_top
		else rect.end.y - radius - 8.0 - float(stack_idx) * spacing
	)
	return Vector2(x, y)


func _effective_size() -> Vector2:
	if size.x > 20.0 and size.y > 20.0:
		return size
	return Vector2(1040.0, 963.0)


func _compute_metrics() -> Dictionary:
	var eff: Vector2 = _effective_size()
	var frame_pad: float = clampf(eff.x * 0.024, 12.0, 24.0)
	var felt_rect: Rect2 = Rect2(
		frame_pad,
		frame_pad,
		eff.x - frame_pad * 2.0,
		eff.y - frame_pad * 2.0,
	)
	var tray_gap: float = clampf(felt_rect.size.x * 0.015, 8.0, 14.0)
	var tray_w: float = felt_rect.size.x * 0.115
	var play_w: float = felt_rect.size.x - tray_w - tray_gap
	var bar_w: float = play_w * 0.078
	var quad_w: float = (play_w - bar_w) * 0.5
	var col_w: float = quad_w / 6.0
	return {
		"felt_rect": felt_rect,
		"felt_h": felt_rect.size.y,
		"tray_gap": tray_gap,
		"tray_w": tray_w,
		"play_w": play_w,
		"bar_w": bar_w,
		"quad_w": quad_w,
		"col_w": col_w,
	}


func _get_bar_rect() -> Rect2:
	var m: Dictionary = _compute_metrics()
	var felt: Rect2 = m["felt_rect"] as Rect2
	var quad_w: float = float(m["quad_w"])
	var bar_w: float = float(m["bar_w"])
	return Rect2(felt.position.x + quad_w, felt.position.y, bar_w, felt.size.y)


func _get_bear_off_rect() -> Rect2:
	var m: Dictionary = _compute_metrics()
	var felt: Rect2 = m["felt_rect"] as Rect2
	var play_w: float = float(m["play_w"])
	var tray_gap: float = float(m["tray_gap"])
	var tray_w: float = float(m["tray_w"])
	return Rect2(felt.position.x + play_w + tray_gap, felt.position.y, tray_w, felt.size.y)


func _get_point_rect(point_index: int) -> Rect2:
	var m: Dictionary = _compute_metrics()
	var felt: Rect2 = m["felt_rect"] as Rect2
	var col_w: float = float(m["col_w"])
	var bar_w: float = float(m["bar_w"])
	var is_top: bool = point_index >= 12
	var vis_col: int = (point_index - 12) if is_top else (11 - point_index)
	var x: float = felt.position.x + float(vis_col) * col_w + (bar_w if vis_col >= 6 else 0.0)
	var half_h: float = felt.size.y * 0.5
	var y: float = felt.position.y if is_top else felt.position.y + half_h
	return Rect2(x, y, col_w, half_h)

extends Control
## Mesa procedural de Math Solitaire fiel às referências via _draw (pack-ready, sem class_name).

signal stock_tapped
signal move_requested(
	source_zone: int,
	source_index: int,
	card_pos: int,
	target_zone: int,
	target_index: int,
)
signal quick_move_requested(source_zone: int, source_index: int, card_pos: int)
signal selection_changed(has_selection_state: bool)

const Types = preload("res://games/math_solitaire/logic/MathSolitaireTypes.gd")
const Drawer = preload("res://games/math_solitaire/ui/MathCardDrawer.gd")

const COLOR_FRAME: Color = Color(0.38, 0.22, 0.11, 1.0)
const COLOR_FRAME_BORDER: Color = Color(0.76, 0.52, 0.24, 1.0)
const COLOR_FELT: Color = Color(0.09, 0.50, 0.25, 1.0)
const COLOR_FELT_BORDER: Color = Color(0.06, 0.36, 0.18, 0.85)
const COLOR_GRID_LINE: Color = Color(0.15, 0.58, 0.31, 0.52)
const COLOR_TRAY_BG: Color = Color(0.06, 0.36, 0.18, 0.50)
const GRID_STEP: float = 68.0
const DRAG_THRESHOLD: float = 14.0

var animations_enabled: bool = true

var _session: RefCounted
var _selected: Dictionary = {}
var _hint: Dictionary = {}

var _press_pos: Vector2 = Vector2.ZERO
var _press_hit: Dictionary = {}
var _drag_candidate: Dictionary = {}
var _dragging: bool = false
var _drag_pos: Vector2 = Vector2.ZERO
var _drag_offset: Vector2 = Vector2.ZERO
var _drag_cards: PackedInt32Array = PackedInt32Array()

var _anim_cards: PackedInt32Array = PackedInt32Array()
var _anim_from: Vector2 = Vector2.ZERO
var _anim_to: Vector2 = Vector2.ZERO
var _anim_progress: float = 1.0
var _anim_tween: Tween

var _flash_rect: Rect2 = Rect2()
var _flash_color: Color = Color(0.0, 0.0, 0.0, 0.0)
var _flash_alpha: float = 0.0
var _flash_tween: Tween


func _init() -> void:
	custom_minimum_size = Vector2(540, 720)
	mouse_filter = Control.MOUSE_FILTER_STOP


func _exit_tree() -> void:
	_stop_animations()


func _gui_input(event: InputEvent) -> void:
	if _session == null or bool(_session.call("is_game_over")):
		return
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index != MOUSE_BUTTON_LEFT:
			return
		if mb.pressed:
			_handle_pointer_down(mb.position)
		else:
			_handle_pointer_up(mb.position)
		accept_event()
		return
	if event is InputEventMouseMotion:
		_handle_pointer_move((event as InputEventMouseMotion).position)


func set_session(session: RefCounted) -> void:
	_session = session
	clear_selection()
	clear_hint()
	queue_redraw()


func clear_selection() -> void:
	var had: bool = not _selected.is_empty()
	_selected.clear()
	if had:
		selection_changed.emit(false)
	queue_redraw()


func has_selection() -> bool:
	return not _selected.is_empty()


func set_hint(hint_dict: Dictionary) -> void:
	_hint = hint_dict.duplicate(true)
	queue_redraw()


func clear_hint() -> void:
	if not _hint.is_empty():
		_hint.clear()
		queue_redraw()


func play_move_animation(cards: PackedInt32Array, from_pos: Vector2, to_pos: Vector2) -> void:
	_stop_move_tween()
	if not animations_enabled or not is_inside_tree() or cards.is_empty():
		queue_redraw()
		return
	_anim_cards = cards.duplicate()
	_anim_from = from_pos
	_anim_to = to_pos
	_anim_progress = 0.0
	_anim_tween = create_tween()
	var tw: MethodTweener = _anim_tween.tween_method(_set_anim_progress, 0.0, 1.0, 0.15)
	if tw != null:
		_consume_tweener(tw.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT))
	var cb: CallbackTweener = _anim_tween.tween_callback(_finish_move_animation)
	if cb != null:
		_consume_tweener(cb)


func play_reject_feedback(rect: Rect2) -> void:
	_play_flash(rect, Drawer.COLOR_REJECT_CORAL, 0.34)


func play_group_complete_feedback(slot_idx: int) -> void:
	_play_flash(get_foundation_rect(slot_idx), Drawer.COLOR_SUCCESS_GREEN, 0.45)


func flush_animation() -> void:
	_stop_animations()
	queue_redraw()


func hit_test(local_pos: Vector2) -> Dictionary:
	if _session == null:
		return {}
	if get_stock_rect().has_point(local_pos):
		return {"zone": Types.Zone.STOCK, "index": 0, "card_pos": -1}
	var waste: PackedInt32Array = _session.get("waste") as PackedInt32Array
	if not waste.is_empty() and get_waste_top_rect().has_point(local_pos):
		return {"zone": Types.Zone.WASTE, "index": 0, "card_pos": waste.size() - 1}
	var f_hit: Dictionary = _hit_test_foundations(local_pos)
	if not f_hit.is_empty():
		return f_hit
	return _hit_test_tableau(local_pos)


func get_stock_rect() -> Rect2:
	var g: Dictionary = _compute_geometry()
	return Rect2(
		Vector2(_col_x(g, 3), float(g["bottom_y"])),
		Vector2(float(g["card_w"]), float(g["bottom_h"])),
	)


func get_waste_top_rect() -> Rect2:
	var g: Dictionary = _compute_geometry()
	return Rect2(
		Vector2(_col_x(g, 2), float(g["bottom_y"])),
		Vector2(float(g["card_w"]), float(g["bottom_h"])),
	)


func get_foundation_rect(slot_idx: int) -> Rect2:
	var g: Dictionary = _compute_geometry()
	var count: int = int(g["f_count"])
	var clamped: int = clampi(slot_idx, 0, maxi(0, count - 1))
	var x: float = float(g["f_start_x"]) + float(clamped) * (float(g["f_w"]) + float(g["gap"]))
	return Rect2(Vector2(x, float(g["top_y"])), Vector2(float(g["f_w"]), float(g["f_h"])))


func get_tableau_card_rect(col_idx: int, card_pos: int) -> Rect2:
	var g: Dictionary = _compute_geometry()
	var col: int = clampi(col_idx, 0, Types.TABLEAU_COUNT - 1)
	var card_w: float = float(g["card_w"])
	var card_h: float = float(g["card_h"])
	var x: float = _col_x(g, col)
	var y: float = float(g["tableau_y"])
	if _session == null or card_pos <= 0:
		return Rect2(Vector2(x, y), Vector2(card_w, card_h))

	var tableau: Array = _session.get("tableau") as Array
	var pile: PackedInt32Array = tableau[col] as PackedInt32Array
	if pile.is_empty():
		return Rect2(Vector2(x, y), Vector2(card_w, card_h))

	var steps: Dictionary = _compute_column_steps(g, col)
	var step_down: float = float(steps["down"])
	var step_up: float = float(steps["up"])
	var face_up_idx: int = (_session.get("face_up_from") as PackedInt32Array)[col]
	var clamped_pos: int = mini(card_pos, pile.size() - 1)
	for i in range(clamped_pos):
		y += step_down if i < face_up_idx else step_up
	return Rect2(Vector2(x, y), Vector2(card_w, card_h))


func _draw() -> void:
	var g: Dictionary = _compute_geometry()
	_draw_table_frame(g)
	if _session == null:
		return
	var font: Font = get_theme_default_font()
	var moves_rect: Rect2 = Rect2(
		Vector2(float(g["origin_x"]), float(g["moves_y"])),
		Vector2(float(g["table_w"]), float(g["moves_h"])),
	)
	(
		Drawer
		. draw_moves_bar(
			self,
			moves_rect,
			int(_session.call("get_moves_remaining")),
			int(_session.get("move_limit")),
			font,
		)
	)
	_draw_foundations(font)
	_draw_tableau(font)
	_draw_bottom_band(g, font)
	_draw_flash_overlay()
	_draw_flight_overlay(g, font)
	_draw_drag_overlay(g, font)


func _draw_table_frame(g: Dictionary) -> void:
	var outer: Rect2 = Rect2(Vector2.ZERO, size)
	var frame: StyleBoxFlat = StyleBoxFlat.new()
	frame.bg_color = COLOR_FRAME
	frame.border_width_left = 4
	frame.border_width_top = 4
	frame.border_width_right = 4
	frame.border_width_bottom = 6
	frame.border_color = COLOR_FRAME_BORDER
	frame.set_corner_radius_all(22)
	draw_style_box(frame, outer)

	var pad: float = float(g["frame_pad"])
	var felt_rect: Rect2 = outer.grow(-pad)
	var felt: StyleBoxFlat = StyleBoxFlat.new()
	felt.bg_color = COLOR_FELT
	felt.border_width_left = 2
	felt.border_width_top = 2
	felt.border_width_right = 2
	felt.border_width_bottom = 2
	felt.border_color = COLOR_FELT_BORDER
	felt.set_corner_radius_all(16)
	draw_style_box(felt, felt_rect)

	var grid_rect: Rect2 = felt_rect.grow(-4.0)
	if grid_rect.has_area():
		var x: float = grid_rect.position.x + GRID_STEP
		while x < grid_rect.end.x:
			draw_line(
				Vector2(x, grid_rect.position.y),
				Vector2(x, grid_rect.end.y),
				COLOR_GRID_LINE,
				1.5,
			)
			x += GRID_STEP
		var y: float = grid_rect.position.y + GRID_STEP
		while y < grid_rect.end.y:
			draw_line(
				Vector2(grid_rect.position.x, y),
				Vector2(grid_rect.end.x, y),
				COLOR_GRID_LINE,
				1.5,
			)
			y += GRID_STEP


func _draw_foundations(font: Font) -> void:
	var foundations: Array = _session.get("foundations") as Array
	var eq_per_group: int = int(_session.get("equations_per_group"))
	for i in range(foundations.size()):
		var rect: Rect2 = get_foundation_rect(i)
		var slot: Dictionary = foundations[i] as Dictionary
		var hi: Color = _highlight_for_foundation(i)
		Drawer.draw_foundation_slot(self, rect, slot, eq_per_group, font, hi)


func _draw_tableau(font: Font) -> void:
	var tableau: Array = _session.get("tableau") as Array
	var face_up_from: PackedInt32Array = _session.get("face_up_from") as PackedInt32Array
	var cards_by_id: Dictionary = _session.get("cards_by_id") as Dictionary

	for col in range(Types.TABLEAU_COUNT):
		var pile: PackedInt32Array = tableau[col] as PackedInt32Array
		if pile.is_empty():
			var empty_hi: Color = _highlight_for_tableau_empty(col)
			Drawer.draw_empty_slot(self, get_tableau_card_rect(col, 0), font, "", empty_hi)
			continue

		var draw_end: int = pile.size()
		if _is_dragging_from(Types.Zone.TABLEAU, col):
			draw_end = int(_drag_candidate["card_pos"])

		if draw_end <= 0:
			Drawer.draw_empty_slot(self, get_tableau_card_rect(col, 0), font, "")
			continue

		for pos in range(draw_end):
			var rect: Rect2 = get_tableau_card_rect(col, pos)
			var card_id: int = pile[pos]
			var hi: Color = _highlight_for_tableau_card(col, pos)
			if pos < face_up_from[col]:
				Drawer.draw_card_back(self, rect, font, "", hi)
			else:
				var is_sel: bool = _is_tableau_card_selected(col, pos)
				if is_sel:
					rect = Rect2(rect.position + Vector2(0.0, -6.0), rect.size)
				var is_covered: bool = pos < draw_end - 1
				var card_data: Dictionary = cards_by_id[card_id] as Dictionary
				Drawer.draw_card_face(self, rect, card_data, font, is_covered, hi, is_sel)


func _draw_bottom_band(g: Dictionary, font: Font) -> void:
	var tray_pad: float = float(g["tray_pad"])
	var tray_rect: Rect2 = Rect2(
		Vector2(float(g["origin_x"]) - 8.0, float(g["bottom_y"]) - tray_pad),
		Vector2(float(g["table_w"]) + 16.0, float(g["bottom_h"]) + tray_pad * 2.0),
	)
	var tray_box: StyleBoxFlat = StyleBoxFlat.new()
	tray_box.bg_color = COLOR_TRAY_BG
	tray_box.set_corner_radius_all(20)
	draw_style_box(tray_box, tray_rect)

	var stock: PackedInt32Array = _session.get("stock") as PackedInt32Array
	var waste: PackedInt32Array = _session.get("waste") as PackedInt32Array
	var cards_by_id: Dictionary = _session.get("cards_by_id") as Dictionary
	var stock_rect: Rect2 = get_stock_rect()
	var stock_hi: Color = _highlight_for_stock()

	if not stock.is_empty():
		Drawer.draw_card_back(self, stock_rect, font, str(stock.size()), stock_hi)
	else:
		var recycle_lbl: String = "RESTAURAR" if not waste.is_empty() else ""
		Drawer.draw_empty_slot(self, stock_rect, font, recycle_lbl, stock_hi)

	if waste.is_empty():
		return

	var base_x: float = _col_x(g, 2)
	var bottom_y: float = float(g["bottom_y"])
	var card_w: float = float(g["card_w"])
	var bottom_h: float = float(g["bottom_h"])
	var fan: float = float(g["waste_fan"])
	var vis_count: int = _visible_waste_count()
	var hide_top: bool = _is_dragging_from(Types.Zone.WASTE, 0)
	var start_idx: int = waste.size() - vis_count
	var end_idx: int = waste.size() - (1 if hide_top else 0)
	var top_idx: int = waste.size() - 1
	for i in range(start_idx, end_idx):
		var back_offset: int = top_idx - i
		var is_top: bool = i == top_idx
		var rect: Rect2 = Rect2(
			Vector2(base_x - float(back_offset) * fan, bottom_y),
			Vector2(card_w, bottom_h),
		)
		var is_sel: bool = is_top and _is_waste_selected()
		if is_sel:
			rect = Rect2(rect.position + Vector2(0.0, -6.0), rect.size)
		var hi: Color = _highlight_for_waste_top() if is_top else Color.TRANSPARENT
		var card_data: Dictionary = cards_by_id[waste[i]] as Dictionary
		Drawer.draw_card_face(self, rect, card_data, font, not is_top, hi, is_sel)


func _draw_flash_overlay() -> void:
	if _flash_alpha <= 0.01 or not _flash_rect.has_area():
		return
	var col: Color = Color(_flash_color.r, _flash_color.g, _flash_color.b, _flash_alpha)
	Drawer.draw_highlight_border(self, _flash_rect, col, 16)


func _draw_flight_overlay(g: Dictionary, font: Font) -> void:
	if _anim_cards.is_empty() or _anim_progress >= 1.0:
		return
	var cards_by_id: Dictionary = _session.get("cards_by_id") as Dictionary
	var base_pos: Vector2 = _anim_from.lerp(_anim_to, _anim_progress)
	var step_up: float = float(g["default_step_up"])
	var card_w: float = float(g["card_w"])
	var card_h: float = float(g["card_h"])
	for i in range(_anim_cards.size()):
		var r: Rect2 = Rect2(
			base_pos + Vector2(0.0, float(i) * step_up),
			Vector2(card_w, card_h),
		)
		var card_data: Dictionary = cards_by_id[_anim_cards[i]] as Dictionary
		Drawer.draw_card_face(
			self, r, card_data, font, i < _anim_cards.size() - 1, Color.TRANSPARENT, true
		)


func _draw_drag_overlay(g: Dictionary, font: Font) -> void:
	if not _dragging or _drag_cards.is_empty():
		return
	var cards_by_id: Dictionary = _session.get("cards_by_id") as Dictionary
	var card_w: float = float(g["card_w"])
	var card_h: float = float(g["card_h"])
	var step_up: float = float(g["default_step_up"])
	var base_pos: Vector2 = _drag_pos - _drag_offset + Vector2(0.0, -card_h * 0.16)
	for i in range(_drag_cards.size()):
		var r: Rect2 = Rect2(
			base_pos + Vector2(0.0, float(i) * step_up),
			Vector2(card_w, card_h),
		)
		var card_data: Dictionary = cards_by_id[_drag_cards[i]] as Dictionary
		(
			Drawer
			. draw_card_face(
				self,
				r,
				card_data,
				font,
				i < _drag_cards.size() - 1,
				Drawer.COLOR_SELECT_GOLD,
				true,
			)
		)


func _handle_pointer_down(local_pos: Vector2) -> void:
	_press_pos = local_pos
	_press_hit = hit_test(local_pos)
	_drag_candidate.clear()
	_dragging = false
	_drag_cards = PackedInt32Array()

	if _press_hit.is_empty():
		return
	var zone: int = int(_press_hit["zone"])
	var idx: int = int(_press_hit["index"])
	var pos: int = int(_press_hit["card_pos"])
	if zone == Types.Zone.WASTE and pos >= 0:
		_drag_candidate = _press_hit.duplicate()
		_drag_offset = local_pos - get_waste_top_rect().position
		var waste: PackedInt32Array = _session.get("waste") as PackedInt32Array
		_drag_cards = PackedInt32Array([waste[pos]])
	elif zone == Types.Zone.TABLEAU and pos >= 0:
		if bool(_session.call("can_pick_tableau_stack", idx, pos)):
			_drag_candidate = _press_hit.duplicate()
			_drag_offset = local_pos - get_tableau_card_rect(idx, pos).position
			var pile: PackedInt32Array = (_session.get("tableau") as Array)[idx] as PackedInt32Array
			var cards: PackedInt32Array = PackedInt32Array()
			for i in range(pos, pile.size()):
				cards.append(pile[i])
			_drag_cards = cards


func _handle_pointer_move(local_pos: Vector2) -> void:
	if _drag_candidate.is_empty():
		return
	if not _dragging and local_pos.distance_to(_press_pos) >= DRAG_THRESHOLD:
		_dragging = true
		clear_hint()
	if _dragging:
		_drag_pos = local_pos
		queue_redraw()


func _handle_pointer_up(local_pos: Vector2) -> void:
	if _dragging:
		_dragging = false
		var src_zone: int = int(_drag_candidate["zone"])
		var src_idx: int = int(_drag_candidate["index"])
		var src_pos: int = int(_drag_candidate["card_pos"])
		var drop: Dictionary = _find_drop_target(local_pos)
		_drag_candidate.clear()
		_drag_cards = PackedInt32Array()
		if not drop.is_empty():
			move_requested.emit(src_zone, src_idx, src_pos, int(drop["zone"]), int(drop["index"]))
		else:
			queue_redraw()
		return

	_drag_candidate.clear()
	_drag_cards = PackedInt32Array()
	_handle_tap(local_pos)


func _handle_tap(local_pos: Vector2) -> void:
	var hit: Dictionary = hit_test(local_pos)
	if hit.is_empty():
		clear_selection()
		return

	var zone: int = int(hit["zone"])
	var idx: int = int(hit["index"])
	var pos: int = int(hit["card_pos"])

	if zone == Types.Zone.STOCK:
		clear_selection()
		stock_tapped.emit()
		return

	if not _selected.is_empty():
		var sel_zone: int = int(_selected["zone"])
		var sel_idx: int = int(_selected["index"])
		var sel_pos: int = int(_selected["card_pos"])
		if sel_zone == zone and sel_idx == idx and sel_pos == pos:
			clear_selection()
			quick_move_requested.emit(sel_zone, sel_idx, sel_pos)
			return
		if zone == Types.Zone.FOUNDATION or zone == Types.Zone.TABLEAU:
			move_requested.emit(sel_zone, sel_idx, sel_pos, zone, idx)
			return

	if _can_select_hit(zone, idx, pos):
		_selected = hit.duplicate()
		selection_changed.emit(true)
		queue_redraw()
		return
	clear_selection()


func _can_select_hit(zone: int, idx: int, pos: int) -> bool:
	if zone == Types.Zone.WASTE:
		return pos >= 0
	if zone == Types.Zone.TABLEAU:
		return pos >= 0 and bool(_session.call("can_pick_tableau_stack", idx, pos))
	return false


func _find_drop_target(local_pos: Vector2) -> Dictionary:
	var g: Dictionary = _compute_geometry()
	var card_w: float = float(g["card_w"])
	var card_h: float = float(g["card_h"])
	var drag_rect: Rect2 = Rect2(
		local_pos - _drag_offset + Vector2(0.0, -card_h * 0.16),
		Vector2(card_w, card_h),
	)
	var best: Dictionary = {}
	var best_area: float = 0.0

	var foundations: Array = _session.get("foundations") as Array
	for f_idx in range(foundations.size()):
		var f_rect: Rect2 = get_foundation_rect(f_idx).grow(16.0)
		var area: float = _intersection_area(drag_rect, f_rect)
		if area > best_area:
			best_area = area
			best = {"zone": Types.Zone.FOUNDATION, "index": f_idx}

	var tableau: Array = _session.get("tableau") as Array
	for col in range(Types.TABLEAU_COUNT):
		var pile: PackedInt32Array = tableau[col] as PackedInt32Array
		var top_idx: int = maxi(0, pile.size() - 1)
		var t_rect: Rect2 = get_tableau_card_rect(col, top_idx).grow(16.0)
		var area_t: float = _intersection_area(drag_rect, t_rect)
		if area_t > best_area:
			best_area = area_t
			best = {"zone": Types.Zone.TABLEAU, "index": col}

	return best if best_area > 800.0 else {}


func _hit_test_foundations(local_pos: Vector2) -> Dictionary:
	var foundations: Array = _session.get("foundations") as Array
	for f_idx in range(foundations.size()):
		if get_foundation_rect(f_idx).has_point(local_pos):
			return {"zone": Types.Zone.FOUNDATION, "index": f_idx, "card_pos": -1}
	return {}


func _hit_test_tableau(local_pos: Vector2) -> Dictionary:
	var tableau: Array = _session.get("tableau") as Array
	for col in range(Types.TABLEAU_COUNT):
		var pile: PackedInt32Array = tableau[col] as PackedInt32Array
		if pile.is_empty():
			if get_tableau_card_rect(col, 0).has_point(local_pos):
				return {"zone": Types.Zone.TABLEAU, "index": col, "card_pos": -1}
			continue
		for pos in range(pile.size() - 1, -1, -1):
			if get_tableau_card_rect(col, pos).has_point(local_pos):
				return {"zone": Types.Zone.TABLEAU, "index": col, "card_pos": pos}
		var top_r: Rect2 = get_tableau_card_rect(col, pile.size() - 1)
		var extra: Rect2 = Rect2(top_r.position, Vector2(top_r.size.x, top_r.size.y + 32.0))
		if extra.has_point(local_pos):
			return {"zone": Types.Zone.TABLEAU, "index": col, "card_pos": pile.size() - 1}
	return {}


func _compute_geometry() -> Dictionary:
	var board_w: float = maxf(size.x, 540.0)
	var board_h: float = maxf(size.y, 720.0)
	var frame_pad: float = 16.0
	var inner_pad_x: float = 18.0
	var inner_pad_y: float = 16.0
	var inner_w: float = board_w - (frame_pad + inner_pad_x) * 2.0
	var gap: float = clampf(inner_w * 0.022, 14.0, 22.0)
	var max_col_w: float = (inner_w - gap * 3.0) / 4.0
	var card_w: float = clampf(max_col_w, 100.0, 248.0)
	var card_h: float = clampf(card_w * 1.28, 178.0, 318.0)
	var table_w: float = card_w * 4.0 + gap * 3.0
	var origin_x: float = (board_w - table_w) * 0.5

	var moves_y: float = frame_pad + 14.0
	var moves_h: float = 46.0

	var f_count: int = int(_session.get("foundation_slot_count")) if _session != null else 3
	var f_w: float = card_w
	var f_h: float = clampf(card_h * 0.94, 170.0, 300.0)
	var f_total_w: float = float(f_count) * f_w + float(maxi(0, f_count - 1)) * gap
	var f_start_x: float = (board_w - f_total_w) * 0.5

	var top_y: float = moves_y + moves_h + 16.0
	var tray_pad: float = 14.0
	var bottom_h: float = clampf(card_h * 0.94, 168.0, 300.0)
	var bottom_y: float = board_h - frame_pad - inner_pad_y - bottom_h - tray_pad
	var tableau_y: float = top_y + f_h + 20.0
	var tableau_avail_h: float = maxf(card_h, bottom_y - tray_pad - 18.0 - tableau_y)
	var default_step_up: float = clampf(card_h * 0.22, 46.0, 66.0)
	var waste_fan: float = clampf(card_w * 0.24, 34.0, 56.0)

	return {
		"frame_pad": frame_pad,
		"origin_x": origin_x,
		"table_w": table_w,
		"gap": gap,
		"card_w": card_w,
		"card_h": card_h,
		"moves_y": moves_y,
		"moves_h": moves_h,
		"f_count": f_count,
		"f_w": f_w,
		"f_h": f_h,
		"f_start_x": f_start_x,
		"top_y": top_y,
		"tableau_y": tableau_y,
		"tableau_avail_h": tableau_avail_h,
		"tray_pad": tray_pad,
		"bottom_y": bottom_y,
		"bottom_h": bottom_h,
		"default_step_up": default_step_up,
		"waste_fan": waste_fan,
	}


func _compute_column_steps(g: Dictionary, col: int) -> Dictionary:
	var tableau: Array = _session.get("tableau") as Array
	var pile: PackedInt32Array = tableau[col] as PackedInt32Array
	var face_up_idx: int = (_session.get("face_up_from") as PackedInt32Array)[col]
	var down_count: int = mini(face_up_idx, maxi(0, pile.size() - 1))
	var up_count: int = maxi(0, pile.size() - 1 - down_count)
	var target_down: float = clampf(float(g["card_h"]) * 0.10, 18.0, 28.0)
	var target_up: float = float(g["default_step_up"])
	var max_span: float = maxf(10.0, float(g["tableau_avail_h"]) - float(g["card_h"]))
	var needed: float = float(down_count) * target_down + float(up_count) * target_up
	if needed <= max_span or needed <= 0.0:
		return {"down": target_down, "up": target_up}
	var scale_f: float = max_span / needed
	return {
		"down": maxf(14.0, target_down * scale_f),
		"up": maxf(38.0, target_up * scale_f),
	}


func _col_x(g: Dictionary, col: int) -> float:
	return float(g["origin_x"]) + float(col) * (float(g["card_w"]) + float(g["gap"]))


func _visible_waste_count() -> int:
	if _session == null:
		return 0
	return mini(3, (_session.get("waste") as PackedInt32Array).size())


func _is_dragging_from(zone: int, idx: int) -> bool:
	return (
		_dragging
		and not _drag_candidate.is_empty()
		and int(_drag_candidate["zone"]) == zone
		and int(_drag_candidate["index"]) == idx
	)


func _is_waste_selected() -> bool:
	return not _selected.is_empty() and int(_selected["zone"]) == Types.Zone.WASTE


func _is_tableau_card_selected(col: int, pos: int) -> bool:
	return (
		not _selected.is_empty()
		and int(_selected["zone"]) == Types.Zone.TABLEAU
		and int(_selected["index"]) == col
		and pos >= int(_selected["card_pos"])
	)


func _highlight_for_stock() -> Color:
	if not _hint.is_empty() and str(_hint.get("action", "")) == "draw":
		return Drawer.COLOR_HINT_BLUE
	return Color.TRANSPARENT


func _highlight_for_waste_top() -> Color:
	if _is_waste_selected():
		return Drawer.COLOR_SELECT_GOLD
	if (
		not _hint.is_empty()
		and str(_hint.get("action", "")) == "move"
		and int(_hint.get("source_zone", -1)) == Types.Zone.WASTE
	):
		return Drawer.COLOR_HINT_BLUE
	return Color.TRANSPARENT


func _highlight_for_foundation(slot_idx: int) -> Color:
	if (
		not _hint.is_empty()
		and str(_hint.get("action", "")) == "move"
		and int(_hint.get("target_zone", -1)) == Types.Zone.FOUNDATION
		and int(_hint.get("target_index", -1)) == slot_idx
	):
		return Drawer.COLOR_HINT_BLUE
	return Color.TRANSPARENT


func _highlight_for_tableau_empty(col: int) -> Color:
	if (
		not _hint.is_empty()
		and str(_hint.get("action", "")) == "move"
		and int(_hint.get("target_zone", -1)) == Types.Zone.TABLEAU
		and int(_hint.get("target_index", -1)) == col
	):
		return Drawer.COLOR_HINT_BLUE
	return Color.TRANSPARENT


func _highlight_for_tableau_card(col: int, pos: int) -> Color:
	if _is_tableau_card_selected(col, pos):
		return Drawer.COLOR_SELECT_GOLD
	if not _hint.is_empty() and str(_hint.get("action", "")) == "move":
		if (
			int(_hint.get("source_zone", -1)) == Types.Zone.TABLEAU
			and int(_hint.get("source_index", -1)) == col
			and pos >= int(_hint.get("card_pos", 999))
		):
			return Drawer.COLOR_HINT_BLUE
		if (
			int(_hint.get("target_zone", -1)) == Types.Zone.TABLEAU
			and int(_hint.get("target_index", -1)) == col
		):
			var pile: PackedInt32Array = (_session.get("tableau") as Array)[col] as PackedInt32Array
			if pos == pile.size() - 1:
				return Drawer.COLOR_HINT_BLUE
	return Color.TRANSPARENT


func _play_flash(rect: Rect2, color: Color, duration: float) -> void:
	_stop_flash_tween()
	if not animations_enabled or not is_inside_tree() or not rect.has_area():
		return
	_flash_rect = rect
	_flash_color = color
	_flash_alpha = 0.98
	_flash_tween = create_tween()
	var tw: MethodTweener = _flash_tween.tween_method(_set_flash_alpha, 0.98, 0.0, duration)
	if tw != null:
		_consume_tweener(tw.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT))
	var cb: CallbackTweener = _flash_tween.tween_callback(_finish_flash)
	if cb != null:
		_consume_tweener(cb)


func _set_anim_progress(val: float) -> void:
	_anim_progress = val
	queue_redraw()


func _set_flash_alpha(val: float) -> void:
	_flash_alpha = val
	queue_redraw()


func _finish_move_animation() -> void:
	_anim_cards = PackedInt32Array()
	_anim_progress = 1.0
	queue_redraw()


func _finish_flash() -> void:
	_flash_alpha = 0.0
	queue_redraw()


func _stop_animations() -> void:
	_stop_move_tween()
	_stop_flash_tween()


func _stop_move_tween() -> void:
	if _anim_tween != null and _anim_tween.is_valid():
		_anim_tween.kill()
	_anim_tween = null
	_anim_cards = PackedInt32Array()
	_anim_progress = 1.0


func _stop_flash_tween() -> void:
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	_flash_tween = null
	_flash_alpha = 0.0


func _intersection_area(a: Rect2, b: Rect2) -> float:
	if not a.intersects(b):
		return 0.0
	var inter: Rect2 = a.intersection(b)
	return inter.size.x * inter.size.y


func _consume_tweener(_tw: Tweener) -> void:
	pass

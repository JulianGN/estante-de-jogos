extends Control
## Mesa procedural de FreeCell via _draw com Tap-to-Move e Drag & Drop (pack-ready).

signal move_requested(
	source_zone: int,
	source_index: int,
	card_pos: int,
	target_zone: int,
	target_index: int,
)
signal quick_move_requested(source_zone: int, source_index: int, card_pos: int)
signal blocked_selection_attempted(message: String)
signal selection_changed(has_selection_state: bool)

const Types = preload("res://games/freecell/logic/FreeCellTypes.gd")
const SessionScript = preload("res://games/freecell/logic/FreeCellSession.gd")

const COLOR_FRAME: Color = Color(0.38, 0.22, 0.11, 1.0)
const COLOR_FRAME_BORDER: Color = Color(0.76, 0.52, 0.24, 1.0)
const COLOR_FELT: Color = Color(0.11, 0.31, 0.21, 1.0)
const COLOR_FELT_BORDER: Color = Color(0.22, 0.46, 0.32, 0.72)
const COLOR_HINT_BLUE: Color = Color(0.24, 0.62, 0.92, 0.95)
const COLOR_LOCKED_BG: Color = Color(0.15, 0.12, 0.09, 0.55)
const COLOR_LOCKED_BORDER: Color = Color(0.68, 0.52, 0.30, 0.45)
const COLOR_LOCKED_ICON: Color = Color(0.84, 0.68, 0.42, 0.65)
const DRAG_THRESHOLD: float = 14.0

var animations_enabled: bool = true

var _session: SessionScript
var _selected: Dictionary = {}
var _valid_destinations: Array[Dictionary] = []
var _hint: Dictionary = {}

var _press_pos: Vector2 = Vector2.ZERO
var _press_hit: Dictionary = {}
var _drag_candidate: Dictionary = {}
var _blocked_drag_message: String = ""
var _blocked_drag_notified: bool = false
var _dragging: bool = false
var _drag_pos: Vector2 = Vector2.ZERO
var _drag_offset: Vector2 = Vector2.ZERO
var _drag_cards: PackedInt32Array = PackedInt32Array()

var _anim_cards: PackedInt32Array = PackedInt32Array()
var _anim_from: Vector2 = Vector2.ZERO
var _anim_to: Vector2 = Vector2.ZERO
var _anim_progress: float = 1.0
var _anim_tween: Tween


func _init() -> void:
	custom_minimum_size = Vector2(540, 680)
	mouse_filter = Control.MOUSE_FILTER_STOP


func _exit_tree() -> void:
	_stop_animation()


func _gui_input(event: InputEvent) -> void:
	if _session == null or _session.is_won():
		return

	if event is InputEventMouseButton:
		var mouse_evt: InputEventMouseButton = event as InputEventMouseButton
		if mouse_evt.button_index != MOUSE_BUTTON_LEFT:
			return
		if mouse_evt.pressed:
			_handle_pointer_down(mouse_evt.position)
		else:
			_handle_pointer_up(mouse_evt.position)
		accept_event()
		return

	if event is InputEventMouseMotion:
		var motion_evt: InputEventMouseMotion = event as InputEventMouseMotion
		_handle_pointer_move(motion_evt.position)


func set_session(session: SessionScript) -> void:
	_session = session
	clear_selection()
	clear_hint()
	queue_redraw()


func clear_selection() -> void:
	var had: bool = not _selected.is_empty()
	_selected.clear()
	_valid_destinations.clear()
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


func play_move_animation(
	cards: PackedInt32Array,
	from_pos: Vector2,
	to_pos: Vector2,
) -> void:
	_stop_animation()
	if not animations_enabled or not is_inside_tree() or cards.is_empty():
		queue_redraw()
		return
	_anim_cards = cards.duplicate()
	_anim_from = from_pos
	_anim_to = to_pos
	_anim_progress = 0.0
	_anim_tween = create_tween()
	var tw: MethodTweener = _anim_tween.tween_method(_set_anim_progress, 0.0, 1.0, 0.14)
	if tw != null:
		_consume_tweener(tw.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT))
	var cb: CallbackTweener = _anim_tween.tween_callback(_finish_animation)
	if cb != null:
		_consume_tweener(cb)


func flush_animation() -> void:
	_stop_animation()
	queue_redraw()


func hit_test(local_pos: Vector2) -> Dictionary:
	if _session == null:
		return {}

	var fc_hit: Dictionary = _hit_test_free_cells(local_pos)
	if not fc_hit.is_empty():
		return fc_hit

	var foundation_hit: Dictionary = _hit_test_foundations(local_pos)
	if not foundation_hit.is_empty():
		return foundation_hit

	return _hit_test_tableau(local_pos)


func get_free_cell_rect(cell_idx: int) -> Rect2:
	var g: Dictionary = _compute_geometry()
	var col: int = clampi(cell_idx, 0, Types.FREE_CELL_SLOT_COUNT - 1)
	return Rect2(
		Vector2(_col_x(g, col), float(g["top_y"])),
		Vector2(float(g["card_w"]), float(g["card_h"])),
	)


func get_foundation_rect(foundation_idx: int) -> Rect2:
	var g: Dictionary = _compute_geometry()
	var col: int = 4 + clampi(foundation_idx, 0, Types.FOUNDATION_COUNT - 1)
	return Rect2(
		Vector2(_col_x(g, col), float(g["top_y"])),
		Vector2(float(g["card_w"]), float(g["card_h"])),
	)


func get_tableau_card_rect(col_idx: int, card_pos: int) -> Rect2:
	var g: Dictionary = _compute_geometry()
	var col: int = clampi(col_idx, 0, Types.TABLEAU_COUNT - 1)
	var card_w: float = float(g["card_w"])
	var card_h: float = float(g["card_h"])
	var x: float = _col_x(g, col)
	var y: float = float(g["tableau_y"])

	if _session == null or card_pos <= 0:
		return Rect2(Vector2(x, y), Vector2(card_w, card_h))

	var pile: PackedInt32Array = _session.tableau[col]
	if pile.is_empty():
		return Rect2(Vector2(x, y), Vector2(card_w, card_h))

	var step_up: float = _compute_column_step(g, col)
	var clamped_pos: int = mini(card_pos, pile.size() - 1)
	y += float(clamped_pos) * step_up
	return Rect2(Vector2(x, y), Vector2(card_w, card_h))


func _hit_test_free_cells(local_pos: Vector2) -> Dictionary:
	for fc in range(Types.FREE_CELL_SLOT_COUNT):
		if get_free_cell_rect(fc).has_point(local_pos):
			if not _session.is_free_cell_unlocked(fc):
				return {}
			var has_card: bool = _session.free_cells[fc] != Types.EMPTY_CELL
			return {
				"zone": Types.Zone.FREE_CELL,
				"index": fc,
				"card_pos": 0 if has_card else -1,
			}
	return {}


func _hit_test_foundations(local_pos: Vector2) -> Dictionary:
	for f in range(Types.FOUNDATION_COUNT):
		if get_foundation_rect(f).has_point(local_pos):
			var fpile: PackedInt32Array = _session.foundations[f]
			return {
				"zone": Types.Zone.FOUNDATION,
				"index": f,
				"card_pos": fpile.size() - 1 if not fpile.is_empty() else -1,
			}
	return {}


func _hit_test_tableau(local_pos: Vector2) -> Dictionary:
	for col in range(Types.TABLEAU_COUNT):
		var tpile: PackedInt32Array = _session.tableau[col]
		if tpile.is_empty():
			if get_tableau_card_rect(col, 0).has_point(local_pos):
				return {"zone": Types.Zone.TABLEAU, "index": col, "card_pos": -1}
			continue
		for pos in range(tpile.size() - 1, -1, -1):
			if get_tableau_card_rect(col, pos).has_point(local_pos):
				return {"zone": Types.Zone.TABLEAU, "index": col, "card_pos": pos}
		var top_rect: Rect2 = get_tableau_card_rect(col, tpile.size() - 1)
		var extra_rect: Rect2 = Rect2(
			top_rect.position,
			Vector2(top_rect.size.x, top_rect.size.y + 28.0),
		)
		if extra_rect.has_point(local_pos):
			return {"zone": Types.Zone.TABLEAU, "index": col, "card_pos": tpile.size() - 1}
	return {}


func _draw() -> void:
	var g: Dictionary = _compute_geometry()
	_draw_table_frame(g)
	if _session == null:
		return

	var font: Font = get_theme_default_font()
	_draw_top_divider(g)
	_draw_free_cells(font)
	_draw_foundations(font)
	_draw_tableau(font)
	_draw_flight_overlay(g, font)
	_draw_drag_overlay(g, font)


func _draw_table_frame(g: Dictionary) -> void:
	var outer: Rect2 = g["outer_rect"] as Rect2
	var frame_box: StyleBoxFlat = StyleBoxFlat.new()
	frame_box.bg_color = COLOR_FRAME
	frame_box.border_width_left = 3
	frame_box.border_width_top = 3
	frame_box.border_width_right = 3
	frame_box.border_width_bottom = 6
	frame_box.border_color = COLOR_FRAME_BORDER
	frame_box.border_blend = true
	frame_box.set_corner_radius_all(20)
	frame_box.shadow_color = Color(0.03, 0.015, 0.005, 0.44)
	frame_box.shadow_size = 10
	frame_box.shadow_offset = Vector2(0, 5)
	draw_style_box(frame_box, outer)

	var table_rect: Rect2 = g["table_rect"] as Rect2
	var felt_box: StyleBoxFlat = StyleBoxFlat.new()
	felt_box.bg_color = COLOR_FELT
	felt_box.border_width_left = 2
	felt_box.border_width_top = 2
	felt_box.border_width_right = 2
	felt_box.border_width_bottom = 2
	felt_box.border_color = COLOR_FELT_BORDER
	felt_box.set_corner_radius_all(14)
	draw_style_box(felt_box, table_rect)


func _draw_top_divider(g: Dictionary) -> void:
	var div_x: float = _col_x(g, 4) - float(g["center_gap"]) * 0.5
	var top_y: float = float(g["top_y"]) + 8.0
	var bot_y: float = float(g["top_y"]) + float(g["card_h"]) - 8.0
	draw_line(
		Vector2(div_x, top_y),
		Vector2(div_x, bot_y),
		Color(0.84, 0.68, 0.42, 0.34),
		2.0,
		true,
	)


func _draw_free_cells(font: Font) -> void:
	for fc in range(Types.FREE_CELL_SLOT_COUNT):
		var rect: Rect2 = get_free_cell_rect(fc)
		if not _session.is_free_cell_unlocked(fc):
			_draw_locked_free_cell(rect, font)
			continue
		var card_id: int = _session.free_cells[fc]
		var card_pos: int = 0 if card_id != Types.EMPTY_CELL else -1
		var hl: Color = _slot_highlight_color(Types.Zone.FREE_CELL, fc, card_pos)
		if card_id == Types.EMPTY_CELL or _is_card_hidden_by_drag(Types.Zone.FREE_CELL, fc, 0):
			CardDrawer.draw_empty_slot(self, rect, font, "", -1, hl)
			continue
		CardDrawer.draw_card_face(self, rect, card_id, font, hl)


func _draw_locked_free_cell(rect: Rect2, _font: Font) -> void:
	var radius: int = maxi(6, int(round(rect.size.x * 0.10)))
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = COLOR_LOCKED_BG
	box.border_width_left = 2
	box.border_width_top = 2
	box.border_width_right = 2
	box.border_width_bottom = 2
	box.border_color = COLOR_LOCKED_BORDER
	box.set_corner_radius_all(radius)
	draw_style_box(box, rect)

	var c: Vector2 = rect.get_center()
	var d: float = minf(rect.size.x, rect.size.y) * 0.18
	draw_line(c + Vector2(-d, -d), c + Vector2(d, d), COLOR_LOCKED_ICON, 3.0, true)
	draw_line(c + Vector2(-d, d), c + Vector2(d, -d), COLOR_LOCKED_ICON, 3.0, true)


func _draw_foundations(font: Font) -> void:
	for f in range(Types.FOUNDATION_COUNT):
		var rect: Rect2 = get_foundation_rect(f)
		var pile: PackedInt32Array = _session.foundations[f]
		var hl: Color = _slot_highlight_color(Types.Zone.FOUNDATION, f, pile.size() - 1)
		if pile.is_empty():
			CardDrawer.draw_empty_slot(self, rect, font, "A", -1, hl)
			continue
		var top_idx: int = pile.size() - 1
		if _is_card_hidden_by_drag(Types.Zone.FOUNDATION, f, top_idx):
			if pile.size() >= 2:
				CardDrawer.draw_card_face(self, rect, pile[top_idx - 1], font, hl)
			else:
				CardDrawer.draw_empty_slot(self, rect, font, "A", -1, hl)
			continue
		CardDrawer.draw_card_face(self, rect, pile[top_idx], font, hl)


func _draw_tableau(font: Font) -> void:
	for col in range(Types.TABLEAU_COUNT):
		var pile: PackedInt32Array = _session.tableau[col]
		if pile.is_empty():
			var empty_rect: Rect2 = get_tableau_card_rect(col, 0)
			var empty_hl: Color = _slot_highlight_color(Types.Zone.TABLEAU, col, -1)
			CardDrawer.draw_empty_slot(self, empty_rect, font, "", -1, empty_hl)
			continue

		for pos in range(pile.size()):
			if _is_card_hidden_by_drag(Types.Zone.TABLEAU, col, pos):
				continue
			var card_rect: Rect2 = get_tableau_card_rect(col, pos)
			var hl: Color = _slot_highlight_color(Types.Zone.TABLEAU, col, pos)
			CardDrawer.draw_card_face(self, card_rect, pile[pos], font, hl)


func _draw_flight_overlay(g: Dictionary, font: Font) -> void:
	if _anim_cards.is_empty() or _anim_progress >= 1.0:
		return
	var card_size: Vector2 = Vector2(float(g["card_w"]), float(g["card_h"]))
	var pos: Vector2 = _anim_from.lerp(_anim_to, _anim_progress)
	var step: float = maxf(26.0, roundf(card_size.y * 0.24))
	for i in range(_anim_cards.size()):
		var rect: Rect2 = Rect2(pos + Vector2(0.0, float(i) * step), card_size)
		CardDrawer.draw_card_face(self, rect, _anim_cards[i], font, Color(0, 0, 0, 0), true)


func _draw_drag_overlay(g: Dictionary, font: Font) -> void:
	if not _dragging or _drag_cards.is_empty():
		return
	var card_size: Vector2 = Vector2(float(g["card_w"]), float(g["card_h"]))
	var base_pos: Vector2 = _drag_pos - _drag_offset
	var step: float = maxf(28.0, roundf(card_size.y * 0.26))
	for i in range(_drag_cards.size()):
		var rect: Rect2 = Rect2(base_pos + Vector2(0.0, float(i) * step), card_size)
		CardDrawer.draw_card_face(
			self, rect, _drag_cards[i], font, CardDrawer.COLOR_SELECT_GOLD, true
		)


func _handle_pointer_down(local_pos: Vector2) -> void:
	_press_pos = local_pos
	_press_hit = hit_test(local_pos)
	_drag_candidate = {}
	_blocked_drag_message = ""
	_blocked_drag_notified = false
	_dragging = false
	_drag_cards = PackedInt32Array()

	if _press_hit.is_empty():
		return

	var zone: int = int(_press_hit["zone"])
	var idx: int = int(_press_hit["index"])
	var pos: int = int(_press_hit["card_pos"])
	var slice: PackedInt32Array = _session.call("_extract_movable_slice", zone, idx, pos)
	if not slice.is_empty():
		_drag_candidate = _press_hit.duplicate()
	elif zone == Types.Zone.TABLEAU:
		var diag: Dictionary = _session.diagnose_tableau_selection(idx, pos)
		if str(diag.get("status", "")) == "too_large":
			_blocked_drag_message = str(diag.get("message", ""))


func _handle_pointer_move(local_pos: Vector2) -> void:
	if _drag_candidate.is_empty():
		if (
			not _blocked_drag_message.is_empty()
			and not _blocked_drag_notified
			and local_pos.distance_to(_press_pos) >= DRAG_THRESHOLD
		):
			_blocked_drag_notified = true
			blocked_selection_attempted.emit(_blocked_drag_message)
		return
	if not _dragging:
		if local_pos.distance_to(_press_pos) < DRAG_THRESHOLD:
			return
		var zone: int = int(_drag_candidate["zone"])
		var idx: int = int(_drag_candidate["index"])
		var pos: int = int(_drag_candidate["card_pos"])
		var slice: PackedInt32Array = _session.call("_extract_movable_slice", zone, idx, pos)
		if slice.is_empty():
			_drag_candidate.clear()
			return
		_dragging = true
		_drag_cards = slice
		_drag_pos = local_pos
		var origin_rect: Rect2 = _rect_for_hit(zone, idx, pos)
		_drag_offset = _press_pos - origin_rect.position
		_set_selection(_drag_candidate)
		queue_redraw()
		return

	_drag_pos = local_pos
	queue_redraw()


func _handle_pointer_up(local_pos: Vector2) -> void:
	if _dragging:
		var drop_target: Dictionary = _find_drop_target()
		_dragging = false
		_drag_candidate.clear()
		_drag_cards = PackedInt32Array()
		var src: Dictionary = _selected.duplicate()
		clear_selection()
		if not drop_target.is_empty() and not src.is_empty():
			(
				move_requested
				. emit(
					int(src["zone"]),
					int(src["index"]),
					int(src["card_pos"]),
					int(drop_target["zone"]),
					int(drop_target["index"]),
				)
			)
		return

	_drag_candidate.clear()
	var blocked_msg: String = _blocked_drag_message
	var already_notified: bool = _blocked_drag_notified
	_blocked_drag_message = ""
	_blocked_drag_notified = false

	var tap_hit: Dictionary = hit_test(local_pos)
	if tap_hit.is_empty():
		clear_selection()
		return

	var zone: int = int(tap_hit["zone"])
	var idx: int = int(tap_hit["index"])
	var pos: int = int(tap_hit["card_pos"])

	if not _selected.is_empty():
		if _is_valid_destination(zone, idx):
			var src: Dictionary = _selected.duplicate()
			clear_selection()
			(
				move_requested
				. emit(
					int(src["zone"]),
					int(src["index"]),
					int(src["card_pos"]),
					zone,
					idx,
				)
			)
			return

		if (
			int(_selected["zone"]) == zone
			and int(_selected["index"]) == idx
			and int(_selected["card_pos"]) == pos
		):
			clear_selection()
			quick_move_requested.emit(zone, idx, pos)
			return

	var slice: PackedInt32Array = _session.call("_extract_movable_slice", zone, idx, pos)
	if not slice.is_empty():
		_set_selection(tap_hit)
		return

	clear_selection()
	if zone == Types.Zone.TABLEAU:
		var diag: Dictionary = _session.diagnose_tableau_selection(idx, pos)
		if str(diag.get("status", "")) == "too_large" and not already_notified:
			var msg: String = str(diag.get("message", blocked_msg))
			if not msg.is_empty():
				blocked_selection_attempted.emit(msg)


func _set_selection(hit: Dictionary) -> void:
	_selected = hit.duplicate()
	_valid_destinations = (
		_session
		. get_valid_destinations(
			int(hit["zone"]),
			int(hit["index"]),
			int(hit["card_pos"]),
		)
	)
	selection_changed.emit(true)
	queue_redraw()


func _is_valid_destination(zone: int, index: int) -> bool:
	for dest in _valid_destinations:
		if int(dest["zone"]) == zone and int(dest["index"]) == index:
			return true
	return false


func _find_drop_target() -> Dictionary:
	if _valid_destinations.is_empty():
		return {}
	var g: Dictionary = _compute_geometry()
	var card_size: Vector2 = Vector2(float(g["card_w"]), float(g["card_h"]))
	var drag_rect: Rect2 = Rect2(_drag_pos - _drag_offset, card_size)
	var best_dest: Dictionary = {}
	var best_area: float = 0.0

	for dest in _valid_destinations:
		var target_rect: Rect2 = _target_rect_for_dest(int(dest["zone"]), int(dest["index"]))
		var inter: Rect2 = drag_rect.intersection(target_rect)
		var area: float = inter.size.x * inter.size.y
		if area > best_area:
			best_area = area
			best_dest = dest

	return best_dest


func _target_rect_for_dest(zone: int, index: int) -> Rect2:
	if zone == Types.Zone.FREE_CELL:
		return get_free_cell_rect(index)
	if zone == Types.Zone.FOUNDATION:
		return get_foundation_rect(index)
	var pile: PackedInt32Array = _session.tableau[index]
	if pile.is_empty():
		return get_tableau_card_rect(index, 0)
	return get_tableau_card_rect(index, pile.size() - 1)


func _rect_for_hit(zone: int, index: int, card_pos: int) -> Rect2:
	if zone == Types.Zone.FREE_CELL:
		return get_free_cell_rect(index)
	if zone == Types.Zone.FOUNDATION:
		return get_foundation_rect(index)
	return get_tableau_card_rect(index, card_pos)


func _is_card_hidden_by_drag(zone: int, index: int, pos: int) -> bool:
	if not _dragging or _selected.is_empty():
		return false
	if int(_selected["zone"]) != zone or int(_selected["index"]) != index:
		return false
	if zone == Types.Zone.TABLEAU:
		return pos >= int(_selected["card_pos"])
	return pos == int(_selected["card_pos"])


func _slot_highlight_color(zone: int, index: int, card_pos: int) -> Color:
	var color: Color = _selection_highlight_color(zone, index, card_pos)
	if color.a > 0.01:
		return color
	return _hint_highlight_color(zone, index, card_pos)


func _selection_highlight_color(zone: int, index: int, card_pos: int) -> Color:
	if _selected.is_empty():
		return Color(0.0, 0.0, 0.0, 0.0)
	if (
		int(_selected["zone"]) == zone
		and int(_selected["index"]) == index
		and int(_selected["card_pos"]) == card_pos
	):
		return CardDrawer.COLOR_SELECT_GOLD
	if (
		(zone == Types.Zone.FOUNDATION or zone == Types.Zone.FREE_CELL)
		and _is_valid_destination(zone, index)
	):
		return CardDrawer.COLOR_VALID_GREEN
	if zone == Types.Zone.TABLEAU and _is_valid_destination(zone, index):
		var pile: PackedInt32Array = _session.tableau[index]
		if (
			(pile.is_empty() and card_pos == -1)
			or (not pile.is_empty() and card_pos == pile.size() - 1)
		):
			return CardDrawer.COLOR_VALID_GREEN
	return Color(0.0, 0.0, 0.0, 0.0)


func _hint_highlight_color(zone: int, index: int, card_pos: int) -> Color:
	var color: Color = Color(0.0, 0.0, 0.0, 0.0)
	if _hint.is_empty():
		return color
	if str(_hint.get("action", "none")) != "move":
		return color
	var is_source: bool = (
		int(_hint.get("source_zone", -1)) == zone
		and int(_hint.get("source_index", -1)) == index
		and int(_hint.get("card_pos", -1)) == card_pos
	)
	var is_target: bool = (
		int(_hint.get("target_zone", -1)) == zone and int(_hint.get("target_index", -1)) == index
	)
	if is_source:
		color = COLOR_HINT_BLUE
	elif is_target:
		if zone == Types.Zone.FOUNDATION or zone == Types.Zone.FREE_CELL:
			color = CardDrawer.COLOR_VALID_GREEN
		else:
			var tpile: PackedInt32Array = _session.tableau[index]
			if (
				(tpile.is_empty() and card_pos == -1)
				or (not tpile.is_empty() and card_pos == tpile.size() - 1)
			):
				color = CardDrawer.COLOR_VALID_GREEN
	return color


func _compute_geometry() -> Dictionary:
	var eff: Vector2 = _effective_size()
	var outer_rect: Rect2 = Rect2(Vector2(2.0, 2.0), eff - Vector2(4.0, 4.0))
	var table_rect: Rect2 = outer_rect.grow(-10.0)
	var pad_x: float = 10.0
	var pad_y: float = 14.0
	var avail_w: float = maxf(280.0, table_rect.size.x - pad_x * 2.0)
	var gap_x: float = maxf(5.0, floorf(avail_w * 0.008))
	var center_gap: float = maxf(gap_x + 10.0, floorf(avail_w * 0.022))
	var total_gaps: float = gap_x * 6.0 + center_gap
	var card_w: float = floorf((avail_w - total_gaps) / 8.0)
	var card_h: float = roundf(card_w * 1.44)
	var row_gap: float = maxf(18.0, roundf(card_h * 0.16))
	var grid_w: float = card_w * 8.0 + total_gaps
	var start_x: float = table_rect.position.x + roundf((table_rect.size.x - grid_w) * 0.5)
	var top_y: float = table_rect.position.y + pad_y
	var tableau_y: float = top_y + card_h + row_gap
	var max_col_h: float = maxf(
		card_h + 60.0,
		table_rect.position.y + table_rect.size.y - pad_y - tableau_y,
	)

	return {
		"outer_rect": outer_rect,
		"table_rect": table_rect,
		"start_x": start_x,
		"gap_x": gap_x,
		"center_gap": center_gap,
		"card_w": card_w,
		"card_h": card_h,
		"top_y": top_y,
		"tableau_y": tableau_y,
		"max_col_h": max_col_h,
	}


func _col_x(g: Dictionary, col: int) -> float:
	var gap_x: float = float(g["gap_x"])
	var extra_center: float = (float(g["center_gap"]) - gap_x) if col >= 4 else 0.0
	return float(g["start_x"]) + float(col) * (float(g["card_w"]) + gap_x) + extra_center


func _compute_column_step(g: Dictionary, col: int) -> float:
	var card_h: float = float(g["card_h"])
	var max_col_h: float = float(g["max_col_h"])
	var step_up: float = maxf(30.0, roundf(card_h * 0.29))
	var pile: PackedInt32Array = _session.tableau[col]
	var count_gaps: int = maxi(0, pile.size() - 1)
	var extra_h: float = float(count_gaps) * step_up
	if card_h + extra_h > max_col_h and extra_h > 1.0:
		var scale: float = maxf(0.32, (max_col_h - card_h) / extra_h)
		step_up = maxf(22.0, floorf(step_up * scale))
	return step_up


func _effective_size() -> Vector2:
	if size.x > 64.0 and size.y > 64.0:
		return size
	return custom_minimum_size


func _set_anim_progress(val: float) -> void:
	_anim_progress = val
	queue_redraw()


func _finish_animation() -> void:
	_anim_cards = PackedInt32Array()
	_anim_progress = 1.0
	queue_redraw()


func _stop_animation() -> void:
	if _anim_tween != null and _anim_tween.is_valid():
		_anim_tween.kill()
	_anim_tween = null
	_anim_cards = PackedInt32Array()
	_anim_progress = 1.0


func _consume_tweener(_tw: Tweener) -> void:
	pass

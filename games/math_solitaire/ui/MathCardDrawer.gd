extends RefCounted
## Desenho vetorial procedural do Math Solitaire fiel às referências (pack-ready, sem class_name).

const Types = preload("res://games/math_solitaire/logic/MathSolitaireTypes.gd")

const COLOR_CARD_FACE: Color = Color(0.988, 0.976, 0.957, 1.0)
const COLOR_CARD_BORDER: Color = Color(0.84, 0.80, 0.75, 1.0)
const COLOR_CARD_INNER_LINE: Color = Color(0.93, 0.90, 0.86, 1.0)
const COLOR_INK: Color = Color(0.24, 0.08, 0.07, 1.0)
const COLOR_TAB_GOLD: Color = Color(0.99, 0.80, 0.30, 1.0)
const COLOR_TAB_BORDER: Color = Color(0.84, 0.56, 0.12, 1.0)
const COLOR_BACK_FRAME: Color = Color(0.99, 0.98, 0.97, 1.0)
const COLOR_BACK_RED: Color = Color(0.91, 0.33, 0.33, 1.0)
const COLOR_BACK_DETAIL: Color = Color(0.97, 0.52, 0.51, 0.78)
const COLOR_SLOT_BG: Color = Color(0.06, 0.35, 0.18, 0.62)
const COLOR_SLOT_BORDER: Color = Color(0.05, 0.28, 0.14, 0.42)
const COLOR_SLOT_TEXT: Color = Color(0.92, 0.96, 0.93, 0.76)
const COLOR_DOT_FILLED: Color = Color(0.20, 0.68, 0.24, 1.0)
const COLOR_DOT_EMPTY: Color = Color(0.42, 0.50, 0.44, 0.80)
const COLOR_MOVES_TRACK: Color = Color(0.05, 0.30, 0.15, 0.85)
const COLOR_MOVES_FILL: Color = Color(0.45, 0.74, 0.26, 1.0)
const COLOR_MOVES_LOW: Color = Color(0.86, 0.32, 0.24, 1.0)
const COLOR_MOVES_TEXT: Color = Color(0.98, 0.99, 0.98, 1.0)
const COLOR_SELECT_GOLD: Color = Color(0.99, 0.80, 0.20, 1.0)
const COLOR_HINT_BLUE: Color = Color(0.24, 0.66, 0.96, 0.98)
const COLOR_REJECT_CORAL: Color = Color(0.92, 0.26, 0.22, 0.98)
const COLOR_SUCCESS_GREEN: Color = Color(0.24, 0.76, 0.36, 0.98)


static func draw_card_face(
	canvas: CanvasItem,
	rect: Rect2,
	card_data: Dictionary,
	font: Font,
	is_covered: bool = false,
	highlight_color: Color = Color(0.0, 0.0, 0.0, 0.0),
	elevated: bool = false,
) -> void:
	if canvas == null or card_data.is_empty() or not rect.has_area():
		return

	var is_answer: bool = (
		int(card_data.get("kind", Types.CardKind.EQUATION)) == Types.CardKind.ANSWER
	)
	var radius: int = maxi(12, int(round(rect.size.x * 0.09)))

	if is_answer:
		_draw_category_card(
			canvas, rect, int(card_data.get("value", 0)), font, is_covered, elevated, radius
		)
	else:
		_draw_equation_card(
			canvas, rect, str(card_data.get("expression", "")), font, is_covered, elevated, radius
		)

	if highlight_color.a > 0.01:
		draw_highlight_border(canvas, rect, highlight_color, radius)


static func draw_foundation_slot(
	canvas: CanvasItem,
	rect: Rect2,
	slot_data: Dictionary,
	equations_per_group: int,
	font: Font,
	highlight_color: Color = Color(0.0, 0.0, 0.0, 0.0),
) -> void:
	if canvas == null or not rect.has_area():
		return

	var radius: int = maxi(12, int(round(rect.size.x * 0.09)))
	if slot_data.is_empty():
		var slot_box: StyleBoxFlat = StyleBoxFlat.new()
		slot_box.bg_color = COLOR_SLOT_BG
		slot_box.border_width_left = 2
		slot_box.border_width_top = 2
		slot_box.border_width_right = 2
		slot_box.border_width_bottom = 2
		slot_box.border_color = COLOR_SLOT_BORDER
		slot_box.set_corner_radius_all(radius)
		canvas.draw_style_box(slot_box, rect)
		if highlight_color.a > 0.01:
			draw_highlight_border(canvas, rect, highlight_color, radius)
		return

	var target_val: int = int(slot_data["target_value"])
	var done_count: int = (slot_data["equation_ids"] as PackedInt32Array).size()
	var total: int = maxi(1, equations_per_group)
	_draw_category_card(canvas, rect, target_val, font, false, false, radius)
	_draw_progress_dots(canvas, rect, done_count, total)

	if highlight_color.a > 0.01:
		draw_highlight_border(canvas, rect, highlight_color, radius)


static func draw_card_back(
	canvas: CanvasItem,
	rect: Rect2,
	font: Font = null,
	badge_text: String = "",
	highlight_color: Color = Color(0.0, 0.0, 0.0, 0.0),
) -> void:
	if canvas == null or not rect.has_area():
		return

	var radius: int = maxi(12, int(round(rect.size.x * 0.09)))
	var outer: StyleBoxFlat = StyleBoxFlat.new()
	outer.bg_color = COLOR_BACK_FRAME
	outer.border_width_left = 2
	outer.border_width_top = 2
	outer.border_width_right = 2
	outer.border_width_bottom = 4
	outer.border_color = COLOR_CARD_BORDER
	outer.set_corner_radius_all(radius)
	outer.shadow_color = Color(0.03, 0.12, 0.06, 0.34)
	outer.shadow_size = 6
	outer.shadow_offset = Vector2(0, 3)
	canvas.draw_style_box(outer, rect)

	var inset: float = clampf(rect.size.x * 0.055, 6.0, 11.0)
	var inner_rect: Rect2 = rect.grow(-inset)
	if inner_rect.has_area():
		var core: StyleBoxFlat = StyleBoxFlat.new()
		core.bg_color = COLOR_BACK_RED
		core.set_corner_radius_all(maxi(8, radius - 4))
		canvas.draw_style_box(core, inner_rect)

		var line_rect: Rect2 = inner_rect.grow(-maxf(6.0, inner_rect.size.x * 0.06))
		if line_rect.has_area():
			var inner_frame: StyleBoxFlat = StyleBoxFlat.new()
			inner_frame.bg_color = Color(0.0, 0.0, 0.0, 0.0)
			inner_frame.border_width_left = 2
			inner_frame.border_width_top = 2
			inner_frame.border_width_right = 2
			inner_frame.border_width_bottom = 2
			inner_frame.border_color = COLOR_BACK_DETAIL
			inner_frame.set_corner_radius_all(maxi(6, radius - 7))
			canvas.draw_style_box(inner_frame, line_rect)
			_draw_back_emblem(canvas, line_rect, font)

	if not badge_text.is_empty() and font != null:
		_draw_stock_badge(canvas, rect, badge_text, font)

	if highlight_color.a > 0.01:
		draw_highlight_border(canvas, rect, highlight_color, radius)


static func draw_empty_slot(
	canvas: CanvasItem,
	rect: Rect2,
	font: Font,
	label_text: String = "",
	highlight_color: Color = Color(0.0, 0.0, 0.0, 0.0),
) -> void:
	if canvas == null or not rect.has_area():
		return

	var radius: int = maxi(12, int(round(rect.size.x * 0.09)))
	var slot_box: StyleBoxFlat = StyleBoxFlat.new()
	slot_box.bg_color = COLOR_SLOT_BG
	slot_box.border_width_left = 2
	slot_box.border_width_top = 2
	slot_box.border_width_right = 2
	slot_box.border_width_bottom = 2
	slot_box.border_color = COLOR_SLOT_BORDER
	slot_box.set_corner_radius_all(radius)
	canvas.draw_style_box(slot_box, rect)

	if label_text == "RESTAURAR":
		_draw_restore_icon(canvas, rect, font)
	elif not label_text.is_empty() and font != null:
		var fsize: int = _fit_font_size(
			font, label_text, rect.size.x - 16.0, rect.size.y * 0.46, 44, 20
		)
		_draw_bold_centered_text(canvas, font, rect, label_text, fsize, COLOR_SLOT_TEXT)

	if highlight_color.a > 0.01:
		draw_highlight_border(canvas, rect, highlight_color, radius)


static func draw_moves_bar(
	canvas: CanvasItem,
	rect: Rect2,
	moves_remaining: int,
	move_limit: int,
	font: Font,
) -> void:
	if canvas == null or font == null or not rect.has_area():
		return

	var label_w: float = clampf(rect.size.x * 0.23, 148.0, 210.0)
	var label_rect: Rect2 = Rect2(rect.position, Vector2(label_w, rect.size.y))
	var lbl_size: int = _fit_font_size(
		font, "Movimentos", label_w - 8.0, rect.size.y * 0.85, 28, 18
	)
	_draw_bold_left_text(canvas, font, label_rect, "Movimentos", lbl_size, COLOR_MOVES_TEXT)

	var track_x: float = rect.position.x + label_w + 10.0
	var track_h: float = clampf(rect.size.y * 0.78, 30.0, 38.0)
	var track_y: float = rect.position.y + (rect.size.y - track_h) * 0.5
	var track_w: float = maxf(60.0, rect.size.x - label_w - 10.0)
	var track_rect: Rect2 = Rect2(Vector2(track_x, track_y), Vector2(track_w, track_h))
	var r: int = int(round(track_h * 0.5))

	var track_box: StyleBoxFlat = StyleBoxFlat.new()
	track_box.bg_color = COLOR_MOVES_TRACK
	track_box.border_width_left = 2
	track_box.border_width_top = 2
	track_box.border_width_right = 2
	track_box.border_width_bottom = 2
	track_box.border_color = Color(0.03, 0.20, 0.10, 0.85)
	track_box.set_corner_radius_all(r)
	canvas.draw_style_box(track_box, track_rect)

	var ratio: float = 1.0
	var is_low: bool = false
	if move_limit > 0:
		ratio = clampf(float(moves_remaining) / float(move_limit), 0.0, 1.0)
		is_low = moves_remaining <= 15

	var inner_track: Rect2 = track_rect.grow(-3.0)
	if ratio > 0.001 and inner_track.has_area():
		var fill_w: float = maxf(float(r), inner_track.size.x * ratio)
		var fill_rect: Rect2 = Rect2(inner_track.position, Vector2(fill_w, inner_track.size.y))
		var fill_box: StyleBoxFlat = StyleBoxFlat.new()
		fill_box.bg_color = COLOR_MOVES_LOW if is_low else COLOR_MOVES_FILL
		fill_box.set_corner_radius_all(maxi(4, r - 3))
		canvas.draw_style_box(fill_box, fill_rect)

	if move_limit <= 0:
		_draw_bold_centered_text(canvas, font, track_rect, "∞", 38, COLOR_MOVES_TEXT)
	else:
		var val_str: String = str(maxi(0, moves_remaining))
		var val_rect: Rect2 = Rect2(
			Vector2(track_rect.position.x + 12.0, track_rect.position.y),
			Vector2(maxf(20.0, track_rect.size.x - 28.0), track_rect.size.y),
		)
		_draw_bold_right_text(canvas, font, val_rect, val_str, 26, COLOR_MOVES_TEXT)


static func draw_highlight_border(
	canvas: CanvasItem,
	rect: Rect2,
	color: Color,
	radius: int,
) -> void:
	var border_box: StyleBoxFlat = StyleBoxFlat.new()
	border_box.bg_color = Color(0.0, 0.0, 0.0, 0.0)
	border_box.border_width_left = 5
	border_box.border_width_top = 5
	border_box.border_width_right = 5
	border_box.border_width_bottom = 5
	border_box.border_color = color
	border_box.set_corner_radius_all(radius)
	canvas.draw_style_box(border_box, rect)


static func _draw_category_card(
	canvas: CanvasItem,
	rect: Rect2,
	target_val: int,
	font: Font,
	is_covered: bool,
	elevated: bool,
	radius: int,
) -> void:
	var val_str: String = str(target_val)
	var tab_h: float = clampf(rect.size.y * 0.16, 28.0, 44.0)
	var tab_rect: Rect2 = Rect2(rect.position, Vector2(rect.size.x, tab_h + 12.0))
	var tab_box: StyleBoxFlat = StyleBoxFlat.new()
	tab_box.bg_color = COLOR_TAB_GOLD
	tab_box.border_width_left = 2
	tab_box.border_width_top = 2
	tab_box.border_width_right = 2
	tab_box.border_width_bottom = 0
	tab_box.border_color = COLOR_TAB_BORDER
	tab_box.corner_radius_top_left = radius
	tab_box.corner_radius_top_right = radius
	canvas.draw_style_box(tab_box, tab_rect)

	var tab_text_rect: Rect2 = Rect2(rect.position, Vector2(rect.size.x, tab_h))
	var tab_size: int = _fit_font_size(
		font, val_str, tab_text_rect.size.x - 16.0, tab_text_rect.size.y, 28, 18
	)
	_draw_bold_centered_text(canvas, font, tab_text_rect, val_str, tab_size, COLOR_INK)

	var body_y: float = rect.position.y + tab_h - 4.0
	var body_h: float = maxf(24.0, rect.size.y - tab_h + 4.0)
	var body_rect: Rect2 = Rect2(Vector2(rect.position.x, body_y), Vector2(rect.size.x, body_h))
	_draw_ivory_body(canvas, body_rect, elevated, radius)

	if not is_covered:
		var num_rect: Rect2 = Rect2(
			Vector2(body_rect.position.x + 10.0, body_rect.position.y + body_rect.size.y * 0.12),
			Vector2(body_rect.size.x - 20.0, body_rect.size.y * 0.64),
		)
		var num_size: int = _fit_font_size(font, val_str, num_rect.size.x, num_rect.size.y, 68, 30)
		_draw_bold_centered_text(canvas, font, num_rect, val_str, num_size, COLOR_INK)


static func _draw_equation_card(
	canvas: CanvasItem,
	rect: Rect2,
	expr: String,
	font: Font,
	is_covered: bool,
	elevated: bool,
	radius: int,
) -> void:
	_draw_ivory_body(canvas, rect, elevated, radius)
	var pad_x: float = maxf(10.0, rect.size.x * 0.06)
	if is_covered:
		var strip_h: float = clampf(rect.size.y * 0.19, 32.0, 48.0)
		var strip_rect: Rect2 = Rect2(
			Vector2(rect.position.x + pad_x, rect.position.y + 4.0),
			Vector2(maxf(20.0, rect.size.x - pad_x * 2.0), strip_h),
		)
		var strip_size: int = _fit_font_size(
			font, expr, strip_rect.size.x, strip_rect.size.y, 30, 18
		)
		_draw_bold_centered_text(canvas, font, strip_rect, expr, strip_size, COLOR_INK)
		return

	var center_rect: Rect2 = Rect2(
		Vector2(rect.position.x + pad_x, rect.position.y + rect.size.y * 0.16),
		Vector2(maxf(24.0, rect.size.x - pad_x * 2.0), rect.size.y * 0.68),
	)
	var main_size: int = _fit_font_size(font, expr, center_rect.size.x, center_rect.size.y, 56, 26)
	_draw_bold_centered_text(canvas, font, center_rect, expr, main_size, COLOR_INK)


static func _draw_ivory_body(
	canvas: CanvasItem,
	rect: Rect2,
	elevated: bool,
	radius: int,
) -> void:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = COLOR_CARD_FACE
	box.border_width_left = 2
	box.border_width_top = 2
	box.border_width_right = 2
	box.border_width_bottom = 4
	box.border_color = COLOR_CARD_BORDER
	box.set_corner_radius_all(radius)
	box.shadow_color = Color(0.03, 0.12, 0.06, 0.40 if elevated else 0.24)
	box.shadow_size = 12 if elevated else 5
	box.shadow_offset = Vector2(0, 6) if elevated else Vector2(0, 3)
	canvas.draw_style_box(box, rect)

	var inner: Rect2 = rect.grow(-5.0)
	if inner.has_area():
		var inner_box: StyleBoxFlat = StyleBoxFlat.new()
		inner_box.bg_color = Color(0.0, 0.0, 0.0, 0.0)
		inner_box.border_width_left = 1
		inner_box.border_width_top = 1
		inner_box.border_width_right = 1
		inner_box.border_width_bottom = 1
		inner_box.border_color = COLOR_CARD_INNER_LINE
		inner_box.set_corner_radius_all(maxi(8, radius - 4))
		canvas.draw_style_box(inner_box, inner)


static func _draw_progress_dots(
	canvas: CanvasItem,
	rect: Rect2,
	done_count: int,
	total: int,
) -> void:
	var count: int = clampi(total, 1, 6)
	var dot_r: float = clampf(rect.size.x * 0.038, 6.0, 9.0)
	var gap: float = dot_r * 3.0
	var start_x: float = rect.get_center().x - float(count - 1) * gap * 0.5
	var y: float = rect.position.y + rect.size.y - maxf(18.0, rect.size.y * 0.11)
	for i in range(count):
		var c: Vector2 = Vector2(start_x + float(i) * gap, y)
		if i < done_count:
			canvas.draw_circle(c, dot_r, COLOR_DOT_FILLED)
		else:
			canvas.draw_arc(c, dot_r, 0.0, TAU, 18, COLOR_DOT_EMPTY, 2.2, true)


static func _draw_back_emblem(canvas: CanvasItem, line_rect: Rect2, font: Font) -> void:
	var center: Vector2 = line_rect.get_center()
	var r: float = minf(line_rect.size.x * 0.36, line_rect.size.y * 0.27)
	if r < 14.0:
		return

	var top_pt: Vector2 = center + Vector2(0.0, -r)
	var right_pt: Vector2 = center + Vector2(r, 0.0)
	var bot_pt: Vector2 = center + Vector2(0.0, r)
	var left_pt: Vector2 = center + Vector2(-r, 0.0)
	var diamond: PackedVector2Array = PackedVector2Array(
		[top_pt, right_pt, bot_pt, left_pt, top_pt]
	)
	canvas.draw_polyline(diamond, COLOR_BACK_DETAIL, 2.4, true)

	# Diagonais internas dividindo o losango em 4 quadrantes
	canvas.draw_line(
		(top_pt + left_pt) * 0.5, (bot_pt + right_pt) * 0.5, COLOR_BACK_DETAIL, 2.0, true
	)
	canvas.draw_line(
		(top_pt + right_pt) * 0.5, (bot_pt + left_pt) * 0.5, COLOR_BACK_DETAIL, 2.0, true
	)

	if font == null:
		return
	var sym_size: int = maxi(14, int(round(r * 0.42)))
	var off: float = r * 0.44
	var box_s: float = r * 0.46
	var items: Array[Dictionary] = [
		{"pos": center + Vector2(0.0, -off), "sym": "+"},
		{"pos": center + Vector2(-off, 0.0), "sym": "−"},
		{"pos": center + Vector2(off, 0.0), "sym": "÷"},
		{"pos": center + Vector2(0.0, off), "sym": "×"},
	]
	for item: Dictionary in items:
		var p: Vector2 = item["pos"] as Vector2
		var sr: Rect2 = Rect2(p - Vector2(box_s * 0.5, box_s * 0.5), Vector2(box_s, box_s))
		_draw_bold_centered_text(canvas, font, sr, str(item["sym"]), sym_size, COLOR_BACK_DETAIL)


static func _draw_stock_badge(
	canvas: CanvasItem,
	rect: Rect2,
	badge_text: String,
	font: Font,
) -> void:
	var b_h: float = clampf(rect.size.y * 0.17, 28.0, 42.0)
	var b_w: float = maxf(b_h * 1.15, float(badge_text.length()) * b_h * 0.58 + 16.0)
	var b_rect: Rect2 = Rect2(
		Vector2(rect.position.x + 2.0, rect.position.y + rect.size.y - b_h - 2.0),
		Vector2(b_w, b_h),
	)
	var b_box: StyleBoxFlat = StyleBoxFlat.new()
	b_box.bg_color = COLOR_BACK_FRAME
	b_box.corner_radius_top_right = 10
	b_box.corner_radius_bottom_left = maxi(10, int(round(rect.size.x * 0.08)))
	canvas.draw_style_box(b_box, b_rect)
	var b_size: int = _fit_font_size(font, badge_text, b_w - 8.0, b_h - 4.0, 28, 18)
	_draw_bold_centered_text(canvas, font, b_rect, badge_text, b_size, COLOR_INK)


static func _draw_restore_icon(canvas: CanvasItem, rect: Rect2, font: Font) -> void:
	var c: Vector2 = Vector2(rect.get_center().x, rect.position.y + rect.size.y * 0.42)
	var r: float = clampf(rect.size.x * 0.14, 18.0, 30.0)
	canvas.draw_arc(c, r, 0.35, TAU - 0.55, 24, COLOR_SLOT_TEXT, 4.5, true)
	var tip_angle: float = TAU - 0.55
	var tip: Vector2 = c + Vector2(cos(tip_angle), sin(tip_angle)) * r
	var arrow: PackedVector2Array = PackedVector2Array(
		[
			tip + Vector2(5.0, 7.0),
			tip + Vector2(4.0, -10.0),
			tip + Vector2(-12.0, -2.0),
		]
	)
	canvas.draw_colored_polygon(arrow, COLOR_SLOT_TEXT)
	if font != null:
		var lbl_rect: Rect2 = Rect2(
			Vector2(rect.position.x + 8.0, rect.position.y + rect.size.y * 0.64),
			Vector2(rect.size.x - 16.0, rect.size.y * 0.22),
		)
		var fsize: int = _fit_font_size(font, "RESTAURAR", lbl_rect.size.x, lbl_rect.size.y, 24, 14)
		_draw_bold_centered_text(canvas, font, lbl_rect, "RESTAURAR", fsize, COLOR_SLOT_TEXT)


static func _fit_font_size(
	font: Font,
	text: String,
	max_w: float,
	max_h: float,
	preferred: int,
	minimum: int,
) -> int:
	if font == null or text.is_empty():
		return preferred
	var size: int = preferred
	while size > minimum:
		var measured: Vector2 = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size)
		if measured.x <= max_w and measured.y <= max_h * 1.15:
			return size
		size -= 2
	return minimum


static func _draw_bold_centered_text(
	canvas: CanvasItem,
	font: Font,
	rect: Rect2,
	text: String,
	font_size: int,
	color: Color,
) -> void:
	if font == null or text.is_empty():
		return
	var asc: float = font.get_ascent(font_size)
	var desc: float = font.get_descent(font_size)
	var by: float = rect.position.y + (rect.size.y + asc - desc) * 0.5
	var pos: Vector2 = Vector2(rect.position.x, by)
	var outline_px: int = 3 if font_size >= 36 else 2
	canvas.draw_string_outline(
		font, pos, text, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, font_size, outline_px, color
	)
	canvas.draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, font_size, color)


static func _draw_bold_left_text(
	canvas: CanvasItem,
	font: Font,
	rect: Rect2,
	text: String,
	font_size: int,
	color: Color,
) -> void:
	var asc: float = font.get_ascent(font_size)
	var desc: float = font.get_descent(font_size)
	var by: float = rect.position.y + (rect.size.y + asc - desc) * 0.5
	var pos: Vector2 = Vector2(rect.position.x, by)
	canvas.draw_string_outline(
		font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, rect.size.x, font_size, 2, color
	)
	canvas.draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, rect.size.x, font_size, color)


static func _draw_bold_right_text(
	canvas: CanvasItem,
	font: Font,
	rect: Rect2,
	text: String,
	font_size: int,
	color: Color,
) -> void:
	var asc: float = font.get_ascent(font_size)
	var desc: float = font.get_descent(font_size)
	var by: float = rect.position.y + (rect.size.y + asc - desc) * 0.5
	var pos: Vector2 = Vector2(rect.position.x, by)
	canvas.draw_string_outline(
		font, pos, text, HORIZONTAL_ALIGNMENT_RIGHT, rect.size.x, font_size, 2, color
	)
	canvas.draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_RIGHT, rect.size.x, font_size, color)

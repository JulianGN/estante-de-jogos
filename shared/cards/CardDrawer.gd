class_name CardDrawer
extends RefCounted
## Desenho vetorial procedural de cartas de baralho na estética marfim/nogueira da Estante.

const COLOR_CARD_FACE: Color = Color(0.995, 0.98, 0.945, 1.0)
const COLOR_CARD_BORDER: Color = Color(0.56, 0.43, 0.30, 1.0)
const COLOR_INK_BLACK: Color = Color(0.14, 0.11, 0.10, 1.0)
const COLOR_INK_RED: Color = Color(0.75, 0.14, 0.14, 1.0)
const COLOR_BACK_FRAME: Color = Color(0.98, 0.95, 0.90, 1.0)
const COLOR_BACK_CORE: Color = Color(0.58, 0.24, 0.08, 1.0)
const COLOR_BACK_INNER: Color = Color(0.45, 0.17, 0.05, 1.0)
const COLOR_BACK_GOLD: Color = Color(0.86, 0.65, 0.30, 0.92)
const COLOR_SLOT_BG: Color = Color(0.08, 0.23, 0.15, 0.56)
const COLOR_SLOT_BORDER: Color = Color(0.84, 0.68, 0.42, 0.46)
const COLOR_SLOT_ICON: Color = Color(0.92, 0.84, 0.66, 0.42)
const COLOR_COURT_RING: Color = Color(0.84, 0.64, 0.30, 0.42)
const COLOR_SELECT_GOLD: Color = Color(0.96, 0.75, 0.22, 1.0)
const COLOR_VALID_GREEN: Color = Color(0.26, 0.78, 0.48, 0.95)


static func draw_card_face(
	canvas: CanvasItem,
	rect: Rect2,
	card_id: int,
	font: Font,
	highlight_color: Color = Color(0.0, 0.0, 0.0, 0.0),
	elevated: bool = false,
) -> void:
	if canvas == null or not CardTypes.is_valid_card(card_id) or not rect.has_area():
		return

	var radius: int = maxi(6, int(round(rect.size.x * 0.10)))
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = COLOR_CARD_FACE
	box.border_width_left = 2
	box.border_width_top = 2
	box.border_width_right = 2
	box.border_width_bottom = 3
	box.border_color = COLOR_CARD_BORDER
	box.set_corner_radius_all(radius)
	box.shadow_color = Color(0.04, 0.02, 0.01, 0.42 if elevated else 0.26)
	box.shadow_size = 10 if elevated else 4
	box.shadow_offset = Vector2(0, 5) if elevated else Vector2(0, 2)
	canvas.draw_style_box(box, rect)

	var suit: CardTypes.Suit = CardTypes.suit_of(card_id)
	var rank: int = CardTypes.rank_of(card_id)
	var ink: Color = (
		COLOR_INK_RED if CardTypes.suit_color(suit) == CardTypes.SuitColor.RED else COLOR_INK_BLACK
	)
	var rank_str: String = CardTypes.rank_label(rank)

	_draw_corner_index(canvas, rect, font, rank_str, suit, ink)
	_draw_center_emblem(canvas, rect, rank, suit, ink)

	if highlight_color.a > 0.01:
		_draw_highlight_border(canvas, rect, highlight_color, radius)


static func draw_card_back(
	canvas: CanvasItem,
	rect: Rect2,
	highlight_color: Color = Color(0.0, 0.0, 0.0, 0.0),
) -> void:
	if canvas == null or not rect.has_area():
		return

	var radius: int = maxi(6, int(round(rect.size.x * 0.10)))
	var outer: StyleBoxFlat = StyleBoxFlat.new()
	outer.bg_color = COLOR_BACK_FRAME
	outer.border_width_left = 2
	outer.border_width_top = 2
	outer.border_width_right = 2
	outer.border_width_bottom = 3
	outer.border_color = COLOR_CARD_BORDER
	outer.set_corner_radius_all(radius)
	outer.shadow_color = Color(0.04, 0.02, 0.01, 0.26)
	outer.shadow_size = 4
	outer.shadow_offset = Vector2(0, 2)
	canvas.draw_style_box(outer, rect)

	var inset: float = maxf(4.0, rect.size.x * 0.07)
	var inner_rect: Rect2 = rect.grow(-inset)
	if inner_rect.has_area():
		var core: StyleBoxFlat = StyleBoxFlat.new()
		core.bg_color = COLOR_BACK_CORE
		core.border_width_left = 2
		core.border_width_top = 2
		core.border_width_right = 2
		core.border_width_bottom = 2
		core.border_color = COLOR_BACK_GOLD
		core.set_corner_radius_all(maxi(4, radius - 3))
		canvas.draw_style_box(core, inner_rect)

		var center: Vector2 = inner_rect.get_center()
		var dx: float = inner_rect.size.x * 0.30
		var dy: float = inner_rect.size.y * 0.24
		var diamond: PackedVector2Array = PackedVector2Array(
			[
				center + Vector2(0.0, -dy),
				center + Vector2(dx, 0.0),
				center + Vector2(0.0, dy),
				center + Vector2(-dx, 0.0),
			]
		)
		canvas.draw_colored_polygon(diamond, COLOR_BACK_INNER)
		var ring: PackedVector2Array = PackedVector2Array(
			[diamond[0], diamond[1], diamond[2], diamond[3], diamond[0]]
		)
		canvas.draw_polyline(ring, COLOR_BACK_GOLD, 2.0, true)

	if highlight_color.a > 0.01:
		_draw_highlight_border(canvas, rect, highlight_color, radius)


static func draw_empty_slot(
	canvas: CanvasItem,
	rect: Rect2,
	font: Font,
	label_text: String = "",
	suit_hint: int = -1,
	highlight_color: Color = Color(0.0, 0.0, 0.0, 0.0),
) -> void:
	if canvas == null or not rect.has_area():
		return

	var radius: int = maxi(6, int(round(rect.size.x * 0.10)))
	var slot_box: StyleBoxFlat = StyleBoxFlat.new()
	slot_box.bg_color = COLOR_SLOT_BG
	slot_box.border_width_left = 2
	slot_box.border_width_top = 2
	slot_box.border_width_right = 2
	slot_box.border_width_bottom = 2
	slot_box.border_color = COLOR_SLOT_BORDER
	slot_box.set_corner_radius_all(radius)
	canvas.draw_style_box(slot_box, rect)

	if suit_hint >= 0 and suit_hint < CardTypes.SUIT_COUNT:
		draw_suit_icon(
			canvas,
			rect.get_center(),
			minf(rect.size.x, rect.size.y) * 0.22,
			suit_hint as CardTypes.Suit,
			COLOR_SLOT_ICON,
		)
	elif not label_text.is_empty() and font != null:
		var fsize: int = maxi(16, int(round(rect.size.x * 0.34)))
		_draw_centered_text(canvas, font, rect, label_text, fsize, COLOR_SLOT_ICON)

	if highlight_color.a > 0.01:
		_draw_highlight_border(canvas, rect, highlight_color, radius)


static func draw_suit_icon(
	canvas: CanvasItem,
	center: Vector2,
	radius: float,
	suit: CardTypes.Suit,
	color: Color,
) -> void:
	if canvas == null or radius <= 0.5:
		return
	match suit:
		CardTypes.Suit.SPADES:
			_draw_spade(canvas, center, radius, color)
		CardTypes.Suit.HEARTS:
			_draw_heart(canvas, center, radius, color)
		CardTypes.Suit.CLUBS:
			_draw_club(canvas, center, radius, color)
		CardTypes.Suit.DIAMONDS:
			_draw_diamond(canvas, center, radius, color)


static func _draw_corner_index(
	canvas: CanvasItem,
	rect: Rect2,
	font: Font,
	rank_str: String,
	suit: CardTypes.Suit,
	ink: Color,
) -> void:
	var pad_x: float = maxf(5.0, rect.size.x * 0.07)
	var pad_y: float = maxf(3.0, rect.size.y * 0.03)
	var top_font_size: int = maxi(16, int(round(rect.size.x * 0.26)))
	if font != null:
		var ascent: float = font.get_ascent(top_font_size)
		var baseline_y: float = rect.position.y + pad_y + ascent
		var text_w: float = rect.size.x * 0.48
		(
			canvas
			. draw_string(
				font,
				Vector2(rect.position.x + pad_x, baseline_y),
				rank_str,
				HORIZONTAL_ALIGNMENT_LEFT,
				text_w,
				top_font_size,
				ink,
			)
		)

	var mini_r: float = maxf(5.0, rect.size.x * 0.105)
	var mini_center: Vector2 = Vector2(
		rect.position.x + rect.size.x - pad_x - mini_r,
		rect.position.y + pad_y + mini_r * 1.15,
	)
	draw_suit_icon(canvas, mini_center, mini_r, suit, ink)


static func _draw_center_emblem(
	canvas: CanvasItem,
	rect: Rect2,
	rank: int,
	suit: CardTypes.Suit,
	ink: Color,
) -> void:
	var center: Vector2 = rect.position + Vector2(rect.size.x * 0.5, rect.size.y * 0.59)
	var emblem_r: float = minf(rect.size.x * 0.24, rect.size.y * 0.18)

	if rank >= CardTypes.RANK_JACK and rank <= CardTypes.RANK_KING:
		var frame_rect: Rect2 = Rect2(
			center - Vector2(emblem_r * 1.15, emblem_r * 1.25),
			Vector2(emblem_r * 2.30, emblem_r * 2.50),
		)
		canvas.draw_rect(frame_rect, COLOR_COURT_RING, false, 2.0)

	draw_suit_icon(canvas, center, emblem_r, suit, ink)


static func _draw_highlight_border(
	canvas: CanvasItem,
	rect: Rect2,
	color: Color,
	radius: int,
) -> void:
	var border_box: StyleBoxFlat = StyleBoxFlat.new()
	border_box.bg_color = Color(0.0, 0.0, 0.0, 0.0)
	border_box.border_width_left = 4
	border_box.border_width_top = 4
	border_box.border_width_right = 4
	border_box.border_width_bottom = 4
	border_box.border_color = color
	border_box.set_corner_radius_all(radius)
	canvas.draw_style_box(border_box, rect)


static func _draw_diamond(canvas: CanvasItem, center: Vector2, r: float, color: Color) -> void:
	var pts: PackedVector2Array = PackedVector2Array(
		[
			center + Vector2(0.0, -r),
			center + Vector2(r * 0.78, 0.0),
			center + Vector2(0.0, r),
			center + Vector2(-r * 0.78, 0.0),
		]
	)
	canvas.draw_colored_polygon(pts, color)


static func _draw_heart(canvas: CanvasItem, center: Vector2, r: float, color: Color) -> void:
	var lobe_r: float = r * 0.42
	canvas.draw_circle(center + Vector2(-r * 0.38, -r * 0.24), lobe_r, color)
	canvas.draw_circle(center + Vector2(r * 0.38, -r * 0.24), lobe_r, color)
	var pts: PackedVector2Array = PackedVector2Array(
		[
			center + Vector2(-r * 0.76, -r * 0.08),
			center + Vector2(0.0, -r * 0.30),
			center + Vector2(r * 0.76, -r * 0.08),
			center + Vector2(0.0, r * 0.88),
		]
	)
	canvas.draw_colored_polygon(pts, color)


static func _draw_spade(canvas: CanvasItem, center: Vector2, r: float, color: Color) -> void:
	var lobe_r: float = r * 0.38
	canvas.draw_circle(center + Vector2(-r * 0.36, r * 0.14), lobe_r, color)
	canvas.draw_circle(center + Vector2(r * 0.36, r * 0.14), lobe_r, color)
	var top_pts: PackedVector2Array = PackedVector2Array(
		[
			center + Vector2(0.0, -r * 0.90),
			center + Vector2(r * 0.72, r * 0.06),
			center + Vector2(0.0, r * 0.32),
			center + Vector2(-r * 0.72, r * 0.06),
		]
	)
	canvas.draw_colored_polygon(top_pts, color)
	var stem: PackedVector2Array = PackedVector2Array(
		[
			center + Vector2(0.0, r * 0.08),
			center + Vector2(r * 0.28, r * 0.86),
			center + Vector2(-r * 0.28, r * 0.86),
		]
	)
	canvas.draw_colored_polygon(stem, color)


static func _draw_club(canvas: CanvasItem, center: Vector2, r: float, color: Color) -> void:
	var lobe_r: float = r * 0.36
	canvas.draw_circle(center + Vector2(0.0, -r * 0.40), lobe_r, color)
	canvas.draw_circle(center + Vector2(-r * 0.40, r * 0.12), lobe_r, color)
	canvas.draw_circle(center + Vector2(r * 0.40, r * 0.12), lobe_r, color)
	canvas.draw_circle(center, r * 0.22, color)
	var stem: PackedVector2Array = PackedVector2Array(
		[
			center + Vector2(0.0, r * 0.06),
			center + Vector2(r * 0.26, r * 0.86),
			center + Vector2(-r * 0.26, r * 0.86),
		]
	)
	canvas.draw_colored_polygon(stem, color)


static func _draw_centered_text(
	canvas: CanvasItem,
	font: Font,
	rect: Rect2,
	text: String,
	font_size: int,
	color: Color,
) -> void:
	var ascent: float = font.get_ascent(font_size)
	var descent: float = font.get_descent(font_size)
	var baseline_y: float = rect.position.y + (rect.size.y + ascent - descent) * 0.5
	(
		canvas
		. draw_string(
			font,
			Vector2(rect.position.x, baseline_y),
			text,
			HORIZONTAL_ALIGNMENT_CENTER,
			rect.size.x,
			font_size,
			color,
		)
	)

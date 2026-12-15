extends RefCounted
## Utilitário interno de desenho de pinos e símbolos geométricos (sem class_name).

const Types = preload("res://games/mastermind/logic/MastermindTypes.gd")

const COLOR_SHADOW: Color = Color(0.03, 0.015, 0.005, 0.38)
const COLOR_INK_LIGHT: Color = Color(0.98, 0.96, 0.92, 0.92)
const COLOR_INK_DARK: Color = Color(0.18, 0.11, 0.06, 0.90)


static func draw_peg(
	canvas: CanvasItem,
	center: Vector2,
	radius: float,
	symbol_id: int,
	dimmed: bool = false,
	highlight: bool = false,
) -> void:
	if canvas == null or radius <= 1.0:
		return
	var info: Dictionary = Types.symbol_info(symbol_id)
	var base_color: Color = info["color"] as Color
	var border_color: Color = info["border"] as Color
	var shape: int = int(info["shape"])
	var dark_ink: bool = bool(info["dark_ink"])
	if dimmed:
		base_color = base_color.lerp(Color(0.28, 0.20, 0.14, 1.0), 0.55)
		border_color = border_color.lerp(Color(0.32, 0.24, 0.18, 1.0), 0.55)

	if highlight:
		canvas.draw_circle(center, radius + 5.0, Color(0.98, 0.78, 0.28, 0.30))
		canvas.draw_arc(
			center, radius + 4.0, 0.0, TAU, 32, Color(0.98, 0.78, 0.28, 0.95), 3.0, true
		)

	canvas.draw_circle(center + Vector2(0.0, radius * 0.15), radius * 0.95, COLOR_SHADOW)
	canvas.draw_circle(center, radius, border_color)
	canvas.draw_circle(center - Vector2(0.0, radius * 0.05), radius * 0.86, base_color)

	var ink_color: Color = COLOR_INK_DARK if dark_ink else COLOR_INK_LIGHT
	if dimmed:
		ink_color.a *= 0.45
	_draw_symbol(canvas, center - Vector2(0.0, radius * 0.04), radius * 0.44, shape, ink_color)


static func _draw_symbol(
	canvas: CanvasItem, center: Vector2, r: float, shape: int, ink: Color
) -> void:
	var stroke: float = maxf(2.0, r * 0.26)
	match shape:
		Types.SymbolShape.CIRCLE:
			canvas.draw_arc(center, r * 0.85, 0.0, TAU, 28, ink, stroke, true)
		Types.SymbolShape.TRIANGLE:
			var pts: PackedVector2Array = PackedVector2Array(
				[
					center + Vector2(0.0, -r * 0.95),
					center + Vector2(r * 0.88, r * 0.72),
					center + Vector2(-r * 0.88, r * 0.72),
					center + Vector2(0.0, -r * 0.95),
				]
			)
			canvas.draw_polyline(pts, ink, stroke, true)
		Types.SymbolShape.SQUARE:
			var half: float = r * 0.76
			var rect: Rect2 = Rect2(center - Vector2(half, half), Vector2(half * 2.0, half * 2.0))
			canvas.draw_rect(rect, ink, false, stroke)
		Types.SymbolShape.DIAMOND:
			var pts: PackedVector2Array = PackedVector2Array(
				[
					center + Vector2(0.0, -r),
					center + Vector2(r * 0.85, 0.0),
					center + Vector2(0.0, r),
					center + Vector2(-r * 0.85, 0.0),
					center + Vector2(0.0, -r),
				]
			)
			canvas.draw_polyline(pts, ink, stroke, true)
		Types.SymbolShape.STAR:
			_draw_star(canvas, center, r, ink)
		Types.SymbolShape.DOT:
			canvas.draw_circle(center, r * 0.56, ink)
		Types.SymbolShape.PLUS:
			canvas.draw_line(
				center + Vector2(-r * 0.85, 0.0), center + Vector2(r * 0.85, 0.0), ink, stroke
			)
			canvas.draw_line(
				center + Vector2(0.0, -r * 0.85), center + Vector2(0.0, r * 0.85), ink, stroke
			)
		Types.SymbolShape.HEX:
			var pts: PackedVector2Array = PackedVector2Array()
			for i in range(7):
				var angle: float = deg_to_rad(float(i * 60 - 30))
				pts.append(center + Vector2(cos(angle), sin(angle)) * r * 0.90)
			canvas.draw_polyline(pts, ink, stroke, true)


static func _draw_star(canvas: CanvasItem, center: Vector2, r: float, ink: Color) -> void:
	var pts: PackedVector2Array = PackedVector2Array()
	for i in range(10):
		var angle: float = -PI * 0.5 + float(i) * PI / 5.0
		var rad: float = r * (1.0 if i % 2 == 0 else 0.44)
		pts.append(center + Vector2(cos(angle), sin(angle)) * rad)
	canvas.draw_colored_polygon(pts, ink)

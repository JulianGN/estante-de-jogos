class_name BoardGridDrawer
extends RefCounted
## Utilitário compartilhado para desenhar grades procedurais nítidas (anti-subpixel sob downscale).

const MIN_LINE_WIDTH: float = 3.0
const DEFAULT_THIN_WIDTH: float = 3.0
const DEFAULT_MAJOR_WIDTH: float = 5.0
const DEFAULT_OUTER_WIDTH: float = 6.0
const DEFAULT_THIN_COLOR: Color = Color(0.62, 0.52, 0.40, 0.85)
const DEFAULT_MAJOR_COLOR: Color = Color(0.24, 0.14, 0.08, 1.0)


static func clamp_line_width(width: float) -> float:
	return maxf(MIN_LINE_WIDTH, width)


static func compute_grid_bars(
	grid_rect: Rect2,
	cols: int,
	rows: int,
	major_step: int = 0,
	style: Dictionary = {},
) -> Array[Dictionary]:
	var bars: Array[Dictionary] = []
	if cols <= 0 or rows <= 0 or not grid_rect.has_area():
		return bars

	var thin_w: float = clamp_line_width(float(style.get("thin_width", DEFAULT_THIN_WIDTH)))
	var major_w: float = maxf(thin_w, float(style.get("major_width", DEFAULT_MAJOR_WIDTH)))
	var outer_w: float = maxf(major_w, float(style.get("outer_width", DEFAULT_OUTER_WIDTH)))

	var thin_color: Color = style.get("thin_color", DEFAULT_THIN_COLOR) as Color
	var major_color: Color = style.get("major_color", DEFAULT_MAJOR_COLOR) as Color
	var outer_color: Color = style.get("outer_color", major_color) as Color

	var step_col: int = int(style.get("major_step_col", major_step))
	var step_row: int = int(style.get("major_step_row", major_step))
	var cell_w: float = grid_rect.size.x / float(cols)
	var cell_h: float = grid_rect.size.y / float(rows)

	_append_layer_bars(
		bars, grid_rect, cols, rows, cell_w, cell_h, step_col, step_row, thin_w, thin_color, "thin"
	)
	_append_layer_bars(
		bars,
		grid_rect,
		cols,
		rows,
		cell_w,
		cell_h,
		step_col,
		step_row,
		major_w,
		major_color,
		"major",
	)
	_append_outer_bars(bars, grid_rect, outer_w, outer_color)
	return bars


static func draw_grid(
	canvas: CanvasItem,
	grid_rect: Rect2,
	cols: int,
	rows: int,
	major_step: int = 0,
	style: Dictionary = {},
) -> void:
	if canvas == null:
		return
	var bars: Array[Dictionary] = compute_grid_bars(grid_rect, cols, rows, major_step, style)
	for bar: Dictionary in bars:
		canvas.draw_rect(bar["rect"] as Rect2, bar["color"] as Color)


static func _append_layer_bars(
	bars: Array[Dictionary],
	grid_rect: Rect2,
	cols: int,
	rows: int,
	cell_w: float,
	cell_h: float,
	step_col: int,
	step_row: int,
	width: float,
	color: Color,
	kind: String,
) -> void:
	var half: float = width * 0.5
	var want_major: bool = kind == "major"
	for c: int in range(1, cols):
		var is_major: bool = step_col > 0 and (c % step_col == 0)
		if is_major != want_major:
			continue
		var x: float = roundf(grid_rect.position.x + float(c) * cell_w)
		(
			bars
			. append(
				{
					"rect": Rect2(x - half, grid_rect.position.y, width, grid_rect.size.y),
					"color": color,
					"width": width,
					"kind": kind,
				}
			)
		)

	for r: int in range(1, rows):
		var is_major: bool = step_row > 0 and (r % step_row == 0)
		if is_major != want_major:
			continue
		var y: float = roundf(grid_rect.position.y + float(r) * cell_h)
		(
			bars
			. append(
				{
					"rect": Rect2(grid_rect.position.x, y - half, grid_rect.size.x, width),
					"color": color,
					"width": width,
					"kind": kind,
				}
			)
		)


static func _append_outer_bars(
	bars: Array[Dictionary],
	grid_rect: Rect2,
	width: float,
	color: Color,
) -> void:
	var half: float = width * 0.5
	var left: float = roundf(grid_rect.position.x)
	var right: float = roundf(grid_rect.position.x + grid_rect.size.x)
	var top: float = roundf(grid_rect.position.y)
	var bottom: float = roundf(grid_rect.position.y + grid_rect.size.y)

	for x: float in [left, right]:
		(
			bars
			. append(
				{
					"rect": Rect2(x - half, top - half, width, (bottom - top) + width),
					"color": color,
					"width": width,
					"kind": "outer",
				}
			)
		)

	for y: float in [top, bottom]:
		(
			bars
			. append(
				{
					"rect": Rect2(left - half, y - half, (right - left) + width, width),
					"color": color,
					"width": width,
					"kind": "outer",
				}
			)
		)

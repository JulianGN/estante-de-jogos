extends Control
## Miniatura pixel-art procedural para exibir fases concluídas ou pendentes na galeria.

const PuzzleScript = preload("res://games/picross/logic/PicrossPuzzle.gd")

const COLOR_BG: Color = Color(1.0, 0.985, 0.955, 1.0)
const COLOR_BG_LOCKED: Color = Color(0.91, 0.84, 0.74, 1.0)
const COLOR_BORDER: Color = Color(0.61, 0.45, 0.29, 1.0)
const COLOR_PIXEL: Color = Color(0.20, 0.13, 0.08, 1.0)
const COLOR_QUESTION: Color = Color(0.72, 0.31, 0.05, 1.0)

var _puzzle: PuzzleScript
var _revealed: bool = false


func _init() -> void:
	custom_minimum_size = Vector2(88, 88)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func configure(target_puzzle: PuzzleScript, is_revealed: bool) -> void:
	_puzzle = target_puzzle
	_revealed = is_revealed
	queue_redraw()


func _draw() -> void:
	var rect: Rect2 = Rect2(Vector2.ZERO, size if size.x > 10.0 else custom_minimum_size)
	draw_rect(rect, COLOR_BG if _revealed else COLOR_BG_LOCKED)
	draw_rect(rect, COLOR_BORDER, false, 2.0)

	if _puzzle == null:
		return

	if not _revealed:
		var font: Font = get_theme_default_font()
		if font != null:
			var font_size: int = maxi(18, int(round(rect.size.y * 0.5)))
			var ascent: float = font.get_ascent(font_size)
			var descent: float = font.get_descent(font_size)
			var baseline_y: float = (rect.size.y + ascent - descent) * 0.5
			draw_string(
				font,
				Vector2(0.0, baseline_y),
				"?",
				HORIZONTAL_ALIGNMENT_CENTER,
				rect.size.x,
				font_size,
				COLOR_QUESTION,
			)
		return

	var pad: float = 8.0
	var avail_w: float = maxf(16.0, rect.size.x - pad * 2.0)
	var avail_h: float = maxf(16.0, rect.size.y - pad * 2.0)
	var cell: float = minf(avail_w / float(_puzzle.width), avail_h / float(_puzzle.height))
	var start_x: float = (rect.size.x - cell * float(_puzzle.width)) * 0.5
	var start_y: float = (rect.size.y - cell * float(_puzzle.height)) * 0.5
	for r: int in range(_puzzle.height):
		for c: int in range(_puzzle.width):
			if _puzzle.get_cell(r, c) == 1:
				draw_rect(
					Rect2(
						Vector2(start_x + float(c) * cell, start_y + float(r) * cell),
						Vector2(cell, cell),
					),
					COLOR_PIXEL,
				)

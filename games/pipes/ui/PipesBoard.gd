extends Control
## Tabuleiro procedural do Aqueduto em nogueira, cobre/latão e água azul (pack-ready).
## Toque em qualquer peça móvel para girá-la 90 graus no sentido horário.

signal cell_tapped(cell_idx: int)

const Types = preload("res://games/pipes/logic/PipesTypes.gd")

const FRAME_BG: Color = Color(0.24, 0.14, 0.08, 1.0)
const FRAME_HI: Color = Color(0.35, 0.21, 0.12, 1.0)
const FRAME_SHADOW: Color = Color(0.11, 0.06, 0.03, 0.52)
const BRASS: Color = Color(0.86, 0.64, 0.29, 1.0)
const BRASS_BRIGHT: Color = Color(0.98, 0.82, 0.40, 1.0)

const BOARD_BG: Color = Color(0.15, 0.095, 0.06, 1.0)
const TILE_BG: Color = Color(0.21, 0.135, 0.085, 1.0)
const TILE_BG_FIXED: Color = Color(0.26, 0.165, 0.095, 1.0)
const TILE_BORDER: Color = Color(0.33, 0.22, 0.13, 0.72)

const PIPE_OUTLINE: Color = Color(0.24, 0.11, 0.05, 1.0)
const PIPE_COPPER_DRY: Color = Color(0.66, 0.42, 0.25, 1.0)
const PIPE_COPPER_HI: Color = Color(0.84, 0.60, 0.39, 1.0)
const PIPE_WET_OUTER: Color = Color(0.18, 0.48, 0.72, 1.0)
const PIPE_WATER: Color = Color(0.30, 0.74, 0.96, 1.0)
const PIPE_WATER_HI: Color = Color(0.68, 0.92, 1.0, 0.85)

const SOURCE_GOLD: Color = Color(0.95, 0.74, 0.24, 1.0)
const TERMINAL_DRY: Color = Color(0.76, 0.62, 0.46, 1.0)
const TERMINAL_WET: Color = Color(0.32, 0.84, 0.98, 1.0)
const LEAK_COLOR: Color = Color(0.95, 0.36, 0.24, 0.88)
const HINT_COLOR: Color = Color(0.35, 0.92, 0.62, 0.96)
const HINT_FILL: Color = Color(0.35, 0.92, 0.62, 0.18)

var animations_enabled: bool = true

var _state: RefCounted
var _flow_water: PackedByteArray = PackedByteArray()
var _hint_cell_idx: int = -1
var _anim_angles: Dictionary = {}
var _active_tweens: Dictionary = {}

var _frame_rect: Rect2 = Rect2()
var _grid_rect: Rect2 = Rect2()
var _cell_size: float = 100.0
var _frame_pad: float = 24.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_update_layout()


func _exit_tree() -> void:
	_stop_all_tweens()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_update_layout()
		queue_redraw()


func set_state(new_state: RefCounted) -> void:
	_state = new_state
	_refresh_flow()
	_update_layout()
	queue_redraw()


func refresh_flow() -> void:
	_refresh_flow()
	queue_redraw()


func animate_cell_rotation(cell_idx: int) -> void:
	if not animations_enabled or cell_idx < 0:
		return
	if _active_tweens.has(cell_idx):
		var old_tw: Tween = _active_tweens[cell_idx] as Tween
		if old_tw != null and old_tw.is_valid():
			old_tw.kill()
		_active_tweens.erase(cell_idx)
	_anim_angles[cell_idx] = -PI * 0.5
	var tw: Tween = create_tween()
	tw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_method(
		func(val: float) -> void:
			_anim_angles[cell_idx] = val
			queue_redraw(),
		-PI * 0.5,
		0.0,
		0.14,
	)
	tw.finished.connect(
		func() -> void:
			_anim_angles.erase(cell_idx)
			_active_tweens.erase(cell_idx)
			queue_redraw()
	)
	_active_tweens[cell_idx] = tw


func set_hint_cell(cell_idx: int) -> void:
	_hint_cell_idx = cell_idx
	queue_redraw()


func clear_hint() -> void:
	if _hint_cell_idx != -1:
		_hint_cell_idx = -1
		queue_redraw()


func pos_to_cell_idx(local_pos: Vector2) -> int:
	if _state == null or not _grid_rect.has_point(local_pos):
		return -1
	var c: int = int(floor((local_pos.x - _grid_rect.position.x) / _cell_size))
	var r: int = int(floor((local_pos.y - _grid_rect.position.y) / _cell_size))
	return int(_state.idx_of(c, r))


func cell_to_local_center(cell_idx: int) -> Vector2:
	if _state == null or cell_idx < 0:
		return Vector2(-1.0, -1.0)
	if _grid_rect.size.x <= 1.0:
		_update_layout()
	var c: int = int(_state.col_of(cell_idx))
	var r: int = int(_state.row_of(cell_idx))
	return Vector2(
		_grid_rect.position.x + (float(c) + 0.5) * _cell_size,
		_grid_rect.position.y + (float(r) + 0.5) * _cell_size,
	)


func _gui_input(event: InputEvent) -> void:
	if _state == null:
		return
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			var idx: int = pos_to_cell_idx(mb.position)
			if idx != -1:
				cell_tapped.emit(idx)
				accept_event()


func _refresh_flow() -> void:
	if _state == null:
		_flow_water = PackedByteArray()
		return
	var flow: Dictionary = _state.compute_flow()
	_flow_water = flow["water"] as PackedByteArray


func _update_layout() -> void:
	if _state == null:
		return
	var avail: Vector2 = size
	if avail.x < 40.0 or avail.y < 40.0:
		return
	var cols: int = maxi(2, int(_state.cols))
	var rows: int = maxi(2, int(_state.rows))
	var pad_outer: float = 16.0
	var max_w: float = maxf(120.0, avail.x - pad_outer * 2.0)
	var max_h: float = maxf(120.0, avail.y - pad_outer * 2.0)
	var cell_by_w: float = max_w / (float(cols) + 0.45)
	var cell_by_h: float = max_h / (float(rows) + 0.45)
	_cell_size = maxf(36.0, minf(cell_by_w, cell_by_h))
	_frame_pad = maxf(16.0, _cell_size * 0.20)

	var grid_w: float = _cell_size * float(cols)
	var grid_h: float = _cell_size * float(rows)
	var frame_w: float = grid_w + _frame_pad * 2.0
	var frame_h: float = grid_h + _frame_pad * 2.0

	var fx: float = (avail.x - frame_w) * 0.5
	var fy: float = (avail.y - frame_h) * 0.5
	_frame_rect = Rect2(fx, fy, frame_w, frame_h)
	_grid_rect = Rect2(fx + _frame_pad, fy + _frame_pad, grid_w, grid_h)


func _draw() -> void:
	if _state == null:
		return
	if _grid_rect.size.x <= 1.0:
		_update_layout()

	_draw_round_box(
		Rect2(_frame_rect.position + Vector2(0.0, 10.0), _frame_rect.size),
		FRAME_SHADOW,
		Color.TRANSPARENT,
		0,
		30,
	)
	_draw_round_box(_frame_rect, FRAME_BG, BRASS, 4, 28)
	_draw_round_box(
		_frame_rect.grow(-8.0),
		FRAME_HI,
		Color(0.18, 0.10, 0.05, 0.9),
		2,
		22,
	)
	_draw_round_box(_grid_rect.grow(4.0), BOARD_BG, Color(0.45, 0.29, 0.15, 0.8), 2, 12)

	var cols: int = int(_state.cols)
	var rows: int = int(_state.rows)
	for r in range(rows):
		for c in range(cols):
			var idx: int = int(_state.idx_of(c, r))
			var tile_rect: Rect2 = Rect2(
				_grid_rect.position.x + float(c) * _cell_size,
				_grid_rect.position.y + float(r) * _cell_size,
				_cell_size,
				_cell_size,
			)
			_draw_tile(idx, tile_rect)


func _draw_tile(idx: int, rect: Rect2) -> void:
	var fixed: bool = bool(_state.is_fixed(idx))
	var inset: Rect2 = rect.grow(-3.0)
	_draw_round_box(inset, TILE_BG_FIXED if fixed else TILE_BG, TILE_BORDER, 2, 10)

	if idx == _hint_cell_idx:
		_draw_round_box(inset, HINT_FILL, HINT_COLOR, 4, 12)

	var mask: int = int(_state.get_active_mask(idx))
	if mask == 0:
		return

	var is_wet: bool = idx < _flow_water.size() and _flow_water[idx] != 0
	var is_source: bool = idx == int(_state.source_idx)
	var is_term: bool = bool(_state.is_terminal(idx))

	var center: Vector2 = rect.get_center()
	var angle: float = float(_anim_angles.get(idx, 0.0))
	draw_set_transform(center, angle, Vector2.ONE)

	var half: float = _cell_size * 0.5
	var arm_w: float = maxf(10.0, _cell_size * 0.30)
	var inner_w: float = arm_w * 0.62
	var flange_w: float = arm_w * 1.24
	var flange_t: float = maxf(4.0, _cell_size * 0.07)

	var body_col: Color = PIPE_WET_OUTER if is_wet else PIPE_COPPER_DRY
	var hi_col: Color = PIPE_WATER if is_wet else PIPE_COPPER_HI
	var core_col: Color = PIPE_WATER_HI if is_wet else Color.TRANSPARENT

	# Braços metálicos do cano
	for dir_bit: int in Types.ALL_DIRS:
		if (mask & dir_bit) == 0:
			continue
		var d: Vector2 = Vector2(Types.dir_delta(dir_bit))
		var edge_pt: Vector2 = d * (half - 2.0)
		draw_line(Vector2.ZERO, edge_pt, PIPE_OUTLINE, arm_w + 6.0)
		draw_line(Vector2.ZERO, edge_pt, body_col, arm_w)
		draw_line(Vector2.ZERO, edge_pt, hi_col, inner_w)
		if is_wet:
			draw_line(Vector2.ZERO, edge_pt, core_col, maxf(2.0, inner_w * 0.32))

		# Flange na ponta de conexão
		var flange_pos: Vector2 = d * (half - flange_t * 0.85)
		var perp: Vector2 = Vector2(-d.y, d.x) * (flange_w * 0.5)
		draw_line(flange_pos - perp, flange_pos + perp, PIPE_OUTLINE, flange_t + 4.0)
		draw_line(
			flange_pos - perp,
			flange_pos + perp,
			BRASS_BRIGHT if is_wet else BRASS,
			flange_t,
		)

		# Marca sutil de vazamento quando há água em uma ponta aberta
		if is_wet and angle == 0.0:
			var cc: int = int(_state.col_of(idx)) + int(d.x)
			var cr: int = int(_state.row_of(idx)) + int(d.y)
			var nb: int = int(_state.idx_of(cc, cr))
			var connected: bool = false
			if nb != -1 and int(_state.get_active_mask(nb)) != 0:
				var nb_mask: int = int(_state.get_active_mask(nb))
				connected = (nb_mask & Types.opposite_dir(dir_bit)) != 0
			if not connected:
				draw_circle(d * (half - 6.0), maxf(5.0, _cell_size * 0.07), LEAK_COLOR)

	# Junção central
	var hub_r: float = arm_w * 0.54
	draw_circle(Vector2.ZERO, hub_r + 3.0, PIPE_OUTLINE)
	draw_circle(Vector2.ZERO, hub_r, body_col)
	draw_circle(Vector2.ZERO, inner_w * 0.56, hi_col)
	if is_wet:
		draw_circle(Vector2.ZERO, maxf(2.5, inner_w * 0.24), core_col)

	# Símbolos especiais da fonte e dos terminais
	if is_source:
		var sr: float = maxf(14.0, _cell_size * 0.24)
		draw_circle(Vector2.ZERO, sr + 3.0, PIPE_OUTLINE)
		draw_circle(Vector2.ZERO, sr, SOURCE_GOLD)
		draw_circle(Vector2.ZERO, sr * 0.58, PIPE_WATER)
		draw_circle(Vector2(-sr * 0.16, -sr * 0.16), sr * 0.20, PIPE_WATER_HI)
	elif is_term:
		var tr: float = maxf(11.0, _cell_size * 0.19)
		draw_circle(Vector2.ZERO, tr + 3.0, PIPE_OUTLINE)
		draw_circle(Vector2.ZERO, tr, TERMINAL_WET if is_wet else TERMINAL_DRY)
		draw_circle(Vector2.ZERO, tr * 0.45, Color(1.0, 1.0, 1.0, 0.72 if is_wet else 0.35))

	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_round_box(
	rect: Rect2,
	fill_color: Color,
	border_color: Color,
	border_width: int,
	radius: int,
) -> void:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = fill_color
	box.draw_center = fill_color.a > 0.001
	box.border_color = border_color
	box.set_border_width_all(border_width)
	box.set_corner_radius_all(radius)
	box.anti_aliasing = true
	draw_style_box(box, rect)


func _stop_all_tweens() -> void:
	for key: Variant in _active_tweens.keys():
		var tw: Tween = _active_tweens[key] as Tween
		if tw != null and tw.is_valid():
			tw.kill()
	_active_tweens.clear()
	_anim_angles.clear()

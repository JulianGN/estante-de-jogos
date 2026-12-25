extends Control
## Tabuleiro procedural do Klotski em madeira nogueira, latão e marfim (pack-ready).
## Suporta arraste contínuo travado por eixo e interação Tap-to-Move.

signal move_requested(move: RefCounted)
signal piece_selected(piece_id: int)
signal victory_animation_finished

const Types = preload("res://games/klotski/logic/KlotskiTypes.gd")
const Move = preload("res://games/klotski/logic/KlotskiMove.gd")

const FRAME_BG: Color = Color(0.24, 0.14, 0.08, 1.0)
const FRAME_HI: Color = Color(0.35, 0.21, 0.12, 1.0)
const FRAME_SHADOW: Color = Color(0.11, 0.06, 0.03, 0.55)
const BRASS: Color = Color(0.85, 0.62, 0.29, 1.0)
const BRASS_BRIGHT: Color = Color(0.98, 0.80, 0.38, 1.0)
const CAVITY_BG: Color = Color(0.13, 0.075, 0.04, 1.0)
const CAVITY_LINE: Color = Color(0.23, 0.14, 0.08, 0.65)
const EXIT_GLOW: Color = Color(0.96, 0.74, 0.28, 0.24)

const GOAL_BASE: Color = Color(0.68, 0.19, 0.13, 1.0)
const GOAL_TOP: Color = Color(0.82, 0.29, 0.20, 1.0)
const GOAL_EDGE: Color = Color(0.42, 0.10, 0.07, 1.0)

const VERT_BASE: Color = Color(0.56, 0.35, 0.18, 1.0)
const VERT_TOP: Color = Color(0.71, 0.47, 0.26, 1.0)
const VERT_EDGE: Color = Color(0.34, 0.20, 0.10, 1.0)

const HORIZ_BASE: Color = Color(0.68, 0.46, 0.24, 1.0)
const HORIZ_TOP: Color = Color(0.82, 0.59, 0.34, 1.0)
const HORIZ_EDGE: Color = Color(0.42, 0.26, 0.12, 1.0)

const SINGLE_BASE: Color = Color(0.82, 0.71, 0.53, 1.0)
const SINGLE_TOP: Color = Color(0.94, 0.87, 0.73, 1.0)
const SINGLE_EDGE: Color = Color(0.53, 0.40, 0.25, 1.0)

const SELECT_GLOW: Color = Color(0.98, 0.82, 0.34, 0.95)
const TARGET_FILL: Color = Color(0.98, 0.80, 0.34, 0.28)
const TARGET_BORDER: Color = Color(0.98, 0.80, 0.34, 0.82)
const HINT_COLOR: Color = Color(0.35, 0.92, 0.62, 0.96)
const HINT_FILL: Color = Color(0.35, 0.92, 0.62, 0.22)

const DRAG_DEADZONE: float = 12.0
const SNAP_THRESHOLD: float = 0.32
const SETTLE_EPSILON: float = 0.005

var animations_enabled: bool = true

var _state: RefCounted
var _selected_piece_id: int = -1
var _legal_moves_for_selected: Array[RefCounted] = []
var _hint_move: RefCounted

# Geometria calculada em _update_layout()
var _frame_rect: Rect2 = Rect2()
var _grid_rect: Rect2 = Rect2()
var _cell_size: float = 100.0
var _frame_pad: float = 28.0
var _exit_lip: float = 26.0

# Estado de arraste
var _dragging_piece_id: int = -1
var _drag_start_pos: Vector2 = Vector2.ZERO
var _drag_piece_origin: Vector2 = Vector2.ZERO
var _drag_axis: Vector2i = Vector2i.ZERO
var _drag_min_steps: int = 0
var _drag_max_steps: int = 0
var _drag_offset_cells: Vector2 = Vector2.ZERO
var _drag_moved: bool = false
var _pending_drag_release_piece_id: int = -1
var _pending_drag_release_offset: Vector2 = Vector2.ZERO

# Estado de animação
var _anim_piece_id: int = -1
var _anim_offset_cells: Vector2 = Vector2.ZERO
var _victory_exit_offset: float = 0.0
var _move_tween: Tween
var _victory_tween: Tween


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_update_layout()


func _exit_tree() -> void:
	_stop_tweens()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_update_layout()
		queue_redraw()


func set_state(new_state: RefCounted, clear_sel: bool = true) -> void:
	_state = new_state
	_victory_exit_offset = 0.0
	if clear_sel:
		_selected_piece_id = -1
		_legal_moves_for_selected.clear()
	_dragging_piece_id = -1
	_drag_moved = false
	_drag_offset_cells = Vector2.ZERO
	_stop_move_tween()
	_anim_piece_id = -1
	_anim_offset_cells = Vector2.ZERO
	_update_layout()
	queue_redraw()


func set_hint_move(move: RefCounted) -> void:
	_hint_move = move
	queue_redraw()


func clear_hint() -> void:
	if _hint_move != null:
		_hint_move = null
		queue_redraw()


func clear_selection() -> void:
	_selected_piece_id = -1
	_legal_moves_for_selected.clear()
	queue_redraw()


func get_selected_piece_id() -> int:
	return _selected_piece_id


func animate_move(move: RefCounted) -> void:
	if not animations_enabled or move == null:
		return
	var pid: int = int(move.piece_id)
	var delta_vec: Vector2 = Vector2(float(move.d_col), float(move.d_row))
	var start_offset: Vector2 = -delta_vec
	if pid == _pending_drag_release_piece_id:
		start_offset = _pending_drag_release_offset - delta_vec
		_pending_drag_release_piece_id = -1
		_pending_drag_release_offset = Vector2.ZERO
	_start_slide_tween(pid, start_offset)


func play_victory_animation() -> void:
	if not animations_enabled:
		victory_animation_finished.emit()
		return
	_stop_victory_tween()
	_victory_exit_offset = 0.0
	_victory_tween = create_tween()
	_victory_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	_victory_tween.tween_method(_set_victory_offset, 0.0, 0.34, 0.36)
	_victory_tween.finished.connect(func() -> void: victory_animation_finished.emit())


func get_piece_rect(col: float, row: float, width: int, height: int) -> Rect2:
	var pad: float = maxf(4.0, _cell_size * 0.045)
	return Rect2(
		_grid_rect.position.x + col * _cell_size + pad,
		_grid_rect.position.y + row * _cell_size + pad,
		float(width) * _cell_size - pad * 2.0,
		float(height) * _cell_size - pad * 2.0,
	)


func pos_to_cell(local_pos: Vector2) -> Vector2i:
	if not _grid_rect.has_point(local_pos):
		return Vector2i(-1, -1)
	var col: int = int(floor((local_pos.x - _grid_rect.position.x) / _cell_size))
	var row: int = int(floor((local_pos.y - _grid_rect.position.y) / _cell_size))
	if col < 0 or col >= Types.BOARD_COLS or row < 0 or row >= Types.BOARD_ROWS:
		return Vector2i(-1, -1)
	return Vector2i(col, row)


func cell_center(col: int, row: int) -> Vector2:
	return Vector2(
		_grid_rect.position.x + (float(col) + 0.5) * _cell_size,
		_grid_rect.position.y + (float(row) + 0.5) * _cell_size,
	)


func _gui_input(event: InputEvent) -> void:
	if _state == null or _state.is_won():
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
	elif event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		if _dragging_piece_id != -1:
			_handle_pointer_move(mm.position)
			accept_event()


func _handle_pointer_down(local_pos: Vector2) -> void:
	var cell: Vector2i = pos_to_cell(local_pos)
	if cell.x == -1:
		clear_selection()
		return

	var tapped_id: int = int(_state.get_piece_id_at(cell.x, cell.y))

	# Se já há peça selecionada e o toque foi em destino válido dela, move direto.
	if _selected_piece_id != -1 and tapped_id != _selected_piece_id:
		var tap_move: RefCounted = _find_move_to_cell(_selected_piece_id, cell)
		if tap_move != null:
			_selected_piece_id = -1
			_legal_moves_for_selected.clear()
			move_requested.emit(tap_move)
			queue_redraw()
			return

	if tapped_id == -1:
		clear_selection()
		return

	var piece: RefCounted = _state.get_piece(tapped_id)
	if piece == null:
		return

	if _anim_piece_id == tapped_id:
		_stop_move_tween()
		_anim_piece_id = -1
		_anim_offset_cells = Vector2.ZERO

	_dragging_piece_id = tapped_id
	_drag_start_pos = local_pos
	_drag_piece_origin = Vector2(float(piece.col), float(piece.row))
	_drag_axis = Vector2i.ZERO
	_drag_min_steps = 0
	_drag_max_steps = 0
	_drag_offset_cells = Vector2.ZERO
	_drag_moved = false


func _handle_pointer_move(local_pos: Vector2) -> void:
	if _dragging_piece_id == -1 or _state == null:
		return
	var delta_px: Vector2 = local_pos - _drag_start_pos
	if not _drag_moved and delta_px.length() < DRAG_DEADZONE:
		return

	if _drag_axis == Vector2i.ZERO:
		if absf(delta_px.x) >= absf(delta_px.y):
			_drag_axis = Vector2i(1, 0)
			_drag_min_steps = -int(
				_state.get_max_slide_distance(_dragging_piece_id, Vector2i(-1, 0))
			)
			_drag_max_steps = int(_state.get_max_slide_distance(_dragging_piece_id, Vector2i(1, 0)))
		else:
			_drag_axis = Vector2i(0, 1)
			_drag_min_steps = -int(
				_state.get_max_slide_distance(_dragging_piece_id, Vector2i(0, -1))
			)
			_drag_max_steps = int(_state.get_max_slide_distance(_dragging_piece_id, Vector2i(0, 1)))
		if _drag_min_steps == 0 and _drag_max_steps == 0:
			# Tenta o eixo perpendicular caso o usuário tenha começado levemente torto.
			var alt_axis: Vector2i = Vector2i(0, 1) if _drag_axis.x != 0 else Vector2i(1, 0)
			var alt_neg: int = int(_state.get_max_slide_distance(_dragging_piece_id, -alt_axis))
			var alt_pos: int = int(_state.get_max_slide_distance(_dragging_piece_id, alt_axis))
			if alt_neg > 0 or alt_pos > 0:
				_drag_axis = alt_axis
				_drag_min_steps = -alt_neg
				_drag_max_steps = alt_pos

	_drag_moved = true
	if _drag_axis.x != 0:
		var raw_x: float = delta_px.x / _cell_size
		_drag_offset_cells = Vector2(
			clampf(raw_x, float(_drag_min_steps), float(_drag_max_steps)),
			0.0,
		)
	else:
		var raw_y: float = delta_px.y / _cell_size
		_drag_offset_cells = Vector2(
			0.0,
			clampf(raw_y, float(_drag_min_steps), float(_drag_max_steps)),
		)
	queue_redraw()


func _handle_pointer_up(local_pos: Vector2) -> void:
	var piece_id: int = _dragging_piece_id
	var moved: bool = _drag_moved
	var offset: Vector2 = _drag_offset_cells
	var axis: Vector2i = _drag_axis
	var origin: Vector2 = _drag_piece_origin

	_dragging_piece_id = -1
	_drag_offset_cells = Vector2.ZERO
	_drag_moved = false
	_drag_axis = Vector2i.ZERO

	if piece_id == -1 or _state == null:
		queue_redraw()
		return

	if moved and axis != Vector2i.ZERO:
		var raw_steps: float = offset.x if axis.x != 0 else offset.y
		var snapped: int = 0
		if absf(raw_steps) >= SNAP_THRESHOLD:
			snapped = int(round(raw_steps))
			if snapped == 0:
				snapped = 1 if raw_steps > 0.0 else -1
			snapped = clampi(snapped, _drag_min_steps, _drag_max_steps)
		if snapped != 0:
			var target_col: int = int(origin.x) + axis.x * snapped
			var target_row: int = int(origin.y) + axis.y * snapped
			var mv: RefCounted = Move.create(
				piece_id, int(origin.x), int(origin.y), target_col, target_row
			)
			if _state.is_legal_move(mv):
				_selected_piece_id = -1
				_legal_moves_for_selected.clear()
				_pending_drag_release_piece_id = piece_id
				_pending_drag_release_offset = offset
				move_requested.emit(mv)
				_pending_drag_release_piece_id = -1
				_pending_drag_release_offset = Vector2.ZERO
				queue_redraw()
				return
		_start_slide_tween(piece_id, offset)
		return

	# Foi um toque simples (sem arraste significativo): ativa seleção Tap-to-Move.
	var cell: Vector2i = pos_to_cell(local_pos)
	if cell.x == -1:
		clear_selection()
		return
	if _selected_piece_id == piece_id:
		clear_selection()
		return
	_select_piece(piece_id)


func _select_piece(piece_id: int) -> void:
	_selected_piece_id = piece_id
	_legal_moves_for_selected.clear()
	if _state != null:
		for mv: RefCounted in _state.get_legal_moves_for_piece(piece_id):
			_legal_moves_for_selected.append(mv)
	piece_selected.emit(piece_id)
	queue_redraw()


func _find_move_to_cell(piece_id: int, target_cell: Vector2i) -> RefCounted:
	if _state == null:
		return null
	var piece: RefCounted = _state.get_piece(piece_id)
	if piece == null:
		return null
	var pc: int = int(piece.col)
	var pr: int = int(piece.row)
	var pw: int = int(piece.width)
	var ph: int = int(piece.height)

	var best_move: RefCounted = null
	var best_steps: int = -1
	for mv: RefCounted in _legal_moves_for_selected:
		var tc: int = int(mv.to_col)
		var tr: int = int(mv.to_row)
		var covers: bool = (
			target_cell.x >= tc
			and target_cell.x < tc + pw
			and target_cell.y >= tr
			and target_cell.y < tr + ph
		)
		if covers:
			# Prefere o menor movimento que faz a peça tocar na célula tocada,
			# exceto se for fora da área atual da peça (usa o mais próximo).
			var was_covered: bool = (
				target_cell.x >= pc
				and target_cell.x < pc + pw
				and target_cell.y >= pr
				and target_cell.y < pr + ph
			)
			if was_covered:
				continue
			var st: int = int(mv.steps())
			if best_move == null or st < best_steps:
				best_move = mv
				best_steps = st
	return best_move


func _update_layout() -> void:
	var avail: Vector2 = size
	if avail.x < 40.0 or avail.y < 40.0:
		return
	var pad_outer: float = 16.0
	var max_w: float = maxf(120.0, avail.x - pad_outer * 2.0)
	var max_h: float = maxf(150.0, avail.y - pad_outer * 2.0)
	# Moldura ocupa ~0.5 célula nas bordas e ~0.25 extra abaixo para a fenda de saída.
	var cell_by_w: float = max_w / (float(Types.BOARD_COLS) + 0.56)
	var cell_by_h: float = max_h / (float(Types.BOARD_ROWS) + 0.72)
	_cell_size = maxf(36.0, minf(cell_by_w, cell_by_h))
	_frame_pad = maxf(14.0, _cell_size * 0.24)
	_exit_lip = maxf(12.0, _cell_size * 0.20)

	var grid_w: float = _cell_size * float(Types.BOARD_COLS)
	var grid_h: float = _cell_size * float(Types.BOARD_ROWS)
	var frame_w: float = grid_w + _frame_pad * 2.0
	var frame_h: float = grid_h + _frame_pad * 2.0 + _exit_lip * 0.35

	var frame_x: float = (avail.x - frame_w) * 0.5
	var frame_y: float = (avail.y - frame_h) * 0.5
	_frame_rect = Rect2(frame_x, frame_y, frame_w, frame_h)
	_grid_rect = Rect2(frame_x + _frame_pad, frame_y + _frame_pad, grid_w, grid_h)


func _draw() -> void:
	if _grid_rect.size.x <= 1.0:
		_update_layout()
	_draw_frame()
	_draw_cavity_and_exit()
	_draw_selection_targets()
	_draw_pieces()
	_draw_hint_overlay()


func _draw_frame() -> void:
	var shadow_rect: Rect2 = Rect2(
		_frame_rect.position + Vector2(0.0, 10.0),
		_frame_rect.size,
	)
	_draw_round_box(shadow_rect, FRAME_SHADOW, Color.TRANSPARENT, 0, 32)
	_draw_round_box(_frame_rect, FRAME_BG, BRASS, 4, 28)

	var inner_bevel: Rect2 = _frame_rect.grow(-8.0)
	_draw_round_box(inner_bevel, FRAME_HI, Color(0.18, 0.10, 0.05, 0.9), 2, 22)


func _draw_cavity_and_exit() -> void:
	_draw_round_box(_grid_rect.grow(4.0), CAVITY_BG, Color(0.45, 0.29, 0.15, 0.8), 2, 12)

	# Grade discreta em baixo relevo
	for c in range(1, Types.BOARD_COLS):
		var x: float = _grid_rect.position.x + float(c) * _cell_size
		draw_line(
			Vector2(x, _grid_rect.position.y + 6.0),
			Vector2(x, _grid_rect.end.y - 6.0),
			CAVITY_LINE,
			2.0,
		)
	for r in range(1, Types.BOARD_ROWS):
		var y: float = _grid_rect.position.y + float(r) * _cell_size
		draw_line(
			Vector2(_grid_rect.position.x + 6.0, y),
			Vector2(_grid_rect.end.x - 6.0, y),
			CAVITY_LINE,
			2.0,
		)

	# Abertura da saída inferior central (colunas 1 e 2)
	var exit_x: float = _grid_rect.position.x + float(Types.EXIT_COL) * _cell_size
	var exit_w: float = float(Types.EXIT_WIDTH) * _cell_size
	var exit_y: float = _grid_rect.end.y
	var slot_h: float = _frame_rect.end.y - exit_y + 4.0
	var exit_rect: Rect2 = Rect2(exit_x + 4.0, exit_y - 2.0, exit_w - 8.0, slot_h)
	draw_rect(exit_rect, CAVITY_BG)

	# Destaque sutil na zona de saída dentro do tabuleiro
	var goal_zone: Rect2 = Rect2(
		exit_x + 6.0,
		_grid_rect.position.y + float(Types.EXIT_ROW) * _cell_size + 6.0,
		exit_w - 12.0,
		_cell_size * 2.0 - 12.0,
	)
	_draw_round_box(goal_zone, EXIT_GLOW, Color(0.95, 0.74, 0.28, 0.45), 2, 12)

	# Filetes dourados nas laterais da fenda de saída + chevron para baixo
	draw_line(
		Vector2(exit_x + 2.0, exit_y),
		Vector2(exit_x + 2.0, _frame_rect.end.y),
		BRASS_BRIGHT,
		4.0,
	)
	draw_line(
		Vector2(exit_x + exit_w - 2.0, exit_y),
		Vector2(exit_x + exit_w - 2.0, _frame_rect.end.y),
		BRASS_BRIGHT,
		4.0,
	)
	var mid_x: float = exit_x + exit_w * 0.5
	var chevron_y: float = exit_y + minf(slot_h * 0.48, 16.0)
	var span: float = minf(_cell_size * 0.22, 24.0)
	draw_polyline(
		PackedVector2Array(
			[
				Vector2(mid_x - span, chevron_y - 6.0),
				Vector2(mid_x, chevron_y + 6.0),
				Vector2(mid_x + span, chevron_y - 6.0),
			]
		),
		BRASS_BRIGHT,
		4.0,
		true,
	)


func _draw_selection_targets() -> void:
	if _state == null or _selected_piece_id == -1 or _legal_moves_for_selected.is_empty():
		return
	var piece: RefCounted = _state.get_piece(_selected_piece_id)
	if piece == null:
		return
	for mv: RefCounted in _legal_moves_for_selected:
		var target_rect: Rect2 = get_piece_rect(
			float(mv.to_col),
			float(mv.to_row),
			int(piece.width),
			int(piece.height),
		)
		_draw_round_box(target_rect, TARGET_FILL, TARGET_BORDER, 3, 14)


func _draw_pieces() -> void:
	if _state == null:
		return
	for piece: RefCounted in _state.pieces:
		var pid: int = int(piece.id)
		var col_f: float = float(piece.col)
		var row_f: float = float(piece.row)
		if pid == _dragging_piece_id:
			col_f += _drag_offset_cells.x
			row_f += _drag_offset_cells.y
		elif pid == _anim_piece_id:
			col_f += _anim_offset_cells.x
			row_f += _anim_offset_cells.y
		if piece.kind == Types.PieceKind.GOAL and _victory_exit_offset > 0.0:
			row_f += _victory_exit_offset

		var rect: Rect2 = get_piece_rect(col_f, row_f, int(piece.width), int(piece.height))
		_draw_single_piece(piece, rect, pid == _selected_piece_id, pid == _dragging_piece_id)


func _draw_single_piece(
	piece: RefCounted,
	rect: Rect2,
	is_selected: bool,
	is_dragging: bool,
) -> void:
	var base_col: Color = SINGLE_BASE
	var top_col: Color = SINGLE_TOP
	var edge_col: Color = SINGLE_EDGE
	var border_col: Color = edge_col
	var border_w: int = 3
	match int(piece.kind):
		Types.PieceKind.GOAL:
			base_col = GOAL_BASE
			top_col = GOAL_TOP
			edge_col = GOAL_EDGE
			border_col = BRASS_BRIGHT
			border_w = 4
		Types.PieceKind.VERTICAL:
			base_col = VERT_BASE
			top_col = VERT_TOP
			edge_col = VERT_EDGE
		Types.PieceKind.HORIZONTAL:
			base_col = HORIZ_BASE
			top_col = HORIZ_TOP
			edge_col = HORIZ_EDGE

	if is_selected or is_dragging:
		border_col = SELECT_GLOW
		border_w = 5

	var radius: int = int(clampf(_cell_size * 0.13, 10.0, 20.0))
	var shadow_offset: Vector2 = Vector2(0.0, 6.0 if is_dragging else 4.0)
	_draw_round_box(
		Rect2(rect.position + shadow_offset, rect.size),
		Color(0.05, 0.025, 0.01, 0.48),
		Color.TRANSPARENT,
		0,
		radius,
	)

	# Corpo principal chanfrado
	_draw_round_box(rect, base_col, border_col, border_w, radius)
	var top_face: Rect2 = Rect2(
		rect.position + Vector2(6.0, 5.0),
		Vector2(maxf(8.0, rect.size.x - 12.0), maxf(8.0, rect.size.y - 16.0)),
	)
	_draw_round_box(top_face, top_col, Color.TRANSPARENT, 0, maxi(6, radius - 4))

	# Detalhes gravados discretos para diferenciar visualmente cada bloco
	var center: Vector2 = rect.get_center()
	if piece.kind == Types.PieceKind.GOAL:
		var inner_frame: Rect2 = rect.grow(-maxf(12.0, _cell_size * 0.14))
		_draw_round_box(
			inner_frame,
			Color.TRANSPARENT,
			Color(1.0, 0.90, 0.65, 0.55),
			2,
			maxi(6, radius - 5),
		)
		var arrow_s: float = _cell_size * 0.24
		draw_line(
			Vector2(center.x, center.y - arrow_s * 0.9),
			Vector2(center.x, center.y + arrow_s * 0.8),
			Color(1.0, 0.95, 0.78, 0.92),
			6.0,
		)
		draw_polyline(
			PackedVector2Array(
				[
					Vector2(center.x - arrow_s * 0.75, center.y + arrow_s * 0.1),
					Vector2(center.x, center.y + arrow_s * 0.9),
					Vector2(center.x + arrow_s * 0.75, center.y + arrow_s * 0.1),
				]
			),
			Color(1.0, 0.95, 0.78, 0.92),
			6.0,
			true,
		)
	elif piece.kind == Types.PieceKind.VERTICAL:
		var bar_h: float = rect.size.y * 0.42
		draw_line(
			Vector2(center.x, center.y - bar_h * 0.5),
			Vector2(center.x, center.y + bar_h * 0.5),
			Color(0.24, 0.14, 0.06, 0.26),
			4.0,
		)
	elif piece.kind == Types.PieceKind.HORIZONTAL:
		var bar_w: float = rect.size.x * 0.42
		draw_line(
			Vector2(center.x - bar_w * 0.5, center.y),
			Vector2(center.x + bar_w * 0.5, center.y),
			Color(0.24, 0.14, 0.06, 0.26),
			4.0,
		)
	else:
		draw_circle(center, maxf(5.0, _cell_size * 0.065), Color(0.45, 0.31, 0.17, 0.28))


func _draw_hint_overlay() -> void:
	if _state == null or _hint_move == null:
		return
	var piece: RefCounted = _state.get_piece(int(_hint_move.piece_id))
	if piece == null:
		return
	var from_rect: Rect2 = get_piece_rect(
		float(piece.col),
		float(piece.row),
		int(piece.width),
		int(piece.height),
	)
	var to_rect: Rect2 = get_piece_rect(
		float(_hint_move.to_col),
		float(_hint_move.to_row),
		int(piece.width),
		int(piece.height),
	)
	_draw_round_box(from_rect.grow(2.0), Color.TRANSPARENT, HINT_COLOR, 5, 16)
	_draw_round_box(to_rect, HINT_FILL, HINT_COLOR, 4, 14)

	var p_start: Vector2 = from_rect.get_center()
	var p_end: Vector2 = to_rect.get_center()
	draw_line(p_start, p_end, HINT_COLOR, 6.0)
	var dir_vec: Vector2 = (p_end - p_start).normalized()
	if dir_vec.length() > 0.1:
		var perp: Vector2 = Vector2(-dir_vec.y, dir_vec.x)
		var head_len: float = maxf(16.0, _cell_size * 0.18)
		draw_polyline(
			PackedVector2Array(
				[
					p_end - dir_vec * head_len + perp * (head_len * 0.65),
					p_end,
					p_end - dir_vec * head_len - perp * (head_len * 0.65),
				]
			),
			HINT_COLOR,
			6.0,
			true,
		)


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


func _start_slide_tween(piece_id: int, start_offset: Vector2) -> void:
	_stop_move_tween()
	var dist: float = start_offset.length()
	if not animations_enabled or piece_id < 0 or dist < SETTLE_EPSILON:
		_anim_piece_id = -1
		_anim_offset_cells = Vector2.ZERO
		queue_redraw()
		return
	_anim_piece_id = piece_id
	_anim_offset_cells = start_offset
	var duration: float = clampf(dist * 0.14, 0.055, 0.16)
	_move_tween = create_tween()
	_move_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_move_tween.tween_method(_set_anim_offset, start_offset, Vector2.ZERO, duration)
	_move_tween.finished.connect(
		func() -> void:
			_anim_piece_id = -1
			_anim_offset_cells = Vector2.ZERO
			queue_redraw()
	)
	queue_redraw()


func _set_anim_offset(val: Vector2) -> void:
	_anim_offset_cells = val
	queue_redraw()


func _set_victory_offset(val: float) -> void:
	_victory_exit_offset = val
	queue_redraw()


func _stop_move_tween() -> void:
	if _move_tween != null and _move_tween.is_valid():
		_move_tween.kill()
	_move_tween = null


func _stop_victory_tween() -> void:
	if _victory_tween != null and _victory_tween.is_valid():
		_victory_tween.kill()
	_victory_tween = null


func _stop_tweens() -> void:
	_stop_move_tween()
	_stop_victory_tween()

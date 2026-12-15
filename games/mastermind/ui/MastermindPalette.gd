extends Control
## Seletor procedural de símbolos da Senha Lógica via _draw (sem class_name).

signal symbol_pressed(symbol_id: int)

const SessionScript = preload("res://games/mastermind/logic/MastermindSession.gd")
const PegDrawer = preload("res://games/mastermind/ui/MastermindPegDrawer.gd")

var _session: SessionScript


func _init() -> void:
	custom_minimum_size = Vector2(540, 128)
	mouse_filter = Control.MOUSE_FILTER_STOP


func _gui_input(event: InputEvent) -> void:
	if _session == null or _session.is_game_over():
		return
	if event is InputEventMouseButton:
		var mouse_evt: InputEventMouseButton = event as InputEventMouseButton
		if mouse_evt.button_index == MOUSE_BUTTON_LEFT and mouse_evt.pressed:
			var sym_id: int = get_symbol_at_position(mouse_evt.position)
			if sym_id != -1:
				symbol_pressed.emit(sym_id)
			accept_event()


func set_session(session: SessionScript) -> void:
	_session = session
	custom_minimum_size = Vector2(540, 168 if _rows_count() > 1 else 108)
	queue_redraw()


func get_symbol_center(symbol_id: int) -> Vector2:
	var count: int = _symbol_count()
	if symbol_id < 0 or symbol_id >= count:
		return Vector2.ZERO
	var rows: int = _rows_count()
	var cols: int = _cols_per_row()
	@warning_ignore("integer_division")
	var row: int = symbol_id / cols
	var col: int = symbol_id % cols
	var eff: Vector2 = _effective_size()
	var cell_w: float = eff.x / float(cols)
	var cell_h: float = eff.y / float(rows)
	return Vector2((float(col) + 0.5) * cell_w, (float(row) + 0.5) * cell_h)


func get_symbol_at_position(pos: Vector2) -> int:
	var count: int = _symbol_count()
	var hit_r: float = _peg_radius() * 1.45
	var best_id: int = -1
	var best_dist: float = hit_r
	for sym_id in range(count):
		var dist: float = pos.distance_to(get_symbol_center(sym_id))
		if dist <= best_dist:
			best_dist = dist
			best_id = sym_id
	return best_id


func _draw() -> void:
	var eff: Vector2 = _effective_size()
	var bg: StyleBoxFlat = StyleBoxFlat.new()
	bg.bg_color = Color(0.92, 0.87, 0.78, 1.0)
	bg.border_width_left = 2
	bg.border_width_top = 2
	bg.border_width_right = 2
	bg.border_width_bottom = 3
	bg.border_color = Color(0.68, 0.50, 0.30, 1.0)
	bg.set_corner_radius_all(16)
	draw_style_box(bg, Rect2(Vector2.ZERO, eff))

	var count: int = _symbol_count()
	var radius: float = _peg_radius()
	var no_dups: bool = _session != null and not _session.allow_duplicates
	for sym_id in range(count):
		var center: Vector2 = get_symbol_center(sym_id)
		var dimmed: bool = no_dups and _session.is_symbol_used_in_current(sym_id)
		PegDrawer.draw_peg(self, center, radius, sym_id, dimmed, false)


func _symbol_count() -> int:
	return _session.symbol_count if _session != null else 6


func _rows_count() -> int:
	return 2 if _symbol_count() > 6 else 1


func _cols_per_row() -> int:
	return 4 if _symbol_count() > 6 else _symbol_count()


func _peg_radius() -> float:
	var eff: Vector2 = _effective_size()
	var cell_w: float = eff.x / float(_cols_per_row())
	var cell_h: float = eff.y / float(_rows_count())
	return clampf(minf(cell_w, cell_h) * 0.37, 16.0, 36.0)


func _effective_size() -> Vector2:
	if size.x > 32.0 and size.y > 32.0:
		return size
	return custom_minimum_size

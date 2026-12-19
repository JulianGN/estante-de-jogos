extends Control
## Tabuleiro procedural acessível e limpo do Buraco (pack-ready, sem class_name).

signal stock_tapped
signal discard_pile_tapped
signal meld_tapped(meld_index: int)
signal selection_changed(selected_cards: PackedInt32Array)

const Types = preload("res://games/buraco/logic/BuracoTypes.gd")
const MeldScript = preload("res://games/buraco/logic/BuracoMeld.gd")
const StateScript = preload("res://games/buraco/logic/BuracoState.gd")
const Rules = preload("res://games/buraco/logic/BuracoRules.gd")
const SessionScript = preload("res://games/buraco/logic/BuracoSession.gd")

const COLOR_WALNUT: Color = Color(0.24, 0.14, 0.08, 1.0)
const COLOR_BRASS: Color = Color(0.84, 0.62, 0.28, 0.95)
const COLOR_FELT: Color = Color(0.10, 0.29, 0.18, 1.0)
const COLOR_FELT_LINE: Color = Color(0.84, 0.68, 0.42, 0.28)
const COLOR_BADGE_BG: Color = Color(0.10, 0.06, 0.03, 0.96)
const COLOR_BADGE_TEXT: Color = Color(1.0, 0.97, 0.88, 1.0)
const COLOR_BADGE_DARK_TEXT: Color = Color(0.11, 0.06, 0.02, 1.0)
const COLOR_CLEAN_GOLD: Color = Color(0.96, 0.78, 0.24, 1.0)
const COLOR_DIRTY_COPPER: Color = Color(0.84, 0.48, 0.24, 1.0)
const COLOR_MORTO_FRAME: Color = Color(0.96, 0.94, 0.90, 1.0)
const COLOR_MORTO_CORE: Color = Color(0.13, 0.24, 0.36, 1.0)
const COLOR_MORTO_INNER: Color = Color(0.08, 0.16, 0.26, 1.0)
const COLOR_MORTO_GOLD: Color = Color(0.92, 0.76, 0.36, 0.96)
const COLOR_HIGHLIGHT_SELECT: Color = Color(0.98, 0.78, 0.20, 1.0)
const COLOR_HIGHLIGHT_VALID: Color = Color(0.26, 0.88, 0.54, 1.0)
const COLOR_HIGHLIGHT_HINT: Color = Color(0.32, 0.76, 0.98, 1.0)
const COLOR_HIGHLIGHT_JUSTIFY: Color = Color(0.98, 0.34, 0.26, 1.0)

var animations_enabled: bool = true

var _session: SessionScript
var _selected_cards: Array[int] = []
var _hint_cards: Array[int] = []
var _stock_rect: Rect2 = Rect2()
var _discard_rect: Rect2 = Rect2()
var _player_meld_rects: Dictionary = {}
var _hand_card_rects: Array[Dictionary] = []
var _pulse_alpha: float = 0.0
var _pulse_time: float = 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_process(true)


func _process(delta: float) -> void:
	if _session == null or _session.is_game_over():
		return
	if _session.is_player_turn() and _session.state.phase == Types.Phase.DRAW:
		_pulse_time += delta * 3.4
		_pulse_alpha = 0.45 + 0.50 * sin(_pulse_time)
		queue_redraw()
	elif _pulse_alpha != 0.0:
		_pulse_alpha = 0.0
		queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if _session == null or not _session.is_player_turn():
		return
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			_handle_tap(mb.position)
			accept_event()


func set_session(session: SessionScript) -> void:
	_session = session
	_selected_cards.clear()
	_hint_cards.clear()
	queue_redraw()


func get_selected_cards() -> PackedInt32Array:
	var out: PackedInt32Array = PackedInt32Array()
	for c in _selected_cards:
		out.append(c)
	return out


func clear_selection() -> void:
	_selected_cards.clear()
	selection_changed.emit(get_selected_cards())
	queue_redraw()


func set_hint_cards(cards: PackedInt32Array) -> void:
	_hint_cards.clear()
	for c in cards:
		_hint_cards.append(c)
	queue_redraw()


func clear_hint() -> void:
	if not _hint_cards.is_empty():
		_hint_cards.clear()
		queue_redraw()


func prune_selection() -> void:
	if _session == null:
		_selected_cards.clear()
		return
	var hand: PackedInt32Array = _session.state.get_hand(Types.Seat.PLAYER)
	var kept: Array[int] = []
	for c in _selected_cards:
		if Types.contains_instance(hand, c):
			kept.append(c)
	_selected_cards = kept
	selection_changed.emit(get_selected_cards())
	queue_redraw()


func _handle_tap(pos: Vector2) -> void:
	for i in range(_hand_card_rects.size() - 1, -1, -1):
		var item: Dictionary = _hand_card_rects[i]
		var rect: Rect2 = item["rect"] as Rect2
		if rect.has_point(pos):
			_toggle_hand_card(int(item["card"]))
			return

	if _session.state.phase == Types.Phase.DRAW:
		if _stock_rect.has_point(pos):
			stock_tapped.emit()
			return
		if _discard_rect.has_point(pos):
			discard_pile_tapped.emit()
			return

	for meld_idx_var: Variant in _player_meld_rects.keys():
		var rect_m: Rect2 = _player_meld_rects[meld_idx_var] as Rect2
		if rect_m.has_point(pos):
			meld_tapped.emit(int(meld_idx_var))
			return


func _toggle_hand_card(card_instance: int) -> void:
	var pos: int = _selected_cards.find(card_instance)
	if pos >= 0:
		_selected_cards.remove_at(pos)
	else:
		_selected_cards.append(card_instance)
	clear_hint()
	selection_changed.emit(get_selected_cards())
	queue_redraw()


func _draw() -> void:
	var w: float = size.x
	var h: float = size.y
	if w <= 10.0 or h <= 10.0:
		return

	_draw_table_background(Rect2(Vector2.ZERO, size))
	if _session == null or _session.state == null:
		return

	var font: Font = ThemeDB.fallback_font
	var state: StateScript = _session.state

	var pad: float = clampf(w * 0.018, 12.0, 22.0)
	var inner_w: float = w - pad * 2.0
	var y_cursor: float = pad

	# 1) Mão oculta da IA (compacta com badge circular grande)
	var ai_bar_h: float = clampf(h * 0.085, 86.0, 122.0)
	_draw_ai_header(Rect2(pad, y_cursor, inner_w, ai_bar_h), state, font)
	y_cursor += ai_bar_h + 10.0

	# 2) Jogos baixados da IA (sem texto de seção)
	var ai_melds_h: float = clampf(h * 0.21, 180.0, 320.0)
	_draw_melds_area(
		Rect2(pad, y_cursor, inner_w, ai_melds_h),
		state,
		Types.Seat.AI,
		font,
		false,
	)
	y_cursor += ai_melds_h + 8.0

	# 3) Centro: Monte (verso cobre), Lixo (aberto), Mortos (verso azul) — só badges numéricos
	var center_h: float = clampf(h * 0.19, 178.0, 260.0)
	_draw_center_piles(Rect2(pad, y_cursor, inner_w, center_h), state, font)
	y_cursor += center_h + 8.0

	# 4) Jogos baixados do Jogador (sem texto de seção)
	var my_melds_h: float = clampf(h * 0.22, 190.0, 330.0)
	_draw_melds_area(
		Rect2(pad, y_cursor, inner_w, my_melds_h),
		state,
		Types.Seat.PLAYER,
		font,
		true,
	)
	y_cursor += my_melds_h + 10.0

	# 5) Mão do Jogador (sem rótulo fixo, com cartas maiores)
	var hand_h: float = maxf(188.0, h - y_cursor - pad)
	_draw_player_hand(Rect2(pad, y_cursor, inner_w, hand_h), state, font)


func _draw_table_background(rect: Rect2) -> void:
	var frame: StyleBoxFlat = StyleBoxFlat.new()
	frame.bg_color = COLOR_WALNUT
	frame.border_width_left = 4
	frame.border_width_top = 4
	frame.border_width_right = 4
	frame.border_width_bottom = 4
	frame.border_color = COLOR_BRASS
	frame.set_corner_radius_all(20)
	draw_style_box(frame, rect)

	var felt_rect: Rect2 = rect.grow(-10.0)
	var felt: StyleBoxFlat = StyleBoxFlat.new()
	felt.bg_color = COLOR_FELT
	felt.border_width_left = 2
	felt.border_width_top = 2
	felt.border_width_right = 2
	felt.border_width_bottom = 2
	felt.border_color = COLOR_FELT_LINE
	felt.set_corner_radius_all(14)
	draw_style_box(felt, felt_rect)


func _draw_ai_header(rect: Rect2, state: StateScript, font: Font) -> void:
	var is_ai_turn: bool = state.current_turn == Types.Seat.AI and not _session.is_game_over()
	var bg: StyleBoxFlat = StyleBoxFlat.new()
	bg.bg_color = Color(0.06, 0.19, 0.12, 0.72)
	bg.border_width_left = 4 if is_ai_turn else 2
	bg.border_width_top = bg.border_width_left
	bg.border_width_right = bg.border_width_left
	bg.border_width_bottom = bg.border_width_left
	bg.border_color = COLOR_HIGHLIGHT_SELECT if is_ai_turn else COLOR_FELT_LINE
	bg.set_corner_radius_all(14)
	draw_style_box(bg, rect)

	var ai_hand_count: int = state.get_hand(Types.Seat.AI).size()
	var shown_backs: int = mini(ai_hand_count, 10)
	var card_h: float = rect.size.y - 16.0
	var card_w: float = card_h * 0.72
	var start_x: float = rect.position.x + 14.0
	var step_x: float = minf(card_w * 0.56, 36.0)
	for i in range(shown_backs):
		var c_rect: Rect2 = Rect2(
			start_x + float(i) * step_x,
			rect.position.y + 8.0,
			card_w,
			card_h,
		)
		CardDrawer.draw_card_back(self, c_rect)

	var badge_center: Vector2 = Vector2(rect.end.x - 48.0, rect.get_center().y)
	_draw_count_badge(
		badge_center,
		32.0,
		str(ai_hand_count),
		font,
		COLOR_HIGHLIGHT_SELECT if is_ai_turn else COLOR_BADGE_BG,
		COLOR_BADGE_DARK_TEXT if is_ai_turn else COLOR_BADGE_TEXT,
		COLOR_BRASS,
		30,
	)

	if state.has_took_morto(Types.Seat.AI):
		_draw_count_badge(
			badge_center - Vector2(78.0, 0.0),
			24.0,
			"M",
			font,
			COLOR_MORTO_CORE,
			COLOR_BADGE_TEXT,
			COLOR_MORTO_GOLD,
			22,
		)


func _draw_center_piles(rect: Rect2, state: StateScript, font: Font) -> void:
	draw_line(
		Vector2(rect.position.x + 12.0, rect.position.y),
		Vector2(rect.end.x - 12.0, rect.position.y),
		COLOR_FELT_LINE,
		2.0,
	)
	draw_line(
		Vector2(rect.position.x + 12.0, rect.end.y),
		Vector2(rect.end.x - 12.0, rect.end.y),
		COLOR_FELT_LINE,
		2.0,
	)

	var card_h: float = minf(rect.size.y - 24.0, 198.0)
	var card_w: float = card_h * 0.72
	var pile_y: float = rect.position.y + (rect.size.y - card_h) * 0.5
	var is_draw_turn: bool = _session.is_player_turn() and state.phase == Types.Phase.DRAW

	# Monte à esquerda (verso nogueira/cobre clássico + badge circular)
	var hl_stock: Color = Color(
		COLOR_HIGHLIGHT_SELECT.r,
		COLOR_HIGHLIGHT_SELECT.g,
		COLOR_HIGHLIGHT_SELECT.b,
		_pulse_alpha if is_draw_turn and Rules.can_draw_stock(state) else 0.0,
	)
	_stock_rect = Rect2(rect.position.x + 32.0, pile_y, card_w, card_h)
	if state.stock.is_empty():
		CardDrawer.draw_empty_slot(self, _stock_rect, font, "")
	else:
		CardDrawer.draw_card_back(self, _stock_rect, hl_stock)
	_draw_count_badge(
		Vector2(_stock_rect.end.x - 8.0, _stock_rect.position.y + 8.0),
		27.0,
		str(state.stock.size()),
		font,
		COLOR_BADGE_BG,
		COLOR_BADGE_TEXT,
		COLOR_BRASS,
		24,
	)

	# Lixo ao centro (leque de até 4 cartas abertas + badge circular)
	var pile_count: int = state.discard_pile.size()
	var discard_step: float = minf(card_w * 0.40, 50.0)
	var discard_area_w: float = card_w + discard_step * 3.0
	var discard_x: float = rect.position.x + (rect.size.x - discard_area_w) * 0.5
	_discard_rect = Rect2(discard_x, pile_y, discard_area_w, card_h)
	var can_pick_discard: bool = is_draw_turn and Rules.can_draw_discard(state)
	var hl_discard: Color = Color(
		COLOR_HIGHLIGHT_VALID.r,
		COLOR_HIGHLIGHT_VALID.g,
		COLOR_HIGHLIGHT_VALID.b,
		_pulse_alpha if can_pick_discard else 0.0,
	)
	if pile_count == 0:
		var empty_rect: Rect2 = Rect2(
			rect.position.x + (rect.size.x - card_w) * 0.5, pile_y, card_w, card_h
		)
		CardDrawer.draw_empty_slot(self, empty_rect, font, "")
	else:
		var show_count: int = mini(pile_count, 4)
		var start_idx: int = pile_count - show_count
		var fan_w: float = card_w + discard_step * float(show_count - 1)
		var fan_start_x: float = rect.position.x + (rect.size.x - fan_w) * 0.5
		var top_end_x: float = fan_start_x + fan_w
		for i in range(show_count):
			var c_inst: int = state.discard_pile[start_idx + i]
			var c_rect: Rect2 = Rect2(fan_start_x + float(i) * discard_step, pile_y, card_w, card_h)
			var card_hl: Color = hl_discard if i == show_count - 1 else Color(0, 0, 0, 0)
			CardDrawer.draw_card_face(self, c_rect, Types.card_id_of(c_inst), font, card_hl)
		_draw_count_badge(
			Vector2(top_end_x - 8.0, pile_y + 8.0),
			27.0,
			str(pile_count),
			font,
			COLOR_BADGE_BG,
			COLOR_BADGE_TEXT,
			COLOR_HIGHLIGHT_VALID if can_pick_discard else COLOR_BRASS,
			24,
		)

	# Mortos à direita (fundo distinto azul-ardósia com moldura dourada dupla + badge)
	var morto_rect: Rect2 = Rect2(rect.end.x - card_w - 32.0, pile_y, card_w, card_h)
	if state.mortos.is_empty():
		CardDrawer.draw_empty_slot(self, morto_rect, font, "")
	else:
		if state.mortos.size() >= 2:
			_draw_morto_back(Rect2(morto_rect.position + Vector2(-12.0, -7.0), morto_rect.size))
		_draw_morto_back(morto_rect)
	_draw_count_badge(
		Vector2(morto_rect.end.x - 8.0, morto_rect.position.y + 8.0),
		27.0,
		str(state.mortos.size()),
		font,
		COLOR_MORTO_CORE,
		COLOR_BADGE_TEXT,
		COLOR_MORTO_GOLD,
		24,
	)


func _draw_morto_back(rect: Rect2) -> void:
	var radius: int = maxi(8, int(round(rect.size.x * 0.10)))
	var outer: StyleBoxFlat = StyleBoxFlat.new()
	outer.bg_color = COLOR_MORTO_FRAME
	outer.border_width_left = 2
	outer.border_width_top = 2
	outer.border_width_right = 2
	outer.border_width_bottom = 3
	outer.border_color = COLOR_MORTO_GOLD
	outer.set_corner_radius_all(radius)
	outer.shadow_color = Color(0.03, 0.04, 0.06, 0.36)
	outer.shadow_size = 5
	outer.shadow_offset = Vector2(0, 3)
	draw_style_box(outer, rect)

	var inner: Rect2 = rect.grow(-maxf(5.0, rect.size.x * 0.08))
	if not inner.has_area():
		return
	var core: StyleBoxFlat = StyleBoxFlat.new()
	core.bg_color = COLOR_MORTO_CORE
	core.border_width_left = 2
	core.border_width_top = 2
	core.border_width_right = 2
	core.border_width_bottom = 2
	core.border_color = COLOR_MORTO_GOLD
	core.set_corner_radius_all(maxi(5, radius - 3))
	draw_style_box(core, inner)

	var center: Vector2 = inner.get_center()
	var r_outer: float = minf(inner.size.x, inner.size.y) * 0.28
	var r_inner: float = r_outer * 0.45
	var star: PackedVector2Array = PackedVector2Array()
	for i in range(8):
		var angle: float = float(i) * PI * 0.25 - PI * 0.5
		var rad: float = r_outer if i % 2 == 0 else r_inner
		star.append(center + Vector2(cos(angle), sin(angle)) * rad)
	draw_colored_polygon(star, COLOR_MORTO_INNER)
	var ring: PackedVector2Array = star.duplicate()
	ring.append(star[0])
	draw_polyline(ring, COLOR_MORTO_GOLD, 2.5, true)


func _draw_melds_area(
	rect: Rect2,
	state: StateScript,
	seat: Types.Seat,
	font: Font,
	is_player_area: bool,
) -> void:
	if is_player_area:
		_player_meld_rects.clear()

	var indices: Array[int] = state.get_meld_indices_for(seat)
	if indices.is_empty():
		var placeholder: StyleBoxFlat = StyleBoxFlat.new()
		placeholder.bg_color = Color(0.06, 0.20, 0.12, 0.28)
		placeholder.border_width_left = 2
		placeholder.border_width_top = 2
		placeholder.border_width_right = 2
		placeholder.border_width_bottom = 2
		placeholder.border_color = Color(0.84, 0.68, 0.42, 0.18)
		placeholder.set_corner_radius_all(12)
		draw_style_box(placeholder, rect)
		return

	var count: int = indices.size()
	var cols: int = 2 if count <= 4 else 3
	var rows: int = int(ceil(float(count) / float(cols)))
	var gap_x: float = 10.0
	var gap_y: float = 10.0
	var cell_w: float = (rect.size.x - gap_x * float(cols - 1)) / float(cols)
	var cell_h: float = (rect.size.y - gap_y * float(rows - 1)) / float(rows)
	var selected_packed: PackedInt32Array = get_selected_cards()

	for i in range(count):
		var m_idx: int = indices[i]
		var meld: MeldScript = state.melds[m_idx]
		@warning_ignore("integer_division")
		var row: int = i / cols
		var col: int = i % cols
		var m_rect: Rect2 = Rect2(
			rect.position.x + float(col) * (cell_w + gap_x),
			rect.position.y + float(row) * (cell_h + gap_y),
			cell_w,
			cell_h,
		)
		var can_fit: bool = (
			is_player_area
			and not selected_packed.is_empty()
			and _session.is_player_turn()
			and Rules.can_extend_meld(state, Types.Seat.PLAYER, m_idx, selected_packed)
		)
		_draw_single_meld(m_rect, meld, font, can_fit)
		if is_player_area:
			_player_meld_rects[m_idx] = m_rect


func _draw_single_meld(rect: Rect2, meld: MeldScript, font: Font, highlight_fit: bool) -> void:
	var ctype: Types.CanastaType = meld.get_canasta_type()
	var border_col: Color = COLOR_FELT_LINE
	if highlight_fit:
		border_col = COLOR_HIGHLIGHT_VALID
	elif ctype == Types.CanastaType.CLEAN:
		border_col = COLOR_CLEAN_GOLD
	elif ctype == Types.CanastaType.DIRTY:
		border_col = COLOR_DIRTY_COPPER

	var bg: StyleBoxFlat = StyleBoxFlat.new()
	bg.bg_color = Color(0.06, 0.20, 0.12, 0.78)
	var bw: int = 4 if (highlight_fit or ctype != Types.CanastaType.NONE) else 2
	bg.border_width_left = bw
	bg.border_width_top = bw
	bg.border_width_right = bw
	bg.border_width_bottom = bw
	bg.border_color = border_col
	bg.set_corner_radius_all(12)
	draw_style_box(bg, rect)

	var inner: Rect2 = rect.grow(-8.0)
	var card_h: float = minf(inner.size.y, 126.0)
	var card_w: float = card_h * 0.72
	var n: int = meld.cards.size()
	var max_step: float = card_w * 0.50
	var step: float = (
		minf(max_step, (inner.size.x - card_w - 30.0) / float(maxi(1, n - 1))) if n > 1 else 0.0
	)
	var card_y: float = inner.position.y + (inner.size.y - card_h) * 0.5
	for i in range(n):
		var c_inst: int = meld.cards[i]
		var c_rect: Rect2 = Rect2(inner.position.x + float(i) * step, card_y, card_w, card_h)
		CardDrawer.draw_card_face(self, c_rect, Types.card_id_of(c_inst), font)

	var badge_bg: Color = COLOR_BADGE_BG
	var badge_fg: Color = COLOR_BADGE_TEXT
	var badge_border: Color = COLOR_BRASS
	if ctype == Types.CanastaType.CLEAN:
		badge_bg = COLOR_CLEAN_GOLD
		badge_fg = COLOR_BADGE_DARK_TEXT
		badge_border = COLOR_BADGE_DARK_TEXT
	elif ctype == Types.CanastaType.DIRTY:
		badge_bg = COLOR_DIRTY_COPPER
		badge_fg = COLOR_BADGE_TEXT
		badge_border = COLOR_BADGE_DARK_TEXT
	elif meld.is_dirty():
		badge_border = COLOR_DIRTY_COPPER

	_draw_count_badge(
		Vector2(rect.end.x - 24.0, rect.position.y + 24.0),
		21.0,
		str(n),
		font,
		badge_bg,
		badge_fg,
		badge_border,
		22,
	)


func _draw_player_hand(rect: Rect2, state: StateScript, font: Font) -> void:
	_hand_card_rects.clear()
	var hand: PackedInt32Array = state.get_hand(Types.Seat.PLAYER)
	var count: int = hand.size()
	var bg: StyleBoxFlat = StyleBoxFlat.new()
	bg.bg_color = Color(0.06, 0.19, 0.12, 0.78)
	var is_my_turn: bool = _session.is_player_turn()
	bg.border_width_left = 4 if (is_my_turn or state.must_justify_discard) else 2
	bg.border_width_top = bg.border_width_left
	bg.border_width_right = bg.border_width_left
	bg.border_width_bottom = bg.border_width_left
	bg.border_color = (
		COLOR_HIGHLIGHT_JUSTIFY
		if state.must_justify_discard
		else (COLOR_HIGHLIGHT_SELECT if is_my_turn else COLOR_FELT_LINE)
	)
	bg.set_corner_radius_all(14)
	draw_style_box(bg, rect)

	if count == 0:
		return

	var rows: int = 1 if count <= 11 else 2
	@warning_ignore("integer_division")
	var per_row: int = int(ceil(float(count) / float(rows)))
	var pad_x: float = 14.0
	var pad_y: float = 18.0
	var row_gap: float = 10.0
	var avail_w: float = rect.size.x - pad_x * 2.0
	var avail_h: float = rect.size.y - pad_y * 2.0 - (row_gap if rows == 2 else 0.0)
	var card_h: float = minf(avail_h / float(rows), 210.0 if rows == 1 else 156.0)
	var card_w: float = minf(card_h * 0.71, 148.0)

	for r in range(rows):
		var start_idx: int = r * per_row
		var end_idx: int = mini(count, start_idx + per_row)
		var row_count: int = end_idx - start_idx
		if row_count <= 0:
			continue
		var step: float = (
			minf(card_w * 0.90, (avail_w - card_w) / float(maxi(1, row_count - 1)))
			if row_count > 1
			else 0.0
		)
		var total_w: float = card_w + step * float(row_count - 1)
		var start_x: float = rect.position.x + (rect.size.x - total_w) * 0.5
		var base_y: float = rect.position.y + pad_y + float(r) * (card_h + row_gap)

		for j in range(row_count):
			var c_inst: int = hand[start_idx + j]
			var is_sel: bool = _selected_cards.has(c_inst)
			var is_hint: bool = _hint_cards.has(c_inst)
			var is_req: bool = state.must_justify_discard and c_inst == state.drew_from_discard_card
			var lift: float = -18.0 if is_sel else 0.0
			var c_rect: Rect2 = Rect2(start_x + float(j) * step, base_y + lift, card_w, card_h)
			var hl: Color = Color(0, 0, 0, 0)
			if is_sel:
				hl = COLOR_HIGHLIGHT_SELECT
			elif is_req:
				hl = COLOR_HIGHLIGHT_JUSTIFY
			elif is_hint:
				hl = COLOR_HIGHLIGHT_HINT
			CardDrawer.draw_card_face(self, c_rect, Types.card_id_of(c_inst), font, hl, is_sel)
			_hand_card_rects.append({"card": c_inst, "rect": c_rect})

	if _selected_cards.size() > 0:
		_draw_count_badge(
			Vector2(rect.end.x - 28.0, rect.position.y + 24.0),
			24.0,
			str(_selected_cards.size()),
			font,
			COLOR_HIGHLIGHT_SELECT,
			COLOR_BADGE_DARK_TEXT,
			COLOR_BADGE_DARK_TEXT,
			24,
		)


func _draw_count_badge(
	center: Vector2,
	radius: float,
	text: String,
	font: Font,
	bg_color: Color,
	text_color: Color,
	border_color: Color,
	font_size: int,
) -> void:
	draw_circle(center + Vector2(0.0, 2.0), radius + 2.0, Color(0.0, 0.0, 0.0, 0.35))
	draw_circle(center, radius + 2.5, border_color)
	draw_circle(center, radius, bg_color)
	if font == null or text.is_empty():
		return
	var ascent: float = font.get_ascent(font_size)
	var descent: float = font.get_descent(font_size)
	var box_w: float = radius * 2.2
	var baseline_y: float = center.y + (ascent - descent) * 0.5
	draw_string(
		font,
		Vector2(center.x - box_w * 0.5, baseline_y),
		text,
		HORIZONTAL_ALIGNMENT_CENTER,
		box_w,
		font_size,
		text_color,
	)

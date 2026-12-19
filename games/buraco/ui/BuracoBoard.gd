extends Control
## Tabuleiro procedural mobile Portrait do Buraco (pack-ready, sem class_name).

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
const COLOR_BRASS: Color = Color(0.82, 0.60, 0.28, 0.92)
const COLOR_FELT: Color = Color(0.11, 0.30, 0.19, 1.0)
const COLOR_FELT_LINE: Color = Color(0.84, 0.68, 0.42, 0.25)
const COLOR_LABEL_LIGHT: Color = Color(0.97, 0.93, 0.84, 1.0)
const COLOR_LABEL_MUTED: Color = Color(0.86, 0.80, 0.67, 0.82)
const COLOR_CLEAN_GOLD: Color = Color(0.96, 0.78, 0.26, 1.0)
const COLOR_DIRTY_COPPER: Color = Color(0.80, 0.48, 0.26, 1.0)
const COLOR_HIGHLIGHT_SELECT: Color = Color(0.96, 0.76, 0.22, 1.0)
const COLOR_HIGHLIGHT_VALID: Color = Color(0.28, 0.84, 0.52, 0.98)
const COLOR_HIGHLIGHT_HINT: Color = Color(0.32, 0.72, 0.96, 0.98)
const COLOR_HIGHLIGHT_JUSTIFY: Color = Color(0.96, 0.36, 0.28, 0.98)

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
		_pulse_alpha = 0.45 + 0.45 * sin(_pulse_time)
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
	# 1) Cartas da mão (itera do topo para baixo para respeitar sobreposição)
	for i in range(_hand_card_rects.size() - 1, -1, -1):
		var item: Dictionary = _hand_card_rects[i]
		var rect: Rect2 = item["rect"] as Rect2
		if rect.has_point(pos):
			_toggle_hand_card(int(item["card"]))
			return

	# 2) Monte e lixo durante fase de compra
	if _session.state.phase == Types.Phase.DRAW:
		if _stock_rect.has_point(pos):
			stock_tapped.emit()
			return
		if _discard_rect.has_point(pos):
			discard_pile_tapped.emit()
			return

	# 3) Jogos do jogador (para encaixar cartas selecionadas)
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

	var pad: float = clampf(w * 0.018, 10.0, 22.0)
	var inner_w: float = w - pad * 2.0
	var y_cursor: float = pad

	# 1) Área da mão da IA
	var ai_bar_h: float = clampf(h * 0.09, 82.0, 120.0)
	_draw_ai_header(Rect2(pad, y_cursor, inner_w, ai_bar_h), state, font)
	y_cursor += ai_bar_h + 6.0

	# 2) Jogos baixados da IA
	var ai_melds_h: float = clampf(h * 0.21, 180.0, 290.0)
	_draw_section_divider(pad, y_cursor, inner_w, "JOGOS DA IA", font)
	_draw_melds_area(
		Rect2(pad, y_cursor + 24.0, inner_w, ai_melds_h - 26.0),
		state,
		Types.Seat.AI,
		font,
		false,
	)
	y_cursor += ai_melds_h + 6.0

	# 3) Centro: Monte, Lixo e Mortos
	var center_h: float = clampf(h * 0.19, 170.0, 250.0)
	_draw_center_piles(Rect2(pad, y_cursor, inner_w, center_h), state, font)
	y_cursor += center_h + 8.0

	# 4) Jogos baixados do Jogador
	var my_melds_h: float = clampf(h * 0.22, 190.0, 300.0)
	_draw_section_divider(pad, y_cursor, inner_w, "SEUS JOGOS", font)
	_draw_melds_area(
		Rect2(pad, y_cursor + 24.0, inner_w, my_melds_h - 26.0),
		state,
		Types.Seat.PLAYER,
		font,
		true,
	)
	y_cursor += my_melds_h + 6.0

	# 5) Mão do Jogador
	var hand_h: float = maxf(170.0, h - y_cursor - pad)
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


func _draw_section_divider(x: float, y: float, w: float, title: String, font: Font) -> void:
	draw_line(Vector2(x + 8.0, y + 18.0), Vector2(x + w - 8.0, y + 18.0), COLOR_FELT_LINE, 1.5)
	if font != null:
		draw_string(
			font,
			Vector2(x + 12.0, y + 14.0),
			title,
			HORIZONTAL_ALIGNMENT_LEFT,
			w * 0.6,
			18,
			COLOR_LABEL_MUTED,
		)


func _draw_ai_header(rect: Rect2, state: StateScript, font: Font) -> void:
	var bg: StyleBoxFlat = StyleBoxFlat.new()
	bg.bg_color = Color(0.07, 0.20, 0.13, 0.65)
	bg.border_width_left = 2
	bg.border_width_top = 2
	bg.border_width_right = 2
	bg.border_width_bottom = 2
	bg.border_color = (
		COLOR_HIGHLIGHT_SELECT
		if state.current_turn == Types.Seat.AI and not _session.is_game_over()
		else COLOR_FELT_LINE
	)
	bg.set_corner_radius_all(12)
	draw_style_box(bg, rect)

	var ai_hand_count: int = state.get_hand(Types.Seat.AI).size()
	var shown_backs: int = mini(ai_hand_count, 9)
	var card_h: float = rect.size.y - 18.0
	var card_w: float = card_h * 0.70
	var start_x: float = rect.position.x + 14.0
	var step_x: float = minf(card_w * 0.55, 28.0)
	for i in range(shown_backs):
		var c_rect: Rect2 = Rect2(
			start_x + float(i) * step_x,
			rect.position.y + 9.0,
			card_w,
			card_h,
		)
		CardDrawer.draw_card_back(self, c_rect)

	var info_x: float = rect.position.x + maxf(260.0, float(shown_backs) * step_x + card_w + 26.0)
	var info_w: float = maxf(120.0, rect.end.x - info_x - 14.0)
	if font != null:
		var morto_txt: String = "Morto pego" if state.has_took_morto(Types.Seat.AI) else "Sem morto"
		var status_txt: String = "IA · %d carta(s)" % ai_hand_count
		draw_string(
			font,
			Vector2(info_x, rect.position.y + rect.size.y * 0.44),
			status_txt,
			HORIZONTAL_ALIGNMENT_RIGHT,
			info_w,
			24,
			COLOR_LABEL_LIGHT,
		)
		var turn_txt: String = (
			"Jogando..."
			if state.current_turn == Types.Seat.AI and not _session.is_game_over()
			else morto_txt
		)
		draw_string(
			font,
			Vector2(info_x, rect.position.y + rect.size.y * 0.78),
			turn_txt,
			HORIZONTAL_ALIGNMENT_RIGHT,
			info_w,
			18,
			COLOR_HIGHLIGHT_SELECT if state.current_turn == Types.Seat.AI else COLOR_LABEL_MUTED,
		)


func _draw_center_piles(rect: Rect2, state: StateScript, font: Font) -> void:
	var card_h: float = minf(rect.size.y - 34.0, 152.0)
	var card_w: float = card_h * 0.72
	var pile_y: float = rect.position.y + 26.0
	var is_draw_turn: bool = _session.is_player_turn() and state.phase == Types.Phase.DRAW
	var hl_stock: Color = Color(
		COLOR_HIGHLIGHT_SELECT.r,
		COLOR_HIGHLIGHT_SELECT.g,
		COLOR_HIGHLIGHT_SELECT.b,
		_pulse_alpha if is_draw_turn and Rules.can_draw_stock(state) else 0.0,
	)

	# Monte à esquerda
	_stock_rect = Rect2(rect.position.x + 28.0, pile_y, card_w, card_h)
	_draw_centered_caption(
		Vector2(_stock_rect.position.x, rect.position.y + 2.0),
		_stock_rect.size.x,
		"MONTE (%d)" % state.stock.size(),
		font,
	)
	if state.stock.is_empty():
		CardDrawer.draw_empty_slot(self, _stock_rect, font, "0")
	else:
		CardDrawer.draw_card_back(self, _stock_rect, hl_stock)

	# Lixo ao centro (leque de até 4 cartas)
	var discard_x: float = rect.position.x + rect.size.x * 0.5 - card_w * 0.9
	var discard_area_w: float = card_w * 2.15
	_discard_rect = Rect2(discard_x, pile_y, discard_area_w, card_h)
	var can_pick_discard: bool = is_draw_turn and Rules.can_draw_discard(state)
	var hl_discard: Color = Color(
		COLOR_HIGHLIGHT_VALID.r,
		COLOR_HIGHLIGHT_VALID.g,
		COLOR_HIGHLIGHT_VALID.b,
		_pulse_alpha if can_pick_discard else 0.0,
	)
	_draw_centered_caption(
		Vector2(discard_x, rect.position.y + 2.0),
		discard_area_w,
		"LIXO (%d)" % state.discard_pile.size(),
		font,
	)
	if state.discard_pile.is_empty():
		var empty_discard: Rect2 = Rect2(discard_x + card_w * 0.4, pile_y, card_w, card_h)
		CardDrawer.draw_empty_slot(self, empty_discard, font, "-")
	else:
		var pile_count: int = state.discard_pile.size()
		var show_count: int = mini(pile_count, 4)
		var start_idx: int = pile_count - show_count
		var step: float = minf(card_w * 0.36, 40.0)
		for i in range(show_count):
			var c_inst: int = state.discard_pile[start_idx + i]
			var c_rect: Rect2 = Rect2(discard_x + float(i) * step, pile_y, card_w, card_h)
			var card_hl: Color = hl_discard if i == show_count - 1 else Color(0, 0, 0, 0)
			CardDrawer.draw_card_face(self, c_rect, Types.card_id_of(c_inst), font, card_hl)

	# Mortos à direita
	var morto_rect: Rect2 = Rect2(rect.end.x - card_w - 28.0, pile_y, card_w, card_h)
	_draw_centered_caption(
		Vector2(morto_rect.position.x - 16.0, rect.position.y + 2.0),
		morto_rect.size.x + 32.0,
		"MORTOS (%d)" % state.mortos.size(),
		font,
	)
	if state.mortos.is_empty():
		CardDrawer.draw_empty_slot(self, morto_rect, font, "0")
	else:
		if state.mortos.size() >= 2:
			CardDrawer.draw_card_back(
				self, Rect2(morto_rect.position + Vector2(-8.0, -5.0), morto_rect.size)
			)
		CardDrawer.draw_card_back(self, morto_rect)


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
		if font != null:
			var empty_msg: String = (
				"Baixe sequências de 3+ cartas do mesmo naipe aqui."
				if is_player_area
				else "Nenhum jogo baixado ainda."
			)
			draw_string(
				font,
				Vector2(rect.position.x, rect.position.y + rect.size.y * 0.52),
				empty_msg,
				HORIZONTAL_ALIGNMENT_CENTER,
				rect.size.x,
				20,
				COLOR_LABEL_MUTED,
			)
		return

	var count: int = indices.size()
	var cols: int = 2 if count <= 4 else 3
	var rows: int = int(ceil(float(count) / float(cols)))
	var gap_x: float = 10.0
	var gap_y: float = 8.0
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
	bg.bg_color = Color(0.06, 0.20, 0.12, 0.70)
	bg.border_width_left = 3 if (highlight_fit or ctype != Types.CanastaType.NONE) else 1
	bg.border_width_top = bg.border_width_left
	bg.border_width_right = bg.border_width_left
	bg.border_width_bottom = bg.border_width_left
	bg.border_color = border_col
	bg.set_corner_radius_all(10)
	draw_style_box(bg, rect)

	var inner: Rect2 = rect.grow(-6.0)
	var card_h: float = minf(inner.size.y - 16.0, 96.0)
	var card_w: float = card_h * 0.72
	var n: int = meld.cards.size()
	var max_step: float = card_w * 0.48
	var step: float = (
		minf(max_step, (inner.size.x - card_w) / float(maxi(1, n - 1))) if n > 1 else 0.0
	)
	for i in range(n):
		var c_inst: int = meld.cards[i]
		var c_rect: Rect2 = Rect2(
			inner.position.x + float(i) * step,
			inner.position.y + 14.0,
			card_w,
			card_h,
		)
		CardDrawer.draw_card_face(self, c_rect, Types.card_id_of(c_inst), font)

	if font != null:
		var badge: String = "%d cartas" % n
		var badge_col: Color = COLOR_LABEL_MUTED
		if ctype == Types.CanastaType.CLEAN:
			badge = "CANASTRA LIMPA (+200)"
			badge_col = COLOR_CLEAN_GOLD
		elif ctype == Types.CanastaType.DIRTY:
			badge = "CANASTRA SUJA (+100)"
			badge_col = COLOR_DIRTY_COPPER
		elif meld.is_dirty():
			badge = "%d cartas (sujo)" % n
		draw_string(
			font,
			Vector2(inner.position.x + 2.0, inner.position.y + 11.0),
			badge,
			HORIZONTAL_ALIGNMENT_LEFT,
			inner.size.x,
			14,
			badge_col,
		)


func _draw_player_hand(rect: Rect2, state: StateScript, font: Font) -> void:
	_hand_card_rects.clear()
	var hand: PackedInt32Array = state.get_hand(Types.Seat.PLAYER)
	var count: int = hand.size()
	var bg: StyleBoxFlat = StyleBoxFlat.new()
	bg.bg_color = Color(0.06, 0.19, 0.12, 0.72)
	bg.border_width_left = 2
	bg.border_width_top = 2
	bg.border_width_right = 2
	bg.border_width_bottom = 2
	bg.border_color = (
		COLOR_HIGHLIGHT_JUSTIFY
		if state.must_justify_discard
		else (COLOR_HIGHLIGHT_SELECT if _session.is_player_turn() else COLOR_FELT_LINE)
	)
	bg.set_corner_radius_all(14)
	draw_style_box(bg, rect)

	if count == 0:
		if font != null:
			draw_string(
				font,
				Vector2(rect.position.x, rect.position.y + rect.size.y * 0.54),
				"Sem cartas na mão",
				HORIZONTAL_ALIGNMENT_CENTER,
				rect.size.x,
				22,
				COLOR_LABEL_MUTED,
			)
		return

	var rows: int = 1 if count <= 12 else 2
	@warning_ignore("integer_division")
	var per_row: int = int(ceil(float(count) / float(rows)))
	var pad_x: float = 16.0
	var pad_top: float = 28.0
	var row_gap: float = 8.0
	var avail_w: float = rect.size.x - pad_x * 2.0
	var avail_h: float = rect.size.y - pad_top - 12.0 - (row_gap if rows == 2 else 0.0)
	var card_h: float = minf(avail_h / float(rows), 166.0 if rows == 1 else 132.0)
	var card_w: float = minf(card_h * 0.71, 118.0)

	for r in range(rows):
		var start_idx: int = r * per_row
		var end_idx: int = mini(count, start_idx + per_row)
		var row_count: int = end_idx - start_idx
		if row_count <= 0:
			continue
		var step: float = (
			minf(card_w * 0.88, (avail_w - card_w) / float(maxi(1, row_count - 1)))
			if row_count > 1
			else 0.0
		)
		var total_w: float = card_w + step * float(row_count - 1)
		var start_x: float = rect.position.x + (rect.size.x - total_w) * 0.5
		var base_y: float = rect.position.y + pad_top + float(r) * (card_h + row_gap)

		for j in range(row_count):
			var c_inst: int = hand[start_idx + j]
			var is_sel: bool = _selected_cards.has(c_inst)
			var is_hint: bool = _hint_cards.has(c_inst)
			var is_req: bool = state.must_justify_discard and c_inst == state.drew_from_discard_card
			var lift: float = -16.0 if is_sel else 0.0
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

	if font != null:
		var header_txt: String = "SUA MÃO (%d)" % count
		if _selected_cards.size() > 0:
			header_txt += " · %d sel." % _selected_cards.size()
		draw_string(
			font,
			Vector2(rect.position.x + 16.0, rect.position.y + 20.0),
			header_txt,
			HORIZONTAL_ALIGNMENT_LEFT,
			rect.size.x - 32.0,
			16,
			COLOR_LABEL_MUTED,
		)


func _draw_centered_caption(pos: Vector2, width: float, text: String, font: Font) -> void:
	if font == null:
		return
	draw_string(
		font,
		Vector2(pos.x, pos.y + 18.0),
		text,
		HORIZONTAL_ALIGNMENT_CENTER,
		width,
		16,
		COLOR_LABEL_LIGHT,
	)

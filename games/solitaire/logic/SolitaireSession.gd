extends RefCounted
## Sessão pura de Paciência Klondike com undo, dicas, autocompletar e serialização (pack-ready).

const Types = preload("res://games/solitaire/logic/SolitaireTypes.gd")
const Generator = preload("res://games/solitaire/logic/SolitaireGenerator.gd")

const MAX_SAVED_UNDO: int = 60
const SCORE_TO_FOUNDATION: int = 10
const SCORE_WASTE_TO_TABLEAU: int = 5
const SCORE_FLIP_CARD: int = 5
const SCORE_FROM_FOUNDATION: int = -15
const SCORE_RECYCLE_STOCK: int = -20

var difficulty: CoreTypes.Difficulty = CoreTypes.Difficulty.MEDIUM
var seed_value: int = 1
var draw_count: int = 1
var stock: PackedInt32Array = PackedInt32Array()
var waste: PackedInt32Array = PackedInt32Array()
var foundations: Array[PackedInt32Array] = []
var tableau: Array[PackedInt32Array] = []
var face_up_from: PackedInt32Array = PackedInt32Array()
var score: int = 0
var moves_count: int = 0
var elapsed_seconds: int = 0
var hints_used: int = 0
var hint_limit: int = -1
var undo_stack: Array[Dictionary] = []


static func create(
	target_difficulty: CoreTypes.Difficulty,
	target_seed: int,
) -> RefCounted:
	var deal: Dictionary = Generator.generate(target_difficulty, target_seed)
	return create_from_deal(deal)


static func create_from_deal(deal: Dictionary) -> RefCounted:
	var session: RefCounted = _new_instance()
	(
		session
		. set(
			"difficulty",
			int(deal.get("difficulty", CoreTypes.Difficulty.MEDIUM)) as CoreTypes.Difficulty,
		)
	)
	var diff: CoreTypes.Difficulty = session.get("difficulty") as CoreTypes.Difficulty
	session.set("seed_value", int(deal.get("seed", 1)))
	session.set("draw_count", Types.draw_count_for(diff))
	session.set("hint_limit", Types.hint_limit_for(diff))

	var new_foundations: Array[PackedInt32Array] = []
	for _f in range(Types.FOUNDATION_COUNT):
		new_foundations.append(PackedInt32Array())
	session.set("foundations", new_foundations)

	var deal_tableau: Array = deal.get("tableau", []) as Array
	var new_tableau: Array[PackedInt32Array] = []
	for col in range(Types.TABLEAU_COUNT):
		var src_pile: PackedInt32Array = (
			(deal_tableau[col] as PackedInt32Array).duplicate()
			if col < deal_tableau.size()
			else PackedInt32Array()
		)
		new_tableau.append(src_pile)
	session.set("tableau", new_tableau)

	var raw_face_up: PackedInt32Array = deal.get("face_up_from", PackedInt32Array())
	var new_face_up: PackedInt32Array = PackedInt32Array()
	new_face_up.resize(Types.TABLEAU_COUNT)
	for col in range(Types.TABLEAU_COUNT):
		new_face_up[col] = raw_face_up[col] if col < raw_face_up.size() else 0
	session.set("face_up_from", new_face_up)

	var raw_stock: PackedInt32Array = deal.get("stock", PackedInt32Array())
	session.set("stock", raw_stock.duplicate())
	session.set("waste", PackedInt32Array())
	return session


func can_draw_stock() -> bool:
	return not stock.is_empty() or not waste.is_empty()


func draw_or_recycle_stock() -> Dictionary:
	if not can_draw_stock() or is_won():
		return {"action": "none"}

	_push_undo_snapshot()
	if not stock.is_empty():
		var count: int = mini(draw_count, stock.size())
		var drawn: PackedInt32Array = PackedInt32Array()
		for _i in range(count):
			var top_idx: int = stock.size() - 1
			var card_id: int = stock[top_idx]
			stock.remove_at(top_idx)
			waste.append(card_id)
			drawn.append(card_id)
		moves_count += 1
		return {"action": "draw", "cards": drawn}

	var recycled: PackedInt32Array = PackedInt32Array()
	recycled.resize(waste.size())
	for i in range(waste.size()):
		recycled[i] = waste[waste.size() - 1 - i]
	stock = recycled
	waste = PackedInt32Array()
	score = maxi(0, score + SCORE_RECYCLE_STOCK)
	moves_count += 1
	return {"action": "recycle", "cards": stock.duplicate()}


func can_move_to_foundation(card_id: int, foundation_idx: int) -> bool:
	if not CardTypes.is_valid_card(card_id):
		return false
	if foundation_idx < 0 or foundation_idx >= Types.FOUNDATION_COUNT:
		return false
	var pile: PackedInt32Array = foundations[foundation_idx]
	var rank: int = CardTypes.rank_of(card_id)
	if pile.is_empty():
		return rank == CardTypes.RANK_ACE
	var top_card: int = pile[pile.size() - 1]
	return (
		CardTypes.suit_of(top_card) == CardTypes.suit_of(card_id)
		and rank == CardTypes.rank_of(top_card) + 1
	)


func can_move_to_tableau(card_id: int, col_idx: int) -> bool:
	if not CardTypes.is_valid_card(card_id):
		return false
	if col_idx < 0 or col_idx >= Types.TABLEAU_COUNT:
		return false
	var pile: PackedInt32Array = tableau[col_idx]
	var rank: int = CardTypes.rank_of(card_id)
	if pile.is_empty():
		return rank == CardTypes.RANK_KING
	if face_up_from[col_idx] >= pile.size():
		return false
	var top_card: int = pile[pile.size() - 1]
	return (
		CardTypes.is_opposite_color(card_id, top_card) and rank == CardTypes.rank_of(top_card) - 1
	)


func get_valid_destinations(
	source_zone: int,
	source_index: int,
	card_pos: int,
) -> Array[Dictionary]:
	var destinations: Array[Dictionary] = []
	var moving: PackedInt32Array = _extract_movable_slice(source_zone, source_index, card_pos)
	if moving.is_empty():
		return destinations

	var lead_card: int = moving[0]
	if moving.size() == 1:
		for f in range(Types.FOUNDATION_COUNT):
			if source_zone == Types.Zone.FOUNDATION and source_index == f:
				continue
			if can_move_to_foundation(lead_card, f):
				destinations.append({"zone": Types.Zone.FOUNDATION, "index": f})

	for col in range(Types.TABLEAU_COUNT):
		if source_zone == Types.Zone.TABLEAU and source_index == col:
			continue
		if can_move_to_tableau(lead_card, col):
			destinations.append({"zone": Types.Zone.TABLEAU, "index": col})

	return destinations


func move_cards(
	source_zone: int,
	source_index: int,
	card_pos: int,
	target_zone: int,
	target_index: int,
) -> Dictionary:
	if is_won():
		return {"moved": false}
	var moving: PackedInt32Array = _extract_movable_slice(source_zone, source_index, card_pos)
	if moving.is_empty():
		return {"moved": false}

	var valid: bool = false
	if target_zone == Types.Zone.FOUNDATION and moving.size() == 1:
		valid = (
			not (source_zone == Types.Zone.FOUNDATION and source_index == target_index)
			and can_move_to_foundation(moving[0], target_index)
		)
	elif target_zone == Types.Zone.TABLEAU:
		valid = (
			not (source_zone == Types.Zone.TABLEAU and source_index == target_index)
			and can_move_to_tableau(moving[0], target_index)
		)
	if not valid:
		return {"moved": false}

	_push_undo_snapshot()
	_remove_from_source(source_zone, source_index, moving.size())
	_append_to_target(target_zone, target_index, moving)

	var flipped: bool = false
	if source_zone == Types.Zone.TABLEAU:
		var src_pile: PackedInt32Array = tableau[source_index]
		if src_pile.is_empty():
			face_up_from[source_index] = 0
		elif face_up_from[source_index] >= src_pile.size():
			face_up_from[source_index] = src_pile.size() - 1
			flipped = true

	score = maxi(0, score + _compute_move_score(source_zone, target_zone, flipped))
	moves_count += 1
	return {
		"moved": true,
		"flipped": flipped,
		"won": is_won(),
		"moved_cards": moving,
	}


func find_quick_move(source_zone: int, source_index: int, card_pos: int) -> Dictionary:
	var destinations: Array[Dictionary] = get_valid_destinations(
		source_zone, source_index, card_pos
	)
	if destinations.is_empty():
		return {}

	for dest in destinations:
		if int(dest["zone"]) == Types.Zone.FOUNDATION:
			return dest

	var moving: PackedInt32Array = _extract_movable_slice(source_zone, source_index, card_pos)
	var is_base_king: bool = (
		source_zone == Types.Zone.TABLEAU
		and card_pos == 0
		and not moving.is_empty()
		and CardTypes.rank_of(moving[0]) == CardTypes.RANK_KING
	)
	for dest in destinations:
		var col: int = int(dest["index"])
		if not tableau[col].is_empty():
			return dest

	if is_base_king:
		return {}
	return destinations[0]


func can_undo() -> bool:
	return not undo_stack.is_empty()


func undo() -> bool:
	if undo_stack.is_empty():
		return false
	var snap: Dictionary = undo_stack.pop_back() as Dictionary
	_restore_snapshot(snap)
	return true


func is_won() -> bool:
	return get_foundation_count() == Types.TOTAL_CARDS


func has_progress() -> bool:
	return moves_count > 0 or not undo_stack.is_empty() or get_foundation_count() > 0


func get_foundation_count() -> int:
	var total: int = 0
	for pile in foundations:
		total += pile.size()
	return total


func can_auto_complete() -> bool:
	if is_won():
		return false
	for col in range(Types.TABLEAU_COUNT):
		if not tableau[col].is_empty() and face_up_from[col] > 0:
			return false
	if draw_count == 1:
		return true
	return stock.is_empty() and waste.is_empty()


func next_auto_complete_move() -> Dictionary:
	if not can_auto_complete():
		return {}

	var best_rank: int = CardTypes.RANK_KING + 1
	var best_move: Dictionary = {}

	if not waste.is_empty():
		var w_card: int = waste[waste.size() - 1]
		var w_target: int = _find_foundation_for(w_card)
		if w_target != -1:
			best_rank = CardTypes.rank_of(w_card)
			best_move = {
				"action": "move",
				"source_zone": Types.Zone.WASTE,
				"source_index": 0,
				"card_pos": waste.size() - 1,
				"target_zone": Types.Zone.FOUNDATION,
				"target_index": w_target,
			}

	for col in range(Types.TABLEAU_COUNT):
		var pile: PackedInt32Array = tableau[col]
		if pile.is_empty():
			continue
		var top_pos: int = pile.size() - 1
		var card_id: int = pile[top_pos]
		var f_idx: int = _find_foundation_for(card_id)
		if f_idx != -1 and CardTypes.rank_of(card_id) < best_rank:
			best_rank = CardTypes.rank_of(card_id)
			best_move = {
				"action": "move",
				"source_zone": Types.Zone.TABLEAU,
				"source_index": col,
				"card_pos": top_pos,
				"target_zone": Types.Zone.FOUNDATION,
				"target_index": f_idx,
			}

	if not best_move.is_empty():
		return best_move
	if draw_count == 1 and can_draw_stock():
		return {"action": "draw"}
	return {}


func get_hints_remaining() -> int:
	if hint_limit < 0:
		return -1
	return maxi(0, hint_limit - hints_used)


func find_hint(consume: bool = false) -> Dictionary:
	if is_won():
		return {"action": "none", "message": "Partida concluída!"}
	if consume and hint_limit >= 0 and hints_used >= hint_limit:
		return {"action": "limit", "message": "Limite de dicas atingido."}

	var hint: Dictionary = _pick_best_hint()
	if consume and str(hint.get("action", "none")) != "none":
		hints_used += 1
	return hint


func to_dict() -> Dictionary:
	var encoded_foundations: Array = []
	for pile in foundations:
		encoded_foundations.append(Array(pile))
	var encoded_tableau: Array = []
	for pile in tableau:
		encoded_tableau.append(Array(pile))

	var undo_tail: Array = []
	var start_idx: int = maxi(0, undo_stack.size() - MAX_SAVED_UNDO)
	for i in range(start_idx, undo_stack.size()):
		undo_tail.append((undo_stack[i] as Dictionary).duplicate(true))

	return {
		"schema_version": Types.SAVE_SCHEMA_VERSION,
		"difficulty": int(difficulty),
		"seed": seed_value,
		"draw_count": draw_count,
		"stock": Array(stock),
		"waste": Array(waste),
		"foundations": encoded_foundations,
		"tableau": encoded_tableau,
		"face_up_from": Array(face_up_from),
		"score": score,
		"moves_count": moves_count,
		"elapsed_seconds": elapsed_seconds,
		"hints_used": hints_used,
		"undo_stack": undo_tail,
	}


static func from_dict(data: Dictionary) -> RefCounted:
	if int(data.get("schema_version", 0)) != Types.SAVE_SCHEMA_VERSION:
		return null
	var raw_foundations: Variant = data.get("foundations", [])
	var raw_tableau: Variant = data.get("tableau", [])
	var raw_face_up: Variant = data.get("face_up_from", [])
	if (
		not raw_foundations is Array
		or not raw_tableau is Array
		or not raw_face_up is Array
		or (raw_foundations as Array).size() != Types.FOUNDATION_COUNT
		or (raw_tableau as Array).size() != Types.TABLEAU_COUNT
		or (raw_face_up as Array).size() != Types.TABLEAU_COUNT
	):
		return null

	var session: RefCounted = _new_instance()
	var diff: CoreTypes.Difficulty = (
		int(data.get("difficulty", CoreTypes.Difficulty.MEDIUM)) as CoreTypes.Difficulty
	)
	session.set("difficulty", diff)
	session.set("seed_value", int(data.get("seed", 1)))
	session.set("draw_count", clampi(int(data.get("draw_count", 1)), 1, 3))
	session.set("hint_limit", Types.hint_limit_for(diff))
	session.set("score", maxi(0, int(data.get("score", 0))))
	session.set("moves_count", maxi(0, int(data.get("moves_count", 0))))
	session.set("elapsed_seconds", maxi(0, int(data.get("elapsed_seconds", 0))))
	session.set("hints_used", maxi(0, int(data.get("hints_used", 0))))

	var parsed_stock: PackedInt32Array = _to_int_array(data.get("stock", []))
	var parsed_waste: PackedInt32Array = _to_int_array(data.get("waste", []))
	var parsed_foundations: Array[PackedInt32Array] = []
	for entry: Variant in raw_foundations as Array:
		parsed_foundations.append(_to_int_array(entry))
	var parsed_tableau: Array[PackedInt32Array] = []
	for entry: Variant in raw_tableau as Array:
		parsed_tableau.append(_to_int_array(entry))
	var parsed_face_up: PackedInt32Array = _to_int_array(raw_face_up)

	if not _validate_card_conservation(
		parsed_stock, parsed_waste, parsed_foundations, parsed_tableau, parsed_face_up
	):
		return null

	session.set("stock", parsed_stock)
	session.set("waste", parsed_waste)
	session.set("foundations", parsed_foundations)
	session.set("tableau", parsed_tableau)
	session.set("face_up_from", parsed_face_up)

	var loaded_undo: Array[Dictionary] = []
	var raw_undo: Variant = data.get("undo_stack", [])
	if raw_undo is Array:
		for item: Variant in raw_undo as Array:
			if item is Dictionary:
				loaded_undo.append((item as Dictionary).duplicate(true))
	session.set("undo_stack", loaded_undo)
	return session


func _extract_movable_slice(
	source_zone: int,
	source_index: int,
	card_pos: int,
) -> PackedInt32Array:
	var result: PackedInt32Array = PackedInt32Array()
	if source_zone == Types.Zone.WASTE:
		if not waste.is_empty() and card_pos == waste.size() - 1:
			result = PackedInt32Array([waste[waste.size() - 1]])
	elif source_zone == Types.Zone.FOUNDATION:
		if source_index >= 0 and source_index < Types.FOUNDATION_COUNT:
			var fpile: PackedInt32Array = foundations[source_index]
			if not fpile.is_empty() and card_pos == fpile.size() - 1:
				result = PackedInt32Array([fpile[fpile.size() - 1]])
	elif source_zone == Types.Zone.TABLEAU:
		result = _extract_tableau_slice(source_index, card_pos)
	return result


func _extract_tableau_slice(source_index: int, card_pos: int) -> PackedInt32Array:
	if source_index < 0 or source_index >= Types.TABLEAU_COUNT:
		return PackedInt32Array()
	var tpile: PackedInt32Array = tableau[source_index]
	if (
		tpile.is_empty()
		or card_pos < face_up_from[source_index]
		or card_pos < 0
		or card_pos >= tpile.size()
	):
		return PackedInt32Array()
	for i in range(card_pos, tpile.size() - 1):
		var upper: int = tpile[i]
		var lower: int = tpile[i + 1]
		if (
			not CardTypes.is_opposite_color(upper, lower)
			or CardTypes.rank_of(upper) != CardTypes.rank_of(lower) + 1
		):
			return PackedInt32Array()
	return tpile.slice(card_pos)


func _remove_from_source(source_zone: int, source_index: int, count: int) -> void:
	if source_zone == Types.Zone.WASTE:
		waste.remove_at(waste.size() - 1)
	elif source_zone == Types.Zone.FOUNDATION:
		var fpile: PackedInt32Array = foundations[source_index]
		fpile.remove_at(fpile.size() - 1)
		foundations[source_index] = fpile
	elif source_zone == Types.Zone.TABLEAU:
		var tpile: PackedInt32Array = tableau[source_index]
		tpile.resize(tpile.size() - count)
		tableau[source_index] = tpile


func _append_to_target(target_zone: int, target_index: int, moving: PackedInt32Array) -> void:
	if target_zone == Types.Zone.FOUNDATION:
		var fpile: PackedInt32Array = foundations[target_index]
		fpile.append(moving[0])
		foundations[target_index] = fpile
	elif target_zone == Types.Zone.TABLEAU:
		var tpile: PackedInt32Array = tableau[target_index]
		var was_empty: bool = tpile.is_empty()
		for card_id in moving:
			tpile.append(card_id)
		tableau[target_index] = tpile
		if was_empty:
			face_up_from[target_index] = 0


func _compute_move_score(source_zone: int, target_zone: int, flipped: bool) -> int:
	var delta: int = 0
	if target_zone == Types.Zone.FOUNDATION and source_zone != Types.Zone.FOUNDATION:
		delta += SCORE_TO_FOUNDATION
	elif source_zone == Types.Zone.WASTE and target_zone == Types.Zone.TABLEAU:
		delta += SCORE_WASTE_TO_TABLEAU
	elif source_zone == Types.Zone.FOUNDATION and target_zone == Types.Zone.TABLEAU:
		delta += SCORE_FROM_FOUNDATION
	if flipped:
		delta += SCORE_FLIP_CARD
	return delta


func _push_undo_snapshot() -> void:
	var f_copy: Array = []
	for pile in foundations:
		f_copy.append(Array(pile))
	var t_copy: Array = []
	for pile in tableau:
		t_copy.append(Array(pile))
	(
		undo_stack
		. append(
			{
				"stock": Array(stock),
				"waste": Array(waste),
				"foundations": f_copy,
				"tableau": t_copy,
				"face_up_from": Array(face_up_from),
				"score": score,
				"moves_count": moves_count,
			}
		)
	)


func _restore_snapshot(snap: Dictionary) -> void:
	stock = _to_int_array(snap.get("stock", []))
	waste = _to_int_array(snap.get("waste", []))
	var raw_f: Array = snap.get("foundations", []) as Array
	for i in range(Types.FOUNDATION_COUNT):
		foundations[i] = _to_int_array(raw_f[i]) if i < raw_f.size() else PackedInt32Array()
	var raw_t: Array = snap.get("tableau", []) as Array
	for col in range(Types.TABLEAU_COUNT):
		tableau[col] = _to_int_array(raw_t[col]) if col < raw_t.size() else PackedInt32Array()
	face_up_from = _to_int_array(snap.get("face_up_from", []))
	score = maxi(0, int(snap.get("score", 0)))
	moves_count = maxi(0, int(snap.get("moves_count", 0)))


func _find_foundation_for(card_id: int) -> int:
	for f in range(Types.FOUNDATION_COUNT):
		if can_move_to_foundation(card_id, f):
			return f
	return -1


func _pick_best_hint() -> Dictionary:
	var candidates: Array[Dictionary] = [
		_find_foundation_hint(),
		_find_tableau_reveal_hint(),
		_find_waste_to_tableau_hint(),
		_find_tableau_unlock_hint(),
	]
	for hint in candidates:
		if not hint.is_empty():
			return hint

	if can_draw_stock():
		var msg: String = (
			"Compre do monte." if not stock.is_empty() else "Recicle o descarte para o monte."
		)
		return {"action": "draw", "message": msg}

	return {"action": "none", "message": "Nenhuma jogada útil disponível."}


func _find_tableau_reveal_hint() -> Dictionary:
	for col in range(Types.TABLEAU_COUNT):
		var pile: PackedInt32Array = tableau[col]
		if pile.is_empty():
			continue
		var pos: int = face_up_from[col]
		var card_id: int = pile[pos]
		if pos == 0 and CardTypes.rank_of(card_id) == CardTypes.RANK_KING:
			continue
		for target_col in range(Types.TABLEAU_COUNT):
			if target_col == col:
				continue
			if pos == 0 and tableau[target_col].is_empty():
				continue
			if can_move_to_tableau(card_id, target_col):
				var msg: String = (
					"Mova %s para liberar a coluna." % CardTypes.card_label(card_id)
					if pos == 0
					else "Mova %s para revelar uma carta oculta." % CardTypes.card_label(card_id)
				)
				return _build_move_hint(
					Types.Zone.TABLEAU, col, pos, Types.Zone.TABLEAU, target_col, msg
				)
	return {}


func _find_waste_to_tableau_hint() -> Dictionary:
	if waste.is_empty():
		return {}
	var w_pos: int = waste.size() - 1
	var w_card: int = waste[w_pos]
	for target_col in range(Types.TABLEAU_COUNT):
		if can_move_to_tableau(w_card, target_col):
			return _build_move_hint(
				Types.Zone.WASTE,
				0,
				w_pos,
				Types.Zone.TABLEAU,
				target_col,
				"Jogue %s do descarte para a mesa." % CardTypes.card_label(w_card),
			)
	return {}


func _find_tableau_unlock_hint() -> Dictionary:
	for col in range(Types.TABLEAU_COUNT):
		var pile: PackedInt32Array = tableau[col]
		var start_pos: int = face_up_from[col] + 1
		for pos in range(start_pos, pile.size()):
			var exposed_card: int = pile[pos - 1]
			if _find_foundation_for(exposed_card) == -1:
				continue
			var move_card: int = pile[pos]
			for target_col in range(Types.TABLEAU_COUNT):
				if target_col != col and can_move_to_tableau(move_card, target_col):
					return _build_move_hint(
						Types.Zone.TABLEAU,
						col,
						pos,
						Types.Zone.TABLEAU,
						target_col,
						(
							"Mova %s para liberar %s."
							% [CardTypes.card_label(move_card), CardTypes.card_label(exposed_card)]
						),
					)
	return {}


static func _new_instance() -> RefCounted:
	return load("res://games/solitaire/logic/SolitaireSession.gd").new()


func _find_foundation_hint() -> Dictionary:
	if not waste.is_empty():
		var w_pos: int = waste.size() - 1
		var w_card: int = waste[w_pos]
		var wf: int = _find_foundation_for(w_card)
		if wf != -1:
			return _build_move_hint(
				Types.Zone.WASTE,
				0,
				w_pos,
				Types.Zone.FOUNDATION,
				wf,
				"Envie %s para a fundação." % CardTypes.card_label(w_card),
			)
	for col in range(Types.TABLEAU_COUNT):
		var pile: PackedInt32Array = tableau[col]
		if pile.is_empty():
			continue
		var top_pos: int = pile.size() - 1
		var card_id: int = pile[top_pos]
		var tf: int = _find_foundation_for(card_id)
		if tf != -1:
			return _build_move_hint(
				Types.Zone.TABLEAU,
				col,
				top_pos,
				Types.Zone.FOUNDATION,
				tf,
				"Envie %s para a fundação." % CardTypes.card_label(card_id),
			)
	return {}


func _build_move_hint(
	source_zone: int,
	source_index: int,
	card_pos: int,
	target_zone: int,
	target_index: int,
	message: String,
) -> Dictionary:
	return {
		"action": "move",
		"source_zone": source_zone,
		"source_index": source_index,
		"card_pos": card_pos,
		"target_zone": target_zone,
		"target_index": target_index,
		"message": message,
	}


static func _to_int_array(raw: Variant) -> PackedInt32Array:
	var result: PackedInt32Array = PackedInt32Array()
	if raw is PackedInt32Array:
		return (raw as PackedInt32Array).duplicate()
	if raw is Array:
		var arr: Array = raw as Array
		result.resize(arr.size())
		for i in range(arr.size()):
			result[i] = int(arr[i])
	return result


static func _validate_card_conservation(
	s_cards: PackedInt32Array,
	w_cards: PackedInt32Array,
	f_piles: Array[PackedInt32Array],
	t_piles: Array[PackedInt32Array],
	face_up: PackedInt32Array,
) -> bool:
	var seen: PackedByteArray = PackedByteArray()
	seen.resize(Types.TOTAL_CARDS)
	var total: int = 0
	var groups: Array[PackedInt32Array] = [s_cards, w_cards]
	groups.append_array(f_piles)
	groups.append_array(t_piles)
	for pile in groups:
		for card_id in pile:
			if not CardTypes.is_valid_card(card_id) or seen[card_id] != 0:
				return false
			seen[card_id] = 1
			total += 1
	if total != Types.TOTAL_CARDS:
		return false
	for col in range(Types.TABLEAU_COUNT):
		var max_idx: int = t_piles[col].size()
		if (
			face_up[col] < 0
			or (max_idx == 0 and face_up[col] != 0)
			or (max_idx > 0 and face_up[col] >= max_idx)
		):
			return false
	return true

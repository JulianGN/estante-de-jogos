extends RefCounted
## Sessão pura de FreeCell com supermove, undo, dicas, autocompletar e serialização (pack-ready).

const Types = preload("res://games/freecell/logic/FreeCellTypes.gd")
const Generator = preload("res://games/freecell/logic/FreeCellGenerator.gd")

const MAX_SAVED_UNDO: int = 60
const SCORE_TO_FOUNDATION: int = 10
const SCORE_FROM_FOUNDATION: int = -15

var difficulty: CoreTypes.Difficulty = CoreTypes.Difficulty.MEDIUM
var seed_value: int = 1
var free_cell_count: int = Types.FREE_CELL_SLOT_COUNT
var free_cells: PackedInt32Array = PackedInt32Array()
var foundations: Array[PackedInt32Array] = []
var tableau: Array[PackedInt32Array] = []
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
	var diff: CoreTypes.Difficulty = (
		int(deal.get("difficulty", CoreTypes.Difficulty.MEDIUM)) as CoreTypes.Difficulty
	)
	session.set("difficulty", diff)
	session.set("seed_value", int(deal.get("seed", 1)))
	(
		session
		. set(
			"free_cell_count",
			clampi(
				int(deal.get("free_cell_count", Types.free_cell_count_for(diff))),
				1,
				Types.FREE_CELL_SLOT_COUNT,
			),
		)
	)
	session.set("hint_limit", Types.hint_limit_for(diff))

	var new_free_cells: PackedInt32Array = PackedInt32Array()
	new_free_cells.resize(Types.FREE_CELL_SLOT_COUNT)
	new_free_cells.fill(Types.EMPTY_CELL)
	session.set("free_cells", new_free_cells)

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
	return session


func is_free_cell_unlocked(cell_idx: int) -> bool:
	return cell_idx >= 0 and cell_idx < free_cell_count


func get_empty_free_cell_count() -> int:
	var count: int = 0
	for i in range(free_cell_count):
		if i < free_cells.size() and free_cells[i] == Types.EMPTY_CELL:
			count += 1
	return count


func get_empty_tableau_count() -> int:
	var count: int = 0
	for pile in tableau:
		if pile.is_empty():
			count += 1
	return count


func max_supermove_count(target_is_empty_tableau: bool = false) -> int:
	var empty_fc: int = get_empty_free_cell_count()
	var empty_tab: int = get_empty_tableau_count()
	var effective_empty_tab: int = maxi(0, empty_tab - 1) if target_is_empty_tableau else empty_tab
	return (1 + empty_fc) * (1 << mini(effective_empty_tab, 10))


func can_move_to_free_cell(card_id: int, cell_idx: int) -> bool:
	if not CardTypes.is_valid_card(card_id):
		return false
	if not is_free_cell_unlocked(cell_idx):
		return false
	return free_cells[cell_idx] == Types.EMPTY_CELL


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


func can_move_to_tableau(card_id: int, col_idx: int, sequence_len: int = 1) -> bool:
	if not CardTypes.is_valid_card(card_id):
		return false
	if col_idx < 0 or col_idx >= Types.TABLEAU_COUNT or sequence_len <= 0:
		return false
	var pile: PackedInt32Array = tableau[col_idx]
	var is_empty: bool = pile.is_empty()
	if sequence_len > max_supermove_count(is_empty):
		return false
	if is_empty:
		return true
	var top_card: int = pile[pile.size() - 1]
	return (
		CardTypes.is_opposite_color(card_id, top_card)
		and CardTypes.rank_of(card_id) == CardTypes.rank_of(top_card) - 1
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
		if can_move_to_tableau(lead_card, col, moving.size()):
			destinations.append({"zone": Types.Zone.TABLEAU, "index": col})

	if moving.size() == 1:
		for fc in range(free_cell_count):
			if source_zone == Types.Zone.FREE_CELL and source_index == fc:
				continue
			if can_move_to_free_cell(lead_card, fc):
				destinations.append({"zone": Types.Zone.FREE_CELL, "index": fc})

	return destinations


## Diagnostica se uma seleção no tableau é válida ou excede a capacidade de supermove atual.
func diagnose_tableau_selection(col_idx: int, card_pos: int) -> Dictionary:
	if col_idx < 0 or col_idx >= Types.TABLEAU_COUNT:
		return {"status": "invalid", "run_len": 0, "max_move": 0, "message": ""}
	var tpile: PackedInt32Array = tableau[col_idx]
	if tpile.is_empty() or card_pos < 0 or card_pos >= tpile.size():
		return {"status": "invalid", "run_len": 0, "max_move": 0, "message": ""}
	if not _is_valid_alternating_run(tpile, card_pos):
		return {"status": "invalid", "run_len": 0, "max_move": 0, "message": ""}

	var run_len: int = tpile.size() - card_pos
	var max_move: int = max_supermove_count(false)
	if run_len > max_move:
		var msg: String = (
			"Precisa de espaço livre para mover %d cartas (capacidade atual: %d)."
			% [run_len, max_move]
		)
		return {
			"status": "too_large",
			"run_len": run_len,
			"max_move": max_move,
			"message": msg,
		}
	return {"status": "ok", "run_len": run_len, "max_move": max_move, "message": ""}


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
	if target_zone == Types.Zone.FREE_CELL and moving.size() == 1:
		valid = (
			not (source_zone == Types.Zone.FREE_CELL and source_index == target_index)
			and can_move_to_free_cell(moving[0], target_index)
		)
	elif target_zone == Types.Zone.FOUNDATION and moving.size() == 1:
		valid = (
			not (source_zone == Types.Zone.FOUNDATION and source_index == target_index)
			and can_move_to_foundation(moving[0], target_index)
		)
	elif target_zone == Types.Zone.TABLEAU:
		valid = (
			not (source_zone == Types.Zone.TABLEAU and source_index == target_index)
			and can_move_to_tableau(moving[0], target_index, moving.size())
		)
	if not valid:
		return {"moved": false}

	_push_undo_snapshot()
	_remove_from_source(source_zone, source_index, moving.size())
	_append_to_target(target_zone, target_index, moving)

	score = maxi(0, score + _compute_move_score(source_zone, target_zone))
	moves_count += 1
	return {
		"moved": true,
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

	var is_whole_col: bool = source_zone == Types.Zone.TABLEAU and card_pos == 0
	for dest in destinations:
		if int(dest["zone"]) == Types.Zone.TABLEAU:
			var col: int = int(dest["index"])
			if not tableau[col].is_empty():
				return dest

	if not is_whole_col:
		for dest in destinations:
			if int(dest["zone"]) == Types.Zone.TABLEAU:
				return dest

	for dest in destinations:
		if int(dest["zone"]) == Types.Zone.FREE_CELL:
			return dest

	return {}


func is_safe_to_auto_foundation(card_id: int) -> bool:
	if not CardTypes.is_valid_card(card_id):
		return false
	var rank: int = CardTypes.rank_of(card_id)
	if rank <= 2:
		return true
	var opp_color: CardTypes.SuitColor = (
		CardTypes.SuitColor.BLACK
		if CardTypes.color_of(card_id) == CardTypes.SuitColor.RED
		else CardTypes.SuitColor.RED
	)
	var min_opp_rank: int = CardTypes.RANK_KING
	for suit in CardTypes.all_suits():
		if CardTypes.suit_color(suit) == opp_color:
			min_opp_rank = mini(min_opp_rank, _get_foundation_rank_for_suit(suit))
	return min_opp_rank >= rank - 1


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
	for pile in tableau:
		for i in range(pile.size() - 1):
			if CardTypes.rank_of(pile[i]) < CardTypes.rank_of(pile[i + 1]):
				return false
	return true


func next_auto_complete_move() -> Dictionary:
	if not can_auto_complete():
		return {}

	var best_rank: int = CardTypes.RANK_KING + 1
	var best_move: Dictionary = {}

	for fc in range(free_cell_count):
		var card_id: int = free_cells[fc]
		if card_id == Types.EMPTY_CELL:
			continue
		var f_idx: int = _find_foundation_for(card_id)
		if f_idx != -1 and CardTypes.rank_of(card_id) < best_rank:
			best_rank = CardTypes.rank_of(card_id)
			best_move = {
				"action": "move",
				"source_zone": Types.Zone.FREE_CELL,
				"source_index": fc,
				"card_pos": 0,
				"target_zone": Types.Zone.FOUNDATION,
				"target_index": f_idx,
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

	return best_move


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
		"free_cell_count": free_cell_count,
		"free_cells": Array(free_cells),
		"foundations": encoded_foundations,
		"tableau": encoded_tableau,
		"score": score,
		"moves_count": moves_count,
		"elapsed_seconds": elapsed_seconds,
		"hints_used": hints_used,
		"undo_stack": undo_tail,
	}


static func from_dict(data: Dictionary) -> RefCounted:
	if int(data.get("schema_version", 0)) != Types.SAVE_SCHEMA_VERSION:
		return null
	var raw_fc: Variant = data.get("free_cells", [])
	var raw_foundations: Variant = data.get("foundations", [])
	var raw_tableau: Variant = data.get("tableau", [])
	if (
		not raw_fc is Array
		or not raw_foundations is Array
		or not raw_tableau is Array
		or (raw_fc as Array).size() != Types.FREE_CELL_SLOT_COUNT
		or (raw_foundations as Array).size() != Types.FOUNDATION_COUNT
		or (raw_tableau as Array).size() != Types.TABLEAU_COUNT
	):
		return null

	var diff: CoreTypes.Difficulty = (
		int(data.get("difficulty", CoreTypes.Difficulty.MEDIUM)) as CoreTypes.Difficulty
	)
	var fc_count: int = clampi(
		int(data.get("free_cell_count", Types.free_cell_count_for(diff))),
		1,
		Types.FREE_CELL_SLOT_COUNT,
	)

	var parsed_fc: PackedInt32Array = _to_int_array(raw_fc)
	var parsed_foundations: Array[PackedInt32Array] = []
	for entry: Variant in raw_foundations as Array:
		parsed_foundations.append(_to_int_array(entry))
	var parsed_tableau: Array[PackedInt32Array] = []
	for entry: Variant in raw_tableau as Array:
		parsed_tableau.append(_to_int_array(entry))

	if not _validate_card_conservation(parsed_fc, parsed_foundations, parsed_tableau, fc_count):
		return null

	var session: RefCounted = _new_instance()
	session.set("difficulty", diff)
	session.set("seed_value", int(data.get("seed", 1)))
	session.set("free_cell_count", fc_count)
	session.set("hint_limit", Types.hint_limit_for(diff))
	session.set("score", maxi(0, int(data.get("score", 0))))
	session.set("moves_count", maxi(0, int(data.get("moves_count", 0))))
	session.set("elapsed_seconds", maxi(0, int(data.get("elapsed_seconds", 0))))
	session.set("hints_used", maxi(0, int(data.get("hints_used", 0))))
	session.set("free_cells", parsed_fc)
	session.set("foundations", parsed_foundations)
	session.set("tableau", parsed_tableau)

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
	if source_zone == Types.Zone.FREE_CELL:
		if is_free_cell_unlocked(source_index) and card_pos == 0:
			var card_id: int = free_cells[source_index]
			if CardTypes.is_valid_card(card_id):
				result = PackedInt32Array([card_id])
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
	if tpile.is_empty() or card_pos < 0 or card_pos >= tpile.size():
		return PackedInt32Array()
	if not _is_valid_alternating_run(tpile, card_pos):
		return PackedInt32Array()
	var run_len: int = tpile.size() - card_pos
	if run_len > max_supermove_count(false):
		return PackedInt32Array()
	return tpile.slice(card_pos)


func _is_valid_alternating_run(tpile: PackedInt32Array, card_pos: int) -> bool:
	for i in range(card_pos, tpile.size() - 1):
		var upper: int = tpile[i]
		var lower: int = tpile[i + 1]
		if (
			not CardTypes.is_opposite_color(upper, lower)
			or CardTypes.rank_of(upper) != CardTypes.rank_of(lower) + 1
		):
			return false
	return true


func _remove_from_source(source_zone: int, source_index: int, count: int) -> void:
	if source_zone == Types.Zone.FREE_CELL:
		free_cells[source_index] = Types.EMPTY_CELL
	elif source_zone == Types.Zone.FOUNDATION:
		var fpile: PackedInt32Array = foundations[source_index]
		fpile.remove_at(fpile.size() - 1)
		foundations[source_index] = fpile
	elif source_zone == Types.Zone.TABLEAU:
		var tpile: PackedInt32Array = tableau[source_index]
		tpile.resize(tpile.size() - count)
		tableau[source_index] = tpile


func _append_to_target(target_zone: int, target_index: int, moving: PackedInt32Array) -> void:
	if target_zone == Types.Zone.FREE_CELL:
		free_cells[target_index] = moving[0]
	elif target_zone == Types.Zone.FOUNDATION:
		var fpile: PackedInt32Array = foundations[target_index]
		fpile.append(moving[0])
		foundations[target_index] = fpile
	elif target_zone == Types.Zone.TABLEAU:
		var tpile: PackedInt32Array = tableau[target_index]
		for card_id in moving:
			tpile.append(card_id)
		tableau[target_index] = tpile


func _compute_move_score(source_zone: int, target_zone: int) -> int:
	if target_zone == Types.Zone.FOUNDATION and source_zone != Types.Zone.FOUNDATION:
		return SCORE_TO_FOUNDATION
	if source_zone == Types.Zone.FOUNDATION and target_zone != Types.Zone.FOUNDATION:
		return SCORE_FROM_FOUNDATION
	return 0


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
				"free_cells": Array(free_cells),
				"foundations": f_copy,
				"tableau": t_copy,
				"score": score,
				"moves_count": moves_count,
			}
		)
	)


func _restore_snapshot(snap: Dictionary) -> void:
	free_cells = _to_int_array(snap.get("free_cells", []))
	var raw_f: Array = snap.get("foundations", []) as Array
	for i in range(Types.FOUNDATION_COUNT):
		foundations[i] = _to_int_array(raw_f[i]) if i < raw_f.size() else PackedInt32Array()
	var raw_t: Array = snap.get("tableau", []) as Array
	for col in range(Types.TABLEAU_COUNT):
		tableau[col] = _to_int_array(raw_t[col]) if col < raw_t.size() else PackedInt32Array()
	score = maxi(0, int(snap.get("score", 0)))
	moves_count = maxi(0, int(snap.get("moves_count", 0)))


func _get_foundation_rank_for_suit(suit: CardTypes.Suit) -> int:
	for pile in foundations:
		if not pile.is_empty() and CardTypes.suit_of(pile[0]) == suit:
			return CardTypes.rank_of(pile[pile.size() - 1])
	return 0


func _find_foundation_for(card_id: int) -> int:
	for f in range(Types.FOUNDATION_COUNT):
		if can_move_to_foundation(card_id, f):
			return f
	return -1


func _find_empty_free_cell() -> int:
	for fc in range(free_cell_count):
		if free_cells[fc] == Types.EMPTY_CELL:
			return fc
	return -1


func _pick_best_hint() -> Dictionary:
	var candidates: Array[Dictionary] = [
		_find_foundation_hint(true),
		_find_foundation_hint(false),
		_find_unblock_foundation_hint(),
		_find_free_cell_to_tableau_hint(),
		_find_tableau_to_tableau_hint(),
		_find_free_cell_parking_hint(),
	]
	for hint in candidates:
		if not hint.is_empty():
			return hint
	return {"action": "none", "message": "Nenhuma jogada útil encontrada."}


func _find_foundation_hint(safe_only: bool) -> Dictionary:
	for fc in range(free_cell_count):
		var fc_card: int = free_cells[fc]
		if fc_card == Types.EMPTY_CELL:
			continue
		if safe_only and not is_safe_to_auto_foundation(fc_card):
			continue
		var f_idx: int = _find_foundation_for(fc_card)
		if f_idx != -1:
			return _build_move_hint(
				Types.Zone.FREE_CELL,
				fc,
				0,
				Types.Zone.FOUNDATION,
				f_idx,
				"Envie %s para a fundação." % CardTypes.card_label(fc_card),
			)
	for col in range(Types.TABLEAU_COUNT):
		var pile: PackedInt32Array = tableau[col]
		if pile.is_empty():
			continue
		var top_pos: int = pile.size() - 1
		var card_id: int = pile[top_pos]
		if safe_only and not is_safe_to_auto_foundation(card_id):
			continue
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


func _find_unblock_foundation_hint() -> Dictionary:
	var empty_fc: int = _find_empty_free_cell()
	for col in range(Types.TABLEAU_COUNT):
		var pile: PackedInt32Array = tableau[col]
		if pile.size() < 2:
			continue
		var top_pos: int = pile.size() - 1
		var exposed: int = pile[top_pos - 1]
		if _find_foundation_for(exposed) == -1:
			continue
		var blocker: int = pile[top_pos]
		for dst_col in range(Types.TABLEAU_COUNT):
			if dst_col != col and can_move_to_tableau(blocker, dst_col, 1):
				return _build_move_hint(
					Types.Zone.TABLEAU,
					col,
					top_pos,
					Types.Zone.TABLEAU,
					dst_col,
					(
						"Mova %s para liberar %s."
						% [CardTypes.card_label(blocker), CardTypes.card_label(exposed)]
					),
				)
		if empty_fc != -1:
			return _build_move_hint(
				Types.Zone.TABLEAU,
				col,
				top_pos,
				Types.Zone.FREE_CELL,
				empty_fc,
				(
					"Use a célula livre para %s e libere %s."
					% [CardTypes.card_label(blocker), CardTypes.card_label(exposed)]
				),
			)
	return {}


func _find_free_cell_to_tableau_hint() -> Dictionary:
	for fc in range(free_cell_count):
		var card_id: int = free_cells[fc]
		if card_id == Types.EMPTY_CELL:
			continue
		for col in range(Types.TABLEAU_COUNT):
			if not tableau[col].is_empty() and can_move_to_tableau(card_id, col, 1):
				return _build_move_hint(
					Types.Zone.FREE_CELL,
					fc,
					0,
					Types.Zone.TABLEAU,
					col,
					"Volte %s da célula livre para a mesa." % CardTypes.card_label(card_id),
				)
	return {}


func _find_tableau_to_tableau_hint() -> Dictionary:
	for col in range(Types.TABLEAU_COUNT):
		var pile: PackedInt32Array = tableau[col]
		if pile.is_empty():
			continue
		for pos in range(pile.size()):
			var slice: PackedInt32Array = _extract_tableau_slice(col, pos)
			if slice.is_empty():
				continue
			if pos > 0:
				var prev_card: int = pile[pos - 1]
				if (
					CardTypes.is_opposite_color(prev_card, slice[0])
					and CardTypes.rank_of(prev_card) == CardTypes.rank_of(slice[0]) + 1
				):
					continue
			for dst_col in range(Types.TABLEAU_COUNT):
				if dst_col == col:
					continue
				if pos == 0 and tableau[dst_col].is_empty():
					continue
				if not tableau[dst_col].is_empty():
					if can_move_to_tableau(slice[0], dst_col, slice.size()):
						return _build_move_hint(
							Types.Zone.TABLEAU,
							col,
							pos,
							Types.Zone.TABLEAU,
							dst_col,
							(
								"Agrupe %s na coluna %d."
								% [CardTypes.card_label(slice[0]), dst_col + 1]
							),
						)
	return {}


func _find_free_cell_parking_hint() -> Dictionary:
	var empty_fc: int = _find_empty_free_cell()
	if empty_fc == -1:
		return {}
	for col in range(Types.TABLEAU_COUNT):
		var pile: PackedInt32Array = tableau[col]
		if pile.size() < 2:
			continue
		var top_pos: int = pile.size() - 1
		var blocker: int = pile[top_pos]
		var under: int = pile[top_pos - 1]
		if CardTypes.rank_of(under) < CardTypes.rank_of(blocker):
			return _build_move_hint(
				Types.Zone.TABLEAU,
				col,
				top_pos,
				Types.Zone.FREE_CELL,
				empty_fc,
				(
					"Coloque %s em uma célula livre para acessar %s."
					% [CardTypes.card_label(blocker), CardTypes.card_label(under)]
				),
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


static func _new_instance() -> RefCounted:
	return load("res://games/freecell/logic/FreeCellSession.gd").new()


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
	fc_cards: PackedInt32Array,
	f_piles: Array[PackedInt32Array],
	t_piles: Array[PackedInt32Array],
	fc_count: int,
) -> bool:
	for i in range(Types.FREE_CELL_SLOT_COUNT):
		if i >= fc_count and fc_cards[i] != Types.EMPTY_CELL:
			return false
	var seen: PackedByteArray = PackedByteArray()
	seen.resize(Types.TOTAL_CARDS)
	var total: int = 0
	for card_id in fc_cards:
		if card_id == Types.EMPTY_CELL:
			continue
		if not CardTypes.is_valid_card(card_id) or seen[card_id] != 0:
			return false
		seen[card_id] = 1
		total += 1
	var groups: Array[PackedInt32Array] = []
	groups.append_array(f_piles)
	groups.append_array(t_piles)
	for pile in groups:
		for card_id in pile:
			if not CardTypes.is_valid_card(card_id) or seen[card_id] != 0:
				return false
			seen[card_id] = 1
			total += 1
	return total == Types.TOTAL_CARDS

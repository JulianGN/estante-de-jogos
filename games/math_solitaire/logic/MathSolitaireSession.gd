extends RefCounted
## Domínio rico da sessão de Math Solitaire com validação centralizada e undo (pack-ready).

const Types = preload("res://games/math_solitaire/logic/MathSolitaireTypes.gd")
const Generator = preload("res://games/math_solitaire/logic/MathSolitaireGenerator.gd")
const Solver = preload("res://games/math_solitaire/logic/MathSolitaireSolver.gd")

const SCORE_FOUNDATION_EQ: int = 15
const SCORE_ANSWER_OPEN: int = 10
const SCORE_GROUP_COMPLETE: int = 50
const SCORE_FLIP_CARD: int = 5

var difficulty: CoreTypes.Difficulty = CoreTypes.Difficulty.MEDIUM
var seed_value: int = 1
var group_count: int = 7
var equations_per_group: int = 4
var foundation_slot_count: int = 3
var move_limit: int = 0
var cards_by_id: Dictionary = {}
var foundations: Array = []
var completed_targets: PackedInt32Array = PackedInt32Array()
var tableau: Array[PackedInt32Array] = []
var face_up_from: PackedInt32Array = PackedInt32Array()
var stock: PackedInt32Array = PackedInt32Array()
var waste: PackedInt32Array = PackedInt32Array()
var moves_count: int = 0
var score: int = 0
var elapsed_seconds: int = 0
var hints_used: int = 0
var won: bool = false
var lost: bool = false

var _undo_stack: Array[Dictionary] = []


static func _new_instance() -> RefCounted:
	var script_res: GDScript = load("res://games/math_solitaire/logic/MathSolitaireSession.gd")
	return script_res.new() as RefCounted


static func create(
	p_difficulty: CoreTypes.Difficulty = CoreTypes.Difficulty.MEDIUM,
	p_seed: int = 1,
) -> RefCounted:
	var session: RefCounted = _new_instance()
	var profile: Dictionary = Types.get_profile(p_difficulty)
	var deal: Dictionary = Generator.generate_deal(p_difficulty, p_seed)

	session.set("difficulty", p_difficulty)
	session.set("seed_value", int(deal["seed_value"]))
	session.set("group_count", int(profile["group_count"]))
	session.set("equations_per_group", int(profile["equations_per_group"]))
	session.set("foundation_slot_count", int(profile["foundation_slots"]))
	session.set("move_limit", int(profile["move_limit"]))
	session.set("cards_by_id", (deal["cards_by_id"] as Dictionary).duplicate(true))

	var empty_f: Array = []
	for _i in range(int(profile["foundation_slots"])):
		empty_f.append({})
	session.set("foundations", empty_f)
	session.set("tableau", deal["tableau"])
	session.set("face_up_from", (deal["face_up_from"] as PackedInt32Array).duplicate())
	session.set("stock", (deal["stock"] as PackedInt32Array).duplicate())
	return session


static func from_dict(data: Dictionary) -> RefCounted:
	if data.is_empty():
		return null
	var session: RefCounted = _new_instance()
	if not bool(session.call("_restore_from_dict", data)):
		return null
	return session


func is_won() -> bool:
	return won


func is_lost() -> bool:
	return lost


func is_game_over() -> bool:
	return won or lost


func has_progress() -> bool:
	return moves_count > 0


func get_moves_remaining() -> int:
	if move_limit <= 0:
		return -1
	return maxi(0, move_limit - moves_count)


func get_hints_remaining() -> int:
	var max_hints: int = int(Types.get_profile(difficulty)["max_hints"])
	if max_hints < 0:
		return -1
	return maxi(0, max_hints - hints_used)


func get_remaining_cards_count() -> int:
	var total: int = stock.size() + waste.size()
	for pile in tableau:
		total += pile.size()
	for slot_var: Variant in foundations:
		var slot: Dictionary = slot_var as Dictionary
		if not slot.is_empty():
			total += 1 + (slot["equation_ids"] as PackedInt32Array).size()
	return total


func can_undo() -> bool:
	return not is_game_over() and not _undo_stack.is_empty()


func can_pick_tableau_stack(col_idx: int, card_pos: int) -> bool:
	if col_idx < 0 or col_idx >= tableau.size():
		return false
	var pile: PackedInt32Array = tableau[col_idx]
	if card_pos < face_up_from[col_idx] or card_pos < 0 or card_pos >= pile.size():
		return false
	var lead: Dictionary = cards_by_id[pile[card_pos]] as Dictionary
	var lead_val: int = int(lead["value"])
	for i in range(card_pos + 1, pile.size()):
		var cur: Dictionary = cards_by_id[pile[i]] as Dictionary
		if int(cur["kind"]) == Types.CardKind.ANSWER or int(cur["value"]) != lead_val:
			return false
	return true


func validate_move(
	src_zone: int,
	src_idx: int,
	card_pos: int,
	dst_zone: int,
	dst_idx: int,
) -> Dictionary:
	if is_game_over():
		return _invalid("Partida encerrada.")
	var cards: PackedInt32Array = _extract_source_cards(src_zone, src_idx, card_pos)
	if cards.is_empty():
		return _invalid("Seleção inválida.")
	if src_zone == dst_zone and src_idx == dst_idx:
		return _invalid("Mesmo destino.")

	if dst_zone == Types.Zone.FOUNDATION:
		return _validate_foundation_target(cards, dst_idx)
	if dst_zone == Types.Zone.TABLEAU:
		return _validate_tableau_target(cards, dst_idx)
	return _invalid("Destino inválido.")


func move_cards(
	src_zone: int,
	src_idx: int,
	card_pos: int,
	dst_zone: int,
	dst_idx: int,
) -> Dictionary:
	var validation: Dictionary = validate_move(src_zone, src_idx, card_pos, dst_zone, dst_idx)
	if not bool(validation.get("valid", false)):
		return {
			"moved": false,
			"reason": str(validation.get("reason", "")),
			"moved_cards": PackedInt32Array(),
			"completed_group": false,
			"completed_value": 0,
		}

	_push_undo()
	var moved_cards: PackedInt32Array = validation["cards"] as PackedInt32Array
	_remove_source_cards(src_zone, src_idx, moved_cards.size())
	var flipped: bool = _reveal_top_if_needed(src_zone, src_idx)
	if flipped:
		score += SCORE_FLIP_CARD

	var completed_group: bool = false
	var completed_value: int = 0
	if dst_zone == Types.Zone.FOUNDATION:
		var apply_res: Dictionary = _apply_to_foundation(moved_cards, dst_idx)
		completed_group = bool(apply_res["completed_group"])
		completed_value = int(apply_res["completed_value"])
	else:
		_apply_to_tableau(moved_cards, dst_idx)

	moves_count += 1
	_check_end_conditions()
	return {
		"moved": true,
		"reason": "",
		"moved_cards": moved_cards,
		"completed_group": completed_group,
		"completed_value": completed_value,
	}


func draw_or_recycle_stock() -> Dictionary:
	if is_game_over():
		return {"action": "none", "card_id": -1}
	if not stock.is_empty():
		_push_undo()
		var last_idx: int = stock.size() - 1
		var drawn_id: int = stock[last_idx]
		stock.resize(last_idx)
		waste.append(drawn_id)
		moves_count += 1
		_check_end_conditions()
		return {"action": "draw", "card_id": drawn_id}

	if not waste.is_empty():
		_push_undo()
		var recycled: PackedInt32Array = PackedInt32Array()
		for i in range(waste.size() - 1, -1, -1):
			recycled.append(waste[i])
		stock = recycled
		waste = PackedInt32Array()
		moves_count += 1
		_check_end_conditions()
		return {"action": "recycle", "card_id": -1}

	return {"action": "none", "card_id": -1}


func find_quick_move(src_zone: int, src_idx: int, card_pos: int) -> Dictionary:
	var cards: PackedInt32Array = _extract_source_cards(src_zone, src_idx, card_pos)
	if cards.is_empty():
		return {}
	var lead: Dictionary = cards_by_id[cards[0]] as Dictionary
	if int(lead["kind"]) != Types.CardKind.ANSWER:
		return {}
	for f_idx in range(foundations.size()):
		if (foundations[f_idx] as Dictionary).is_empty():
			return {"zone": Types.Zone.FOUNDATION, "index": f_idx}
	return {}


func undo() -> bool:
	if not can_undo():
		return false
	var snap: Dictionary = _undo_stack.pop_back() as Dictionary
	_restore_snapshot(snap)
	return true


func request_hint() -> Dictionary:
	if is_game_over():
		return {"action": "none", "message": "Partida encerrada."}
	var rem: int = get_hints_remaining()
	if rem == 0:
		return {"action": "none", "message": "Sem dicas restantes nesta dificuldade."}
	var hint: Dictionary = Solver.find_best_hint(self)
	if str(hint.get("action", "none")) != "none":
		hints_used += 1
	return hint


func peek_hint() -> Dictionary:
	if is_game_over():
		return {"action": "none", "message": "Partida encerrada."}
	return Solver.find_best_hint(self)


func can_auto_complete() -> bool:
	return Solver.can_auto_complete(self)


func step_auto_complete() -> Dictionary:
	return Solver.next_auto_step(self)


func to_dict() -> Dictionary:
	var f_out: Array = []
	for slot_var: Variant in foundations:
		var slot: Dictionary = slot_var as Dictionary
		if slot.is_empty():
			f_out.append({})
		else:
			(
				f_out
				. append(
					{
						"target_value": int(slot["target_value"]),
						"answer_id": int(slot["answer_id"]),
						"equation_ids": Array(slot["equation_ids"] as PackedInt32Array),
					}
				)
			)
	var t_out: Array = []
	for pile in tableau:
		t_out.append(Array(pile))
	return {
		"difficulty": CoreTypes.difficulty_to_key(difficulty),
		"seed_value": seed_value,
		"group_count": group_count,
		"equations_per_group": equations_per_group,
		"foundation_slot_count": foundation_slot_count,
		"move_limit": move_limit,
		"cards_by_id": cards_by_id.duplicate(true),
		"foundations": f_out,
		"completed_targets": Array(completed_targets),
		"tableau": t_out,
		"face_up_from": Array(face_up_from),
		"stock": Array(stock),
		"waste": Array(waste),
		"moves_count": moves_count,
		"score": score,
		"elapsed_seconds": elapsed_seconds,
		"hints_used": hints_used,
		"won": won,
		"lost": lost,
	}


func _restore_from_dict(data: Dictionary) -> bool:
	if not data.has("cards_by_id") or not data.has("tableau") or not data.has("foundations"):
		return false
	difficulty = CoreTypes.difficulty_from_key(str(data.get("difficulty", "medium")))
	seed_value = int(data.get("seed_value", 1))
	group_count = int(data.get("group_count", 7))
	equations_per_group = int(data.get("equations_per_group", 4))
	foundation_slot_count = int(data.get("foundation_slot_count", 3))
	move_limit = int(data.get("move_limit", 0))
	moves_count = maxi(0, int(data.get("moves_count", 0)))
	score = maxi(0, int(data.get("score", 0)))
	elapsed_seconds = maxi(0, int(data.get("elapsed_seconds", 0)))
	hints_used = maxi(0, int(data.get("hints_used", 0)))
	won = bool(data.get("won", false))
	lost = bool(data.get("lost", false))

	var raw_cards: Dictionary = data["cards_by_id"] as Dictionary
	cards_by_id = {}
	for k_var: Variant in raw_cards.keys():
		var card_val: Variant = raw_cards[k_var]
		if not Types.is_valid_card_dict(card_val):
			return false
		var cid: int = int(k_var)
		cards_by_id[cid] = (card_val as Dictionary).duplicate(true)

	foundations = []
	for slot_var: Variant in data["foundations"] as Array:
		var s_dict: Dictionary = slot_var as Dictionary
		if s_dict.is_empty():
			foundations.append({})
		else:
			(
				foundations
				. append(
					{
						"target_value": int(s_dict["target_value"]),
						"answer_id": int(s_dict["answer_id"]),
						"equation_ids": _to_packed_int32(s_dict["equation_ids"]),
					}
				)
			)

	completed_targets = _to_packed_int32(data.get("completed_targets", []))
	tableau = []
	for pile_var: Variant in data["tableau"] as Array:
		tableau.append(_to_packed_int32(pile_var))
	face_up_from = _to_packed_int32(data.get("face_up_from", []))
	stock = _to_packed_int32(data.get("stock", []))
	waste = _to_packed_int32(data.get("waste", []))
	_undo_stack.clear()
	return tableau.size() == Types.TABLEAU_COUNT and foundations.size() == foundation_slot_count


func _extract_source_cards(src_zone: int, src_idx: int, card_pos: int) -> PackedInt32Array:
	var out: PackedInt32Array = PackedInt32Array()
	if src_zone == Types.Zone.WASTE:
		if not waste.is_empty() and card_pos == waste.size() - 1:
			out.append(waste[waste.size() - 1])
		return out
	if src_zone == Types.Zone.TABLEAU:
		if not can_pick_tableau_stack(src_idx, card_pos):
			return out
		var pile: PackedInt32Array = tableau[src_idx]
		for i in range(card_pos, pile.size()):
			out.append(pile[i])
		return out
	return out


func _validate_foundation_target(cards: PackedInt32Array, dst_idx: int) -> Dictionary:
	if dst_idx < 0 or dst_idx >= foundations.size():
		return _invalid("Bandeja inválida.")
	var slot: Dictionary = foundations[dst_idx] as Dictionary
	var lead: Dictionary = cards_by_id[cards[0]] as Dictionary
	var lead_kind: int = int(lead["kind"])
	var lead_val: int = int(lead["value"])

	if slot.is_empty():
		if lead_kind != Types.CardKind.ANSWER:
			return _invalid("open_requires_answer")
		return {"valid": true, "reason": "", "cards": cards}

	if lead_kind == Types.CardKind.ANSWER:
		return _invalid("slot_occupied")
	if lead_val != int(slot["target_value"]):
		return _invalid("math_mismatch")
	return {"valid": true, "reason": "", "cards": cards}


func _validate_tableau_target(cards: PackedInt32Array, dst_idx: int) -> Dictionary:
	if dst_idx < 0 or dst_idx >= tableau.size():
		return _invalid("Coluna inválida.")
	var pile: PackedInt32Array = tableau[dst_idx]
	if pile.is_empty():
		return {"valid": true, "reason": "", "cards": cards}
	var lead: Dictionary = cards_by_id[cards[0]] as Dictionary
	if int(lead["kind"]) == Types.CardKind.ANSWER:
		return _invalid("answer_on_card")
	var top_card: Dictionary = cards_by_id[pile[pile.size() - 1]] as Dictionary
	if int(lead["value"]) != int(top_card["value"]):
		return _invalid("math_mismatch")
	return {"valid": true, "reason": "", "cards": cards}


func _remove_source_cards(src_zone: int, src_idx: int, count: int) -> void:
	if src_zone == Types.Zone.WASTE:
		waste.resize(maxi(0, waste.size() - count))
	elif src_zone == Types.Zone.TABLEAU:
		var pile: PackedInt32Array = tableau[src_idx]
		pile.resize(maxi(0, pile.size() - count))
		tableau[src_idx] = pile


func _reveal_top_if_needed(src_zone: int, src_idx: int) -> bool:
	if src_zone != Types.Zone.TABLEAU:
		return false
	var pile: PackedInt32Array = tableau[src_idx]
	if pile.is_empty():
		face_up_from[src_idx] = 0
		return false
	if face_up_from[src_idx] >= pile.size():
		face_up_from[src_idx] = pile.size() - 1
		return true
	return false


func _apply_to_foundation(cards: PackedInt32Array, dst_idx: int) -> Dictionary:
	var slot: Dictionary = foundations[dst_idx] as Dictionary
	var eq_added: int = 0
	if slot.is_empty():
		var ans_id: int = cards[0]
		var target_val: int = int((cards_by_id[ans_id] as Dictionary)["value"])
		var eq_ids: PackedInt32Array = PackedInt32Array()
		for i in range(1, cards.size()):
			eq_ids.append(cards[i])
			eq_added += 1
		slot = {
			"target_value": target_val,
			"answer_id": ans_id,
			"equation_ids": eq_ids,
		}
		foundations[dst_idx] = slot
		score += SCORE_ANSWER_OPEN + eq_added * SCORE_FOUNDATION_EQ
	else:
		var cur_ids: PackedInt32Array = slot["equation_ids"] as PackedInt32Array
		for cid in cards:
			cur_ids.append(cid)
			eq_added += 1
		slot["equation_ids"] = cur_ids
		foundations[dst_idx] = slot
		score += eq_added * SCORE_FOUNDATION_EQ

	var final_ids: PackedInt32Array = slot["equation_ids"] as PackedInt32Array
	if final_ids.size() >= equations_per_group:
		var done_val: int = int(slot["target_value"])
		completed_targets.append(done_val)
		foundations[dst_idx] = {}
		score += SCORE_GROUP_COMPLETE
		return {"completed_group": true, "completed_value": done_val}
	return {"completed_group": false, "completed_value": 0}


func _apply_to_tableau(cards: PackedInt32Array, dst_idx: int) -> void:
	var pile: PackedInt32Array = tableau[dst_idx]
	var was_empty: bool = pile.is_empty()
	for cid in cards:
		pile.append(cid)
	tableau[dst_idx] = pile
	if was_empty:
		face_up_from[dst_idx] = 0


func _check_end_conditions() -> void:
	if completed_targets.size() >= group_count:
		won = true
		lost = false
		return
	if move_limit > 0 and moves_count >= move_limit:
		lost = true


func _push_undo() -> void:
	var f_snap: Array = []
	for slot_var: Variant in foundations:
		var slot: Dictionary = slot_var as Dictionary
		if slot.is_empty():
			f_snap.append({})
		else:
			(
				f_snap
				. append(
					{
						"target_value": int(slot["target_value"]),
						"answer_id": int(slot["answer_id"]),
						"equation_ids": (slot["equation_ids"] as PackedInt32Array).duplicate(),
					}
				)
			)
	var t_snap: Array[PackedInt32Array] = []
	for pile in tableau:
		t_snap.append(pile.duplicate())
	(
		_undo_stack
		. append(
			{
				"foundations": f_snap,
				"completed_targets": completed_targets.duplicate(),
				"tableau": t_snap,
				"face_up_from": face_up_from.duplicate(),
				"stock": stock.duplicate(),
				"waste": waste.duplicate(),
				"moves_count": moves_count,
				"score": score,
				"won": won,
				"lost": lost,
			}
		)
	)


func _restore_snapshot(snap: Dictionary) -> void:
	foundations = snap["foundations"] as Array
	completed_targets = snap["completed_targets"] as PackedInt32Array
	tableau = snap["tableau"] as Array[PackedInt32Array]
	face_up_from = snap["face_up_from"] as PackedInt32Array
	stock = snap["stock"] as PackedInt32Array
	waste = snap["waste"] as PackedInt32Array
	moves_count = int(snap["moves_count"])
	score = int(snap["score"])
	won = bool(snap["won"])
	lost = bool(snap["lost"])


static func _to_packed_int32(raw: Variant) -> PackedInt32Array:
	var out: PackedInt32Array = PackedInt32Array()
	if raw is PackedInt32Array:
		return (raw as PackedInt32Array).duplicate()
	if raw is Array:
		for item: Variant in raw as Array:
			out.append(int(item))
	return out


static func _invalid(reason: String) -> Dictionary:
	return {"valid": false, "reason": reason, "cards": PackedInt32Array()}

extends RefCounted
## Resolvedor dedutivo e gerador de dicas explicadas do Math Solitaire (pack-ready).

const Types = preload("res://games/math_solitaire/logic/MathSolitaireTypes.gd")


static func find_best_hint(session: RefCounted) -> Dictionary:
	if session == null or bool(session.call("is_game_over")):
		return _empty_hint("Partida encerrada.")

	var eq_hint: Dictionary = _find_equation_to_foundation(session)
	if not eq_hint.is_empty():
		return eq_hint

	var ans_hint: Dictionary = _find_answer_to_foundation(session)
	if not ans_hint.is_empty():
		return ans_hint

	var stack_hint: Dictionary = _find_tableau_stack_move(session)
	if not stack_hint.is_empty():
		return stack_hint

	var empty_col_hint: Dictionary = _find_empty_column_uncover_move(session)
	if not empty_col_hint.is_empty():
		return empty_col_hint

	var waste_hint: Dictionary = _find_waste_to_tableau_move(session)
	if not waste_hint.is_empty():
		return waste_hint

	return _find_stock_or_recycle_hint(session)


static func can_auto_complete(session: RefCounted) -> bool:
	if session == null or bool(session.call("is_game_over")):
		return false
	var tableau: Array = session.get("tableau") as Array
	var face_up_from: PackedInt32Array = session.get("face_up_from") as PackedInt32Array
	var cards_by_id: Dictionary = session.get("cards_by_id") as Dictionary
	for col in range(tableau.size()):
		var pile: PackedInt32Array = tableau[col] as PackedInt32Array
		if pile.is_empty():
			continue
		if face_up_from[col] > 0:
			return false
		if _has_buried_answer(pile, cards_by_id):
			return false
	return true


static func next_auto_step(session: RefCounted) -> Dictionary:
	if not can_auto_complete(session):
		return _empty_hint("")
	var eq_hint: Dictionary = _find_equation_to_foundation(session)
	if not eq_hint.is_empty():
		return eq_hint
	var ans_hint: Dictionary = _find_answer_to_foundation(session)
	if not ans_hint.is_empty():
		return ans_hint
	return _find_stock_or_recycle_hint(session)


static func simulate_solve(session: RefCounted, max_steps: int = 140) -> Dictionary:
	if session == null:
		return {"solved": false, "moves": 0}
	var session_script: Script = session.get_script() as Script
	if session_script == null:
		return {"solved": false, "moves": 0}
	var clone: RefCounted = session_script.call("from_dict", session.call("to_dict")) as RefCounted
	if clone == null:
		return {"solved": false, "moves": 0}

	var visited: Dictionary = {}
	var step: int = 0
	var idle_draws: int = 0
	while step < max_steps and not bool(clone.call("is_won")):
		var sig: String = _state_signature(clone)
		var hint: Dictionary = find_best_hint(clone)
		var action: String = str(hint.get("action", "none"))
		if action == "move" and not visited.has(sig):
			visited[sig] = true
			var move_res: Dictionary = (
				(
					clone
					. call(
						"move_cards",
						int(hint["source_zone"]),
						int(hint["source_index"]),
						int(hint["card_pos"]),
						int(hint["target_zone"]),
						int(hint["target_index"]),
					)
				)
				as Dictionary
			)
			if bool(move_res.get("moved", false)):
				step += 1
				idle_draws = 0
				continue

		var fallback: Dictionary = _try_cycle_breaker_move(clone, visited)
		if not fallback.is_empty():
			step += 1
			idle_draws = 0
			continue

		var draw_res: Dictionary = clone.call("draw_or_recycle_stock") as Dictionary
		if str(draw_res.get("action", "none")) == "none":
			break
		step += 1
		idle_draws += 1
		if idle_draws > _max_idle_draws(clone):
			break

	return {"solved": bool(clone.call("is_won")), "moves": step}


static func _try_cycle_breaker_move(session: RefCounted, visited: Dictionary) -> Dictionary:
	var stock: PackedInt32Array = session.get("stock") as PackedInt32Array
	var waste: PackedInt32Array = session.get("waste") as PackedInt32Array
	if not stock.is_empty() or not waste.is_empty():
		var eq_move: Dictionary = _find_equation_to_foundation(session)
		if not eq_move.is_empty():
			var res: Dictionary = _exec_hint(session, eq_move)
			if bool(res.get("moved", false)):
				return eq_move
		var ans_move: Dictionary = _find_answer_to_foundation(session)
		if not ans_move.is_empty():
			var res_a: Dictionary = _exec_hint(session, ans_move)
			if bool(res_a.get("moved", false)):
				return ans_move
	var tableau: Array = session.get("tableau") as Array
	var cards_by_id: Dictionary = session.get("cards_by_id") as Dictionary
	var face_up_from: PackedInt32Array = session.get("face_up_from") as PackedInt32Array
	for col in range(tableau.size()):
		var pile: PackedInt32Array = tableau[col] as PackedInt32Array
		if pile.is_empty():
			continue
		var empty_col: int = _first_empty_tableau_col(tableau)
		if empty_col >= 0 and face_up_from[col] > 0:
			var top_pos: int = pile.size() - 1
			var pos: int = _highest_same_value_eq_pos(pile, face_up_from[col], cards_by_id)
			if pos >= 0 and pos <= top_pos:
				var sig: String = "brk_%s_%d_%d" % [_state_signature(session), col, pos]
				if not visited.has(sig):
					visited[sig] = true
					var mv: Dictionary = _move_hint(
						Types.Zone.TABLEAU, col, pos, Types.Zone.TABLEAU, empty_col, ""
					)
					if bool(_exec_hint(session, mv).get("moved", false)):
						return mv
	return {}


static func _exec_hint(session: RefCounted, hint: Dictionary) -> Dictionary:
	return (
		(
			session
			. call(
				"move_cards",
				int(hint["source_zone"]),
				int(hint["source_index"]),
				int(hint["card_pos"]),
				int(hint["target_zone"]),
				int(hint["target_index"]),
			)
		)
		as Dictionary
	)


static func _find_equation_to_foundation(session: RefCounted) -> Dictionary:
	var foundations: Array = session.get("foundations") as Array
	var cards_by_id: Dictionary = session.get("cards_by_id") as Dictionary
	var eq_per_group: int = int(session.get("equations_per_group"))
	var tableau: Array = session.get("tableau") as Array
	var face_up_from: PackedInt32Array = session.get("face_up_from") as PackedInt32Array
	var waste: PackedInt32Array = session.get("waste") as PackedInt32Array

	var best: Dictionary = {}
	var best_score: int = -1

	for f_idx in range(foundations.size()):
		var slot: Dictionary = foundations[f_idx] as Dictionary
		if slot.is_empty():
			continue
		var target_val: int = int(slot["target_value"])
		var cur_count: int = (slot["equation_ids"] as PackedInt32Array).size()

		for col in range(tableau.size()):
			var pile: PackedInt32Array = tableau[col] as PackedInt32Array
			if pile.is_empty():
				continue
			var pick_pos: int = _lowest_matching_eq_pos(
				pile, face_up_from[col], target_val, cards_by_id
			)
			if pick_pos < 0:
				continue
			var valid: Dictionary = (
				(
					session
					. call(
						"validate_move",
						Types.Zone.TABLEAU,
						col,
						pick_pos,
						Types.Zone.FOUNDATION,
						f_idx,
					)
				)
				as Dictionary
			)
			if not bool(valid.get("valid", false)):
				continue
			var moved_len: int = (valid["cards"] as PackedInt32Array).size()
			var will_complete: bool = cur_count + moved_len >= eq_per_group
			var reveals_hidden: bool = pick_pos > 0 and pick_pos == face_up_from[col]
			var score: int = (
				(1000 if will_complete else 0)
				+ (200 if reveals_hidden else 0)
				+ cur_count * 20
				+ moved_len * 10
			)
			if score > best_score:
				best_score = score
				var lead_card: Dictionary = cards_by_id[pile[pick_pos]] as Dictionary
				var msg: String = (
					(
						"Leve %s para a bandeja %d (completa o grupo)."
						% [str(lead_card["expression"]), target_val]
					)
					if will_complete
					else ("Leve %s para a bandeja %d." % [str(lead_card["expression"]), target_val])
				)
				best = _move_hint(
					Types.Zone.TABLEAU, col, pick_pos, Types.Zone.FOUNDATION, f_idx, msg
				)

		if not waste.is_empty():
			var w_pos: int = waste.size() - 1
			var w_card: Dictionary = cards_by_id[waste[w_pos]] as Dictionary
			if (
				int(w_card["kind"]) == Types.CardKind.EQUATION
				and int(w_card["value"]) == target_val
			):
				var w_valid: Dictionary = (
					(
						session
						. call(
							"validate_move",
							Types.Zone.WASTE,
							0,
							w_pos,
							Types.Zone.FOUNDATION,
							f_idx,
						)
					)
					as Dictionary
				)
				if bool(w_valid.get("valid", false)):
					var will_complete_w: bool = cur_count + 1 >= eq_per_group
					var w_score: int = (1000 if will_complete_w else 0) + 100 + cur_count * 20
					if w_score > best_score:
						best_score = w_score
						var w_msg: String = (
							"Mova %s do descarte para a bandeja %d."
							% [str(w_card["expression"]), target_val]
						)
						best = _move_hint(
							Types.Zone.WASTE, 0, w_pos, Types.Zone.FOUNDATION, f_idx, w_msg
						)

	return best


static func _find_answer_to_foundation(session: RefCounted) -> Dictionary:
	var foundations: Array = session.get("foundations") as Array
	var empty_slot: int = -1
	for f_idx in range(foundations.size()):
		if (foundations[f_idx] as Dictionary).is_empty():
			empty_slot = f_idx
			break
	if empty_slot < 0:
		return {}

	var cards_by_id: Dictionary = session.get("cards_by_id") as Dictionary
	var tableau: Array = session.get("tableau") as Array
	var face_up_from: PackedInt32Array = session.get("face_up_from") as PackedInt32Array
	var waste: PackedInt32Array = session.get("waste") as PackedInt32Array

	var best: Dictionary = {}
	var best_score: int = -1

	for col in range(tableau.size()):
		var pile: PackedInt32Array = tableau[col] as PackedInt32Array
		if pile.is_empty():
			continue
		for pos in range(face_up_from[col], pile.size()):
			var card: Dictionary = cards_by_id[pile[pos]] as Dictionary
			if int(card["kind"]) != Types.CardKind.ANSWER:
				continue
			var valid: Dictionary = (
				(
					session
					. call(
						"validate_move",
						Types.Zone.TABLEAU,
						col,
						pos,
						Types.Zone.FOUNDATION,
						empty_slot,
					)
				)
				as Dictionary
			)
			if not bool(valid.get("valid", false)):
				continue
			var target_val: int = int(card["value"])
			var reveals_hidden: bool = pos > 0 and pos == face_up_from[col]
			var visible_matches: int = _count_accessible_equations(session, target_val)
			var score: int = (
				(300 if reveals_hidden else 0) + visible_matches * 40 + (pile.size() - pos) * 15
			)
			if score > best_score:
				best_score = score
				var msg: String = (
					"Abra uma bandeja vazia com a carta de categoria %d (Coluna %d)."
					% [target_val, col + 1]
				)
				best = _move_hint(
					Types.Zone.TABLEAU, col, pos, Types.Zone.FOUNDATION, empty_slot, msg
				)

	if not waste.is_empty():
		var w_pos: int = waste.size() - 1
		var w_card: Dictionary = cards_by_id[waste[w_pos]] as Dictionary
		if int(w_card["kind"]) == Types.CardKind.ANSWER:
			var target_w: int = int(w_card["value"])
			var score_w: int = 80 + _count_accessible_equations(session, target_w) * 40
			if score_w > best_score:
				var msg_w: String = (
					"Abra uma bandeja vazia com a carta de categoria %d do descarte." % target_w
				)
				best = _move_hint(
					Types.Zone.WASTE, 0, w_pos, Types.Zone.FOUNDATION, empty_slot, msg_w
				)

	return best


static func _find_tableau_stack_move(session: RefCounted) -> Dictionary:
	var tableau: Array = session.get("tableau") as Array
	var face_up_from: PackedInt32Array = session.get("face_up_from") as PackedInt32Array
	var cards_by_id: Dictionary = session.get("cards_by_id") as Dictionary

	for src_col in range(tableau.size()):
		var src_pile: PackedInt32Array = tableau[src_col] as PackedInt32Array
		if src_pile.is_empty():
			continue
		var pos: int = _highest_same_value_eq_pos(src_pile, face_up_from[src_col], cards_by_id)
		if pos < 0:
			continue
		var reveals_hidden: bool = pos > 0 and pos == face_up_from[src_col]
		var clears_col: bool = pos == 0
		if not reveals_hidden and not clears_col:
			continue
		var lead_card: Dictionary = cards_by_id[src_pile[pos]] as Dictionary
		for dst_col in range(tableau.size()):
			if dst_col == src_col or (tableau[dst_col] as PackedInt32Array).is_empty():
				continue
			var valid: Dictionary = (
				session.call(
					"validate_move", Types.Zone.TABLEAU, src_col, pos, Types.Zone.TABLEAU, dst_col
				)
				as Dictionary
			)
			if bool(valid.get("valid", false)):
				var msg: String = (
					"Agrupe %s na Coluna %d para liberar a carta abaixo."
					% [str(lead_card["expression"]), dst_col + 1]
				)
				return _move_hint(
					Types.Zone.TABLEAU, src_col, pos, Types.Zone.TABLEAU, dst_col, msg
				)
	return {}


static func _find_empty_column_uncover_move(session: RefCounted) -> Dictionary:
	var tableau: Array = session.get("tableau") as Array
	var empty_col: int = _first_empty_tableau_col(tableau)
	if empty_col < 0:
		return {}
	var face_up_from: PackedInt32Array = session.get("face_up_from") as PackedInt32Array
	var cards_by_id: Dictionary = session.get("cards_by_id") as Dictionary
	for src_col in range(tableau.size()):
		if src_col == empty_col:
			continue
		var pile: PackedInt32Array = tableau[src_col] as PackedInt32Array
		if pile.is_empty() or face_up_from[src_col] <= 0:
			continue
		var pos: int = _highest_same_value_any_pos(pile, face_up_from[src_col], cards_by_id)
		if pos <= 0:
			continue
		var valid: Dictionary = (
			session.call(
				"validate_move", Types.Zone.TABLEAU, src_col, pos, Types.Zone.TABLEAU, empty_col
			)
			as Dictionary
		)
		if bool(valid.get("valid", false)):
			var lead_card: Dictionary = cards_by_id[pile[pos]] as Dictionary
			var msg: String = (
				"Mova %s para a Coluna %d vazia para revelar a carta oculta."
				% [str(lead_card["expression"]), empty_col + 1]
			)
			return _move_hint(Types.Zone.TABLEAU, src_col, pos, Types.Zone.TABLEAU, empty_col, msg)
	return {}


static func _find_waste_to_tableau_move(session: RefCounted) -> Dictionary:
	var waste: PackedInt32Array = session.get("waste") as PackedInt32Array
	if waste.is_empty():
		return {}
	var tableau: Array = session.get("tableau") as Array
	var cards_by_id: Dictionary = session.get("cards_by_id") as Dictionary
	var w_pos: int = waste.size() - 1
	var w_card: Dictionary = cards_by_id[waste[w_pos]] as Dictionary

	if int(w_card["kind"]) == Types.CardKind.EQUATION:
		for col in range(tableau.size()):
			if (tableau[col] as PackedInt32Array).is_empty():
				continue
			var valid: Dictionary = (
				session.call("validate_move", Types.Zone.WASTE, 0, w_pos, Types.Zone.TABLEAU, col)
				as Dictionary
			)
			if bool(valid.get("valid", false)):
				var msg: String = (
					"Empilhe %s na Coluna %d (mesmo resultado)."
					% [str(w_card["expression"]), col + 1]
				)
				return _move_hint(Types.Zone.WASTE, 0, w_pos, Types.Zone.TABLEAU, col, msg)

	var empty_col: int = _first_empty_tableau_col(tableau)
	if empty_col >= 0:
		var msg_e: String = (
			"Coloque %s na Coluna %d vazia para liberar o descarte."
			% [str(w_card["expression"]), empty_col + 1]
		)
		return _move_hint(Types.Zone.WASTE, 0, w_pos, Types.Zone.TABLEAU, empty_col, msg_e)
	return {}


static func _find_stock_or_recycle_hint(session: RefCounted) -> Dictionary:
	var stock: PackedInt32Array = session.get("stock") as PackedInt32Array
	if not stock.is_empty():
		return {
			"action": "draw",
			"source_zone": Types.Zone.STOCK,
			"source_index": 0,
			"card_pos": -1,
			"target_zone": -1,
			"target_index": -1,
			"message": "Toque no monte para revelar a próxima carta.",
		}
	var waste: PackedInt32Array = session.get("waste") as PackedInt32Array
	if not waste.is_empty() and _waste_has_any_useful_card(session):
		return {
			"action": "draw",
			"source_zone": Types.Zone.STOCK,
			"source_index": 0,
			"card_pos": -1,
			"target_zone": -1,
			"target_index": -1,
			"message": "Recicle o descarte tocando no monte vazio.",
		}
	return _empty_hint("Nenhuma jogada imediata disponível.")


static func _waste_has_any_useful_card(session: RefCounted) -> bool:
	var waste: PackedInt32Array = session.get("waste") as PackedInt32Array
	var cards_by_id: Dictionary = session.get("cards_by_id") as Dictionary
	var foundations: Array = session.get("foundations") as Array
	var tableau: Array = session.get("tableau") as Array
	var has_empty_foundation: bool = false
	var open_values: Dictionary = {}
	for slot_var: Variant in foundations:
		var slot: Dictionary = slot_var as Dictionary
		if slot.is_empty():
			has_empty_foundation = true
		else:
			open_values[int(slot["target_value"])] = true

	var tableau_tops: Dictionary = {}
	var has_empty_col: bool = false
	for col_var: Variant in tableau:
		var pile: PackedInt32Array = col_var as PackedInt32Array
		if pile.is_empty():
			has_empty_col = true
		else:
			var top_card: Dictionary = cards_by_id[pile[pile.size() - 1]] as Dictionary
			tableau_tops[int(top_card["value"])] = true

	for cid in waste:
		var card: Dictionary = cards_by_id[cid] as Dictionary
		var val: int = int(card["value"])
		if int(card["kind"]) == Types.CardKind.ANSWER:
			if has_empty_foundation or has_empty_col:
				return true
		elif open_values.has(val) or tableau_tops.has(val) or has_empty_col:
			return true
	return false


static func _has_buried_answer(pile: PackedInt32Array, cards_by_id: Dictionary) -> bool:
	for i in range(pile.size() - 1):
		var card: Dictionary = cards_by_id[pile[i]] as Dictionary
		if int(card["kind"]) != Types.CardKind.ANSWER:
			continue
		var target_val: int = int(card["value"])
		for j in range(i + 1, pile.size()):
			var above: Dictionary = cards_by_id[pile[j]] as Dictionary
			if int(above["kind"]) == Types.CardKind.ANSWER or int(above["value"]) != target_val:
				return true
	return false


static func _lowest_matching_eq_pos(
	pile: PackedInt32Array,
	face_up_idx: int,
	target_val: int,
	cards_by_id: Dictionary,
) -> int:
	var top_idx: int = pile.size() - 1
	var top_card: Dictionary = cards_by_id[pile[top_idx]] as Dictionary
	if int(top_card["kind"]) != Types.CardKind.EQUATION or int(top_card["value"]) != target_val:
		return -1
	var pos: int = top_idx
	while pos - 1 >= face_up_idx:
		var prev_card: Dictionary = cards_by_id[pile[pos - 1]] as Dictionary
		if int(prev_card["kind"]) != Types.CardKind.EQUATION:
			break
		if int(prev_card["value"]) != target_val:
			break
		pos -= 1
	return pos


static func _highest_same_value_eq_pos(
	pile: PackedInt32Array,
	face_up_idx: int,
	cards_by_id: Dictionary,
) -> int:
	if pile.is_empty():
		return -1
	var top_idx: int = pile.size() - 1
	var top_card: Dictionary = cards_by_id[pile[top_idx]] as Dictionary
	if int(top_card["kind"]) != Types.CardKind.EQUATION:
		return -1
	var val: int = int(top_card["value"])
	var pos: int = top_idx
	while pos - 1 >= face_up_idx:
		var prev_card: Dictionary = cards_by_id[pile[pos - 1]] as Dictionary
		if int(prev_card["kind"]) != Types.CardKind.EQUATION or int(prev_card["value"]) != val:
			break
		pos -= 1
	return pos


static func _highest_same_value_any_pos(
	pile: PackedInt32Array,
	face_up_idx: int,
	cards_by_id: Dictionary,
) -> int:
	if pile.is_empty():
		return -1
	var top_idx: int = pile.size() - 1
	var top_card: Dictionary = cards_by_id[pile[top_idx]] as Dictionary
	var val: int = int(top_card["value"])
	var pos: int = top_idx
	if int(top_card["kind"]) == Types.CardKind.ANSWER:
		return top_idx
	while pos - 1 >= face_up_idx:
		var prev_card: Dictionary = cards_by_id[pile[pos - 1]] as Dictionary
		if int(prev_card["value"]) != val:
			break
		pos -= 1
		if int(prev_card["kind"]) == Types.CardKind.ANSWER:
			break
	return pos


static func _count_accessible_equations(session: RefCounted, target_val: int) -> int:
	var count: int = 0
	var tableau: Array = session.get("tableau") as Array
	var face_up_from: PackedInt32Array = session.get("face_up_from") as PackedInt32Array
	var cards_by_id: Dictionary = session.get("cards_by_id") as Dictionary
	for col in range(tableau.size()):
		var pile: PackedInt32Array = tableau[col] as PackedInt32Array
		for pos in range(face_up_from[col], pile.size()):
			var card: Dictionary = cards_by_id[pile[pos]] as Dictionary
			if int(card["kind"]) == Types.CardKind.EQUATION and int(card["value"]) == target_val:
				count += 1
	var waste: PackedInt32Array = session.get("waste") as PackedInt32Array
	if not waste.is_empty():
		var w_card: Dictionary = cards_by_id[waste[waste.size() - 1]] as Dictionary
		if int(w_card["kind"]) == Types.CardKind.EQUATION and int(w_card["value"]) == target_val:
			count += 1
	return count


static func _first_empty_tableau_col(tableau: Array) -> int:
	for col in range(tableau.size()):
		if (tableau[col] as PackedInt32Array).is_empty():
			return col
	return -1


static func _max_idle_draws(session: RefCounted) -> int:
	var stock: PackedInt32Array = session.get("stock") as PackedInt32Array
	var waste: PackedInt32Array = session.get("waste") as PackedInt32Array
	return maxi(6, (stock.size() + waste.size()) * 2 + 2)


static func _state_signature(session: RefCounted) -> String:
	var parts: PackedStringArray = PackedStringArray()
	var foundations: Array = session.get("foundations") as Array
	for slot_var: Variant in foundations:
		var slot: Dictionary = slot_var as Dictionary
		if slot.is_empty():
			parts.append("E")
		else:
			parts.append(
				(
					"%d:%d"
					% [int(slot["target_value"]), (slot["equation_ids"] as PackedInt32Array).size()]
				)
			)
	var tableau: Array = session.get("tableau") as Array
	for col_var: Variant in tableau:
		var col_str: PackedStringArray = PackedStringArray()
		for cid in col_var as PackedInt32Array:
			col_str.append(str(cid))
		parts.append(",".join(col_str))
	var w_str: PackedStringArray = PackedStringArray()
	for cid in session.get("waste") as PackedInt32Array:
		w_str.append(str(cid))
	parts.append("W:" + ",".join(w_str))
	parts.append("S:%d" % (session.get("stock") as PackedInt32Array).size())
	return "|".join(parts)


static func _move_hint(
	src_zone: int,
	src_idx: int,
	card_pos: int,
	dst_zone: int,
	dst_idx: int,
	message: String,
) -> Dictionary:
	return {
		"action": "move",
		"source_zone": src_zone,
		"source_index": src_idx,
		"card_pos": card_pos,
		"target_zone": dst_zone,
		"target_index": dst_idx,
		"message": message,
	}


static func _empty_hint(message: String) -> Dictionary:
	return {
		"action": "none",
		"source_zone": -1,
		"source_index": -1,
		"card_pos": -1,
		"target_zone": -1,
		"target_index": -1,
		"message": message,
	}

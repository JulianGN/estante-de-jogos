extends RefCounted
## Motor puro de regras oficiais, validação e pontuação do Buraco (pack-ready).

const Types = preload("res://games/buraco/logic/BuracoTypes.gd")
const MeldScript = preload("res://games/buraco/logic/BuracoMeld.gd")
const StateScript = preload("res://games/buraco/logic/BuracoState.gd")


static func can_draw_stock(state: StateScript) -> bool:
	return state != null and state.phase == Types.Phase.DRAW and not state.stock.is_empty()


static func can_draw_discard(state: StateScript) -> bool:
	if state == null or state.phase != Types.Phase.DRAW or state.discard_pile.is_empty():
		return false
	if state.variant == Types.Variant.OPEN:
		return true
	var top_card: int = state.top_discard()
	return can_justify_discard_card(state, state.current_turn, top_card)


static func can_justify_discard_card(state: StateScript, seat: Types.Seat, top_card: int) -> bool:
	if state == null or not Types.is_valid_instance(top_card):
		return false
	# 1) Encaixar em jogo existente do próprio assento
	for meld in state.melds:
		if meld.owner == seat and meld.can_add_cards(PackedInt32Array([top_card])):
			return true
	# 2) Formar novo jogo combinando top_card com 2 cartas da mão
	var hand: PackedInt32Array = state.get_hand(seat)
	return not find_new_melds_using_card(hand, top_card).is_empty()


static func apply_draw_stock(state: StateScript) -> int:
	if not can_draw_stock(state):
		return -1
	var drawn: int = state.stock[state.stock.size() - 1]
	state.stock.resize(state.stock.size() - 1)
	var hand: PackedInt32Array = state.get_hand(state.current_turn)
	hand.append(drawn)
	state.set_hand(state.current_turn, hand)
	state.drew_from_discard_card = -1
	state.must_justify_discard = false
	state.phase = Types.Phase.PLAY
	return drawn


static func apply_draw_discard(state: StateScript) -> PackedInt32Array:
	if not can_draw_discard(state):
		return PackedInt32Array()
	var top_card: int = state.top_discard()
	var taken: PackedInt32Array = state.discard_pile.duplicate()
	state.discard_pile = PackedInt32Array()
	var hand: PackedInt32Array = state.get_hand(state.current_turn)
	for c in taken:
		hand.append(c)
	state.set_hand(state.current_turn, hand)
	state.drew_from_discard_card = top_card
	state.must_justify_discard = state.variant == Types.Variant.CLOSED
	state.phase = Types.Phase.PLAY
	return taken


static func can_create_meld(
	state: StateScript, seat: Types.Seat, selected_cards: PackedInt32Array
) -> bool:
	if state == null or state.phase != Types.Phase.PLAY or state.current_turn != seat:
		return false
	if selected_cards.size() < Types.MIN_MELD_SIZE:
		return false
	var hand: PackedInt32Array = state.get_hand(seat)
	if not _hand_contains_all(hand, selected_cards):
		return false
	if not MeldScript.is_valid_cards(selected_cards):
		return false
	# Não permite bater de vez (0 cartas após morto) sem canastra limpa.
	if hand.size() == selected_cards.size() and state.has_took_morto(seat):
		var temp_meld: MeldScript = MeldScript.create(seat, selected_cards)
		var creates_clean: bool = (
			temp_meld != null and temp_meld.get_canasta_type() == Types.CanastaType.CLEAN
		)
		if not state.has_clean_canasta(seat) and not creates_clean:
			return false
	return true


static func apply_create_meld(
	state: StateScript, seat: Types.Seat, selected_cards: PackedInt32Array
) -> bool:
	if not can_create_meld(state, seat, selected_cards):
		return false
	var meld: MeldScript = MeldScript.create(seat, selected_cards)
	if meld == null:
		return false
	state.melds.append(meld)
	var new_hand: PackedInt32Array = Types.remove_instances(state.get_hand(seat), selected_cards)
	state.set_hand(seat, new_hand)
	if (
		state.must_justify_discard
		and Types.contains_instance(selected_cards, state.drew_from_discard_card)
	):
		state.must_justify_discard = false
	_handle_empty_hand_during_play(state, seat)
	return true


static func can_extend_meld(
	state: StateScript,
	seat: Types.Seat,
	meld_index: int,
	selected_cards: PackedInt32Array,
) -> bool:
	if state == null or state.phase != Types.Phase.PLAY or state.current_turn != seat:
		return false
	if meld_index < 0 or meld_index >= state.melds.size() or selected_cards.is_empty():
		return false
	var meld: MeldScript = state.melds[meld_index]
	if meld.owner != seat:
		return false
	var hand: PackedInt32Array = state.get_hand(seat)
	if not _hand_contains_all(hand, selected_cards):
		return false
	if not meld.can_add_cards(selected_cards):
		return false
	if hand.size() == selected_cards.size() and state.has_took_morto(seat):
		var clone_meld: MeldScript = meld.clone()
		clone_meld.try_add_cards(selected_cards)
		var creates_clean: bool = clone_meld.get_canasta_type() == Types.CanastaType.CLEAN
		if not state.has_clean_canasta(seat) and not creates_clean:
			return false
	return true


static func apply_extend_meld(
	state: StateScript,
	seat: Types.Seat,
	meld_index: int,
	selected_cards: PackedInt32Array,
) -> bool:
	if not can_extend_meld(state, seat, meld_index, selected_cards):
		return false
	var meld: MeldScript = state.melds[meld_index]
	if not meld.try_add_cards(selected_cards):
		return false
	var new_hand: PackedInt32Array = Types.remove_instances(state.get_hand(seat), selected_cards)
	state.set_hand(seat, new_hand)
	if (
		state.must_justify_discard
		and Types.contains_instance(selected_cards, state.drew_from_discard_card)
	):
		state.must_justify_discard = false
	_handle_empty_hand_during_play(state, seat)
	return true


static func can_discard(state: StateScript, seat: Types.Seat, card_instance: int) -> bool:
	if state == null or state.phase != Types.Phase.PLAY or state.current_turn != seat:
		return false
	if state.must_justify_discard:
		return false
	var hand: PackedInt32Array = state.get_hand(seat)
	if not Types.contains_instance(hand, card_instance):
		return false
	if hand.size() == 1 and state.has_took_morto(seat) and not state.has_clean_canasta(seat):
		return false
	return true


static func apply_discard(state: StateScript, seat: Types.Seat, card_instance: int) -> bool:
	if not can_discard(state, seat, card_instance):
		return false
	var hand: PackedInt32Array = state.get_hand(seat)
	var new_hand: PackedInt32Array = Types.remove_instances(hand, PackedInt32Array([card_instance]))
	state.set_hand(seat, new_hand)
	state.discard_pile.append(card_instance)
	state.drew_from_discard_card = -1
	state.must_justify_discard = false
	state.pending_morto_on_discard = false

	if new_hand.is_empty():
		if not state.has_took_morto(seat) and not state.mortos.is_empty():
			_give_morto(state, seat)
			state.pending_morto_on_discard = true
		elif state.has_took_morto(seat) and state.has_clean_canasta(seat):
			_finish_hand(state, Types.EndReason.BATIDA, int(seat))
			return true

	# Se o monte acabou e não há mais cartas para comprar no próximo turno, encerra.
	if state.stock.is_empty():
		if not state.mortos.is_empty():
			# Usa o morto restante como novo monte (regra clássica quando não falta jogador).
			state.stock = state.mortos.pop_back()
		else:
			_finish_hand(state, Types.EndReason.STOCK_EXHAUSTED, -1)
			return true

	state.current_turn = Types.opponent_of(seat)
	state.phase = Types.Phase.DRAW
	state.turn_number += 1
	return true


static func _handle_empty_hand_during_play(state: StateScript, seat: Types.Seat) -> void:
	var hand: PackedInt32Array = state.get_hand(seat)
	if not hand.is_empty():
		return
	if not state.has_took_morto(seat) and not state.mortos.is_empty():
		_give_morto(state, seat)
	elif state.has_took_morto(seat) and state.has_clean_canasta(seat):
		_finish_hand(state, Types.EndReason.BATIDA, int(seat))


static func _give_morto(state: StateScript, seat: Types.Seat) -> void:
	if state.mortos.is_empty():
		return
	var morto: PackedInt32Array = state.mortos.pop_back()
	var hand: PackedInt32Array = state.get_hand(seat)
	for c in morto:
		hand.append(c)
	state.set_hand(seat, hand)
	state.took_morto[int(seat)] = true


static func _finish_hand(state: StateScript, reason: Types.EndReason, b_seat: int) -> void:
	state.end_reason = reason
	state.batida_seat = b_seat
	state.phase = Types.Phase.GAME_OVER
	var s0: int = compute_seat_score(state, Types.Seat.PLAYER)["total"] as int
	var s1: int = compute_seat_score(state, Types.Seat.AI)["total"] as int
	state.match_scores[0] = int(state.match_scores[0]) + s0
	state.match_scores[1] = int(state.match_scores[1]) + s1
	if s0 > s1:
		state.winner_seat = int(Types.Seat.PLAYER)
	elif s1 > s0:
		state.winner_seat = int(Types.Seat.AI)
	else:
		state.winner_seat = -1


static func compute_seat_score(state: StateScript, seat: Types.Seat) -> Dictionary:
	var meld_cards_pts: int = 0
	var clean_count: int = 0
	var dirty_count: int = 0
	for meld in state.melds:
		if meld.owner != seat:
			continue
		meld_cards_pts += Types.cards_points(meld.cards)
		var ctype: Types.CanastaType = meld.get_canasta_type()
		if ctype == Types.CanastaType.CLEAN:
			clean_count += 1
		elif ctype == Types.CanastaType.DIRTY:
			dirty_count += 1

	var canasta_pts: int = (
		clean_count * Types.SCORE_CANASTA_CLEAN + dirty_count * Types.SCORE_CANASTA_DIRTY
	)
	var hand_penalty: int = Types.cards_points(state.get_hand(seat))
	var morto_penalty: int = (
		Types.PENALTY_NO_MORTO
		if state.phase == Types.Phase.GAME_OVER and not state.has_took_morto(seat)
		else 0
	)
	var batida_pts: int = (
		Types.SCORE_BATIDA
		if state.phase == Types.Phase.GAME_OVER and state.batida_seat == int(seat)
		else 0
	)
	var total: int = meld_cards_pts + canasta_pts + batida_pts - hand_penalty - morto_penalty
	return {
		"meld_cards": meld_cards_pts,
		"canasta_bonus": canasta_pts,
		"clean_canastas": clean_count,
		"dirty_canastas": dirty_count,
		"batida_bonus": batida_pts,
		"hand_penalty": hand_penalty,
		"morto_penalty": morto_penalty,
		"total": total,
	}


static func find_possible_new_melds(hand: PackedInt32Array) -> Array[PackedInt32Array]:
	var results: Array[PackedInt32Array] = []
	var seen_keys: Dictionary = {}
	var by_suit: Dictionary = {}
	var twos: Array[int] = []

	for c in hand:
		if Types.is_two(c):
			twos.append(c)
		var s: CardTypes.Suit = Types.suit_of(c)
		if not by_suit.has(s):
			by_suit[s] = []
		(by_suit[s] as Array).append(c)

	# 1) Sequências limpas (3+ cartas consecutivas do mesmo naipe)
	for s_key: Variant in by_suit.keys():
		var suit_cards: Array = by_suit[s_key] as Array
		_collect_clean_runs(suit_cards, results, seen_keys)

	# 2) Sequências sujas de 3 cartas usando 1 coringa (rank 2) + 2 do mesmo naipe
	if not twos.is_empty():
		var best_wild: int = twos[0]
		for s_key: Variant in by_suit.keys():
			var suit_cards: Array = by_suit[s_key] as Array
			_collect_wild_triples(suit_cards, best_wild, results, seen_keys)

	return results


static func find_new_melds_using_card(
	hand: PackedInt32Array, required_card: int
) -> Array[PackedInt32Array]:
	var pool: PackedInt32Array = hand.duplicate()
	if not Types.contains_instance(pool, required_card):
		pool.append(required_card)
	var all_melds: Array[PackedInt32Array] = find_possible_new_melds(pool)
	var filtered: Array[PackedInt32Array] = []
	for m in all_melds:
		if Types.contains_instance(m, required_card):
			filtered.append(m)
	return filtered


static func _collect_clean_runs(
	suit_cards: Array,
	out_results: Array[PackedInt32Array],
	seen_keys: Dictionary,
) -> void:
	var uniq_by_rank: Dictionary = {}
	for c_var: Variant in suit_cards:
		var c: int = int(c_var)
		var r: int = Types.rank_of(c)
		if not uniq_by_rank.has(r):
			uniq_by_rank[r] = c
	if uniq_by_rank.has(CardTypes.RANK_ACE):
		uniq_by_rank[Types.RANK_ACE_HIGH] = uniq_by_rank[CardTypes.RANK_ACE]

	var run: Array[int] = []
	for r in range(1, Types.RANK_ACE_HIGH + 2):
		if r <= Types.RANK_ACE_HIGH and uniq_by_rank.has(r):
			var c: int = int(uniq_by_rank[r])
			if run.is_empty() or not run.has(c):
				run.append(c)
				continue
		if run.size() >= Types.MIN_MELD_SIZE:
			_push_unique_meld(run, out_results, seen_keys)
		run = []
		if r <= Types.RANK_ACE_HIGH and uniq_by_rank.has(r):
			run.append(int(uniq_by_rank[r]))


static func _collect_wild_triples(
	suit_cards: Array,
	wild_card: int,
	out_results: Array[PackedInt32Array],
	seen_keys: Dictionary,
) -> void:
	var uniq: Array[int] = []
	var seen_r: Dictionary = {}
	for c_var: Variant in suit_cards:
		var c: int = int(c_var)
		if c == wild_card:
			continue
		var r: int = Types.rank_of(c)
		if not seen_r.has(r):
			seen_r[r] = true
			uniq.append(c)
	for i in range(uniq.size()):
		for j in range(i + 1, uniq.size()):
			var triple: PackedInt32Array = PackedInt32Array([uniq[i], uniq[j], wild_card])
			if MeldScript.is_valid_cards(triple):
				_push_unique_meld(Array(triple), out_results, seen_keys)


static func _push_unique_meld(
	cards_arr: Array,
	out_results: Array[PackedInt32Array],
	seen_keys: Dictionary,
) -> void:
	var sorted_ids: Array[int] = []
	for v: Variant in cards_arr:
		sorted_ids.append(int(v))
	sorted_ids.sort()
	var key_parts: PackedStringArray = PackedStringArray()
	var packed: PackedInt32Array = PackedInt32Array()
	for id in sorted_ids:
		key_parts.append(str(id))
		packed.append(id)
	var key: String = ",".join(key_parts)
	if seen_keys.has(key):
		return
	seen_keys[key] = true
	out_results.append(packed)


static func _hand_contains_all(hand: PackedInt32Array, needed: PackedInt32Array) -> bool:
	var seen: Dictionary = {}
	for c in needed:
		if seen.has(c) or not Types.contains_instance(hand, c):
			return false
		seen[c] = true
	return true

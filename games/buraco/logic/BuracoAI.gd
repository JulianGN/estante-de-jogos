extends RefCounted
## Inteligência artificial offline própria para o Buraco (pack-ready, sem class_name).
## Avalia heurísticas de mesa/mão, gestão de coringas (2), proteção de canastra limpa
## e simulação leve (1-ply) no descarte considerando os jogos abertos do oponente.

const Types = preload("res://games/buraco/logic/BuracoTypes.gd")
const MeldScript = preload("res://games/buraco/logic/BuracoMeld.gd")
const StateScript = preload("res://games/buraco/logic/BuracoState.gd")
const Rules = preload("res://games/buraco/logic/BuracoRules.gd")

const ACTION_NONE: String = "none"
const ACTION_DRAW_STOCK: String = "draw_stock"
const ACTION_DRAW_DISCARD: String = "draw_discard"
const ACTION_CREATE_MELD: String = "create_meld"
const ACTION_EXTEND_MELD: String = "extend_meld"
const ACTION_DISCARD: String = "discard"


static func choose_draw_action(
	state: StateScript,
	seat: Types.Seat,
	difficulty: CoreTypes.Difficulty = CoreTypes.Difficulty.MEDIUM,
	rng: RandomNumberGenerator = null,
) -> String:
	if state == null or state.phase != Types.Phase.DRAW or state.current_turn != seat:
		return ACTION_NONE
	var can_stock: bool = Rules.can_draw_stock(state)
	var can_discard: bool = Rules.can_draw_discard(state)
	if not can_stock and not can_discard:
		return ACTION_NONE
	if can_discard and not can_stock:
		return ACTION_DRAW_DISCARD
	if can_stock and not can_discard:
		return ACTION_DRAW_STOCK

	var discard_utility: float = _evaluate_discard_pickup(state, seat, difficulty)
	if difficulty == CoreTypes.Difficulty.EASY:
		var noise: float = _rand_range(rng, -45.0, 45.0)
		return ACTION_DRAW_DISCARD if (discard_utility + noise) > 15.0 else ACTION_DRAW_STOCK
	if difficulty == CoreTypes.Difficulty.MEDIUM:
		var noise_m: float = _rand_range(rng, -12.0, 12.0)
		return ACTION_DRAW_DISCARD if (discard_utility + noise_m) > 22.0 else ACTION_DRAW_STOCK
	return ACTION_DRAW_DISCARD if discard_utility > 18.0 else ACTION_DRAW_STOCK


static func choose_play_action(
	state: StateScript,
	seat: Types.Seat,
	difficulty: CoreTypes.Difficulty = CoreTypes.Difficulty.MEDIUM,
	rng: RandomNumberGenerator = null,
) -> Dictionary:
	if state == null or state.phase != Types.Phase.PLAY or state.current_turn != seat:
		return {"type": ACTION_NONE}

	# Se precisar justificar compra do lixo (modo Fechado), resolve primeiro.
	if state.must_justify_discard:
		var justify_action: Dictionary = _choose_justify_action(state, seat)
		if justify_action.get("type", ACTION_NONE) != ACTION_NONE:
			return justify_action

	var candidates: Array[Dictionary] = _collect_play_candidates(state, seat, difficulty)
	if not candidates.is_empty():
		candidates.sort_custom(_compare_scored_desc)
		var picked: Dictionary = _pick_candidate(candidates, difficulty, rng)
		var min_score: float = 0.0 if difficulty == CoreTypes.Difficulty.HARD else -10.0
		if float(picked.get("score", -9999.0)) > min_score:
			return picked

	var discard_card: int = choose_discard_card(state, seat, difficulty, rng)
	if discard_card >= 0:
		return {"type": ACTION_DISCARD, "card": discard_card}
	return {"type": ACTION_NONE}


static func choose_discard_card(
	state: StateScript,
	seat: Types.Seat,
	difficulty: CoreTypes.Difficulty = CoreTypes.Difficulty.MEDIUM,
	rng: RandomNumberGenerator = null,
) -> int:
	if state == null or state.phase != Types.Phase.PLAY or state.current_turn != seat:
		return -1
	var hand: PackedInt32Array = state.get_hand(seat)
	var legal: Array[int] = []
	for c in hand:
		if Rules.can_discard(state, seat, c):
			legal.append(c)
	if legal.is_empty():
		return -1
	if legal.size() == 1:
		return legal[0]

	var opponent: Types.Seat = Types.opponent_of(seat)
	var scored: Array[Dictionary] = []
	for c in legal:
		var sim_score: float = _evaluate_discard_candidate(state, seat, opponent, c, difficulty)
		if difficulty == CoreTypes.Difficulty.EASY:
			sim_score += _rand_range(rng, -35.0, 35.0)
		elif difficulty == CoreTypes.Difficulty.MEDIUM:
			sim_score += _rand_range(rng, -8.0, 8.0)
		scored.append({"card": c, "score": sim_score})

	scored.sort_custom(_compare_scored_desc)
	if difficulty == CoreTypes.Difficulty.EASY and scored.size() >= 3:
		var idx: int = _rand_int(rng, 0, mini(scored.size() - 1, 3))
		return int(scored[idx]["card"])
	if difficulty == CoreTypes.Difficulty.MEDIUM and scored.size() >= 2:
		var top_delta: float = float(scored[0]["score"]) - float(scored[1]["score"])
		if top_delta < 6.0 and _rand_int(rng, 0, 1) == 1:
			return int(scored[1]["card"])
	return int(scored[0]["card"])


static func play_full_turn(
	state: StateScript,
	seat: Types.Seat,
	difficulty: CoreTypes.Difficulty = CoreTypes.Difficulty.MEDIUM,
	rng: RandomNumberGenerator = null,
	max_plays: int = 16,
) -> Array[Dictionary]:
	var log_actions: Array[Dictionary] = []
	if state == null or state.phase == Types.Phase.GAME_OVER or state.current_turn != seat:
		return log_actions

	var draw_act: String = choose_draw_action(state, seat, difficulty, rng)
	if draw_act == ACTION_DRAW_DISCARD:
		var taken: PackedInt32Array = Rules.apply_draw_discard(state)
		log_actions.append({"type": ACTION_DRAW_DISCARD, "count": taken.size()})
	elif draw_act == ACTION_DRAW_STOCK:
		var drawn: int = Rules.apply_draw_stock(state)
		log_actions.append({"type": ACTION_DRAW_STOCK, "card": drawn})
	else:
		return log_actions

	var plays: int = 0
	while state.phase == Types.Phase.PLAY and state.current_turn == seat and plays < max_plays:
		plays += 1
		var action: Dictionary = choose_play_action(state, seat, difficulty, rng)
		var act_type: String = str(action.get("type", ACTION_NONE))
		if act_type == ACTION_CREATE_MELD:
			var cards: PackedInt32Array = action["cards"] as PackedInt32Array
			if Rules.apply_create_meld(state, seat, cards):
				log_actions.append(action)
			else:
				break
		elif act_type == ACTION_EXTEND_MELD:
			var m_idx: int = int(action["meld_index"])
			var ext_cards: PackedInt32Array = action["cards"] as PackedInt32Array
			if Rules.apply_extend_meld(state, seat, m_idx, ext_cards):
				log_actions.append(action)
			else:
				break
		elif act_type == ACTION_DISCARD:
			var d_card: int = int(action["card"])
			if Rules.apply_discard(state, seat, d_card):
				log_actions.append(action)
			break
		else:
			break

	# Garantia de segurança: se ainda estiver em PLAY após max_plays, descarta a melhor carta.
	if state.phase == Types.Phase.PLAY and state.current_turn == seat:
		var fallback: int = choose_discard_card(state, seat, difficulty, rng)
		if fallback >= 0 and Rules.apply_discard(state, seat, fallback):
			log_actions.append({"type": ACTION_DISCARD, "card": fallback})

	return log_actions


static func evaluate_position(state: StateScript, seat: Types.Seat) -> float:
	if state == null:
		return 0.0
	var table_pts: float = 0.0
	var potential_pts: float = 0.0
	for meld in state.melds:
		if meld.owner != seat:
			continue
		table_pts += float(meld.compute_score())
		var ctype: Types.CanastaType = meld.get_canasta_type()
		var cnt: int = meld.card_count()
		if ctype == Types.CanastaType.NONE:
			if not meld.is_dirty():
				if cnt == 6:
					potential_pts += 120.0
				elif cnt == 5:
					potential_pts += 70.0
				elif cnt == 4:
					potential_pts += 32.0
				else:
					potential_pts += 10.0
			else:
				if cnt == 6:
					potential_pts += 55.0
				elif cnt == 5:
					potential_pts += 28.0
				elif cnt == 4:
					potential_pts += 12.0

	var hand: PackedInt32Array = state.get_hand(seat)
	var hand_penalty: float = float(Types.cards_points(hand)) * 0.72
	var hand_synergy: float = _evaluate_hand_synergy(hand, state, seat)
	var morto_bonus: float = 110.0 if state.has_took_morto(seat) else 0.0
	var clean_bonus: float = 85.0 if state.has_clean_canasta(seat) else 0.0
	var batida_proximity: float = 0.0
	if state.has_clean_canasta(seat) and hand.size() <= 4:
		batida_proximity = float(5 - hand.size()) * 28.0

	return (
		table_pts
		+ potential_pts
		+ hand_synergy
		+ morto_bonus
		+ clean_bonus
		+ batida_proximity
		- hand_penalty
	)


static func _evaluate_discard_pickup(
	state: StateScript, seat: Types.Seat, difficulty: CoreTypes.Difficulty
) -> float:
	var pile: PackedInt32Array = state.discard_pile
	if pile.is_empty():
		return -100.0
	var top_card: int = pile[pile.size() - 1]
	var hand: PackedInt32Array = state.get_hand(seat)

	var useful_count: int = 0
	var creates_clean_canasta: bool = false
	var twos_in_pile: int = 0
	for c in pile:
		if Types.is_two(c):
			twos_in_pile += 1
		if _card_fits_any_meld(state, seat, c):
			useful_count += 1
			if _card_completes_clean_canasta(state, seat, c):
				creates_clean_canasta = true

	var top_fits_meld: bool = _card_fits_any_meld(state, seat, top_card)
	var top_makes_new: bool = not Rules.find_new_melds_using_card(hand, top_card).is_empty()
	var junk_count: int = maxi(0, pile.size() - useful_count)

	var utility: float = 0.0
	utility += float(useful_count) * 26.0
	utility += float(twos_in_pile) * 32.0
	if top_fits_meld:
		utility += 28.0
	if top_makes_new:
		utility += 24.0
	if creates_clean_canasta:
		utility += 160.0

	# Penalidade por inflar demais a mão quando está perto de bater ou sem utilidade real.
	var junk_weight: float = 11.0 if difficulty == CoreTypes.Difficulty.HARD else 8.0
	if state.has_clean_canasta(seat) and hand.size() <= 5:
		junk_weight += 14.0
	utility -= float(junk_count) * junk_weight
	if pile.size() == 1 and not top_fits_meld and not top_makes_new and not Types.is_two(top_card):
		utility -= 18.0
	return utility


static func _choose_justify_action(state: StateScript, seat: Types.Seat) -> Dictionary:
	var required: int = state.drew_from_discard_card
	var req_arr: PackedInt32Array = PackedInt32Array([required])
	var best: Dictionary = {"type": ACTION_NONE, "score": -99999.0}

	for i in range(state.melds.size()):
		if state.melds[i].owner != seat:
			continue
		if Rules.can_extend_meld(state, seat, i, req_arr):
			var meld: MeldScript = state.melds[i]
			var score: float = 100.0 if not meld.is_dirty() else 70.0
			var cloned: MeldScript = meld.clone()
			cloned.try_add_cards(req_arr)
			if cloned.get_canasta_type() == Types.CanastaType.CLEAN:
				score += 200.0
			elif cloned.get_canasta_type() == Types.CanastaType.DIRTY:
				score += 100.0
			if score > float(best["score"]):
				best = {
					"type": ACTION_EXTEND_MELD,
					"meld_index": i,
					"cards": req_arr,
					"score": score,
				}

	var hand: PackedInt32Array = state.get_hand(seat)
	var new_melds: Array[PackedInt32Array] = Rules.find_new_melds_using_card(hand, required)
	for cards in new_melds:
		if not Rules.can_create_meld(state, seat, cards):
			continue
		var preview: MeldScript = MeldScript.create(seat, cards)
		var score_m: float = 80.0 if (preview != null and not preview.is_dirty()) else 35.0
		score_m += float(cards.size()) * 6.0
		if score_m > float(best["score"]):
			best = {"type": ACTION_CREATE_MELD, "cards": cards, "score": score_m}

	return best


static func _collect_play_candidates(
	state: StateScript,
	seat: Types.Seat,
	difficulty: CoreTypes.Difficulty,
) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var hand: PackedInt32Array = state.get_hand(seat)
	var base_eval: float = evaluate_position(state, seat)

	# 1) Encaixes de 1 carta em jogos existentes do próprio assento
	for m_idx in range(state.melds.size()):
		var meld: MeldScript = state.melds[m_idx]
		if meld.owner != seat:
			continue
		var was_clean: bool = not meld.is_dirty()
		for c in hand:
			var arr: PackedInt32Array = PackedInt32Array([c])
			if not Rules.can_extend_meld(state, seat, m_idx, arr):
				continue
			var sim: StateScript = state.clone()
			if not Rules.apply_extend_meld(sim, seat, m_idx, arr):
				continue
			var delta: float = evaluate_position(sim, seat) - base_eval
			if was_clean and Types.is_two(c) and sim.melds[m_idx].is_dirty():
				# Evita sujar jogo limpo no Difícil/Médio salvo quando fecha canastra ou bate.
				var closes_canasta: bool = (
					sim.melds[m_idx].get_canasta_type() != Types.CanastaType.NONE
				)
				if not closes_canasta and sim.phase != Types.Phase.GAME_OVER:
					delta -= 65.0 if difficulty == CoreTypes.Difficulty.HARD else 35.0
			(
				out
				. append(
					{
						"type": ACTION_EXTEND_MELD,
						"meld_index": m_idx,
						"cards": arr,
						"score": delta,
					}
				)
			)

	# 2) Novos jogos a partir da mão
	var new_melds: Array[PackedInt32Array] = Rules.find_possible_new_melds(hand)
	for cards in new_melds:
		if not Rules.can_create_meld(state, seat, cards):
			continue
		var sim_n: StateScript = state.clone()
		if not Rules.apply_create_meld(sim_n, seat, cards):
			continue
		var delta_n: float = evaluate_position(sim_n, seat) - base_eval
		var preview: MeldScript = MeldScript.create(seat, cards)
		if preview != null and preview.is_dirty() and cards.size() == 3:
			var penalty_wild: float = 28.0 if difficulty == CoreTypes.Difficulty.HARD else 12.0
			if not state.has_took_morto(seat) and hand.size() <= 5:
				penalty_wild = -25.0
			delta_n -= penalty_wild
		out.append({"type": ACTION_CREATE_MELD, "cards": cards, "score": delta_n})

	return out


static func _evaluate_discard_candidate(
	state: StateScript,
	seat: Types.Seat,
	opponent: Types.Seat,
	card: int,
	difficulty: CoreTypes.Difficulty,
) -> float:
	var sim: StateScript = state.clone()
	var remaining: PackedInt32Array = Types.remove_instances(
		sim.get_hand(seat), PackedInt32Array([card])
	)
	sim.set_hand(seat, remaining)
	var score: float = evaluate_position(sim, seat)

	# Penalidade por jogar fora um coringa (2)
	if Types.is_two(card):
		score -= 95.0 if difficulty == CoreTypes.Difficulty.HARD else 55.0

	# Risco de ajudar os jogos abertos do oponente
	var opp_risk: float = _evaluate_opponent_help_risk(state, opponent, card)
	if difficulty == CoreTypes.Difficulty.HARD:
		score -= opp_risk * 1.45
	elif difficulty == CoreTypes.Difficulty.MEDIUM:
		score -= opp_risk * 0.85
	else:
		score -= opp_risk * 0.25

	return score


static func _evaluate_opponent_help_risk(
	state: StateScript, opponent: Types.Seat, card: int
) -> float:
	var risk: float = 0.0
	var c_suit: CardTypes.Suit = Types.suit_of(card)
	var c_rank: int = Types.rank_of(card)
	var single: PackedInt32Array = PackedInt32Array([card])

	for meld in state.melds:
		if meld.owner != opponent:
			continue
		if meld.can_add_cards(single):
			var cloned: MeldScript = meld.clone()
			cloned.try_add_cards(single)
			if cloned.get_canasta_type() == Types.CanastaType.CLEAN:
				risk += 95.0
			elif cloned.get_canasta_type() == Types.CanastaType.DIRTY:
				risk += 55.0
			else:
				risk += 32.0
		elif meld.suit == c_suit:
			for mc in meld.cards:
				if abs(Types.rank_of(mc) - c_rank) <= 2:
					risk += 8.0
					break

	# Se o lixo está grande, descartar carta útil pode entregar tudo no Aberto.
	if state.variant == Types.Variant.OPEN and state.discard_pile.size() >= 3 and risk > 0.0:
		risk += float(state.discard_pile.size()) * 5.0
	return risk


static func _evaluate_hand_synergy(
	hand: PackedInt32Array, state: StateScript, seat: Types.Seat
) -> float:
	var bonus: float = 0.0
	var by_suit: Dictionary = {}
	for c in hand:
		if Types.is_two(c):
			bonus += 24.0
			continue
		var s: CardTypes.Suit = Types.suit_of(c)
		if not by_suit.has(s):
			by_suit[s] = []
		(by_suit[s] as Array).append(Types.rank_of(c))
		if _card_fits_any_meld(state, seat, c):
			bonus += 14.0

	for s_key: Variant in by_suit.keys():
		var ranks: Array = by_suit[s_key] as Array
		ranks.sort()
		var prev_r: int = -10
		for r_var: Variant in ranks:
			var r: int = int(r_var)
			if r == prev_r:
				continue
			var gap: int = r - prev_r
			if gap == 1:
				bonus += 12.0
			elif gap == 2:
				bonus += 6.0
			prev_r = r
	return bonus


static func _card_fits_any_meld(state: StateScript, seat: Types.Seat, card: int) -> bool:
	var arr: PackedInt32Array = PackedInt32Array([card])
	for meld in state.melds:
		if meld.owner == seat and meld.can_add_cards(arr):
			return true
	return false


static func _card_completes_clean_canasta(state: StateScript, seat: Types.Seat, card: int) -> bool:
	var arr: PackedInt32Array = PackedInt32Array([card])
	for meld in state.melds:
		if meld.owner != seat or meld.is_dirty():
			continue
		if meld.can_add_cards(arr):
			var preview: MeldScript = meld.clone()
			preview.try_add_cards(arr)
			if preview.get_canasta_type() == Types.CanastaType.CLEAN:
				return true
	return false


static func _pick_candidate(
	candidates: Array[Dictionary],
	difficulty: CoreTypes.Difficulty,
	rng: RandomNumberGenerator,
) -> Dictionary:
	if candidates.is_empty():
		return {"type": ACTION_NONE}
	if difficulty == CoreTypes.Difficulty.EASY and candidates.size() > 1:
		var idx: int = _rand_int(rng, 0, mini(candidates.size() - 1, 2))
		return candidates[idx]
	return candidates[0]


static func _compare_scored_desc(a: Dictionary, b: Dictionary) -> bool:
	return float(a.get("score", 0.0)) > float(b.get("score", 0.0))


static func _rand_range(rng: RandomNumberGenerator, min_val: float, max_val: float) -> float:
	if rng != null:
		return rng.randf_range(min_val, max_val)
	return randf_range(min_val, max_val)


static func _rand_int(rng: RandomNumberGenerator, min_val: int, max_val: int) -> int:
	if rng != null:
		return rng.randi_range(min_val, max_val)
	return randi_range(min_val, max_val)

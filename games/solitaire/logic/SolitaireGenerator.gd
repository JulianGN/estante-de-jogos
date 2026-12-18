extends RefCounted
## Gerador determinístico de mesas de Paciência Klondike (pack-ready, sem class_name).

const Types = preload("res://games/solitaire/logic/SolitaireTypes.gd")


static func generate(difficulty: CoreTypes.Difficulty, seed_value: int) -> Dictionary:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_value

	if Types.uses_solvable_deal(difficulty):
		return _generate_solvable_deal(difficulty, seed_value, rng)
	return _generate_random_deal(difficulty, seed_value, rng)


static func _generate_random_deal(
	difficulty: CoreTypes.Difficulty,
	seed_value: int,
	rng: RandomNumberGenerator,
) -> Dictionary:
	var deck: PackedInt32Array = CardTypes.shuffle_cards(CardTypes.create_standard_deck(1), rng)
	var tableau: Array[PackedInt32Array] = []
	var face_up_from: PackedInt32Array = PackedInt32Array()
	var cursor: int = 0

	for col in range(Types.TABLEAU_COUNT):
		var pile: PackedInt32Array = PackedInt32Array()
		var count: int = col + 1
		pile.resize(count)
		for row in range(count):
			pile[row] = deck[cursor]
			cursor += 1
		tableau.append(pile)
		face_up_from.append(col)

	var stock: PackedInt32Array = PackedInt32Array()
	var remaining: int = deck.size() - cursor
	stock.resize(remaining)
	for i in range(remaining):
		stock[i] = deck[cursor + i]

	return {
		"seed": seed_value,
		"difficulty": int(difficulty),
		"tableau": tableau,
		"face_up_from": face_up_from,
		"stock": stock,
	}


static func _generate_solvable_deal(
	difficulty: CoreTypes.Difficulty,
	seed_value: int,
	rng: RandomNumberGenerator,
) -> Dictionary:
	var topo_order: PackedInt32Array = _build_topological_order(rng)

	var shuffled_slots: PackedInt32Array = PackedInt32Array()
	shuffled_slots.resize(Types.TOTAL_CARDS)
	for i in range(Types.TOTAL_CARDS):
		shuffled_slots[i] = i
	shuffled_slots = CardTypes.shuffle_cards(shuffled_slots, rng)

	var tableau: Array[PackedInt32Array] = []
	var face_up_from: PackedInt32Array = PackedInt32Array()
	var cursor: int = 0

	for col in range(Types.TABLEAU_COUNT):
		var count: int = col + 1
		var indices: Array[int] = []
		for _r in range(count):
			indices.append(shuffled_slots[cursor])
			cursor += 1
		indices.sort_custom(func(a: int, b: int) -> bool: return a > b)
		var pile: PackedInt32Array = PackedInt32Array()
		pile.resize(count)
		for row in range(count):
			pile[row] = topo_order[indices[row]]
		tableau.append(pile)
		face_up_from.append(col)

	var stock: PackedInt32Array = PackedInt32Array()
	var remaining: int = Types.TOTAL_CARDS - cursor
	stock.resize(remaining)
	for i in range(remaining):
		stock[i] = topo_order[shuffled_slots[cursor + i]]
	stock = CardTypes.shuffle_cards(stock, rng)

	return {
		"seed": seed_value,
		"difficulty": int(difficulty),
		"tableau": tableau,
		"face_up_from": face_up_from,
		"stock": stock,
	}


static func _build_topological_order(rng: RandomNumberGenerator) -> PackedInt32Array:
	var next_rank_by_suit: PackedInt32Array = PackedInt32Array([1, 1, 1, 1])
	var order: PackedInt32Array = PackedInt32Array()
	order.resize(Types.TOTAL_CARDS)
	var suits: Array[CardTypes.Suit] = CardTypes.all_suits()

	for idx in range(Types.TOTAL_CARDS):
		var available: Array[int] = []
		for s in range(CardTypes.SUIT_COUNT):
			if next_rank_by_suit[s] <= CardTypes.RANK_KING:
				available.append(s)
		var chosen_suit: int = available[rng.randi_range(0, available.size() - 1)]
		var rank: int = next_rank_by_suit[chosen_suit]
		next_rank_by_suit[chosen_suit] = rank + 1
		order[idx] = CardTypes.make_card(suits[chosen_suit], rank)

	return order

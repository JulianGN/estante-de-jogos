extends RefCounted
## Value Object rico para jogos/sequências (melds) e canastras no Buraco (pack-ready).

const Types = preload("res://games/buraco/logic/BuracoTypes.gd")

var owner: Types.Seat = Types.Seat.PLAYER
var suit: CardTypes.Suit = CardTypes.Suit.SPADES
var cards: PackedInt32Array = PackedInt32Array()


static func create(
	p_owner: Types.Seat,
	p_cards: PackedInt32Array,
	preferred_suit: int = -1,
) -> RefCounted:
	var analysis: Dictionary = analyze_cards(p_cards, preferred_suit)
	if not bool(analysis.get("valid", false)):
		return null
	var meld: RefCounted = _new_instance()
	meld.set("owner", p_owner)
	meld.set("suit", analysis["suit"] as CardTypes.Suit)
	meld.set("cards", analysis["ordered_cards"] as PackedInt32Array)
	return meld


static func is_valid_cards(p_cards: PackedInt32Array, preferred_suit: int = -1) -> bool:
	return bool(analyze_cards(p_cards, preferred_suit).get("valid", false))


static func analyze_cards(p_cards: PackedInt32Array, preferred_suit: int = -1) -> Dictionary:
	var invalid: Dictionary = {
		"valid": false,
		"suit": CardTypes.Suit.SPADES,
		"is_dirty": false,
		"wild_card": -1,
		"canasta": Types.CanastaType.NONE,
		"ordered_cards": PackedInt32Array(),
	}
	if p_cards.size() < Types.MIN_MELD_SIZE or _has_duplicate_or_invalid(p_cards):
		return invalid

	var candidates: Array[CardTypes.Suit] = _collect_suit_candidates(p_cards, preferred_suit)
	if candidates.is_empty():
		return invalid

	# Tenta sempre modo limpo primeiro (2 natural no próprio lugar mantém o jogo limpo).
	for suit_candidate in candidates:
		var clean: Dictionary = _try_build_clean(p_cards, suit_candidate)
		if bool(clean.get("valid", false)):
			return clean

	# Depois tenta modo sujo com exatamente 1 carta coringa (rank 2).
	for suit_candidate in candidates:
		var dirty: Dictionary = _try_build_dirty(p_cards, suit_candidate)
		if bool(dirty.get("valid", false)):
			return dirty

	return invalid


func clone() -> RefCounted:
	var script: GDScript = get_script() as GDScript
	var copy: RefCounted = script.new()
	copy.set("owner", owner)
	copy.set("suit", suit)
	copy.set("cards", cards.duplicate())
	return copy


func get_analysis() -> Dictionary:
	return analyze_cards(cards, int(suit))


func get_canasta_type() -> Types.CanastaType:
	var analysis: Dictionary = get_analysis()
	return analysis.get("canasta", Types.CanastaType.NONE) as Types.CanastaType


func is_dirty() -> bool:
	return bool(get_analysis().get("is_dirty", false))


func is_clean() -> bool:
	var analysis: Dictionary = get_analysis()
	return bool(analysis.get("valid", false)) and not bool(analysis.get("is_dirty", false))


func is_canasta() -> bool:
	return get_canasta_type() != Types.CanastaType.NONE


func get_wild_card() -> int:
	return int(get_analysis().get("wild_card", -1))


func can_add_cards(extra_cards: PackedInt32Array) -> bool:
	if extra_cards.is_empty():
		return false
	var combined: PackedInt32Array = _merge_cards(cards, extra_cards)
	var analysis: Dictionary = analyze_cards(combined, int(suit))
	return bool(analysis.get("valid", false)) and (analysis["suit"] as CardTypes.Suit) == suit


func try_add_cards(extra_cards: PackedInt32Array) -> bool:
	if extra_cards.is_empty():
		return false
	var combined: PackedInt32Array = _merge_cards(cards, extra_cards)
	var analysis: Dictionary = analyze_cards(combined, int(suit))
	if not bool(analysis.get("valid", false)):
		return false
	if (analysis["suit"] as CardTypes.Suit) != suit:
		return false
	cards = analysis["ordered_cards"] as PackedInt32Array
	return true


func compute_score() -> int:
	return Types.cards_points(cards) + Types.canasta_bonus(get_canasta_type())


func card_count() -> int:
	return cards.size()


func to_dict() -> Dictionary:
	var card_list: Array[int] = []
	for c in cards:
		card_list.append(c)
	return {
		"owner": int(owner),
		"suit": int(suit),
		"cards": card_list,
	}


static func from_dict(data: Dictionary) -> RefCounted:
	var raw_cards: Variant = data.get("cards", [])
	if not raw_cards is Array:
		return null
	var packed: PackedInt32Array = PackedInt32Array()
	for item: Variant in raw_cards as Array:
		packed.append(int(item))
	var p_owner: Types.Seat = int(data.get("owner", 0)) as Types.Seat
	var p_suit: int = int(data.get("suit", -1))
	return create(p_owner, packed, p_suit)


static func _has_duplicate_or_invalid(p_cards: PackedInt32Array) -> bool:
	var seen: Dictionary = {}
	for c in p_cards:
		if not Types.is_valid_instance(c) or seen.has(c):
			return true
		seen[c] = true
	return false


static func _collect_suit_candidates(
	p_cards: PackedInt32Array, preferred_suit: int
) -> Array[CardTypes.Suit]:
	var out: Array[CardTypes.Suit] = []
	if preferred_suit >= 0 and preferred_suit < CardTypes.SUIT_COUNT:
		out.append(preferred_suit as CardTypes.Suit)
		return out
	var counts: Dictionary = {}
	for c in p_cards:
		if Types.is_two(c):
			continue
		var s: CardTypes.Suit = Types.suit_of(c)
		counts[s] = int(counts.get(s, 0)) + 1
	if counts.size() == 1:
		for s_key: Variant in counts.keys():
			out.append(s_key as CardTypes.Suit)
	return out


static func _try_build_clean(p_cards: PackedInt32Array, target_suit: CardTypes.Suit) -> Dictionary:
	var fail: Dictionary = {"valid": false}
	for c in p_cards:
		if Types.suit_of(c) != target_suit:
			return fail

	var ace_modes: Array[int] = _ace_modes_for(p_cards)
	for mode in ace_modes:
		var ordered: PackedInt32Array = _order_contiguous(p_cards, -1, mode)
		if not ordered.is_empty():
			return _build_result(target_suit, false, -1, ordered)
	return fail


static func _try_build_dirty(p_cards: PackedInt32Array, target_suit: CardTypes.Suit) -> Dictionary:
	var fail: Dictionary = {"valid": false}
	var twos: Array[int] = []
	for c in p_cards:
		if Types.suit_of(c) != target_suit and not Types.is_two(c):
			return fail
		if Types.is_two(c):
			twos.append(c)

	if twos.is_empty():
		return fail

	var tested_wilds: Dictionary = {}
	for wild in twos:
		var same_key: int = int(Types.suit_of(wild))
		if tested_wilds.has(same_key):
			continue
		tested_wilds[same_key] = true
		var rest: PackedInt32Array = _remove_one(p_cards, wild)
		if not _all_match_suit(rest, target_suit):
			continue
		var ace_modes: Array[int] = _ace_modes_for(rest)
		for mode in ace_modes:
			var ordered: PackedInt32Array = _order_contiguous(rest, wild, mode)
			if not ordered.is_empty():
				return _build_result(target_suit, true, wild, ordered)
	return fail


static func _ace_modes_for(p_cards: PackedInt32Array) -> Array[int]:
	var ace_count: int = 0
	for c in p_cards:
		if Types.is_ace(c):
			ace_count += 1
	# 0: As=1, 1: As=14, 2: primeiro As=1 e segundo As=14 (canastra real)
	if ace_count >= 2:
		return [2]
	if ace_count == 1:
		return [0, 1]
	return [0]


static func _order_contiguous(
	naturals: PackedInt32Array,
	wild_card: int,
	ace_mode: int,
) -> PackedInt32Array:
	var rank_to_card: Dictionary = {}
	var ace_seen: int = 0
	var min_r: int = 99
	var max_r: int = -1

	for c in naturals:
		var r: int = Types.rank_of(c)
		if r == CardTypes.RANK_ACE:
			if ace_mode == 1 or (ace_mode == 2 and ace_seen >= 1):
				r = Types.RANK_ACE_HIGH
			ace_seen += 1
		if rank_to_card.has(r):
			return PackedInt32Array()
		rank_to_card[r] = c
		min_r = mini(min_r, r)
		max_r = maxi(max_r, r)

	var total: int = naturals.size() + (1 if wild_card >= 0 else 0)
	var span: int = max_r - min_r + 1

	if wild_card < 0:
		if span != total:
			return PackedInt32Array()
		return _build_ordered_array(rank_to_card, min_r, max_r, -1)

	if span == total:
		# Coringa preenche exatamente 1 buraco interno.
		return _build_ordered_array(rank_to_card, min_r, max_r, wild_card)

	if span == total - 1:
		# Coringa estende uma ponta (sem dar a volta fora de 1..14).
		if max_r < Types.RANK_ACE_HIGH:
			return _build_ordered_array(rank_to_card, min_r, max_r + 1, wild_card)
		if min_r > Types.RANK_ACE_LOW:
			return _build_ordered_array(rank_to_card, min_r - 1, max_r, wild_card)

	return PackedInt32Array()


static func _build_ordered_array(
	rank_to_card: Dictionary,
	start_r: int,
	end_r: int,
	wild_card: int,
) -> PackedInt32Array:
	var ordered: PackedInt32Array = PackedInt32Array()
	var used_wild: bool = false
	for r in range(start_r, end_r + 1):
		if rank_to_card.has(r):
			ordered.append(int(rank_to_card[r]))
		elif wild_card >= 0 and not used_wild:
			ordered.append(wild_card)
			used_wild = true
		else:
			return PackedInt32Array()
	return ordered


static func _build_result(
	target_suit: CardTypes.Suit,
	dirty: bool,
	wild_card: int,
	ordered_cards: PackedInt32Array,
) -> Dictionary:
	var canasta: Types.CanastaType = Types.CanastaType.NONE
	if ordered_cards.size() >= Types.CANASTA_SIZE:
		canasta = Types.CanastaType.DIRTY if dirty else Types.CanastaType.CLEAN
	return {
		"valid": true,
		"suit": target_suit,
		"is_dirty": dirty,
		"wild_card": wild_card,
		"canasta": canasta,
		"ordered_cards": ordered_cards,
	}


static func _all_match_suit(p_cards: PackedInt32Array, target_suit: CardTypes.Suit) -> bool:
	for c in p_cards:
		if Types.suit_of(c) != target_suit:
			return false
	return true


static func _remove_one(p_cards: PackedInt32Array, target: int) -> PackedInt32Array:
	var out: PackedInt32Array = PackedInt32Array()
	var removed: bool = false
	for c in p_cards:
		if c == target and not removed:
			removed = true
			continue
		out.append(c)
	return out


static func _new_instance() -> RefCounted:
	return (load("res://games/buraco/logic/BuracoMeld.gd") as GDScript).new()


static func _merge_cards(base: PackedInt32Array, extra: PackedInt32Array) -> PackedInt32Array:
	var out: PackedInt32Array = base.duplicate()
	for c in extra:
		out.append(c)
	return out

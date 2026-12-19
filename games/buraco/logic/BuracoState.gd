extends RefCounted
## Estado completo, clonável e serializável de uma partida/mão de Buraco (pack-ready).

const Types = preload("res://games/buraco/logic/BuracoTypes.gd")
const MeldScript = preload("res://games/buraco/logic/BuracoMeld.gd")

var variant: Types.Variant = Types.Variant.OPEN
var seed_value: int = 0
## Meta de pontos para partida longa; 0 = mão única (padrão inicial).
var target_score: int = 0
var match_scores: Array[int] = [0, 0]

var current_turn: Types.Seat = Types.Seat.PLAYER
var phase: Types.Phase = Types.Phase.DRAW
var end_reason: Types.EndReason = Types.EndReason.NONE
var winner_seat: int = -1

var stock: PackedInt32Array = PackedInt32Array()
var discard_pile: PackedInt32Array = PackedInt32Array()
var mortos: Array[PackedInt32Array] = []
var hands: Array[PackedInt32Array] = [PackedInt32Array(), PackedInt32Array()]
var melds: Array[MeldScript] = []
var took_morto: Array[bool] = [false, false]
var drew_from_discard_card: int = -1
var must_justify_discard: bool = false
var turn_number: int = 1
var elapsed_seconds: int = 0
var batida_seat: int = -1
## Guarda se o morto foi pego indiretamente (ao descartar a última carta).
var pending_morto_on_discard: bool = false


static func create_initial(
	p_variant: Types.Variant = Types.Variant.OPEN,
	p_seed: int = 0,
	starting_seat: Types.Seat = Types.Seat.PLAYER,
	p_target_score: int = 0,
) -> RefCounted:
	var state: RefCounted = _new_instance()
	state.set("variant", p_variant)
	state.set("seed_value", p_seed)
	state.set("target_score", maxi(0, p_target_score))
	state.set("current_turn", starting_seat)
	state.set("phase", Types.Phase.DRAW)

	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = p_seed
	var deck: PackedInt32Array = Types.shuffle_instances(Types.create_double_deck_instances(), rng)
	var cursor: int = 0

	var p_hand: PackedInt32Array = deck.slice(cursor, cursor + Types.HAND_SIZE)
	cursor += Types.HAND_SIZE
	var ai_hand: PackedInt32Array = deck.slice(cursor, cursor + Types.HAND_SIZE)
	cursor += Types.HAND_SIZE

	var m_list: Array[PackedInt32Array] = []
	for _i in range(Types.MORTO_COUNT):
		m_list.append(deck.slice(cursor, cursor + Types.MORTO_SIZE))
		cursor += Types.MORTO_SIZE

	var first_discard: PackedInt32Array = PackedInt32Array([deck[cursor]])
	cursor += 1
	var rem_stock: PackedInt32Array = deck.slice(cursor, deck.size())

	var h_list: Array[PackedInt32Array] = [
		Types.sort_hand(p_hand, Types.SortMode.BY_SUIT),
		Types.sort_hand(ai_hand, Types.SortMode.BY_SUIT),
	]
	state.set("hands", h_list)
	state.set("mortos", m_list)
	state.set("discard_pile", first_discard)
	state.set("stock", rem_stock)
	return state


func clone() -> RefCounted:
	var script: GDScript = get_script() as GDScript
	var copy: RefCounted = script.new()
	copy.set("variant", variant)
	copy.set("seed_value", seed_value)
	copy.set("target_score", target_score)
	copy.set("match_scores", match_scores.duplicate())
	copy.set("current_turn", current_turn)
	copy.set("phase", phase)
	copy.set("end_reason", end_reason)
	copy.set("winner_seat", winner_seat)
	copy.set("stock", stock.duplicate())
	copy.set("discard_pile", discard_pile.duplicate())

	var m_copy: Array[PackedInt32Array] = []
	for m in mortos:
		m_copy.append(m.duplicate())
	copy.set("mortos", m_copy)

	var h_copy: Array[PackedInt32Array] = [hands[0].duplicate(), hands[1].duplicate()]
	copy.set("hands", h_copy)

	var melds_copy: Array[MeldScript] = []
	for meld in melds:
		melds_copy.append(meld.clone())
	copy.set("melds", melds_copy)

	copy.set("took_morto", took_morto.duplicate())
	copy.set("drew_from_discard_card", drew_from_discard_card)
	copy.set("must_justify_discard", must_justify_discard)
	copy.set("turn_number", turn_number)
	copy.set("elapsed_seconds", elapsed_seconds)
	copy.set("batida_seat", batida_seat)
	copy.set("pending_morto_on_discard", pending_morto_on_discard)
	return copy


func get_hand(seat: Types.Seat) -> PackedInt32Array:
	return hands[int(seat)]


func set_hand(seat: Types.Seat, new_hand: PackedInt32Array) -> void:
	hands[int(seat)] = new_hand


func has_took_morto(seat: Types.Seat) -> bool:
	return took_morto[int(seat)]


func get_melds_for(seat: Types.Seat) -> Array[MeldScript]:
	var out: Array[MeldScript] = []
	for meld in melds:
		if meld.owner == seat:
			out.append(meld)
	return out


func get_meld_indices_for(seat: Types.Seat) -> Array[int]:
	var out: Array[int] = []
	for i in range(melds.size()):
		if melds[i].owner == seat:
			out.append(i)
	return out


func has_clean_canasta(seat: Types.Seat) -> bool:
	for meld in melds:
		if meld.owner == seat and meld.get_canasta_type() == Types.CanastaType.CLEAN:
			return true
	return false


func count_canastas(seat: Types.Seat, only_clean: bool = false) -> int:
	var count: int = 0
	for meld in melds:
		if meld.owner != seat:
			continue
		var ctype: Types.CanastaType = meld.get_canasta_type()
		if only_clean and ctype == Types.CanastaType.CLEAN:
			count += 1
		elif not only_clean and ctype != Types.CanastaType.NONE:
			count += 1
	return count


func top_discard() -> int:
	if discard_pile.is_empty():
		return -1
	return discard_pile[discard_pile.size() - 1]


func total_card_count() -> int:
	var total: int = stock.size() + discard_pile.size() + hands[0].size() + hands[1].size()
	for m in mortos:
		total += m.size()
	for meld in melds:
		total += meld.cards.size()
	return total


func to_dict() -> Dictionary:
	var mortos_arr: Array[Array] = []
	for m in mortos:
		mortos_arr.append(_packed_to_array(m))

	var melds_arr: Array[Dictionary] = []
	for meld in melds:
		melds_arr.append(meld.to_dict())

	return {
		"variant": Types.variant_to_key(variant),
		"seed_value": seed_value,
		"target_score": target_score,
		"match_scores": match_scores.duplicate(),
		"current_turn": int(current_turn),
		"phase": int(phase),
		"end_reason": int(end_reason),
		"winner_seat": winner_seat,
		"stock": _packed_to_array(stock),
		"discard_pile": _packed_to_array(discard_pile),
		"mortos": mortos_arr,
		"hands": [_packed_to_array(hands[0]), _packed_to_array(hands[1])],
		"melds": melds_arr,
		"took_morto": took_morto.duplicate(),
		"drew_from_discard_card": drew_from_discard_card,
		"must_justify_discard": must_justify_discard,
		"turn_number": turn_number,
		"elapsed_seconds": elapsed_seconds,
		"batida_seat": batida_seat,
		"pending_morto_on_discard": pending_morto_on_discard,
	}


static func from_dict(data: Dictionary) -> RefCounted:
	if data.is_empty():
		return null
	var state: RefCounted = _new_instance()
	state.set("variant", Types.variant_from_key(str(data.get("variant", "open"))))
	state.set("seed_value", int(data.get("seed_value", 0)))
	state.set("target_score", maxi(0, int(data.get("target_score", 0))))
	state.set("match_scores", _to_int_array(data.get("match_scores", [0, 0]), 2))
	state.set("current_turn", int(data.get("current_turn", 0)) as Types.Seat)
	state.set("phase", int(data.get("phase", 0)) as Types.Phase)
	state.set("end_reason", int(data.get("end_reason", 0)) as Types.EndReason)
	state.set("winner_seat", int(data.get("winner_seat", -1)))
	state.set("stock", _to_packed(data.get("stock", [])))
	state.set("discard_pile", _to_packed(data.get("discard_pile", [])))

	var mortos_loaded: Array[PackedInt32Array] = []
	var raw_mortos: Variant = data.get("mortos", [])
	if raw_mortos is Array:
		for m_raw: Variant in raw_mortos as Array:
			mortos_loaded.append(_to_packed(m_raw))
	state.set("mortos", mortos_loaded)

	var hands_raw: Variant = data.get("hands", [[], []])
	var h0: PackedInt32Array = PackedInt32Array()
	var h1: PackedInt32Array = PackedInt32Array()
	if hands_raw is Array and (hands_raw as Array).size() >= 2:
		h0 = _to_packed((hands_raw as Array)[0])
		h1 = _to_packed((hands_raw as Array)[1])
	var loaded_hands: Array[PackedInt32Array] = [h0, h1]
	state.set("hands", loaded_hands)

	var melds_loaded: Array[MeldScript] = []
	var raw_melds: Variant = data.get("melds", [])
	if raw_melds is Array:
		for meld_raw: Variant in raw_melds as Array:
			if meld_raw is Dictionary:
				var m: MeldScript = MeldScript.from_dict(meld_raw as Dictionary)
				if m != null:
					melds_loaded.append(m)
	state.set("melds", melds_loaded)

	var raw_took: Variant = data.get("took_morto", [false, false])
	var took_arr: Array[bool] = [false, false]
	if raw_took is Array and (raw_took as Array).size() >= 2:
		took_arr[0] = bool((raw_took as Array)[0])
		took_arr[1] = bool((raw_took as Array)[1])
	state.set("took_morto", took_arr)

	state.set("drew_from_discard_card", int(data.get("drew_from_discard_card", -1)))
	state.set("must_justify_discard", bool(data.get("must_justify_discard", false)))
	state.set("turn_number", maxi(1, int(data.get("turn_number", 1))))
	state.set("elapsed_seconds", maxi(0, int(data.get("elapsed_seconds", 0))))
	state.set("batida_seat", int(data.get("batida_seat", -1)))
	state.set("pending_morto_on_discard", bool(data.get("pending_morto_on_discard", false)))
	return state


static func _packed_to_array(packed: PackedInt32Array) -> Array[int]:
	var arr: Array[int] = []
	for v in packed:
		arr.append(v)
	return arr


static func _to_packed(raw: Variant) -> PackedInt32Array:
	var packed: PackedInt32Array = PackedInt32Array()
	if raw is Array:
		for v: Variant in raw as Array:
			packed.append(int(v))
	return packed


static func _new_instance() -> RefCounted:
	return (load("res://games/buraco/logic/BuracoState.gd") as GDScript).new()


static func _to_int_array(raw: Variant, min_len: int) -> Array[int]:
	var out: Array[int] = []
	if raw is Array:
		for v: Variant in raw as Array:
			out.append(int(v))
	while out.size() < min_len:
		out.append(0)
	return out

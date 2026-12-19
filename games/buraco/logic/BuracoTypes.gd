extends RefCounted
## Tipos, enums, constantes e utilitários de domínio do Buraco (pack-ready, sem class_name).

enum Variant { OPEN, CLOSED }
enum Seat { PLAYER, AI }
enum Phase { DRAW, PLAY, GAME_OVER }
enum CanastaType { NONE, DIRTY, CLEAN }
enum SortMode { BY_SUIT, BY_RANK }
enum EndReason { NONE, BATIDA, STOCK_EXHAUSTED }

const GAME_ID: String = "buraco"
const DECK_COUNT: int = 2
const TOTAL_CARDS: int = CardTypes.DECK_SIZE * DECK_COUNT
const HAND_SIZE: int = 11
const MORTO_COUNT: int = 2
const MORTO_SIZE: int = 11
const MIN_MELD_SIZE: int = 3
const CANASTA_SIZE: int = 7

const SCORE_CANASTA_CLEAN: int = 200
const SCORE_CANASTA_DIRTY: int = 100
const SCORE_BATIDA: int = 100
const PENALTY_NO_MORTO: int = 100

const RANK_TWO: int = 2
const RANK_ACE_LOW: int = 1
const RANK_ACE_HIGH: int = 14


static func card_id_of(instance_id: int) -> int:
	if instance_id < 0 or instance_id >= TOTAL_CARDS:
		return -1
	return instance_id % CardTypes.DECK_SIZE


static func is_valid_instance(instance_id: int) -> bool:
	return instance_id >= 0 and instance_id < TOTAL_CARDS


static func suit_of(instance_id: int) -> CardTypes.Suit:
	return CardTypes.suit_of(card_id_of(instance_id))


static func rank_of(instance_id: int) -> int:
	return CardTypes.rank_of(card_id_of(instance_id))


static func is_two(instance_id: int) -> bool:
	return rank_of(instance_id) == RANK_TWO


static func is_ace(instance_id: int) -> bool:
	return rank_of(instance_id) == CardTypes.RANK_ACE


static func card_points(instance_id: int) -> int:
	var rank: int = rank_of(instance_id)
	if rank == CardTypes.RANK_ACE:
		return 15
	if rank == RANK_TWO or (rank >= 8 and rank <= CardTypes.RANK_KING):
		return 10
	if rank >= 3 and rank <= 7:
		return 5
	return 0


static func cards_points(cards: PackedInt32Array) -> int:
	var total: int = 0
	for instance_id in cards:
		total += card_points(instance_id)
	return total


static func card_label(instance_id: int) -> String:
	return CardTypes.card_label(card_id_of(instance_id))


static func opponent_of(seat: Seat) -> Seat:
	return Seat.AI if seat == Seat.PLAYER else Seat.PLAYER


static func seat_label(seat: Seat) -> String:
	return "Você" if seat == Seat.PLAYER else "IA"


static func variant_to_key(variant: Variant) -> String:
	return "closed" if variant == Variant.CLOSED else "open"


static func variant_from_key(key: String) -> Variant:
	if key.strip_edges().to_lower() == "closed":
		return Variant.CLOSED
	return Variant.OPEN


static func variant_label(variant: Variant) -> String:
	return "Fechado" if variant == Variant.CLOSED else "Aberto"


static func canasta_bonus(canasta: CanastaType) -> int:
	if canasta == CanastaType.CLEAN:
		return SCORE_CANASTA_CLEAN
	if canasta == CanastaType.DIRTY:
		return SCORE_CANASTA_DIRTY
	return 0


static func canasta_label(canasta: CanastaType) -> String:
	if canasta == CanastaType.CLEAN:
		return "Canastra Limpa"
	if canasta == CanastaType.DIRTY:
		return "Canastra Suja"
	return "Jogo"


static func create_double_deck_instances() -> PackedInt32Array:
	var cards: PackedInt32Array = PackedInt32Array()
	cards.resize(TOTAL_CARDS)
	for i in range(TOTAL_CARDS):
		cards[i] = i
	return cards


static func shuffle_instances(
	cards: PackedInt32Array, rng: RandomNumberGenerator
) -> PackedInt32Array:
	return CardTypes.shuffle_cards(cards, rng)


static func sort_hand(cards: PackedInt32Array, mode: SortMode) -> PackedInt32Array:
	var arr: Array[int] = []
	for c in cards:
		arr.append(c)
	if mode == SortMode.BY_RANK:
		arr.sort_custom(_compare_by_rank)
	else:
		arr.sort_custom(_compare_by_suit)
	var out: PackedInt32Array = PackedInt32Array()
	out.resize(arr.size())
	for i in range(arr.size()):
		out[i] = arr[i]
	return out


static func _compare_by_suit(a: int, b: int) -> bool:
	var sa: int = int(suit_of(a))
	var sb: int = int(suit_of(b))
	if sa != sb:
		return sa < sb
	var ra: int = rank_of(a)
	var rb: int = rank_of(b)
	if ra != rb:
		return ra < rb
	return a < b


static func _compare_by_rank(a: int, b: int) -> bool:
	var ra: int = rank_of(a)
	var rb: int = rank_of(b)
	if ra != rb:
		return ra < rb
	var sa: int = int(suit_of(a))
	var sb: int = int(suit_of(b))
	if sa != sb:
		return sa < sb
	return a < b


static func remove_instances(
	source: PackedInt32Array, to_remove: PackedInt32Array
) -> PackedInt32Array:
	var remove_set: Dictionary = {}
	for c in to_remove:
		remove_set[c] = true
	var out: PackedInt32Array = PackedInt32Array()
	for c in source:
		if not remove_set.has(c):
			out.append(c)
	return out


static func contains_instance(cards: PackedInt32Array, target: int) -> bool:
	for c in cards:
		if c == target:
			return true
	return false

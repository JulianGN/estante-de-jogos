class_name CardTypes
extends RefCounted
## Modelos e utilitários compartilhados de baralho padrão (52 cartas) para jogos de cartas.

enum Suit { SPADES, HEARTS, CLUBS, DIAMONDS }
enum SuitColor { BLACK, RED }

const DECK_SIZE: int = 52
const RANKS_PER_SUIT: int = 13
const SUIT_COUNT: int = 4
const RANK_ACE: int = 1
const RANK_JACK: int = 11
const RANK_QUEEN: int = 12
const RANK_KING: int = 13


static func make_card(suit: Suit, rank: int) -> int:
	if rank < RANK_ACE or rank > RANK_KING:
		return -1
	var suit_idx: int = int(suit)
	if suit_idx < 0 or suit_idx >= SUIT_COUNT:
		return -1
	return suit_idx * RANKS_PER_SUIT + (rank - 1)


static func is_valid_card(card_id: int) -> bool:
	return card_id >= 0 and card_id < DECK_SIZE


@warning_ignore("integer_division")
static func suit_of(card_id: int) -> Suit:
	if not is_valid_card(card_id):
		return Suit.SPADES
	return (card_id / RANKS_PER_SUIT) as Suit


static func rank_of(card_id: int) -> int:
	if not is_valid_card(card_id):
		return 0
	return (card_id % RANKS_PER_SUIT) + 1


static func color_of(card_id: int) -> SuitColor:
	return suit_color(suit_of(card_id))


static func suit_color(suit: Suit) -> SuitColor:
	if suit == Suit.HEARTS or suit == Suit.DIAMONDS:
		return SuitColor.RED
	return SuitColor.BLACK


static func is_opposite_color(card_a: int, card_b: int) -> bool:
	if not is_valid_card(card_a) or not is_valid_card(card_b):
		return false
	return color_of(card_a) != color_of(card_b)


static func rank_label(rank: int) -> String:
	var label: String = ""
	match rank:
		RANK_ACE:
			label = "A"
		RANK_JACK:
			label = "J"
		RANK_QUEEN:
			label = "Q"
		RANK_KING:
			label = "K"
		_:
			if rank >= 2 and rank <= 10:
				label = str(rank)
	return label


static func suit_symbol(suit: Suit) -> String:
	var symbol: String = "♠"
	match suit:
		Suit.SPADES:
			symbol = "♠"
		Suit.HEARTS:
			symbol = "♥"
		Suit.CLUBS:
			symbol = "♣"
		Suit.DIAMONDS:
			symbol = "♦"
	return symbol


static func card_label(card_id: int) -> String:
	if not is_valid_card(card_id):
		return ""
	return "%s%s" % [rank_label(rank_of(card_id)), suit_symbol(suit_of(card_id))]


static func all_suits() -> Array[Suit]:
	return [Suit.SPADES, Suit.HEARTS, Suit.CLUBS, Suit.DIAMONDS]


static func create_standard_deck(deck_count: int = 1) -> PackedInt32Array:
	var count: int = maxi(1, deck_count)
	var cards: PackedInt32Array = PackedInt32Array()
	cards.resize(count * DECK_SIZE)
	var idx: int = 0
	for _d in range(count):
		for card_id in range(DECK_SIZE):
			cards[idx] = card_id
			idx += 1
	return cards


static func shuffle_cards(cards: PackedInt32Array, rng: RandomNumberGenerator) -> PackedInt32Array:
	var result: PackedInt32Array = cards.duplicate()
	if rng == null or result.size() <= 1:
		return result
	for i in range(result.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: int = result[i]
		result[i] = result[j]
		result[j] = tmp
	return result

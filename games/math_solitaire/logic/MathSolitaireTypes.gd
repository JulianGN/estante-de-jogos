extends RefCounted
## Constantes, enums e perfis de dificuldade do Math Solitaire (pack-ready, sem class_name).

enum CardKind { ANSWER, EQUATION }
enum Zone { STOCK, WASTE, FOUNDATION, TABLEAU }
enum Op { NONE, ADD, SUB, MUL, DIV }

const GAME_ID: String = "math_solitaire"
const TABLEAU_COUNT: int = 4
const MAX_FOUNDATION_SLOTS: int = 4
const HARD_MOVE_LIMIT: int = 100


static func get_profile(difficulty: CoreTypes.Difficulty) -> Dictionary:
	var profile: Dictionary = {
		"group_count": 7,
		"equations_per_group": 4,
		"foundation_slots": 3,
		"tableau_deal": PackedInt32Array([2, 3, 3, 4]),
		"ops": PackedInt32Array([Op.ADD, Op.SUB, Op.MUL]),
		"min_target": 6,
		"max_target": 36,
		"move_limit": 0,
		"max_hints": 3,
		"summary": "7 grupos • + − × • Livre",
	}
	match difficulty:
		CoreTypes.Difficulty.EASY:
			profile = {
				"group_count": 5,
				"equations_per_group": 3,
				"foundation_slots": 4,
				"tableau_deal": PackedInt32Array([1, 2, 2, 3]),
				"ops": PackedInt32Array([Op.ADD, Op.SUB]),
				"min_target": 4,
				"max_target": 20,
				"move_limit": 0,
				"max_hints": -1,
				"summary": "5 grupos • + − • Livre",
			}
		CoreTypes.Difficulty.HARD:
			profile = {
				"group_count": 9,
				"equations_per_group": 4,
				"foundation_slots": 3,
				"tableau_deal": PackedInt32Array([3, 4, 4, 5]),
				"ops": PackedInt32Array([Op.ADD, Op.SUB, Op.MUL, Op.DIV]),
				"min_target": 8,
				"max_target": 64,
				"move_limit": HARD_MOVE_LIMIT,
				"max_hints": 1,
				"summary": "9 grupos • + − × ÷ • 100 jogadas",
			}
	return profile


static func difficulty_summary(difficulty: CoreTypes.Difficulty) -> String:
	return str(get_profile(difficulty).get("summary", ""))


static func op_symbol(op: int) -> String:
	var sym: String = ""
	match op:
		Op.ADD:
			sym = "+"
		Op.SUB:
			sym = "−"
		Op.MUL:
			sym = "×"
		Op.DIV:
			sym = "÷"
	return sym


static func make_card(
	card_id: int,
	kind: int,
	value: int,
	expression: String,
	op: int = Op.NONE,
) -> Dictionary:
	return {
		"id": card_id,
		"kind": kind,
		"value": value,
		"expression": expression,
		"op": op,
	}


static func is_valid_card_dict(card: Variant) -> bool:
	if not card is Dictionary:
		return false
	var dict: Dictionary = card as Dictionary
	if (
		not dict.has("id")
		or not dict.has("kind")
		or not dict.has("value")
		or not dict.has("expression")
		or not dict.has("op")
	):
		return false
	var kind: int = int(dict["kind"])
	var op: int = int(dict["op"])
	if kind != CardKind.ANSWER and kind != CardKind.EQUATION:
		return false
	if op < Op.NONE or op > Op.DIV:
		return false
	if str(dict["expression"]).strip_edges().is_empty():
		return false
	return int(dict["id"]) >= 0

extends RefCounted
## Constantes, enums e helpers de índice/bitmask do KenKen (pack-ready, sem class_name).

enum Op { NONE, ADD, SUB, MUL, DIV }

const GAME_ID: String = "kenken"
const MIN_SIZE: int = 4
const MAX_SIZE: int = 6
const MAX_MISTAKES: int = 3
const SAVE_SCHEMA_VERSION: int = 1


static func board_size_for(difficulty: CoreTypes.Difficulty) -> int:
	var n: int = 5
	match difficulty:
		CoreTypes.Difficulty.EASY:
			n = 4
		CoreTypes.Difficulty.MEDIUM:
			n = 5
		CoreTypes.Difficulty.HARD:
			n = 6
	return n


static func max_cage_size_for(difficulty: CoreTypes.Difficulty) -> int:
	if difficulty == CoreTypes.Difficulty.HARD:
		return 4
	return 3


static func allowed_ops_for(difficulty: CoreTypes.Difficulty) -> Array[int]:
	var ops: Array[int] = [Op.ADD, Op.SUB]
	if difficulty == CoreTypes.Difficulty.MEDIUM:
		ops.append(Op.MUL)
	elif difficulty == CoreTypes.Difficulty.HARD:
		ops.append(Op.MUL)
		ops.append(Op.DIV)
	return ops


static func hint_limit_for(difficulty: CoreTypes.Difficulty) -> int:
	var limit: int = 3
	match difficulty:
		CoreTypes.Difficulty.EASY:
			limit = -1
		CoreTypes.Difficulty.MEDIUM:
			limit = 3
		CoreTypes.Difficulty.HARD:
			limit = 1
	return limit


static func difficulty_summary(difficulty: CoreTypes.Difficulty) -> String:
	var summary: String = "5×5 • + − ×"
	match difficulty:
		CoreTypes.Difficulty.EASY:
			summary = "4×4 • + −"
		CoreTypes.Difficulty.MEDIUM:
			summary = "5×5 • + − ×"
		CoreTypes.Difficulty.HARD:
			summary = "6×6 • + − × ÷"
	return summary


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


static func format_clue(target: int, op: int) -> String:
	return "%d%s" % [target, op_symbol(op)]


static func index_of(row: int, col: int, size: int) -> int:
	return row * size + col


@warning_ignore("integer_division")
static func row_of(index: int, size: int) -> int:
	if size <= 0:
		return 0
	return index / size


static func col_of(index: int, size: int) -> int:
	if size <= 0:
		return 0
	return index % size


static func bit(digit: int) -> int:
	return 1 << (digit - 1)


static func all_mask(size: int) -> int:
	return (1 << clampi(size, 0, MAX_SIZE)) - 1


static func popcount(mask: int) -> int:
	var count: int = 0
	var v: int = mask
	while v != 0:
		v &= v - 1
		count += 1
	return count


static func digits_of(mask: int, size: int) -> PackedInt32Array:
	var result: PackedInt32Array = PackedInt32Array()
	for d in range(1, size + 1):
		if (mask & bit(d)) != 0:
			result.append(d)
	return result


static func cell_label(index: int, size: int) -> String:
	return "L%dC%d" % [row_of(index, size) + 1, col_of(index, size) + 1]

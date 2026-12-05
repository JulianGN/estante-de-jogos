extends RefCounted
## Constantes, enums e helpers de grade/valores do 2048 (RefCounted puro, sem class_name).

enum Direction { UP, DOWN, LEFT, RIGHT }

const GAME_ID: String = "2048"
const TARGET_TILE: int = 2048
const CLASSIC_SIZE: int = 4
const EASY_SIZE: int = 5
const UNDO_HISTORY_LIMIT: int = 30
const MEDIUM_MAX_UNDOS: int = 3
const HARD_MAX_UNDOS: int = 0
const CLASSIC_FOUR_CHANCE: float = 0.10
const HARD_FOUR_CHANCE: float = 0.25


static func board_size_for(difficulty: CoreTypes.Difficulty) -> int:
	if difficulty == CoreTypes.Difficulty.EASY:
		return EASY_SIZE
	return CLASSIC_SIZE


static func target_tile_for(_difficulty: CoreTypes.Difficulty) -> int:
	return TARGET_TILE


static func max_undos_for(difficulty: CoreTypes.Difficulty) -> int:
	match difficulty:
		CoreTypes.Difficulty.EASY:
			return -1
		CoreTypes.Difficulty.HARD:
			return HARD_MAX_UNDOS
		_:
			return MEDIUM_MAX_UNDOS


static func four_chance_for(difficulty: CoreTypes.Difficulty) -> float:
	if difficulty == CoreTypes.Difficulty.HARD:
		return HARD_FOUR_CHANCE
	return CLASSIC_FOUR_CHANCE


static func index_of(row: int, col: int, board_size: int) -> int:
	return row * board_size + col


@warning_ignore("integer_division")
static func row_of(index: int, board_size: int) -> int:
	if board_size <= 0:
		return 0
	return index / board_size


static func col_of(index: int, board_size: int) -> int:
	if board_size <= 0:
		return 0
	return index % board_size


static func empty_board(board_size: int) -> PackedInt32Array:
	var board: PackedInt32Array = PackedInt32Array()
	var total: int = maxi(0, board_size * board_size)
	var err: Error = board.resize(total)
	if err != OK:
		return PackedInt32Array()
	board.fill(0)
	return board


static func is_valid_tile_value(value: int) -> bool:
	if value == 0:
		return true
	return value >= 2 and (value & (value - 1)) == 0


static func format_score(value: int) -> String:
	var raw: String = str(maxi(0, value))
	var length: int = raw.length()
	if length <= 3:
		return raw
	var parts: PackedStringArray = PackedStringArray()
	var idx: int = length
	while idx > 0:
		var start: int = maxi(0, idx - 3)
		parts.append(raw.substr(start, idx - start))
		idx = start
	parts.reverse()
	return ".".join(parts)

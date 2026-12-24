extends RefCounted
## Constantes, máscaras de bits e helpers puros do Aqueduto (pack-ready, sem class_name).

enum PipeKind { EMPTY, END, STRAIGHT, CORNER, TEE, CROSS }

const GAME_ID: String = "pipes"

const DIR_TOP: int = 1
const DIR_RIGHT: int = 2
const DIR_BOTTOM: int = 4
const DIR_LEFT: int = 8
const ALL_DIRS: Array[int] = [DIR_TOP, DIR_RIGHT, DIR_BOTTOM, DIR_LEFT]

const DIFFICULTY_EASY: int = 0
const DIFFICULTY_MEDIUM: int = 1
const DIFFICULTY_HARD: int = 2


static func dir_delta(dir_bit: int) -> Vector2i:
	match dir_bit:
		DIR_TOP:
			return Vector2i(0, -1)
		DIR_RIGHT:
			return Vector2i(1, 0)
		DIR_BOTTOM:
			return Vector2i(0, 1)
		DIR_LEFT:
			return Vector2i(-1, 0)
	return Vector2i.ZERO


static func opposite_dir(dir_bit: int) -> int:
	match dir_bit:
		DIR_TOP:
			return DIR_BOTTOM
		DIR_RIGHT:
			return DIR_LEFT
		DIR_BOTTOM:
			return DIR_TOP
		DIR_LEFT:
			return DIR_RIGHT
	return 0


static func rotate_mask_once(mask: int) -> int:
	var m: int = mask & 15
	return ((m << 1) | (m >> 3)) & 15


static func rotate_mask(mask: int, quarter_turns: int) -> int:
	var turns: int = posmod(quarter_turns, 4)
	var out: int = mask & 15
	for _i in range(turns):
		out = ((out << 1) | (out >> 3)) & 15
	return out


static func connection_count(mask: int) -> int:
	var m: int = mask & 15
	var count: int = 0
	for bit: int in ALL_DIRS:
		if (m & bit) != 0:
			count += 1
	return count


static func kind_from_mask(mask: int) -> PipeKind:
	var m: int = mask & 15
	var cnt: int = connection_count(m)
	match cnt:
		0:
			return PipeKind.EMPTY
		1:
			return PipeKind.END
		2:
			if m == (DIR_TOP | DIR_BOTTOM) or m == (DIR_LEFT | DIR_RIGHT):
				return PipeKind.STRAIGHT
			return PipeKind.CORNER
		3:
			return PipeKind.TEE
		_:
			return PipeKind.CROSS


## Menor número de giros horários (0..3) para transformar current_mask em target_mask.
static func min_clockwise_turns(current_mask: int, target_mask: int) -> int:
	var cur: int = current_mask & 15
	var tgt: int = target_mask & 15
	for turns in range(4):
		if rotate_mask(cur, turns) == tgt:
			return turns
	return 0


static func difficulty_label(difficulty: int) -> String:
	match difficulty:
		DIFFICULTY_EASY:
			return "Fácil"
		DIFFICULTY_HARD:
			return "Difícil"
		_:
			return "Médio"


static func difficulty_key(difficulty: int) -> String:
	match difficulty:
		DIFFICULTY_EASY:
			return "easy"
		DIFFICULTY_HARD:
			return "hard"
		_:
			return "medium"

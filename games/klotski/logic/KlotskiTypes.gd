extends RefCounted
## Constantes, enums e utilitários puros do Klotski (pack-ready, sem class_name).

enum PieceKind { GOAL, VERTICAL, HORIZONTAL, SINGLE }

const GAME_ID: String = "klotski"
const BOARD_COLS: int = 4
const BOARD_ROWS: int = 5
const BOARD_CELLS: int = 20
const EXIT_COL: int = 1
const EXIT_ROW: int = 3
const EXIT_WIDTH: int = 2

const DIFFICULTY_EASY: int = 0
const DIFFICULTY_MEDIUM: int = 1
const DIFFICULTY_HARD: int = 2


static func piece_width(kind: PieceKind) -> int:
	match kind:
		PieceKind.GOAL, PieceKind.HORIZONTAL:
			return 2
		_:
			return 1


static func piece_height(kind: PieceKind) -> int:
	match kind:
		PieceKind.GOAL, PieceKind.VERTICAL:
			return 2
		_:
			return 1


static func kind_to_key(kind: PieceKind) -> String:
	match kind:
		PieceKind.GOAL:
			return "goal"
		PieceKind.VERTICAL:
			return "vertical"
		PieceKind.HORIZONTAL:
			return "horizontal"
		_:
			return "single"


static func kind_from_key(key: String) -> PieceKind:
	match key.strip_edges().to_lower():
		"goal":
			return PieceKind.GOAL
		"vertical":
			return PieceKind.VERTICAL
		"horizontal":
			return PieceKind.HORIZONTAL
		_:
			return PieceKind.SINGLE


static func kind_label(kind: PieceKind) -> String:
	match kind:
		PieceKind.GOAL:
			return "Bloco principal"
		PieceKind.VERTICAL:
			return "Bloco vertical"
		PieceKind.HORIZONTAL:
			return "Bloco horizontal"
		_:
			return "Bloco simples"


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


static func clamp_difficulty(difficulty: int) -> int:
	return clampi(difficulty, DIFFICULTY_EASY, DIFFICULTY_HARD)

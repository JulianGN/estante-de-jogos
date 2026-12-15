extends RefCounted
## Constantes, enums e helpers de dificuldade do Resta Um (RefCounted puro, sem class_name).

enum BoardShape { TRIANGULAR, ENGLISH, EUROPEAN }
enum CellState { INVALID = -1, EMPTY = 0, PEG = 1 }
enum MatchStatus { PLAYING, WON, LOST }

const GAME_ID: String = "peg_solitaire"
const SAVE_VERSION: int = 1


static func board_shape_for(difficulty: CoreTypes.Difficulty) -> int:
	match difficulty:
		CoreTypes.Difficulty.EASY:
			return BoardShape.TRIANGULAR
		CoreTypes.Difficulty.HARD:
			return BoardShape.EUROPEAN
		_:
			return BoardShape.ENGLISH


static func board_label(shape: int) -> String:
	match shape:
		BoardShape.TRIANGULAR:
			return "Triangular (15)"
		BoardShape.EUROPEAN:
			return "Europeu (37)"
		_:
			return "Inglês (33)"


static func shape_to_key(shape: int) -> String:
	match shape:
		BoardShape.TRIANGULAR:
			return "triangular"
		BoardShape.EUROPEAN:
			return "european"
		_:
			return "english"


static func shape_from_key(key: String) -> int:
	match key.strip_edges().to_lower():
		"triangular":
			return BoardShape.TRIANGULAR
		"european":
			return BoardShape.EUROPEAN
		_:
			return BoardShape.ENGLISH

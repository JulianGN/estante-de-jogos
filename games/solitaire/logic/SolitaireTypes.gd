extends RefCounted
## Constantes e regras por dificuldade do Paciência Klondike (pack-ready, sem class_name).

enum Zone { STOCK, WASTE, FOUNDATION, TABLEAU }

const GAME_ID: String = "solitaire"
const TABLEAU_COUNT: int = 7
const FOUNDATION_COUNT: int = 4
const TOTAL_CARDS: int = 52
const STOCK_INITIAL_CARDS: int = 24
const SAVE_SCHEMA_VERSION: int = 1


static func draw_count_for(difficulty: CoreTypes.Difficulty) -> int:
	if difficulty == CoreTypes.Difficulty.HARD:
		return 3
	return 1


static func uses_solvable_deal(difficulty: CoreTypes.Difficulty) -> bool:
	return difficulty == CoreTypes.Difficulty.EASY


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
	var summary: String = "Compra 1 • Clássico"
	match difficulty:
		CoreTypes.Difficulty.EASY:
			summary = "Compra 1 • Solúvel"
		CoreTypes.Difficulty.MEDIUM:
			summary = "Compra 1 • Clássico"
		CoreTypes.Difficulty.HARD:
			summary = "Compra 3 • Clássico"
	return summary

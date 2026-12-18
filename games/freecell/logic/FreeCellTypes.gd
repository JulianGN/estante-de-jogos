extends RefCounted
## Constantes e regras por dificuldade do FreeCell (pack-ready, sem class_name).

enum Zone { FREE_CELL, FOUNDATION, TABLEAU }

const GAME_ID: String = "freecell"
const FREE_CELL_SLOT_COUNT: int = 4
const FOUNDATION_COUNT: int = 4
const TABLEAU_COUNT: int = 8
const TOTAL_CARDS: int = 52
const EMPTY_CELL: int = -1
const SAVE_SCHEMA_VERSION: int = 1


static func free_cell_count_for(difficulty: CoreTypes.Difficulty) -> int:
	if difficulty == CoreTypes.Difficulty.HARD:
		return 3
	return FREE_CELL_SLOT_COUNT


static func uses_friendly_deal(difficulty: CoreTypes.Difficulty) -> bool:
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
	var summary: String = "4 células • Clássico"
	match difficulty:
		CoreTypes.Difficulty.EASY:
			summary = "4 células • Amigável"
		CoreTypes.Difficulty.MEDIUM:
			summary = "4 células • Clássico"
		CoreTypes.Difficulty.HARD:
			summary = "3 células • Clássico"
	return summary

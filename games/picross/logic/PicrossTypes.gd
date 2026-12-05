extends RefCounted
## Tipos, constantes e helpers de domínio do Picross (pack-ready, sem class_name).

enum CellState { EMPTY, FILLED, CROSSED }
enum ToolMode { FILL, CROSS }
enum RuleMode { CHECKED, FREE }
enum PuzzleSource { CATALOG, PROCEDURAL, CUSTOM }
enum MatchStatus { PLAYING, WON, LOST }

const GAME_ID: String = "picross"
const SCHEMA_VERSION: int = 1
const MIN_DIMENSION: int = 5
const MAX_DIMENSION: int = 15
const DEFAULT_MAX_MISTAKES: int = 3
const MAX_UNDO_HISTORY: int = 100


static func difficulty_dimensions(difficulty: CoreTypes.Difficulty) -> Vector2i:
	match difficulty:
		CoreTypes.Difficulty.EASY:
			return Vector2i(5, 5)
		CoreTypes.Difficulty.HARD:
			return Vector2i(15, 15)
		_:
			return Vector2i(10, 10)


static func difficulty_target_density(difficulty: CoreTypes.Difficulty) -> float:
	match difficulty:
		CoreTypes.Difficulty.EASY:
			return 0.58
		CoreTypes.Difficulty.HARD:
			return 0.54
		_:
			return 0.56


static func rule_mode_to_key(mode: RuleMode) -> String:
	if mode == RuleMode.FREE:
		return "free"
	return "checked"


static func rule_mode_from_key(key: String) -> RuleMode:
	if key.strip_edges().to_lower() == "free":
		return RuleMode.FREE
	return RuleMode.CHECKED


static func rule_mode_label(mode: RuleMode) -> String:
	if mode == RuleMode.FREE:
		return "Modo Livre"
	return "Padrão (3 Erros)"


static func source_to_key(source: PuzzleSource) -> String:
	match source:
		PuzzleSource.CATALOG:
			return "catalog"
		PuzzleSource.CUSTOM:
			return "custom"
		_:
			return "procedural"


static func source_from_key(key: String) -> PuzzleSource:
	match key.strip_edges().to_lower():
		"catalog":
			return PuzzleSource.CATALOG
		"custom":
			return PuzzleSource.CUSTOM
		_:
			return PuzzleSource.PROCEDURAL


static func is_valid_dimensions(width: int, height: int) -> bool:
	return (
		width >= MIN_DIMENSION
		and width <= MAX_DIMENSION
		and height >= MIN_DIMENSION
		and height <= MAX_DIMENSION
	)


static func infer_difficulty(width: int, height: int) -> CoreTypes.Difficulty:
	var max_dim: int = maxi(width, height)
	if max_dim <= 5:
		return CoreTypes.Difficulty.EASY
	if max_dim <= 10:
		return CoreTypes.Difficulty.MEDIUM
	return CoreTypes.Difficulty.HARD

extends RefCounted
## Constantes, configurações e catálogo de símbolos da Senha Lógica (sem class_name).

enum MatchStatus { PLAYING, WON, LOST }
enum SymbolShape { CIRCLE, TRIANGLE, SQUARE, DIAMOND, STAR, DOT, PLUS, HEX }

const GAME_ID: String = "mastermind"
const SAVE_VERSION: int = 1
const EMPTY_SLOT: int = -1

const SYMBOLS: Array[Dictionary] = [
	{
		"id": 0,
		"name": "Rubi",
		"color": Color(0.76, 0.21, 0.20, 1.0),
		"border": Color(0.95, 0.56, 0.52, 1.0),
		"shape": SymbolShape.CIRCLE,
		"dark_ink": false,
	},
	{
		"id": 1,
		"name": "Âmbar",
		"color": Color(0.88, 0.56, 0.16, 1.0),
		"border": Color(0.98, 0.78, 0.45, 1.0),
		"shape": SymbolShape.TRIANGLE,
		"dark_ink": false,
	},
	{
		"id": 2,
		"name": "Esmeralda",
		"color": Color(0.18, 0.54, 0.34, 1.0),
		"border": Color(0.49, 0.80, 0.62, 1.0),
		"shape": SymbolShape.SQUARE,
		"dark_ink": false,
	},
	{
		"id": 3,
		"name": "Safira",
		"color": Color(0.18, 0.42, 0.68, 1.0),
		"border": Color(0.51, 0.72, 0.94, 1.0),
		"shape": SymbolShape.DIAMOND,
		"dark_ink": false,
	},
	{
		"id": 4,
		"name": "Ametista",
		"color": Color(0.50, 0.29, 0.60, 1.0),
		"border": Color(0.77, 0.59, 0.88, 1.0),
		"shape": SymbolShape.STAR,
		"dark_ink": false,
	},
	{
		"id": 5,
		"name": "Marfim",
		"color": Color(0.95, 0.90, 0.80, 1.0),
		"border": Color(0.72, 0.59, 0.43, 1.0),
		"shape": SymbolShape.DOT,
		"dark_ink": true,
	},
	{
		"id": 6,
		"name": "Turquesa",
		"color": Color(0.14, 0.56, 0.58, 1.0),
		"border": Color(0.48, 0.84, 0.85, 1.0),
		"shape": SymbolShape.PLUS,
		"dark_ink": false,
	},
	{
		"id": 7,
		"name": "Bronze",
		"color": Color(0.56, 0.30, 0.16, 1.0),
		"border": Color(0.83, 0.57, 0.39, 1.0),
		"shape": SymbolShape.HEX,
		"dark_ink": false,
	},
]


static func config_for(difficulty: CoreTypes.Difficulty) -> Dictionary:
	match difficulty:
		CoreTypes.Difficulty.EASY:
			return {
				"code_length": 4,
				"symbol_count": 6,
				"allow_duplicates": false,
				"max_attempts": 10,
				"max_hints": 2,
				"label": "4 pinos • sem repetição",
			}
		CoreTypes.Difficulty.HARD:
			return {
				"code_length": 5,
				"symbol_count": 8,
				"allow_duplicates": true,
				"max_attempts": 12,
				"max_hints": 1,
				"label": "5 pinos • 8 símbolos",
			}
		_:
			return {
				"code_length": 4,
				"symbol_count": 6,
				"allow_duplicates": true,
				"max_attempts": 10,
				"max_hints": 1,
				"label": "4 pinos • com repetição",
			}


static func symbol_info(symbol_id: int) -> Dictionary:
	if symbol_id >= 0 and symbol_id < SYMBOLS.size():
		return SYMBOLS[symbol_id] as Dictionary
	return SYMBOLS[0] as Dictionary


static func empty_guess(length: int) -> PackedInt32Array:
	var guess: PackedInt32Array = PackedInt32Array()
	var err: Error = guess.resize(maxi(0, length))
	if err != OK:
		return PackedInt32Array()
	guess.fill(EMPTY_SLOT)
	return guess

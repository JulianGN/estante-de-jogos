class_name BackgammonTypes
extends RefCounted

enum Player { PLAYER_ONE, PLAYER_TWO }
enum VictoryType { NONE, SINGLE, GAMMON, BACKGAMMON }

const BOARD_SIZE: int = 24
const CHECKERS_PER_PLAYER: int = 15
const BAR_POINT: int = -1
const BEAR_OFF_POINT: int = 24
const MIN_DIE: int = 1
const MAX_DIE: int = 6
const BAR_PIP_VALUE: int = 25


static func player_sign(player: Player) -> int:
	return 1 if player == Player.PLAYER_ONE else -1


static func opponent_of(player: Player) -> Player:
	if player == Player.PLAYER_ONE:
		return Player.PLAYER_TWO
	return Player.PLAYER_ONE


static func victory_multiplier(victory: VictoryType) -> int:
	match victory:
		VictoryType.SINGLE:
			return 1
		VictoryType.GAMMON:
			return 2
		VictoryType.BACKGAMMON:
			return 3
	return 0


static func victory_label(victory: VictoryType) -> String:
	match victory:
		VictoryType.SINGLE:
			return "Simples"
		VictoryType.GAMMON:
			return "Gammon"
		VictoryType.BACKGAMMON:
			return "Backgammon"
	return ""

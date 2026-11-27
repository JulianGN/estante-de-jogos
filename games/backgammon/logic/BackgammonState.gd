class_name BackgammonState
extends RefCounted

var points: PackedInt32Array = PackedInt32Array()
var bar_player: int = 0
var bar_ai: int = 0
var off_player: int = 0
var off_ai: int = 0
var current_turn: BackgammonTypes.Player = BackgammonTypes.Player.PLAYER_ONE
var remaining_dice: PackedInt32Array = PackedInt32Array()


func _init() -> void:
	var resize_err: int = points.resize(BackgammonTypes.BOARD_SIZE)
	if resize_err == OK:
		points.fill(0)


static func create_initial(
	starting_player: BackgammonTypes.Player = BackgammonTypes.Player.PLAYER_ONE,
) -> BackgammonState:
	var state: BackgammonState = BackgammonState.new()
	state.current_turn = starting_player

	# Jogador 1 (positivo) move 23 -> 0
	state.points[23] = 2
	state.points[12] = 5
	state.points[7] = 3
	state.points[5] = 5

	# Jogador 2 / IA (negativo) move 0 -> 23
	state.points[0] = -2
	state.points[11] = -5
	state.points[16] = -3
	state.points[18] = -5
	return state


static func create_empty(
	starting_player: BackgammonTypes.Player = BackgammonTypes.Player.PLAYER_ONE,
) -> BackgammonState:
	var state: BackgammonState = BackgammonState.new()
	state.current_turn = starting_player
	return state


func clone() -> BackgammonState:
	var copy: BackgammonState = BackgammonState.new()
	copy.points = points.duplicate()
	copy.bar_player = bar_player
	copy.bar_ai = bar_ai
	copy.off_player = off_player
	copy.off_ai = off_ai
	copy.current_turn = current_turn
	copy.remaining_dice = remaining_dice.duplicate()
	return copy


func get_checker_count(point_index: int, player: BackgammonTypes.Player) -> int:
	if point_index < 0 or point_index >= points.size():
		return 0
	var signed_val: int = points[point_index] * BackgammonTypes.player_sign(player)
	return maxi(0, signed_val)


func get_bar(player: BackgammonTypes.Player) -> int:
	return bar_player if player == BackgammonTypes.Player.PLAYER_ONE else bar_ai


func set_bar(player: BackgammonTypes.Player, count: int) -> void:
	if player == BackgammonTypes.Player.PLAYER_ONE:
		bar_player = count
	else:
		bar_ai = count


func get_off(player: BackgammonTypes.Player) -> int:
	return off_player if player == BackgammonTypes.Player.PLAYER_ONE else off_ai


func set_off(player: BackgammonTypes.Player, count: int) -> void:
	if player == BackgammonTypes.Player.PLAYER_ONE:
		off_player = count
	else:
		off_ai = count


func get_total_checkers(player: BackgammonTypes.Player) -> int:
	var total: int = get_bar(player) + get_off(player)
	for i in range(points.size()):
		total += get_checker_count(i, player)
	return total


func get_pip_count(player: BackgammonTypes.Player) -> int:
	var pips: int = get_bar(player) * BackgammonTypes.BAR_PIP_VALUE
	for i in range(points.size()):
		var count: int = get_checker_count(i, player)
		if count > 0:
			var dist: int = (
				(i + 1)
				if player == BackgammonTypes.Player.PLAYER_ONE
				else (BackgammonTypes.BOARD_SIZE - i)
			)
			pips += count * dist
	return pips


func all_checkers_in_home_board(player: BackgammonTypes.Player) -> bool:
	if get_bar(player) > 0:
		return false
	if player == BackgammonTypes.Player.PLAYER_ONE:
		for i in range(6, BackgammonTypes.BOARD_SIZE):
			if get_checker_count(i, player) > 0:
				return false
		return true
	for i in range(0, 18):
		if get_checker_count(i, player) > 0:
			return false
	return true


func has_checker_in_opponent_home(player: BackgammonTypes.Player) -> bool:
	if player == BackgammonTypes.Player.PLAYER_ONE:
		for i in range(18, BackgammonTypes.BOARD_SIZE):
			if get_checker_count(i, player) > 0:
				return true
		return false
	for i in range(0, 6):
		if get_checker_count(i, player) > 0:
			return true
	return false


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	if points.size() != BackgammonTypes.BOARD_SIZE:
		errors.append("Tabuleiro deve possuir exatamente 24 casas.")
	if bar_player < 0 or bar_ai < 0 or off_player < 0 or off_ai < 0:
		errors.append("Contadores de barra e retirada não podem ser negativos.")

	var total_p1: int = get_total_checkers(BackgammonTypes.Player.PLAYER_ONE)
	if total_p1 != BackgammonTypes.CHECKERS_PER_PLAYER:
		errors.append("Jogador 1 deve possuir 15 peças (encontradas: %d)." % total_p1)

	var total_p2: int = get_total_checkers(BackgammonTypes.Player.PLAYER_TWO)
	if total_p2 != BackgammonTypes.CHECKERS_PER_PLAYER:
		errors.append("Jogador 2 deve possuir 15 peças (encontradas: %d)." % total_p2)

	if remaining_dice.size() > 4:
		errors.append("Quantidade inválida de dados restantes (%d)." % remaining_dice.size())
	for die_val in remaining_dice:
		if die_val < BackgammonTypes.MIN_DIE or die_val > BackgammonTypes.MAX_DIE:
			errors.append("Valor de dado inválido: %d." % die_val)
	return errors


func is_valid() -> bool:
	return validate().is_empty()


func get_state_key() -> String:
	var parts: PackedStringArray = PackedStringArray()
	for val in points:
		parts.append(str(val))
	return (
		"%s|bp=%d|ba=%d|op=%d|oa=%d|t=%d"
		% [",".join(parts), bar_player, bar_ai, off_player, off_ai, current_turn]
	)


func switch_turn(next_dice: PackedInt32Array = PackedInt32Array()) -> void:
	current_turn = BackgammonTypes.opponent_of(current_turn)
	remaining_dice = next_dice.duplicate()

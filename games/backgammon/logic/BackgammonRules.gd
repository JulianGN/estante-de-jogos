class_name BackgammonRules
extends RefCounted


static func expand_dice(die_a: int, die_b: int) -> PackedInt32Array:
	if not _is_valid_die(die_a) or not _is_valid_die(die_b):
		return PackedInt32Array()
	if die_a == die_b:
		return PackedInt32Array([die_a, die_a, die_a, die_a])
	return PackedInt32Array([die_a, die_b])


static func normalize_dice(
	dice: PackedInt32Array,
	expand_doubles: bool = true,
) -> PackedInt32Array:
	if dice.is_empty() or dice.size() > 4:
		return PackedInt32Array()
	for die_val in dice:
		if not _is_valid_die(die_val):
			return PackedInt32Array()
	if expand_doubles and dice.size() == 2 and dice[0] == dice[1]:
		return PackedInt32Array([dice[0], dice[0], dice[0], dice[0]])
	return dice.duplicate()


static func roll_dice(rng: RandomNumberGenerator = null) -> PackedInt32Array:
	var generator: RandomNumberGenerator = rng
	if generator == null:
		generator = RandomNumberGenerator.new()
		generator.randomize()
	var d1: int = generator.randi_range(BackgammonTypes.MIN_DIE, BackgammonTypes.MAX_DIE)
	var d2: int = generator.randi_range(BackgammonTypes.MIN_DIE, BackgammonTypes.MAX_DIE)
	return PackedInt32Array([d1, d2])


static func get_entry_point_for_die(player: BackgammonTypes.Player, die_value: int) -> int:
	if player == BackgammonTypes.Player.PLAYER_ONE:
		return BackgammonTypes.BOARD_SIZE - die_value
	return die_value - 1


static func is_point_blocked(
	state: BackgammonState,
	point_index: int,
	player: BackgammonTypes.Player,
) -> bool:
	var opponent: BackgammonTypes.Player = BackgammonTypes.opponent_of(player)
	return state.get_checker_count(point_index, opponent) >= 2


static func is_opponent_blot(
	state: BackgammonState,
	point_index: int,
	player: BackgammonTypes.Player,
) -> bool:
	var opponent: BackgammonTypes.Player = BackgammonTypes.opponent_of(player)
	return state.get_checker_count(point_index, opponent) == 1


static func get_single_die_moves(
	state: BackgammonState,
	die_value: int,
	player: BackgammonTypes.Player,
) -> Array[BackgammonMove]:
	var moves: Array[BackgammonMove] = []
	if state == null or not _is_valid_die(die_value) or is_game_over(state):
		return moves

	if state.get_bar(player) > 0:
		var entry_point: int = get_entry_point_for_die(player, die_value)
		if not is_point_blocked(state, entry_point, player):
			var hit: bool = is_opponent_blot(state, entry_point, player)
			moves.append(
				BackgammonMove.create(BackgammonTypes.BAR_POINT, entry_point, die_value, hit)
			)
		return moves

	var can_bear_off: bool = state.all_checkers_in_home_board(player)
	for point_idx in range(BackgammonTypes.BOARD_SIZE):
		if state.get_checker_count(point_idx, player) <= 0:
			continue
		var move: BackgammonMove = _try_build_board_move(
			state, point_idx, die_value, player, can_bear_off
		)
		if move != null:
			moves.append(move)
	return moves


static func apply_move(state: BackgammonState, move: BackgammonMove) -> BackgammonState:
	var next: BackgammonState = state.clone()
	var player: BackgammonTypes.Player = next.current_turn
	var sign: int = BackgammonTypes.player_sign(player)
	var opponent: BackgammonTypes.Player = BackgammonTypes.opponent_of(player)

	if move.is_from_bar():
		next.set_bar(player, next.get_bar(player) - 1)
	else:
		next.points[move.from_point] -= sign

	if move.is_bear_off():
		next.set_off(player, next.get_off(player) + 1)
	elif next.get_checker_count(move.to_point, opponent) == 1:
		next.points[move.to_point] = sign
		next.set_bar(opponent, next.get_bar(opponent) + 1)
	else:
		next.points[move.to_point] += sign

	next.remaining_dice = _remove_first_die(next.remaining_dice, move.die_value)
	return next


static func apply_sequence(
	state: BackgammonState,
	sequence: BackgammonTurnSequence,
) -> BackgammonState:
	var current: BackgammonState = state.clone()
	if sequence == null:
		return current
	for move in sequence.moves:
		current = apply_move(current, move)
	return current


static func get_all_legal_turn_sequences(
	state: BackgammonState,
	dice: PackedInt32Array,
	deduplicate_states: bool = true,
	expand_doubles: bool = true,
) -> Array[BackgammonTurnSequence]:
	if state == null or is_game_over(state):
		return []

	var normalized: PackedInt32Array = normalize_dice(dice, expand_doubles)
	if normalized.is_empty():
		return []

	var raw_sequences: Array[BackgammonTurnSequence] = []
	var current_moves: Array[BackgammonMove] = []
	var visited: Dictionary = {}
	_explore_sequences(
		state, normalized, current_moves, raw_sequences, visited, deduplicate_states, ""
	)

	return _filter_official_sequences(raw_sequences, deduplicate_states)


static func get_legal_first_moves(
	state: BackgammonState,
	remaining_dice: PackedInt32Array,
) -> Array[BackgammonMove]:
	var first_moves: Array[BackgammonMove] = []
	var sequences: Array[BackgammonTurnSequence] = get_all_legal_turn_sequences(
		state, remaining_dice, false, false
	)
	var seen_keys: Dictionary = {}
	for seq in sequences:
		var first_move: BackgammonMove = seq.get_first_move()
		if first_move != null:
			var key: String = first_move.to_key()
			if not seen_keys.has(key):
				seen_keys[key] = true
				first_moves.append(first_move)
	return first_moves


static func get_legal_moves_from(
	state: BackgammonState,
	remaining_dice: PackedInt32Array,
	from_point: int,
) -> Array[BackgammonMove]:
	var filtered: Array[BackgammonMove] = []
	var all_first: Array[BackgammonMove] = get_legal_first_moves(state, remaining_dice)
	for move in all_first:
		if move.from_point == from_point:
			filtered.append(move)
	return filtered


static func is_game_over(state: BackgammonState) -> bool:
	if state == null:
		return false
	return (
		state.off_player >= BackgammonTypes.CHECKERS_PER_PLAYER
		or state.off_ai >= BackgammonTypes.CHECKERS_PER_PLAYER
	)


static func get_winner(state: BackgammonState) -> BackgammonTypes.Player:
	if state.off_player >= BackgammonTypes.CHECKERS_PER_PLAYER:
		return BackgammonTypes.Player.PLAYER_ONE
	return BackgammonTypes.Player.PLAYER_TWO


static func get_victory_type(state: BackgammonState) -> BackgammonTypes.VictoryType:
	if not is_game_over(state):
		return BackgammonTypes.VictoryType.NONE

	var winner: BackgammonTypes.Player = get_winner(state)
	var loser: BackgammonTypes.Player = BackgammonTypes.opponent_of(winner)
	if state.get_off(loser) > 0:
		return BackgammonTypes.VictoryType.SINGLE
	if state.get_bar(loser) > 0 or state.has_checker_in_opponent_home(loser):
		return BackgammonTypes.VictoryType.BACKGAMMON
	return BackgammonTypes.VictoryType.GAMMON


static func _is_valid_die(die_value: int) -> bool:
	return die_value >= BackgammonTypes.MIN_DIE and die_value <= BackgammonTypes.MAX_DIE


static func _try_build_board_move(
	state: BackgammonState,
	point_idx: int,
	die_value: int,
	player: BackgammonTypes.Player,
	can_bear_off: bool,
) -> BackgammonMove:
	var direction: int = -1 if player == BackgammonTypes.Player.PLAYER_ONE else 1
	var target: int = point_idx + (direction * die_value)

	if target >= 0 and target < BackgammonTypes.BOARD_SIZE:
		if is_point_blocked(state, target, player):
			return null
		var hit: bool = is_opponent_blot(state, target, player)
		return BackgammonMove.create(point_idx, target, die_value, hit)

	if not can_bear_off:
		return null

	var dist_to_off: int = (
		(point_idx + 1)
		if player == BackgammonTypes.Player.PLAYER_ONE
		else (BackgammonTypes.BOARD_SIZE - point_idx)
	)
	if die_value == dist_to_off:
		return BackgammonMove.create(point_idx, BackgammonTypes.BEAR_OFF_POINT, die_value, false)

	if die_value > dist_to_off and not _has_higher_home_checker(state, point_idx, player):
		return BackgammonMove.create(point_idx, BackgammonTypes.BEAR_OFF_POINT, die_value, false)

	return null


static func _has_higher_home_checker(
	state: BackgammonState,
	point_idx: int,
	player: BackgammonTypes.Player,
) -> bool:
	if player == BackgammonTypes.Player.PLAYER_ONE:
		for higher in range(point_idx + 1, 6):
			if state.get_checker_count(higher, player) > 0:
				return true
		return false

	for higher in range(18, point_idx):
		if state.get_checker_count(higher, player) > 0:
			return true
	return false


static func _explore_sequences(
	state: BackgammonState,
	dice_left: PackedInt32Array,
	current_moves: Array[BackgammonMove],
	out_sequences: Array[BackgammonTurnSequence],
	visited: Dictionary,
	deduplicate_states: bool,
	first_move_key: String,
) -> void:
	if dice_left.is_empty() or is_game_over(state):
		if not current_moves.is_empty():
			out_sequences.append(BackgammonTurnSequence.create(current_moves, state))
		return

	if not current_moves.is_empty():
		var memo_prefix: String = "" if deduplicate_states else (first_move_key + "|")
		var memo_key: String = (
			"%s%s|%s" % [memo_prefix, state.get_state_key(), _dice_key(dice_left)]
		)
		if visited.has(memo_key):
			return
		visited[memo_key] = true

	var distinct_dice: PackedInt32Array = _get_distinct_dice(dice_left)
	var found_move: bool = false
	for die_val in distinct_dice:
		var legal_moves: Array[BackgammonMove] = get_single_die_moves(
			state, die_val, state.current_turn
		)
		if legal_moves.is_empty():
			continue

		found_move = true
		var next_dice: PackedInt32Array = _remove_first_die(dice_left, die_val)
		for move in legal_moves:
			var next_state: BackgammonState = apply_move(state, move)
			var next_first_key: String = (
				move.to_key() if current_moves.is_empty() else first_move_key
			)
			current_moves.append(move)
			_explore_sequences(
				next_state,
				next_dice,
				current_moves,
				out_sequences,
				visited,
				deduplicate_states,
				next_first_key,
			)
			current_moves.pop_back()

	if not found_move and not current_moves.is_empty():
		out_sequences.append(BackgammonTurnSequence.create(current_moves, state))


static func _filter_official_sequences(
	raw_sequences: Array[BackgammonTurnSequence],
	deduplicate_states: bool,
) -> Array[BackgammonTurnSequence]:
	if raw_sequences.is_empty():
		return []

	var max_len: int = 0
	for seq in raw_sequences:
		max_len = maxi(max_len, seq.get_move_count())

	var max_len_sequences: Array[BackgammonTurnSequence] = []
	var max_single_die: int = 0
	for seq in raw_sequences:
		if seq.get_move_count() == max_len:
			max_len_sequences.append(seq)
			if max_len == 1:
				var first_move: BackgammonMove = seq.get_first_move()
				if first_move != null:
					max_single_die = maxi(max_single_die, first_move.die_value)

	var result: Array[BackgammonTurnSequence] = []
	var seen: Dictionary = {}
	for seq in max_len_sequences:
		if max_len == 1:
			var first_move: BackgammonMove = seq.get_first_move()
			if first_move != null and first_move.die_value < max_single_die:
				continue
		var dedup_key: String = (
			seq.resulting_state.get_state_key() if deduplicate_states else seq.to_key()
		)
		if not seen.has(dedup_key):
			seen[dedup_key] = true
			result.append(seq)
	return result


static func _get_distinct_dice(dice: PackedInt32Array) -> PackedInt32Array:
	var distinct: Array[int] = []
	for die_val in dice:
		if not distinct.has(die_val):
			distinct.append(die_val)
	return PackedInt32Array(distinct)


static func _remove_first_die(dice: PackedInt32Array, die_value: int) -> PackedInt32Array:
	var result: Array[int] = []
	var removed: bool = false
	for val in dice:
		if not removed and val == die_value:
			removed = true
			continue
		result.append(val)
	return PackedInt32Array(result)


static func _dice_key(dice: PackedInt32Array) -> String:
	var sorted_dice: Array[int] = []
	for val in dice:
		sorted_dice.append(val)
	sorted_dice.sort()
	var parts: PackedStringArray = PackedStringArray()
	for val in sorted_dice:
		parts.append(str(val))
	return ",".join(parts)

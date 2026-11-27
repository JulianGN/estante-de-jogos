class_name BackgammonAI
extends RefCounted

const SCORE_WIN_BASE: float = 10000.0

const WEIGHT_RACE_PIP: float = 1.0
const WEIGHT_RACE_OFF: float = 3.5
const WEIGHT_RACE_HOME_BONUS: float = 8.0
const WEIGHT_RACE_LOW_STACK_PENALTY: float = 1.5

const WEIGHT_CONTACT_PIP: float = 0.42
const WEIGHT_CONTACT_OFF: float = 5.0
const WEIGHT_MY_BAR_BASE: float = 26.0
const WEIGHT_BAR_HOME_PENALTY: float = 3.5
const WEIGHT_STACK_PENALTY: float = 1.4
const WEIGHT_SAFE_BLOT: float = 1.2
const WEIGHT_INDIRECT_BLOT: float = 6.0
const WEIGHT_DIRECT_BLOT: float = 13.0
const WEIGHT_DIRECT_ATTACKER: float = 3.0
const WEIGHT_HOME_BLOT_EXTRA: float = 4.5
const WEIGHT_PRIME_TRAPPED_PIECE: float = 3.0

const POINT_BONUSES: Array[float] = [
	0.0,
	2.0,
	3.5,
	5.0,
	8.5,
	11.5,
	9.5,
	8.0,
	6.0,
	4.0,
	2.5,
	2.5,
	2.5,
	4.0,
	1.5,
	1.5,
	1.5,
	1.5,
	3.0,
	5.0,
	8.5,
	8.0,
	5.5,
	3.0,
	1.5,
]


class ScoredSequence:
	extends RefCounted
	var sequence: BackgammonTurnSequence
	var score: float = 0.0

	static func create(p_sequence: BackgammonTurnSequence, p_score: float) -> ScoredSequence:
		var item: ScoredSequence = ScoredSequence.new()
		item.sequence = p_sequence
		item.score = p_score
		return item


static func is_race_position(state: BackgammonState) -> bool:
	if state == null:
		return false
	if state.bar_player > 0 or state.bar_ai > 0:
		return false

	var p1_max_idx: int = -1
	var p2_min_idx: int = BackgammonTypes.BOARD_SIZE
	for i in range(BackgammonTypes.BOARD_SIZE):
		if state.get_checker_count(i, BackgammonTypes.Player.PLAYER_ONE) > 0:
			p1_max_idx = maxi(p1_max_idx, i)
		if state.get_checker_count(i, BackgammonTypes.Player.PLAYER_TWO) > 0:
			p2_min_idx = mini(p2_min_idx, i)

	if p1_max_idx == -1 or p2_min_idx == BackgammonTypes.BOARD_SIZE:
		return true
	return p1_max_idx < p2_min_idx


static func evaluate_state(
	state: BackgammonState,
	ai_player: BackgammonTypes.Player = BackgammonTypes.Player.PLAYER_TWO,
) -> float:
	if state == null:
		return 0.0

	if BackgammonRules.is_game_over(state):
		var winner: BackgammonTypes.Player = BackgammonRules.get_winner(state)
		var victory: BackgammonTypes.VictoryType = BackgammonRules.get_victory_type(state)
		var magnitude: float = SCORE_WIN_BASE * float(BackgammonTypes.victory_multiplier(victory))
		return magnitude if winner == ai_player else -magnitude

	var opponent: BackgammonTypes.Player = BackgammonTypes.opponent_of(ai_player)
	if is_race_position(state):
		return _evaluate_race_player(state, ai_player) - _evaluate_race_player(state, opponent)
	return _evaluate_contact_player(state, ai_player) - _evaluate_contact_player(state, opponent)


static func rank_turn_sequences(
	state: BackgammonState,
	dice: PackedInt32Array,
) -> Array[ScoredSequence]:
	var ranked: Array[ScoredSequence] = []
	if state == null:
		return ranked

	var legal: Array[BackgammonTurnSequence] = BackgammonRules.get_all_legal_turn_sequences(
		state, dice, true, true
	)
	var player: BackgammonTypes.Player = state.current_turn
	for seq in legal:
		var score: float = evaluate_state(seq.resulting_state, player)
		ranked.append(ScoredSequence.create(seq, score))

	ranked.sort_custom(_compare_scored_desc)
	return ranked


static func choose_turn_sequence(
	state: BackgammonState,
	dice: PackedInt32Array,
	difficulty: CoreTypes.Difficulty = CoreTypes.Difficulty.MEDIUM,
	rng: RandomNumberGenerator = null,
) -> BackgammonTurnSequence:
	var ranked: Array[ScoredSequence] = rank_turn_sequences(state, dice)
	if ranked.is_empty():
		return null
	if ranked.size() == 1 or difficulty == CoreTypes.Difficulty.HARD:
		return ranked[0].sequence

	var generator: RandomNumberGenerator = rng
	if generator == null:
		generator = RandomNumberGenerator.new()
		generator.randomize()

	var count: int = ranked.size()
	if difficulty == CoreTypes.Difficulty.MEDIUM:
		var top_limit: int = mini(2, count - 1)
		return ranked[generator.randi_range(0, top_limit)].sequence

	var start_idx: int = count / 2
	return ranked[generator.randi_range(start_idx, count - 1)].sequence


static func _evaluate_race_player(
	state: BackgammonState,
	player: BackgammonTypes.Player,
) -> float:
	var score: float = -float(state.get_pip_count(player)) * WEIGHT_RACE_PIP
	score += float(state.get_off(player)) * WEIGHT_RACE_OFF
	if state.all_checkers_in_home_board(player):
		score += WEIGHT_RACE_HOME_BONUS

	var ace_count: int = state.get_checker_count(_pip_to_board(1, player), player)
	if ace_count > 3:
		score -= float(ace_count - 3) * WEIGHT_RACE_LOW_STACK_PENALTY
	return score


static func _evaluate_contact_player(
	state: BackgammonState,
	player: BackgammonTypes.Player,
) -> float:
	var opponent: BackgammonTypes.Player = BackgammonTypes.opponent_of(player)
	var score: float = -float(state.get_pip_count(player)) * WEIGHT_CONTACT_PIP
	score += float(state.get_off(player)) * WEIGHT_CONTACT_OFF

	var my_bar: int = state.get_bar(player)
	if my_bar > 0:
		var opp_home_made: int = _count_made_home_points(state, opponent)
		score -= (
			float(my_bar) * (WEIGHT_MY_BAR_BASE + float(opp_home_made) * WEIGHT_BAR_HOME_PENALTY)
		)

	for pip in range(1, BackgammonTypes.BOARD_SIZE + 1):
		var board_idx: int = _pip_to_board(pip, player)
		var count: int = state.get_checker_count(board_idx, player)
		if count >= 2:
			score += POINT_BONUSES[pip]
			if count > 4:
				score -= float(count - 4) * WEIGHT_STACK_PENALTY
		elif count == 1:
			score -= _evaluate_blot_danger(state, board_idx, pip, player, opponent)

	score += _evaluate_primes(state, player, opponent)
	return score


static func _evaluate_blot_danger(
	state: BackgammonState,
	board_idx: int,
	pip: int,
	player: BackgammonTypes.Player,
	opponent: BackgammonTypes.Player,
) -> float:
	var direct_hits: int = 0
	var has_indirect_threat: bool = false

	var opp_bar: int = state.get_bar(opponent)
	if opp_bar > 0 and _is_in_opponent_entry_zone(board_idx, player):
		direct_hits += 1

	for step in range(1, BackgammonTypes.MAX_DIE + 1):
		var src: int = _attacker_source_for_step(board_idx, step, player)
		if src >= 0 and src < BackgammonTypes.BOARD_SIZE:
			if state.get_checker_count(src, opponent) > 0:
				direct_hits += 1

	if direct_hits == 0:
		has_indirect_threat = _has_any_distant_attacker(state, board_idx, player, opponent)

	var penalty: float = WEIGHT_SAFE_BLOT
	if direct_hits > 0:
		penalty = WEIGHT_DIRECT_BLOT + float(mini(direct_hits, 4)) * WEIGHT_DIRECT_ATTACKER
	elif has_indirect_threat:
		penalty = WEIGHT_INDIRECT_BLOT

	if (direct_hits > 0 or has_indirect_threat) and pip <= 8:
		penalty += WEIGHT_HOME_BLOT_EXTRA

	return penalty


static func _evaluate_primes(
	state: BackgammonState,
	player: BackgammonTypes.Player,
	opponent: BackgammonTypes.Player,
) -> float:
	var current_run: int = 0
	var best_run: int = 0
	var best_end_pip: int = 0

	for pip in range(1, BackgammonTypes.BOARD_SIZE + 1):
		var board_idx: int = _pip_to_board(pip, player)
		if state.get_checker_count(board_idx, player) >= 2:
			current_run += 1
			if current_run > best_run:
				best_run = current_run
				best_end_pip = pip
		else:
			current_run = 0

	if best_run < 3:
		return 0.0

	var bonus: float = _prime_length_bonus(best_run)
	var prime_start_pip: int = best_end_pip - best_run + 1
	var trapped: int = _count_opponents_behind_pip(state, player, opponent, prime_start_pip)
	return bonus + float(mini(trapped, 6)) * WEIGHT_PRIME_TRAPPED_PIECE


static func _prime_length_bonus(run_length: int) -> float:
	match run_length:
		3:
			return 7.0
		4:
			return 16.0
		5:
			return 28.0
		_:
			return 45.0


static func _count_made_home_points(
	state: BackgammonState,
	player: BackgammonTypes.Player,
) -> int:
	var made: int = 0
	for pip in range(1, 7):
		if state.get_checker_count(_pip_to_board(pip, player), player) >= 2:
			made += 1
	return made


static func _count_opponents_behind_pip(
	state: BackgammonState,
	player: BackgammonTypes.Player,
	opponent: BackgammonTypes.Player,
	prime_start_pip: int,
) -> int:
	var trapped: int = state.get_bar(opponent)
	for pip in range(1, prime_start_pip):
		if state.get_checker_count(_pip_to_board(pip, player), opponent) > 0:
			trapped += state.get_checker_count(_pip_to_board(pip, player), opponent)
	return trapped


static func _is_in_opponent_entry_zone(
	board_idx: int,
	defender: BackgammonTypes.Player,
) -> bool:
	if defender == BackgammonTypes.Player.PLAYER_ONE:
		return board_idx <= 5
	return board_idx >= 18


static func _attacker_source_for_step(
	board_idx: int,
	step: int,
	defender: BackgammonTypes.Player,
) -> int:
	if defender == BackgammonTypes.Player.PLAYER_ONE:
		return board_idx - step
	return board_idx + step


static func _has_any_distant_attacker(
	state: BackgammonState,
	board_idx: int,
	defender: BackgammonTypes.Player,
	attacker: BackgammonTypes.Player,
) -> bool:
	if defender == BackgammonTypes.Player.PLAYER_ONE:
		for src in range(0, maxi(0, board_idx - BackgammonTypes.MAX_DIE)):
			if state.get_checker_count(src, attacker) > 0:
				return true
		return false

	for src in range(
		mini(BackgammonTypes.BOARD_SIZE, board_idx + BackgammonTypes.MAX_DIE + 1),
		BackgammonTypes.BOARD_SIZE
	):
		if state.get_checker_count(src, attacker) > 0:
			return true
	return false


static func _pip_to_board(pip: int, player: BackgammonTypes.Player) -> int:
	if player == BackgammonTypes.Player.PLAYER_ONE:
		return pip - 1
	return BackgammonTypes.BOARD_SIZE - pip


static func _compare_scored_desc(a: ScoredSequence, b: ScoredSequence) -> bool:
	if not is_equal_approx(a.score, b.score):
		return a.score > b.score
	return a.sequence.to_key() < b.sequence.to_key()

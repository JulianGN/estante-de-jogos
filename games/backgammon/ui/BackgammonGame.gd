class_name BackgammonGame
extends GameModule

enum TurnPhase {
	WAITING_FOR_ROLL,
	ANIMATING_ROLL,
	PLAYER_MOVING,
	WAITING_CONFIRM,
	AI_THINKING,
	GAME_OVER,
}

const MAX_AUTO_TURNS: int = 300

var _state: BackgammonState = BackgammonState.create_initial()
var _phase: TurnPhase = TurnPhase.WAITING_FOR_ROLL
var _turn_dice: PackedInt32Array = PackedInt32Array()
var _turn_undo_stack: Array[BackgammonState] = []
var _selected_origin: int = -99
var _animations_enabled: bool = true
var _auto_play: bool = false
var _auto_loop_running: bool = false
var _match_started_msec: int = 0
var _session_token: int = 0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _pips_label: Label

@onready var _hud: BaseGameHUD = %BaseGameHUD
@onready var _turn_chip: ColorRect = %TurnChip
@onready var _turn_status_label: Label = %TurnStatusLabel
@onready var _auto_button: Button = %AutoButton
@onready var _board: BackgammonBoard = %BackgammonBoard
@onready var _dice_tray: DiceTray = %DiceTray
@onready var _undo_button: Button = %UndoButton
@onready var _roll_button: Button = %RollButton
@onready var _confirm_button: Button = %ConfirmButton


func _ready() -> void:
	_rng.randomize()
	_setup_pips_hud()

	var e1: Error = _hud.exit_confirmed.connect(_on_hud_exit_confirmed)
	var e2: Error = _hud.replay_requested.connect(_on_hud_replay_requested)
	var e3: Error = _board.point_tapped.connect(handle_point_tap)
	var e4: Error = _roll_button.pressed.connect(trigger_roll)
	var e5: Error = _undo_button.pressed.connect(undo_last_move)
	var e6: Error = _confirm_button.pressed.connect(confirm_turn)
	var e7: Error = _auto_button.pressed.connect(toggle_auto_play)
	if e1 != OK or e2 != OK or e3 != OK or e4 != OK or e5 != OK or e6 != OK or e7 != OK:
		push_warning("BackgammonGame: falha ao conectar sinais da interface.")

	_start_new_match()


func _exit_tree() -> void:
	_session_token += 1
	_auto_play = false
	_auto_loop_running = false


func setup_session(config: GameSessionConfig) -> void:
	super.setup_session(config)
	if is_node_ready():
		_start_new_match()


func handle_back_request() -> bool:
	if _hud != null:
		return _hud.handle_back_request()
	return false


func set_animations_enabled(enabled: bool) -> void:
	_animations_enabled = enabled
	if is_node_ready():
		_board.animations_enabled = enabled
		_dice_tray.animations_enabled = enabled


func set_rng_seed(seed_value: int) -> void:
	_rng.seed = seed_value


func load_state_for_testing(custom_state: BackgammonState) -> void:
	_session_token += 1
	_auto_play = false
	_auto_loop_running = false
	_state = custom_state.clone() if custom_state != null else BackgammonState.create_initial()
	_turn_dice = _state.remaining_dice.duplicate()
	_turn_undo_stack.clear()
	_selected_origin = -99
	_phase = (
		TurnPhase.GAME_OVER if BackgammonRules.is_game_over(_state) else TurnPhase.WAITING_FOR_ROLL
	)
	if is_node_ready():
		_hud.hide_overlays()
		_board.render_state(_state)
		_refresh_turn_ui("Toque em Rolar Dados")


func set_auto_play(enabled: bool) -> void:
	if _phase == TurnPhase.GAME_OVER and enabled:
		return
	_auto_play = enabled
	_refresh_buttons()
	if _auto_play and not _auto_loop_running and _can_start_auto_immediately():
		_run_auto_loop()


func toggle_auto_play() -> void:
	_play_sfx(AudioControllerService.SfxId.UI_CLICK)
	set_auto_play(not _auto_play)


func is_auto_play_enabled() -> bool:
	return _auto_play


func trigger_roll(forced_dice: PackedInt32Array = PackedInt32Array()) -> void:
	if _phase != TurnPhase.WAITING_FOR_ROLL or _auto_play:
		return
	_run_roll_and_start_turn(forced_dice)


func handle_point_tap(point_index: int) -> void:
	if _phase != TurnPhase.PLAYER_MOVING or _auto_play:
		return

	var first_moves: Array[BackgammonMove] = BackgammonRules.get_legal_first_moves(
		_state, _state.remaining_dice
	)
	if _selected_origin != -99:
		var selected_moves: Array[BackgammonMove] = _filter_moves_from(
			first_moves, _selected_origin
		)
		var chosen: BackgammonMove = _pick_move_to_destination(selected_moves, point_index)
		if chosen != null:
			_execute_human_move(chosen)
			return

	var tapped_moves: Array[BackgammonMove] = _filter_moves_from(first_moves, point_index)
	if not tapped_moves.is_empty():
		if _selected_origin == point_index and point_index != BackgammonTypes.BAR_POINT:
			_selected_origin = -99
		else:
			_selected_origin = point_index
		_refresh_board_highlights()
		return

	if _selected_origin != -99:
		_selected_origin = -99
		_refresh_board_highlights()


func undo_last_move() -> void:
	if _turn_undo_stack.is_empty() or _auto_play:
		return
	if _phase != TurnPhase.PLAYER_MOVING and _phase != TurnPhase.WAITING_CONFIRM:
		return

	_play_sfx(AudioControllerService.SfxId.UI_CLICK)
	_state = _turn_undo_stack.pop_back()
	_phase = TurnPhase.PLAYER_MOVING
	_selected_origin = (
		BackgammonTypes.BAR_POINT if _state.get_bar(_state.current_turn) > 0 else -99
	)
	_board.render_state(_state)
	_refresh_turn_ui("%s — selecione a jogada" % _active_player_name())


func confirm_turn() -> void:
	if _phase != TurnPhase.WAITING_CONFIRM or _auto_play:
		return

	_play_sfx(AudioControllerService.SfxId.UI_CLICK)
	_turn_undo_stack.clear()
	_turn_dice = PackedInt32Array()
	_selected_origin = -99
	_board.clear_highlights()
	_dice_tray.clear_dice()
	_state.switch_turn()
	_begin_turn_for_current_player()


func get_state() -> BackgammonState:
	return _state


func get_turn_phase() -> TurnPhase:
	return _phase


func get_pips_text() -> String:
	if _pips_label == null:
		return ""
	return _pips_label.text


func _setup_pips_hud() -> void:
	_pips_label = Label.new()
	_pips_label.name = "PipsLabel"
	_pips_label.add_theme_font_size_override("font_size", 24)
	_pips_label.add_theme_color_override("font_color", Color(0.95, 0.9, 0.81, 1.0))
	_hud.get_extra_slot().add_child(_pips_label)


func _start_new_match() -> void:
	_session_token += 1
	_auto_play = false
	_auto_loop_running = false
	_match_started_msec = Time.get_ticks_msec()
	_state = BackgammonState.create_initial(BackgammonTypes.Player.PLAYER_ONE)
	_turn_dice = PackedInt32Array()
	_turn_undo_stack.clear()
	_selected_origin = -99

	_board.animations_enabled = _animations_enabled
	_dice_tray.animations_enabled = _animations_enabled
	_board.clear_highlights()
	_board.render_state(_state)
	_dice_tray.clear_dice()
	_hud.hide_overlays()

	_configure_hud_header()
	_begin_turn_for_current_player()


func _configure_hud_header() -> void:
	var mode: CoreTypes.GameMode = _current_mode()
	var subtitle: String = CoreTypes.game_mode_label(mode)
	if mode == CoreTypes.GameMode.VS_AI:
		subtitle = "%s • %s" % [subtitle, CoreTypes.difficulty_label(_current_difficulty())]
	_hud.configure_header("Gamão", subtitle)


func _begin_turn_for_current_player() -> void:
	if BackgammonRules.is_game_over(_state):
		_finish_match()
		return

	_turn_dice = PackedInt32Array()
	_turn_undo_stack.clear()
	_selected_origin = -99
	_board.clear_highlights()
	_dice_tray.clear_dice()

	if _auto_play:
		if not _auto_loop_running:
			_run_auto_loop()
		return

	if _is_ai_turn():
		_phase = TurnPhase.AI_THINKING
		_refresh_turn_ui("IA pensando...")
		_run_ai_turn()
		return

	_phase = TurnPhase.WAITING_FOR_ROLL
	_refresh_turn_ui("%s — toque em Rolar Dados" % _active_player_name())


func _run_roll_and_start_turn(forced_dice: PackedInt32Array) -> void:
	var token: int = _session_token
	_phase = TurnPhase.ANIMATING_ROLL
	_play_sfx(AudioControllerService.SfxId.DICE_ROLL)

	var raw_roll: PackedInt32Array = (
		forced_dice.duplicate() if forced_dice.size() == 2 else BackgammonRules.roll_dice(_rng)
	)
	_turn_dice = BackgammonRules.expand_dice(raw_roll[0], raw_roll[1])
	_state.remaining_dice = _turn_dice.duplicate()

	_refresh_turn_ui("%s rolou %d e %d" % [_active_player_name(), raw_roll[0], raw_roll[1]])
	_dice_tray.set_dice(_turn_dice, _state.remaining_dice, _animations_enabled, _active_die_tint())

	if _animations_enabled and is_inside_tree():
		await get_tree().create_timer(0.36).timeout
		if not _is_session_alive(token):
			return

	var first_moves: Array[BackgammonMove] = BackgammonRules.get_legal_first_moves(
		_state, _state.remaining_dice
	)
	if first_moves.is_empty():
		_refresh_turn_ui(
			(
				"%s rolou %d-%d — sem jogadas possíveis"
				% [_active_player_name(), raw_roll[0], raw_roll[1]]
			)
		)
		if _animations_enabled and is_inside_tree():
			await get_tree().create_timer(0.85).timeout
			if not _is_session_alive(token):
				return
		_dice_tray.clear_dice()
		_state.switch_turn()
		_begin_turn_for_current_player()
		return

	_phase = TurnPhase.PLAYER_MOVING
	if _state.get_bar(_state.current_turn) > 0:
		_selected_origin = BackgammonTypes.BAR_POINT
	_refresh_turn_ui("%s — toque em uma peça destacada" % _active_player_name())
	if _auto_play and not _auto_loop_running:
		_run_auto_loop()


func _execute_human_move(move: BackgammonMove) -> void:
	var token: int = _session_token
	var before_state: BackgammonState = _state.clone()
	_turn_undo_stack.append(before_state)

	_phase = TurnPhase.ANIMATING_ROLL
	_selected_origin = -99
	_board.clear_highlights()
	_refresh_buttons()

	if _animations_enabled and is_inside_tree():
		await _board.animate_move(before_state, move, before_state.current_turn, 0.20)
		if not _is_session_alive(token):
			return

	_state = BackgammonRules.apply_move(before_state, move)
	_play_sfx(
		(
			AudioControllerService.SfxId.PIECE_HIT
			if move.is_hit
			else AudioControllerService.SfxId.PIECE_MOVE
		)
	)
	_board.render_state(_state)

	if BackgammonRules.is_game_over(_state):
		_finish_match()
		return

	var next_moves: Array[BackgammonMove] = BackgammonRules.get_legal_first_moves(
		_state, _state.remaining_dice
	)
	if next_moves.is_empty():
		_phase = TurnPhase.WAITING_CONFIRM
		_refresh_turn_ui("%s — toque em Confirmar para encerrar o turno" % _active_player_name())
		if _auto_play and not _auto_loop_running:
			_run_auto_loop()
		return

	_phase = TurnPhase.PLAYER_MOVING
	if _state.get_bar(_state.current_turn) > 0:
		_selected_origin = BackgammonTypes.BAR_POINT
	_refresh_turn_ui("%s — escolha o próximo movimento" % _active_player_name())
	if _auto_play and not _auto_loop_running:
		_run_auto_loop()


func _run_ai_turn() -> void:
	var token: int = _session_token
	var raw_roll: PackedInt32Array = BackgammonRules.roll_dice(_rng)
	_turn_dice = BackgammonRules.expand_dice(raw_roll[0], raw_roll[1])
	_state.remaining_dice = _turn_dice.duplicate()

	_play_sfx(AudioControllerService.SfxId.DICE_ROLL)
	_dice_tray.set_dice(_turn_dice, _state.remaining_dice, _animations_enabled, _active_die_tint())
	_refresh_turn_ui("IA rolou %d e %d" % [raw_roll[0], raw_roll[1]])

	if _animations_enabled and is_inside_tree():
		await get_tree().create_timer(0.45).timeout
		if not _is_session_alive(token):
			return

	var chosen_seq: BackgammonTurnSequence = BackgammonAI.choose_turn_sequence(
		_state, raw_roll, _current_difficulty(), _rng
	)
	if chosen_seq == null or chosen_seq.moves.is_empty():
		_refresh_turn_ui("IA rolou %d-%d — sem jogadas possíveis" % [raw_roll[0], raw_roll[1]])
		if _animations_enabled and is_inside_tree():
			await get_tree().create_timer(0.75).timeout
			if not _is_session_alive(token):
				return
		_state.switch_turn()
		_begin_turn_for_current_player()
		return

	for move in chosen_seq.moves:
		var before_state: BackgammonState = _state.clone()
		if _animations_enabled and is_inside_tree():
			await _board.animate_move(before_state, move, before_state.current_turn, 0.24)
			if not _is_session_alive(token):
				return

		_state = BackgammonRules.apply_move(before_state, move)
		_play_sfx(
			(
				AudioControllerService.SfxId.PIECE_HIT
				if move.is_hit
				else AudioControllerService.SfxId.PIECE_MOVE
			)
		)
		_board.render_state(_state)
		_dice_tray.set_dice(_turn_dice, _state.remaining_dice, false, _active_die_tint())
		_update_pips_label()

		if _animations_enabled and is_inside_tree():
			await get_tree().create_timer(0.14).timeout
			if not _is_session_alive(token):
				return

	if BackgammonRules.is_game_over(_state):
		_finish_match()
		return

	_state.switch_turn()
	_begin_turn_for_current_player()


func _run_auto_loop() -> void:
	var token: int = _session_token
	_auto_loop_running = true
	var turns_played: int = 0

	while (
		_auto_play
		and _is_session_alive(token)
		and not BackgammonRules.is_game_over(_state)
		and turns_played < MAX_AUTO_TURNS
	):
		turns_played += 1
		if _phase == TurnPhase.WAITING_CONFIRM:
			_turn_undo_stack.clear()
			_turn_dice = PackedInt32Array()
			_selected_origin = -99
			_board.clear_highlights()
			_dice_tray.clear_dice()
			_state.switch_turn()
			_phase = TurnPhase.WAITING_FOR_ROLL
			continue

		_phase = TurnPhase.AI_THINKING
		_selected_origin = -99
		_board.clear_highlights()
		_turn_undo_stack.clear()

		var chosen_seq: BackgammonTurnSequence
		if not _state.remaining_dice.is_empty():
			chosen_seq = _choose_best_remaining_sequence()
			_refresh_turn_ui("Avanço automático — %s" % _active_player_name())
		else:
			var raw_roll: PackedInt32Array = BackgammonRules.roll_dice(_rng)
			_turn_dice = BackgammonRules.expand_dice(raw_roll[0], raw_roll[1])
			_state.remaining_dice = _turn_dice.duplicate()
			_play_sfx(AudioControllerService.SfxId.DICE_ROLL)
			_dice_tray.set_dice(
				_turn_dice, _state.remaining_dice, _animations_enabled, _active_die_tint()
			)
			_refresh_turn_ui(
				(
					"Avanço automático — %s rolou %d e %d"
					% [_active_player_name(), raw_roll[0], raw_roll[1]]
				)
			)
			if _animations_enabled and is_inside_tree():
				await get_tree().create_timer(0.16).timeout
				if not _is_session_alive(token):
					_auto_loop_running = false
					return
			var diff: CoreTypes.Difficulty = (
				_current_difficulty() if _is_ai_turn() else CoreTypes.Difficulty.HARD
			)
			chosen_seq = BackgammonAI.choose_turn_sequence(_state, raw_roll, diff, _rng)

		if chosen_seq != null:
			for move in chosen_seq.moves:
				var before_state: BackgammonState = _state.clone()
				if _animations_enabled and is_inside_tree():
					await _board.animate_move(before_state, move, before_state.current_turn, 0.10)
					if not _is_session_alive(token):
						_auto_loop_running = false
						return
				_state = BackgammonRules.apply_move(before_state, move)
				_play_sfx(
					(
						AudioControllerService.SfxId.PIECE_HIT
						if move.is_hit
						else AudioControllerService.SfxId.PIECE_MOVE
					)
				)
				_board.render_state(_state)
				_dice_tray.set_dice(_turn_dice, _state.remaining_dice, false, _active_die_tint())
				_update_pips_label()

		if BackgammonRules.is_game_over(_state):
			break

		if _animations_enabled and is_inside_tree():
			await get_tree().create_timer(0.08).timeout
			if not _is_session_alive(token):
				_auto_loop_running = false
				return

		_state.switch_turn()
		_phase = TurnPhase.WAITING_FOR_ROLL

	_auto_loop_running = false
	if not _is_session_alive(token):
		return

	if BackgammonRules.is_game_over(_state):
		_finish_match()
		return

	if not _auto_play:
		_begin_turn_for_current_player()
	else:
		_auto_play = false
		_begin_turn_for_current_player()


func _choose_best_remaining_sequence() -> BackgammonTurnSequence:
	var seqs: Array[BackgammonTurnSequence] = BackgammonRules.get_all_legal_turn_sequences(
		_state, _state.remaining_dice, true, false
	)
	if seqs.is_empty():
		return null
	var player: BackgammonTypes.Player = _state.current_turn
	var best_seq: BackgammonTurnSequence = seqs[0]
	var best_score: float = BackgammonAI.evaluate_state(best_seq.resulting_state, player)
	for i in range(1, seqs.size()):
		var score: float = BackgammonAI.evaluate_state(seqs[i].resulting_state, player)
		if score > best_score:
			best_score = score
			best_seq = seqs[i]
	return best_seq


func _finish_match() -> void:
	_auto_play = false
	_auto_loop_running = false
	_phase = TurnPhase.GAME_OVER
	_board.clear_highlights()
	_refresh_buttons()
	_update_pips_label()

	var winner: BackgammonTypes.Player = BackgammonRules.get_winner(_state)
	var victory: BackgammonTypes.VictoryType = BackgammonRules.get_victory_type(_state)
	var mode: CoreTypes.GameMode = _current_mode()
	var outcome: CoreTypes.MatchOutcome = (
		CoreTypes.MatchOutcome.WIN
		if winner == BackgammonTypes.Player.PLAYER_ONE
		else CoreTypes.MatchOutcome.LOSS
	)
	_play_sfx(
		(
			AudioControllerService.SfxId.VICTORY
			if outcome == CoreTypes.MatchOutcome.WIN
			else AudioControllerService.SfxId.DEFEAT
		)
	)
	var winner_label: String = _player_display_name(winner)
	var mult: int = BackgammonTypes.victory_multiplier(victory)
	var label: String = BackgammonTypes.victory_label(victory)
	var elapsed_sec: int = maxi(
		1,
		int(floor(float(Time.get_ticks_msec() - _match_started_msec) / 1000.0)),
	)

	var result: GameResult = (
		GameResult
		. create(
			"backgammon",
			mode,
			outcome,
			_current_difficulty(),
			winner_label,
			mult,
			label,
			elapsed_sec,
			{
				"pips_p1": _state.get_pip_count(BackgammonTypes.Player.PLAYER_ONE),
				"pips_p2": _state.get_pip_count(BackgammonTypes.Player.PLAYER_TWO),
			},
		)
	)
	_refresh_turn_ui("Fim de partida — %s (%s)" % [winner_label, label])
	game_finished.emit(result)
	_hud.show_result_dialog(result)


func _refresh_turn_ui(status_text: String) -> void:
	_turn_status_label.text = status_text
	_turn_chip.color = (
		BackgammonBoard.COLOR_P1_FILL
		if _state.current_turn == BackgammonTypes.Player.PLAYER_ONE
		else BackgammonBoard.COLOR_P2_FILL
	)
	_update_pips_label()
	if not _turn_dice.is_empty():
		_dice_tray.set_dice(_turn_dice, _state.remaining_dice, false, _active_die_tint())
	else:
		_dice_tray.clear_dice()
	_refresh_board_highlights()
	_refresh_buttons()


func _refresh_board_highlights() -> void:
	if _phase != TurnPhase.PLAYER_MOVING or _auto_play:
		_board.clear_highlights()
		return

	var first_moves: Array[BackgammonMove] = BackgammonRules.get_legal_first_moves(
		_state, _state.remaining_dice
	)
	var origins: Array[int] = []
	for move in first_moves:
		if not origins.has(move.from_point):
			origins.append(move.from_point)

	var dests: Array[int] = []
	var hits: Array[int] = []
	if _selected_origin != -99:
		for move in _filter_moves_from(first_moves, _selected_origin):
			if not dests.has(move.to_point):
				dests.append(move.to_point)
			if move.is_hit and not hits.has(move.to_point):
				hits.append(move.to_point)

	(
		_board
		. set_highlights(
			PackedInt32Array(origins),
			_selected_origin,
			PackedInt32Array(dests),
			PackedInt32Array(hits),
		)
	)


func _refresh_buttons() -> void:
	if not is_node_ready():
		return
	_auto_button.disabled = (_phase == TurnPhase.GAME_OVER)
	_auto_button.text = "Auto: ON" if _auto_play else "Auto: OFF"
	_auto_button.modulate = (
		Color(1.0, 0.86, 0.56, 1.0) if _auto_play else Color(1.0, 1.0, 1.0, 1.0)
	)
	_roll_button.disabled = (_phase != TurnPhase.WAITING_FOR_ROLL) or _auto_play
	_confirm_button.disabled = (_phase != TurnPhase.WAITING_CONFIRM) or _auto_play
	_undo_button.disabled = (
		_auto_play
		or _turn_undo_stack.is_empty()
		or (_phase != TurnPhase.PLAYER_MOVING and _phase != TurnPhase.WAITING_CONFIRM)
	)


func _update_pips_label() -> void:
	if _pips_label == null:
		return
	var p1_pips: int = _state.get_pip_count(BackgammonTypes.Player.PLAYER_ONE)
	var p2_pips: int = _state.get_pip_count(BackgammonTypes.Player.PLAYER_TWO)
	_pips_label.text = "Pips  B:%d | P:%d" % [p1_pips, p2_pips]


func _can_start_auto_immediately() -> bool:
	return (
		_phase == TurnPhase.WAITING_FOR_ROLL
		or _phase == TurnPhase.PLAYER_MOVING
		or _phase == TurnPhase.WAITING_CONFIRM
	)


func _filter_moves_from(
	moves: Array[BackgammonMove],
	from_point: int,
) -> Array[BackgammonMove]:
	var filtered: Array[BackgammonMove] = []
	for move in moves:
		if move.from_point == from_point:
			filtered.append(move)
	return filtered


func _pick_move_to_destination(
	moves_from_origin: Array[BackgammonMove],
	target_point: int,
) -> BackgammonMove:
	var best: BackgammonMove
	for move in moves_from_origin:
		if move.to_point == target_point:
			if best == null or move.die_value < best.die_value:
				best = move
	return best


func _current_mode() -> CoreTypes.GameMode:
	if session_config != null:
		return session_config.mode
	return CoreTypes.GameMode.VS_AI


func _current_difficulty() -> CoreTypes.Difficulty:
	if session_config != null:
		return session_config.difficulty
	return CoreTypes.Difficulty.MEDIUM


func _is_ai_turn() -> bool:
	return (
		_current_mode() == CoreTypes.GameMode.VS_AI
		and _state.current_turn == BackgammonTypes.Player.PLAYER_TWO
	)


func _active_player_name() -> String:
	return _player_display_name(_state.current_turn)


func _player_display_name(player: BackgammonTypes.Player) -> String:
	if _current_mode() == CoreTypes.GameMode.LOCAL_TWO_PLAYERS:
		return (
			"Jogador 1 (Brancas)"
			if player == BackgammonTypes.Player.PLAYER_ONE
			else "Jogador 2 (Pretas)"
		)
	return "Sua vez" if player == BackgammonTypes.Player.PLAYER_ONE else "IA"


func _active_die_tint() -> Color:
	if _state.current_turn == BackgammonTypes.Player.PLAYER_ONE:
		return Color(0.96, 0.92, 0.84, 1.0)
	return Color(0.24, 0.17, 0.12, 1.0)


func _is_session_alive(token: int) -> bool:
	return is_inside_tree() and token == _session_token


func _play_sfx(sfx_id: AudioControllerService.SfxId) -> void:
	var node: Node = get_node_or_null("/root/AudioController")
	if node is AudioControllerService:
		(node as AudioControllerService).play_preset(sfx_id)


func _on_hud_exit_confirmed() -> void:
	_session_token += 1
	_auto_play = false
	_auto_loop_running = false
	exit_requested.emit()


func _on_hud_replay_requested() -> void:
	_start_new_match()

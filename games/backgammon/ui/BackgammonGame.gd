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
const HUMAN_MOVE_ANIM_DURATION: float = 0.42
const AI_MOVE_ANIM_DURATION: float = 0.48
const AI_STEP_PAUSE_DURATION: float = 0.22
const AUTO_MOVE_ANIM_DURATION: float = 0.20
const AUTO_TURN_PAUSE_DURATION: float = 0.10
const ICON_FAST_FORWARD: Texture2D = preload("res://core/assets/icons/icon_fast_forward.svg")
const BackgammonHelp = preload("res://games/backgammon/ui/BackgammonHelp.gd")

var _state: BackgammonState = BackgammonState.create_initial()
var _phase: TurnPhase = TurnPhase.WAITING_FOR_ROLL
var _turn_dice: PackedInt32Array = PackedInt32Array()
var _turn_undo_stack: Array[BackgammonState] = []
var _selected_origin: int = -99
var _animations_enabled: bool = true
var _auto_play: bool = false
var _auto_loop_running: bool = false
var _coach_active: bool = false
var _saved_state_before_coach: BackgammonState
var _saved_phase_before_coach: TurnPhase = TurnPhase.WAITING_FOR_ROLL
var _saved_dice_before_coach: PackedInt32Array = PackedInt32Array()
var _match_started_msec: int = 0
var _session_token: int = 0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _pips_label: Label
var _auto_button: Button
var _roll_pulse_tween: Tween

@onready var _hud: BaseGameHUD = %BaseGameHUD
@onready var _main_margin: MarginContainer = %MainMargin
@onready var _toast_anchor: MarginContainer = %ToastAnchor
@onready var _tutorial_toast: TutorialToast = %TutorialToast
@onready var _help_modal: HelpModal = %HelpModal
@onready var _tour_overlay: GuidedTourOverlay = %GuidedTourOverlay
@onready var _board: BackgammonBoard = %BackgammonBoard
@onready var _dice_tray: DiceTray = %DiceTray
@onready var _undo_button: Button = %UndoButton
@onready var _roll_button: Button = %RollButton
@onready var _confirm_button: Button = %ConfirmButton


func _ready() -> void:
	_rng.randomize()
	_setup_hud_extras()

	var e1: Error = _hud.exit_confirmed.connect(_on_hud_exit_confirmed)
	var e2: Error = _hud.replay_requested.connect(_on_hud_replay_requested)
	var e3: Error = _board.point_tapped.connect(handle_point_tap)
	var e4: Error = _roll_button.pressed.connect(trigger_roll)
	var e5: Error = _undo_button.pressed.connect(undo_last_move)
	var e6: Error = _confirm_button.pressed.connect(confirm_turn)
	var e7: Error = _auto_button.pressed.connect(toggle_auto_play)
	var e8: Error = _hud.help_requested.connect(open_help)
	var e9: Error = _hud.header_collapsed_changed.connect(_on_header_collapsed_changed)
	var e10: Error = _help_modal.tour_requested.connect(start_guided_tour)
	var e11: Error = _tour_overlay.coach_requested.connect(start_coach_mode)
	var e12: Error = _tour_overlay.coach_apply_requested.connect(_on_coach_apply_requested)
	var e13: Error = _tour_overlay.coach_exited.connect(_on_coach_exited)
	if (
		e1 != OK
		or e2 != OK
		or e3 != OK
		or e4 != OK
		or e5 != OK
		or e6 != OK
		or e7 != OK
		or e8 != OK
		or e9 != OK
		or e10 != OK
		or e11 != OK
		or e12 != OK
		or e13 != OK
	):
		push_warning("BackgammonGame: falha ao conectar sinais da interface.")

	_start_new_match()


func _exit_tree() -> void:
	_session_token += 1
	_auto_play = false
	_auto_loop_running = false
	_stop_roll_pulse()


func setup_session(config: GameSessionConfig) -> void:
	super.setup_session(config)
	if is_node_ready():
		_start_new_match()


func handle_back_request() -> bool:
	if _tour_overlay != null and _tour_overlay.handle_back_request():
		return true
	if _help_modal != null and _help_modal.handle_back_request():
		return true
	if _hud != null:
		return _hud.handle_back_request()
	return false


func start_coach_mode() -> void:
	if _tour_overlay == null:
		return
	if not _coach_active and _state != null:
		_saved_state_before_coach = _state.clone()
		_saved_phase_before_coach = _phase
		_saved_dice_before_coach = _turn_dice.duplicate()
	_coach_active = true
	if _hud != null and _hud.is_header_collapsed():
		_hud.set_header_collapsed(false)
	_start_new_match()
	_tour_overlay.start_coach("Iniciando guia ao vivo...", false)
	_refresh_coach_tip()


func _on_coach_exited(_completed: bool) -> void:
	_coach_active = false
	if _saved_state_before_coach != null:
		_session_token += 1
		_state = _saved_state_before_coach.clone()
		_phase = _saved_phase_before_coach
		_turn_dice = _saved_dice_before_coach.duplicate()
		_saved_state_before_coach = null
		_board.render_state(_state)
		_refresh_turn_ui()


func _refresh_coach_tip() -> void:
	if not _coach_active or _tour_overlay == null or not _tour_overlay.is_coach_active():
		return
	var tip: Dictionary = (
		BackgammonHelp
		. describe_coach_step(
			_state,
			int(_phase),
			int(TurnPhase.WAITING_FOR_ROLL),
			int(TurnPhase.PLAYER_MOVING),
			int(TurnPhase.WAITING_CONFIRM),
			int(TurnPhase.GAME_OVER),
		)
	)
	var act: String = str(tip.get("action", "wait"))
	(
		_tour_overlay
		. update_coach_tip(
			str(tip.get("message", "")),
			act in ["roll", "move", "confirm"],
			act == "done",
		)
	)


func _on_coach_apply_requested() -> void:
	if not _coach_active or _state == null:
		return
	var tip: Dictionary = (
		BackgammonHelp
		. describe_coach_step(
			_state,
			int(_phase),
			int(TurnPhase.WAITING_FOR_ROLL),
			int(TurnPhase.PLAYER_MOVING),
			int(TurnPhase.WAITING_CONFIRM),
			int(TurnPhase.GAME_OVER),
		)
	)
	var act: String = str(tip.get("action", ""))
	if act == "roll":
		trigger_roll()
	elif act == "move":
		_execute_human_move(tip["move"] as BackgammonMove)
	elif act == "confirm":
		confirm_turn()


func start_guided_tour() -> bool:
	if _tour_overlay == null:
		return false
	if _hud != null and _hud.is_header_collapsed():
		_hud.set_header_collapsed(false)
	return _tour_overlay.start_tour()


func open_help() -> void:
	_play_sfx(AudioControllerService.SfxId.UI_CLICK)
	_help_modal.open_modal()


func set_animations_enabled(enabled: bool) -> void:
	_animations_enabled = enabled
	if not enabled:
		_stop_roll_pulse()
	if is_node_ready():
		_board.animations_enabled = enabled
		_dice_tray.animations_enabled = enabled
		if _tour_overlay != null:
			_tour_overlay.animations_enabled = enabled
		if enabled:
			_sync_roll_pulse()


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
		_refresh_turn_ui()


func set_auto_play(enabled: bool) -> void:
	if _phase == TurnPhase.GAME_OVER and enabled:
		return
	_auto_play = enabled
	_configure_hud_header()
	_refresh_buttons()
	if _auto_play and not _auto_loop_running and _can_start_auto_immediately():
		_run_auto_loop()


func toggle_auto_play() -> void:
	_play_sfx(AudioControllerService.SfxId.UI_CLICK)
	set_auto_play(not _auto_play)


func is_auto_play_enabled() -> bool:
	return _auto_play


func is_roll_prompt_active() -> bool:
	return _should_pulse_roll()


func get_auto_button() -> Button:
	return _auto_button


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
	_refresh_turn_ui()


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


func _setup_hud_extras() -> void:
	_pips_label = Label.new()
	_pips_label.name = "PipsLabel"
	_pips_label.add_theme_font_size_override("font_size", 26)
	_pips_label.add_theme_color_override("font_color", Color(0.14, 0.08, 0.04, 1.0))
	_hud.get_extra_slot().add_child(_pips_label)

	_auto_button = Button.new()
	_auto_button.name = "AutoButton"
	_auto_button.custom_minimum_size = Vector2(76, 84)
	_auto_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_auto_button.theme_type_variation = &"IconButton"
	_auto_button.toggle_mode = true
	_auto_button.text = ""
	_auto_button.icon = ICON_FAST_FORWARD
	_auto_button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_auto_button.expand_icon = true
	_auto_button.tooltip_text = "Ativar avanço automático"
	_hud.get_extra_slot().add_child(_auto_button)

	_hud.set_help_button_visible(true)
	_hud.set_header_collapsible(true)
	BackgammonHelp.configure_help(_help_modal)
	_tour_overlay.animations_enabled = _animations_enabled
	(
		BackgammonHelp
		. configure_tour(
			_tour_overlay,
			_board,
			_auto_button,
			_dice_tray,
			_roll_button.get_parent() as Control,
		)
	)


func _on_header_collapsed_changed(collapsed: bool) -> void:
	_main_margin.add_theme_constant_override("margin_top", 20 if collapsed else 172)
	_toast_anchor.offset_top = 24.0 if collapsed else 180.0
	_toast_anchor.offset_bottom = 148.0 if collapsed else 304.0


func _start_new_match() -> void:
	_session_token += 1
	_auto_play = false
	_auto_loop_running = false
	_stop_roll_pulse()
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
	if _help_modal != null and _help_modal.is_tutorial_enabled():
		(
			_tutorial_toast
			. show_message(
				"Toque em Rolar para lançar os dados do seu primeiro turno.",
				5.0,
				"bg_start",
			)
		)
	_begin_turn_for_current_player()


func _configure_hud_header() -> void:
	if _hud == null:
		return
	var mode: CoreTypes.GameMode = _current_mode()
	var subtitle: String = ""
	if mode == CoreTypes.GameMode.VS_AI:
		subtitle = "IA • %s" % CoreTypes.difficulty_label(_current_difficulty())
		if _auto_play:
			subtitle = "%s • Auto" % subtitle
		elif _state.current_turn == BackgammonTypes.Player.PLAYER_TWO:
			subtitle = "%s • Vez IA" % subtitle
	else:
		subtitle = CoreTypes.game_mode_label(mode)
		if _auto_play:
			subtitle = "%s • Auto" % subtitle
		else:
			var turn_label: String = (
				"Brancas" if _state.current_turn == BackgammonTypes.Player.PLAYER_ONE else "Pretas"
			)
			subtitle = "%s • %s" % [subtitle, turn_label]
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
		_configure_hud_header()
		_refresh_buttons()
		if not _auto_loop_running:
			_run_auto_loop()
		return

	if _is_ai_turn():
		_phase = TurnPhase.AI_THINKING
		_refresh_turn_ui()
		_run_ai_turn()
		return

	_phase = TurnPhase.WAITING_FOR_ROLL
	_refresh_turn_ui()


func _run_roll_and_start_turn(forced_dice: PackedInt32Array) -> void:
	var token: int = _session_token
	_phase = TurnPhase.ANIMATING_ROLL
	_play_sfx(AudioControllerService.SfxId.DICE_ROLL)

	var raw_roll: PackedInt32Array = (
		forced_dice.duplicate() if forced_dice.size() == 2 else BackgammonRules.roll_dice(_rng)
	)
	_turn_dice = BackgammonRules.expand_dice(raw_roll[0], raw_roll[1])
	_state.remaining_dice = _turn_dice.duplicate()

	_configure_hud_header()
	_update_pips_label()
	_refresh_board_highlights()
	_refresh_buttons()
	_dice_tray.set_dice(_turn_dice, _state.remaining_dice, _animations_enabled, _active_die_tint())

	if _animations_enabled and is_inside_tree():
		await get_tree().create_timer(0.36).timeout
		if not _is_session_alive(token):
			return

	var first_moves: Array[BackgammonMove] = BackgammonRules.get_legal_first_moves(
		_state, _state.remaining_dice
	)
	if first_moves.is_empty():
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
	_refresh_turn_ui()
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
		await _board.animate_move(
			before_state, move, before_state.current_turn, HUMAN_MOVE_ANIM_DURATION
		)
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
		_refresh_turn_ui()
		if _auto_play and not _auto_loop_running:
			_run_auto_loop()
		return

	_phase = TurnPhase.PLAYER_MOVING
	if _state.get_bar(_state.current_turn) > 0:
		_selected_origin = BackgammonTypes.BAR_POINT
	_refresh_turn_ui()
	if _auto_play and not _auto_loop_running:
		_run_auto_loop()


func _run_ai_turn() -> void:
	var token: int = _session_token
	var raw_roll: PackedInt32Array = BackgammonRules.roll_dice(_rng)
	_turn_dice = BackgammonRules.expand_dice(raw_roll[0], raw_roll[1])
	_state.remaining_dice = _turn_dice.duplicate()

	_play_sfx(AudioControllerService.SfxId.DICE_ROLL)
	_configure_hud_header()
	_update_pips_label()
	_refresh_board_highlights()
	_refresh_buttons()
	_dice_tray.set_dice(_turn_dice, _state.remaining_dice, _animations_enabled, _active_die_tint())

	if _animations_enabled and is_inside_tree():
		await get_tree().create_timer(0.45).timeout
		if not _is_session_alive(token):
			return

	var chosen_seq: BackgammonTurnSequence = BackgammonAI.choose_turn_sequence(
		_state, raw_roll, _current_difficulty(), _rng
	)
	if chosen_seq == null or chosen_seq.moves.is_empty():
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
			await _board.animate_move(
				before_state, move, before_state.current_turn, AI_MOVE_ANIM_DURATION
			)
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
			await get_tree().create_timer(AI_STEP_PAUSE_DURATION).timeout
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
			_refresh_turn_ui()
		else:
			var raw_roll: PackedInt32Array = BackgammonRules.roll_dice(_rng)
			_turn_dice = BackgammonRules.expand_dice(raw_roll[0], raw_roll[1])
			_state.remaining_dice = _turn_dice.duplicate()
			_play_sfx(AudioControllerService.SfxId.DICE_ROLL)
			_configure_hud_header()
			_update_pips_label()
			_refresh_board_highlights()
			_refresh_buttons()
			_dice_tray.set_dice(
				_turn_dice, _state.remaining_dice, _animations_enabled, _active_die_tint()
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
					await _board.animate_move(
						before_state, move, before_state.current_turn, AUTO_MOVE_ANIM_DURATION
					)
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
			await get_tree().create_timer(AUTO_TURN_PAUSE_DURATION).timeout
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
	return BackgammonHelp.choose_best_remaining_sequence(_state)


func _finish_match() -> void:
	_auto_play = false
	_auto_loop_running = false
	_phase = TurnPhase.GAME_OVER
	_board.clear_highlights()
	_refresh_buttons()
	_update_pips_label()

	var winner: BackgammonTypes.Player = BackgammonRules.get_winner(_state)
	var result: GameResult = (
		BackgammonHelp
		. build_result(
			_state,
			_current_mode(),
			_current_difficulty(),
			_player_display_name(winner),
			_match_started_msec,
		)
	)
	_play_sfx(
		(
			AudioControllerService.SfxId.VICTORY
			if result.outcome == CoreTypes.MatchOutcome.WIN
			else AudioControllerService.SfxId.DEFEAT
		)
	)
	_refresh_turn_ui()
	if _coach_active:
		_refresh_coach_tip()
		return
	game_finished.emit(result)
	_hud.show_result_dialog(result)


func _refresh_turn_ui() -> void:
	_configure_hud_header()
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
	if _auto_button != null:
		_auto_button.disabled = (_phase == TurnPhase.GAME_OVER)
		_auto_button.text = ""
		_auto_button.theme_type_variation = &"PrimaryIconButton" if _auto_play else &"IconButton"
		_auto_button.set_pressed_no_signal(_auto_play)
		_auto_button.modulate = Color(1.0, 1.0, 1.0, 1.0)
		var icon_col: Color = (
			Color(1.0, 0.99, 0.97, 1.0) if _auto_play else Color(0.18, 0.10, 0.05, 1.0)
		)
		_auto_button.add_theme_color_override("icon_normal_color", icon_col)
		_auto_button.add_theme_color_override("icon_hover_color", icon_col)
		_auto_button.add_theme_color_override("icon_pressed_color", icon_col)
		_auto_button.add_theme_color_override("icon_focus_color", icon_col)
		_auto_button.tooltip_text = (
			"Pausar avanço automático" if _auto_play else "Ativar avanço automático"
		)
	_roll_button.disabled = (_phase != TurnPhase.WAITING_FOR_ROLL) or _auto_play
	_confirm_button.disabled = (_phase != TurnPhase.WAITING_CONFIRM) or _auto_play
	_undo_button.disabled = (
		_auto_play
		or _turn_undo_stack.is_empty()
		or (_phase != TurnPhase.PLAYER_MOVING and _phase != TurnPhase.WAITING_CONFIRM)
	)
	_sync_roll_pulse()
	if _coach_active:
		_refresh_coach_tip()


func _should_pulse_roll() -> bool:
	return _phase == TurnPhase.WAITING_FOR_ROLL and not _auto_play


func _sync_roll_pulse() -> void:
	if not _should_pulse_roll() or not _animations_enabled or not is_inside_tree():
		_stop_roll_pulse()
		return
	if _roll_pulse_tween != null and _roll_pulse_tween.is_valid():
		return
	_roll_pulse_tween = create_tween()
	var looped: Tween = _roll_pulse_tween.set_loops()
	var bright_tw: PropertyTweener = (
		looped
		. tween_property(
			_roll_button,
			"modulate",
			Color(1.14, 1.08, 0.98, 1.0),
			0.7,
		)
	)
	if bright_tw != null:
		_consume_tweener(bright_tw.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT))
	var dim_tw: PropertyTweener = (
		looped
		. tween_property(
			_roll_button,
			"modulate",
			Color(0.93, 0.89, 0.85, 1.0),
			0.7,
		)
	)
	if dim_tw != null:
		_consume_tweener(dim_tw.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT))


func _stop_roll_pulse() -> void:
	if _roll_pulse_tween != null and _roll_pulse_tween.is_valid():
		_roll_pulse_tween.kill()
	_roll_pulse_tween = null
	if is_node_ready() and _roll_button != null:
		_roll_button.modulate = Color(1.0, 1.0, 1.0, 1.0)


func _consume_tweener(_tw: Tweener) -> void:
	pass


func _update_pips_label() -> void:
	if _pips_label == null:
		return
	var p1_pips: int = _state.get_pip_count(BackgammonTypes.Player.PLAYER_ONE)
	var p2_pips: int = _state.get_pip_count(BackgammonTypes.Player.PLAYER_TWO)
	_pips_label.text = "B:%d  P:%d" % [p1_pips, p2_pips]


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


func _player_display_name(player: BackgammonTypes.Player) -> String:
	if _current_mode() == CoreTypes.GameMode.LOCAL_TWO_PLAYERS:
		return (
			"Jogador 1 (Brancas)"
			if player == BackgammonTypes.Player.PLAYER_ONE
			else "Jogador 2 (Pretas)"
		)
	return "Você" if player == BackgammonTypes.Player.PLAYER_ONE else "IA"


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
	_stop_roll_pulse()
	exit_requested.emit()


func _on_hud_replay_requested() -> void:
	_start_new_match()

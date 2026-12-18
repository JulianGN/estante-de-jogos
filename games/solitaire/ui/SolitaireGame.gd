extends GameModule
## Controlador principal da partida de Paciência Klondike (pack-ready, sem class_name).

const Types = preload("res://games/solitaire/logic/SolitaireTypes.gd")
const SessionScript = preload("res://games/solitaire/logic/SolitaireSession.gd")
const BoardScript = preload("res://games/solitaire/ui/SolitaireBoard.gd")

const GAME_ID: String = Types.GAME_ID
const DEFAULT_INFO_TEXT: String = "Toque ou arraste as cartas para ordenar os naipes."

var _session: SessionScript
var _save_manager: SaveManagerService
var _animations_enabled: bool = true
var _skip_saved_prompt_for_test: bool = false
var _entry_started: bool = false
var _auto_completing: bool = false
var _timer_label: Label

@onready var _hud: BaseGameHUD = %BaseGameHUD
@onready var _board: BoardScript = %SolitaireBoard
@onready var _score_value_label: Label = %ScoreValueLabel
@onready var _moves_value_label: Label = %MovesValueLabel
@onready var _foundations_value_label: Label = %FoundationsValueLabel
@onready var _info_label: Label = %InfoLabel
@onready var _undo_button: Button = %UndoButton
@onready var _hint_button: Button = %HintButton
@onready var _auto_button: Button = %AutoButton
@onready var _restart_button: Button = %RestartButton
@onready var _resume_overlay: ColorRect = %ResumeOverlay
@onready var _resume_details_label: Label = %ResumeDetailsLabel
@onready var _resume_continue_btn: Button = %ResumeContinueButton
@onready var _resume_new_btn: Button = %ResumeNewButton
@onready var _match_timer: Timer = %MatchTimer
@onready var _auto_timer: Timer = %AutoCompleteTimer


func _ready() -> void:
	_setup_hud_extras()
	_connect_signals()
	if _session == null:
		if session_config != null:
			_begin_entry_flow()
		else:
			call_deferred("_ensure_started")


func _exit_tree() -> void:
	_stop_auto_complete()
	if _session != null and not _session.is_won():
		_persist_active_match()


func _notification(what: int) -> void:
	if (
		(what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT)
		and _session != null
		and not _session.is_won()
	):
		_persist_active_match()


func _unhandled_input(event: InputEvent) -> void:
	if _session == null or _is_input_blocked():
		return
	if event is InputEventKey:
		var key_evt: InputEventKey = event as InputEventKey
		if not key_evt.pressed or key_evt.echo:
			return
		if key_evt.keycode == KEY_Z:
			press_undo()
			get_viewport().set_input_as_handled()
		elif key_evt.keycode == KEY_H:
			press_hint()
			get_viewport().set_input_as_handled()
		elif key_evt.keycode == KEY_SPACE:
			trigger_stock_draw()
			get_viewport().set_input_as_handled()
		elif key_evt.keycode == KEY_R:
			_on_restart_pressed()
			get_viewport().set_input_as_handled()


func setup_session(config: GameSessionConfig) -> void:
	super.setup_session(config)
	if is_node_ready():
		_begin_entry_flow()


func handle_back_request() -> bool:
	if _hud != null:
		return _hud.handle_back_request()
	return false


func set_animations_enabled(enabled: bool) -> void:
	_animations_enabled = enabled
	if is_node_ready() and _board != null:
		_board.animations_enabled = enabled


func set_skip_saved_prompt_for_test(skip: bool) -> void:
	_skip_saved_prompt_for_test = skip


func set_save_manager(manager: SaveManagerService) -> void:
	_save_manager = manager


func start_new_game(custom_seed: int = -1) -> void:
	_entry_started = true
	_stop_auto_complete()
	var chosen_seed: int = custom_seed if custom_seed >= 0 else _next_random_seed()
	_session = SessionScript.create(_current_difficulty(), chosen_seed)
	if is_node_ready():
		_hud.hide_overlays()
		_resume_overlay.visible = false
		_board.animations_enabled = _animations_enabled
		_board.set_session(_session)
		_set_info_text(DEFAULT_INFO_TEXT)
		_refresh_all_ui()
		_match_timer.start()


func load_session_for_testing(custom_session: SessionScript) -> void:
	_entry_started = true
	_stop_auto_complete()
	_session = custom_session
	if is_node_ready():
		_hud.hide_overlays()
		_resume_overlay.visible = false
		_board.animations_enabled = _animations_enabled
		_board.set_session(_session)
		_set_info_text(DEFAULT_INFO_TEXT)
		_refresh_all_ui()
		if _session != null and not _session.is_won():
			_match_timer.start()
		else:
			_match_timer.stop()


func get_session() -> SessionScript:
	return _session


func is_resume_overlay_open() -> bool:
	return _resume_overlay != null and _resume_overlay.visible


func trigger_stock_draw() -> bool:
	if _session == null or _is_input_blocked() or _auto_completing or _session.is_won():
		return false
	var res: Dictionary = _session.draw_or_recycle_stock()
	if str(res.get("action", "none")) == "none":
		return false
	_board.clear_selection()
	_board.clear_hint()
	_play_sfx(AudioControllerService.SfxId.UI_CLICK, 1.08)
	_set_info_text(DEFAULT_INFO_TEXT)
	_refresh_all_ui()
	_persist_active_match()
	return true


func perform_move(
	source_zone: int,
	source_index: int,
	card_pos: int,
	target_zone: int,
	target_index: int,
) -> bool:
	if _session == null or _is_input_blocked() or _session.is_won():
		return false

	var from_pos: Vector2 = _rect_pos_for(source_zone, source_index, card_pos)
	var res: Dictionary = _session.move_cards(
		source_zone, source_index, card_pos, target_zone, target_index
	)
	if not bool(res.get("moved", false)):
		return false

	var to_pos: Vector2 = _rect_pos_for_target(target_zone, target_index)
	_board.clear_selection()
	_board.clear_hint()
	_board.play_move_animation(res.get("moved_cards", PackedInt32Array()), from_pos, to_pos)
	_play_sfx(AudioControllerService.SfxId.PIECE_MOVE)
	_refresh_all_ui()

	if _session.is_won():
		_finish_match()
	else:
		_set_info_text(DEFAULT_INFO_TEXT)
		_persist_active_match()
	return true


func perform_quick_move(source_zone: int, source_index: int, card_pos: int) -> bool:
	if _session == null or _is_input_blocked() or _session.is_won():
		return false
	var dest: Dictionary = _session.find_quick_move(source_zone, source_index, card_pos)
	if dest.is_empty():
		return false
	return perform_move(source_zone, source_index, card_pos, int(dest["zone"]), int(dest["index"]))


func press_undo() -> void:
	if _session == null or _is_input_blocked() or _auto_completing:
		return
	if not _session.undo():
		return
	_board.clear_selection()
	_board.clear_hint()
	_board.flush_animation()
	_play_sfx(AudioControllerService.SfxId.UI_CLICK)
	_set_info_text(DEFAULT_INFO_TEXT)
	_refresh_all_ui()
	if _session.has_progress():
		_persist_active_match()
	else:
		_clear_saved_match(_current_difficulty())


func press_hint() -> void:
	if _session == null or _is_input_blocked() or _auto_completing or _session.is_won():
		return
	var hint: Dictionary = _session.find_hint(true)
	var action: String = str(hint.get("action", "none"))
	_set_info_text(str(hint.get("message", DEFAULT_INFO_TEXT)))
	if action == "move" or action == "draw":
		_board.set_hint(hint)
		_play_sfx(AudioControllerService.SfxId.UI_CLICK, 1.12)
	else:
		_board.clear_hint()
		_play_sfx(AudioControllerService.SfxId.UI_CLICK, 0.90)
	_refresh_all_ui()
	if _session.has_progress():
		_persist_active_match()


func press_auto_complete() -> void:
	if _session == null or _is_input_blocked() or not _session.can_auto_complete():
		return
	_board.clear_selection()
	_board.clear_hint()
	_play_sfx(AudioControllerService.SfxId.UI_CLICK, 1.15)
	if not _animations_enabled:
		while _session != null and not _session.is_won():
			if not _step_auto_complete():
				break
		return
	_auto_completing = true
	_refresh_all_ui()
	_auto_timer.start()


func get_score_text() -> String:
	return _score_value_label.text if _score_value_label != null else ""


func get_moves_text() -> String:
	return _moves_value_label.text if _moves_value_label != null else ""


func get_foundations_text() -> String:
	return _foundations_value_label.text if _foundations_value_label != null else ""


func get_info_text() -> String:
	return _info_label.text if _info_label != null else ""


func _connect_signals() -> void:
	var conns: Array[Error] = [
		_hud.exit_confirmed.connect(_on_hud_exit_confirmed),
		_hud.replay_requested.connect(_on_hud_replay_requested),
		_board.stock_tapped.connect(trigger_stock_draw),
		_board.move_requested.connect(_on_board_move_requested),
		_board.quick_move_requested.connect(_on_board_quick_move_requested),
		_undo_button.pressed.connect(press_undo),
		_hint_button.pressed.connect(press_hint),
		_auto_button.pressed.connect(press_auto_complete),
		_restart_button.pressed.connect(_on_restart_pressed),
		_resume_continue_btn.pressed.connect(_on_resume_continue_pressed),
		_resume_new_btn.pressed.connect(_on_resume_new_pressed),
		_match_timer.timeout.connect(_on_match_timer_timeout),
		_auto_timer.timeout.connect(_on_auto_timer_timeout),
	]
	for err in conns:
		if err != OK:
			push_warning("SolitaireGame: falha ao conectar sinal (%d)." % err)


func _setup_hud_extras() -> void:
	_timer_label = Label.new()
	_timer_label.name = "TimerLabel"
	_timer_label.text = "00:00"
	_timer_label.add_theme_font_size_override("font_size", 32)
	_timer_label.add_theme_color_override("font_color", Color(0.24, 0.14, 0.08, 1.0))
	var slot: HBoxContainer = _hud.get_extra_slot()
	if slot != null:
		slot.add_child(_timer_label)


func _ensure_started() -> void:
	if not _entry_started:
		_begin_entry_flow()


func _begin_entry_flow() -> void:
	_entry_started = true
	var diff: CoreTypes.Difficulty = _current_difficulty()
	var intent: CoreTypes.LaunchIntent = _current_launch_intent()

	if intent == CoreTypes.LaunchIntent.NEW_GAME:
		_clear_saved_match(diff)
		start_new_game()
		return

	var saved: SessionScript = null if _skip_saved_prompt_for_test else _load_saved_match(diff)
	if saved != null:
		_session = saved
		if is_node_ready():
			_hud.hide_overlays()
			_board.animations_enabled = _animations_enabled
			_board.set_session(_session)
			_refresh_all_ui()
			if intent == CoreTypes.LaunchIntent.RESUME:
				_resume_overlay.visible = false
				_set_info_text(DEFAULT_INFO_TEXT)
				_match_timer.start()
			else:
				_resume_details_label.text = (
					"%s • Fundações %d/52\nTempo: %s • %d pts"
					% [
						CoreTypes.difficulty_label(diff),
						_session.get_foundation_count(),
						CoreTypes.format_duration(_session.elapsed_seconds),
						_session.score,
					]
				)
				_resume_overlay.visible = true
		return

	start_new_game()


func _step_auto_complete() -> bool:
	var step: Dictionary = (
		_session.next_auto_complete_move() if (_session != null and not _session.is_won()) else {}
	)
	if step.is_empty():
		_stop_auto_complete()
		return false

	var action: String = str(step.get("action", ""))
	if action == "draw":
		var draw_res: Dictionary = _session.draw_or_recycle_stock()
		if str(draw_res.get("action", "none")) == "none":
			_stop_auto_complete()
			return false
		_play_sfx(AudioControllerService.SfxId.UI_CLICK, 1.12)
		_refresh_all_ui()
		return true

	if action == "move":
		var src_zone: int = int(step["source_zone"])
		var src_idx: int = int(step["source_index"])
		var pos: int = int(step["card_pos"])
		var dst_zone: int = int(step["target_zone"])
		var dst_idx: int = int(step["target_index"])
		var from_pos: Vector2 = _rect_pos_for(src_zone, src_idx, pos)
		var res: Dictionary = _session.move_cards(src_zone, src_idx, pos, dst_zone, dst_idx)
		if bool(res.get("moved", false)):
			var to_pos: Vector2 = _rect_pos_for_target(dst_zone, dst_idx)
			_board.play_move_animation(res.get("moved_cards", PackedInt32Array()), from_pos, to_pos)
			_play_sfx(AudioControllerService.SfxId.PIECE_MOVE, 1.15)
			_refresh_all_ui()
			if _session.is_won():
				_finish_match()
			return true

	_stop_auto_complete()
	return false


func _finish_match() -> void:
	_stop_auto_complete()
	_match_timer.stop()
	_clear_saved_match(_current_difficulty())
	_play_sfx(AudioControllerService.SfxId.VICTORY)
	_set_info_text("Parabéns! Todos os naipes completos!")

	var summary: PackedStringArray = PackedStringArray(
		[
			"Modo: %s" % Types.difficulty_summary(_current_difficulty()),
			"Jogadas: %d" % _session.moves_count,
			"Dicas usadas: %d" % _session.hints_used,
		]
	)
	var result: GameResult = (
		GameResult
		. create(
			GAME_ID,
			CoreTypes.GameMode.SOLO,
			CoreTypes.MatchOutcome.WIN,
			_current_difficulty(),
			"Você",
			1,
			"%d pts" % _session.score,
			_session.elapsed_seconds,
			{"score": _session.score, "moves": _session.moves_count},
			true,
			summary,
		)
	)
	game_finished.emit(result)
	_hud.show_result_dialog(result)


func _refresh_all_ui() -> void:
	if _hud != null:
		var diff_label: String = CoreTypes.difficulty_label(_current_difficulty())
		_hud.configure_header(
			"Paciência", "%s • %s" % [diff_label, Types.difficulty_summary(_current_difficulty())]
		)

	if _timer_label != null:
		var secs: int = _session.elapsed_seconds if _session != null else 0
		_timer_label.text = CoreTypes.format_duration(secs)

	if _score_value_label != null:
		_score_value_label.text = str(_session.score if _session != null else 0)

	if _moves_value_label != null:
		_moves_value_label.text = str(_session.moves_count if _session != null else 0)

	if _foundations_value_label != null:
		var cnt: int = _session.get_foundation_count() if _session != null else 0
		_foundations_value_label.text = "%d/52" % cnt

	if _undo_button != null:
		_undo_button.disabled = (
			_session == null or _auto_completing or _session.is_won() or not _session.can_undo()
		)

	if _hint_button != null:
		var rem: int = _session.get_hints_remaining() if _session != null else 0
		_hint_button.text = "Dica" if rem < 0 else "Dica (%d)" % rem
		_hint_button.disabled = (
			_session == null or _auto_completing or _session.is_won() or rem == 0
		)

	if _auto_button != null:
		var can_auto: bool = (
			_session != null and not _auto_completing and _session.can_auto_complete()
		)
		_auto_button.disabled = not can_auto
		_auto_button.theme_type_variation = &"PrimaryButton" if can_auto else &""

	if _board != null:
		_board.queue_redraw()


func _rect_pos_for(zone: int, index: int, card_pos: int) -> Vector2:
	if _board == null:
		return Vector2.ZERO
	if zone == Types.Zone.WASTE:
		return _board.get_waste_top_rect().position
	if zone == Types.Zone.FOUNDATION:
		return _board.get_foundation_rect(index).position
	if zone == Types.Zone.TABLEAU:
		return _board.get_tableau_card_rect(index, maxi(0, card_pos)).position
	return _board.get_stock_rect().position


func _rect_pos_for_target(zone: int, index: int) -> Vector2:
	if _board == null:
		return Vector2.ZERO
	if zone == Types.Zone.FOUNDATION:
		return _board.get_foundation_rect(index).position
	var pile: PackedInt32Array = _session.tableau[index]
	var pos: int = maxi(0, pile.size() - 1)
	return _board.get_tableau_card_rect(index, pos).position


func _set_info_text(text: String) -> void:
	if _info_label != null:
		_info_label.text = text


func _is_input_blocked() -> bool:
	return (_hud != null and _hud.is_overlay_open()) or _resume_overlay.visible


func _stop_auto_complete() -> void:
	_auto_completing = false
	if _auto_timer != null:
		_auto_timer.stop()


func _on_board_move_requested(
	src_zone: int,
	src_idx: int,
	card_pos: int,
	dst_zone: int,
	dst_idx: int,
) -> void:
	_consume_bool(perform_move(src_zone, src_idx, card_pos, dst_zone, dst_idx))


func _on_board_quick_move_requested(src_zone: int, src_idx: int, card_pos: int) -> void:
	_consume_bool(perform_quick_move(src_zone, src_idx, card_pos))


func _on_restart_pressed() -> void:
	_play_sfx(AudioControllerService.SfxId.UI_CLICK)
	_clear_saved_match(_current_difficulty())
	start_new_game()


func _on_resume_continue_pressed() -> void:
	_play_sfx(AudioControllerService.SfxId.UI_CLICK)
	_resume_overlay.visible = false
	_set_info_text(DEFAULT_INFO_TEXT)
	_refresh_all_ui()
	_match_timer.start()


func _on_resume_new_pressed() -> void:
	_play_sfx(AudioControllerService.SfxId.UI_CLICK)
	_clear_saved_match(_current_difficulty())
	start_new_game()


func _on_hud_exit_confirmed() -> void:
	_stop_auto_complete()
	_match_timer.stop()
	if _session != null and not _session.is_won():
		_persist_active_match()
	exit_requested.emit()


func _on_hud_replay_requested() -> void:
	_clear_saved_match(_current_difficulty())
	start_new_game()


func _on_match_timer_timeout() -> void:
	if _session == null or _session.is_won():
		_match_timer.stop()
		return
	if _is_input_blocked():
		return
	_session.elapsed_seconds += 1
	if _timer_label != null:
		_timer_label.text = CoreTypes.format_duration(_session.elapsed_seconds)


func _on_auto_timer_timeout() -> void:
	_consume_bool(_step_auto_complete())


func _persist_active_match() -> void:
	if _session == null or _session.is_won() or not _session.has_progress():
		return
	var manager: SaveManagerService = _resolve_save_manager()
	if manager == null:
		return
	var data: Dictionary = manager.get_game_custom_data(GAME_ID)
	var matches: Dictionary = data.get("active_matches", {}) as Dictionary
	var payload: Dictionary = _session.to_dict()
	payload["mode"] = CoreTypes.game_mode_to_key(CoreTypes.GameMode.SOLO)
	payload["saved_at"] = int(Time.get_unix_time_from_system())
	payload["hub_summary"] = (
		"Fundações %d/52 • %d jogadas" % [_session.get_foundation_count(), _session.moves_count]
	)
	matches[CoreTypes.difficulty_to_key(_session.difficulty)] = payload
	data["active_matches"] = matches
	var err: Error = manager.set_game_custom_data(GAME_ID, data)
	if err != OK:
		push_warning("SolitaireGame: falha ao salvar partida (%d)." % err)


func _load_saved_match(difficulty: CoreTypes.Difficulty) -> SessionScript:
	var manager: SaveManagerService = _resolve_save_manager()
	if manager == null:
		return null
	var data: Dictionary = manager.get_game_custom_data(GAME_ID)
	var matches: Variant = data.get("active_matches", {})
	if not matches is Dictionary:
		return null
	var key: String = CoreTypes.difficulty_to_key(difficulty)
	var raw: Variant = (matches as Dictionary).get(key, {})
	if not raw is Dictionary or (raw as Dictionary).is_empty():
		return null
	var loaded: SessionScript = SessionScript.from_dict(raw as Dictionary)
	if loaded == null or loaded.is_won() or not loaded.has_progress():
		_clear_saved_match(difficulty)
		return null
	return loaded


func _clear_saved_match(difficulty: CoreTypes.Difficulty) -> void:
	var manager: SaveManagerService = _resolve_save_manager()
	if manager == null:
		return
	var data: Dictionary = manager.get_game_custom_data(GAME_ID)
	var matches: Variant = data.get("active_matches", {})
	if not matches is Dictionary:
		return
	var dict: Dictionary = matches as Dictionary
	var key: String = CoreTypes.difficulty_to_key(difficulty)
	if dict.erase(key):
		data["active_matches"] = dict
		var err: Error = manager.set_game_custom_data(GAME_ID, data)
		if err != OK:
			push_warning("SolitaireGame: falha ao limpar save (%d)." % err)


func _current_difficulty() -> CoreTypes.Difficulty:
	if session_config != null:
		return session_config.difficulty
	return CoreTypes.Difficulty.MEDIUM


func _current_launch_intent() -> CoreTypes.LaunchIntent:
	if session_config != null:
		return session_config.get_launch_intent()
	return CoreTypes.LaunchIntent.AUTO


func _next_random_seed() -> int:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.randomize()
	return maxi(1, int(rng.randi() & 0x7FFFFFFF))


func _resolve_save_manager() -> SaveManagerService:
	if _save_manager != null:
		return _save_manager
	var node: Node = get_node_or_null("/root/SaveManager")
	if node is SaveManagerService:
		return node as SaveManagerService
	return null


func _play_sfx(sfx_id: AudioControllerService.SfxId, pitch_scale: float = 1.0) -> void:
	var node: Node = get_node_or_null("/root/AudioController")
	if node is AudioControllerService:
		(node as AudioControllerService).play_preset(sfx_id, pitch_scale)


func _consume_bool(_val: bool) -> void:
	pass

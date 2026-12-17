extends GameModule
## Controlador principal da Senha Lógica (pack-ready, sem class_name).

const Types = preload("res://games/mastermind/logic/MastermindTypes.gd")
const SessionScript = preload("res://games/mastermind/logic/MastermindSession.gd")
const BoardScript = preload("res://games/mastermind/ui/MastermindBoard.gd")
const PaletteScript = preload("res://games/mastermind/ui/MastermindPalette.gd")

const GAME_ID: String = Types.GAME_ID
const DEFAULT_INFO_TEXT: String = "Ouro: posição exata • Marfim: símbolo em outra posição."

var _session: SessionScript
var _save_manager: SaveManagerService
var _best_attempts: int = 0
var _animations_enabled: bool = true
var _skip_saved_prompt_for_test: bool = false
var _entry_started: bool = false
var _timer_label: Label

@onready var _hud: BaseGameHUD = %BaseGameHUD
@onready var _board: BoardScript = %MastermindBoard
@onready var _palette: PaletteScript = %MastermindPalette
@onready var _attempts_value_label: Label = %AttemptsValueLabel
@onready var _hints_value_label: Label = %HintsValueLabel
@onready var _best_value_label: Label = %BestValueLabel
@onready var _info_label: Label = %InfoLabel
@onready var _backspace_button: Button = %BackspaceButton
@onready var _hint_button: Button = %HintButton
@onready var _restart_button: Button = %RestartButton
@onready var _submit_button: Button = %SubmitButton
@onready var _resume_overlay: ColorRect = %ResumeOverlay
@onready var _resume_details_label: Label = %ResumeDetailsLabel
@onready var _resume_continue_btn: Button = %ResumeContinueButton
@onready var _resume_new_btn: Button = %ResumeNewButton
@onready var _match_timer: Timer = %MatchTimer


func _ready() -> void:
	_setup_hud_extras()
	_connect_signals()
	if _session == null:
		if session_config != null:
			_begin_entry_flow()
		else:
			call_deferred("_ensure_started")


func _exit_tree() -> void:
	if _session != null and not _session.is_game_over():
		_persist_active_match()


func _notification(what: int) -> void:
	if (
		(what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT)
		and _session != null
		and not _session.is_game_over()
	):
		_persist_active_match()


func _unhandled_input(event: InputEvent) -> void:
	if _session == null or _is_input_blocked():
		return
	if event is InputEventKey:
		var key_evt: InputEventKey = event as InputEventKey
		if not key_evt.pressed or key_evt.echo:
			return
		var key_num: int = _digit_symbol_from_key(key_evt.keycode)
		if key_num >= 0:
			press_symbol(key_num)
			get_viewport().set_input_as_handled()
		elif key_evt.keycode == KEY_BACKSPACE:
			press_backspace()
			get_viewport().set_input_as_handled()
		elif key_evt.keycode == KEY_ENTER or key_evt.keycode == KEY_KP_ENTER:
			_consume_bool(press_submit())
			get_viewport().set_input_as_handled()
		elif key_evt.keycode == KEY_H:
			_consume_bool(press_hint())
			get_viewport().set_input_as_handled()
		elif key_evt.keycode == KEY_R:
			press_restart()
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


func start_new_game(seed_value: int = 0) -> void:
	_entry_started = true
	_session = SessionScript.create(_current_difficulty(), seed_value)
	_best_attempts = _load_best_attempts(_current_difficulty())
	if is_node_ready():
		_hud.hide_overlays()
		_resume_overlay.visible = false
		_board.animations_enabled = _animations_enabled
		_board.set_session(_session)
		_palette.set_session(_session)
		_set_info_text(DEFAULT_INFO_TEXT)
		_refresh_all_ui()
		_match_timer.start()


func load_session_for_testing(custom_session: SessionScript) -> void:
	_entry_started = true
	_session = custom_session
	_best_attempts = _load_best_attempts(_current_difficulty())
	if is_node_ready():
		_hud.hide_overlays()
		_resume_overlay.visible = false
		_board.animations_enabled = _animations_enabled
		_board.set_session(_session)
		_palette.set_session(_session)
		_set_info_text(DEFAULT_INFO_TEXT)
		_refresh_all_ui()
		if _session != null and not _session.is_game_over():
			_match_timer.start()
		else:
			_match_timer.stop()


func get_session() -> SessionScript:
	return _session


func handle_slot_tap(slot_index: int) -> void:
	if _session == null or _is_input_blocked() or _session.is_game_over():
		return
	_session.select_slot(slot_index)
	_play_sfx(AudioControllerService.SfxId.UI_CLICK, 1.05)
	_refresh_all_ui()


func press_symbol(symbol_id: int) -> void:
	if _session == null or _is_input_blocked() or _session.is_game_over():
		return
	var res: Dictionary = _session.place_symbol(symbol_id)
	if not bool(res.get("ok", false)):
		if str(res.get("reason", "")) == "duplicate":
			_set_info_text("Modo Fácil: este símbolo já está na tentativa.")
		return
	_play_sfx(AudioControllerService.SfxId.PIECE_MOVE)
	_set_info_text(DEFAULT_INFO_TEXT)
	_refresh_all_ui()


func press_backspace() -> void:
	if _session == null or _is_input_blocked() or _session.is_game_over():
		return
	if not _session.backspace():
		return
	_play_sfx(AudioControllerService.SfxId.UI_CLICK, 0.92)
	_refresh_all_ui()


func press_hint() -> bool:
	if _session == null or _is_input_blocked() or _session.is_game_over():
		return false
	var res: Dictionary = _session.use_hint()
	if not bool(res.get("used", false)):
		return false
	var slot: int = int(res["slot"])
	var info: Dictionary = Types.symbol_info(int(res["symbol"]))
	_play_sfx(AudioControllerService.SfxId.PIECE_HIT, 1.15)
	_set_info_text("Dica: posição %d é %s." % [slot + 1, str(info["name"])])
	_refresh_all_ui()
	_persist_active_match()
	return true


func press_submit() -> bool:
	if _session == null or _is_input_blocked() or _session.is_game_over():
		return false
	var res: Dictionary = _session.submit_guess()
	if not bool(res.get("submitted", false)):
		return false

	_board.play_reveal_animation(int(res["attempt_index"]))
	var exact: int = int(res["exact"])
	var partial: int = int(res["partial"])
	_set_info_text("Resultado: %d exato(s) • %d em outra posição." % [exact, partial])
	_refresh_all_ui()

	if _session.is_game_over():
		_finish_match()
	else:
		_play_sfx(AudioControllerService.SfxId.PIECE_HIT)
		_persist_active_match()
	return true


func press_restart() -> void:
	if _is_input_blocked():
		return
	_play_sfx(AudioControllerService.SfxId.UI_CLICK)
	_clear_saved_match(_current_difficulty())
	start_new_game()


func is_resume_overlay_open() -> bool:
	return _resume_overlay != null and _resume_overlay.visible


func get_attempts_text() -> String:
	return _attempts_value_label.text if _attempts_value_label != null else ""


func get_best_text() -> String:
	return _best_value_label.text if _best_value_label != null else ""


func get_info_text() -> String:
	return _info_label.text if _info_label != null else ""


func _connect_signals() -> void:
	var conns: Array[Error] = [
		_hud.exit_confirmed.connect(_on_hud_exit_confirmed),
		_hud.replay_requested.connect(_on_hud_replay_requested),
		_board.slot_tapped.connect(handle_slot_tap),
		_palette.symbol_pressed.connect(press_symbol),
		_backspace_button.pressed.connect(press_backspace),
		_hint_button.pressed.connect(_on_hint_pressed),
		_restart_button.pressed.connect(press_restart),
		_submit_button.pressed.connect(_on_submit_pressed),
		_resume_continue_btn.pressed.connect(_on_resume_continue_pressed),
		_resume_new_btn.pressed.connect(_on_resume_new_pressed),
		_match_timer.timeout.connect(_on_match_timer_timeout),
	]
	for err in conns:
		if err != OK:
			push_warning("MastermindGame: falha ao conectar sinal (%d)." % err)


func _setup_hud_extras() -> void:
	_timer_label = Label.new()
	_timer_label.name = "TimerLabel"
	_timer_label.text = "00:00"
	_timer_label.add_theme_font_size_override("font_size", 34)
	_timer_label.add_theme_color_override("font_color", Color(0.14, 0.08, 0.04, 1.0))
	_hud.get_extra_slot().add_child(_timer_label)


func _ensure_started() -> void:
	if not _entry_started and _session == null:
		_begin_entry_flow()


func _begin_entry_flow() -> void:
	_entry_started = true
	_hud.hide_overlays()
	_board.animations_enabled = _animations_enabled
	_best_attempts = _load_best_attempts(_current_difficulty())
	var intent: CoreTypes.LaunchIntent = _current_launch_intent()
	if intent == CoreTypes.LaunchIntent.NEW_GAME:
		_clear_saved_match(_current_difficulty())
		start_new_game()
		return

	if not _skip_saved_prompt_for_test or intent == CoreTypes.LaunchIntent.RESUME:
		var saved: SessionScript = _load_saved_match(_current_difficulty())
		if saved != null:
			_session = saved
			_board.set_session(_session)
			_palette.set_session(_session)
			_refresh_all_ui()
			if intent == CoreTypes.LaunchIntent.RESUME:
				_resume_overlay.visible = false
				_set_info_text(DEFAULT_INFO_TEXT)
				_match_timer.start()
				return
			_resume_details_label.text = (
				"%s • %s\nTentativas: %d / %d"
				% [
					CoreTypes.difficulty_label(_current_difficulty()),
					CoreTypes.format_duration(_session.elapsed_seconds),
					_session.attempts.size(),
					_session.max_attempts,
				]
			)
			_resume_overlay.visible = true
			_match_timer.stop()
			return

	start_new_game()


func _finish_match() -> void:
	_match_timer.stop()
	_clear_saved_match(_current_difficulty())

	var won: bool = _session.is_won()
	var used_attempts: int = _session.attempts.size()
	var score_label: String = ""
	if won:
		if _best_attempts <= 0 or used_attempts < _best_attempts:
			_best_attempts = used_attempts
			_persist_best_attempts(_current_difficulty(), _best_attempts)
			_refresh_all_ui()
		var brilliant_limit: int = 4 if _session.code_length == 4 else 5
		score_label = "Mente Brilhante" if used_attempts <= brilliant_limit else "Senha Decifrada"
		_play_sfx(AudioControllerService.SfxId.VICTORY)
		_set_info_text("Senha decifrada em %d tentativa(s)!" % used_attempts)
	else:
		_play_sfx(AudioControllerService.SfxId.DEFEAT)
		_set_info_text("Fim das tentativas. Veja a senha revelada no topo.")

	if not _session.result_reported:
		_session.result_reported = true
		var summary: PackedStringArray = PackedStringArray(
			[
				"Tentativas usadas: %d / %d" % [used_attempts, _session.max_attempts],
				"Dicas utilizadas: %d" % _session.hints_used,
			]
		)
		var outcome: CoreTypes.MatchOutcome = (
			CoreTypes.MatchOutcome.WIN if won else CoreTypes.MatchOutcome.LOSS
		)
		var result: GameResult = (
			GameResult
			. create(
				GAME_ID,
				CoreTypes.GameMode.SOLO,
				outcome,
				_current_difficulty(),
				"",
				1,
				score_label,
				maxi(1, _session.elapsed_seconds),
				{
					"attempts": used_attempts,
					"max_attempts": _session.max_attempts,
					"hints_used": _session.hints_used,
					"seed": _session.seed_value,
				},
				won,
				summary,
			)
		)
		game_finished.emit(result)
		_hud.show_result_dialog(result)


func _refresh_all_ui() -> void:
	var cfg: Dictionary = Types.config_for(_current_difficulty())
	if _hud != null:
		var diff_label: String = CoreTypes.difficulty_label(_current_difficulty())
		_hud.configure_header("Senha Lógica", "%s • %s" % [diff_label, str(cfg["label"])])

	if _timer_label != null:
		var secs: int = _session.elapsed_seconds if _session != null else 0
		_timer_label.text = CoreTypes.format_duration(secs)

	if _attempts_value_label != null:
		if _session == null:
			_attempts_value_label.text = "1 / 10"
		else:
			var shown: int = (
				_session.attempts.size()
				if _session.is_game_over()
				else mini(_session.attempts.size() + 1, _session.max_attempts)
			)
			_attempts_value_label.text = "%d / %d" % [shown, _session.max_attempts]

	if _hints_value_label != null:
		var rem_hints: int = (
			maxi(0, _session.max_hints - _session.hints_used) if _session != null else 0
		)
		_hints_value_label.text = str(rem_hints)

	if _best_value_label != null:
		_best_value_label.text = "-" if _best_attempts <= 0 else "%d tent." % _best_attempts

	if _hint_button != null:
		_hint_button.disabled = _session == null or not _session.can_use_hint()

	if _submit_button != null:
		_submit_button.disabled = _session == null or not _session.can_submit()

	if _backspace_button != null:
		var has_input: bool = false
		if _session != null and not _session.is_game_over():
			for val in _session.current_guess:
				if val != Types.EMPTY_SLOT:
					has_input = true
					break
		_backspace_button.disabled = not has_input

	if _board != null:
		_board.queue_redraw()
	if _palette != null:
		_palette.queue_redraw()


func _set_info_text(text: String) -> void:
	if _info_label != null:
		_info_label.text = text


func _is_input_blocked() -> bool:
	return (_hud != null and _hud.is_overlay_open()) or _resume_overlay.visible


func _digit_symbol_from_key(keycode: Key) -> int:
	if keycode >= KEY_1 and keycode <= KEY_8:
		return int(keycode - KEY_1)
	if keycode >= KEY_KP_1 and keycode <= KEY_KP_8:
		return int(keycode - KEY_KP_1)
	return -1


func _on_hint_pressed() -> void:
	_consume_bool(press_hint())


func _on_submit_pressed() -> void:
	_consume_bool(press_submit())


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
	_match_timer.stop()
	if _session != null and not _session.is_game_over():
		_persist_active_match()
	exit_requested.emit()


func _on_hud_replay_requested() -> void:
	_clear_saved_match(_current_difficulty())
	start_new_game()


func _on_match_timer_timeout() -> void:
	if _session == null or _session.is_game_over():
		_match_timer.stop()
		return
	if _is_input_blocked():
		return
	_session.elapsed_seconds += 1
	if _timer_label != null:
		_timer_label.text = CoreTypes.format_duration(_session.elapsed_seconds)


func _persist_active_match() -> void:
	if _session == null or _session.is_game_over() or not _session.has_progress():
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
		"Tentativas: %d / %d" % [_session.attempts.size(), _session.max_attempts]
	)
	matches[CoreTypes.difficulty_to_key(_session.difficulty)] = payload
	data["active_matches"] = matches
	var err: Error = manager.set_game_custom_data(GAME_ID, data)
	if err != OK:
		push_warning("MastermindGame: falha ao salvar partida (%d)." % err)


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
	if loaded == null or loaded.is_game_over() or not loaded.has_progress():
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
			push_warning("MastermindGame: falha ao limpar save (%d)." % err)


func _load_best_attempts(difficulty: CoreTypes.Difficulty) -> int:
	var manager: SaveManagerService = _resolve_save_manager()
	if manager == null:
		return 0
	var data: Dictionary = manager.get_game_custom_data(GAME_ID)
	var scores: Variant = data.get("best_attempts", {})
	if not scores is Dictionary:
		return 0
	return maxi(0, int((scores as Dictionary).get(CoreTypes.difficulty_to_key(difficulty), 0)))


func _persist_best_attempts(difficulty: CoreTypes.Difficulty, value: int) -> void:
	var manager: SaveManagerService = _resolve_save_manager()
	if manager == null:
		return
	var data: Dictionary = manager.get_game_custom_data(GAME_ID)
	var scores: Variant = data.get("best_attempts", {})
	var dict: Dictionary = (scores as Dictionary).duplicate(true) if scores is Dictionary else {}
	dict[CoreTypes.difficulty_to_key(difficulty)] = value
	data["best_attempts"] = dict
	var err: Error = manager.set_game_custom_data(GAME_ID, data)
	if err != OK:
		push_warning("MastermindGame: falha ao salvar recorde (%d)." % err)


func _current_difficulty() -> CoreTypes.Difficulty:
	if session_config != null:
		return session_config.difficulty
	return CoreTypes.Difficulty.MEDIUM


func _current_launch_intent() -> CoreTypes.LaunchIntent:
	if session_config != null:
		return session_config.get_launch_intent()
	return CoreTypes.LaunchIntent.AUTO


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

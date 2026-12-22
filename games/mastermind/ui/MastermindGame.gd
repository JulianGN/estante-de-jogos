extends GameModule
## Controlador principal da Senha Lógica (pack-ready, sem class_name).

const Types = preload("res://games/mastermind/logic/MastermindTypes.gd")
const SessionScript = preload("res://games/mastermind/logic/MastermindSession.gd")
const BoardScript = preload("res://games/mastermind/ui/MastermindBoard.gd")
const PaletteScript = preload("res://games/mastermind/ui/MastermindPalette.gd")

const GAME_ID: String = Types.GAME_ID
const DEFAULT_INFO_TEXT: String = "Ouro: posição exata • Marfim: símbolo em outra posição."
const ICON_ERASE: Texture2D = preload("res://core/assets/icons/icon_erase.svg")
const ICON_HINT: Texture2D = preload("res://core/assets/icons/icon_hint.svg")
const ICON_RESTART: Texture2D = preload("res://core/assets/icons/icon_restart.svg")
const ICON_CONFIRM: Texture2D = preload("res://core/assets/icons/icon_confirm.svg")
const ICON_HELP: Texture2D = preload("res://core/assets/icons/icon_help.svg")
const ICON_CHEVRON_UP: Texture2D = preload("res://core/assets/icons/icon_chevron_up.svg")
const ICON_CHEVRON_DOWN: Texture2D = preload("res://core/assets/icons/icon_chevron_down.svg")

var _session: SessionScript
var _save_manager: SaveManagerService
var _best_attempts: int = 0
var _animations_enabled: bool = true
var _skip_saved_prompt_for_test: bool = false
var _entry_started: bool = false
var _coach_active: bool = false
var _saved_before_coach: Dictionary = {}
var _timer_label: Label

@onready var _hud: BaseGameHUD = %BaseGameHUD
@onready var _main_margin: MarginContainer = %MainMargin
@onready var _stats_row: HBoxContainer = %StatsRow
@onready var _toast_anchor: MarginContainer = %ToastAnchor
@onready var _tutorial_toast: TutorialToast = %TutorialToast
@onready var _help_modal: HelpModal = %HelpModal
@onready var _confirm_modal: ConfirmModal = %ConfirmModal
@onready var _tour_overlay: GuidedTourOverlay = %GuidedTourOverlay
@onready var _board: BoardScript = %MastermindBoard
@onready var _palette: PaletteScript = %MastermindPalette
@onready var _attempts_value_label: Label = %AttemptsValueLabel
@onready var _hints_value_label: Label = %HintsValueLabel
@onready var _best_value_label: Label = %BestValueLabel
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
	if _tour_overlay != null and _tour_overlay.handle_back_request():
		return true
	if _help_modal != null and _help_modal.handle_back_request():
		return true
	if _confirm_modal != null and _confirm_modal.handle_back_request():
		return true
	if _resume_overlay != null and _resume_overlay.visible:
		return true
	if _hud != null:
		return _hud.handle_back_request()
	return false


func set_animations_enabled(enabled: bool) -> void:
	_animations_enabled = enabled
	if is_node_ready() and _board != null:
		_board.animations_enabled = enabled
	if is_node_ready() and _tour_overlay != null:
		_tour_overlay.animations_enabled = enabled


func set_skip_saved_prompt_for_test(skip: bool) -> void:
	_skip_saved_prompt_for_test = skip


func set_save_manager(manager: SaveManagerService) -> void:
	_save_manager = manager
	if is_node_ready() and _help_modal != null:
		_help_modal.set_save_manager(manager)
	if is_node_ready() and _tour_overlay != null:
		_tour_overlay.set_save_manager(manager)


func start_new_game(seed_value: int = 0) -> void:
	_entry_started = true
	_session = SessionScript.create(_current_difficulty(), seed_value)
	_best_attempts = _load_best_attempts(_current_difficulty())
	if is_node_ready():
		_hud.hide_overlays()
		_resume_overlay.visible = false
		_confirm_modal.close_modal()
		_board.animations_enabled = _animations_enabled
		_board.set_session(_session)
		_palette.set_session(_session)
		_tutorial_toast.hide_toast()
		_refresh_all_ui()
		if _help_modal.is_tutorial_enabled():
			_show_toast("Monte uma sequência com os símbolos abaixo e confirme.", 5.0, "mm_start")
		_match_timer.start()


func load_session_for_testing(custom_session: SessionScript) -> void:
	_entry_started = true
	_session = custom_session
	_best_attempts = _load_best_attempts(_current_difficulty())
	if is_node_ready():
		_hud.hide_overlays()
		_resume_overlay.visible = false
		_confirm_modal.close_modal()
		_board.animations_enabled = _animations_enabled
		_board.set_session(_session)
		_palette.set_session(_session)
		_tutorial_toast.hide_toast()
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
			_show_toast("Modo Fácil: este símbolo já está na tentativa.", 3.5, "mm_dup")
		return
	_play_sfx(AudioControllerService.SfxId.PIECE_MOVE)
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
	_show_toast("Dica: posição %d é %s." % [slot + 1, str(info["name"])], 4.5, "mm_hint_%d" % slot)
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
	if _help_modal != null and _help_modal.is_tutorial_enabled():
		_show_toast(
			"Ouro: %d na posição exata • Marfim: %d em outra posição." % [exact, partial],
			5.0,
			"mm_res_%d" % _session.attempts.size(),
		)
	else:
		_show_toast("%d ouro • %d marfim" % [exact, partial], 3.0)
	_refresh_all_ui()

	if _session.is_game_over():
		_finish_match()
	else:
		_play_sfx(AudioControllerService.SfxId.PIECE_HIT)
		_persist_active_match()
	return true


func press_restart() -> void:
	open_restart_confirmation()


func open_restart_confirmation() -> void:
	if _is_input_blocked():
		return
	_play_sfx(AudioControllerService.SfxId.UI_CLICK)
	_confirm_modal.open_modal()


func confirm_restart() -> void:
	_play_sfx(AudioControllerService.SfxId.UI_CLICK)
	_clear_saved_match(_current_difficulty())
	start_new_game()


func start_coach_mode() -> void:
	if _tour_overlay == null:
		return
	if not _coach_active and _session != null and _session.has_progress():
		_saved_before_coach = _session.to_dict()
	_coach_active = true
	if _hud != null and _hud.is_header_collapsed():
		_hud.set_header_collapsed(false)
	start_new_game()
	_tour_overlay.start_coach("Iniciando guia ao vivo...", false)
	_refresh_coach_tip()


func _on_coach_exited(_completed: bool) -> void:
	_coach_active = false
	if not _saved_before_coach.is_empty():
		var restored: SessionScript = SessionScript.from_dict(_saved_before_coach)
		_saved_before_coach = {}
		if restored != null:
			_session = restored
			_board.set_session(_session)
			_palette.set_session(_session)
			_refresh_all_ui()
			if not _session.is_game_over():
				_match_timer.start()
			return
	_saved_before_coach = {}
	_refresh_all_ui()


func _find_coach_slot_suggestion() -> Dictionary:
	if _session == null or _session.is_game_over():
		return {}
	for i in range(_session.code_length):
		if _session.current_guess[i] != _session.secret[i]:
			var sym: int = _session.secret[i]
			var info: Dictionary = Types.symbol_info(sym)
			return {
				"action": "place",
				"slot": i,
				"symbol": sym,
				"message": "Coloque %s na posição %d." % [str(info["name"]), i + 1],
			}
	return {
		"action": "submit",
		"message": "Tentativa completa! Toque em Confirmar.",
	}


func _refresh_coach_tip() -> void:
	if not _coach_active or _tour_overlay == null or not _tour_overlay.is_coach_active():
		return
	if _session == null:
		return
	if _session.is_game_over():
		var msg: String = (
			"Senha decifrada em %d tentativa(s)!" % _session.attempts.size()
			if _session.is_won()
			else "Fim das tentativas na partida guiada."
		)
		_tour_overlay.update_coach_tip(msg, false, true)
		return
	var tip: Dictionary = _find_coach_slot_suggestion()
	_tour_overlay.update_coach_tip(str(tip.get("message", "")), not tip.is_empty(), false)


func _on_coach_apply_requested() -> void:
	if not _coach_active or _session == null or _session.is_game_over():
		return
	var tip: Dictionary = _find_coach_slot_suggestion()
	var act: String = str(tip.get("action", ""))
	if act == "place":
		_session.select_slot(int(tip["slot"]))
		press_symbol(int(tip["symbol"]))
	elif act == "submit":
		_consume_bool(press_submit())


func start_guided_tour() -> bool:
	if _tour_overlay == null:
		return false
	if _hud != null and _hud.is_header_collapsed():
		_hud.set_header_collapsed(false)
	return _tour_overlay.start_tour()


func open_help() -> void:
	_play_sfx(AudioControllerService.SfxId.UI_CLICK)
	_help_modal.open_modal()


func is_resume_overlay_open() -> bool:
	return _resume_overlay != null and _resume_overlay.visible


func get_attempts_text() -> String:
	return _attempts_value_label.text if _attempts_value_label != null else ""


func get_best_text() -> String:
	return _best_value_label.text if _best_value_label != null else ""


func get_info_text() -> String:
	return _tutorial_toast.get_message_text() if _tutorial_toast != null else ""


func _connect_signals() -> void:
	var conns: Array[Error] = [
		_hud.exit_confirmed.connect(_on_hud_exit_confirmed),
		_hud.replay_requested.connect(_on_hud_replay_requested),
		_hud.help_requested.connect(open_help),
		_hud.header_collapsed_changed.connect(_on_header_collapsed_changed),
		_help_modal.tour_requested.connect(start_guided_tour),
		_tour_overlay.coach_requested.connect(start_coach_mode),
		_tour_overlay.coach_apply_requested.connect(_on_coach_apply_requested),
		_tour_overlay.coach_exited.connect(_on_coach_exited),
		_confirm_modal.confirmed.connect(confirm_restart),
		_board.slot_tapped.connect(handle_slot_tap),
		_palette.symbol_pressed.connect(press_symbol),
		_backspace_button.pressed.connect(press_backspace),
		_hint_button.pressed.connect(_on_hint_pressed),
		_restart_button.pressed.connect(open_restart_confirmation),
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
	_hud.set_help_button_visible(true)
	_hud.set_header_collapsible(true)
	(
		_confirm_modal
		. configure(
			"Reiniciar partida?",
			"O progresso atual da Senha Lógica será perdido.",
			"Reiniciar",
			"Cancelar",
		)
	)
	_help_modal.set_save_manager(_save_manager)
	var sections: PackedStringArray = PackedStringArray(
		[
			"OBJETIVO\nDescubra a sequência secreta de símbolos dentro do limite de tentativas.",
			(
				"COMO LER AS DICAS\nPino Ouro: símbolo certo na posição exata.\n"
				+ "Pino Marfim: símbolo existe na senha, mas está em outra posição.\n"
				+ "Espaço vazio: símbolo não pertence à senha."
			),
			"MODOS\nNo modo Fácil os símbolos não se repetem. Em níveis mais difíceis podem repetir.",
		]
	)
	_help_modal.configure(GAME_ID, "Ajuda · Senha Lógica", sections)
	var legend: Array[Dictionary] = [
		{
			"icon": ICON_ERASE,
			"label": "Apagar",
			"description": "Remove o último símbolo da tentativa atual.",
		},
		{
			"icon": ICON_HINT,
			"label": "Dica",
			"description": "Revela o símbolo exato de uma posição.",
		},
		{
			"icon": ICON_RESTART,
			"label": "Novo",
			"description": "Abre confirmação para iniciar outra partida.",
		},
		{
			"icon": ICON_CONFIRM,
			"label": "Confirmar",
			"description": "Envia a tentativa e mostra os pinos de resposta.",
		},
		{
			"icon": ICON_HELP,
			"label": "Ajuda",
			"description": "Abre regras, dicionário de ícones e modo tutorial.",
		},
		{
			"icon": ICON_CHEVRON_UP,
			"label": "Recolher topo",
			"description": "Oculta o cabeçalho e o placar para ampliar o tabuleiro.",
		},
		{
			"icon": ICON_CHEVRON_DOWN,
			"label": "Expandir topo",
			"description": "Exibe novamente o cabeçalho e o placar.",
		},
	]
	_help_modal.configure_icon_legend(legend)
	_help_modal.set_tour_available(true)
	_tour_overlay.set_save_manager(_save_manager)
	_tour_overlay.animations_enabled = _animations_enabled
	var tour_steps: Array[GuidedTourStep] = [
		(
			GuidedTourStep
			. create(
				"stats",
				"Tentativas e Dicas",
				"Veja em qual tentativa você está e quantas dicas restam.",
				_stats_row,
			)
		),
		(
			GuidedTourStep
			. create(
				"board",
				"Tabuleiro e Pinos",
				(
					"Após confirmar, os pinos Ouro indicam acertos na posição exata "
					+ "e os pinos Marfim indicam símbolos em outra posição."
				),
				_board,
			)
		),
		(
			GuidedTourStep
			. create(
				"palette",
				"Paleta de Símbolos",
				"Toque nos símbolos abaixo para preencher a tentativa atual.",
				_palette,
			)
		),
		(
			GuidedTourStep
			. create(
				"actions",
				"Ações da Tentativa",
				"Apague o último símbolo, peça uma dica, reinicie ou confirme a jogada.",
				_submit_button.get_parent() as Control,
			)
		),
	]
	_tour_overlay.configure(GAME_ID, tour_steps)
	_tour_overlay.set_coach_available(true)


func _on_header_collapsed_changed(collapsed: bool) -> void:
	_stats_row.visible = not collapsed
	_main_margin.add_theme_constant_override("margin_top", 20 if collapsed else 168)
	_toast_anchor.offset_top = 24.0 if collapsed else 276.0
	_toast_anchor.offset_bottom = 148.0 if collapsed else 400.0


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
				_tutorial_toast.hide_toast()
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
	if _coach_active:
		_refresh_all_ui()
		return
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
		_show_toast("Senha decifrada em %d tentativa(s)!" % used_attempts, 3.5, "mm_win")
	else:
		_play_sfx(AudioControllerService.SfxId.DEFEAT)
		_show_toast("Fim das tentativas. Veja a senha revelada no topo.", 3.5, "mm_loss")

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
	if _coach_active:
		_refresh_coach_tip()


func _show_toast(text: String, duration: float = 4.0, dedupe_key: String = "") -> void:
	if _tutorial_toast != null:
		_tutorial_toast.show_message(text, duration, dedupe_key)


func _is_input_blocked() -> bool:
	return (
		(_hud != null and _hud.is_overlay_open())
		or _resume_overlay.visible
		or (_help_modal != null and _help_modal.is_open())
		or (_confirm_modal != null and _confirm_modal.is_open())
		or (_tour_overlay != null and _tour_overlay.is_active())
	)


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
	_tutorial_toast.hide_toast()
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
	if _coach_active:
		return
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
	if _coach_active:
		return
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

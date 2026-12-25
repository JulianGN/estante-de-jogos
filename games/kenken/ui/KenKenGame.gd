extends GameModule
## Controlador principal da partida de KenKen (pack-ready, sem class_name).

const Types = preload("res://games/kenken/logic/KenKenTypes.gd")
const SessionScript = preload("res://games/kenken/logic/KenKenSession.gd")
const BoardScript = preload("res://games/kenken/ui/KenKenBoard.gd")
const KeypadScript = preload("res://games/kenken/ui/KenKenKeypad.gd")

const GAME_ID: String = Types.GAME_ID
const ICON_UNDO: Texture2D = preload("res://core/assets/icons/icon_undo.svg")
const ICON_ERASE: Texture2D = preload("res://core/assets/icons/icon_erase.svg")
const ICON_NOTES: Texture2D = preload("res://core/assets/icons/icon_notes.svg")
const ICON_HINT: Texture2D = preload("res://core/assets/icons/icon_hint.svg")
const ICON_HELP: Texture2D = preload("res://core/assets/icons/icon_help.svg")
const ICON_CHEVRON_UP: Texture2D = preload("res://core/assets/icons/icon_chevron_up.svg")
const ICON_CHEVRON_DOWN: Texture2D = preload("res://core/assets/icons/icon_chevron_down.svg")

var _session: SessionScript
var _save_manager: SaveManagerService
var _animations_enabled: bool = true
var _skip_saved_prompt_for_test: bool = false
var _entry_started: bool = false
var _selected_cell: int = -1
var _notes_mode: bool = false
var _gen_thread: Thread
var _generating: bool = false
var _coach_active: bool = false
var _saved_before_coach: Dictionary = {}
var _timer_label: Label
var _mistakes_label: Label

@onready var _hud: BaseGameHUD = %BaseGameHUD
@onready var _main_margin: MarginContainer = %MainMargin
@onready var _toast_anchor: MarginContainer = %ToastAnchor
@onready var _tutorial_toast: TutorialToast = %TutorialToast
@onready var _help_modal: HelpModal = %HelpModal
@onready var _tour_overlay: GuidedTourOverlay = %GuidedTourOverlay
@onready var _board: BoardScript = %KenKenBoard
@onready var _keypad: KeypadScript = %KenKenKeypad
@onready var _gen_overlay: ColorRect = %GeneratingOverlay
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
	_wait_generation_thread()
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
	if _session == null or _is_input_blocked() or _session.is_game_over():
		return
	if event is InputEventKey:
		var key_evt: InputEventKey = event as InputEventKey
		if not key_evt.pressed or key_evt.echo:
			return
		var code: Key = key_evt.keycode
		if code >= KEY_1 and code <= KEY_6:
			_on_digit_pressed(int(code) - int(KEY_1) + 1)
			get_viewport().set_input_as_handled()
		elif code == KEY_BACKSPACE or code == KEY_DELETE:
			press_erase()
			get_viewport().set_input_as_handled()
		elif code == KEY_N:
			_on_notes_toggled(not _notes_mode)
			get_viewport().set_input_as_handled()
		elif code == KEY_Z:
			press_undo()
			get_viewport().set_input_as_handled()
		elif code == KEY_H:
			press_hint()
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


func start_new_game(custom_seed: int = -1, synchronous: bool = false) -> void:
	_entry_started = true
	_wait_generation_thread()
	var diff: CoreTypes.Difficulty = _current_difficulty()
	var chosen_seed: int = custom_seed if custom_seed >= 0 else _next_random_seed()
	_clear_saved_match(diff)
	if synchronous or not is_inside_tree():
		var created: SessionScript = SessionScript.create(diff, chosen_seed) as SessionScript
		_apply_session(created, true)
		return

	_generating = true
	_hud.hide_overlays()
	_resume_overlay.visible = false
	_gen_overlay.visible = true
	_match_timer.stop()
	_gen_thread = Thread.new()
	var err: Error = _gen_thread.start(_generate_worker.bind(diff, chosen_seed))
	if err != OK:
		_generating = false
		_gen_overlay.visible = false
		var created_fb: SessionScript = SessionScript.create(diff, chosen_seed) as SessionScript
		_apply_session(created_fb, true)


func load_session_for_testing(custom_session: SessionScript) -> void:
	_entry_started = true
	_wait_generation_thread()
	_apply_session(custom_session, custom_session != null and not custom_session.is_game_over())


func get_session() -> SessionScript:
	return _session


func is_resume_overlay_open() -> bool:
	return _resume_overlay != null and _resume_overlay.visible


func select_cell(cell_index: int) -> void:
	if _session == null or _is_input_blocked():
		return
	_selected_cell = cell_index
	_board.set_selected_cell(_selected_cell)
	_board.set_hint_cell(-1)
	_refresh_all_ui()


func press_digit(digit: int) -> bool:
	if _session == null or _is_input_blocked() or _session.is_game_over() or _selected_cell < 0:
		return false
	if _notes_mode:
		var noted: bool = _session.toggle_note(_selected_cell, digit)
		if noted:
			_play_sfx(AudioControllerService.SfxId.UI_CLICK, 1.05)
			_refresh_all_ui()
			_persist_active_match()
		return noted

	var res: Dictionary = _session.set_digit(_selected_cell, digit)
	if not bool(res.get("changed", false)):
		return false
	_board.set_hint_cell(-1)
	_hide_info()
	if bool(res.get("correct", false)):
		_play_sfx(AudioControllerService.SfxId.PIECE_MOVE)
		var completed_cage: int = int(res.get("completed_cage", -1))
		if completed_cage != -1:
			_board.flash_cage(completed_cage)
	else:
		_play_sfx(AudioControllerService.SfxId.UI_CLICK, 0.72)
		_show_info("Dígito incorreto (%d/%d erros)." % [_session.mistakes, _session.max_mistakes])

	_refresh_all_ui()
	if bool(res.get("won", false)):
		_finish_match(CoreTypes.MatchOutcome.WIN)
	elif bool(res.get("lost", false)):
		_finish_match(CoreTypes.MatchOutcome.LOSS)
	else:
		_persist_active_match()
	return true


func press_erase() -> void:
	if _session == null or _is_input_blocked() or _session.is_game_over() or _selected_cell < 0:
		return
	if _session.erase_cell(_selected_cell):
		_play_sfx(AudioControllerService.SfxId.UI_CLICK, 0.92)
		_refresh_all_ui()
		if _session.has_progress():
			_persist_active_match()


func press_undo() -> void:
	if _session == null or _is_input_blocked() or _session.is_game_over():
		return
	if _session.undo():
		_board.set_hint_cell(-1)
		_play_sfx(AudioControllerService.SfxId.UI_CLICK)
		_refresh_all_ui()
		if _session.has_progress():
			_persist_active_match()
		else:
			_clear_saved_match(_current_difficulty())


func press_hint() -> void:
	if _session == null or _is_input_blocked() or _session.is_game_over():
		return
	var hint: Dictionary = _session.use_hint()
	var action: String = str(hint.get("action", "none"))
	_show_info(str(hint.get("message", "")))
	if action == "fill":
		var cell: int = int(hint["cell"])
		_selected_cell = cell
		_board.set_selected_cell(cell)
		_board.set_hint_cell(cell)
		_play_sfx(AudioControllerService.SfxId.UI_CLICK, 1.15)
		_refresh_all_ui()
		if bool(hint.get("won", false)):
			_finish_match(CoreTypes.MatchOutcome.WIN)
		else:
			_persist_active_match()
	else:
		_play_sfx(AudioControllerService.SfxId.UI_CLICK, 0.85)
		_refresh_all_ui()


func start_coach_mode() -> void:
	if _tour_overlay == null:
		return
	if not _coach_active and _session != null and _session.has_progress():
		_saved_before_coach = _session.to_dict()
	_coach_active = true
	if _hud != null and _hud.is_header_collapsed():
		_hud.set_header_collapsed(false)
	start_new_game(-1, true)
	_tour_overlay.start_coach("Iniciando guia ao vivo...", false)
	_refresh_coach_tip()


func _on_coach_exited(_completed: bool) -> void:
	_coach_active = false
	if not _saved_before_coach.is_empty():
		var restored: SessionScript = SessionScript.from_dict(_saved_before_coach)
		_saved_before_coach = {}
		if restored != null:
			_apply_session(restored, not restored.is_game_over())
			return
	_saved_before_coach = {}
	_refresh_all_ui()


func _refresh_coach_tip() -> void:
	if not _coach_active or _tour_overlay == null or not _tour_overlay.is_coach_active():
		return
	if _session == null:
		return
	if _session.is_game_over():
		var end_msg: String = (
			"KenKen concluído! Parabéns!"
			if _session.is_won()
			else "Limite de erros atingido na partida guiada."
		)
		_tour_overlay.update_coach_tip(end_msg, false, true)
		return
	var hint: Dictionary = _session.find_coach_hint()
	if not hint.is_empty():
		_board.set_hint_cell(int(hint["cell"]))
		_tour_overlay.update_coach_tip(str(hint.get("message", "")), true, false)
	else:
		_tour_overlay.update_coach_tip("Preencha as células restantes.", false, false)


func _on_coach_apply_requested() -> void:
	if not _coach_active or _session == null or _session.is_game_over():
		return
	var hint: Dictionary = _session.find_coach_hint()
	if hint.is_empty():
		return
	_selected_cell = int(hint["cell"])
	_board.set_selected_cell(_selected_cell)
	_notes_mode = false
	_consume_bool(press_digit(int(hint["digit"])))


func start_guided_tour() -> bool:
	if _tour_overlay == null:
		return false
	if _hud != null and _hud.is_header_collapsed():
		_hud.set_header_collapsed(false)
	return _tour_overlay.start_tour()


func open_help() -> void:
	_play_sfx(AudioControllerService.SfxId.UI_CLICK)
	_help_modal.open_modal()


func get_info_text() -> String:
	return _tutorial_toast.get_message_text() if _tutorial_toast != null else ""


func get_mistakes_text() -> String:
	return _mistakes_label.text if _mistakes_label != null else ""


func _generate_worker(diff: CoreTypes.Difficulty, chosen_seed: int) -> void:
	var created: SessionScript = SessionScript.create(diff, chosen_seed) as SessionScript
	call_deferred("_on_generation_finished", created)


func _on_generation_finished(created: SessionScript) -> void:
	_wait_generation_thread()
	_generating = false
	if is_node_ready():
		_gen_overlay.visible = false
	_apply_session(created, true)


func _wait_generation_thread() -> void:
	if _gen_thread != null:
		if _gen_thread.is_started():
			_gen_thread.wait_to_finish()
		_gen_thread = null


func _apply_session(session: SessionScript, start_timer: bool) -> void:
	_session = session
	_selected_cell = -1
	_notes_mode = false
	if not is_node_ready():
		return
	_hud.hide_overlays()
	_resume_overlay.visible = false
	_gen_overlay.visible = false
	_board.animations_enabled = _animations_enabled
	_board.set_session(_session)
	_board.set_selected_cell(-1)
	_board.set_hint_cell(-1)
	_hide_info()
	_refresh_all_ui()
	if start_timer and _session != null and not _session.is_game_over():
		if _help_modal != null and _help_modal.is_tutorial_enabled():
			_show_info("Observe as gaiolas de 1 casa primeiro: elas já revelam o número exato.")
		_match_timer.start()
	else:
		_match_timer.stop()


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
		_board.cell_tapped.connect(select_cell),
		_keypad.digit_pressed.connect(_on_digit_pressed),
		_keypad.undo_pressed.connect(press_undo),
		_keypad.erase_pressed.connect(press_erase),
		_keypad.notes_toggled.connect(_on_notes_toggled),
		_keypad.hint_pressed.connect(press_hint),
		_resume_continue_btn.pressed.connect(_on_resume_continue_pressed),
		_resume_new_btn.pressed.connect(_on_resume_new_pressed),
		_match_timer.timeout.connect(_on_match_timer_timeout),
	]
	for err in conns:
		if err != OK:
			push_warning("KenKenGame: falha ao conectar sinal (%d)." % err)


func _setup_hud_extras() -> void:
	var slot: HBoxContainer = _hud.get_extra_slot()
	if slot == null:
		return
	_mistakes_label = Label.new()
	_mistakes_label.name = "MistakesLabel"
	_mistakes_label.text = "0/3"
	_mistakes_label.add_theme_font_size_override("font_size", 30)
	_mistakes_label.add_theme_color_override("font_color", Color(0.62, 0.16, 0.12, 1.0))
	slot.add_child(_mistakes_label)

	var sep: Label = Label.new()
	sep.text = "•"
	sep.add_theme_font_size_override("font_size", 28)
	sep.add_theme_color_override("font_color", Color(0.45, 0.28, 0.14, 0.65))
	slot.add_child(sep)

	_timer_label = Label.new()
	_timer_label.name = "TimerLabel"
	_timer_label.text = "00:00"
	_timer_label.add_theme_font_size_override("font_size", 30)
	_timer_label.add_theme_color_override("font_color", Color(0.24, 0.14, 0.08, 1.0))
	slot.add_child(_timer_label)
	_hud.set_help_button_visible(true)
	_hud.set_header_collapsible(true)
	_help_modal.set_save_manager(_save_manager)
	var sections: PackedStringArray = PackedStringArray(
		[
			(
				"OBJETIVO\nPreencha todas as linhas e colunas com os "
				+ "números de 1 até N sem repetir."
			),
			(
				"GAIOLAS E OPERAÇÕES\nCada bloco destacado mostra o resultado "
				+ "alvo e a operação (+, −, ×, ÷). Números podem repetir dentro "
				+ "da gaiola se estiverem em linhas e colunas diferentes."
			),
			(
				"NOTAS E ERROS\nUse Notas para testar candidatos antes de "
				+ "confirmar. O limite é de 3 erros por partida."
			),
		]
	)
	_help_modal.configure(GAME_ID, "Ajuda · KenKen", sections)
	var legend: Array[Dictionary] = [
		{
			"icon": ICON_UNDO,
			"label": "Desfazer",
			"description": "Reverte a última edição ou nota.",
		},
		{
			"icon": ICON_ERASE,
			"label": "Apagar",
			"description": "Limpa o número ou as notas da casa selecionada.",
		},
		{
			"icon": ICON_NOTES,
			"label": "Notas",
			"description": "Alterna entre preencher número e marcar candidatos.",
		},
		{
			"icon": ICON_HINT,
			"label": "Dica",
			"description": "Revela uma casa correta usando lógica.",
		},
		{
			"icon": ICON_HELP,
			"label": "Ajuda",
			"description": "Abre regras, dicionário de ícones e modo tutorial.",
		},
		{
			"icon": ICON_CHEVRON_UP,
			"label": "Recolher topo",
			"description": "Oculta o cabeçalho para ampliar a grade.",
		},
		{
			"icon": ICON_CHEVRON_DOWN,
			"label": "Expandir topo",
			"description": "Exibe novamente o cabeçalho.",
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
				"board",
				"Grade e Gaiolas",
				(
					"Preencha linhas e colunas de 1 até N sem repetir. "
					+ "Cada gaiola mostra o alvo e a operação (+, −, ×, ÷)."
				),
				_board,
			)
		),
		(
			GuidedTourStep
			. create(
				"keypad",
				"Teclado e Contagem",
				"Toque em um número para preencher ou use os botões de Desfazer, Apagar, Notas e Dica.",
				_keypad,
			)
		),
		(
			GuidedTourStep
			. create(
				"notes",
				"Modo Notas",
				"Ative Notas para testar possibilidades dentro das gaiolas sem gastar erro.",
				_keypad.get_notes_button(),
			)
		),
	]
	_tour_overlay.configure(GAME_ID, tour_steps)
	_tour_overlay.set_coach_available(true)


func _on_header_collapsed_changed(collapsed: bool) -> void:
	_main_margin.add_theme_constant_override("margin_top", 20 if collapsed else 172)
	_toast_anchor.offset_top = 24.0 if collapsed else 180.0
	_toast_anchor.offset_bottom = 148.0 if collapsed else 304.0


func _ensure_started() -> void:
	if not _entry_started:
		_begin_entry_flow()


func _begin_entry_flow() -> void:
	_entry_started = true
	var diff: CoreTypes.Difficulty = _current_difficulty()
	var intent: CoreTypes.LaunchIntent = _current_launch_intent()

	if intent == CoreTypes.LaunchIntent.NEW_GAME:
		start_new_game()
		return

	var saved: SessionScript = null if _skip_saved_prompt_for_test else _load_saved_match(diff)
	if saved != null:
		if intent == CoreTypes.LaunchIntent.RESUME:
			_apply_session(saved, true)
		else:
			_apply_session(saved, false)
			_resume_details_label.text = (
				"%s • %d/%d células\nTempo: %s • Erros: %d/%d"
				% [
					CoreTypes.difficulty_label(diff),
					saved.filled_correct_count(),
					saved.puzzle.cell_count(),
					CoreTypes.format_duration(saved.elapsed_seconds),
					saved.mistakes,
					saved.max_mistakes,
				]
			)
			_resume_overlay.visible = true
		return

	start_new_game()


func _finish_match(outcome: CoreTypes.MatchOutcome) -> void:
	_match_timer.stop()
	if _coach_active:
		_refresh_all_ui()
		return
	_clear_saved_match(_current_difficulty())
	if outcome == CoreTypes.MatchOutcome.WIN:
		_board.flash_victory_wave()
		_play_sfx(AudioControllerService.SfxId.VICTORY)
	else:
		_play_sfx(AudioControllerService.SfxId.UI_CLICK, 0.68)

	var summary: PackedStringArray = PackedStringArray(
		[
			"Grade: %s" % Types.difficulty_summary(_current_difficulty()),
			"Erros: %d/%d" % [_session.mistakes, _session.max_mistakes],
			"Dicas usadas: %d" % _session.hints_used,
		]
	)
	var is_clean_win: bool = (
		outcome == CoreTypes.MatchOutcome.WIN
		and _session.mistakes == 0
		and _session.hints_used == 0
	)
	var score_label: String = "Limite de erros"
	if is_clean_win:
		score_label = "Sem Erros"
	elif outcome == CoreTypes.MatchOutcome.WIN:
		score_label = "Concluído"
	var result: GameResult = (
		GameResult
		. create(
			GAME_ID,
			CoreTypes.GameMode.SOLO,
			outcome,
			_current_difficulty(),
			"Você" if outcome == CoreTypes.MatchOutcome.WIN else "",
			1,
			score_label,
			maxi(1, _session.elapsed_seconds),
			{"mistakes": _session.mistakes, "hints_used": _session.hints_used},
			outcome == CoreTypes.MatchOutcome.WIN,
			summary,
		)
		. with_record_special_win(is_clean_win)
	)
	game_finished.emit(result)
	_hud.show_result_dialog(result)


func _refresh_all_ui() -> void:
	if _hud != null:
		var diff_label: String = CoreTypes.difficulty_label(_current_difficulty())
		_hud.configure_header(
			"KenKen", "%s • %s" % [diff_label, Types.difficulty_summary(_current_difficulty())]
		)
	if _timer_label != null:
		var secs: int = _session.elapsed_seconds if _session != null else 0
		_timer_label.text = CoreTypes.format_duration(secs)
	if _mistakes_label != null:
		var m: int = _session.mistakes if _session != null else 0
		var max_m: int = _session.max_mistakes if _session != null else Types.MAX_MISTAKES
		_mistakes_label.text = "%d/%d" % [m, max_m]
	if _keypad != null:
		_keypad.refresh(_session, _selected_cell, _notes_mode)
	if _board != null:
		_board.queue_redraw()
	if _coach_active:
		_refresh_coach_tip()


func _show_info(msg: String) -> void:
	if _tutorial_toast != null and not msg.strip_edges().is_empty():
		_tutorial_toast.show_message(msg, 4.2)


func _hide_info() -> void:
	if _tutorial_toast != null:
		_tutorial_toast.hide_toast()


func _is_input_blocked() -> bool:
	return (
		_generating
		or (_hud != null and _hud.is_overlay_open())
		or (_resume_overlay != null and _resume_overlay.visible)
		or (_help_modal != null and _help_modal.is_open())
		or (_tour_overlay != null and _tour_overlay.is_active())
	)


func _on_digit_pressed(digit: int) -> void:
	_consume_bool(press_digit(digit))


func _on_notes_toggled(enabled: bool) -> void:
	_notes_mode = enabled
	_play_sfx(AudioControllerService.SfxId.UI_CLICK, 1.08 if enabled else 0.96)
	_refresh_all_ui()


func _on_resume_continue_pressed() -> void:
	_play_sfx(AudioControllerService.SfxId.UI_CLICK)
	_resume_overlay.visible = false
	_refresh_all_ui()
	if _session != null and not _session.is_game_over():
		_match_timer.start()


func _on_resume_new_pressed() -> void:
	_play_sfx(AudioControllerService.SfxId.UI_CLICK)
	start_new_game()


func _on_hud_exit_confirmed() -> void:
	_match_timer.stop()
	_wait_generation_thread()
	if _session != null and not _session.is_game_over():
		_persist_active_match()
	exit_requested.emit()


func _on_hud_replay_requested() -> void:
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
		"%d/%d células • Erros %d/%d"
		% [
			_session.filled_correct_count(),
			_session.puzzle.cell_count(),
			_session.mistakes,
			_session.max_mistakes,
		]
	)
	matches[CoreTypes.difficulty_to_key(_session.difficulty)] = payload
	data["active_matches"] = matches
	var err: Error = manager.set_game_custom_data(GAME_ID, data)
	if err != OK:
		push_warning("KenKenGame: falha ao salvar partida (%d)." % err)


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
			push_warning("KenKenGame: falha ao limpar save (%d)." % err)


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

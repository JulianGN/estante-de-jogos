extends GameModule
## Controlador principal da partida de Resta Um (pack-ready, sem class_name).

const Types = preload("res://games/peg_solitaire/logic/PegSolitaireTypes.gd")
const SessionScript = preload("res://games/peg_solitaire/logic/PegSolitaireSession.gd")
const BoardScript = preload("res://games/peg_solitaire/ui/PegSolitaireBoard.gd")

const GAME_ID: String = Types.GAME_ID
const DEFAULT_INFO_TEXT: String = "Toque em um pino e depois na casa destacada para saltar."
const SELECT_TARGET_TEXT: String = "Escolha uma casa dourada para completar o salto."
const NO_MOVES_TEXT: String = "Este pino não tem saltos disponíveis."
const ICON_UNDO: Texture2D = preload("res://core/assets/icons/icon_undo.svg")
const ICON_RESTART: Texture2D = preload("res://core/assets/icons/icon_restart.svg")
const ICON_HELP: Texture2D = preload("res://core/assets/icons/icon_help.svg")
const ICON_CHEVRON_UP: Texture2D = preload("res://core/assets/icons/icon_chevron_up.svg")
const ICON_CHEVRON_DOWN: Texture2D = preload("res://core/assets/icons/icon_chevron_down.svg")

var _session: SessionScript
var _save_manager: SaveManagerService
var _best_pegs: int = 0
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
@onready var _board: BoardScript = %PegSolitaireBoard
@onready var _pegs_value_label: Label = %PegsValueLabel
@onready var _moves_value_label: Label = %MovesValueLabel
@onready var _best_pegs_value_label: Label = %BestPegsValueLabel
@onready var _undo_button: Button = %UndoButton
@onready var _restart_button: Button = %RestartButton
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
		if key_evt.keycode == KEY_Z:
			press_undo()
			get_viewport().set_input_as_handled()
		elif key_evt.keycode == KEY_R:
			_on_restart_pressed()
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


func start_new_game() -> void:
	_entry_started = true
	_session = SessionScript.create(_current_difficulty())
	_best_pegs = _load_best_pegs(_current_difficulty())
	if is_node_ready():
		_hud.hide_overlays()
		_resume_overlay.visible = false
		_confirm_modal.close_modal()
		_board.animations_enabled = _animations_enabled
		_board.set_session(_session)
		_tutorial_toast.hide_toast()
		_refresh_all_ui()
		if _help_modal.is_tutorial_enabled():
			_show_toast(DEFAULT_INFO_TEXT, 5.0, "ps_start")
		_match_timer.start()


func load_session_for_testing(custom_session: SessionScript) -> void:
	_entry_started = true
	_session = custom_session
	_best_pegs = _load_best_pegs(_current_difficulty())
	if is_node_ready():
		_hud.hide_overlays()
		_resume_overlay.visible = false
		_confirm_modal.close_modal()
		_board.animations_enabled = _animations_enabled
		_board.set_session(_session)
		_tutorial_toast.hide_toast()
		_refresh_all_ui()
		if _session != null and not _session.is_game_over():
			_match_timer.start()
		else:
			_match_timer.stop()


func get_session() -> SessionScript:
	return _session


func handle_cell_tap(cell_index: int) -> void:
	if _session == null or _is_input_blocked() or _session.is_game_over():
		return

	var selected: int = _board.get_selected_cell()
	if selected != -1 and _board.get_valid_targets().has(cell_index):
		_consume_bool(perform_move(selected, cell_index))
		return

	if selected == cell_index:
		_clear_selection()
		_play_sfx(AudioControllerService.SfxId.UI_CLICK)
		return

	if (
		_session.board_def.is_valid_cell(cell_index)
		and _session.board[cell_index] == Types.CellState.PEG
	):
		var moves: Array[Dictionary] = _session.get_moves_from(cell_index)
		if moves.is_empty():
			_clear_selection()
			_show_toast(NO_MOVES_TEXT, 3.0, "ps_no_moves")
			return
		var targets: Array[int] = []
		for move in moves:
			targets.append(int(move.get("to", -1)))
		_board.set_selected_cell(cell_index, targets)
		if _help_modal != null and _help_modal.is_tutorial_enabled():
			_show_toast(SELECT_TARGET_TEXT, 3.8, "ps_target")
		_play_sfx(AudioControllerService.SfxId.UI_CLICK, 1.08)
		return

	if selected != -1:
		_clear_selection()


func perform_move(from_index: int, to_index: int) -> bool:
	if _session == null or _is_input_blocked():
		return false
	var res: Dictionary = _session.try_move(from_index, to_index)
	if not bool(res.get("moved", false)):
		return false

	_clear_selection()
	_board.play_jump_animation(res)
	_play_sfx(AudioControllerService.SfxId.PIECE_HIT)
	_refresh_all_ui()

	if _session.is_game_over():
		_finish_match()
	else:
		_persist_active_match()
	return true


func press_undo() -> void:
	if _session == null or _is_input_blocked():
		return
	var res: Dictionary = _session.undo()
	if not bool(res.get("undone", false)):
		return
	_clear_selection()
	_board.flush_animation()
	_play_sfx(AudioControllerService.SfxId.UI_CLICK)
	_refresh_all_ui()
	if _session.has_progress():
		_persist_active_match()
	else:
		_clear_saved_match(_current_difficulty())


func is_resume_overlay_open() -> bool:
	return _resume_overlay != null and _resume_overlay.visible


func get_pegs_text() -> String:
	return _pegs_value_label.text if _pegs_value_label != null else ""


func get_moves_text() -> String:
	return _moves_value_label.text if _moves_value_label != null else ""


func get_best_pegs_text() -> String:
	return _best_pegs_value_label.text if _best_pegs_value_label != null else ""


func get_info_text() -> String:
	return _tutorial_toast.get_message_text() if _tutorial_toast != null else ""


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
			load_session_for_testing(restored)
			return
	_saved_before_coach = {}
	_refresh_all_ui()


func _refresh_coach_tip() -> void:
	if not _coach_active or _tour_overlay == null or not _tour_overlay.is_coach_active():
		return
	if _session == null:
		return
	if _session.is_game_over():
		var rem: int = _session.get_pegs_remaining()
		var msg: String = (
			"Parabéns! Restou apenas 1 pino!"
			if _session.is_won()
			else "Fim dos saltos possíveis. Restaram %d pinos." % rem
		)
		_tour_overlay.update_coach_tip(msg, false, true)
		return
	var hint: Dictionary = _session.find_coach_hint()
	if not hint.is_empty():
		_board.set_selected_cell(int(hint["from"]), [int(hint["to"])])
		_tour_overlay.update_coach_tip(str(hint.get("message", "")), true, false)
	else:
		_tour_overlay.update_coach_tip("Escolha um salto válido.", false, false)


func _on_coach_apply_requested() -> void:
	if not _coach_active or _session == null or _session.is_game_over():
		return
	var hint: Dictionary = _session.find_coach_hint()
	if not hint.is_empty():
		_consume_bool(perform_move(int(hint["from"]), int(hint["to"])))


func start_guided_tour() -> bool:
	if _tour_overlay == null:
		return false
	if _hud != null and _hud.is_header_collapsed():
		_hud.set_header_collapsed(false)
	return _tour_overlay.start_tour()


func open_help() -> void:
	_play_sfx(AudioControllerService.SfxId.UI_CLICK)
	_help_modal.open_modal()


func open_restart_confirmation() -> void:
	if _is_input_blocked():
		return
	_play_sfx(AudioControllerService.SfxId.UI_CLICK)
	_confirm_modal.open_modal()


func confirm_restart() -> void:
	_play_sfx(AudioControllerService.SfxId.UI_CLICK)
	_clear_saved_match(_current_difficulty())
	start_new_game()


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
		_board.cell_tapped.connect(handle_cell_tap),
		_board.move_requested.connect(_on_board_move_requested),
		_undo_button.pressed.connect(press_undo),
		_restart_button.pressed.connect(open_restart_confirmation),
		_resume_continue_btn.pressed.connect(_on_resume_continue_pressed),
		_resume_new_btn.pressed.connect(_on_resume_new_pressed),
		_match_timer.timeout.connect(_on_match_timer_timeout),
	]
	for err in conns:
		if err != OK:
			push_warning("PegSolitaireGame: falha ao conectar sinal (%d)." % err)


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
			"O progresso atual do Resta Um será perdido.",
			"Reiniciar",
			"Cancelar",
		)
	)
	_help_modal.set_save_manager(_save_manager)
	var sections: PackedStringArray = PackedStringArray(
		[
			"OBJETIVO\nElimine pinos saltando sobre eles até restar apenas 1 pino no tabuleiro.",
			(
				"COMO SALTAR\nToque em um pino e depois na casa vazia dourada "
				+ "logo após outro pino vizinho (horizontal ou vertical)."
			),
			"VITÓRIA PERFEITA\nTermine com 1 único pino exatamente na casa " + "central marcada.",
		]
	)
	_help_modal.configure(GAME_ID, "Ajuda · Resta Um", sections)
	var legend: Array[Dictionary] = [
		{
			"icon": ICON_UNDO,
			"label": "Desfazer",
			"description": "Volta o último salto realizado.",
		},
		{
			"icon": ICON_RESTART,
			"label": "Reiniciar",
			"description": "Abre confirmação para começar outra partida.",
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
				"Pinos, Jogadas e Recorde",
				"O objetivo é terminar com 1 único pino restante.",
				_stats_row,
			)
		),
		(
			GuidedTourStep
			. create(
				"board",
				"Tabuleiro e Salto",
				(
					"Toque em um pino e depois na casa dourada após um vizinho "
					+ "para removê-lo. A casa marcada indica a vitória perfeita."
				),
				_board,
			)
		),
		(
			GuidedTourStep
			. create(
				"actions",
				"Desfazer e Reiniciar",
				"Desfaça saltos anteriores ou reinicie a partida com confirmação.",
				_undo_button.get_parent() as Control,
			)
		),
	]
	_tour_overlay.configure(GAME_ID, tour_steps)
	_tour_overlay.set_coach_available(true)


func _on_header_collapsed_changed(collapsed: bool) -> void:
	_stats_row.visible = not collapsed
	_main_margin.add_theme_constant_override("margin_top", 20 if collapsed else 172)
	_toast_anchor.offset_top = 24.0 if collapsed else 286.0
	_toast_anchor.offset_bottom = 148.0 if collapsed else 410.0


func _ensure_started() -> void:
	if not _entry_started and _session == null:
		_begin_entry_flow()


func _begin_entry_flow() -> void:
	_entry_started = true
	_hud.hide_overlays()
	_board.animations_enabled = _animations_enabled
	_best_pegs = _load_best_pegs(_current_difficulty())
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
			_refresh_all_ui()
			if intent == CoreTypes.LaunchIntent.RESUME:
				_resume_overlay.visible = false
				_tutorial_toast.hide_toast()
				_match_timer.start()
				return
			_resume_details_label.text = (
				"%s • %s\nRestam %d pinos • %d jogadas"
				% [
					Types.board_label(_session.board_shape),
					CoreTypes.format_duration(_session.elapsed_seconds),
					_session.get_pegs_remaining(),
					_session.moves_count,
				]
			)
			_resume_overlay.visible = true
			_match_timer.stop()
			return

	start_new_game()


func _finish_match() -> void:
	_match_timer.stop()
	if _coach_active:
		_refresh_coach_tip()
		return
	_clear_saved_match(_current_difficulty())

	var remaining: int = _session.get_pegs_remaining()
	if _best_pegs <= 0 or remaining < _best_pegs:
		_best_pegs = remaining
		_persist_best_pegs(_current_difficulty(), _best_pegs)
		_refresh_all_ui()

	var won: bool = _session.is_won()
	var perfect: bool = _session.is_perfect_win()
	var outcome: CoreTypes.MatchOutcome = (
		CoreTypes.MatchOutcome.WIN if won else CoreTypes.MatchOutcome.LOSS
	)
	var score_label: String = ""
	if won:
		score_label = "Vitória Perfeita" if perfect else "Resta Um"
		_play_sfx(AudioControllerService.SfxId.VICTORY)
		_show_toast(
			"Vitória perfeita no alvo!" if perfect else "Parabéns! Restou apenas 1 pino.",
			4.0,
			"ps_win",
		)
	else:
		_play_sfx(AudioControllerService.SfxId.DEFEAT)
		_show_toast("Sem saltos possíveis. Restaram %d pinos." % remaining, 4.0, "ps_loss")

	if not _session.result_reported:
		_session.result_reported = true
		var summary: PackedStringArray = PackedStringArray(
			[
				"Tabuleiro: %s" % Types.board_label(_session.board_shape),
				"Pinos restantes: %d • Jogadas: %d" % [remaining, _session.moves_count],
			]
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
					"board_shape": Types.shape_to_key(_session.board_shape),
					"pegs_remaining": remaining,
					"moves": _session.moves_count,
					"undos_used": _session.undos_used,
					"perfect_win": perfect,
				},
				won,
				summary,
			)
		)
		game_finished.emit(result)
		_hud.show_result_dialog(result)


func _refresh_all_ui() -> void:
	var shape_val: int = (
		_session.board_shape if _session != null else Types.board_shape_for(_current_difficulty())
	)
	if _hud != null:
		var diff_label: String = CoreTypes.difficulty_label(_current_difficulty())
		_hud.configure_header("Resta Um", "%s • %s" % [diff_label, Types.board_label(shape_val)])

	if _timer_label != null:
		var secs: int = _session.elapsed_seconds if _session != null else 0
		_timer_label.text = CoreTypes.format_duration(secs)

	if _pegs_value_label != null:
		var pegs: int = _session.get_pegs_remaining() if _session != null else 0
		_pegs_value_label.text = str(pegs)

	if _moves_value_label != null:
		var moves: int = _session.moves_count if _session != null else 0
		_moves_value_label.text = str(moves)

	if _best_pegs_value_label != null:
		if _best_pegs <= 0:
			_best_pegs_value_label.text = "-"
		elif _best_pegs == 1:
			_best_pegs_value_label.text = "1 pino"
		else:
			_best_pegs_value_label.text = "%d pinos" % _best_pegs

	if _undo_button != null:
		_undo_button.disabled = _session == null or not _session.can_undo()
	if _coach_active:
		_refresh_coach_tip()


func _clear_selection() -> void:
	if _board != null:
		_board.set_selected_cell(-1, [])


func _show_toast(text: String, duration: float = 3.5, dedupe_key: String = "") -> void:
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


func _on_board_move_requested(from_index: int, to_index: int) -> void:
	_consume_bool(perform_move(from_index, to_index))


func _on_restart_pressed() -> void:
	open_restart_confirmation()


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
		"%s • Restam %d pinos"
		% [Types.board_label(_session.board_shape), _session.get_pegs_remaining()]
	)
	matches[CoreTypes.difficulty_to_key(_session.difficulty)] = payload
	data["active_matches"] = matches
	var err: Error = manager.set_game_custom_data(GAME_ID, data)
	if err != OK:
		push_warning("PegSolitaireGame: falha ao salvar partida (%d)." % err)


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
			push_warning("PegSolitaireGame: falha ao limpar save (%d)." % err)


func _load_best_pegs(difficulty: CoreTypes.Difficulty) -> int:
	var manager: SaveManagerService = _resolve_save_manager()
	if manager == null:
		return 0
	var data: Dictionary = manager.get_game_custom_data(GAME_ID)
	var scores: Variant = data.get("best_pegs", {})
	if not scores is Dictionary:
		return 0
	return maxi(0, int((scores as Dictionary).get(CoreTypes.difficulty_to_key(difficulty), 0)))


func _persist_best_pegs(difficulty: CoreTypes.Difficulty, value: int) -> void:
	if _coach_active:
		return
	var manager: SaveManagerService = _resolve_save_manager()
	if manager == null:
		return
	var data: Dictionary = manager.get_game_custom_data(GAME_ID)
	var scores: Variant = data.get("best_pegs", {})
	var dict: Dictionary = (scores as Dictionary).duplicate(true) if scores is Dictionary else {}
	dict[CoreTypes.difficulty_to_key(difficulty)] = value
	data["best_pegs"] = dict
	var err: Error = manager.set_game_custom_data(GAME_ID, data)
	if err != OK:
		push_warning("PegSolitaireGame: falha ao salvar recorde (%d)." % err)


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

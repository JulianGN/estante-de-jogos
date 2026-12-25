extends GameModule
## Controlador principal da partida de Paciência Klondike (pack-ready, sem class_name).

const Types = preload("res://games/solitaire/logic/SolitaireTypes.gd")
const SessionScript = preload("res://games/solitaire/logic/SolitaireSession.gd")
const BoardScript = preload("res://games/solitaire/ui/SolitaireBoard.gd")

const GAME_ID: String = Types.GAME_ID
const DEFAULT_INFO_TEXT: String = "Toque ou arraste as cartas para ordenar os naipes."
const ICON_UNDO: Texture2D = preload("res://core/assets/icons/icon_undo.svg")
const ICON_HINT: Texture2D = preload("res://core/assets/icons/icon_hint.svg")
const ICON_AUTO: Texture2D = preload("res://core/assets/icons/icon_auto.svg")
const ICON_RESTART: Texture2D = preload("res://core/assets/icons/icon_restart.svg")
const ICON_HELP: Texture2D = preload("res://core/assets/icons/icon_help.svg")
const ICON_CHEVRON_UP: Texture2D = preload("res://core/assets/icons/icon_chevron_up.svg")
const ICON_CHEVRON_DOWN: Texture2D = preload("res://core/assets/icons/icon_chevron_down.svg")

var _session: SessionScript
var _save_manager: SaveManagerService
var _animations_enabled: bool = true
var _skip_saved_prompt_for_test: bool = false
var _entry_started: bool = false
var _auto_completing: bool = false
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
@onready var _board: BoardScript = %SolitaireBoard
@onready var _score_value_label: Label = %ScoreValueLabel
@onready var _moves_value_label: Label = %MovesValueLabel
@onready var _foundations_value_label: Label = %FoundationsValueLabel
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


func start_new_game(custom_seed: int = -1) -> void:
	_entry_started = true
	_stop_auto_complete()
	var chosen_seed: int = custom_seed if custom_seed >= 0 else _next_random_seed()
	_session = SessionScript.create(_current_difficulty(), chosen_seed)
	if is_node_ready():
		_hud.hide_overlays()
		_resume_overlay.visible = false
		_confirm_modal.close_modal()
		_board.animations_enabled = _animations_enabled
		_board.set_session(_session)
		_tutorial_toast.hide_toast()
		_refresh_all_ui()
		if _help_modal.is_tutorial_enabled():
			_show_toast(
				"Empilhe em ordem decrescente alternando cor. Toque no monte para comprar.",
				5.0,
				"sol_start",
			)
		_match_timer.start()


func load_session_for_testing(custom_session: SessionScript) -> void:
	_entry_started = true
	_stop_auto_complete()
	_session = custom_session
	if is_node_ready():
		_hud.hide_overlays()
		_resume_overlay.visible = false
		_confirm_modal.close_modal()
		_board.animations_enabled = _animations_enabled
		_board.set_session(_session)
		_tutorial_toast.hide_toast()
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
		if (
			_help_modal != null
			and _help_modal.is_tutorial_enabled()
			and _session.can_auto_complete()
		):
			_show_toast("Tudo liberado! Toque em Auto para concluir.", 4.5, "sol_auto_ready")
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
	_show_toast(str(hint.get("message", DEFAULT_INFO_TEXT)), 4.5)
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
	return _tutorial_toast.get_message_text() if _tutorial_toast != null else ""


func open_restart_confirmation() -> void:
	if _is_input_blocked():
		return
	_play_sfx(AudioControllerService.SfxId.UI_CLICK)
	var will_forfeit: bool = (
		_session != null and not _session.is_won() and not _coach_active and _session.has_progress()
	)
	if will_forfeit:
		(
			_confirm_modal
			. configure(
				"Reiniciar partida?",
				"A partida atual será encerrada como desistência no ranking.",
				"Reiniciar",
				"Cancelar",
			)
		)
	else:
		(
			_confirm_modal
			. configure(
				"Novo baralho?",
				"Deseja distribuir uma nova partida?",
				"Novo jogo",
				"Cancelar",
			)
		)
	_confirm_modal.open_modal()


func confirm_restart() -> void:
	_play_sfx(AudioControllerService.SfxId.UI_CLICK)
	_emit_forfeit_if_needed(_session, _current_difficulty())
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
	_stop_auto_complete()
	if not _saved_before_coach.is_empty():
		var restored: SessionScript = SessionScript.from_dict(_saved_before_coach)
		_saved_before_coach = {}
		if restored != null:
			_session = restored
			_board.set_session(_session)
			_refresh_all_ui()
			if not _session.is_won():
				_match_timer.start()
			return
	_saved_before_coach = {}
	_refresh_all_ui()


func _refresh_coach_tip() -> void:
	if not _coach_active or _tour_overlay == null or not _tour_overlay.is_coach_active():
		return
	if _session == null:
		return
	if _session.is_won():
		_tour_overlay.update_coach_tip(
			"Paciência concluída! Todos os naipes completos.", false, true
		)
		return
	if _session.can_auto_complete():
		_tour_overlay.update_coach_tip("Tudo liberado! Toque em Auto para finalizar.", true, false)
		return
	var hint: Dictionary = _session.find_hint(false)
	var act: String = str(hint.get("action", "none"))
	if act == "move" or act == "draw":
		_board.set_hint(hint)
	(
		_tour_overlay
		. update_coach_tip(
			str(hint.get("message", "Toque no monte ou mova uma carta.")),
			act == "move" or act == "draw",
			false,
		)
	)


func _on_coach_apply_requested() -> void:
	if not _coach_active or _session == null or _session.is_won() or _auto_completing:
		return
	if _session.can_auto_complete():
		press_auto_complete()
		return
	var hint: Dictionary = _session.find_hint(false)
	var act: String = str(hint.get("action", ""))
	if act == "draw":
		_consume_bool(trigger_stock_draw())
	elif act == "move":
		_consume_bool(
			perform_move(
				int(hint["source_zone"]),
				int(hint["source_index"]),
				int(hint["card_pos"]),
				int(hint["target_zone"]),
				int(hint["target_index"]),
			)
		)


func start_guided_tour() -> bool:
	if _tour_overlay == null:
		return false
	if _hud != null and _hud.is_header_collapsed():
		_hud.set_header_collapsed(false)
	return _tour_overlay.start_tour()


func open_help() -> void:
	_play_sfx(AudioControllerService.SfxId.UI_CLICK)
	_help_modal.open_modal()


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
		_board.stock_tapped.connect(trigger_stock_draw),
		_board.move_requested.connect(_on_board_move_requested),
		_board.quick_move_requested.connect(_on_board_quick_move_requested),
		_undo_button.pressed.connect(press_undo),
		_hint_button.pressed.connect(press_hint),
		_auto_button.pressed.connect(press_auto_complete),
		_restart_button.pressed.connect(open_restart_confirmation),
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
	_hud.set_help_button_visible(true)
	_hud.set_header_collapsible(true)
	(
		_confirm_modal
		. configure(
			"Reiniciar partida?",
			"O progresso atual da Paciência será perdido.",
			"Reiniciar",
			"Cancelar",
		)
	)
	_help_modal.set_save_manager(_save_manager)
	var sections: PackedStringArray = PackedStringArray(
		[
			"OBJETIVO\nLeve todas as 52 cartas às 4 fundações (A até K), uma por naipe.",
			(
				"MONTAGEM NAS COLUNAS\nEmpilhe cartas em ordem decrescente "
				+ "alternando cor (vermelho e preto). Apenas Reis (K) ocupam colunas vazias."
			),
			(
				"COMPRA E TOQUE RÁPIDO\nToque no monte para virar cartas. "
				+ "Um toque rápido move a carta automaticamente quando há um destino válido."
			),
		]
	)
	_help_modal.configure(GAME_ID, "Ajuda · Paciência", sections)
	var legend: Array[Dictionary] = [
		{
			"icon": ICON_UNDO,
			"label": "Desfazer",
			"description": "Reverte o último movimento ou compra.",
		},
		{
			"icon": ICON_HINT,
			"label": "Dica",
			"description": "Destaca uma jogada ou indica compra do monte.",
		},
		{
			"icon": ICON_AUTO,
			"label": "Auto",
			"description": "Finaliza automaticamente quando tudo estiver destravado.",
		},
		{
			"icon": ICON_RESTART,
			"label": "Novo",
			"description": "Abre confirmação para iniciar outra partida.",
		},
		{
			"icon": ICON_HELP,
			"label": "Ajuda",
			"description": "Abre regras, dicionário de ícones e modo tutorial.",
		},
		{
			"icon": ICON_CHEVRON_UP,
			"label": "Recolher topo",
			"description": "Oculta o cabeçalho e o placar para ampliar a mesa.",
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
				"Pontos, Jogadas e Fundações",
				"Acompanhe sua pontuação e quantas cartas já chegaram às fundações.",
				_stats_row,
			)
		),
		(
			GuidedTourStep
			. create(
				"board",
				"Monte, Colunas e Fundações",
				(
					"Toque no monte para comprar cartas. Monte sequências alternando "
					+ "cores e leve cada naipe de A a K às fundações."
				),
				_board,
			)
		),
		(
			GuidedTourStep
			. create(
				"actions",
				"Controles Rápidos",
				"Use Desfazer, Dica, Auto (quando liberado) ou Novo para reiniciar com segurança.",
				_undo_button.get_parent() as Control,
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
	if not _entry_started:
		_begin_entry_flow()


func _begin_entry_flow() -> void:
	_entry_started = true
	var diff: CoreTypes.Difficulty = _current_difficulty()
	var intent: CoreTypes.LaunchIntent = _current_launch_intent()

	if intent == CoreTypes.LaunchIntent.NEW_GAME:
		var pending: SessionScript = (
			null if _skip_saved_prompt_for_test else _load_saved_match(diff)
		)
		_emit_forfeit_if_needed(pending, diff)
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
				_tutorial_toast.hide_toast()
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
	if _coach_active:
		_refresh_all_ui()
		return
	_clear_saved_match(_current_difficulty())
	_play_sfx(AudioControllerService.SfxId.VICTORY)
	_show_toast("Parabéns! Todos os naipes completos!", 3.5, "sol_win")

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
			maxi(1, _session.elapsed_seconds),
			{"score": _session.score, "moves": _session.moves_count},
			true,
			summary,
		)
		. with_record_special_win(false)
	)
	game_finished.emit(result)
	_hud.show_result_dialog(result)


func _emit_forfeit_if_needed(target_session: SessionScript, diff: CoreTypes.Difficulty) -> void:
	if (
		target_session == null
		or _coach_active
		or target_session.is_won()
		or not target_session.has_progress()
	):
		return
	var forfeit_result: GameResult = (
		GameResult
		. create(
			GAME_ID,
			CoreTypes.GameMode.SOLO,
			CoreTypes.MatchOutcome.FORFEIT,
			diff,
			"",
			1,
			"",
			maxi(0, target_session.elapsed_seconds),
			{"score": target_session.score, "moves": target_session.moves_count},
			false,
		)
		. with_record_special_win(false)
	)
	game_finished.emit(forfeit_result)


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
	if _coach_active:
		_refresh_coach_tip()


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
	open_restart_confirmation()


func _on_resume_continue_pressed() -> void:
	_play_sfx(AudioControllerService.SfxId.UI_CLICK)
	_resume_overlay.visible = false
	_tutorial_toast.hide_toast()
	_refresh_all_ui()
	_match_timer.start()


func _on_resume_new_pressed() -> void:
	_play_sfx(AudioControllerService.SfxId.UI_CLICK)
	_emit_forfeit_if_needed(_session, _current_difficulty())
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
	if _coach_active:
		return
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

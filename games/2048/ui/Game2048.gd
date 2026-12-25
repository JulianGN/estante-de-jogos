extends GameModule
## Controlador principal da partida de 2048 (pack-ready, sem class_name).

const Types = preload("res://games/2048/logic/Game2048Types.gd")
const SessionScript = preload("res://games/2048/logic/Game2048Session.gd")
const BoardScript = preload("res://games/2048/ui/Board2048.gd")

const GAME_ID: String = Types.GAME_ID
const DEFAULT_INFO_TEXT: String = "Deslize para unir blocos iguais até formar 2048."
const ENDLESS_INFO_TEXT: String = "Modo Infinito ativo: busque novos recordes!"
const ICON_UNDO: Texture2D = preload("res://core/assets/icons/icon_undo.svg")
const ICON_RESTART: Texture2D = preload("res://core/assets/icons/icon_restart.svg")
const ICON_HELP: Texture2D = preload("res://core/assets/icons/icon_help.svg")
const ICON_CHEVRON_UP: Texture2D = preload("res://core/assets/icons/icon_chevron_up.svg")
const ICON_CHEVRON_DOWN: Texture2D = preload("res://core/assets/icons/icon_chevron_down.svg")

var _session: SessionScript
var _save_manager: SaveManagerService
var _best_score: int = 0
var _animations_enabled: bool = true
var _skip_saved_prompt_for_test: bool = false
var _entry_started: bool = false
var _coach_active: bool = false
var _saved_before_coach: Dictionary = {}
var _timer_label: Label

@onready var _hud: BaseGameHUD = %BaseGameHUD
@onready var _main_margin: MarginContainer = %MainMargin
@onready var _score_row: HBoxContainer = %ScoreRow
@onready var _toast_anchor: MarginContainer = %ToastAnchor
@onready var _tutorial_toast: TutorialToast = %TutorialToast
@onready var _help_modal: HelpModal = %HelpModal
@onready var _confirm_modal: ConfirmModal = %ConfirmModal
@onready var _tour_overlay: GuidedTourOverlay = %GuidedTourOverlay
@onready var _board: BoardScript = %Board2048
@onready var _score_value_label: Label = %ScoreValueLabel
@onready var _best_value_label: Label = %BestValueLabel
@onready var _max_tile_value_label: Label = %MaxTileValueLabel
@onready var _undo_button: Button = %UndoButton
@onready var _new_game_action_btn: Button = %NewGameActionButton
@onready var _resume_overlay: ColorRect = %ResumeOverlay
@onready var _resume_details_label: Label = %ResumeDetailsLabel
@onready var _resume_continue_btn: Button = %ResumeContinueButton
@onready var _resume_new_btn: Button = %ResumeNewButton
@onready var _victory_overlay: ColorRect = %VictoryOverlay
@onready var _victory_details_label: Label = %VictoryDetailsLabel
@onready var _victory_continue_btn: Button = %VictoryContinueButton
@onready var _victory_new_btn: Button = %VictoryNewButton
@onready var _victory_exit_btn: Button = %VictoryExitButton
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
		match key_evt.keycode:
			KEY_LEFT, KEY_A:
				_consume_move(perform_move(Types.Direction.LEFT))
				get_viewport().set_input_as_handled()
			KEY_RIGHT, KEY_D:
				_consume_move(perform_move(Types.Direction.RIGHT))
				get_viewport().set_input_as_handled()
			KEY_UP, KEY_W:
				_consume_move(perform_move(Types.Direction.UP))
				get_viewport().set_input_as_handled()
			KEY_DOWN, KEY_S:
				_consume_move(perform_move(Types.Direction.DOWN))
				get_viewport().set_input_as_handled()
			KEY_Z:
				press_undo()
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
	if (
		(_resume_overlay != null and _resume_overlay.visible)
		or (_victory_overlay != null and _victory_overlay.visible)
	):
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
	_best_score = _load_best_score(_current_difficulty())
	if is_node_ready():
		_hud.hide_overlays()
		_resume_overlay.visible = false
		_victory_overlay.visible = false
		_confirm_modal.close_modal()
		_board.animations_enabled = _animations_enabled
		_board.set_session(_session)
		_tutorial_toast.hide_toast()
		_refresh_all_ui()
		if _help_modal.is_tutorial_enabled():
			_show_toast(DEFAULT_INFO_TEXT, 5.0, "g2048_start")
		_match_timer.start()


func load_session_for_testing(custom_session: SessionScript) -> void:
	_entry_started = true
	_session = custom_session
	_best_score = maxi(_load_best_score(_current_difficulty()), _session.score)
	if is_node_ready():
		_hud.hide_overlays()
		_resume_overlay.visible = false
		_victory_overlay.visible = false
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


func perform_move(direction: int) -> bool:
	if _session == null or _is_input_blocked():
		return false

	var res: Dictionary = _session.move(direction)
	if not bool(res.get("moved", false)):
		return false

	if _session.score > _best_score:
		_best_score = _session.score
		_persist_best_score(_current_difficulty(), _best_score)

	_board.play_move_animation(res)
	var gained: int = int(res.get("score_gained", 0))
	var merges: Array = res.get("merges", []) as Array
	if not merges.is_empty():
		var pitch: float = clampf(1.0 + float(merges.size() - 1) * 0.06, 1.0, 1.3)
		_play_sfx(AudioControllerService.SfxId.PIECE_HIT, pitch)
		_show_toast("+%s pontos!" % Types.format_score(gained), 2.2)
	else:
		_play_sfx(AudioControllerService.SfxId.PIECE_MOVE)

	_refresh_all_ui()
	_persist_active_match()

	if bool(res.get("just_won", false)):
		_handle_target_reached()
	elif bool(res.get("game_over", false)):
		_handle_board_locked()

	return true


func press_undo() -> void:
	if _session == null or _is_input_blocked():
		return
	if not _session.undo():
		return
	_play_sfx(AudioControllerService.SfxId.UI_CLICK)
	_board.flush_animation()
	_refresh_all_ui()
	if _session.has_progress():
		_persist_active_match()
	else:
		_clear_saved_match(_current_difficulty())


func continue_endless_mode() -> void:
	if _session == null:
		return
	_play_sfx(AudioControllerService.SfxId.UI_CLICK)
	_session.enable_endless_mode()
	_victory_overlay.visible = false
	_show_toast(ENDLESS_INFO_TEXT, 4.0, "g2048_endless")
	_refresh_all_ui()
	if not _session.is_game_over():
		_persist_active_match()
		_match_timer.start()
	else:
		_handle_board_locked()


func get_score_text() -> String:
	return _score_value_label.text if _score_value_label != null else ""


func get_best_score_text() -> String:
	return _best_value_label.text if _best_value_label != null else ""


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
	if _session.is_game_over() or _session.is_awaiting_endless_choice():
		var msg: String = (
			"Você alcançou 2048 na partida guiada!"
			if _session.get_max_tile() >= _session.target_tile
			else "Tabuleiro bloqueado. Fim da partida guiada."
		)
		_tour_overlay.update_coach_tip(msg, false, true)
		return
	var hint: Dictionary = _session.find_coach_hint()
	(
		_tour_overlay
		. update_coach_tip(
			str(hint.get("message", "Deslize em uma direção válida.")),
			not hint.is_empty(),
			false,
		)
	)


func _on_coach_apply_requested() -> void:
	if not _coach_active or _session == null or _session.is_game_over():
		return
	var hint: Dictionary = _session.find_coach_hint()
	if not hint.is_empty():
		_consume_move(perform_move(int(hint["direction"])))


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


func is_victory_overlay_open() -> bool:
	return _victory_overlay != null and _victory_overlay.visible


func is_resume_overlay_open() -> bool:
	return _resume_overlay != null and _resume_overlay.visible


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
		_board.swipe_detected.connect(_on_board_swipe_detected),
		_undo_button.pressed.connect(press_undo),
		_new_game_action_btn.pressed.connect(open_restart_confirmation),
		_resume_continue_btn.pressed.connect(_on_resume_continue_pressed),
		_resume_new_btn.pressed.connect(_on_resume_new_pressed),
		_victory_continue_btn.pressed.connect(continue_endless_mode),
		_victory_new_btn.pressed.connect(_on_victory_new_pressed),
		_victory_exit_btn.pressed.connect(_on_victory_exit_pressed),
		_match_timer.timeout.connect(_on_match_timer_timeout),
	]
	for err in conns:
		if err != OK:
			push_warning("Game2048: falha ao conectar sinal (%d)." % err)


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
			"Novo Jogo?",
			"O progresso atual do 2048 será perdido.",
			"Reiniciar",
			"Cancelar",
		)
	)
	_help_modal.set_save_manager(_save_manager)
	var sections: PackedStringArray = PackedStringArray(
		[
			"OBJETIVO\nUna blocos de mesmo valor até alcançar o bloco 2048.",
			(
				"COMO JOGAR\nDeslize em qualquer direção (cima, baixo, esquerda "
				+ "ou direita). Blocos iguais se somam em um único bloco."
			),
			(
				"ESTRATÉGIA\nTente manter seu maior bloco em um dos cantos e "
				+ "evite movimentos que preencham todo o tabuleiro."
			),
		]
	)
	_help_modal.configure(GAME_ID, "Ajuda · 2048", sections)
	var legend: Array[Dictionary] = [
		{
			"icon": ICON_UNDO,
			"label": "Desfazer",
			"description": "Reverte o último movimento (quando disponível na dificuldade).",
		},
		{
			"icon": ICON_RESTART,
			"label": "Novo Jogo",
			"description": "Abre confirmação para iniciar uma nova partida.",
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
				"scores",
				"Pontos, Recorde e Maior Bloco",
				"Acompanhe sua pontuação atual e o maior bloco já formado.",
				_score_row,
			)
		),
		(
			GuidedTourStep
			. create(
				"board",
				"Grade Deslizável",
				"Deslize para cima, baixo, esquerda ou direita para somar blocos iguais até 2048.",
				_board,
			)
		),
		(
			GuidedTourStep
			. create(
				"actions",
				"Desfazer e Novo Jogo",
				"Reverta um movimento (se disponível na dificuldade) ou reinicie com confirmação.",
				_undo_button.get_parent() as Control,
			)
		),
	]
	_tour_overlay.configure(GAME_ID, tour_steps)
	_tour_overlay.set_coach_available(true)


func _on_header_collapsed_changed(collapsed: bool) -> void:
	_score_row.visible = not collapsed
	_main_margin.add_theme_constant_override("margin_top", 20 if collapsed else 172)
	_toast_anchor.offset_top = 24.0 if collapsed else 286.0
	_toast_anchor.offset_bottom = 148.0 if collapsed else 410.0


func _ensure_started() -> void:
	if not _entry_started and _session == null:
		_begin_entry_flow()


func _begin_entry_flow() -> void:
	_entry_started = true
	_hud.hide_overlays()
	_victory_overlay.visible = false
	_board.animations_enabled = _animations_enabled
	_best_score = _load_best_score(_current_difficulty())
	var intent: CoreTypes.LaunchIntent = _current_launch_intent()
	if intent == CoreTypes.LaunchIntent.NEW_GAME:
		_clear_saved_match(_current_difficulty())
		start_new_game()
		return

	if not _skip_saved_prompt_for_test or intent == CoreTypes.LaunchIntent.RESUME:
		var saved: SessionScript = _load_saved_match(_current_difficulty())
		if saved != null:
			_session = saved
			_best_score = maxi(_best_score, _session.score)
			_board.set_session(_session)
			_refresh_all_ui()
			if intent == CoreTypes.LaunchIntent.RESUME:
				_resume_overlay.visible = false
				_tutorial_toast.hide_toast()
				if _session.is_awaiting_endless_choice():
					_show_victory_choice_overlay()
				else:
					_match_timer.start()
				return
			_resume_details_label.text = (
				"%s (%dx%d) • %s\nPontos: %s • Maior: %d"
				% [
					CoreTypes.difficulty_label(_current_difficulty()),
					_session.board_size,
					_session.board_size,
					CoreTypes.format_duration(_session.elapsed_seconds),
					Types.format_score(_session.score),
					_session.get_max_tile(),
				]
			)
			_resume_overlay.visible = true
			_match_timer.stop()
			return

	start_new_game()


func _handle_target_reached() -> void:
	_match_timer.stop()
	if _coach_active:
		_refresh_coach_tip()
		return
	_play_sfx(AudioControllerService.SfxId.VICTORY)
	var record_line: String = ""
	if not _session.win_reported:
		_session.win_reported = true
		var result: GameResult = _build_game_result(CoreTypes.MatchOutcome.WIN, "Bloco 2048", true)
		game_finished.emit(result)
		record_line = RankingFormatter.format_new_record_line(result)
	_persist_active_match()

	var details_text: String = (
		"Pontos: %s • Tempo: %s"
		% [Types.format_score(_session.score), CoreTypes.format_duration(_session.elapsed_seconds)]
	)
	if not record_line.is_empty():
		details_text += "\n%s" % record_line
	_victory_details_label.text = "%s\nContinuar jogando?" % details_text
	_victory_overlay.visible = true


func _handle_board_locked() -> void:
	_match_timer.stop()
	if _coach_active:
		_refresh_coach_tip()
		return
	_clear_saved_match(_current_difficulty())
	if _session.win_reported:
		_play_sfx(AudioControllerService.SfxId.UI_CLICK)
		var endless_summary: GameResult = _build_game_result(
			CoreTypes.MatchOutcome.WIN,
			"Bloco %d" % _session.get_max_tile(),
			true,
		)
		_hud.show_result_dialog(endless_summary)
		return

	_play_sfx(AudioControllerService.SfxId.DEFEAT)
	_session.loss_reported = true
	var result: GameResult = _build_game_result(CoreTypes.MatchOutcome.LOSS, "", false)
	game_finished.emit(result)
	_hud.show_result_dialog(result)


func _build_game_result(
	outcome: CoreTypes.MatchOutcome, score_label: String, timed: bool
) -> GameResult:
	var summary: PackedStringArray = PackedStringArray(
		[
			(
				"Pontuação: %s • Recorde: %s"
				% [Types.format_score(_session.score), Types.format_score(_best_score)]
			),
			"Maior bloco: %d • Movimentos: %d" % [_session.get_max_tile(), _session.moves_count],
		]
	)
	return (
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
				"score": _session.score,
				"best_score": _best_score,
				"max_tile": _session.get_max_tile(),
				"moves": _session.moves_count,
				"seed": _session.seed_value,
			},
			timed,
			summary,
		)
	)


func _refresh_all_ui() -> void:
	var size_val: int = _session.board_size if _session != null else 4
	if _hud != null:
		var diff_label: String = CoreTypes.difficulty_label(_current_difficulty())
		var endless_suffix: String = (
			" • Infinito" if (_session != null and _session.endless_mode) else ""
		)
		_hud.configure_header(
			"2048", "%s (%dx%d)%s" % [diff_label, size_val, size_val, endless_suffix]
		)

	if _timer_label != null:
		var secs: int = _session.elapsed_seconds if _session != null else 0
		_timer_label.text = CoreTypes.format_duration(secs)

	if _score_value_label != null:
		var cur_score: int = _session.score if _session != null else 0
		_score_value_label.text = Types.format_score(cur_score)

	if _best_value_label != null:
		_best_value_label.text = Types.format_score(_best_score)

	if _max_tile_value_label != null:
		var max_t: int = _session.get_max_tile() if _session != null else 2
		_max_tile_value_label.text = str(max_t)

	if _undo_button != null:
		var can_u: bool = _session != null and _session.can_undo()
		_undo_button.disabled = not can_u
		if _session == null or _session.max_undos == 0:
			_undo_button.text = "Sem Desfazer"
		elif _session.max_undos < 0:
			_undo_button.text = "Desfazer"
		else:
			_undo_button.text = "Desfazer (%d)" % _session.get_remaining_undos()
	if _coach_active:
		_refresh_coach_tip()


func _show_toast(text: String, duration: float = 3.5, dedupe_key: String = "") -> void:
	if _tutorial_toast != null:
		_tutorial_toast.show_message(text, duration, dedupe_key)


func _is_input_blocked() -> bool:
	return (
		(_hud != null and _hud.is_overlay_open())
		or _resume_overlay.visible
		or _victory_overlay.visible
		or (_help_modal != null and _help_modal.is_open())
		or (_confirm_modal != null and _confirm_modal.is_open())
		or (_tour_overlay != null and _tour_overlay.is_active())
	)


func _on_board_swipe_detected(direction: int) -> void:
	_consume_move(perform_move(direction))


func _on_new_game_pressed() -> void:
	open_restart_confirmation()


func _on_resume_continue_pressed() -> void:
	_play_sfx(AudioControllerService.SfxId.UI_CLICK)
	_resume_overlay.visible = false
	_tutorial_toast.hide_toast()
	_refresh_all_ui()
	if _session != null and _session.is_awaiting_endless_choice():
		_show_victory_choice_overlay()
		return
	_match_timer.start()


func _show_victory_choice_overlay() -> void:
	_victory_details_label.text = (
		"Pontos: %s • Tempo: %s\nContinuar jogando?"
		% [
			Types.format_score(_session.score),
			CoreTypes.format_duration(_session.elapsed_seconds),
		]
	)
	_victory_overlay.visible = true


func _on_resume_new_pressed() -> void:
	_play_sfx(AudioControllerService.SfxId.UI_CLICK)
	_clear_saved_match(_current_difficulty())
	start_new_game()


func _on_victory_new_pressed() -> void:
	_play_sfx(AudioControllerService.SfxId.UI_CLICK)
	_clear_saved_match(_current_difficulty())
	start_new_game()


func _on_victory_exit_pressed() -> void:
	_play_sfx(AudioControllerService.SfxId.UI_CLICK)
	_match_timer.stop()
	if _session != null and not _session.is_game_over():
		_persist_active_match()
	exit_requested.emit()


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
		"Pontos: %s • Maior: %d" % [Types.format_score(_session.score), _session.get_max_tile()]
	)
	matches[CoreTypes.difficulty_to_key(_session.difficulty)] = payload
	data["active_matches"] = matches
	var err: Error = manager.set_game_custom_data(GAME_ID, data)
	if err != OK:
		push_warning("Game2048: falha ao salvar partida (%d)." % err)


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
			push_warning("Game2048: falha ao limpar save (%d)." % err)


func _load_best_score(difficulty: CoreTypes.Difficulty) -> int:
	var manager: SaveManagerService = _resolve_save_manager()
	if manager == null:
		return 0
	var data: Dictionary = manager.get_game_custom_data(GAME_ID)
	var scores: Variant = data.get("best_scores", {})
	if not scores is Dictionary:
		return 0
	return maxi(0, int((scores as Dictionary).get(CoreTypes.difficulty_to_key(difficulty), 0)))


func _persist_best_score(difficulty: CoreTypes.Difficulty, value: int) -> void:
	if _coach_active:
		return
	var manager: SaveManagerService = _resolve_save_manager()
	if manager == null:
		return
	var data: Dictionary = manager.get_game_custom_data(GAME_ID)
	var scores: Variant = data.get("best_scores", {})
	var dict: Dictionary = (scores as Dictionary).duplicate(true) if scores is Dictionary else {}
	dict[CoreTypes.difficulty_to_key(difficulty)] = value
	data["best_scores"] = dict
	var err: Error = manager.set_game_custom_data(GAME_ID, data)
	if err != OK:
		push_warning("Game2048: falha ao salvar recorde (%d)." % err)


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


func _consume_move(_moved: bool) -> void:
	pass

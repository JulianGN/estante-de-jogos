extends GameModule
## Controlador principal do Math Solitaire (pack-ready, sem class_name).

const Types = preload("res://games/math_solitaire/logic/MathSolitaireTypes.gd")
const SessionScript = preload("res://games/math_solitaire/logic/MathSolitaireSession.gd")
const BoardScript = preload("res://games/math_solitaire/ui/MathSolitaireBoard.gd")
const HelpScript = preload("res://games/math_solitaire/ui/MathSolitaireHelp.gd")

const GAME_ID: String = Types.GAME_ID
const DEFAULT_INFO_TEXT: String = "Abra bandejas com = N e agrupe as equações equivalentes."
const COLOR_MOVES_NORMAL: Color = Color(0.14, 0.08, 0.04, 1.0)
const COLOR_MOVES_LOW: Color = Color(0.76, 0.16, 0.12, 1.0)

var _session: RefCounted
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
@onready var _board: BoardScript = %MathSolitaireBoard
@onready var _groups_value_label: Label = %GroupsValueLabel
@onready var _moves_caption_label: Label = %MovesCaptionLabel
@onready var _moves_value_label: Label = %MovesValueLabel
@onready var _cards_value_label: Label = %CardsValueLabel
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
	if _session != null and not bool(_session.call("is_game_over")):
		_persist_active_match()


func _notification(what: int) -> void:
	if (
		(what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT)
		and _session != null
		and not bool(_session.call("is_game_over"))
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
			_consume_bool(trigger_stock_draw())
			get_viewport().set_input_as_handled()
		elif key_evt.keycode == KEY_R:
			_open_restart_confirmation()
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
			_show_toast(DEFAULT_INFO_TEXT, 5.0, "math_sol_start")
		_match_timer.start()


func load_session_for_testing(custom_session: RefCounted) -> void:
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
		if _session != null and not bool(_session.call("is_game_over")):
			_match_timer.start()
		else:
			_match_timer.stop()


func get_session() -> RefCounted:
	return _session


func is_resume_overlay_open() -> bool:
	return _resume_overlay != null and _resume_overlay.visible


func trigger_stock_draw() -> bool:
	if (
		_session == null
		or _is_input_blocked()
		or _auto_completing
		or bool(_session.call("is_game_over"))
	):
		return false
	var res: Dictionary = _session.call("draw_or_recycle_stock") as Dictionary
	if str(res.get("action", "none")) == "none":
		return false
	_board.clear_selection()
	_board.clear_hint()
	_play_sfx(AudioControllerService.SfxId.UI_CLICK, 1.08)
	_refresh_all_ui()
	_handle_post_action_end_state()
	return true


func perform_move(
	source_zone: int,
	source_index: int,
	card_pos: int,
	target_zone: int,
	target_index: int,
) -> bool:
	if _session == null or _is_input_blocked() or bool(_session.call("is_game_over")):
		return false

	var from_pos: Vector2 = _rect_pos_for(source_zone, source_index, card_pos)
	var res: Dictionary = (
		_session.call("move_cards", source_zone, source_index, card_pos, target_zone, target_index)
		as Dictionary
	)
	if not bool(res.get("moved", false)):
		_handle_rejected_move(str(res.get("reason", "")), target_zone, target_index)
		return false

	var to_pos: Vector2 = _rect_for_target_area(target_zone, target_index).position
	_board.clear_selection()
	_board.clear_hint()
	_board.play_move_animation(res.get("moved_cards", PackedInt32Array()), from_pos, to_pos)

	if bool(res.get("completed_group", false)):
		_board.play_group_complete_feedback(target_index)
		_play_sfx(AudioControllerService.SfxId.VICTORY, 1.25)
		_show_toast(
			"Grupo = %d concluído!" % int(res.get("completed_value", 0)),
			2.6,
			"math_sol_grp_%d" % int(res.get("completed_value", 0)),
		)
	else:
		_play_sfx(AudioControllerService.SfxId.PIECE_MOVE)

	_refresh_all_ui()
	_handle_post_action_end_state()
	return true


func perform_quick_move(source_zone: int, source_index: int, card_pos: int) -> bool:
	if _session == null or _is_input_blocked() or bool(_session.call("is_game_over")):
		return false
	var dest: Dictionary = (
		_session.call("find_quick_move", source_zone, source_index, card_pos) as Dictionary
	)
	if dest.is_empty():
		return false
	return perform_move(source_zone, source_index, card_pos, int(dest["zone"]), int(dest["index"]))


func press_undo() -> void:
	if _session == null or _is_input_blocked() or _auto_completing:
		return
	if not bool(_session.call("undo")):
		return
	_board.clear_selection()
	_board.clear_hint()
	_board.flush_animation()
	_play_sfx(AudioControllerService.SfxId.UI_CLICK)
	_refresh_all_ui()
	if bool(_session.call("has_progress")):
		_persist_active_match()
	else:
		_clear_saved_match(_current_difficulty())


func press_hint() -> void:
	if (
		_session == null
		or _is_input_blocked()
		or _auto_completing
		or bool(_session.call("is_game_over"))
	):
		return
	var hint: Dictionary = _session.call("request_hint") as Dictionary
	var action: String = str(hint.get("action", "none"))
	_show_toast(str(hint.get("message", DEFAULT_INFO_TEXT)), 4.5)
	if action == "move" or action == "draw":
		_board.set_hint(hint)
		_play_sfx(AudioControllerService.SfxId.UI_CLICK, 1.12)
	else:
		_board.clear_hint()
		_play_sfx(AudioControllerService.SfxId.UI_CLICK, 0.90)
	_refresh_all_ui()
	if bool(_session.call("has_progress")):
		_persist_active_match()


func press_auto_complete() -> void:
	if _session == null or _is_input_blocked() or not bool(_session.call("can_auto_complete")):
		return
	_board.clear_selection()
	_board.clear_hint()
	_play_sfx(AudioControllerService.SfxId.UI_CLICK, 1.15)
	if not _animations_enabled:
		while _session != null and not bool(_session.call("is_game_over")):
			if not _step_auto_complete():
				break
		return
	_auto_completing = true
	_refresh_all_ui()
	_auto_timer.start()


func get_groups_text() -> String:
	return _groups_value_label.text if _groups_value_label != null else ""


func get_moves_text() -> String:
	return _moves_value_label.text if _moves_value_label != null else ""


func get_cards_text() -> String:
	return _cards_value_label.text if _cards_value_label != null else ""


func get_info_text() -> String:
	return _tutorial_toast.get_message_text() if _tutorial_toast != null else ""


func start_guided_tour() -> bool:
	if _tour_overlay == null:
		return false
	if _hud != null and _hud.is_header_collapsed():
		_hud.set_header_collapsed(false)
	return _tour_overlay.start_tour()


func start_coach_mode() -> void:
	if _tour_overlay == null:
		return
	if not _coach_active and _session != null and bool(_session.call("has_progress")):
		_saved_before_coach = _session.call("to_dict") as Dictionary
	_coach_active = true
	if _hud != null and _hud.is_header_collapsed():
		_hud.set_header_collapsed(false)
	start_new_game()
	_tour_overlay.start_coach("Iniciando guia ao vivo...", false)
	_refresh_coach_tip()


func _handle_rejected_move(reason: String, target_zone: int, target_index: int) -> void:
	if reason == "math_mismatch":
		_board.play_reject_feedback(_rect_for_target_area(target_zone, target_index))
		_play_sfx(AudioControllerService.SfxId.PIECE_HIT, 0.85)
		_show_toast("Essa equação não corresponde a esse valor.", 2.6, "math_sol_mismatch")
	elif reason == "open_requires_answer":
		_board.play_reject_feedback(_rect_for_target_area(target_zone, target_index))
		_play_sfx(AudioControllerService.SfxId.PIECE_HIT, 0.88)
		_show_toast("Você só pode colocar cartas de categoria aqui.", 3.0, "math_sol_need_ans")
	elif reason == "answer_on_card":
		_board.play_reject_feedback(_rect_for_target_area(target_zone, target_index))
		_play_sfx(AudioControllerService.SfxId.PIECE_HIT, 0.88)
		_show_toast(
			"Cartas de categoria abrem bandejas ou vão para colunas vazias.",
			3.0,
			"math_sol_ans_col",
		)


func _handle_post_action_end_state() -> void:
	if bool(_session.call("is_won")):
		_finish_match_win()
	elif bool(_session.call("is_lost")):
		_finish_match_loss()
	else:
		if (
			_help_modal != null
			and _help_modal.is_tutorial_enabled()
			and bool(_session.call("can_auto_complete"))
		):
			_show_toast("Tudo liberado! Toque em Auto para concluir.", 4.5, "math_sol_auto_ready")
		_persist_active_match()


func _finish_match_win() -> void:
	_stop_auto_complete()
	_match_timer.stop()
	if _coach_active:
		_refresh_all_ui()
		return
	_clear_saved_match(_current_difficulty())
	_play_sfx(AudioControllerService.SfxId.VICTORY)
	_show_toast("Parabéns! Todas as equações resolvidas!", 3.5, "math_sol_win")

	var moves: int = int(_session.get("moves_count"))
	var score_val: int = int(_session.get("score"))
	var elapsed: int = maxi(1, int(_session.get("elapsed_seconds")))
	var summary: PackedStringArray = PackedStringArray(
		[
			"Modo: %s" % Types.difficulty_summary(_current_difficulty()),
			"Jogadas: %d" % moves,
			"Dicas usadas: %d" % int(_session.get("hints_used")),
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
			"%d pts" % score_val,
			elapsed,
			{"score": score_val, "moves": moves},
			true,
			summary,
		)
		. with_record_special_win(false)
	)
	game_finished.emit(result)
	_hud.show_result_dialog(result)


func _finish_match_loss() -> void:
	_stop_auto_complete()
	_match_timer.stop()
	if _coach_active:
		_refresh_all_ui()
		return
	_clear_saved_match(_current_difficulty())
	_play_sfx(AudioControllerService.SfxId.DEFEAT)
	_show_toast("Limite de jogadas atingido.", 3.5, "math_sol_loss")

	var done: int = (_session.get("completed_targets") as PackedInt32Array).size()
	var total: int = int(_session.get("group_count"))
	var limit: int = int(_session.get("move_limit"))
	var summary: PackedStringArray = PackedStringArray(
		[
			"Limite esgotado: %d jogadas" % limit,
			"Grupos concluídos: %d/%d" % [done, total],
			"Dicas usadas: %d" % int(_session.get("hints_used")),
		]
	)
	var result: GameResult = (
		GameResult
		. create(
			GAME_ID,
			CoreTypes.GameMode.SOLO,
			CoreTypes.MatchOutcome.LOSS,
			_current_difficulty(),
			"",
			1,
			"",
			maxi(1, int(_session.get("elapsed_seconds"))),
			{"groups_done": done, "moves": int(_session.get("moves_count"))},
			false,
			summary,
		)
		. with_record_special_win(false)
	)
	game_finished.emit(result)
	_hud.show_result_dialog(result)


func _step_auto_complete() -> bool:
	var step: Dictionary = (
		_session.call("step_auto_complete") as Dictionary
		if (_session != null and not bool(_session.call("is_game_over")))
		else {}
	)
	var action: String = str(step.get("action", "none"))
	if action == "draw":
		var draw_res: Dictionary = _session.call("draw_or_recycle_stock") as Dictionary
		if str(draw_res.get("action", "none")) == "none":
			_stop_auto_complete()
			return false
		_play_sfx(AudioControllerService.SfxId.UI_CLICK, 1.12)
		_refresh_all_ui()
		if bool(_session.call("is_lost")):
			_finish_match_loss()
		return true

	if action == "move":
		var src_zone: int = int(step["source_zone"])
		var src_idx: int = int(step["source_index"])
		var pos: int = int(step["card_pos"])
		var dst_zone: int = int(step["target_zone"])
		var dst_idx: int = int(step["target_index"])
		var from_pos: Vector2 = _rect_pos_for(src_zone, src_idx, pos)
		var res: Dictionary = (
			_session.call("move_cards", src_zone, src_idx, pos, dst_zone, dst_idx) as Dictionary
		)
		if bool(res.get("moved", false)):
			var to_pos: Vector2 = _rect_for_target_area(dst_zone, dst_idx).position
			_board.play_move_animation(res.get("moved_cards", PackedInt32Array()), from_pos, to_pos)
			if bool(res.get("completed_group", false)):
				_board.play_group_complete_feedback(dst_idx)
			_play_sfx(AudioControllerService.SfxId.PIECE_MOVE, 1.15)
			_refresh_all_ui()
			if bool(_session.call("is_won")):
				_finish_match_win()
			elif bool(_session.call("is_lost")):
				_finish_match_loss()
			return true

	_stop_auto_complete()
	return false


func _open_restart_confirmation() -> void:
	if _is_input_blocked():
		return
	_play_sfx(AudioControllerService.SfxId.UI_CLICK)
	var has_prog: bool = (
		_session != null
		and not bool(_session.call("is_game_over"))
		and not _coach_active
		and bool(_session.call("has_progress"))
	)
	if has_prog:
		(
			_confirm_modal
			. configure(
				"Reiniciar partida?",
				"O progresso atual será perdido e uma nova mesa será distribuída.",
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


func _confirm_restart() -> void:
	_play_sfx(AudioControllerService.SfxId.UI_CLICK)
	_clear_saved_match(_current_difficulty())
	start_new_game()


func _on_help_requested() -> void:
	_play_sfx(AudioControllerService.SfxId.UI_CLICK)
	_help_modal.open_modal()


func _on_coach_exited(_completed: bool) -> void:
	_coach_active = false
	_stop_auto_complete()
	if not _saved_before_coach.is_empty():
		var restored: RefCounted = SessionScript.from_dict(_saved_before_coach)
		_saved_before_coach = {}
		if restored != null:
			_session = restored
			_board.set_session(_session)
			_refresh_all_ui()
			if not bool(_session.call("is_game_over")):
				_match_timer.start()
			return
	_saved_before_coach = {}
	_refresh_all_ui()


func _refresh_coach_tip() -> void:
	if not _coach_active or _tour_overlay == null or not _tour_overlay.is_coach_active():
		return
	if _session == null:
		return
	if bool(_session.call("is_won")):
		_tour_overlay.update_coach_tip("Parabéns! Todas as equações foram agrupadas.", false, true)
		return
	if bool(_session.call("is_lost")):
		_tour_overlay.update_coach_tip(
			"Limite de jogadas atingido no guia. Encerre para voltar à sua partida.", false, false
		)
		return
	if bool(_session.call("can_auto_complete")):
		_tour_overlay.update_coach_tip("Tudo liberado! Toque em Auto para finalizar.", true, false)
		return
	var hint: Dictionary = _session.call("peek_hint") as Dictionary
	var act: String = str(hint.get("action", "none"))
	if act == "move" or act == "draw":
		_board.set_hint(hint)
	(
		_tour_overlay
		. update_coach_tip(
			str(hint.get("message", DEFAULT_INFO_TEXT)),
			act == "move" or act == "draw",
			false,
		)
	)


func _on_coach_apply_requested() -> void:
	if (
		not _coach_active
		or _session == null
		or bool(_session.call("is_game_over"))
		or _auto_completing
	):
		return
	if bool(_session.call("can_auto_complete")):
		press_auto_complete()
		return
	var hint: Dictionary = _session.call("peek_hint") as Dictionary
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


func _connect_signals() -> void:
	var conns: Array[Error] = [
		_hud.exit_confirmed.connect(_on_hud_exit_confirmed),
		_hud.replay_requested.connect(_on_hud_replay_requested),
		_hud.help_requested.connect(_on_help_requested),
		_hud.header_collapsed_changed.connect(_on_header_collapsed_changed),
		_help_modal.tour_requested.connect(start_guided_tour),
		_tour_overlay.coach_requested.connect(start_coach_mode),
		_tour_overlay.coach_apply_requested.connect(_on_coach_apply_requested),
		_tour_overlay.coach_exited.connect(_on_coach_exited),
		_confirm_modal.confirmed.connect(_confirm_restart),
		_board.stock_tapped.connect(trigger_stock_draw),
		_board.move_requested.connect(_on_board_move_requested),
		_board.quick_move_requested.connect(_on_board_quick_move_requested),
		_undo_button.pressed.connect(press_undo),
		_hint_button.pressed.connect(press_hint),
		_auto_button.pressed.connect(press_auto_complete),
		_restart_button.pressed.connect(_open_restart_confirmation),
		_resume_continue_btn.pressed.connect(_on_resume_continue_pressed),
		_resume_new_btn.pressed.connect(_on_resume_new_pressed),
		_match_timer.timeout.connect(_on_match_timer_timeout),
		_auto_timer.timeout.connect(_on_auto_timer_timeout),
	]
	for err in conns:
		if err != OK:
			push_warning("MathSolitaireGame: falha ao conectar sinal (%d)." % err)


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
	HelpScript.configure_help(_help_modal, GAME_ID, _save_manager)
	(
		HelpScript
		. configure_tour(
			_tour_overlay,
			GAME_ID,
			_save_manager,
			_animations_enabled,
			_stats_row,
			_board,
			_undo_button.get_parent() as Control,
		)
	)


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
		_clear_saved_match(diff)
		start_new_game()
		return

	var saved: RefCounted = null if _skip_saved_prompt_for_test else _load_saved_match(diff)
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
				var done: int = (_session.get("completed_targets") as PackedInt32Array).size()
				var total: int = int(_session.get("group_count"))
				_resume_details_label.text = (
					"%s • Grupos %d/%d\nTempo: %s • %d jogadas"
					% [
						CoreTypes.difficulty_label(diff),
						done,
						total,
						CoreTypes.format_duration(int(_session.get("elapsed_seconds"))),
						int(_session.get("moves_count")),
					]
				)
				_resume_overlay.visible = true
		return

	start_new_game()


func _refresh_all_ui() -> void:
	if _hud != null:
		var diff_label: String = CoreTypes.difficulty_label(_current_difficulty())
		(
			_hud
			. configure_header(
				"Math Solitaire",
				"%s • %s" % [diff_label, Types.difficulty_summary(_current_difficulty())],
			)
		)

	if _timer_label != null:
		var secs: int = int(_session.get("elapsed_seconds")) if _session != null else 0
		_timer_label.text = CoreTypes.format_duration(secs)

	if _groups_value_label != null:
		if _session != null:
			var done: int = (_session.get("completed_targets") as PackedInt32Array).size()
			_groups_value_label.text = "%d/%d" % [done, int(_session.get("group_count"))]
		else:
			_groups_value_label.text = "0/0"

	if _moves_value_label != null and _moves_caption_label != null:
		if _session != null and int(_session.get("move_limit")) > 0:
			var rem_moves: int = int(_session.call("get_moves_remaining"))
			var limit: int = int(_session.get("move_limit"))
			_moves_caption_label.text = "RESTAM"
			_moves_value_label.text = "%d/%d" % [rem_moves, limit]
			_moves_value_label.add_theme_color_override(
				"font_color", COLOR_MOVES_LOW if rem_moves <= 15 else COLOR_MOVES_NORMAL
			)
		else:
			_moves_caption_label.text = "JOGADAS"
			_moves_value_label.text = str(
				int(_session.get("moves_count")) if _session != null else 0
			)
			_moves_value_label.add_theme_color_override("font_color", COLOR_MOVES_NORMAL)

	if _cards_value_label != null:
		var cards_left: int = (
			int(_session.call("get_remaining_cards_count")) if _session != null else 0
		)
		_cards_value_label.text = str(cards_left)

	var game_over: bool = _session != null and bool(_session.call("is_game_over"))
	if _undo_button != null:
		_undo_button.disabled = (
			_session == null or _auto_completing or game_over or not bool(_session.call("can_undo"))
		)

	if _hint_button != null:
		var rem_hints: int = int(_session.call("get_hints_remaining")) if _session != null else 0
		_hint_button.text = "Dica" if rem_hints < 0 else "Dica (%d)" % rem_hints
		_hint_button.disabled = (
			_session == null or _auto_completing or game_over or rem_hints == 0
		)

	if _auto_button != null:
		var can_auto: bool = (
			_session != null and not _auto_completing and bool(_session.call("can_auto_complete"))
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


func _rect_for_target_area(zone: int, index: int) -> Rect2:
	if _board == null:
		return Rect2()
	if zone == Types.Zone.FOUNDATION:
		return _board.get_foundation_rect(index)
	var pile: PackedInt32Array = (_session.get("tableau") as Array)[index] as PackedInt32Array
	return _board.get_tableau_card_rect(index, maxi(0, pile.size() - 1))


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
	_stop_auto_complete()
	_match_timer.stop()
	if _session != null and not bool(_session.call("is_game_over")):
		_persist_active_match()
	exit_requested.emit()


func _on_hud_replay_requested() -> void:
	_clear_saved_match(_current_difficulty())
	start_new_game()


func _on_match_timer_timeout() -> void:
	if _session == null or bool(_session.call("is_game_over")):
		_match_timer.stop()
		return
	if _is_input_blocked():
		return
	var next_secs: int = int(_session.get("elapsed_seconds")) + 1
	_session.set("elapsed_seconds", next_secs)
	if _timer_label != null:
		_timer_label.text = CoreTypes.format_duration(next_secs)


func _on_auto_timer_timeout() -> void:
	_consume_bool(_step_auto_complete())


func _persist_active_match() -> void:
	if _coach_active or _session == null:
		return
	if bool(_session.call("is_game_over")) or not bool(_session.call("has_progress")):
		return
	var manager: SaveManagerService = _resolve_save_manager()
	if manager == null:
		return
	var data: Dictionary = manager.get_game_custom_data(GAME_ID)
	var matches: Dictionary = data.get("active_matches", {}) as Dictionary
	var payload: Dictionary = _session.call("to_dict") as Dictionary
	payload["mode"] = CoreTypes.game_mode_to_key(CoreTypes.GameMode.SOLO)
	payload["saved_at"] = int(Time.get_unix_time_from_system())
	var done: int = (_session.get("completed_targets") as PackedInt32Array).size()
	var total: int = int(_session.get("group_count"))
	payload["hub_summary"] = (
		"Grupos %d/%d • %d jogadas" % [done, total, int(_session.get("moves_count"))]
	)
	var diff_key: String = CoreTypes.difficulty_to_key(
		_session.get("difficulty") as CoreTypes.Difficulty
	)
	matches[diff_key] = payload
	data["active_matches"] = matches
	var err: Error = manager.set_game_custom_data(GAME_ID, data)
	if err != OK:
		push_warning("MathSolitaireGame: falha ao salvar partida (%d)." % err)


func _load_saved_match(difficulty: CoreTypes.Difficulty) -> RefCounted:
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
	var loaded: RefCounted = SessionScript.from_dict(raw as Dictionary)
	if loaded == null or bool(loaded.call("is_game_over")) or not bool(loaded.call("has_progress")):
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
			push_warning("MathSolitaireGame: falha ao limpar save (%d)." % err)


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

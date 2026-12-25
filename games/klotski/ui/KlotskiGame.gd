extends GameModule
## Controlador principal da partida de Klotski (pack-ready, sem class_name).

const Types = preload("res://games/klotski/logic/KlotskiTypes.gd")
const Levels = preload("res://games/klotski/logic/KlotskiLevels.gd")
const SessionScript = preload("res://games/klotski/logic/KlotskiSession.gd")
const BoardScript = preload("res://games/klotski/ui/KlotskiBoard.gd")
const LevelMapScript = preload("res://games/klotski/ui/KlotskiLevelMap.gd")
const HelpHelper = preload("res://games/klotski/ui/KlotskiHelp.gd")

const GAME_ID: String = Types.GAME_ID
const SAVE_ACTIVE_KEY: String = "active_match"
const SAVE_BEST_MOVES_KEY: String = "best_moves_by_level"
const ICON_CHECK: Texture2D = preload("res://core/assets/icons/icon_check.svg")
const ICON_TROPHY: Texture2D = preload("res://core/assets/icons/icon_trophy.svg")
const COLOR_DONE_ICON: Color = Color(0.18, 0.58, 0.29, 1.0)
const COLOR_PERFECT_ICON: Color = Color(0.78, 0.50, 0.08, 1.0)

var _session: RefCounted
var _save_manager: SaveManagerService
var _animations_enabled: bool = true
var _skip_saved_prompt_for_test: bool = false
var _entry_started: bool = false
var _coach_active: bool = false
var _saved_before_coach: Dictionary = {}
var _timer_label: Label
var _best_by_level: Dictionary = {}
var _map_opened_from_match: bool = false
var _saved_level_id: String = ""
var _next_level_id_on_complete: String = ""

@onready var _hud: BaseGameHUD = %BaseGameHUD
@onready var _main_margin: MarginContainer = %MainMargin
@onready var _stats_row: HBoxContainer = %StatsRow
@onready var _toast_anchor: MarginContainer = %ToastAnchor
@onready var _tutorial_toast: TutorialToast = %TutorialToast
@onready var _help_modal: HelpModal = %HelpModal
@onready var _confirm_modal: ConfirmModal = %ConfirmModal
@onready var _tour_overlay: GuidedTourOverlay = %GuidedTourOverlay
@onready var _board: BoardScript = %KlotskiBoard
@onready var _moves_value_label: Label = %MovesValueLabel
@onready var _par_value_label: Label = %ParValueLabel
@onready var _best_value_label: Label = %BestValueLabel
@onready var _levels_button: Button = %LevelsButton
@onready var _hint_button: Button = %HintButton
@onready var _undo_button: Button = %UndoButton
@onready var _restart_button: Button = %RestartButton
@onready var _actions_row: HBoxContainer = %ActionsRow
@onready var _resume_overlay: ColorRect = %ResumeOverlay
@onready var _resume_details_label: Label = %ResumeDetailsLabel
@onready var _resume_continue_btn: Button = %ResumeContinueButton
@onready var _resume_new_btn: Button = %ResumeNewButton
@onready var _levels_overlay: ColorRect = %LevelsOverlay
@onready var _levels_map: LevelMapScript = %LevelsMap
@onready var _complete_overlay: ColorRect = %LevelCompleteOverlay
@onready var _complete_icon: TextureRect = %CompleteIcon
@onready var _complete_title_label: Label = %CompleteTitleLabel
@onready var _complete_stats_label: Label = %CompleteStatsLabel
@onready var _complete_next_btn: Button = %CompleteNextButton
@onready var _complete_retry_btn: Button = %CompleteRetryButton
@onready var _complete_levels_btn: Button = %CompleteLevelsButton
@onready var _complete_shelf_btn: Button = %CompleteShelfButton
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
	if _session != null and not _session.is_game_over() and not _coach_active:
		_persist_active_match()


func _notification(what: int) -> void:
	if (
		(what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT)
		and _session != null
		and not _session.is_game_over()
		and not _coach_active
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
			open_restart_confirmation()
			get_viewport().set_input_as_handled()
		elif key_evt.keycode == KEY_H:
			press_hint()
			get_viewport().set_input_as_handled()


func setup_session(config: GameSessionConfig) -> void:
	super.setup_session(config)
	if is_node_ready():
		_begin_entry_flow()


func handle_back_request() -> bool:
	var handled: bool = false
	if _tour_overlay != null and _tour_overlay.handle_back_request():
		handled = true
	elif _help_modal != null and _help_modal.handle_back_request():
		handled = true
	elif _confirm_modal != null and _confirm_modal.handle_back_request():
		handled = true
	elif _hud != null and _hud.is_overlay_open():
		handled = _hud.handle_back_request()
	elif _complete_overlay != null and _complete_overlay.visible:
		_complete_overlay.visible = false
		if _hud != null:
			_hud.set_exit_bypasses_confirmation(false)
		exit_requested.emit()
		handled = true
	elif _levels_overlay != null and _levels_overlay.visible:
		if _map_opened_from_match:
			_levels_overlay.visible = false
		else:
			exit_requested.emit()
		handled = true
	elif _resume_overlay != null and _resume_overlay.visible:
		handled = true
	elif _hud != null:
		handled = _hud.handle_back_request()
	return handled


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
	if is_node_ready():
		if _help_modal != null:
			_help_modal.set_save_manager(_save_manager)
		if _tour_overlay != null:
			_tour_overlay.set_save_manager(_save_manager)


func get_session() -> RefCounted:
	return _session


func start_new_game(level_id: String = "") -> void:
	var target_id: String = level_id.strip_edges()
	if target_id.is_empty():
		target_id = Levels.get_first_level_id(_current_difficulty())
	var created: RefCounted = SessionScript.create_for_level(target_id)
	if created == null:
		return
	_session = created
	if _resume_overlay != null:
		_resume_overlay.visible = false
	if _levels_overlay != null:
		_levels_overlay.visible = false
	if _complete_overlay != null:
		_complete_overlay.visible = false
	if _hud != null:
		_hud.set_exit_bypasses_confirmation(false)
		_hud.hide_overlays()
	if _board != null:
		_board.clear_hint()
		_board.set_state(_session.state)
	_refresh_all_ui()
	if not _coach_active:
		_persist_active_match()
	if _match_timer != null:
		_match_timer.start()


func press_undo() -> void:
	if _session == null or not _session.undo():
		return
	_play_sfx(AudioControllerService.SfxId.PIECE_MOVE)
	if _board != null:
		_board.clear_hint()
		_board.set_state(_session.state)
	_refresh_all_ui()
	if not _coach_active:
		_persist_active_match()


func press_hint() -> void:
	if _session == null or _session.is_won():
		return
	var hint: Dictionary = _session.compute_hint(not _coach_active)
	if not bool(hint.get("found", false)):
		_show_toast("Não foi possível calcular dica para esta posição.", 3.5, "kl_no_hint")
		return
	var mv: RefCounted = hint.get("move", null) as RefCounted
	if _board != null:
		_board.clear_selection()
		_board.set_hint_move(mv)
	_show_toast(str(hint.get("explanation", "")), 4.0, "kl_hint")
	_play_sfx(AudioControllerService.SfxId.UI_CLICK)
	_refresh_all_ui()


func open_levels_overlay(from_entry: bool = false) -> void:
	if _levels_overlay == null or _levels_map == null:
		return
	_map_opened_from_match = not from_entry
	var current_id: String = str(_session.level_id) if _session != null and not from_entry else ""
	(
		_levels_map
		. populate(
			_best_by_level,
			current_id,
			_saved_level_id,
			_map_opened_from_match,
		)
	)
	_levels_overlay.visible = true
	if from_entry and _match_timer != null:
		_match_timer.stop()


func is_levels_map_open() -> bool:
	return _levels_overlay != null and _levels_overlay.visible


func is_complete_overlay_open() -> bool:
	return _complete_overlay != null and _complete_overlay.visible


func is_next_level_button_visible() -> bool:
	return _complete_next_btn != null and _complete_next_btn.visible


func get_levels_map() -> LevelMapScript:
	return _levels_map


func open_restart_confirmation() -> void:
	if _session == null:
		return
	if _session.moves_count == 0 or _coach_active:
		_restart_current_level()
		return
	_confirm_modal.open_modal()


func start_guided_tour() -> bool:
	if _tour_overlay == null:
		return false
	if _levels_overlay != null:
		_levels_overlay.visible = false
	return _tour_overlay.start_tour()


func start_coach_mode() -> void:
	if _tour_overlay == null:
		return
	if _coach_active:
		_refresh_coach_tip()
		return
	_saved_before_coach = _session.to_dict() if _session != null else {}
	_coach_active = true
	if _resume_overlay != null:
		_resume_overlay.visible = false
	if _levels_overlay != null:
		_levels_overlay.visible = false
	if _complete_overlay != null:
		_complete_overlay.visible = false
	if _hud != null:
		_hud.set_exit_bypasses_confirmation(false)
		_hud.hide_overlays()
	if _match_timer != null:
		_match_timer.stop()
	# Usa a primeira fase (ou uma fase curta) em sandbox para concluir facilmente no guia.
	_session = SessionScript.create_for_level("easy_01_abertura")
	if _board != null:
		_board.clear_hint()
		_board.set_state(_session.state)
	_tour_overlay.start_coach("Guia ao vivo · Klotski")
	_refresh_all_ui()


func _connect_signals() -> void:
	var conns: Array[Error] = [
		_hud.exit_confirmed.connect(_on_exit_confirmed),
		_hud.replay_requested.connect(_on_play_again_requested),
		_hud.help_requested.connect(_on_help_requested),
		_hud.header_collapsed_changed.connect(_on_header_collapsed_changed),
		_help_modal.tour_requested.connect(start_guided_tour),
		_confirm_modal.confirmed.connect(_restart_current_level),
		_tour_overlay.coach_requested.connect(start_coach_mode),
		_tour_overlay.coach_apply_requested.connect(_on_coach_apply_requested),
		_tour_overlay.coach_exited.connect(_on_coach_exited),
		_board.move_requested.connect(_on_board_move_requested),
		_board.victory_animation_finished.connect(_on_victory_animation_finished),
		_levels_button.pressed.connect(func() -> void: open_levels_overlay(false)),
		_hint_button.pressed.connect(press_hint),
		_undo_button.pressed.connect(press_undo),
		_restart_button.pressed.connect(open_restart_confirmation),
		_resume_continue_btn.pressed.connect(_on_resume_continue_pressed),
		_resume_new_btn.pressed.connect(_on_resume_new_pressed),
		_levels_map.level_selected.connect(start_new_game),
		_levels_map.back_requested.connect(_on_levels_map_back_requested),
		_complete_next_btn.pressed.connect(_on_complete_next_pressed),
		_complete_retry_btn.pressed.connect(_on_complete_retry_pressed),
		_complete_levels_btn.pressed.connect(_on_complete_levels_pressed),
		_complete_shelf_btn.pressed.connect(_on_exit_confirmed),
		_match_timer.timeout.connect(_on_match_timer_timeout),
	]
	for err: Error in conns:
		if err != OK:
			push_warning("KlotskiGame: falha ao conectar sinal (%d)." % err)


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
			"Reiniciar fase?",
			"Os movimentos atuais serão perdidos.",
			"Reiniciar",
			"Cancelar",
		)
	)
	_help_modal.set_save_manager(_resolve_save_manager())
	_help_modal.configure(GAME_ID, "Ajuda · Klotski", HelpHelper.get_help_sections())
	_help_modal.configure_icon_legend(HelpHelper.get_icon_legend())
	_help_modal.set_tour_available(true)
	_tour_overlay.set_save_manager(_resolve_save_manager())
	_tour_overlay.animations_enabled = _animations_enabled
	(
		_tour_overlay
		. configure(
			GAME_ID,
			HelpHelper.build_tour_steps(_stats_row, _board, _actions_row),
		)
	)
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
	_tour_overlay.animations_enabled = _animations_enabled
	_load_best_records()
	var saved: RefCounted = _load_active_match()
	_saved_level_id = str(saved.level_id) if saved != null and not saved.is_won() else ""
	var intent: CoreTypes.LaunchIntent = _current_launch_intent()
	if intent == CoreTypes.LaunchIntent.NEW_GAME:
		_clear_active_match()
		_saved_level_id = ""
		_prepare_preview_session()
		open_levels_overlay(true)
		return

	if not _skip_saved_prompt_for_test or intent == CoreTypes.LaunchIntent.RESUME:
		if saved != null and not saved.is_won():
			_session = saved
			_board.set_state(_session.state)
			_refresh_all_ui()
			if intent == CoreTypes.LaunchIntent.RESUME:
				_resume_overlay.visible = false
				_levels_overlay.visible = false
				_match_timer.start()
				return
			_resume_details_label.text = (
				"%s • %s\n%d movimentos (Par %d)"
				% [
					str(_session.level_title),
					CoreTypes.format_duration(int(_session.elapsed_seconds)),
					int(_session.moves_count),
					int(_session.par_moves),
				]
			)
			_resume_overlay.visible = true
			_match_timer.stop()
			return

	_prepare_preview_session()
	if not _skip_saved_prompt_for_test:
		open_levels_overlay(true)


func _on_board_move_requested(move: RefCounted) -> void:
	if _session == null or _session.is_won():
		return
	if not _session.apply_move(move):
		return
	_play_sfx(AudioControllerService.SfxId.PIECE_MOVE)
	_board.clear_hint()
	_board.set_state(_session.state)
	_board.animate_move(move)
	_refresh_all_ui()
	if not _coach_active:
		_persist_active_match()
	if _session.is_won():
		_match_timer.stop()
		if _coach_active:
			_refresh_coach_tip()
		else:
			_board.play_victory_animation()


func _on_victory_animation_finished() -> void:
	if _session == null or not _session.is_won() or _coach_active:
		return
	_finish_match()


func _finish_match() -> void:
	_match_timer.stop()
	if _coach_active:
		_refresh_coach_tip()
		return
	_clear_active_match()
	_saved_level_id = ""

	var lid: String = str(_session.level_id)
	var moves: int = int(_session.moves_count)
	var prev_best: int = int(_best_by_level.get(lid, 0))
	if prev_best <= 0 or moves < prev_best:
		_best_by_level[lid] = moves
		_persist_best_records()
		_refresh_all_ui()

	var perfect: bool = _session.is_perfect_par()
	_play_sfx(AudioControllerService.SfxId.VICTORY)
	_show_toast(
		(
			"Par perfeito! Resolvido em %d movimentos." % moves
			if perfect
			else "Fase concluída em %d movimentos!" % moves
		),
		4.0,
		"kl_win",
	)

	if not bool(_session.result_reported):
		_session.result_reported = true
		var next_id: String = Levels.get_next_level_id(lid)
		var label: String = "Par Perfeito" if perfect else "Concluído"
		var summary: PackedStringArray = PackedStringArray(
			[
				"Fase: %s" % str(_session.level_title),
				"Movimentos: %d (Par %d)" % [moves, int(_session.par_moves)],
				"Dicas usadas: %d" % int(_session.hints_used),
			]
		)
		var result: GameResult = (
			GameResult
			. create(
				GAME_ID,
				CoreTypes.GameMode.SOLO,
				CoreTypes.MatchOutcome.WIN,
				_current_difficulty(),
				"",
				1,
				label,
				maxi(1, int(_session.elapsed_seconds)),
				{
					"level_id": lid,
					"level_difficulty": Types.difficulty_key(int(_session.difficulty)),
					"moves": moves,
					"par": int(_session.par_moves),
					"hints_used": int(_session.hints_used),
					"perfect_par": perfect,
					"next_level_id": next_id,
				},
				true,
				summary,
			)
		)
		game_finished.emit(result)
		_show_level_complete_overlay(moves, int(_session.par_moves), perfect, next_id, result)


func _show_level_complete_overlay(
	moves: int,
	par_moves: int,
	perfect: bool,
	next_id: String,
	result: GameResult = null,
) -> void:
	_next_level_id_on_complete = next_id
	_complete_icon.texture = ICON_TROPHY if perfect else ICON_CHECK
	_complete_icon.modulate = COLOR_PERFECT_ICON if perfect else COLOR_DONE_ICON
	_complete_title_label.text = "Par Perfeito!" if perfect else "Fase Concluída!"
	(
		_complete_title_label
		. add_theme_color_override(
			"font_color",
			COLOR_PERFECT_ICON if perfect else COLOR_DONE_ICON,
		)
	)
	var stats_text: String = "%d mov. · Par %d" % [moves, par_moves]
	var record_line: String = RankingFormatter.format_new_record_line(result)
	if not record_line.is_empty():
		stats_text += "\n%s" % record_line
	_complete_stats_label.text = stats_text
	_complete_next_btn.visible = not next_id.is_empty()
	_complete_overlay.visible = true
	if _hud != null:
		_hud.set_exit_bypasses_confirmation(true)


func _on_complete_next_pressed() -> void:
	if _next_level_id_on_complete.is_empty():
		_on_complete_levels_pressed()
		return
	start_new_game(_next_level_id_on_complete)


func _on_complete_retry_pressed() -> void:
	if _complete_overlay != null:
		_complete_overlay.visible = false
	if _hud != null:
		_hud.set_exit_bypasses_confirmation(false)
	_restart_current_level()


func _on_complete_levels_pressed() -> void:
	if _complete_overlay != null:
		_complete_overlay.visible = false
	if _hud != null:
		_hud.set_exit_bypasses_confirmation(false)
	open_levels_overlay(true)


func _on_play_again_requested() -> void:
	if _session == null:
		start_new_game()
		return
	var next_id: String = Levels.get_next_level_id(str(_session.level_id))
	if not next_id.is_empty():
		start_new_game(next_id)
	else:
		start_new_game(str(_session.level_id))


func _restart_current_level() -> void:
	if _session == null:
		start_new_game()
		return
	_session.restart()
	if _board != null:
		_board.clear_hint()
		_board.set_state(_session.state)
	_refresh_all_ui()
	if not _coach_active:
		_persist_active_match()
	if _match_timer != null:
		_match_timer.start()


func _refresh_all_ui() -> void:
	if _hud != null:
		var title_sub: String = "Mapa de Fases"
		if _session != null:
			var idx: int = Levels.find_index(str(_session.level_id))
			var num_prefix: String = "Fase %d · " % (idx + 1) if idx >= 0 else ""
			title_sub = (
				"%s%s (%s)"
				% [
					num_prefix,
					str(_session.level_title),
					Types.difficulty_label(int(_session.difficulty)),
				]
			)
		_hud.configure_header("Klotski", title_sub)

	if _timer_label != null:
		var secs: int = int(_session.elapsed_seconds) if _session != null else 0
		_timer_label.text = CoreTypes.format_duration(secs)

	if _moves_value_label != null:
		_moves_value_label.text = str(int(_session.moves_count)) if _session != null else "0"

	if _par_value_label != null:
		_par_value_label.text = str(int(_session.par_moves)) if _session != null else "-"

	if _best_value_label != null:
		if _session != null:
			var best: int = int(_best_by_level.get(str(_session.level_id), 0))
			_best_value_label.text = str(best) if best > 0 else "-"
		else:
			_best_value_label.text = "-"

	if _undo_button != null:
		_undo_button.disabled = _session == null or not _session.can_undo()
	if _hint_button != null:
		_hint_button.disabled = _session == null or _session.is_won()
	if _coach_active:
		_refresh_coach_tip()


func _refresh_coach_tip() -> void:
	if not _coach_active or _tour_overlay == null or _session == null:
		return
	if _session.is_won():
		_board.clear_hint()
		(
			_tour_overlay
			. update_coach_tip(
				"Parabéns! Você liberou o bloco principal pela saída.",
				false,
				true,
			)
		)
		return
	var hint: Dictionary = _session.compute_hint(false)
	if bool(hint.get("found", false)):
		var mv: RefCounted = hint.get("move", null) as RefCounted
		_board.set_hint_move(mv)
		_tour_overlay.update_coach_tip(str(hint.get("explanation", "")), true, false)
	else:
		_board.clear_hint()
		_tour_overlay.update_coach_tip("Sem sugestão automática para esta posição.", false, false)


func _on_coach_apply_requested() -> void:
	if not _coach_active or _session == null or _session.is_won():
		return
	var hint: Dictionary = _session.compute_hint(false)
	var mv: RefCounted = hint.get("move", null) as RefCounted
	if mv == null:
		return
	if _session.apply_move(mv):
		_board.clear_hint()
		_board.set_state(_session.state)
		_board.animate_move(mv)
		_refresh_all_ui()


func _on_coach_exited(_completed: bool) -> void:
	_coach_active = false
	if _board != null:
		_board.clear_hint()
	if not _saved_before_coach.is_empty():
		var restored: RefCounted = SessionScript.from_dict(_saved_before_coach)
		_saved_before_coach.clear()
		if restored != null:
			_session = restored
			if _board != null:
				_board.set_state(_session.state)
	_refresh_all_ui()
	if _session != null and not _session.is_won() and _match_timer != null:
		_match_timer.start()


func _prepare_preview_session() -> void:
	var target_id: String = _first_uncompleted_level_id()
	var created: RefCounted = SessionScript.create_for_level(target_id)
	if created == null:
		return
	_session = created
	if _board != null:
		_board.clear_hint()
		_board.set_state(_session.state)
	_refresh_all_ui()


func _first_uncompleted_level_id() -> String:
	for lvl: Dictionary in Levels.get_all_levels():
		var lid: String = str(lvl["id"])
		if int(_best_by_level.get(lid, 0)) <= 0:
			return lid
	return Levels.get_first_level_id(Types.DIFFICULTY_EASY)


func _on_levels_map_back_requested() -> void:
	if _map_opened_from_match:
		_levels_overlay.visible = false
	else:
		exit_requested.emit()


func _on_resume_continue_pressed() -> void:
	_resume_overlay.visible = false
	if _match_timer != null:
		_match_timer.start()


func _on_resume_new_pressed() -> void:
	_resume_overlay.visible = false
	_clear_active_match()
	_saved_level_id = ""
	_prepare_preview_session()
	open_levels_overlay(true)


func _on_match_timer_timeout() -> void:
	if _session == null or _session.is_won() or _coach_active or _is_input_blocked():
		return
	_session.add_elapsed_second()
	if _timer_label != null:
		_timer_label.text = CoreTypes.format_duration(int(_session.elapsed_seconds))


func _on_help_requested() -> void:
	_help_modal.open_modal()


func _on_exit_confirmed() -> void:
	if _session != null and not _session.is_won() and not _coach_active:
		_persist_active_match()
	exit_requested.emit()


func _show_toast(text: String, duration: float = 3.5, dedupe_key: String = "") -> void:
	if _tutorial_toast != null:
		_tutorial_toast.show_message(text, duration, dedupe_key)


func _is_input_blocked() -> bool:
	return (
		(_help_modal != null and _help_modal.is_open())
		or (_confirm_modal != null and _confirm_modal.is_open())
		or (_resume_overlay != null and _resume_overlay.visible)
		or (_complete_overlay != null and _complete_overlay.visible)
		or (_levels_overlay != null and _levels_overlay.visible)
		or (_hud != null and _hud.is_overlay_open())
	)


func _current_difficulty() -> CoreTypes.Difficulty:
	if session_config != null:
		return session_config.difficulty
	return CoreTypes.Difficulty.EASY


func _current_launch_intent() -> CoreTypes.LaunchIntent:
	if session_config != null:
		return session_config.get_launch_intent()
	return CoreTypes.LaunchIntent.AUTO


func _resolve_save_manager() -> SaveManagerService:
	if _save_manager != null:
		return _save_manager
	return get_node_or_null("/root/SaveManager") as SaveManagerService


func _persist_active_match() -> void:
	var sm: SaveManagerService = _resolve_save_manager()
	if sm == null or _session == null or _coach_active:
		return
	var custom: Dictionary = sm.get_game_custom_data(GAME_ID)
	custom[SAVE_ACTIVE_KEY] = _session.to_dict()
	sm.set_game_custom_data(GAME_ID, custom)


func _load_active_match() -> RefCounted:
	var sm: SaveManagerService = _resolve_save_manager()
	if sm == null:
		return null
	var custom: Dictionary = sm.get_game_custom_data(GAME_ID)
	var raw: Variant = custom.get(SAVE_ACTIVE_KEY, null)
	if not (raw is Dictionary):
		return null
	return SessionScript.from_dict(raw as Dictionary)


func _clear_active_match() -> void:
	var sm: SaveManagerService = _resolve_save_manager()
	if sm == null:
		return
	var custom: Dictionary = sm.get_game_custom_data(GAME_ID)
	if custom.has(SAVE_ACTIVE_KEY):
		custom.erase(SAVE_ACTIVE_KEY)
		sm.set_game_custom_data(GAME_ID, custom)


func _load_best_records() -> void:
	_best_by_level.clear()
	var sm: SaveManagerService = _resolve_save_manager()
	if sm == null:
		return
	var custom: Dictionary = sm.get_game_custom_data(GAME_ID)
	var raw: Variant = custom.get(SAVE_BEST_MOVES_KEY, null)
	if raw is Dictionary:
		_best_by_level = (raw as Dictionary).duplicate(true)


func _persist_best_records() -> void:
	var sm: SaveManagerService = _resolve_save_manager()
	if sm == null:
		return
	var custom: Dictionary = sm.get_game_custom_data(GAME_ID)
	custom[SAVE_BEST_MOVES_KEY] = _best_by_level.duplicate(true)
	sm.set_game_custom_data(GAME_ID, custom)


func _play_sfx(sfx_id: AudioControllerService.SfxId) -> void:
	var audio: AudioControllerService = (
		get_node_or_null("/root/AudioController") as AudioControllerService
	)
	if audio != null:
		audio.play_preset(sfx_id)

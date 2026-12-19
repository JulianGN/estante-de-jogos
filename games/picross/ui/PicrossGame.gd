extends GameModule
## Controlador principal da partida de Picross (pack-ready, sem class_name).

const Types = preload("res://games/picross/logic/PicrossTypes.gd")
const PuzzleScript = preload("res://games/picross/logic/PicrossPuzzle.gd")
const Generator = preload("res://games/picross/logic/PicrossGenerator.gd")
const Catalog = preload("res://games/picross/logic/PicrossCatalog.gd")
const SessionScript = preload("res://games/picross/logic/PicrossSession.gd")
const BoardScript = preload("res://games/picross/ui/PicrossBoard.gd")
const Storage = preload("res://games/picross/ui/PicrossStorage.gd")
const LevelsList = preload("res://games/picross/ui/PicrossLevelsList.gd")
const HelpConfig = preload("res://games/picross/ui/PicrossHelp.gd")

const GAME_ID: String = Types.GAME_ID
const ICON_LEVELS: Texture2D = preload("res://core/assets/icons/icon_levels.svg")

var _session: SessionScript
var _save_manager: SaveManagerService
var _tool_mode: Types.ToolMode = Types.ToolMode.FILL
var _rule_mode: Types.RuleMode = Types.RuleMode.CHECKED
var _auto_cross_enabled: bool = true
var _animations_enabled: bool = true
var _skip_saved_prompt_for_test: bool = false
var _entry_started: bool = false

var _active_stroke_tool: Types.ToolMode = Types.ToolMode.FILL
var _locked_target_state: int = -1
var _custom_width: int = 10
var _custom_height: int = 10

var _generation_task_id: int = -1
var _generation_token: int = 0
var _generation_mutex: Mutex = Mutex.new()
var _pending_generated: Dictionary = {}

var _timer_label: Label
var _setup_top_btn: Button

@onready var _hud: BaseGameHUD = %BaseGameHUD
@onready var _main_margin: MarginContainer = %MainMargin
@onready var _info_panel: PanelContainer = %InfoPanel
@onready var _toast_anchor: MarginContainer = %ToastAnchor
@onready var _tutorial_toast: TutorialToast = %TutorialToast
@onready var _help_modal: HelpModal = %HelpModal
@onready var _tour_overlay: GuidedTourOverlay = %GuidedTourOverlay
@onready var _board: BoardScript = %PicrossBoard
@onready var _info_label: Label = %InfoLabel
@onready var _tool_row: HBoxContainer = %ToolRow
@onready var _fill_tool_btn: Button = %FillToolButton
@onready var _cross_tool_btn: Button = %CrossToolButton
@onready var _undo_btn: Button = %UndoButton
@onready var _hint_btn: Button = %HintButton
@onready var _title_hint_btn: Button = %TitleHintButton
@onready var _result_btn: Button = %ResultButton
@onready var _setup_btn: Button = %SetupButton
@onready var _generating_overlay: ColorRect = %GeneratingOverlay
@onready var _resume_overlay: ColorRect = %ResumeOverlay
@onready var _resume_details_label: Label = %ResumeDetailsLabel
@onready var _resume_continue_btn: Button = %ResumeContinueButton
@onready var _resume_new_btn: Button = %ResumeNewButton
@onready var _result_overlay: ColorRect = %ResultOverlay
@onready var _result_title_label: Label = %ResultTitleLabel
@onready var _result_details_label: Label = %ResultDetailsLabel
@onready var _inspect_board_btn: Button = %InspectBoardButton
@onready var _result_replay_btn: Button = %ResultReplayButton
@onready var _result_exit_btn: Button = %ResultExitButton
@onready var _setup_overlay: ColorRect = %SetupOverlay
@onready var _levels_list: VBoxContainer = %LevelsList
@onready var _width_value_label: Label = %WidthValueLabel
@onready var _height_value_label: Label = %HeightValueLabel
@onready var _width_dec_btn: Button = %WidthDecButton
@onready var _width_inc_btn: Button = %WidthIncButton
@onready var _height_dec_btn: Button = %HeightDecButton
@onready var _height_inc_btn: Button = %HeightIncButton
@onready var _generate_custom_btn: Button = %GenerateCustomButton
@onready var _free_mode_btn: Button = %FreeModeButton
@onready var _auto_cross_btn: Button = %AutoCrossButton
@onready var _close_setup_btn: Button = %CloseSetupButton
@onready var _match_timer: Timer = %MatchTimer


func _ready() -> void:
	set_process(false)
	_setup_hud_extras()
	_connect_signals()
	if _session == null:
		if session_config != null:
			_begin_entry_flow()
		else:
			call_deferred("_ensure_started")


func _exit_tree() -> void:
	_generation_token += 1
	_wait_generation_task()
	if _session != null and not _session.is_game_over():
		_persist_active_match()


func _notification(what: int) -> void:
	if (
		(what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT)
		and _session != null
		and not _session.is_game_over()
	):
		_persist_active_match()


func _process(_delta: float) -> void:
	if _generation_task_id == -1:
		set_process(false)
		return
	if not WorkerThreadPool.is_task_completed(_generation_task_id):
		return

	var task_id: int = _generation_task_id
	_generation_task_id = -1
	WorkerThreadPool.wait_for_task_completion(task_id)
	set_process(false)

	_generation_mutex.lock()
	var payload: Dictionary = _pending_generated.duplicate(true)
	_pending_generated.clear()
	_generation_mutex.unlock()

	if int(payload.get("token", -1)) != _generation_token:
		return
	var generated_puzzle: PuzzleScript = payload.get("puzzle") as PuzzleScript
	var seed_val: int = int(payload.get("seed", 0))
	if generated_puzzle != null:
		_start_puzzle_session(generated_puzzle, seed_val)


func _unhandled_input(event: InputEvent) -> void:
	if _session == null or _is_input_blocked():
		return
	if event is InputEventKey:
		var key_evt: InputEventKey = event as InputEventKey
		if not key_evt.pressed or key_evt.echo:
			return
		match key_evt.keycode:
			KEY_1, KEY_F:
				set_tool_mode(Types.ToolMode.FILL)
				get_viewport().set_input_as_handled()
			KEY_2, KEY_X:
				set_tool_mode(Types.ToolMode.CROSS)
				get_viewport().set_input_as_handled()
			KEY_Z:
				press_undo()
				get_viewport().set_input_as_handled()
			KEY_H:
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
	if is_node_ready() and _setup_overlay.visible:
		_close_setup_overlay()
		return true
	if is_node_ready() and _result_overlay.visible:
		_result_overlay.visible = false
		exit_requested.emit()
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


func start_catalog_level(level_id: String) -> bool:
	var puzzle: PuzzleScript = Catalog.find_by_id(level_id)
	if puzzle == null:
		return false
	_entry_started = true
	_generation_token += 1
	_wait_generation_task()
	Storage.clear_saved_match(_resolve_save_manager(), _current_difficulty())
	Storage.record_drawn_level(_resolve_save_manager(), puzzle.difficulty, puzzle.id, false)
	_start_puzzle_session(puzzle, 0)
	return true


func start_random_game_sync(width: int, height: int, seed_value: int = 0) -> void:
	_entry_started = true
	_generation_token += 1
	_wait_generation_task()
	Storage.clear_saved_match(_resolve_save_manager(), _current_difficulty())
	var diff: CoreTypes.Difficulty = _current_difficulty()
	var src: Types.PuzzleSource = (
		Types.PuzzleSource.CUSTOM
		if Vector2i(width, height) != Types.difficulty_dimensions(diff)
		else Types.PuzzleSource.PROCEDURAL
	)
	var puzzle: PuzzleScript = Generator.generate(width, height, diff, seed_value, src)
	_start_puzzle_session(puzzle, seed_value)


func load_session_for_testing(custom_session: SessionScript) -> void:
	_entry_started = true
	_generation_token += 1
	_wait_generation_task()
	_session = custom_session
	if _session != null:
		_rule_mode = _session.rule_mode
		_auto_cross_enabled = _session.auto_cross_enabled
	if is_node_ready():
		_hud.hide_overlays()
		_resume_overlay.visible = false
		_generating_overlay.visible = false
		_setup_overlay.visible = false
		_result_overlay.visible = false
		_board.animations_enabled = _animations_enabled
		_board.set_session(_session)
		_refresh_all_ui()
		if _session != null and not _session.is_game_over():
			_match_timer.start()
		else:
			_match_timer.stop()


func get_session() -> SessionScript:
	return _session


func get_info_text() -> String:
	return _info_label.text if _info_label != null else ""


func start_guided_tour() -> bool:
	if _tour_overlay == null:
		return false
	if _hud != null and _hud.is_header_collapsed():
		_hud.set_header_collapsed(false)
	return _tour_overlay.start_tour()


func open_help() -> void:
	_play_sfx(AudioControllerService.SfxId.UI_CLICK)
	_help_modal.open_modal()


func set_tool_mode(mode: Types.ToolMode) -> void:
	_tool_mode = mode
	if is_node_ready():
		_refresh_controls_ui()
		if _help_modal != null and _help_modal.is_tutorial_enabled():
			var msg: String = (
				"Marcar X: risque casas que você já sabe que ficam vazias."
				if mode == Types.ToolMode.CROSS
				else "Preencher: pinte as casas que fazem parte do desenho."
			)
			_tutorial_toast.show_message(msg, 3.8, "pic_tool_%d" % int(mode))


func set_rule_mode(mode: Types.RuleMode) -> void:
	_rule_mode = mode
	_save_preferences()
	if _session != null and not _session.is_game_over() and _session.mistakes == 0:
		_session.rule_mode = mode
		_session.max_mistakes = (
			Types.DEFAULT_MAX_MISTAKES if mode == Types.RuleMode.CHECKED else 0
		)
	if is_node_ready():
		_refresh_all_ui()


func set_auto_cross_enabled(enabled: bool) -> void:
	_auto_cross_enabled = enabled
	_save_preferences()
	if _session != null:
		_session.auto_cross_enabled = enabled
	if is_node_ready():
		_refresh_setup_options_ui()


func tap_cell(row: int, col: int, tool_override: int = -1) -> Dictionary:
	if _session == null or _is_input_blocked() or _session.is_game_over():
		return {"changed": false}
	var tool: Types.ToolMode = (
		tool_override as Types.ToolMode if tool_override != -1 else _tool_mode
	)
	var res: Dictionary = _session.apply_cell(row, col, tool, -1)
	_handle_cell_result(row, col, res)
	return res


func press_undo() -> void:
	if _session == null or _is_input_blocked() or _session.is_game_over():
		return
	if _session.undo():
		_board.set_hint_cell(-1, -1)
		_play_sfx(AudioControllerService.SfxId.UI_CLICK)
		_refresh_after_board_edit()


func press_hint() -> void:
	if _session == null or _is_input_blocked() or _session.is_game_over():
		return
	var hint: Dictionary = _session.apply_hint()
	if not bool(hint.get("found", false)):
		return
	var r: int = int(hint["row"])
	var c: int = int(hint["col"])
	_board.set_hint_cell(r, c)
	(
		_board
		. flash_completed_lines(
			hint.get("completed_rows", PackedInt32Array()) as PackedInt32Array,
			hint.get("completed_cols", PackedInt32Array()) as PackedInt32Array,
		)
	)
	_play_sfx(AudioControllerService.SfxId.PIECE_MOVE)
	if _info_label != null:
		var kind: String = str(hint.get("kind", "deduction"))
		var prefix: String = "Correção" if kind == "fix_error" else "Dica"
		_info_label.text = "%s: linha %d, coluna %d" % [prefix, r + 1, c + 1]
	_refresh_after_board_edit()
	if _session.status == Types.MatchStatus.WON:
		_finish_match(true)


func press_reveal_title_hint() -> bool:
	if _session == null or _is_input_blocked() or _session.is_game_over():
		return false
	if not _session.reveal_title_hint():
		return false
	_play_sfx(AudioControllerService.SfxId.UI_CLICK)
	if _info_label != null and _session.puzzle != null:
		_info_label.text = (
			"Nome da forma: %s (%d×%d)"
			% [_session.puzzle.title, _session.puzzle.width, _session.puzzle.height]
		)
	_refresh_after_board_edit()
	return true


func show_solution_preview() -> void:
	if _session == null or _session.puzzle == null or not is_node_ready():
		return
	_play_sfx(AudioControllerService.SfxId.UI_CLICK)
	_result_overlay.visible = false
	_board.set_reveal_solution_mode(true)
	if _info_label != null:
		var p: PuzzleScript = _session.puzzle
		var label_str: String = (
			p.title
			if p.source == Types.PuzzleSource.CATALOG
			else "Grade %d×%d" % [p.width, p.height]
		)
		_info_label.text = "Desenho completo: %s (%d×%d)" % [label_str, p.width, p.height]
	_refresh_controls_ui()


func open_setup_overlay() -> void:
	if not is_node_ready() or _generating_overlay.visible or _resume_overlay.visible:
		return
	_rebuild_levels_list()
	_refresh_setup_options_ui()
	_setup_overlay.visible = true
	_play_sfx(AudioControllerService.SfxId.UI_CLICK)


func is_setup_overlay_open() -> bool:
	return is_node_ready() and _setup_overlay.visible


func is_result_overlay_open() -> bool:
	return is_node_ready() and _result_overlay.visible


func is_resume_overlay_open() -> bool:
	return is_node_ready() and _resume_overlay.visible


func _ensure_started() -> void:
	if not _entry_started and _session == null:
		_begin_entry_flow()


func _setup_hud_extras() -> void:
	if _hud == null:
		return
	var slot: HBoxContainer = _hud.get_extra_slot()
	_timer_label = Label.new()
	_timer_label.name = "TimerLabel"
	_timer_label.text = "00:00"
	_timer_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_timer_label.add_theme_font_size_override("font_size", 32)
	_timer_label.add_theme_color_override("font_color", Color(0.14, 0.08, 0.04, 1.0))
	slot.add_child(_timer_label)

	_setup_top_btn = Button.new()
	_setup_top_btn.name = "LevelsButton"
	_setup_top_btn.text = ""
	_setup_top_btn.icon = ICON_LEVELS
	_setup_top_btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_setup_top_btn.expand_icon = true
	_setup_top_btn.tooltip_text = "Fases e opções"
	_setup_top_btn.custom_minimum_size = Vector2(78, 84)
	_setup_top_btn.focus_mode = Control.FOCUS_NONE
	slot.add_child(_setup_top_btn)

	_hud.set_help_button_visible(true)
	_hud.set_header_collapsible(true)
	HelpConfig.configure(_help_modal, GAME_ID, _save_manager)
	_tour_overlay.animations_enabled = _animations_enabled
	(
		HelpConfig
		. configure_tour(
			_tour_overlay,
			GAME_ID,
			_save_manager,
			_info_panel,
			_board,
			_tool_row,
			_undo_btn.get_parent() as Control,
			_setup_top_btn,
		)
	)


func _on_header_collapsed_changed(collapsed: bool) -> void:
	_info_panel.visible = not collapsed
	_main_margin.add_theme_constant_override("margin_top", 20 if collapsed else 172)
	_toast_anchor.offset_top = 24.0 if collapsed else 264.0
	_toast_anchor.offset_bottom = 148.0 if collapsed else 388.0


func _connect_signals() -> void:
	var conns: Array[Error] = [
		_hud.exit_confirmed.connect(_on_hud_exit_confirmed),
		_hud.replay_requested.connect(_on_hud_replay_requested),
		_hud.help_requested.connect(open_help),
		_hud.header_collapsed_changed.connect(_on_header_collapsed_changed),
		_help_modal.tour_requested.connect(start_guided_tour),
		_setup_top_btn.pressed.connect(open_setup_overlay),
		_board.stroke_started.connect(_on_board_stroke_started),
		_board.stroke_cell_entered.connect(_on_board_stroke_cell_entered),
		_board.stroke_ended.connect(_on_board_stroke_ended),
		_fill_tool_btn.pressed.connect(set_tool_mode.bind(Types.ToolMode.FILL)),
		_cross_tool_btn.pressed.connect(set_tool_mode.bind(Types.ToolMode.CROSS)),
		_undo_btn.pressed.connect(press_undo),
		_hint_btn.pressed.connect(press_hint),
		_title_hint_btn.pressed.connect(press_reveal_title_hint),
		_result_btn.pressed.connect(_on_reopen_result_pressed),
		_setup_btn.pressed.connect(open_setup_overlay),
		_resume_continue_btn.pressed.connect(_on_resume_continue_pressed),
		_resume_new_btn.pressed.connect(_on_resume_new_pressed),
		_inspect_board_btn.pressed.connect(show_solution_preview),
		_result_replay_btn.pressed.connect(_on_result_replay_pressed),
		_result_exit_btn.pressed.connect(_on_hud_exit_confirmed),
		_width_dec_btn.pressed.connect(_adjust_custom_dim.bind(true, -1)),
		_width_inc_btn.pressed.connect(_adjust_custom_dim.bind(true, 1)),
		_height_dec_btn.pressed.connect(_adjust_custom_dim.bind(false, -1)),
		_height_inc_btn.pressed.connect(_adjust_custom_dim.bind(false, 1)),
		_generate_custom_btn.pressed.connect(_on_generate_custom_pressed),
		_free_mode_btn.pressed.connect(_on_toggle_free_mode_pressed),
		_auto_cross_btn.pressed.connect(_on_toggle_auto_cross_pressed),
		_close_setup_btn.pressed.connect(_close_setup_overlay),
		_match_timer.timeout.connect(_on_match_timer_timeout),
	]
	for err: Error in conns:
		if err != OK:
			push_warning("PicrossGame: falha ao conectar sinal (%d)." % err)


func _begin_entry_flow() -> void:
	_entry_started = true
	_load_preferences()
	var diff: CoreTypes.Difficulty = _current_difficulty()
	var dims: Vector2i = Types.difficulty_dimensions(diff)
	_custom_width = dims.x
	_custom_height = dims.y

	_hud.hide_overlays()
	_setup_overlay.visible = false
	_generating_overlay.visible = false
	_result_overlay.visible = false
	var intent: CoreTypes.LaunchIntent = _current_launch_intent()
	if intent == CoreTypes.LaunchIntent.NEW_GAME:
		Storage.clear_saved_match(_resolve_save_manager(), diff)
	elif not _skip_saved_prompt_for_test or intent == CoreTypes.LaunchIntent.RESUME:
		var saved: SessionScript = Storage.load_saved_match(_resolve_save_manager(), diff)
		if saved != null:
			_restore_saved_session(saved, intent == CoreTypes.LaunchIntent.RESUME)
			return

	if not _start_drawn_catalog_level(diff):
		start_random_game_sync(dims.x, dims.y, 0)


func _restore_saved_session(saved: SessionScript, auto_resume: bool) -> void:
	_session = saved
	_rule_mode = saved.rule_mode
	_auto_cross_enabled = saved.auto_cross_enabled
	_board.animations_enabled = _animations_enabled
	_board.set_session(_session)
	_refresh_all_ui()
	if auto_resume:
		_resume_overlay.visible = false
		_set_default_info_text()
		_match_timer.start()
		return
	var p_title: String = _visible_puzzle_title()
	_resume_details_label.text = (
		"%s (%d×%d)\nProgresso: %d%% • Tempo: %s"
		% [
			p_title,
			saved.puzzle.width,
			saved.puzzle.height,
			int(round(saved.get_progress_ratio() * 100.0)),
			CoreTypes.format_duration(saved.elapsed_seconds),
		]
	)
	_resume_overlay.visible = true
	_match_timer.stop()


func _start_async_random_game(width: int, height: int) -> void:
	_generation_token += 1
	_wait_generation_task()
	_resume_overlay.visible = false
	_setup_overlay.visible = false
	_generating_overlay.visible = true
	_match_timer.stop()

	var token: int = _generation_token
	var diff: CoreTypes.Difficulty = _current_difficulty()
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.randomize()
	var seed_val: int = int(rng.randi())
	var src: Types.PuzzleSource = (
		Types.PuzzleSource.CUSTOM
		if Vector2i(width, height) != Types.difficulty_dimensions(diff)
		else Types.PuzzleSource.PROCEDURAL
	)
	_generation_task_id = WorkerThreadPool.add_task(
		_generate_in_worker.bind(token, width, height, diff, seed_val, src)
	)
	set_process(true)


func _generate_in_worker(
	token: int,
	width: int,
	height: int,
	diff: CoreTypes.Difficulty,
	seed_val: int,
	src: Types.PuzzleSource,
) -> void:
	var generated: PuzzleScript = Generator.generate(width, height, diff, seed_val, src)
	_generation_mutex.lock()
	_pending_generated = {
		"token": token,
		"puzzle": generated,
		"seed": seed_val,
	}
	_generation_mutex.unlock()


func _start_puzzle_session(target_puzzle: PuzzleScript, seed_val: int) -> void:
	var diff: CoreTypes.Difficulty = _current_difficulty()
	_session = (
		SessionScript
		. create(
			target_puzzle,
			diff,
			_rule_mode,
			_auto_cross_enabled,
			seed_val,
		)
	)
	_generating_overlay.visible = false
	_resume_overlay.visible = false
	_setup_overlay.visible = false
	_result_overlay.visible = false
	_hud.hide_overlays()
	_board.animations_enabled = _animations_enabled
	_board.set_session(_session)
	_set_default_info_text()
	_refresh_all_ui()
	_match_timer.start()


func _on_board_stroke_started(row: int, col: int, tool_override: int) -> void:
	if _session == null or _is_input_blocked() or _session.is_game_over():
		return
	_active_stroke_tool = tool_override as Types.ToolMode if tool_override != -1 else _tool_mode
	_locked_target_state = -1
	_session.begin_stroke()
	var res: Dictionary = _session.apply_cell(row, col, _active_stroke_tool, -1)
	if bool(res.get("changed", false)):
		_locked_target_state = int(res.get("target_state", -1))
	_handle_cell_result(row, col, res)


func _on_board_stroke_cell_entered(row: int, col: int) -> void:
	if _session == null or _is_input_blocked() or _session.is_game_over():
		return
	var res: Dictionary = (
		_session
		. apply_cell(
			row,
			col,
			_active_stroke_tool,
			_locked_target_state,
		)
	)
	if bool(res.get("changed", false)) and _locked_target_state == -1:
		_locked_target_state = int(res.get("target_state", -1))
	_handle_cell_result(row, col, res)


func _on_board_stroke_ended() -> void:
	_locked_target_state = -1
	if _session != null:
		_session.commit_stroke()
		_refresh_controls_ui()


func _handle_cell_result(row: int, col: int, res: Dictionary) -> void:
	if not bool(res.get("changed", false)):
		return
	_board.set_hint_cell(-1, -1)

	if bool(res.get("mistake", false)):
		_board.cancel_active_stroke()
		_board.flash_error_cell(row, col)
		_play_sfx(AudioControllerService.SfxId.PIECE_HIT)
		if _info_label != null:
			_info_label.text = "Erro %d/%d" % [_session.mistakes, _session.max_mistakes]
	else:
		_play_sfx(AudioControllerService.SfxId.PIECE_MOVE)
		var rows: PackedInt32Array = (
			res.get("completed_rows", PackedInt32Array()) as PackedInt32Array
		)
		var cols: PackedInt32Array = (
			res.get("completed_cols", PackedInt32Array()) as PackedInt32Array
		)
		_board.flash_completed_lines(rows, cols)
		_set_default_info_text()

	_refresh_after_board_edit()
	if _session.status == Types.MatchStatus.WON:
		_finish_match(true)
	elif _session.status == Types.MatchStatus.LOST:
		_finish_match(false)


func _refresh_after_board_edit() -> void:
	_board.queue_redraw()
	_refresh_all_ui()
	if _session != null and not _session.is_game_over():
		if _session.has_progress():
			_persist_active_match()
		else:
			Storage.clear_saved_match(_resolve_save_manager(), _current_difficulty())


func _refresh_all_ui() -> void:
	if _hud != null:
		var diff_label: String = CoreTypes.difficulty_label(_current_difficulty())
		var mode_txt: String = "Livre"
		if _session != null and _session.rule_mode == Types.RuleMode.CHECKED:
			mode_txt = "Erros %d/%d" % [_session.mistakes, _session.max_mistakes]
		elif _session == null and _rule_mode == Types.RuleMode.CHECKED:
			mode_txt = "Erros 0/%d" % Types.DEFAULT_MAX_MISTAKES
		_hud.configure_header("Picross", "%s • %s" % [diff_label, mode_txt])

	if _timer_label != null:
		var secs: int = _session.elapsed_seconds if _session != null else 0
		_timer_label.text = CoreTypes.format_duration(secs)

	_refresh_controls_ui()


func _refresh_controls_ui() -> void:
	if not is_node_ready():
		return
	var is_fill: bool = _tool_mode == Types.ToolMode.FILL
	_fill_tool_btn.theme_type_variation = &"PrimaryButton" if is_fill else &""
	_cross_tool_btn.theme_type_variation = &"" if is_fill else &"PrimaryButton"
	var game_over: bool = _session != null and _session.is_game_over()
	var blocked: bool = _session == null or game_over
	_tool_row.visible = not game_over
	_undo_btn.visible = not game_over
	_hint_btn.visible = not game_over
	_undo_btn.disabled = blocked or not _session.can_undo()
	_hint_btn.disabled = blocked
	var show_title_btn: bool = (
		not game_over
		and _session != null
		and _session.puzzle != null
		and _session.puzzle.source == Types.PuzzleSource.CATALOG
		and _session.difficulty != CoreTypes.Difficulty.EASY
	)
	_title_hint_btn.visible = show_title_btn
	if show_title_btn:
		var already_visible: bool = _is_title_visible()
		_title_hint_btn.disabled = already_visible
		_title_hint_btn.tooltip_text = (
			"Nome já revelado" if already_visible else "Revelar nome da forma"
		)
	_result_btn.visible = game_over


func _refresh_setup_options_ui() -> void:
	if not is_node_ready():
		return
	_width_value_label.text = str(_custom_width)
	_height_value_label.text = str(_custom_height)
	var free_on: bool = _rule_mode == Types.RuleMode.FREE
	_free_mode_btn.text = "Modo Livre: %s" % ("Sim" if free_on else "Não")
	_free_mode_btn.theme_type_variation = &"PrimaryButton" if free_on else &""
	_auto_cross_btn.text = "Auto-X: %s" % ("Sim" if _auto_cross_enabled else "Não")
	_auto_cross_btn.theme_type_variation = &"PrimaryButton" if _auto_cross_enabled else &""


func _rebuild_levels_list() -> void:
	(
		LevelsList
		. populate(
			_levels_list,
			_current_difficulty(),
			_load_completed_levels(),
			_on_catalog_level_selected,
		)
	)


func _set_default_info_text() -> void:
	if _info_label == null or _session == null or _session.puzzle == null:
		return
	var reveal: bool = _board != null and _board.is_reveal_solution_mode()
	_info_label.text = HelpConfig.format_status_text(_session, _load_completed_levels(), reveal)


func _finish_match(won: bool) -> void:
	_match_timer.stop()
	Storage.clear_saved_match(_resolve_save_manager(), _current_difficulty())
	var manager: SaveManagerService = _resolve_save_manager()
	if won:
		_board.flash_victory_wave()
		if _session.puzzle != null and _session.puzzle.source == Types.PuzzleSource.CATALOG:
			Storage.record_completed_level(
				manager, _session.puzzle.id, _session.elapsed_seconds, _session.mistakes
			)
	_play_sfx(AudioControllerService.SfxId.VICTORY if won else AudioControllerService.SfxId.DEFEAT)

	var p: PuzzleScript = _session.puzzle
	var reveal_name: bool = (
		won
		or _session.difficulty == CoreTypes.Difficulty.EASY
		or _session.title_revealed
		or (p != null and Storage.load_completed_levels(manager).has(p.id))
	)
	var result: GameResult = HelpConfig.build_result(
		_session, GAME_ID, _current_difficulty(), won, reveal_name
	)
	_set_default_info_text()
	_refresh_all_ui()
	game_finished.emit(result)
	_show_result_overlay(result)


func _adjust_custom_dim(is_width: bool, delta: int) -> void:
	if is_width:
		_custom_width = clampi(_custom_width + delta, Types.MIN_DIMENSION, Types.MAX_DIMENSION)
	else:
		_custom_height = clampi(_custom_height + delta, Types.MIN_DIMENSION, Types.MAX_DIMENSION)
	_play_sfx(AudioControllerService.SfxId.UI_CLICK)
	_refresh_setup_options_ui()


func _on_generate_custom_pressed() -> void:
	_play_sfx(AudioControllerService.SfxId.UI_CLICK)
	_start_async_random_game(_custom_width, _custom_height)


func _on_catalog_level_selected(level_id: String) -> void:
	_play_sfx(AudioControllerService.SfxId.UI_CLICK)
	start_catalog_level(level_id)


func _on_toggle_free_mode_pressed() -> void:
	_play_sfx(AudioControllerService.SfxId.UI_CLICK)
	var next_mode: Types.RuleMode = (
		Types.RuleMode.CHECKED if _rule_mode == Types.RuleMode.FREE else Types.RuleMode.FREE
	)
	set_rule_mode(next_mode)


func _on_toggle_auto_cross_pressed() -> void:
	_play_sfx(AudioControllerService.SfxId.UI_CLICK)
	set_auto_cross_enabled(not _auto_cross_enabled)


func _close_setup_overlay() -> void:
	_setup_overlay.visible = false
	_play_sfx(AudioControllerService.SfxId.UI_CLICK)


func _on_match_timer_timeout() -> void:
	if _session == null or _session.is_game_over() or _is_input_blocked():
		return
	_session.elapsed_seconds += 1
	if _timer_label != null:
		_timer_label.text = CoreTypes.format_duration(_session.elapsed_seconds)


func _on_resume_continue_pressed() -> void:
	_play_sfx(AudioControllerService.SfxId.UI_CLICK)
	_resume_overlay.visible = false
	_set_default_info_text()
	_refresh_all_ui()
	_match_timer.start()


func _on_resume_new_pressed() -> void:
	_play_sfx(AudioControllerService.SfxId.UI_CLICK)
	Storage.clear_saved_match(_resolve_save_manager(), _current_difficulty())
	var diff: CoreTypes.Difficulty = _current_difficulty()
	var prev_id: String = (
		_session.puzzle.id if (_session != null and _session.puzzle != null) else ""
	)
	if not _start_drawn_catalog_level(diff, prev_id):
		var dims: Vector2i = Types.difficulty_dimensions(diff)
		_start_async_random_game(dims.x, dims.y)


func _on_hud_exit_confirmed() -> void:
	_generation_token += 1
	_match_timer.stop()
	_wait_generation_task()
	if _session != null and not _session.is_game_over():
		_persist_active_match()
	exit_requested.emit()


func _on_hud_replay_requested() -> void:
	var diff: CoreTypes.Difficulty = _current_difficulty()
	Storage.clear_saved_match(_resolve_save_manager(), diff)
	if _session != null and _session.puzzle != null:
		if (
			_session.puzzle.source == Types.PuzzleSource.CATALOG
			and _start_drawn_catalog_level(diff, _session.puzzle.id)
		):
			return
		_start_async_random_game(_session.puzzle.width, _session.puzzle.height)
		return
	var dims: Vector2i = Types.difficulty_dimensions(diff)
	_start_async_random_game(dims.x, dims.y)


func _start_drawn_catalog_level(
	diff: CoreTypes.Difficulty,
	current_id: String = "",
) -> bool:
	var manager: SaveManagerService = _resolve_save_manager()
	var seen: Dictionary = Storage.load_drawn_levels(manager, diff)
	var pick: Dictionary = Catalog.pick_random_level(diff, seen, current_id)
	var chosen: PuzzleScript = pick.get("puzzle") as PuzzleScript
	if chosen == null:
		return false
	Storage.record_drawn_level(manager, diff, chosen.id, bool(pick.get("cycle_reset", false)))
	_start_puzzle_session(chosen, 0)
	return true


func _is_input_blocked() -> bool:
	return (
		(_hud != null and _hud.is_overlay_open())
		or (_help_modal != null and _help_modal.is_open())
		or (_tour_overlay != null and _tour_overlay.is_active())
		or (
			is_node_ready()
			and (
				_resume_overlay.visible
				or _generating_overlay.visible
				or _setup_overlay.visible
				or _result_overlay.visible
			)
		)
	)


func _show_result_overlay(result: GameResult) -> void:
	if result == null or not is_node_ready():
		return
	_result_title_label.text = "%s!" % CoreTypes.outcome_label(result.outcome)
	_result_details_label.text = HelpConfig.format_result_details(result)
	_result_overlay.visible = true


func _on_reopen_result_pressed() -> void:
	_play_sfx(AudioControllerService.SfxId.UI_CLICK)
	if is_node_ready() and _session != null and _session.is_game_over():
		_result_overlay.visible = true


func _on_result_replay_pressed() -> void:
	_play_sfx(AudioControllerService.SfxId.UI_CLICK)
	_result_overlay.visible = false
	_on_hud_replay_requested()


func _is_title_visible() -> bool:
	return HelpConfig.is_title_visible(_session, _load_completed_levels())


func _visible_puzzle_title() -> String:
	return HelpConfig.visible_puzzle_title(_session, _load_completed_levels())


func _persist_active_match() -> void:
	Storage.save_active_match(_resolve_save_manager(), _session)


func _load_completed_levels() -> Dictionary:
	return Storage.load_completed_levels(_resolve_save_manager())


func _load_preferences() -> void:
	var prefs: Dictionary = Storage.load_preferences(_resolve_save_manager())
	_rule_mode = (
		Types.RuleMode.FREE if bool(prefs.get("free_mode", false)) else Types.RuleMode.CHECKED
	)
	_auto_cross_enabled = bool(prefs.get("auto_cross", true))


func _save_preferences() -> void:
	var free_on: bool = _rule_mode == Types.RuleMode.FREE
	Storage.save_preferences(_resolve_save_manager(), free_on, _auto_cross_enabled)


func _current_difficulty() -> CoreTypes.Difficulty:
	if session_config != null:
		return session_config.difficulty
	return CoreTypes.Difficulty.MEDIUM


func _current_launch_intent() -> CoreTypes.LaunchIntent:
	if session_config != null:
		return session_config.get_launch_intent()
	return CoreTypes.LaunchIntent.AUTO


func _wait_generation_task() -> void:
	if _generation_task_id != -1:
		WorkerThreadPool.wait_for_task_completion(_generation_task_id)
		_generation_task_id = -1


func _resolve_save_manager() -> SaveManagerService:
	if _save_manager != null:
		return _save_manager
	var node: Node = get_node_or_null("/root/SaveManager")
	if node is SaveManagerService:
		return node as SaveManagerService
	return null


func _play_sfx(sfx_id: AudioControllerService.SfxId) -> void:
	var node: Node = get_node_or_null("/root/AudioController")
	if node is AudioControllerService:
		(node as AudioControllerService).play_preset(sfx_id)

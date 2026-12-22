extends GameModule
## Controlador principal da partida de Sudoku (pack-ready, sem class_name).

const Types = preload("res://games/sudoku/logic/SudokuTypes.gd")
const Generator = preload("res://games/sudoku/logic/SudokuGenerator.gd")
const SessionScript = preload("res://games/sudoku/logic/SudokuSession.gd")
const BoardScript = preload("res://games/sudoku/ui/SudokuBoard.gd")
const KeypadScript = preload("res://games/sudoku/ui/SudokuKeypad.gd")

const GAME_ID: String = "sudoku"
const ICON_UNDO: Texture2D = preload("res://core/assets/icons/icon_undo.svg")
const ICON_ERASE: Texture2D = preload("res://core/assets/icons/icon_erase.svg")
const ICON_NOTES: Texture2D = preload("res://core/assets/icons/icon_notes.svg")
const ICON_HINT: Texture2D = preload("res://core/assets/icons/icon_hint.svg")
const ICON_RESTART: Texture2D = preload("res://core/assets/icons/icon_restart.svg")
const ICON_HELP: Texture2D = preload("res://core/assets/icons/icon_help.svg")
const ICON_CHEVRON_UP: Texture2D = preload("res://core/assets/icons/icon_chevron_up.svg")
const ICON_CHEVRON_DOWN: Texture2D = preload("res://core/assets/icons/icon_chevron_down.svg")

var _session: SessionScript
var _save_manager: SaveManagerService
var _selected_cell: int = -1
var _notes_mode: bool = false
var _animations_enabled: bool = true
var _skip_saved_prompt_for_test: bool = false
var _entry_started: bool = false
var _coach_active: bool = false
var _saved_before_coach: Dictionary = {}
var _timer_label: Label
var _new_game_btn: Button

var _generation_task_id: int = -1
var _generation_token: int = 0
var _generation_mutex: Mutex = Mutex.new()
var _pending_generated: Dictionary = {}

@onready var _hud: BaseGameHUD = %BaseGameHUD
@onready var _main_margin: MarginContainer = %MainMargin
@onready var _toast_anchor: MarginContainer = %ToastAnchor
@onready var _tutorial_toast: TutorialToast = %TutorialToast
@onready var _help_modal: HelpModal = %HelpModal
@onready var _confirm_modal: ConfirmModal = %ConfirmModal
@onready var _tour_overlay: GuidedTourOverlay = %GuidedTourOverlay
@onready var _board: BoardScript = %SudokuBoard
@onready var _keypad: KeypadScript = %SudokuKeypad
@onready var _generating_overlay: ColorRect = %GeneratingOverlay
@onready var _resume_overlay: ColorRect = %ResumeOverlay
@onready var _resume_details_label: Label = %ResumeDetailsLabel
@onready var _resume_continue_btn: Button = %ResumeContinueButton
@onready var _resume_new_btn: Button = %ResumeNewButton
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
	var generated: Dictionary = payload.get("generated", {}) as Dictionary
	_apply_generated_puzzle(generated)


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


func is_resume_overlay_open() -> bool:
	return _resume_overlay != null and _resume_overlay.visible


func start_new_game_sync(seed_value: int) -> void:
	_generation_token += 1
	_wait_generation_task()
	_resume_overlay.visible = false
	_generating_overlay.visible = false
	var generated: Dictionary = Generator.generate(_current_difficulty(), seed_value)
	_apply_generated_puzzle(generated)


func load_session_for_testing(custom_session: SessionScript) -> void:
	_generation_token += 1
	_wait_generation_task()
	_session = custom_session
	_selected_cell = -1
	_notes_mode = false
	if is_node_ready():
		_hud.hide_overlays()
		_resume_overlay.visible = false
		_generating_overlay.visible = false
		_board.animations_enabled = _animations_enabled
		_board.set_hint_cell(-1)
		_board.set_session(_session)
		_refresh_all_ui()
		if _session != null and not _session.is_game_over():
			_match_timer.start()
		else:
			_match_timer.stop()


func get_session() -> SessionScript:
	return _session


func get_selected_cell() -> int:
	return _selected_cell


func is_notes_mode() -> bool:
	return _notes_mode


func get_timer_text() -> String:
	return _timer_label.text if _timer_label != null else ""


func start_coach_mode() -> void:
	if _tour_overlay == null:
		return
	if not _coach_active and _session != null and _session.has_progress():
		_saved_before_coach = _session.to_dict()
	_coach_active = true
	if _hud != null and _hud.is_header_collapsed():
		_hud.set_header_collapsed(false)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.randomize()
	start_new_game_sync(maxi(1, int(rng.randi() & 0x7FFFFFFF)))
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
		var msg: String = (
			"Sudoku concluído! Parabéns!"
			if _session.is_won()
			else "Limite de erros atingido na partida guiada."
		)
		_tour_overlay.update_coach_tip(msg, false, true)
		return
	var hint: Dictionary = _session.find_coach_hint()
	if not hint.is_empty():
		_board.set_hint_cell(int(hint["cell"]))
		_tour_overlay.update_coach_tip(str(hint.get("explanation", "")), true, false)
	else:
		_tour_overlay.update_coach_tip("Continue preenchendo a grade.", false, false)


func _on_coach_apply_requested() -> void:
	if not _coach_active or _session == null or _session.is_game_over():
		return
	var hint: Dictionary = _session.find_coach_hint()
	if hint.is_empty():
		return
	_selected_cell = int(hint["cell"])
	_board.set_selected_cell(_selected_cell)
	_notes_mode = false
	press_digit(int(hint["digit"]))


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
	if _generating_overlay.visible or _resume_overlay.visible or _help_modal.is_open():
		return
	_play_sfx(AudioControllerService.SfxId.UI_CLICK)
	_confirm_modal.open_modal()


func confirm_restart() -> void:
	_play_sfx(AudioControllerService.SfxId.UI_CLICK)
	_clear_saved_match(_current_difficulty())
	_start_async_new_game()


func get_info_text() -> String:
	return _tutorial_toast.get_message_text() if _tutorial_toast != null else ""


func tap_cell(cell_index: int) -> void:
	if _session == null or _generating_overlay.visible or _resume_overlay.visible:
		return
	if cell_index < 0 or cell_index >= Types.CELLS:
		return
	_selected_cell = cell_index
	_board.set_selected_cell(_selected_cell)
	_keypad.refresh(_session, _selected_cell, _notes_mode)
	_play_sfx(AudioControllerService.SfxId.UI_CLICK)


func press_digit(digit: int) -> void:
	if _session == null or _selected_cell < 0 or _session.is_game_over():
		return
	if _generating_overlay.visible or _resume_overlay.visible:
		return

	if _notes_mode:
		if _session.toggle_note(_selected_cell, digit):
			_play_sfx(AudioControllerService.SfxId.UI_CLICK)
			_board.set_hint_cell(-1)
			_refresh_after_board_edit()
		return

	var res: Dictionary = _session.place_digit(_selected_cell, digit)
	if not bool(res.get("changed", false)):
		return

	_board.set_hint_cell(-1)
	if bool(res.get("correct", false)):
		_play_sfx(AudioControllerService.SfxId.PIECE_MOVE)
		var completed: PackedInt32Array = res.get("completed_units", PackedInt32Array())
		if not completed.is_empty():
			_board.flash_units(completed)
		_set_default_info_text()
	else:
		_play_sfx(AudioControllerService.SfxId.PIECE_HIT)
		_show_info_message(
			"Erro (%d/%d)" % [_session.mistakes, _session.max_mistakes],
		)

	_refresh_after_board_edit()
	if bool(res.get("won", false)):
		_finish_match(true)
	elif bool(res.get("lost", false)):
		_finish_match(false)


func press_undo() -> void:
	if _session == null or not _session.undo():
		return
	_play_sfx(AudioControllerService.SfxId.UI_CLICK)
	_board.set_hint_cell(-1)
	_set_default_info_text()
	_refresh_after_board_edit()


func press_erase() -> void:
	if _session == null or _selected_cell < 0:
		return
	if not _session.clear_cell(_selected_cell):
		return
	_play_sfx(AudioControllerService.SfxId.UI_CLICK)
	_board.set_hint_cell(-1)
	_set_default_info_text()
	_refresh_after_board_edit()


func toggle_notes(enabled: bool) -> void:
	if _session == null or _session.is_game_over():
		return
	_notes_mode = enabled
	_play_sfx(AudioControllerService.SfxId.UI_CLICK)
	_set_default_info_text()
	_keypad.refresh(_session, _selected_cell, _notes_mode)


func press_hint() -> void:
	if _session == null or _session.is_game_over():
		return
	var hint: Dictionary = _session.apply_hint()
	if hint.is_empty():
		return
	var cell: int = int(hint["cell"])
	_selected_cell = cell
	_board.set_selected_cell(cell)
	_board.set_hint_cell(cell)
	var completed: PackedInt32Array = hint.get("completed_units", PackedInt32Array())
	if not completed.is_empty():
		_board.flash_units(completed)
	_play_sfx(AudioControllerService.SfxId.PIECE_MOVE)
	_show_info_message(str(hint.get("explanation", "")))
	_refresh_after_board_edit()
	if bool(hint.get("won", false)):
		_finish_match(true)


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
		_board.cell_tapped.connect(tap_cell),
		_keypad.digit_pressed.connect(press_digit),
		_keypad.undo_pressed.connect(press_undo),
		_keypad.erase_pressed.connect(press_erase),
		_keypad.notes_toggled.connect(toggle_notes),
		_keypad.hint_pressed.connect(press_hint),
		_resume_continue_btn.pressed.connect(_on_resume_continue_pressed),
		_resume_new_btn.pressed.connect(_on_resume_new_pressed),
		_match_timer.timeout.connect(_on_match_timer_timeout),
	]
	for err in conns:
		if err != OK:
			push_warning("SudokuGame: falha ao conectar sinal (%d)." % err)


func _setup_hud_extras() -> void:
	_timer_label = Label.new()
	_timer_label.name = "TimerLabel"
	_timer_label.text = "00:00"
	_timer_label.add_theme_font_size_override("font_size", 32)
	_timer_label.add_theme_color_override("font_color", Color(0.14, 0.08, 0.04, 1.0))
	_hud.get_extra_slot().add_child(_timer_label)

	_new_game_btn = Button.new()
	_new_game_btn.name = "NewPuzzleButton"
	_new_game_btn.text = ""
	_new_game_btn.icon = ICON_RESTART
	_new_game_btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_new_game_btn.expand_icon = true
	_new_game_btn.tooltip_text = "Novo Sudoku"
	_new_game_btn.custom_minimum_size = Vector2(78, 84)
	_new_game_btn.focus_mode = Control.FOCUS_NONE
	var err: Error = _new_game_btn.pressed.connect(open_restart_confirmation)
	if err != OK:
		push_warning("SudokuGame: falha ao conectar botão Novo (%d)." % err)
	_hud.get_extra_slot().add_child(_new_game_btn)

	_hud.set_help_button_visible(true)
	_hud.set_header_collapsible(true)
	(
		_confirm_modal
		. configure(
			"Novo Sudoku?",
			"O progresso atual será perdido.",
			"Novo jogo",
			"Cancelar",
		)
	)
	_help_modal.set_save_manager(_save_manager)
	var sections: PackedStringArray = PackedStringArray(
		[
			(
				"OBJETIVO\nPreencha cada linha, coluna e bloco 3×3 "
				+ "com os números de 1 a 9 sem repetir."
			),
			(
				"NOTAS E DICAS\nAtive Notas para anotar candidatos pequenos "
				+ "na célula. Use Dica para revelar uma casa com explicação lógica."
			),
			"LIMITE DE ERROS\nCada partida permite até 3 erros.",
		]
	)
	_help_modal.configure(GAME_ID, "Ajuda · Sudoku", sections)
	var legend: Array[Dictionary] = [
		{
			"icon": ICON_UNDO,
			"label": "Desfazer",
			"description": "Reverte a última edição ou nota.",
		},
		{
			"icon": ICON_ERASE,
			"label": "Apagar",
			"description": "Limpa o número ou as notas da célula selecionada.",
		},
		{
			"icon": ICON_NOTES,
			"label": "Notas",
			"description": "Alterna entre preencher número e marcar candidatos.",
		},
		{
			"icon": ICON_HINT,
			"label": "Dica",
			"description": "Revela e explica a próxima dedução lógica.",
		},
		{
			"icon": ICON_RESTART,
			"label": "Novo",
			"description": "Abre confirmação para gerar outro Sudoku.",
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
				"Grade 9×9",
				"Complete cada linha, coluna e bloco 3×3 com números de 1 a 9 sem repetir.",
				_board,
			)
		),
		(
			GuidedTourStep
			. create(
				"keypad",
				"Teclado e Contagem",
				"Cada tecla mostra quantas unidades daquele número ainda faltam no tabuleiro.",
				_keypad,
			)
		),
		(
			GuidedTourStep
			. create(
				"notes",
				"Notas e Dica Explicada",
				"Use Notas para anotar candidatos. A Dica revela uma célula e explica o motivo.",
				_keypad.get_notes_button(),
			)
		),
		(
			GuidedTourStep
			. create(
				"new",
				"Novo Sudoku",
				"Toque aqui para gerar outra grade com confirmação antes de apagar o progresso.",
				_new_game_btn,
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
	if not _entry_started and _session == null:
		_begin_entry_flow()


func _begin_entry_flow() -> void:
	_entry_started = true
	_hud.hide_overlays()
	_board.animations_enabled = _animations_enabled
	var intent: CoreTypes.LaunchIntent = _current_launch_intent()
	if intent == CoreTypes.LaunchIntent.NEW_GAME:
		_clear_saved_match(_current_difficulty())
		_start_async_new_game()
		return

	if not _skip_saved_prompt_for_test or intent == CoreTypes.LaunchIntent.RESUME:
		var saved: SessionScript = _load_saved_match(_current_difficulty())
		if saved != null:
			_session = saved
			_selected_cell = -1
			_notes_mode = false
			_board.set_session(_session)
			_board.set_selected_cell(-1)
			_board.set_hint_cell(-1)
			_set_default_info_text()
			_refresh_all_ui()
			if intent == CoreTypes.LaunchIntent.RESUME:
				_resume_overlay.visible = false
				_match_timer.start()
				return
			_resume_details_label.text = (
				"%s • %s\nFaltam %d • Erros %d/%d"
				% [
					CoreTypes.difficulty_label(_current_difficulty()),
					CoreTypes.format_duration(_session.elapsed_seconds),
					_session.count_remaining_cells(),
					_session.mistakes,
					_session.max_mistakes,
				]
			)
			_resume_overlay.visible = true
			_match_timer.stop()
			return
	_start_async_new_game()


func _start_async_new_game() -> void:
	_generation_token += 1
	_wait_generation_task()
	_match_timer.stop()
	_resume_overlay.visible = false
	_hud.hide_overlays()
	_generating_overlay.visible = true

	var token: int = _generation_token
	var diff: CoreTypes.Difficulty = _current_difficulty()
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.randomize()
	var seed_val: int = int(rng.randi())
	Types.warm_up()
	_generation_task_id = WorkerThreadPool.add_task(_generate_in_worker.bind(token, diff, seed_val))
	set_process(true)


func _generate_in_worker(token: int, diff: CoreTypes.Difficulty, seed_val: int) -> void:
	var generated: Dictionary = Generator.generate(diff, seed_val)
	_generation_mutex.lock()
	_pending_generated = {
		"token": token,
		"generated": generated,
	}
	_generation_mutex.unlock()


func _apply_generated_puzzle(generated: Dictionary) -> void:
	_session = SessionScript.create_from_generated(generated)
	_selected_cell = -1
	_notes_mode = false
	_generating_overlay.visible = false
	_resume_overlay.visible = false
	_board.animations_enabled = _animations_enabled
	_board.set_selected_cell(-1)
	_board.set_hint_cell(-1)
	_board.set_session(_session)
	_set_default_info_text()
	_refresh_all_ui()
	_match_timer.start()


func _refresh_after_board_edit() -> void:
	_board.queue_redraw()
	_refresh_all_ui()
	if _session != null and not _session.is_game_over():
		if _session.has_progress():
			_persist_active_match()
		else:
			_clear_saved_match(_current_difficulty())


func _refresh_all_ui() -> void:
	if _hud != null:
		var diff_label: String = CoreTypes.difficulty_label(_current_difficulty())
		var err_text: String = (
			"%d/%d" % [_session.mistakes, _session.max_mistakes] if _session != null else "0/3"
		)
		_hud.configure_header("Sudoku", "%s • Erros %s" % [diff_label, err_text])

	if _timer_label != null:
		var secs: int = _session.elapsed_seconds if _session != null else 0
		_timer_label.text = CoreTypes.format_duration(secs)

	if _keypad != null:
		_keypad.refresh(_session, _selected_cell, _notes_mode)
	if _coach_active:
		_refresh_coach_tip()


func _set_default_info_text() -> void:
	if _tutorial_toast != null:
		_tutorial_toast.hide_toast()


func _show_info_message(message: String) -> void:
	if _tutorial_toast != null and not message.strip_edges().is_empty():
		_tutorial_toast.show_message(message, 4.5)


func _finish_match(won: bool) -> void:
	_match_timer.stop()
	if _coach_active:
		_refresh_all_ui()
		return
	_clear_saved_match(_current_difficulty())
	if won:
		_board.flash_victory_wave()
	_play_sfx(AudioControllerService.SfxId.VICTORY if won else AudioControllerService.SfxId.DEFEAT)

	var outcome: CoreTypes.MatchOutcome = (
		CoreTypes.MatchOutcome.WIN if won else CoreTypes.MatchOutcome.LOSS
	)
	var summary: PackedStringArray = PackedStringArray(
		[
			(
				"Erros: %d/%d • Dicas: %d"
				% [_session.mistakes, _session.max_mistakes, _session.hints_used]
			),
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
			"",
			maxi(1, _session.elapsed_seconds),
			{
				"mistakes": _session.mistakes,
				"hints_used": _session.hints_used,
				"seed": _session.seed_value,
			},
			true,
			summary,
		)
	)
	_refresh_all_ui()
	game_finished.emit(result)
	_hud.show_result_dialog(result)


func _on_match_timer_timeout() -> void:
	if _session == null or _session.is_game_over():
		_match_timer.stop()
		return
	if (
		_hud.is_overlay_open()
		or _resume_overlay.visible
		or _generating_overlay.visible
		or (_help_modal != null and _help_modal.is_open())
		or (_confirm_modal != null and _confirm_modal.is_open())
		or (_tour_overlay != null and _tour_overlay.is_active())
	):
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
	_clear_saved_match(_current_difficulty())
	_start_async_new_game()


func _on_new_game_button_pressed() -> void:
	open_restart_confirmation()


func _on_hud_exit_confirmed() -> void:
	_generation_token += 1
	_match_timer.stop()
	_wait_generation_task()
	if _session != null and not _session.is_game_over():
		_persist_active_match()
	exit_requested.emit()


func _on_hud_replay_requested() -> void:
	_start_async_new_game()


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
		"Faltam %d • Erros %d/%d"
		% [_session.count_remaining_cells(), _session.mistakes, _session.max_mistakes]
	)
	matches[CoreTypes.difficulty_to_key(_session.difficulty)] = payload
	data["active_matches"] = matches
	var err: Error = manager.set_game_custom_data(GAME_ID, data)
	if err != OK:
		push_warning("SudokuGame: falha ao salvar partida (%d)." % err)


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
			push_warning("SudokuGame: falha ao limpar save (%d)." % err)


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

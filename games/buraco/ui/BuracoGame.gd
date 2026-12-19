extends GameModule
## Controlador principal da partida de Buraco (pack-ready, sem class_name).

const Types = preload("res://games/buraco/logic/BuracoTypes.gd")
const StateScript = preload("res://games/buraco/logic/BuracoState.gd")
const Rules = preload("res://games/buraco/logic/BuracoRules.gd")
const AI = preload("res://games/buraco/logic/BuracoAI.gd")
const SessionScript = preload("res://games/buraco/logic/BuracoSession.gd")
const BoardScript = preload("res://games/buraco/ui/BuracoBoard.gd")

const GAME_ID: String = Types.GAME_ID
const DEFAULT_INFO: String = "Toque no monte ou no lixo para comprar."

var _session: SessionScript
var _save_manager: SaveManagerService
var _animations_enabled: bool = true
var _skip_saved_prompt_for_test: bool = false
var _entry_started: bool = false
var _ai_busy: bool = false
var _preferred_variant: Types.Variant = Types.Variant.OPEN
var _timer_label: Label

@onready var _hud: BaseGameHUD = %BaseGameHUD
@onready var _board: BoardScript = %BuracoBoard
@onready var _player_score_label: Label = %PlayerScoreLabel
@onready var _ai_score_label: Label = %AiScoreLabel
@onready var _variant_button: Button = %VariantButton
@onready var _info_label: Label = %InfoLabel
@onready var _meld_button: Button = %MeldButton
@onready var _extend_button: Button = %ExtendButton
@onready var _discard_button: Button = %DiscardButton
@onready var _hint_button: Button = %HintButton
@onready var _sort_button: Button = %SortButton
@onready var _undo_button: Button = %UndoButton
@onready var _resume_overlay: ColorRect = %ResumeOverlay
@onready var _resume_details_label: Label = %ResumeDetailsLabel
@onready var _resume_continue_btn: Button = %ResumeContinueButton
@onready var _resume_new_btn: Button = %ResumeNewButton
@onready var _match_timer: Timer = %MatchTimer
@onready var _ai_timer: Timer = %AiTimer


func _ready() -> void:
	_setup_hud_extras()
	_connect_signals()
	if _session == null:
		if session_config != null:
			_begin_entry_flow()
		else:
			call_deferred("_ensure_started")


func _exit_tree() -> void:
	if _ai_timer != null:
		_ai_timer.stop()
	if _session != null and not _session.is_game_over():
		_persist_active_match()


func _notification(what: int) -> void:
	if (
		(what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT)
		and _session != null
		and not _session.is_game_over()
	):
		_persist_active_match()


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


func start_new_game(custom_seed: int = -1, variant_override: int = -1) -> void:
	_entry_started = true
	_ai_busy = false
	if _ai_timer != null:
		_ai_timer.stop()
	if variant_override >= 0:
		_preferred_variant = variant_override as Types.Variant
	var chosen_seed: int = custom_seed if custom_seed >= 0 else _next_random_seed()
	_session = SessionScript.create(_current_difficulty(), _preferred_variant, chosen_seed, 0)
	if is_node_ready():
		_hud.hide_overlays()
		_resume_overlay.visible = false
		_board.animations_enabled = _animations_enabled
		_board.set_session(_session)
		_set_info_text(DEFAULT_INFO)
		_refresh_all_ui()
		_match_timer.start()


func load_session_for_testing(custom_session: SessionScript) -> void:
	_entry_started = true
	_ai_busy = false
	if _ai_timer != null:
		_ai_timer.stop()
	_session = custom_session
	if _session != null and _session.state != null:
		_preferred_variant = _session.state.variant
	if is_node_ready():
		_hud.hide_overlays()
		_resume_overlay.visible = false
		_board.animations_enabled = _animations_enabled
		_board.set_session(_session)
		_set_info_text(DEFAULT_INFO)
		_refresh_all_ui()
		if _session != null and not _session.is_game_over():
			_match_timer.start()
		else:
			_match_timer.stop()


func get_session() -> SessionScript:
	return _session


func press_draw_stock() -> bool:
	if _session == null or _ai_busy or not _session.is_player_turn():
		return false
	var card: int = _session.draw_from_stock()
	if card < 0:
		_set_info_text("Não é possível comprar do monte agora.")
		return false
	_play_sfx(AudioControllerService.SfxId.PIECE_MOVE)
	_board.clear_hint()
	_set_info_text("Comprou %s. Baixe jogos ou descarte." % Types.card_label(card))
	_after_player_mutation()
	return true


func press_draw_discard() -> bool:
	if _session == null or _ai_busy or not _session.is_player_turn():
		return false
	var taken: PackedInt32Array = _session.draw_from_discard()
	if taken.is_empty():
		if _session.state.variant == Types.Variant.CLOSED:
			_set_info_text("No Fechado, é preciso encaixar ou baixar a carta do topo do lixo.")
		else:
			_set_info_text("O lixo está vazio.")
		return false
	_play_sfx(AudioControllerService.SfxId.PIECE_MOVE, 1.08)
	_board.clear_hint()
	if _session.state.must_justify_discard:
		var top_txt: String = Types.card_label(_session.state.drew_from_discard_card)
		_set_info_text("Baixe ou encaixe %s para justificar o lixo." % top_txt)
	else:
		_set_info_text("Comprou %d carta(s) do lixo." % taken.size())
	_after_player_mutation()
	return true


func press_create_meld() -> bool:
	if _session == null or _ai_busy or not _session.is_player_turn():
		return false
	var selected: PackedInt32Array = _board.get_selected_cards()
	if not _session.create_meld(selected):
		_set_info_text("Selecione 3+ cartas válidas do mesmo naipe (até 1 coringa 2).")
		return false
	_play_sfx(AudioControllerService.SfxId.PIECE_HIT)
	_board.clear_selection()
	_board.clear_hint()
	_set_info_text("Jogo baixado na mesa!")
	_after_player_mutation()
	return true


func press_extend_meld(meld_index: int = -1) -> bool:
	if _session == null or _ai_busy or not _session.is_player_turn():
		return false
	var selected: PackedInt32Array = _board.get_selected_cards()
	if selected.is_empty():
		_set_info_text("Selecione ao menos 1 carta para encaixar.")
		return false
	var target: int = meld_index
	if target < 0:
		target = _find_first_fitting_meld(selected)
	if target < 0 or not _session.extend_meld(target, selected):
		_set_info_text("As cartas selecionadas não encaixam nesse jogo.")
		return false
	_play_sfx(AudioControllerService.SfxId.PIECE_HIT, 1.08)
	_board.clear_selection()
	_board.clear_hint()
	_set_info_text("Carta(s) encaixada(s)!")
	_after_player_mutation()
	return true


func press_discard() -> bool:
	if _session == null or _ai_busy or not _session.is_player_turn():
		return false
	var selected: PackedInt32Array = _board.get_selected_cards()
	if selected.size() != 1:
		_set_info_text("Selecione exatamente 1 carta para descartar.")
		return false
	var card: int = selected[0]
	if not _session.discard_card(card):
		if _session.state.must_justify_discard:
			_set_info_text("Justifique primeiro a carta do lixo antes de descartar.")
		else:
			_set_info_text("Você precisa de 1 canastra limpa para bater após o morto.")
		return false
	_play_sfx(AudioControllerService.SfxId.PIECE_MOVE, 0.92)
	_board.clear_selection()
	_board.clear_hint()
	_set_info_text("Você descartou %s." % Types.card_label(card))
	_after_player_mutation()
	return true


func press_hint() -> void:
	if _session == null or _ai_busy:
		return
	var hint: Dictionary = _session.get_hint()
	_set_info_text(str(hint.get("message", "")))
	if hint.has("cards"):
		_board.set_hint_cards(hint["cards"] as PackedInt32Array)
	else:
		_board.clear_hint()


func press_undo() -> void:
	if _session == null or _ai_busy:
		return
	if _session.undo():
		_play_sfx(AudioControllerService.SfxId.UI_CLICK)
		_board.clear_selection()
		_board.clear_hint()
		_set_info_text("Jogada desfeita.")
		_refresh_all_ui()


func press_sort() -> void:
	if _session == null:
		return
	var mode: Types.SortMode = _session.toggle_sort_mode()
	_play_sfx(AudioControllerService.SfxId.UI_CLICK)
	_sort_button.text = "Ordem: Valor" if mode == Types.SortMode.BY_RANK else "Ordem: Naipe"
	_board.queue_redraw()


func _after_player_mutation() -> void:
	_board.prune_selection()
	_refresh_all_ui()
	if _session.is_game_over():
		_on_game_finished()
		return
	_persist_active_match()
	if not _session.is_player_turn():
		_start_ai_turn()


func _start_ai_turn() -> void:
	if _session == null or _session.is_game_over() or _session.is_player_turn():
		return
	_ai_busy = true
	_refresh_buttons()
	if _animations_enabled and _ai_timer != null:
		_ai_timer.start()
	else:
		while _session != null and not _session.is_game_over() and not _session.is_player_turn():
			_execute_one_ai_step()
		_ai_busy = false
		_refresh_all_ui()
		if _session != null and _session.is_game_over():
			_on_game_finished()


func _on_ai_timer_timeout() -> void:
	if _session == null or _session.is_game_over() or _session.is_player_turn():
		_ai_busy = false
		_ai_timer.stop()
		_refresh_all_ui()
		if _session != null and _session.is_game_over():
			_on_game_finished()
		return
	_execute_one_ai_step()
	_refresh_all_ui()
	if _session.is_game_over():
		_ai_busy = false
		_ai_timer.stop()
		_on_game_finished()
	elif _session.is_player_turn():
		_ai_busy = false
		_ai_timer.stop()
		_persist_active_match()


func _execute_one_ai_step() -> void:
	var act: Dictionary = _session.step_ai_action()
	var t: String = str(act.get("type", AI.ACTION_NONE))
	if t == AI.ACTION_DRAW_DISCARD:
		_play_sfx(AudioControllerService.SfxId.PIECE_MOVE, 1.05)
		_set_info_text("IA comprou %d carta(s) do lixo." % int(act.get("count", 0)))
	elif t == AI.ACTION_DRAW_STOCK:
		_play_sfx(AudioControllerService.SfxId.PIECE_MOVE, 0.96)
		_set_info_text("IA comprou do monte.")
	elif t == AI.ACTION_CREATE_MELD:
		_play_sfx(AudioControllerService.SfxId.PIECE_HIT, 0.94)
		_set_info_text("IA baixou um novo jogo.")
	elif t == AI.ACTION_EXTEND_MELD:
		_play_sfx(AudioControllerService.SfxId.PIECE_HIT, 1.02)
		_set_info_text("IA encaixou carta em um jogo.")
	elif t == AI.ACTION_DISCARD:
		_play_sfx(AudioControllerService.SfxId.PIECE_MOVE, 0.88)
		_set_info_text("IA descartou %s. Sua vez!" % Types.card_label(int(act.get("card", -1))))


func _on_variant_button_pressed() -> void:
	_preferred_variant = (
		Types.Variant.CLOSED if _preferred_variant == Types.Variant.OPEN else Types.Variant.OPEN
	)
	_play_sfx(AudioControllerService.SfxId.UI_CLICK)
	_clear_saved_match()
	start_new_game()


func _setup_hud_extras() -> void:
	var diff_label: String = CoreTypes.difficulty_label(_current_difficulty())
	_hud.configure_header("Buraco", "Contra IA · %s" % diff_label)
	var extra: HBoxContainer = _hud.get_extra_slot()
	_timer_label = Label.new()
	_timer_label.text = "00:00"
	_timer_label.add_theme_font_size_override("font_size", 28)
	_timer_label.add_theme_color_override("font_color", Color(0.98, 0.92, 0.78, 1.0))
	extra.add_child(_timer_label)


func _connect_signals() -> void:
	var errs: Array[Error] = [
		_hud.exit_confirmed.connect(_on_exit_confirmed),
		_hud.replay_requested.connect(_on_replay_requested),
		_board.stock_tapped.connect(press_draw_stock),
		_board.discard_pile_tapped.connect(press_draw_discard),
		_board.meld_tapped.connect(press_extend_meld),
		_board.selection_changed.connect(_on_selection_changed),
		_meld_button.pressed.connect(press_create_meld),
		_extend_button.pressed.connect(press_extend_meld),
		_discard_button.pressed.connect(press_discard),
		_hint_button.pressed.connect(press_hint),
		_sort_button.pressed.connect(press_sort),
		_undo_button.pressed.connect(press_undo),
		_variant_button.pressed.connect(_on_variant_button_pressed),
		_match_timer.timeout.connect(_on_match_timer_timeout),
		_ai_timer.timeout.connect(_on_ai_timer_timeout),
		_resume_continue_btn.pressed.connect(_on_resume_continue),
		_resume_new_btn.pressed.connect(_on_resume_new),
	]
	for err in errs:
		if err != OK:
			push_warning("BuracoGame: falha ao conectar sinal (%d)." % err)


func _begin_entry_flow() -> void:
	var intent: CoreTypes.LaunchIntent = (
		session_config.get_launch_intent()
		if session_config != null
		else CoreTypes.LaunchIntent.AUTO
	)
	var saved: Dictionary = _load_saved_match()
	if intent == CoreTypes.LaunchIntent.NEW_GAME or saved.is_empty():
		start_new_game()
		return
	if intent == CoreTypes.LaunchIntent.RESUME or _skip_saved_prompt_for_test:
		_resume_from_dict(saved)
		return
	_show_resume_prompt(saved)


func _ensure_started() -> void:
	if not _entry_started:
		_begin_entry_flow()


func _show_resume_prompt(saved: Dictionary) -> void:
	_entry_started = true
	_resume_details_label.text = str(saved.get("hub_summary", "Partida salva"))
	_resume_overlay.visible = true


func _on_resume_continue() -> void:
	var saved: Dictionary = _load_saved_match()
	if saved.is_empty():
		start_new_game()
		return
	_resume_from_dict(saved)


func _on_resume_new() -> void:
	_clear_saved_match()
	start_new_game()


func _resume_from_dict(saved: Dictionary) -> void:
	var loaded: SessionScript = SessionScript.from_dict(saved)
	if loaded == null or loaded.is_game_over() or not loaded.has_progress():
		_clear_saved_match()
		start_new_game()
		return
	_session = loaded
	_preferred_variant = _session.state.variant
	_entry_started = true
	_resume_overlay.visible = false
	_hud.hide_overlays()
	_board.animations_enabled = _animations_enabled
	_board.set_session(_session)
	_set_info_text("Partida retomada.")
	_refresh_all_ui()
	if not _session.is_game_over():
		_match_timer.start()
		if not _session.is_player_turn():
			_start_ai_turn()


func _on_selection_changed(_selected: PackedInt32Array) -> void:
	_refresh_buttons()


func _refresh_all_ui() -> void:
	if _session == null or _session.state == null:
		return
	var p_pts: int = int(_session.get_score_breakdown(Types.Seat.PLAYER)["total"])
	var ai_pts: int = int(_session.get_score_breakdown(Types.Seat.AI)["total"])
	_player_score_label.text = str(p_pts)
	_ai_score_label.text = str(ai_pts)
	_variant_button.text = "Modo: %s" % Types.variant_label(_session.state.variant)
	_timer_label.text = CoreTypes.format_duration(_session.state.elapsed_seconds)
	var diff_label: String = CoreTypes.difficulty_label(_session.difficulty)
	_hud.configure_header(
		"Buraco (%s)" % Types.variant_label(_session.state.variant), "Contra IA · %s" % diff_label
	)
	_refresh_buttons()
	_board.queue_redraw()


func _refresh_buttons() -> void:
	var my_turn: bool = _session != null and _session.is_player_turn() and not _ai_busy
	var in_play: bool = my_turn and _session.state.phase == Types.Phase.PLAY
	var sel: PackedInt32Array = _board.get_selected_cards()
	_meld_button.disabled = not (
		in_play
		and sel.size() >= Types.MIN_MELD_SIZE
		and Rules.can_create_meld(_session.state, Types.Seat.PLAYER, sel)
	)
	_extend_button.disabled = not (
		in_play and not sel.is_empty() and _find_first_fitting_meld(sel) >= 0
	)
	_discard_button.disabled = not (
		in_play and sel.size() == 1 and Rules.can_discard(_session.state, Types.Seat.PLAYER, sel[0])
	)
	_hint_button.disabled = not my_turn
	_undo_button.disabled = not (my_turn and _session.can_undo())


func _find_first_fitting_meld(selected: PackedInt32Array) -> int:
	if _session == null:
		return -1
	for i in range(_session.state.melds.size()):
		if Rules.can_extend_meld(_session.state, Types.Seat.PLAYER, i, selected):
			return i
	return -1


func _on_game_finished() -> void:
	_match_timer.stop()
	_clear_saved_match()
	var p_break: Dictionary = _session.get_score_breakdown(Types.Seat.PLAYER)
	var ai_break: Dictionary = _session.get_score_breakdown(Types.Seat.AI)
	var p_total: int = int(p_break["total"])
	var ai_total: int = int(ai_break["total"])

	var outcome: CoreTypes.MatchOutcome = CoreTypes.MatchOutcome.DRAW
	var winner: String = "Empate"
	if p_total > ai_total:
		outcome = CoreTypes.MatchOutcome.WIN
		winner = "Você"
		_play_sfx(AudioControllerService.SfxId.VICTORY)
	elif ai_total > p_total:
		outcome = CoreTypes.MatchOutcome.LOSS
		winner = "IA"
		_play_sfx(AudioControllerService.SfxId.DEFEAT)

	var lines: PackedStringArray = PackedStringArray(
		[
			"Modo: Buraco %s" % Types.variant_label(_session.state.variant),
			(
				"Você: %d pts (%d limpa, %d suja)"
				% [p_total, int(p_break["clean_canastas"]), int(p_break["dirty_canastas"])]
			),
			(
				"IA: %d pts (%d limpa, %d suja)"
				% [ai_total, int(ai_break["clean_canastas"]), int(ai_break["dirty_canastas"])]
			),
		]
	)
	var details: Dictionary = {
		"variant": Types.variant_to_key(_session.state.variant),
		"player_score": p_total,
		"ai_score": ai_total,
	}
	var result: GameResult = (
		GameResult
		. create(
			GAME_ID,
			CoreTypes.GameMode.VS_AI,
			outcome,
			_session.difficulty,
			winner,
			1,
			"%d × %d" % [p_total, ai_total],
			_session.state.elapsed_seconds,
			details,
			false,
			lines,
		)
	)
	_hud.show_result_dialog(result)
	game_finished.emit(result)


func _on_match_timer_timeout() -> void:
	if _session != null and not _session.is_game_over() and not _resume_overlay.visible:
		_session.state.elapsed_seconds += 1
		_timer_label.text = CoreTypes.format_duration(_session.state.elapsed_seconds)


func _on_exit_confirmed() -> void:
	if _session != null and not _session.is_game_over():
		_persist_active_match()
	exit_requested.emit()


func _on_replay_requested() -> void:
	start_new_game()


func _set_info_text(text: String) -> void:
	if _info_label != null:
		_info_label.text = text


func _current_difficulty() -> CoreTypes.Difficulty:
	return session_config.difficulty if session_config != null else CoreTypes.Difficulty.MEDIUM


func _next_random_seed() -> int:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.randomize()
	return rng.randi_range(1, 2147483000)


func _resolve_save_manager() -> SaveManagerService:
	if _save_manager != null:
		return _save_manager
	var node: Node = get_node_or_null("/root/SaveManager")
	return node as SaveManagerService if node is SaveManagerService else null


func _persist_active_match() -> void:
	var manager: SaveManagerService = _resolve_save_manager()
	if (
		manager == null
		or _session == null
		or _session.is_game_over()
		or not _session.has_progress()
	):
		return
	var diff_key: String = CoreTypes.difficulty_to_key(_session.difficulty)
	var custom: Dictionary = manager.get_game_custom_data(GAME_ID)
	var active: Dictionary = custom.get("active_matches", {}) as Dictionary
	var entry: Dictionary = _session.to_dict()
	entry["mode"] = CoreTypes.game_mode_to_key(CoreTypes.GameMode.VS_AI)
	entry["saved_at"] = int(Time.get_unix_time_from_system())
	active[diff_key] = entry
	custom["active_matches"] = active
	var err: Error = manager.set_game_custom_data(GAME_ID, custom)
	if err != OK:
		push_warning("BuracoGame: falha ao salvar partida (%d)." % err)


func _load_saved_match() -> Dictionary:
	var manager: SaveManagerService = _resolve_save_manager()
	if manager == null:
		return {}
	var diff_key: String = CoreTypes.difficulty_to_key(_current_difficulty())
	var custom: Dictionary = manager.get_game_custom_data(GAME_ID)
	var active: Dictionary = custom.get("active_matches", {}) as Dictionary
	var entry: Variant = active.get(diff_key, {})
	if not entry is Dictionary or (entry as Dictionary).is_empty():
		return {}
	var loaded: SessionScript = SessionScript.from_dict(entry as Dictionary)
	if loaded == null or loaded.is_game_over() or not loaded.has_progress():
		_clear_saved_match()
		return {}
	return entry as Dictionary


func _clear_saved_match() -> void:
	var manager: SaveManagerService = _resolve_save_manager()
	if manager == null:
		return
	var diff_key: String = CoreTypes.difficulty_to_key(_current_difficulty())
	var custom: Dictionary = manager.get_game_custom_data(GAME_ID)
	var active: Dictionary = custom.get("active_matches", {}) as Dictionary
	if active.has(diff_key):
		active.erase(diff_key)
		custom["active_matches"] = active
		var err: Error = manager.set_game_custom_data(GAME_ID, custom)
		if err != OK:
			push_warning("BuracoGame: falha ao limpar partida salva (%d)." % err)


func _play_sfx(sfx_id: AudioControllerService.SfxId, pitch: float = 1.0) -> void:
	var node: Node = get_node_or_null("/root/AudioController")
	if node is AudioControllerService:
		(node as AudioControllerService).play_preset(sfx_id, pitch)

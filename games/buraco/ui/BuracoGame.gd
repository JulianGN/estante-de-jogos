extends GameModule
## Controlador principal da partida de Buraco (pack-ready, sem class_name).

const Types = preload("res://games/buraco/logic/BuracoTypes.gd")
const StateScript = preload("res://games/buraco/logic/BuracoState.gd")
const Rules = preload("res://games/buraco/logic/BuracoRules.gd")
const AI = preload("res://games/buraco/logic/BuracoAI.gd")
const SessionScript = preload("res://games/buraco/logic/BuracoSession.gd")
const BoardScript = preload("res://games/buraco/ui/BuracoBoard.gd")
const BuracoHelp = preload("res://games/buraco/ui/BuracoHelp.gd")

const ICON_OPEN: Texture2D = preload("res://games/buraco/assets/icons/icon_open.svg")
const ICON_CLOSED: Texture2D = preload("res://games/buraco/assets/icons/icon_closed.svg")

const GAME_ID: String = Types.GAME_ID
const TOP_MARGIN_EXPANDED: int = 166
const TOP_MARGIN_COLLAPSED: int = 16
const BOTTOM_MARGIN_EXPANDED: int = 16
const BOTTOM_MARGIN_COLLAPSED: int = 72

var _session: SessionScript
var _save_manager: SaveManagerService
var _animations_enabled: bool = true
var _skip_saved_prompt_for_test: bool = false
var _entry_started: bool = false
var _ai_busy: bool = false
var _footer_collapsed: bool = false
var _preferred_variant: Types.Variant = Types.Variant.OPEN
var _coach_active: bool = false
var _saved_before_coach: Dictionary = {}
var _coach_tip: Dictionary = {}
var _timer_label: Label

@onready var _main_margin: MarginContainer = %MainMargin
@onready var _stats_row: HBoxContainer = %StatsRow
@onready var _actions_dock: VBoxContainer = %ActionsDock
@onready var _hud: BaseGameHUD = %BaseGameHUD
@onready var _help_modal: HelpModal = %HelpModal
@onready var _tour_overlay: GuidedTourOverlay = %GuidedTourOverlay
@onready var _toast: TutorialToast = %TutorialToast
@onready var _board: BoardScript = %BuracoBoard
@onready var _player_score_label: Label = %PlayerScoreLabel
@onready var _ai_score_label: Label = %AiScoreLabel
@onready var _variant_icon: TextureRect = %VariantIcon
@onready var _new_game_button: Button = %NewGameButton
@onready var _new_game_overlay: ColorRect = %NewGameOverlay
@onready var _new_open_button: Button = %NewOpenButton
@onready var _new_closed_button: Button = %NewClosedButton
@onready var _cancel_new_game_button: Button = %CancelNewGameButton
@onready var _meld_button: Button = %MeldButton
@onready var _extend_button: Button = %ExtendButton
@onready var _discard_button: Button = %DiscardButton
@onready var _hint_button: Button = %HintButton
@onready var _sort_button: Button = %SortButton
@onready var _undo_button: Button = %UndoButton
@onready var _footer_help_button: Button = %FooterHelpButton
@onready var _collapse_footer_button: Button = %CollapseFooterButton
@onready var _expand_footer_button: Button = %ExpandFooterButton
@onready var _resume_overlay: ColorRect = %ResumeOverlay
@onready var _resume_details_label: Label = %ResumeDetailsLabel
@onready var _resume_continue_btn: Button = %ResumeContinueButton
@onready var _resume_new_btn: Button = %ResumeNewButton
@onready var _match_timer: Timer = %MatchTimer
@onready var _ai_timer: Timer = %AiTimer


func _ready() -> void:
	_setup_hud_and_help()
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
	if _tour_overlay != null and _tour_overlay.handle_back_request():
		return true
	if _new_game_overlay != null and _new_game_overlay.visible:
		_new_game_overlay.visible = false
		return true
	if _help_modal != null and _help_modal.handle_back_request():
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
		_new_game_overlay.visible = false
		_board.animations_enabled = _animations_enabled
		_board.set_session(_session)
		_refresh_all_ui()
		_show_tutorial_step()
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
		_new_game_overlay.visible = false
		_board.animations_enabled = _animations_enabled
		_board.set_session(_session)
		_refresh_all_ui()
		if _session != null and not _session.is_game_over():
			_match_timer.start()
		else:
			_match_timer.stop()


func get_session() -> SessionScript:
	return _session


func start_coach_mode() -> void:
	if _tour_overlay == null:
		return
	if not _coach_active and _session != null and _session.state != null:
		_saved_before_coach = _session.to_dict()
	_coach_active = true
	if _hud != null and _hud.is_header_collapsed():
		_hud.set_header_collapsed(false)
	set_footer_collapsed(false)
	start_new_game(-1, int(_preferred_variant))
	_tour_overlay.start_coach("Iniciando guia ao vivo...", false)
	_refresh_coach_tip()


func _on_coach_exited(_completed: bool) -> void:
	_coach_active = false
	_coach_tip = {}
	if not _saved_before_coach.is_empty():
		var restored: SessionScript = SessionScript.from_dict(_saved_before_coach)
		_saved_before_coach = {}
		if restored != null:
			_session = restored
			_preferred_variant = _session.state.variant
			_board.set_session(_session)
			_refresh_all_ui()
			if not _session.is_game_over():
				_match_timer.start()
				if not _session.is_player_turn():
					_start_ai_turn()
			return
	_saved_before_coach = {}
	_refresh_all_ui()


func _refresh_coach_tip() -> void:
	if not _coach_active or _tour_overlay == null or not _tour_overlay.is_coach_active():
		return
	if _session == null or _session.state == null:
		return
	if _session.is_game_over():
		var p_pts: int = int(_session.get_score_breakdown(Types.Seat.PLAYER)["total"])
		var ai_pts: int = int(_session.get_score_breakdown(Types.Seat.AI)["total"])
		(
			_tour_overlay
			. update_coach_tip(
				"Mão finalizada! Você %d × %d IA." % [p_pts, ai_pts],
				false,
				true,
			)
		)
		return
	if not _session.is_player_turn() or _ai_busy:
		_coach_tip = {}
		_tour_overlay.update_coach_tip("Aguarde a jogada da IA.", false, false)
		return
	_coach_tip = _session.get_hint()
	var can_apply: bool = str(_coach_tip.get("type", "")) != ""
	(
		_tour_overlay
		. update_coach_tip(
			str(_coach_tip.get("message", "Escolha sua próxima jogada.")),
			can_apply,
			false,
		)
	)


func _on_coach_apply_requested() -> void:
	if not _coach_active or _session == null or not _session.is_player_turn() or _ai_busy:
		return
	if _coach_tip.is_empty():
		_coach_tip = _session.get_hint()
	var act: String = str(_coach_tip.get("type", ""))
	if act == AI.ACTION_DRAW_STOCK:
		_consume_bool(press_draw_stock())
	elif act == AI.ACTION_DRAW_DISCARD:
		_consume_bool(press_draw_discard())
	elif act == AI.ACTION_CREATE_MELD:
		_board.set_selected_cards(_coach_tip.get("cards", PackedInt32Array()) as PackedInt32Array)
		_consume_bool(press_create_meld())
	elif act == AI.ACTION_EXTEND_MELD:
		_board.set_selected_cards(_coach_tip.get("cards", PackedInt32Array()) as PackedInt32Array)
		_consume_bool(press_extend_meld(int(_coach_tip.get("meld_index", -1))))
	elif act == AI.ACTION_DISCARD:
		_board.set_selected_cards(_coach_tip.get("cards", PackedInt32Array()) as PackedInt32Array)
		_consume_bool(press_discard())


func _consume_bool(_value: bool) -> void:
	pass


func start_guided_tour() -> bool:
	if _tour_overlay == null:
		return false
	if _hud != null and _hud.is_header_collapsed():
		_hud.set_header_collapsed(false)
	set_footer_collapsed(false)
	return _tour_overlay.start_tour()


func open_help() -> void:
	if _help_modal != null:
		_help_modal.open_modal()


func open_new_game_dialog() -> void:
	if _new_game_overlay != null:
		_new_game_overlay.visible = true


func is_new_game_dialog_open() -> bool:
	return _new_game_overlay != null and _new_game_overlay.visible


func start_new_game_with_variant(variant: Types.Variant) -> void:
	if _new_game_overlay != null:
		_new_game_overlay.visible = false
	_clear_saved_match()
	_play_sfx(AudioControllerService.SfxId.UI_CLICK)
	start_new_game(-1, int(variant))


func set_footer_collapsed(collapsed: bool) -> void:
	_footer_collapsed = collapsed
	if is_node_ready():
		_actions_dock.visible = not _footer_collapsed
		_expand_footer_button.visible = _footer_collapsed
		(
			_main_margin
			. add_theme_constant_override(
				"margin_bottom",
				BOTTOM_MARGIN_COLLAPSED if _footer_collapsed else BOTTOM_MARGIN_EXPANDED,
			)
		)
		_board.queue_redraw()


func is_footer_collapsed() -> bool:
	return _footer_collapsed


func press_draw_stock() -> bool:
	if _session == null or _ai_busy or not _session.is_player_turn():
		return false
	var card: int = _session.draw_from_stock()
	if card < 0:
		_show_toast("Não é possível comprar agora.", 3.0)
		return false
	_play_sfx(AudioControllerService.SfxId.PIECE_MOVE)
	_board.clear_hint()
	_after_player_mutation()
	return true


func press_draw_discard() -> bool:
	if _session == null or _ai_busy or not _session.is_player_turn():
		return false
	var taken: PackedInt32Array = _session.draw_from_discard()
	if taken.is_empty():
		if _session.state.variant == Types.Variant.CLOSED:
			_show_toast("No Fechado, encaixe ou baixe o topo do lixo.", 4.0)
		return false
	_play_sfx(AudioControllerService.SfxId.PIECE_MOVE, 1.08)
	_board.clear_hint()
	if _session.state.must_justify_discard:
		var top_txt: String = Types.card_label(_session.state.drew_from_discard_card)
		_show_toast("Justifique %s em um jogo." % top_txt, 4.5, "justify")
	_after_player_mutation()
	return true


func press_create_meld() -> bool:
	if _session == null or _ai_busy or not _session.is_player_turn():
		return false
	var selected: PackedInt32Array = _board.get_selected_cards()
	if not _session.create_meld(selected):
		_show_toast("Selecione 3+ cartas do mesmo naipe.", 3.5)
		return false
	_play_sfx(AudioControllerService.SfxId.PIECE_HIT)
	_board.clear_selection()
	_board.clear_hint()
	_after_player_mutation()
	return true


func press_extend_meld(meld_index: int = -1) -> bool:
	if _session == null or _ai_busy or not _session.is_player_turn():
		return false
	var selected: PackedInt32Array = _board.get_selected_cards()
	if selected.is_empty():
		_show_toast("Selecione ao menos 1 carta.", 3.0)
		return false
	var target: int = meld_index
	if target < 0:
		target = _find_first_fitting_meld(selected)
	if target < 0 or not _session.extend_meld(target, selected):
		_show_toast("Não encaixa nesse jogo.", 3.0)
		return false
	_play_sfx(AudioControllerService.SfxId.PIECE_HIT, 1.08)
	_board.clear_selection()
	_board.clear_hint()
	_after_player_mutation()
	return true


func press_discard() -> bool:
	if _session == null or _ai_busy or not _session.is_player_turn():
		return false
	var selected: PackedInt32Array = _board.get_selected_cards()
	if selected.size() != 1:
		_show_toast("Selecione 1 carta para descartar.", 3.0)
		return false
	var card: int = selected[0]
	if not _session.discard_card(card):
		if _session.state.must_justify_discard:
			_show_toast("Justifique primeiro a carta do lixo.", 4.0)
		else:
			_show_toast("Precisa de 1 canastra limpa para bater.", 4.0)
		return false
	_play_sfx(AudioControllerService.SfxId.PIECE_MOVE, 0.92)
	_board.clear_selection()
	_board.clear_hint()
	_after_player_mutation()
	return true


func press_hint() -> void:
	if _session == null or _ai_busy:
		return
	var hint: Dictionary = _session.get_hint()
	_show_toast(str(hint.get("message", "")), 4.5)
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
		_refresh_all_ui()


func press_sort() -> void:
	if _session == null:
		return
	var mode: Types.SortMode = _session.toggle_sort_mode()
	_play_sfx(AudioControllerService.SfxId.UI_CLICK)
	_show_toast("Ordem: Valor" if mode == Types.SortMode.BY_RANK else "Ordem: Naipe", 2.0)
	_board.queue_redraw()


func _after_player_mutation() -> void:
	_board.prune_selection()
	_refresh_all_ui()
	if _session.is_game_over():
		_on_game_finished()
		return
	_persist_active_match()
	if _session.is_player_turn():
		_show_tutorial_step()
	else:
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
		_show_tutorial_step()


func _execute_one_ai_step() -> void:
	var act: Dictionary = _session.step_ai_action()
	var t: String = str(act.get("type", AI.ACTION_NONE))
	if t == AI.ACTION_DRAW_DISCARD:
		_play_sfx(AudioControllerService.SfxId.PIECE_MOVE, 1.05)
	elif t == AI.ACTION_DRAW_STOCK:
		_play_sfx(AudioControllerService.SfxId.PIECE_MOVE, 0.96)
	elif t == AI.ACTION_CREATE_MELD:
		_play_sfx(AudioControllerService.SfxId.PIECE_HIT, 0.94)
	elif t == AI.ACTION_EXTEND_MELD:
		_play_sfx(AudioControllerService.SfxId.PIECE_HIT, 1.02)
	elif t == AI.ACTION_DISCARD:
		_play_sfx(AudioControllerService.SfxId.PIECE_MOVE, 0.88)


func _on_header_collapsed_changed(collapsed: bool) -> void:
	_stats_row.visible = not collapsed
	_main_margin.add_theme_constant_override(
		"margin_top", TOP_MARGIN_COLLAPSED if collapsed else TOP_MARGIN_EXPANDED
	)
	_board.queue_redraw()


func _on_tutorial_toggled(enabled: bool) -> void:
	if enabled:
		_show_tutorial_step()
	elif _toast != null:
		_toast.hide_toast()


func _show_tutorial_step() -> void:
	if _help_modal == null or not _help_modal.is_tutorial_enabled():
		return
	if _session == null or _session.is_game_over() or not _session.is_player_turn():
		return
	var state: StateScript = _session.state
	if state.phase == Types.Phase.DRAW:
		_show_toast("Toque no monte (esq.) ou lixo (meio) para comprar.", 5.0, "tut_draw")
	elif state.must_justify_discard:
		_show_toast("Use a carta com borda vermelha para baixar ou encaixar.", 5.0, "tut_just")
	elif state.has_took_morto(Types.Seat.PLAYER) and not state.has_clean_canasta(Types.Seat.PLAYER):
		_show_toast("Monte 7 cartas sem coringa (canastra limpa) para bater.", 5.0, "tut_clean")
	elif state.turn_number == 1:
		_show_toast(
			"Selecione 3+ cartas iguais de naipe para baixar, ou 1 para descartar.", 5.0, "tut_play"
		)


func _setup_hud_and_help() -> void:
	var diff_label: String = CoreTypes.difficulty_label(_current_difficulty())
	_hud.configure_header("Buraco", "IA · %s" % diff_label)
	_hud.set_help_button_visible(true)
	_hud.set_header_collapsible(true)
	var extra: HBoxContainer = _hud.get_extra_slot()
	_timer_label = Label.new()
	_timer_label.text = "00:00"
	_timer_label.add_theme_font_size_override("font_size", 32)
	_timer_label.add_theme_color_override("font_color", Color(0.20, 0.12, 0.06, 1.0))
	extra.add_child(_timer_label)

	BuracoHelp.configure_help(_help_modal, GAME_ID, _resolve_save_manager())
	(
		BuracoHelp
		. configure_tour(
			_tour_overlay,
			GAME_ID,
			_save_manager,
			_animations_enabled,
			_stats_row,
			_new_game_button,
			_board,
			_meld_button.get_parent() as Control,
			_hint_button.get_parent() as Control,
		)
	)


func _connect_signals() -> void:
	var errs: Array[Error] = [
		_hud.exit_confirmed.connect(_on_exit_confirmed),
		_hud.replay_requested.connect(_on_replay_requested),
		_hud.help_requested.connect(open_help),
		_hud.header_collapsed_changed.connect(_on_header_collapsed_changed),
		_help_modal.tutorial_toggled.connect(_on_tutorial_toggled),
		_help_modal.tour_requested.connect(start_guided_tour),
		_tour_overlay.coach_requested.connect(start_coach_mode),
		_tour_overlay.coach_apply_requested.connect(_on_coach_apply_requested),
		_tour_overlay.coach_exited.connect(_on_coach_exited),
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
		_footer_help_button.pressed.connect(open_help),
		_collapse_footer_button.pressed.connect(func() -> void: set_footer_collapsed(true)),
		_expand_footer_button.pressed.connect(func() -> void: set_footer_collapsed(false)),
		_new_game_button.pressed.connect(open_new_game_dialog),
		_new_open_button.pressed.connect(
			func() -> void: start_new_game_with_variant(Types.Variant.OPEN)
		),
		_new_closed_button.pressed.connect(
			func() -> void: start_new_game_with_variant(Types.Variant.CLOSED)
		),
		_cancel_new_game_button.pressed.connect(func() -> void: _new_game_overlay.visible = false),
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
	_resume_overlay.visible = false
	open_new_game_dialog()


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
	_refresh_all_ui()
	_show_toast("Partida retomada.", 2.5)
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
	var is_closed: bool = _session.state.variant == Types.Variant.CLOSED
	_variant_icon.texture = ICON_CLOSED if is_closed else ICON_OPEN
	_timer_label.text = CoreTypes.format_duration(_session.state.elapsed_seconds)
	var diff_label: String = CoreTypes.difficulty_label(_session.difficulty)
	_hud.configure_header(
		"Buraco (%s)" % Types.variant_label(_session.state.variant), "IA · %s" % diff_label
	)
	_refresh_buttons()
	_board.queue_redraw()
	if _coach_active:
		_refresh_coach_tip()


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
	if _coach_active:
		_refresh_coach_tip()
		return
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
		. with_record_special_win(false)
	)
	game_finished.emit(result)
	_hud.show_result_dialog(result)


func _on_match_timer_timeout() -> void:
	if (
		_session != null
		and not _session.is_game_over()
		and not _resume_overlay.visible
		and not _new_game_overlay.visible
		and not _help_modal.is_open()
	):
		_session.state.elapsed_seconds += 1
		_timer_label.text = CoreTypes.format_duration(_session.state.elapsed_seconds)


func _on_exit_confirmed() -> void:
	if _session != null and not _session.is_game_over():
		_persist_active_match()
	exit_requested.emit()


func _on_replay_requested() -> void:
	open_new_game_dialog()


func _show_toast(text: String, duration: float = 3.5, dedupe_key: String = "") -> void:
	if _toast != null:
		_toast.show_message(text, duration, dedupe_key)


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
	if _coach_active:
		return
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
	if _coach_active:
		return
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

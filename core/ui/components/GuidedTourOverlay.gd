class_name GuidedTourOverlay
extends Control
## Overlay reutilizável de Tour Guiado (Spotlight de UI + Coach ao vivo até o fim da partida).

signal tour_started
signal tour_finished(completed: bool)
signal step_changed(step_index: int, total_steps: int)
signal coach_requested
signal coach_apply_requested
signal coach_exited(completed: bool)

enum Mode { INACTIVE, SPOTLIGHT, COACH }

const BACKDROP_COLOR: Color = Color(0.06, 0.03, 0.015, 0.72)
const RING_COLOR: Color = Color(0.98, 0.76, 0.26, 0.96)
const CARD_MARGIN_X: float = 36.0
const CARD_GAP: float = 20.0
const SCREEN_PAD_Y: float = 28.0

var animations_enabled: bool = true

var _mode: Mode = Mode.INACTIVE
var _game_id: String = ""
var _save_manager: SaveManagerService
var _steps: Array[GuidedTourStep] = []
var _active_steps: Array[GuidedTourStep] = []
var _current_index: int = 0
var _coach_available: bool = false
var _coach_step_count: int = 0
var _coach_finished: bool = false
var _coach_at_bottom: bool = false
var _highlight_rect: Rect2 = Rect2()
var _has_highlight: bool = false
var _pulse_tween: Tween

@onready var _card: PanelContainer = %TourCard
@onready var _step_label: Label = %TourStepLabel
@onready var _title_label: Label = %TourTitleLabel
@onready var _body_label: Label = %TourBodyLabel
@onready var _skip_button: Button = %TourSkipButton
@onready var _prev_button: Button = %TourPrevButton
@onready var _next_button: Button = %TourNextButton
@onready var _coach_bar: PanelContainer = %CoachBar
@onready var _coach_title_label: Label = %CoachTitleLabel
@onready var _coach_body_label: Label = %CoachBodyLabel
@onready var _coach_apply_btn: Button = %CoachApplyButton
@onready var _coach_pos_btn: Button = %CoachPosButton
@onready var _coach_exit_btn: Button = %CoachExitButton


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	var errs: Array[Error] = [
		_skip_button.pressed.connect(skip_tour),
		_prev_button.pressed.connect(prev_step),
		_next_button.pressed.connect(next_step),
		_coach_apply_btn.pressed.connect(_on_coach_apply_pressed),
		_coach_pos_btn.pressed.connect(toggle_coach_position),
		_coach_exit_btn.pressed.connect(exit_coach),
	]
	for err in errs:
		if err != OK:
			push_warning("GuidedTourOverlay: falha ao conectar botão (%d)." % err)


func _exit_tree() -> void:
	_stop_pulse()


func _draw() -> void:
	if not visible or _mode != Mode.SPOTLIGHT:
		return
	var full: Vector2 = size if size.x > 10.0 and size.y > 10.0 else Vector2(1080.0, 1920.0)
	if not _has_highlight:
		draw_rect(Rect2(Vector2.ZERO, full), BACKDROP_COLOR)
		return

	var r: Rect2 = _highlight_rect.intersection(Rect2(Vector2.ZERO, full))
	if r.size.x <= 1.0 or r.size.y <= 1.0:
		draw_rect(Rect2(Vector2.ZERO, full), BACKDROP_COLOR)
		return

	draw_rect(Rect2(0.0, 0.0, full.x, r.position.y), BACKDROP_COLOR)
	draw_rect(Rect2(0.0, r.end.y, full.x, maxf(0.0, full.y - r.end.y)), BACKDROP_COLOR)
	draw_rect(Rect2(0.0, r.position.y, r.position.x, r.size.y), BACKDROP_COLOR)
	draw_rect(
		Rect2(r.end.x, r.position.y, maxf(0.0, full.x - r.end.x), r.size.y),
		BACKDROP_COLOR,
	)

	var ring_box: StyleBoxFlat = StyleBoxFlat.new()
	ring_box.draw_center = false
	ring_box.border_color = RING_COLOR
	ring_box.set_border_width_all(6)
	ring_box.set_corner_radius_all(16)
	ring_box.anti_aliasing = true
	draw_style_box(ring_box, r)


func set_save_manager(manager: SaveManagerService) -> void:
	_save_manager = manager


func configure(game_id: String, steps: Array[GuidedTourStep]) -> void:
	_game_id = game_id.strip_edges()
	_steps = steps.duplicate()


func set_coach_available(available: bool) -> void:
	_coach_available = available


func is_coach_available() -> bool:
	return _coach_available


func get_configured_step_count() -> int:
	return _steps.size()


func get_active_step_count() -> int:
	return _active_steps.size()


func get_current_step_index() -> int:
	return _current_index


func is_active() -> bool:
	return _mode == Mode.SPOTLIGHT and visible


func is_coach_active() -> bool:
	return _mode == Mode.COACH and visible


func is_any_active() -> bool:
	return _mode != Mode.INACTIVE and visible


func is_tour_completed() -> bool:
	if _game_id.is_empty():
		return false
	var manager: SaveManagerService = _resolve_save_manager()
	if manager == null:
		return false
	return bool(manager.get_setting(_setting_key(_game_id), false))


func start_tour() -> bool:
	_active_steps.clear()
	for step in _steps:
		if step == null:
			continue
		if step.target != null and (not is_instance_valid(step.target) or not step.target.visible):
			continue
		_active_steps.append(step)

	if _active_steps.is_empty():
		return false

	_current_index = 0
	_mode = Mode.SPOTLIGHT
	mouse_filter = Control.MOUSE_FILTER_STOP
	_card.visible = true
	_coach_bar.visible = false
	visible = true
	tour_started.emit()
	_render_current_step()
	return true


func start_coach(initial_tip: String = "", can_apply: bool = true) -> void:
	_stop_pulse()
	_mode = Mode.COACH
	_coach_step_count = 0
	_coach_finished = false
	_has_highlight = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.visible = false
	_coach_bar.visible = true
	visible = true
	_position_coach_bar()
	update_coach_tip(initial_tip, can_apply, false)
	queue_redraw()


func update_coach_tip(message: String, can_apply: bool = true, is_finished: bool = false) -> void:
	if _mode != Mode.COACH or not is_node_ready():
		return
	_coach_finished = is_finished
	if is_finished:
		_coach_title_label.text = "Partida guiada concluída!"
		_coach_body_label.text = (
			message if not message.strip_edges().is_empty() else "Você completou o guia ao vivo."
		)
		_coach_apply_btn.visible = false
		_coach_exit_btn.text = "Voltar"
		_mark_tour_completed()
		return

	_coach_step_count += 1
	_coach_title_label.text = "Guia ao vivo • Passo %d" % _coach_step_count
	_coach_body_label.text = message.strip_edges()
	_coach_apply_btn.visible = true
	_coach_apply_btn.disabled = not can_apply
	_coach_exit_btn.text = "Sair"


func get_coach_message() -> String:
	return _coach_body_label.text if is_node_ready() else ""


func toggle_coach_position() -> void:
	_coach_at_bottom = not _coach_at_bottom
	_position_coach_bar()


func exit_coach() -> void:
	if _mode != Mode.COACH:
		return
	var was_finished: bool = _coach_finished
	_mode = Mode.INACTIVE
	visible = false
	_coach_bar.visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	queue_redraw()
	coach_exited.emit(was_finished)


func next_step() -> void:
	if _mode != Mode.SPOTLIGHT:
		return
	if _current_index + 1 >= _active_steps.size():
		if _coach_available:
			_stop_pulse()
			_mode = Mode.INACTIVE
			visible = false
			_has_highlight = false
			queue_redraw()
			coach_requested.emit()
			return
		_finish_spotlight(true)
		return
	_current_index += 1
	_render_current_step()


func prev_step() -> void:
	if _mode != Mode.SPOTLIGHT or _current_index <= 0:
		return
	_current_index -= 1
	_render_current_step()


func skip_tour() -> void:
	if _mode != Mode.SPOTLIGHT:
		return
	_finish_spotlight(false)


func handle_back_request() -> bool:
	if _mode == Mode.SPOTLIGHT and visible:
		skip_tour()
		return true
	if _mode == Mode.COACH and visible:
		exit_coach()
		return true
	return false


func _finish_spotlight(completed: bool) -> void:
	_stop_pulse()
	_mode = Mode.INACTIVE
	visible = false
	_has_highlight = false
	if completed:
		_mark_tour_completed()
	queue_redraw()
	tour_finished.emit(completed)


func _mark_tour_completed() -> void:
	if _game_id.is_empty():
		return
	var manager: SaveManagerService = _resolve_save_manager()
	if manager != null:
		manager.set_setting(_setting_key(_game_id), true)


func _render_current_step() -> void:
	if _current_index < 0 or _current_index >= _active_steps.size():
		return
	var step: GuidedTourStep = _active_steps[_current_index]
	var total: int = _active_steps.size()
	var is_last: bool = _current_index + 1 >= total
	_step_label.text = "Etapa %d de %d" % [_current_index + 1, total]
	_title_label.text = step.title
	_body_label.text = step.body
	_prev_button.disabled = _current_index == 0
	if is_last:
		_next_button.text = "Jogar guiado" if _coach_available else "Concluir"
	else:
		_next_button.text = "Próximo"

	_update_highlight_for(step)
	_position_card_for(step)
	queue_redraw()
	_start_card_fade()
	step_changed.emit(_current_index, total)


func _update_highlight_for(step: GuidedTourStep) -> void:
	_has_highlight = false
	if step.target == null or not is_instance_valid(step.target) or not step.target.visible:
		return
	var target_rect: Rect2 = step.target.get_global_rect()
	var my_pos: Vector2 = get_global_rect().position
	var local: Rect2 = Rect2(target_rect.position - my_pos, target_rect.size)
	_highlight_rect = local.grow(step.padding)
	_has_highlight = _highlight_rect.size.x > 4.0 and _highlight_rect.size.y > 4.0


func _position_card_for(step: GuidedTourStep) -> void:
	var full: Vector2 = size if size.x > 10.0 and size.y > 10.0 else Vector2(1080.0, 1920.0)
	var card_w: float = maxf(320.0, full.x - CARD_MARGIN_X * 2.0)
	_card.size = Vector2(card_w, _card.get_combined_minimum_size().y)
	_card.reset_size()
	_card.custom_minimum_size.x = card_w
	var est_h: float = maxf(300.0, _card.get_combined_minimum_size().y)

	var target_y: float = (full.y - est_h) * 0.5
	if _has_highlight:
		var space_below: float = full.y - _highlight_rect.end.y - CARD_GAP - SCREEN_PAD_Y
		var space_above: float = _highlight_rect.position.y - CARD_GAP - SCREEN_PAD_Y
		var place_below: bool = space_below >= est_h or space_below >= space_above
		if step.preferred_side == "top" and space_above >= est_h * 0.75:
			place_below = false
		elif step.preferred_side == "bottom" and space_below >= est_h * 0.75:
			place_below = true
		if place_below:
			target_y = _highlight_rect.end.y + CARD_GAP
		else:
			target_y = _highlight_rect.position.y - est_h - CARD_GAP

	target_y = clampf(target_y, SCREEN_PAD_Y, maxf(SCREEN_PAD_Y, full.y - est_h - SCREEN_PAD_Y))
	_card.position = Vector2(CARD_MARGIN_X, target_y)


func _position_coach_bar() -> void:
	if not is_node_ready():
		return
	var full: Vector2 = size if size.x > 10.0 and size.y > 10.0 else Vector2(1080.0, 1920.0)
	var bar_w: float = maxf(320.0, full.x - 40.0)
	_coach_bar.custom_minimum_size.x = bar_w
	_coach_bar.reset_size()
	var bar_h: float = maxf(180.0, _coach_bar.get_combined_minimum_size().y)
	var y: float = full.y - bar_h - 220.0 if _coach_at_bottom else 166.0
	y = clampf(y, 16.0, maxf(16.0, full.y - bar_h - 16.0))
	_coach_bar.position = Vector2(20.0, y)
	_coach_pos_btn.text = "↑" if _coach_at_bottom else "↓"


func _on_coach_apply_pressed() -> void:
	if _mode == Mode.COACH and not _coach_finished:
		coach_apply_requested.emit()


func _start_card_fade() -> void:
	_stop_pulse()
	if not animations_enabled or not is_inside_tree():
		_card.modulate.a = 1.0
		return
	_card.modulate.a = 0.0
	_pulse_tween = create_tween()
	var tw: PropertyTweener = _pulse_tween.tween_property(_card, "modulate:a", 1.0, 0.16)
	if tw != null:
		_consume_tweener(tw.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT))


func _stop_pulse() -> void:
	if _pulse_tween != null and _pulse_tween.is_valid():
		_pulse_tween.kill()
	_pulse_tween = null


func _resolve_save_manager() -> SaveManagerService:
	if _save_manager != null:
		return _save_manager
	var node: Node = get_node_or_null("/root/SaveManager")
	return node as SaveManagerService if node is SaveManagerService else null


static func _setting_key(game_id: String) -> String:
	return "tour_completed_%s" % game_id.strip_edges().to_lower()


func _consume_tweener(_tw: Tweener) -> void:
	pass

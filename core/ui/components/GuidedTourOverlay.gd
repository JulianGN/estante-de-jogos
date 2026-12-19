class_name GuidedTourOverlay
extends Control
## Overlay reutilizável de Tour Guiado com spotlight no alvo e posicionamento inteligente.

signal tour_started
signal tour_finished(completed: bool)
signal step_changed(step_index: int, total_steps: int)

const BACKDROP_COLOR: Color = Color(0.06, 0.03, 0.015, 0.72)
const RING_COLOR: Color = Color(0.98, 0.76, 0.26, 0.96)
const CARD_MARGIN_X: float = 36.0
const CARD_GAP: float = 20.0
const SCREEN_PAD_Y: float = 28.0

var animations_enabled: bool = true

var _game_id: String = ""
var _save_manager: SaveManagerService
var _steps: Array[GuidedTourStep] = []
var _active_steps: Array[GuidedTourStep] = []
var _current_index: int = 0
var _active: bool = false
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


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	var e1: Error = _skip_button.pressed.connect(skip_tour)
	var e2: Error = _prev_button.pressed.connect(prev_step)
	var e3: Error = _next_button.pressed.connect(next_step)
	if e1 != OK or e2 != OK or e3 != OK:
		push_warning("GuidedTourOverlay: falha ao conectar botões.")


func _exit_tree() -> void:
	_stop_pulse()


func _draw() -> void:
	if not visible:
		return
	var full: Vector2 = size if size.x > 10.0 and size.y > 10.0 else Vector2(1080.0, 1920.0)
	if not _has_highlight:
		draw_rect(Rect2(Vector2.ZERO, full), BACKDROP_COLOR)
		return

	var r: Rect2 = _highlight_rect.intersection(Rect2(Vector2.ZERO, full))
	if r.size.x <= 1.0 or r.size.y <= 1.0:
		draw_rect(Rect2(Vector2.ZERO, full), BACKDROP_COLOR)
		return

	# 4 faixas de máscara escura criando um recorte limpo ao redor do alvo.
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


func get_configured_step_count() -> int:
	return _steps.size()


func get_active_step_count() -> int:
	return _active_steps.size()


func get_current_step_index() -> int:
	return _current_index


func is_active() -> bool:
	return _active and visible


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
	_active = true
	visible = true
	tour_started.emit()
	_render_current_step()
	return true


func next_step() -> void:
	if not _active:
		return
	if _current_index + 1 >= _active_steps.size():
		_finish(true)
		return
	_current_index += 1
	_render_current_step()


func prev_step() -> void:
	if not _active or _current_index <= 0:
		return
	_current_index -= 1
	_render_current_step()


func skip_tour() -> void:
	if not _active:
		return
	_finish(false)


func handle_back_request() -> bool:
	if not is_active():
		return false
	skip_tour()
	return true


func _finish(completed: bool) -> void:
	_stop_pulse()
	_active = false
	visible = false
	_has_highlight = false
	if completed and not _game_id.is_empty():
		var manager: SaveManagerService = _resolve_save_manager()
		if manager != null:
			manager.set_setting(_setting_key(_game_id), true)
	tour_finished.emit(completed)


func _render_current_step() -> void:
	if _current_index < 0 or _current_index >= _active_steps.size():
		return
	var step: GuidedTourStep = _active_steps[_current_index]
	var total: int = _active_steps.size()
	_step_label.text = "Etapa %d de %d" % [_current_index + 1, total]
	_title_label.text = step.title
	_body_label.text = step.body
	_prev_button.disabled = _current_index == 0
	_next_button.text = "Concluir" if _current_index + 1 >= total else "Próximo"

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

class_name DieView
extends Control

const PIP_LAYOUTS: Dictionary = {
	1: [Vector2(0.5, 0.5)],
	2: [Vector2(0.28, 0.28), Vector2(0.72, 0.72)],
	3: [Vector2(0.26, 0.26), Vector2(0.5, 0.5), Vector2(0.74, 0.74)],
	4:
	[
		Vector2(0.28, 0.28),
		Vector2(0.72, 0.28),
		Vector2(0.28, 0.72),
		Vector2(0.72, 0.72),
	],
	5:
	[
		Vector2(0.27, 0.27),
		Vector2(0.73, 0.27),
		Vector2(0.5, 0.5),
		Vector2(0.27, 0.73),
		Vector2(0.73, 0.73),
	],
	6:
	[
		Vector2(0.28, 0.24),
		Vector2(0.72, 0.24),
		Vector2(0.28, 0.5),
		Vector2(0.72, 0.5),
		Vector2(0.28, 0.76),
		Vector2(0.72, 0.76),
	],
}

var value: int = 0
var is_used: bool = false
var die_color: Color = Color(0.96, 0.92, 0.84, 1.0)
var pip_color: Color = Color(0.16, 0.1, 0.06, 1.0)
var animations_enabled: bool = true

var _roll_tween: Tween


func _init() -> void:
	custom_minimum_size = Vector2(84, 84)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_state(
	new_value: int,
	used: bool,
	color: Color = Color(0.96, 0.92, 0.84, 1.0),
) -> void:
	value = new_value
	is_used = used
	die_color = color
	modulate = Color(1.0, 1.0, 1.0, 0.38 if is_used else 1.0)
	queue_redraw()


func animate_roll(final_value: int, duration: float = 0.34) -> void:
	if _roll_tween != null and _roll_tween.is_valid():
		_roll_tween.kill()
		_roll_tween = null

	if not animations_enabled or not is_inside_tree():
		value = final_value
		scale = Vector2.ONE
		rotation = 0.0
		queue_redraw()
		return

	pivot_offset = size * 0.5
	scale = Vector2(0.72, 0.72)
	rotation = -0.35

	var tween: Tween = create_tween()
	_roll_tween = tween

	var roll_faces: Array[int] = [
		((final_value + 1) % 6) + 1,
		((final_value + 3) % 6) + 1,
		final_value,
	]
	var step_dur: float = maxf(0.05, duration / 3.0)
	for face_idx in range(roll_faces.size()):
		var cb: CallbackTweener = tween.tween_callback(_set_preview_face.bind(roll_faces[face_idx]))
		if cb != null:
			_consume_tweener(cb.set_delay(step_dur * float(face_idx) * 0.3))

	var par: Tween = tween.set_parallel(true)
	var p_scale: PropertyTweener = par.tween_property(self, "scale", Vector2.ONE, duration)
	if p_scale != null:
		_consume_tweener(p_scale.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT))
	var p_rot: PropertyTweener = par.tween_property(self, "rotation", 0.0, duration)
	if p_rot != null:
		_consume_tweener(p_rot.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT))


func _consume_tweener(_tw: Tweener) -> void:
	pass


func _set_preview_face(face_value: int) -> void:
	value = face_value
	queue_redraw()


func _draw() -> void:
	var side: float = minf(size.x, size.y)
	if side <= 4.0:
		return
	var offset: Vector2 = (size - Vector2(side, side)) * 0.5
	var rect: Rect2 = Rect2(offset, Vector2(side, side))

	if value < 1 or value > 6:
		var empty_box: StyleBoxFlat = StyleBoxFlat.new()
		empty_box.bg_color = Color(0.14, 0.1, 0.07, 0.45)
		empty_box.border_width_left = 2
		empty_box.border_width_top = 2
		empty_box.border_width_right = 2
		empty_box.border_width_bottom = 2
		empty_box.border_color = Color(0.45, 0.33, 0.22, 0.45)
		empty_box.set_corner_radius_all(int(side * 0.18))
		draw_style_box(empty_box, rect)
		return

	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = die_color
	box.border_width_left = 2
	box.border_width_top = 2
	box.border_width_right = 2
	box.border_width_bottom = 4
	box.border_color = die_color.darkened(0.32)
	box.border_blend = true
	box.set_corner_radius_all(int(side * 0.18))
	box.shadow_color = Color(0.03, 0.015, 0.005, 0.42)
	box.shadow_size = 5
	box.shadow_offset = Vector2(0, 3)
	draw_style_box(box, rect)

	var pips: Array = PIP_LAYOUTS.get(value, []) as Array
	var pip_radius: float = maxf(3.0, side * 0.095)
	for rel_pos: Variant in pips:
		if rel_pos is Vector2:
			var pt: Vector2 = offset + (rel_pos as Vector2) * side
			draw_circle(pt, pip_radius, pip_color)

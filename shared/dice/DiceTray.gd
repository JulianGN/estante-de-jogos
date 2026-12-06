class_name DiceTray
extends HBoxContainer

var animations_enabled: bool = true

var _views: Array[DieView] = []


func _init() -> void:
	alignment = BoxContainer.ALIGNMENT_CENTER
	add_theme_constant_override("separation", 20)


func set_dice(
	all_dice: PackedInt32Array,
	remaining_dice: PackedInt32Array,
	animate: bool = false,
	die_tint: Color = Color(0.96, 0.92, 0.84, 1.0),
) -> void:
	var target_count: int = all_dice.size()
	_ensure_view_count(target_count)

	if target_count == 0:
		return

	var remaining_pool: Array[int] = []
	for rem_val in remaining_dice:
		remaining_pool.append(rem_val)

	var active_flags: Array[bool] = []
	for _idx in range(target_count):
		active_flags.append(false)

	# Preserva os dados ainda disponíveis da direita para a esquerda para leitura natural.
	for i in range(target_count - 1, -1, -1):
		var die_val: int = all_dice[i]
		var found_at: int = remaining_pool.find(die_val)
		if found_at != -1:
			active_flags[i] = true
			remaining_pool.remove_at(found_at)

	var view_side: float = 84.0 if target_count > 2 else 100.0
	var pip_tint: Color = (
		Color(0.96, 0.92, 0.84, 1.0)
		if die_tint.get_luminance() < 0.35
		else Color(0.16, 0.1, 0.06, 1.0)
	)
	for i in range(target_count):
		var view: DieView = _views[i]
		view.custom_minimum_size = Vector2(view_side, view_side)
		view.animations_enabled = animations_enabled
		view.pip_color = pip_tint
		var used: bool = not active_flags[i]
		view.set_state(all_dice[i], used, die_tint)
		if animate:
			view.animate_roll(all_dice[i])


func clear_dice() -> void:
	_ensure_view_count(0)


func get_die_count() -> int:
	return _views.size()


func get_used_count() -> int:
	var used: int = 0
	for view in _views:
		if view.is_used:
			used += 1
	return used


func _ensure_view_count(target_count: int) -> void:
	while _views.size() > target_count:
		var last: DieView = _views.pop_back()
		if last.get_parent() == self:
			remove_child(last)
		last.queue_free()

	while _views.size() < target_count:
		var view: DieView = DieView.new()
		view.animations_enabled = animations_enabled
		add_child(view)
		_views.append(view)

class_name PieceAnimator
extends RefCounted


static func slide_control(
	host: Node,
	piece: Control,
	from_pos: Vector2,
	to_pos: Vector2,
	duration: float = 0.42,
) -> Tween:
	if host == null or piece == null or not host.is_inside_tree():
		return null

	piece.position = from_pos
	piece.pivot_offset = piece.size * 0.5
	piece.scale = Vector2.ONE

	var safe_duration: float = maxf(0.04, duration)
	var tween: Tween = host.create_tween()
	var par: Tween = tween.set_parallel(true)

	var move_tw: PropertyTweener = par.tween_property(piece, "position", to_pos, safe_duration)
	if move_tw != null:
		_consume_tweener(move_tw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT))

	var half_dur: float = safe_duration * 0.5
	var up_tw: PropertyTweener = par.tween_property(piece, "scale", Vector2(1.12, 1.12), half_dur)
	if up_tw != null:
		_consume_tweener(up_tw.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT))

	var down_tw: PropertyTweener = par.tween_property(piece, "scale", Vector2.ONE, half_dur)
	if down_tw != null:
		_consume_tweener(
			down_tw.set_delay(half_dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
		)

	return tween


static func pulse_control(
	host: Node,
	target: Control,
	scale_peak: float = 1.08,
	duration: float = 0.16,
) -> Tween:
	if host == null or target == null or not host.is_inside_tree():
		return null

	target.pivot_offset = target.size * 0.5
	var half_dur: float = maxf(0.03, duration * 0.5)
	var tween: Tween = host.create_tween()

	var up_tw: PropertyTweener = tween.tween_property(
		target, "scale", Vector2(scale_peak, scale_peak), half_dur
	)
	if up_tw != null:
		_consume_tweener(up_tw.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT))

	var down_tw: PropertyTweener = tween.tween_property(target, "scale", Vector2.ONE, half_dur)
	if down_tw != null:
		_consume_tweener(down_tw.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN))

	return tween


static func _consume_tweener(_tw: Tweener) -> void:
	pass

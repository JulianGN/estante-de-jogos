class_name BackgammonMove
extends RefCounted

var from_point: int = 0
var to_point: int = 0
var die_value: int = 0
var is_hit: bool = false


static func create(
	p_from: int,
	p_to: int,
	p_die: int,
	p_is_hit: bool = false,
) -> BackgammonMove:
	var move: BackgammonMove = BackgammonMove.new()
	move.from_point = p_from
	move.to_point = p_to
	move.die_value = p_die
	move.is_hit = p_is_hit
	return move


func clone() -> BackgammonMove:
	return BackgammonMove.create(from_point, to_point, die_value, is_hit)


func is_from_bar() -> bool:
	return from_point == BackgammonTypes.BAR_POINT


func is_bear_off() -> bool:
	return to_point == BackgammonTypes.BEAR_OFF_POINT


func equals(other: BackgammonMove) -> bool:
	if other == null:
		return false
	return (
		from_point == other.from_point
		and to_point == other.to_point
		and die_value == other.die_value
		and is_hit == other.is_hit
	)


func to_key() -> String:
	return "%d>%d:%d:%d" % [from_point, to_point, die_value, 1 if is_hit else 0]


func _to_string() -> String:
	var origin: String = "BAR" if is_from_bar() else str(from_point + 1)
	var target: String = "OFF" if is_bear_off() else str(to_point + 1)
	var suffix: String = "*" if is_hit else ""
	return "%s->%s%s(%d)" % [origin, target, suffix, die_value]

class_name BackgammonTurnSequence
extends RefCounted

var moves: Array[BackgammonMove] = []
var resulting_state: BackgammonState


static func create(
	p_moves: Array[BackgammonMove],
	p_state: BackgammonState,
) -> BackgammonTurnSequence:
	var seq: BackgammonTurnSequence = BackgammonTurnSequence.new()
	var cloned_moves: Array[BackgammonMove] = []
	for move in p_moves:
		cloned_moves.append(move.clone())
	seq.moves = cloned_moves
	seq.resulting_state = p_state.clone() if p_state != null else null
	return seq


func get_move_count() -> int:
	return moves.size()


func get_first_move() -> BackgammonMove:
	if moves.is_empty():
		return null
	return moves[0]


func to_key() -> String:
	var parts: PackedStringArray = PackedStringArray()
	for move in moves:
		parts.append(move.to_key())
	return ";".join(parts)

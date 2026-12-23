extends RefCounted
## Value Object representando um deslize ortogonal válido no Klotski (pack-ready).

var piece_id: int = -1
var from_col: int = 0
var from_row: int = 0
var to_col: int = 0
var to_row: int = 0
var d_col: int = 0
var d_row: int = 0


static func create(
	p_piece_id: int,
	p_from_col: int,
	p_from_row: int,
	p_to_col: int,
	p_to_row: int,
) -> RefCounted:
	var script: GDScript = load("res://games/klotski/logic/KlotskiMove.gd") as GDScript
	var mv: RefCounted = script.new()
	mv.piece_id = p_piece_id
	mv.from_col = p_from_col
	mv.from_row = p_from_row
	mv.to_col = p_to_col
	mv.to_row = p_to_row
	mv.d_col = p_to_col - p_from_col
	mv.d_row = p_to_row - p_from_row
	return mv


func steps() -> int:
	return absi(d_col) + absi(d_row)


func is_valid_shape() -> bool:
	return (d_col == 0) != (d_row == 0)


func direction_label() -> String:
	if d_row < 0:
		return "para cima"
	if d_row > 0:
		return "para baixo"
	if d_col < 0:
		return "para a esquerda"
	if d_col > 0:
		return "para a direita"
	return "parado"


func equals(other: RefCounted) -> bool:
	if other == null:
		return false
	return (
		piece_id == int(other.piece_id)
		and to_col == int(other.to_col)
		and to_row == int(other.to_row)
	)

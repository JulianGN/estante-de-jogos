extends RefCounted
## Value Object imutável de uma peça retangular do Klotski (pack-ready, sem class_name).

const Types = preload("res://games/klotski/logic/KlotskiTypes.gd")

var id: int = 0
var kind: Types.PieceKind = Types.PieceKind.SINGLE
var col: int = 0
var row: int = 0
var width: int = 1
var height: int = 1


static func create(
	piece_id: int,
	piece_kind: Types.PieceKind,
	piece_col: int,
	piece_row: int,
) -> RefCounted:
	var script: GDScript = load("res://games/klotski/logic/KlotskiPiece.gd") as GDScript
	var piece: RefCounted = script.new()
	piece.id = piece_id
	piece.kind = piece_kind
	piece.col = piece_col
	piece.row = piece_row
	piece.width = Types.piece_width(piece_kind)
	piece.height = Types.piece_height(piece_kind)
	return piece


func clone() -> RefCounted:
	return create(id, kind, col, row)


func occupies(test_col: int, test_row: int) -> bool:
	return (
		test_col >= col and test_col < col + width and test_row >= row and test_row < row + height
	)


func is_inside_board() -> bool:
	return (
		col >= 0
		and row >= 0
		and col + width <= Types.BOARD_COLS
		and row + height <= Types.BOARD_ROWS
	)


func to_dict() -> Dictionary:
	return {
		"id": id,
		"kind": Types.kind_to_key(kind),
		"col": col,
		"row": row,
	}


static func from_dict(data: Dictionary) -> RefCounted:
	if not data.has("id") or not data.has("kind") or not data.has("col") or not data.has("row"):
		return null
	var piece_id: int = int(data["id"])
	var piece_kind: Types.PieceKind = Types.kind_from_key(str(data["kind"]))
	var piece_col: int = int(data["col"])
	var piece_row: int = int(data["row"])
	var piece: RefCounted = create(piece_id, piece_kind, piece_col, piece_row)
	if not piece.is_inside_board():
		return null
	return piece

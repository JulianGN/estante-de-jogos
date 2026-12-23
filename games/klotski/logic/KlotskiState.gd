extends RefCounted
## Estado lógico puro do tabuleiro Klotski 4x5 (pack-ready, sem class_name).

const Types = preload("res://games/klotski/logic/KlotskiTypes.gd")
const Piece = preload("res://games/klotski/logic/KlotskiPiece.gd")
const Move = preload("res://games/klotski/logic/KlotskiMove.gd")

const DIRS: Array[Vector2i] = [
	Vector2i(0, -1),
	Vector2i(0, 1),
	Vector2i(-1, 0),
	Vector2i(1, 0),
]

var pieces: Array[RefCounted] = []


static func create(piece_list: Array[RefCounted]) -> RefCounted:
	var script: GDScript = load("res://games/klotski/logic/KlotskiState.gd") as GDScript
	var state: RefCounted = script.new()
	for p: RefCounted in piece_list:
		state.pieces.append(p.clone())
	return state


static func create_from_tuples(tuples: Array) -> RefCounted:
	var list: Array[RefCounted] = []
	for i in range(tuples.size()):
		var t: Array = tuples[i] as Array
		if t.size() < 3:
			continue
		var kind_val: Types.PieceKind = int(t[0]) as Types.PieceKind
		list.append(Piece.create(i, kind_val, int(t[1]), int(t[2])))
	return create(list)


func clone() -> RefCounted:
	return create(pieces)


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	var grid: PackedInt32Array = _empty_grid()
	var goal_count: int = 0
	var seen_ids: Dictionary = {}

	for p: RefCounted in pieces:
		var pid: int = int(p.id)
		if seen_ids.has(pid):
			errors.append("ID de peça duplicado: %d." % pid)
		seen_ids[pid] = true

		if not p.is_inside_board():
			errors.append("Peça %d fora dos limites do tabuleiro." % pid)
			continue

		if p.kind == Types.PieceKind.GOAL:
			goal_count += 1

		for dy in range(int(p.height)):
			for dx in range(int(p.width)):
				var idx: int = (int(p.row) + dy) * Types.BOARD_COLS + (int(p.col) + dx)
				if grid[idx] != -1:
					errors.append("Sobreposição entre peças %d e %d." % [grid[idx], pid])
				else:
					grid[idx] = pid

	if goal_count != 1:
		errors.append("O tabuleiro deve conter exatamente 1 bloco principal (2x2).")
	return errors


func is_valid() -> bool:
	return validate().is_empty()


func get_piece(piece_id: int) -> RefCounted:
	for p: RefCounted in pieces:
		if int(p.id) == piece_id:
			return p
	return null


func get_goal_piece() -> RefCounted:
	for p: RefCounted in pieces:
		if p.kind == Types.PieceKind.GOAL:
			return p
	return null


func is_won() -> bool:
	var goal: RefCounted = get_goal_piece()
	if goal == null:
		return false
	return int(goal.col) == Types.EXIT_COL and int(goal.row) == Types.EXIT_ROW


func get_piece_id_at(col: int, row: int) -> int:
	if col < 0 or col >= Types.BOARD_COLS or row < 0 or row >= Types.BOARD_ROWS:
		return -1
	for p: RefCounted in pieces:
		if p.occupies(col, row):
			return int(p.id)
	return -1


func build_grid() -> PackedInt32Array:
	var grid: PackedInt32Array = _empty_grid()
	for p: RefCounted in pieces:
		var pid: int = int(p.id)
		var pr: int = int(p.row)
		var pc: int = int(p.col)
		var pw: int = int(p.width)
		var ph: int = int(p.height)
		for dy in range(ph):
			for dx in range(pw):
				grid[(pr + dy) * Types.BOARD_COLS + (pc + dx)] = pid
	return grid


func get_max_slide_distance(piece_id: int, dir: Vector2i) -> int:
	if (dir.x == 0) == (dir.y == 0):
		return 0
	var piece: RefCounted = get_piece(piece_id)
	if piece == null:
		return 0
	var grid: PackedInt32Array = build_grid()
	return _max_slide_on_grid(grid, piece, dir.x, dir.y)


func get_legal_moves_for_piece(piece_id: int) -> Array[RefCounted]:
	var moves: Array[RefCounted] = []
	var piece: RefCounted = get_piece(piece_id)
	if piece == null:
		return moves
	var grid: PackedInt32Array = build_grid()
	var pc: int = int(piece.col)
	var pr: int = int(piece.row)
	for dir: Vector2i in DIRS:
		var max_dist: int = _max_slide_on_grid(grid, piece, dir.x, dir.y)
		for step in range(1, max_dist + 1):
			moves.append(Move.create(piece_id, pc, pr, pc + dir.x * step, pr + dir.y * step))
	return moves


func get_legal_moves() -> Array[RefCounted]:
	var moves: Array[RefCounted] = []
	var grid: PackedInt32Array = build_grid()
	for piece: RefCounted in pieces:
		var pid: int = int(piece.id)
		var pc: int = int(piece.col)
		var pr: int = int(piece.row)
		for dir: Vector2i in DIRS:
			var max_dist: int = _max_slide_on_grid(grid, piece, dir.x, dir.y)
			for step in range(1, max_dist + 1):
				moves.append(Move.create(pid, pc, pr, pc + dir.x * step, pr + dir.y * step))
	return moves


func is_legal_move(move: RefCounted) -> bool:
	if move == null or not move.is_valid_shape():
		return false
	var piece: RefCounted = get_piece(int(move.piece_id))
	if piece == null:
		return false
	if int(move.from_col) != int(piece.col) or int(move.from_row) != int(piece.row):
		return false
	var step_x: int = clampi(int(move.d_col), -1, 1)
	var step_y: int = clampi(int(move.d_row), -1, 1)
	var dist: int = int(move.steps())
	var max_dist: int = get_max_slide_distance(int(piece.id), Vector2i(step_x, step_y))
	return dist >= 1 and dist <= max_dist


func apply_move(move: RefCounted) -> RefCounted:
	if not is_legal_move(move):
		return null
	var next_state: RefCounted = clone()
	var target: RefCounted = next_state.get_piece(int(move.piece_id))
	if target == null:
		return null
	target.col = int(move.to_col)
	target.row = int(move.to_row)
	return next_state


## Chave canônica compacta (20 chars ASCII) agrupando peças equivalentes e espelhamento.
func canonical_key(use_mirror: bool = true) -> String:
	var normal: PackedByteArray = PackedByteArray()
	normal.resize(Types.BOARD_CELLS)
	normal.fill(46)  # '.'

	for p: RefCounted in pieces:
		var pc: int = int(p.col)
		var pr: int = int(p.row)
		var kind_val: int = int(p.kind)
		match kind_val:
			Types.PieceKind.GOAL:
				normal[pr * 4 + pc] = 71  # 'G'
				normal[pr * 4 + pc + 1] = 103  # 'g'
				normal[(pr + 1) * 4 + pc] = 103
				normal[(pr + 1) * 4 + pc + 1] = 103
			Types.PieceKind.VERTICAL:
				normal[pr * 4 + pc] = 86  # 'V'
				normal[(pr + 1) * 4 + pc] = 118  # 'v'
			Types.PieceKind.HORIZONTAL:
				normal[pr * 4 + pc] = 72  # 'H'
				normal[pr * 4 + pc + 1] = 104  # 'h'
			_:
				normal[pr * 4 + pc] = 83  # 'S'

	var key_a: String = normal.get_string_from_ascii()
	if not use_mirror:
		return key_a

	var mirrored: PackedByteArray = PackedByteArray()
	mirrored.resize(Types.BOARD_CELLS)
	mirrored.fill(46)
	for p: RefCounted in pieces:
		var pw: int = int(p.width)
		var pc: int = Types.BOARD_COLS - int(p.col) - pw
		var pr: int = int(p.row)
		var kind_val: int = int(p.kind)
		match kind_val:
			Types.PieceKind.GOAL:
				mirrored[pr * 4 + pc] = 71
				mirrored[pr * 4 + pc + 1] = 103
				mirrored[(pr + 1) * 4 + pc] = 103
				mirrored[(pr + 1) * 4 + pc + 1] = 103
			Types.PieceKind.VERTICAL:
				mirrored[pr * 4 + pc] = 86
				mirrored[(pr + 1) * 4 + pc] = 118
			Types.PieceKind.HORIZONTAL:
				mirrored[pr * 4 + pc] = 72
				mirrored[pr * 4 + pc + 1] = 104
			_:
				mirrored[pr * 4 + pc] = 83

	var key_b: String = mirrored.get_string_from_ascii()
	return key_a if key_a <= key_b else key_b


func to_dict() -> Dictionary:
	var out: Array = []
	for p: RefCounted in pieces:
		out.append(p.to_dict())
	return {"pieces": out}


static func from_dict(data: Dictionary) -> RefCounted:
	var raw_pieces: Variant = data.get("pieces", null)
	if not (raw_pieces is Array):
		return null
	var list: Array[RefCounted] = []
	for item: Variant in raw_pieces as Array:
		if not (item is Dictionary):
			return null
		var p: RefCounted = Piece.from_dict(item as Dictionary)
		if p == null:
			return null
		list.append(p)
	var state: RefCounted = create(list)
	if not state.is_valid():
		return null
	return state


static func _empty_grid() -> PackedInt32Array:
	var grid: PackedInt32Array = PackedInt32Array()
	grid.resize(Types.BOARD_CELLS)
	grid.fill(-1)
	return grid


static func _max_slide_on_grid(
	grid: PackedInt32Array,
	piece: RefCounted,
	dx: int,
	dy: int,
) -> int:
	var pid: int = int(piece.id)
	var pc: int = int(piece.col)
	var pr: int = int(piece.row)
	var pw: int = int(piece.width)
	var ph: int = int(piece.height)
	var dist: int = 0
	while true:
		var next_step: int = dist + 1
		var nc: int = pc + dx * next_step
		var nr: int = pr + dy * next_step
		if nc < 0 or nr < 0 or nc + pw > Types.BOARD_COLS or nr + ph > Types.BOARD_ROWS:
			break
		var blocked: bool = false
		for ry in range(ph):
			for rx in range(pw):
				var occ: int = grid[(nr + ry) * Types.BOARD_COLS + (nc + rx)]
				if occ != -1 and occ != pid:
					blocked = true
					break
			if blocked:
				break
		if blocked:
			break
		dist = next_step
	return dist

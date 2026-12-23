extends RefCounted
## Solver BFS otimizado para Klotski 4x5 com chave canônica (pack-ready, sem class_name).
## Retorna o número mínimo de movimentos (par), o caminho ótimo e dicas não consumíveis.

const Types = preload("res://games/klotski/logic/KlotskiTypes.gd")
const Move = preload("res://games/klotski/logic/KlotskiMove.gd")

const BYTE_DOT: int = 46  # '.'
const BYTE_G_HI: int = 71  # 'G'
const BYTE_G_LO: int = 103  # 'g'
const BYTE_V_HI: int = 86  # 'V'
const BYTE_V_LO: int = 118  # 'v'
const BYTE_H_HI: int = 72  # 'H'
const BYTE_H_LO: int = 104  # 'h'
const BYTE_S: int = 83  # 'S'

const DEFAULT_MAX_STATES: int = 120000
const GOAL_TOP_LEFT_IDX: int = Types.EXIT_ROW * Types.BOARD_COLS + Types.EXIT_COL  # 13

const DIR_DX: Array[int] = [0, 0, -1, 1]
const DIR_DY: Array[int] = [-1, 1, 0, 0]


## Resolve o estado dado usando BFS (deslize múltiplo reto conta 1 movimento).
## Retorna Dictionary:
## { "solved": bool, "par": int, "moves": Array[KlotskiMove], "visited_count": int }
static func solve(state: RefCounted, max_states: int = DEFAULT_MAX_STATES) -> Dictionary:
	if state == null:
		return {"solved": false, "par": -1, "moves": [], "visited_count": 0}
	if state.is_won():
		return {"solved": true, "par": 0, "moves": [], "visited_count": 1}

	var start_bytes: PackedByteArray = _state_to_bytes(state)
	var start_key: String = _canonical_key(start_bytes)

	var visited: Dictionary = {start_key: true}
	var queue_bytes: Array[PackedByteArray] = [start_bytes]
	var parent_idx: PackedInt32Array = PackedInt32Array([-1])
	var parent_move: PackedInt32Array = PackedInt32Array([0])
	var head: int = 0
	var limit: int = maxi(1, max_states)

	while head < queue_bytes.size():
		var cur: PackedByteArray = queue_bytes[head]
		var found_goal_idx: int = -1

		for cell in range(Types.BOARD_CELLS):
			var ch: int = cur[cell]
			if ch != BYTE_G_HI and ch != BYTE_V_HI and ch != BYTE_H_HI and ch != BYTE_S:
				continue

			var pc: int = cell % 4
			@warning_ignore("integer_division")
			var pr: int = cell / 4
			var pw: int = 2 if (ch == BYTE_G_HI or ch == BYTE_H_HI) else 1
			var ph: int = 2 if (ch == BYTE_G_HI or ch == BYTE_V_HI) else 1

			for dir_i in range(4):
				var dx: int = DIR_DX[dir_i]
				var dy: int = DIR_DY[dir_i]
				var step: int = 1
				while true:
					var nc: int = pc + dx * step
					var nr: int = pr + dy * step
					if nc < 0 or nr < 0 or nc + pw > 4 or nr + ph > 5:
						break
					if not _can_place(cur, pc, pr, pw, ph, nc, nr):
						break

					var next_bytes: PackedByteArray = _move_bytes(cur, ch, pc, pr, pw, ph, nc, nr)
					var next_key: String = _canonical_key(next_bytes)
					if not visited.has(next_key):
						visited[next_key] = true
						var to_cell: int = nr * 4 + nc
						var new_idx: int = queue_bytes.size()
						queue_bytes.append(next_bytes)
						parent_idx.append(head)
						parent_move.append(cell * 400 + to_cell)
						if ch == BYTE_G_HI and to_cell == GOAL_TOP_LEFT_IDX:
							found_goal_idx = new_idx
							break
						if visited.size() >= limit:
							return {
								"solved": false,
								"par": -1,
								"moves": [],
								"visited_count": visited.size(),
							}
					step += 1
				if found_goal_idx != -1:
					break
			if found_goal_idx != -1:
				break

		if found_goal_idx != -1:
			var moves: Array = _reconstruct_moves(state, parent_idx, parent_move, found_goal_idx)
			return {
				"solved": true,
				"par": moves.size(),
				"moves": moves,
				"visited_count": visited.size(),
			}

		head += 1

	return {
		"solved": false,
		"par": -1,
		"moves": [],
		"visited_count": visited.size(),
	}


## Calcula apenas a próxima jogada ótima (sem consumir estado).
static func find_hint(state: RefCounted, max_states: int = DEFAULT_MAX_STATES) -> Dictionary:
	var result: Dictionary = solve(state, max_states)
	if not bool(result.get("solved", false)):
		return {"found": false, "move": null, "remaining_moves": -1, "explanation": ""}
	var moves: Array = result.get("moves", []) as Array
	if moves.is_empty():
		return {"found": false, "move": null, "remaining_moves": 0, "explanation": ""}
	var first_move: RefCounted = moves[0]
	var piece: RefCounted = state.get_piece(int(first_move.piece_id))
	var piece_name: String = Types.kind_label(piece.kind) if piece != null else "o bloco indicado"
	var remaining: int = moves.size()
	var explanation: String = (
		"Deslize %s %s (%d %s para a saída)."
		% [
			piece_name.to_lower(),
			first_move.direction_label(),
			remaining,
			"movimento" if remaining == 1 else "movimentos",
		]
	)
	return {
		"found": true,
		"move": first_move,
		"remaining_moves": remaining,
		"explanation": explanation,
	}


static func _state_to_bytes(state: RefCounted) -> PackedByteArray:
	var buf: PackedByteArray = PackedByteArray()
	buf.resize(Types.BOARD_CELLS)
	buf.fill(BYTE_DOT)
	for p: RefCounted in state.pieces:
		var pc: int = int(p.col)
		var pr: int = int(p.row)
		match int(p.kind):
			Types.PieceKind.GOAL:
				buf[pr * 4 + pc] = BYTE_G_HI
				buf[pr * 4 + pc + 1] = BYTE_G_LO
				buf[(pr + 1) * 4 + pc] = BYTE_G_LO
				buf[(pr + 1) * 4 + pc + 1] = BYTE_G_LO
			Types.PieceKind.VERTICAL:
				buf[pr * 4 + pc] = BYTE_V_HI
				buf[(pr + 1) * 4 + pc] = BYTE_V_LO
			Types.PieceKind.HORIZONTAL:
				buf[pr * 4 + pc] = BYTE_H_HI
				buf[pr * 4 + pc + 1] = BYTE_H_LO
			_:
				buf[pr * 4 + pc] = BYTE_S
	return buf


static func _can_place(
	buf: PackedByteArray,
	pc: int,
	pr: int,
	pw: int,
	ph: int,
	nc: int,
	nr: int,
) -> bool:
	for ry in range(ph):
		var ty: int = nr + ry
		for rx in range(pw):
			var tx: int = nc + rx
			# Célula já ocupada pela própria peça na posição anterior está livre para ela.
			if tx >= pc and tx < pc + pw and ty >= pr and ty < pr + ph:
				continue
			if buf[ty * 4 + tx] != BYTE_DOT:
				return false
	return true


static func _move_bytes(
	buf: PackedByteArray,
	ch: int,
	pc: int,
	pr: int,
	pw: int,
	ph: int,
	nc: int,
	nr: int,
) -> PackedByteArray:
	var out: PackedByteArray = buf.duplicate()
	# Limpa área anterior
	for ry in range(ph):
		for rx in range(pw):
			out[(pr + ry) * 4 + (pc + rx)] = BYTE_DOT
	# Escreve nova área
	if ch == BYTE_G_HI:
		out[nr * 4 + nc] = BYTE_G_HI
		out[nr * 4 + nc + 1] = BYTE_G_LO
		out[(nr + 1) * 4 + nc] = BYTE_G_LO
		out[(nr + 1) * 4 + nc + 1] = BYTE_G_LO
	elif ch == BYTE_V_HI:
		out[nr * 4 + nc] = BYTE_V_HI
		out[(nr + 1) * 4 + nc] = BYTE_V_LO
	elif ch == BYTE_H_HI:
		out[nr * 4 + nc] = BYTE_H_HI
		out[nr * 4 + nc + 1] = BYTE_H_LO
	else:
		out[nr * 4 + nc] = BYTE_S
	return out


static func _canonical_key(buf: PackedByteArray) -> String:
	var key_a: String = buf.get_string_from_ascii()
	var mir: PackedByteArray = PackedByteArray()
	mir.resize(Types.BOARD_CELLS)
	for r in range(5):
		var base: int = r * 4
		mir[base + 0] = buf[base + 3]
		mir[base + 1] = buf[base + 2]
		mir[base + 2] = buf[base + 1]
		mir[base + 3] = buf[base + 0]

	# Corrige marcadores de canto superior-esquerdo após espelhamento horizontal.
	for r in range(5):
		var base: int = r * 4
		for c in range(3):
			var cur: int = mir[base + c]
			if cur == BYTE_H_LO and mir[base + c + 1] == BYTE_H_HI:
				mir[base + c] = BYTE_H_HI
				mir[base + c + 1] = BYTE_H_LO
			elif cur == BYTE_G_LO and mir[base + c + 1] == BYTE_G_HI:
				mir[base + c] = BYTE_G_HI
				mir[base + c + 1] = BYTE_G_LO

	var key_b: String = mir.get_string_from_ascii()
	return key_a if key_a <= key_b else key_b


static func _reconstruct_moves(
	start_state: RefCounted,
	parent_idx: PackedInt32Array,
	parent_move: PackedInt32Array,
	goal_idx: int,
) -> Array:
	var encoded_steps: PackedInt32Array = PackedInt32Array()
	var cur: int = goal_idx
	while cur > 0:
		encoded_steps.append(parent_move[cur])
		cur = parent_idx[cur]
	encoded_steps.reverse()

	var sim: RefCounted = start_state.clone()
	var moves: Array = []
	for enc in encoded_steps:
		@warning_ignore("integer_division")
		var from_cell: int = enc / 400
		var to_cell: int = enc % 400
		var fc: int = from_cell % 4
		@warning_ignore("integer_division")
		var fr: int = from_cell / 4
		var tc: int = to_cell % 4
		@warning_ignore("integer_division")
		var tr: int = to_cell / 4
		var pid: int = sim.get_piece_id_at(fc, fr)
		if pid == -1:
			return []
		var mv: RefCounted = Move.create(pid, fc, fr, tc, tr)
		var next_sim: RefCounted = sim.apply_move(mv)
		if next_sim == null:
			return []
		sim = next_sim
		moves.append(mv)
	return moves

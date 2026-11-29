extends RefCounted
## Resolvedor "humano" de Sudoku: aplica técnicas lógicas em ordem crescente de
## complexidade. Usado para:
##   1. Classificar a dificuldade real de um puzzle (técnica mais difícil exigida + pontuação);
##   2. Gerar dicas explicadas a partir do estado atual do jogador.

const Types = preload("res://games/sudoku/logic/SudokuTypes.gd")

const MAX_STEPS: int = 400
const T = Types.Technique


## Analisa um puzzle. Retorna:
## { solved: bool, max_technique: Technique, score: int, steps: int, counts: Dictionary }
static func analyze(puzzle: PackedInt32Array) -> Dictionary:
	var result: Dictionary = {
		"solved": false,
		"max_technique": T.NONE,
		"score": 0,
		"steps": 0,
		"counts": {},
	}
	var board: CandidateBoard = CandidateBoard.from_values(puzzle)
	if board == null:
		return result

	var max_technique: int = T.NONE
	var score: int = 0
	var steps: int = 0
	var counts: Dictionary = {}
	while steps < MAX_STEPS and not board.is_complete():
		var step: Dictionary = find_step(board)
		if step.is_empty():
			break
		apply_step(board, step)
		var technique: int = int(step["technique"])
		max_technique = maxi(max_technique, technique)
		score += Types.technique_weight(technique)
		counts[technique] = int(counts.get(technique, 0)) + 1
		steps += 1

	result["solved"] = board.is_complete()
	result["max_technique"] = max_technique
	result["score"] = score
	result["steps"] = steps
	result["counts"] = counts
	return result


## Gera a próxima dica a partir dos valores atuais (valores errados são ignorados).
## Retorna { cell, digit, technique, explanation } — sempre com uma célula a preencher,
## recorrendo à solução se nenhuma técnica conhecida avançar.
static func find_hint(values: PackedInt32Array, solution: PackedInt32Array) -> Dictionary:
	var clean: PackedInt32Array = Types.empty_board()
	for i in range(Types.CELLS):
		if values[i] != 0 and values[i] == solution[i]:
			clean[i] = values[i]

	var board: CandidateBoard = CandidateBoard.from_values(clean)
	var used_eliminations: PackedStringArray = PackedStringArray()
	var guard: int = 0
	while board != null and guard < MAX_STEPS and not board.is_complete():
		guard += 1
		var step: Dictionary = find_step(board)
		if step.is_empty():
			break
		if (step["placements"] as Array).is_empty():
			var label: String = Types.technique_label(int(step["technique"]))
			if not used_eliminations.has(label):
				used_eliminations.append(label)
			apply_step(board, step)
			continue
		var placement: Array = (step["placements"] as Array)[0] as Array
		var explanation: String = str(step["explanation"])
		if not used_eliminations.is_empty():
			explanation = (
				"Primeiro, a técnica %s elimina candidatos. Depois: %s"
				% [" + ".join(used_eliminations), explanation]
			)
		return {
			"cell": int(placement[0]),
			"digit": int(placement[1]),
			"technique": int(step["technique"]),
			"explanation": explanation,
		}

	for i in range(Types.CELLS):
		if clean[i] == 0:
			return {
				"cell": i,
				"digit": solution[i],
				"technique": T.NONE,
				"explanation":
				"Célula %s revelada: o %d é o valor correto." % [Types.cell_label(i), solution[i]],
			}
	return {}


## Procura o próximo passo lógico. Retorna {} se nenhuma técnica conhecida avançar.
## Passo: { technique, placements: [[cell, digit]], eliminations: [[cell, mask]], explanation }
static func find_step(board: CandidateBoard) -> Dictionary:
	var step: Dictionary = _find_naked_single(board)
	if step.is_empty():
		step = _find_hidden_single(board)
	if step.is_empty():
		step = _find_pointing(board)
	if step.is_empty():
		step = _find_claiming(board)
	if step.is_empty():
		step = _find_naked_pair(board)
	if step.is_empty():
		step = _find_hidden_pair(board)
	if step.is_empty():
		step = _find_naked_triple(board)
	if step.is_empty():
		step = _find_x_wing(board)
	return step


static func apply_step(board: CandidateBoard, step: Dictionary) -> void:
	for placement: Variant in step["placements"] as Array:
		var pair: Array = placement as Array
		board.place(int(pair[0]), int(pair[1]))
	for elimination: Variant in step["eliminations"] as Array:
		var pair: Array = elimination as Array
		board.eliminate(int(pair[0]), int(pair[1]))


static func _make_step(
	technique: int, placements: Array, eliminations: Array, explanation: String
) -> Dictionary:
	return {
		"technique": technique,
		"placements": placements,
		"eliminations": eliminations,
		"explanation": explanation,
	}


static func _find_naked_single(board: CandidateBoard) -> Dictionary:
	for i in range(Types.CELLS):
		if board.values[i] != 0:
			continue
		var digit: int = Types.single_digit(board.cands[i])
		if digit != 0:
			return _make_step(
				T.NAKED_SINGLE,
				[[i, digit]],
				[],
				(
					"A célula %s só aceita o %d: os outros números já estão na linha, coluna ou bloco."
					% [Types.cell_label(i), digit]
				),
			)
	return {}


static func _find_hidden_single(board: CandidateBoard) -> Dictionary:
	# Blocos primeiro (mais intuitivo para o jogador), depois linhas e colunas.
	var order: PackedInt32Array = PackedInt32Array()
	for u in range(18, 27):
		order.append(u)
	for u in range(18):
		order.append(u)
	for u in order:
		var unit_cells: PackedInt32Array = Types.unit(u)
		for d in range(1, 10):
			var b: int = Types.bit(d)
			var found: int = -1
			var count: int = 0
			for cell in unit_cells:
				if board.cands[cell] & b:
					count += 1
					found = cell
					if count > 1:
						break
			if count == 1:
				return _make_step(
					T.HIDDEN_SINGLE,
					[[found, d]],
					[],
					(
						"No %s, o %d só cabe na célula %s."
						% [Types.unit_label(u), d, Types.cell_label(found)]
					),
				)
	return {}


static func _find_pointing(board: CandidateBoard) -> Dictionary:
	for box_unit in range(18, 27):
		var box_cells: PackedInt32Array = Types.unit(box_unit)
		for d in range(1, 10):
			var b: int = Types.bit(d)
			var rows: Dictionary = {}
			var cols: Dictionary = {}
			for cell in box_cells:
				if board.cands[cell] & b:
					rows[Types.row_of(cell)] = true
					cols[Types.col_of(cell)] = true
			if rows.is_empty():
				continue
			var line_unit: int = -1
			if rows.size() == 1:
				line_unit = int(rows.keys()[0])
			elif cols.size() == 1:
				line_unit = Types.SIZE + int(cols.keys()[0])
			if line_unit == -1:
				continue
			var elims: Array = []
			for cell in Types.unit(line_unit):
				if Types.box_of(cell) + 18 != box_unit and board.cands[cell] & b:
					elims.append([cell, b])
			if not elims.is_empty():
				return _make_step(
					T.POINTING,
					[],
					elims,
					(
						"No %s, o %d só pode estar na %s; ele sai do resto dessa linha/coluna."
						% [Types.unit_label(box_unit), d, Types.unit_label(line_unit)]
					),
				)
	return {}


static func _find_claiming(board: CandidateBoard) -> Dictionary:
	for line_unit in range(18):
		var line_cells: PackedInt32Array = Types.unit(line_unit)
		for d in range(1, 10):
			var b: int = Types.bit(d)
			var boxes: Dictionary = {}
			for cell in line_cells:
				if board.cands[cell] & b:
					boxes[Types.box_of(cell)] = true
			if boxes.size() != 1:
				continue
			var box_unit: int = 18 + int(boxes.keys()[0])
			var elims: Array = []
			for cell in Types.unit(box_unit):
				if not line_cells.has(cell) and board.cands[cell] & b:
					elims.append([cell, b])
			if not elims.is_empty():
				return _make_step(
					T.CLAIMING,
					[],
					elims,
					(
						"Na %s, o %d só pode estar no %s; ele sai do resto desse bloco."
						% [Types.unit_label(line_unit), d, Types.unit_label(box_unit)]
					),
				)
	return {}


static func _find_naked_pair(board: CandidateBoard) -> Dictionary:
	for u in range(Types.UNIT_COUNT):
		var unit_cells: PackedInt32Array = Types.unit(u)
		for a_idx in range(unit_cells.size()):
			var a: int = unit_cells[a_idx]
			var mask: int = board.cands[a]
			if board.values[a] != 0 or Types.popcount(mask) != 2:
				continue
			for b_idx in range(a_idx + 1, unit_cells.size()):
				var b_cell: int = unit_cells[b_idx]
				if board.values[b_cell] != 0 or board.cands[b_cell] != mask:
					continue
				var elims: Array = []
				for cell in unit_cells:
					if cell != a and cell != b_cell and board.cands[cell] & mask:
						elims.append([cell, mask])
				if not elims.is_empty():
					var digits: PackedInt32Array = Types.digits_of(mask)
					return _make_step(
						T.NAKED_PAIR,
						[],
						elims,
						(
							"As células %s e %s do %s só aceitam %d e %d."
							% [
								Types.cell_label(a),
								Types.cell_label(b_cell),
								Types.unit_label(u),
								digits[0],
								digits[1],
							]
						),
					)
	return {}


static func _find_hidden_pair(board: CandidateBoard) -> Dictionary:
	for u in range(Types.UNIT_COUNT):
		var unit_cells: PackedInt32Array = Types.unit(u)
		var positions: Array[PackedInt32Array] = []
		for d in range(1, 10):
			var cells_with: PackedInt32Array = PackedInt32Array()
			for cell in unit_cells:
				if board.cands[cell] & Types.bit(d):
					cells_with.append(cell)
			positions.append(cells_with)
		for d1 in range(1, 10):
			var p1: PackedInt32Array = positions[d1 - 1]
			if p1.size() != 2:
				continue
			for d2 in range(d1 + 1, 10):
				if positions[d2 - 1] != p1:
					continue
				var pair_mask: int = Types.bit(d1) | Types.bit(d2)
				var elims: Array = []
				for cell in p1:
					var extra: int = board.cands[cell] & ~pair_mask
					if extra != 0:
						elims.append([cell, extra])
				if not elims.is_empty():
					return _make_step(
						T.HIDDEN_PAIR,
						[],
						elims,
						(
							"No %s, %d e %d só cabem em %s e %s."
							% [
								Types.unit_label(u),
								d1,
								d2,
								Types.cell_label(p1[0]),
								Types.cell_label(p1[1]),
							]
						),
					)
	return {}


static func _find_naked_triple(board: CandidateBoard) -> Dictionary:
	for u in range(Types.UNIT_COUNT):
		var unit_cells: PackedInt32Array = Types.unit(u)
		var pool: PackedInt32Array = PackedInt32Array()
		for cell in unit_cells:
			var count: int = Types.popcount(board.cands[cell])
			if board.values[cell] == 0 and count >= 2 and count <= 3:
				pool.append(cell)
		for i in range(pool.size()):
			for j in range(i + 1, pool.size()):
				for k in range(j + 1, pool.size()):
					var union_mask: int = (
						board.cands[pool[i]] | board.cands[pool[j]] | board.cands[pool[k]]
					)
					if Types.popcount(union_mask) != 3:
						continue
					var trio: PackedInt32Array = PackedInt32Array([pool[i], pool[j], pool[k]])
					var elims: Array = []
					for cell in unit_cells:
						if not trio.has(cell) and board.cands[cell] & union_mask:
							elims.append([cell, union_mask])
					if not elims.is_empty():
						return _make_step(
							T.NAKED_TRIPLE,
							[],
							elims,
							(
								"No %s, três células dividem apenas os números %s."
								% [Types.unit_label(u), _join_digits(union_mask)]
							),
						)
	return {}


static func _find_x_wing(board: CandidateBoard) -> Dictionary:
	for by_rows: bool in [true, false]:
		for d in range(1, 10):
			var b: int = Types.bit(d)
			var line_masks: PackedInt32Array = PackedInt32Array()
			for line in range(Types.SIZE):
				var pos_mask: int = 0
				for k in range(Types.SIZE):
					var cell: int = Types.index_of(line, k) if by_rows else Types.index_of(k, line)
					if board.cands[cell] & b:
						pos_mask |= 1 << k
				line_masks.append(pos_mask)
			for l1 in range(Types.SIZE):
				var m: int = line_masks[l1]
				if Types.popcount(m) != 2:
					continue
				for l2 in range(l1 + 1, Types.SIZE):
					if line_masks[l2] != m:
						continue
					var elims: Array = []
					for k in range(Types.SIZE):
						if not (m & (1 << k)):
							continue
						for other in range(Types.SIZE):
							if other == l1 or other == l2:
								continue
							var cell: int = (
								Types.index_of(other, k) if by_rows else Types.index_of(k, other)
							)
							if board.cands[cell] & b:
								elims.append([cell, b])
					if not elims.is_empty():
						var kind: String = "linhas" if by_rows else "colunas"
						return _make_step(
							T.X_WING,
							[],
							elims,
							(
								"X-Wing do %d nas %s %d e %d: ele sai das demais células cruzadas."
								% [d, kind, l1 + 1, l2 + 1]
							),
						)
	return {}


static func _join_digits(mask: int) -> String:
	var parts: PackedStringArray = PackedStringArray()
	for d in Types.digits_of(mask):
		parts.append(str(d))
	return ", ".join(parts)


## Tabuleiro com valores + máscara de candidatos por célula.
class CandidateBoard:
	extends RefCounted

	var values: PackedInt32Array
	var cands: PackedInt32Array

	static func from_values(board: PackedInt32Array) -> CandidateBoard:
		if not Types.is_board_consistent(board):
			return null
		var cb: CandidateBoard = CandidateBoard.new()
		cb.values = board.duplicate()
		cb.cands = Types.empty_board()
		for i in range(Types.CELLS):
			if cb.values[i] != 0:
				continue
			var used: int = 0
			for peer in Types.peers(i):
				var v: int = cb.values[peer]
				if v != 0:
					used |= Types.bit(v)
			cb.cands[i] = Types.ALL_MASK & ~used
		return cb

	func place(index: int, digit: int) -> void:
		values[index] = digit
		cands[index] = 0
		var b: int = Types.bit(digit)
		for peer in Types.peers(index):
			cands[peer] &= ~b

	func eliminate(index: int, mask: int) -> void:
		cands[index] &= ~mask

	func is_complete() -> bool:
		return not values.has(0)

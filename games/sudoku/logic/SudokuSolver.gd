extends RefCounted
## Solver de Sudoku por backtracking com bitmasks + heurística MRV
## (célula com menos candidatos primeiro), inspirado na abordagem CSP/AC-3.
##
## Usado para: resolver, contar soluções com limite (garantia de unicidade) e
## gerar grades completas aleatórias e determinísticas por semente.

const Types = preload("res://games/sudoku/logic/SudokuTypes.gd")


## Retorna a solução (81 células) ou array vazio se não houver solução.
static func solve(board: PackedInt32Array) -> PackedInt32Array:
	var ctx: SearchContext = SearchContext.create(board)
	if ctx == null:
		return PackedInt32Array()
	ctx.limit = 1
	ctx.search()
	return ctx.first_solution


## Conta soluções até `limit` (2 basta para verificar unicidade).
static func count_solutions(board: PackedInt32Array, limit: int = 2) -> int:
	var ctx: SearchContext = SearchContext.create(board)
	if ctx == null:
		return 0
	ctx.limit = maxi(1, limit)
	ctx.search()
	return ctx.solutions


static func has_unique_solution(board: PackedInt32Array) -> bool:
	return count_solutions(board, 2) == 1


## Gera uma grade completa válida, determinística para o mesmo estado do RNG.
static func generate_full_grid(rng: RandomNumberGenerator) -> PackedInt32Array:
	var ctx: SearchContext = SearchContext.create(Types.empty_board())
	ctx.limit = 1
	ctx.rng = rng
	ctx.search()
	return ctx.first_solution


class SearchContext:
	extends RefCounted

	var cells: PackedInt32Array
	var row_used: PackedInt32Array
	var col_used: PackedInt32Array
	var box_used: PackedInt32Array
	var limit: int = 2
	var solutions: int = 0
	var first_solution: PackedInt32Array = PackedInt32Array()
	var rng: RandomNumberGenerator

	static func create(board: PackedInt32Array) -> SearchContext:
		if not Types.is_board_consistent(board):
			return null
		var ctx: SearchContext = SearchContext.new()
		ctx.cells = board.duplicate()
		ctx.row_used = PackedInt32Array([0, 0, 0, 0, 0, 0, 0, 0, 0])
		ctx.col_used = ctx.row_used.duplicate()
		ctx.box_used = ctx.row_used.duplicate()
		for i in range(Types.CELLS):
			var value: int = ctx.cells[i]
			if value != 0:
				var b: int = Types.bit(value)
				ctx.row_used[Types.row_of(i)] |= b
				ctx.col_used[Types.col_of(i)] |= b
				ctx.box_used[Types.box_of(i)] |= b
		return ctx

	func search() -> bool:
		var best_cell: int = -1
		var best_mask: int = 0
		var best_count: int = 10
		for i in range(Types.CELLS):
			if cells[i] != 0:
				continue
			var mask: int = (
				Types.ALL_MASK
				& ~(
					row_used[Types.row_of(i)]
					| col_used[Types.col_of(i)]
					| box_used[Types.box_of(i)]
				)
			)
			var count: int = Types.popcount(mask)
			if count == 0:
				return false
			if count < best_count:
				best_count = count
				best_cell = i
				best_mask = mask
				if count == 1:
					break

		if best_cell == -1:
			solutions += 1
			if first_solution.is_empty():
				first_solution = cells.duplicate()
			return solutions >= limit

		var digits: PackedInt32Array = Types.digits_of(best_mask)
		if rng != null:
			digits = digits.duplicate()
			_shuffle(digits)

		var r: int = Types.row_of(best_cell)
		var c: int = Types.col_of(best_cell)
		var bx: int = Types.box_of(best_cell)
		for d in digits:
			var b: int = Types.bit(d)
			cells[best_cell] = d
			row_used[r] |= b
			col_used[c] |= b
			box_used[bx] |= b
			var done: bool = search()
			cells[best_cell] = 0
			row_used[r] &= ~b
			col_used[c] &= ~b
			box_used[bx] &= ~b
			if done:
				return true
		return false

	func _shuffle(values: PackedInt32Array) -> void:
		for i in range(values.size() - 1, 0, -1):
			var j: int = rng.randi_range(0, i)
			var tmp: int = values[i]
			values[i] = values[j]
			values[j] = tmp

extends RefCounted
## Constantes, enums e configurações do Campo Minado (RefCounted puro, sem class_name).

enum MatchStatus { PLAYING, WON, LOST }
enum ToolMode { REVEAL, FLAG }

const GAME_ID: String = "minesweeper"
const SAVE_VERSION: int = 1


static func config_for(difficulty: CoreTypes.Difficulty) -> Dictionary:
	match difficulty:
		CoreTypes.Difficulty.EASY:
			return {
				"cols": 8,
				"rows": 10,
				"mines": 10,
				"max_hints": 3,
				"label": "8×10 • 10 minas",
			}
		CoreTypes.Difficulty.HARD:
			return {
				"cols": 12,
				"rows": 18,
				"mines": 46,
				"max_hints": 1,
				"label": "12×18 • 46 minas",
			}
		_:
			return {
				"cols": 10,
				"rows": 14,
				"mines": 26,
				"max_hints": 2,
				"label": "10×14 • 26 minas",
			}


static func index_of(row: int, col: int, cols: int) -> int:
	return row * cols + col


@warning_ignore("integer_division")
static func row_of(cell_index: int, cols: int) -> int:
	if cols <= 0:
		return 0
	return cell_index / cols


static func col_of(cell_index: int, cols: int) -> int:
	if cols <= 0:
		return 0
	return cell_index % cols


static func build_neighbor_table(cols: int, rows: int) -> Array[PackedInt32Array]:
	var table: Array[PackedInt32Array] = []
	var total: int = cols * rows
	for idx in range(total):
		var row: int = row_of(idx, cols)
		var col: int = col_of(idx, cols)
		var nbrs: PackedInt32Array = PackedInt32Array()
		for dr in range(-1, 2):
			for dc in range(-1, 2):
				if dr == 0 and dc == 0:
					continue
				var nr: int = row + dr
				var nc: int = col + dc
				if nr >= 0 and nr < rows and nc >= 0 and nc < cols:
					nbrs.append(nr * cols + nc)
		table.append(nbrs)
	return table


static func compute_adjacent_counts(
	cols: int,
	rows: int,
	mines: PackedByteArray,
	neighbors: Array[PackedInt32Array],
) -> PackedInt32Array:
	var total: int = cols * rows
	var counts: PackedInt32Array = PackedInt32Array()
	var err: Error = counts.resize(total)
	if err != OK:
		return PackedInt32Array()
	counts.fill(0)
	for idx in range(total):
		if mines[idx] == 1:
			counts[idx] = -1
			continue
		var adj: int = 0
		for nbr in neighbors[idx]:
			if mines[nbr] == 1:
				adj += 1
		counts[idx] = adj
	return counts

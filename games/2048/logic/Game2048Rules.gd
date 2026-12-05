extends RefCounted
## Regras puras do 2048: compactação, fusão única por turno e detecção de fim de jogo.

const Types = preload("res://games/2048/logic/Game2048Types.gd")


static func apply_move(board: PackedInt32Array, board_size: int, direction: int) -> Dictionary:
	var expected: int = board_size * board_size
	if board_size <= 0 or board.size() != expected:
		return _empty_move_result(board)

	var new_board: PackedInt32Array = Types.empty_board(board_size)
	var score_gained: int = 0
	var movements: Array[Dictionary] = []
	var merges: Array[Dictionary] = []

	for line_idx in range(board_size):
		var indices: PackedInt32Array = _line_indices(board_size, line_idx, direction)
		var items: Array[Dictionary] = []
		for pos in indices:
			var val: int = board[pos]
			if val > 0:
				items.append({"from": pos, "value": val})

		var dest_cursor: int = 0
		var i: int = 0
		while i < items.size():
			var first: Dictionary = items[i]
			var first_val: int = int(first["value"])
			var dest_idx: int = indices[dest_cursor]

			if i + 1 < items.size() and int(items[i + 1]["value"]) == first_val:
				var second: Dictionary = items[i + 1]
				var merged_val: int = first_val * 2
				new_board[dest_idx] = merged_val
				score_gained += merged_val
				(
					movements
					. append(
						{
							"from": int(first["from"]),
							"to": dest_idx,
							"value": first_val,
							"merged": true,
						}
					)
				)
				(
					movements
					. append(
						{
							"from": int(second["from"]),
							"to": dest_idx,
							"value": first_val,
							"merged": true,
						}
					)
				)
				merges.append({"index": dest_idx, "value": merged_val})
				dest_cursor += 1
				i += 2
			else:
				new_board[dest_idx] = first_val
				(
					movements
					. append(
						{
							"from": int(first["from"]),
							"to": dest_idx,
							"value": first_val,
							"merged": false,
						}
					)
				)
				dest_cursor += 1
				i += 1

	var moved: bool = false
	for idx in range(expected):
		if new_board[idx] != board[idx]:
			moved = true
			break

	return {
		"board": new_board,
		"moved": moved,
		"score_gained": score_gained,
		"movements": movements,
		"merges": merges,
	}


static func get_empty_cells(board: PackedInt32Array) -> PackedInt32Array:
	var empty: PackedInt32Array = PackedInt32Array()
	for idx in range(board.size()):
		if board[idx] == 0:
			empty.append(idx)
	return empty


static func get_max_tile(board: PackedInt32Array) -> int:
	var best: int = 0
	for val in board:
		if val > best:
			best = val
	return best


static func has_valid_moves(board: PackedInt32Array, board_size: int) -> bool:
	var expected: int = board_size * board_size
	if board_size <= 0 or board.size() != expected:
		return false
	for r in range(board_size):
		for c in range(board_size):
			var idx: int = Types.index_of(r, c, board_size)
			var val: int = board[idx]
			if val == 0:
				return true
			if c + 1 < board_size and board[Types.index_of(r, c + 1, board_size)] == val:
				return true
			if r + 1 < board_size and board[Types.index_of(r + 1, c, board_size)] == val:
				return true
	return false


static func _line_indices(board_size: int, line_idx: int, direction: int) -> PackedInt32Array:
	var indices: PackedInt32Array = PackedInt32Array()
	match direction:
		Types.Direction.LEFT:
			for c in range(board_size):
				indices.append(Types.index_of(line_idx, c, board_size))
		Types.Direction.RIGHT:
			for step in range(board_size):
				var c: int = board_size - 1 - step
				indices.append(Types.index_of(line_idx, c, board_size))
		Types.Direction.UP:
			for r in range(board_size):
				indices.append(Types.index_of(r, line_idx, board_size))
		Types.Direction.DOWN:
			for step in range(board_size):
				var r: int = board_size - 1 - step
				indices.append(Types.index_of(r, line_idx, board_size))
	return indices


static func _empty_move_result(board: PackedInt32Array) -> Dictionary:
	return {
		"board": board.duplicate(),
		"moved": false,
		"score_gained": 0,
		"movements": [],
		"merges": [],
	}

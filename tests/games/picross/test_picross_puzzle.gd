extends TestCase

const Types = preload("res://games/picross/logic/PicrossTypes.gd")
const PuzzleScript = preload("res://games/picross/logic/PicrossPuzzle.gd")


func test_from_ascii_computes_clues_and_supports_rectangular() -> void:
	var rows: PackedStringArray = PackedStringArray(
		[
			"#.#.#.",
			"######",
			".####.",
			"..##..",
			"......",
		]
	)
	var puzzle: PuzzleScript = (
		PuzzleScript
		. from_ascii(
			"rect_test",
			"Retângulo",
			rows,
			CoreTypes.Difficulty.MEDIUM,
		)
	)
	assert_not_null(puzzle)
	assert_eq(puzzle.width, 6)
	assert_eq(puzzle.height, 5)
	assert_eq(puzzle.row_clues[0], PackedInt32Array([1, 1, 1]))
	assert_eq(puzzle.row_clues[1], PackedInt32Array([6]))
	assert_eq(puzzle.row_clues[4], PackedInt32Array([0]))
	assert_eq(puzzle.col_clues[0], PackedInt32Array([2]))
	assert_eq(puzzle.col_clues[2], PackedInt32Array([4]))
	assert_eq(puzzle.max_row_clue_count, 3)


func test_rejects_invalid_dimensions_or_empty_grid() -> void:
	var too_small: PackedStringArray = PackedStringArray(["##", "##"])
	assert_null(PuzzleScript.from_ascii("small", "Small", too_small))

	var all_empty: PackedStringArray = PackedStringArray(
		[
			".....",
			".....",
			".....",
			".....",
			".....",
		]
	)
	assert_null(PuzzleScript.from_ascii("empty", "Empty", all_empty))


func test_json_roundtrip_and_community_pack_schema() -> void:
	var rows: PackedStringArray = PackedStringArray(
		[
			".#.#.",
			"#####",
			"#####",
			".###.",
			"..#..",
		]
	)
	var puzzle: PuzzleScript = (
		PuzzleScript
		. from_ascii(
			"heart",
			"Coração",
			rows,
			CoreTypes.Difficulty.EASY,
			"Símbolos",
			"Comunidade",
			Types.PuzzleSource.CUSTOM,
		)
	)
	assert_not_null(puzzle)

	var json_str: String = puzzle.to_json()
	var restored: PuzzleScript = PuzzleScript.from_json(json_str)
	assert_not_null(restored)
	assert_eq(restored.id, "heart")
	assert_eq(restored.author, "Comunidade")
	assert_eq(restored.to_ascii_rows(), rows)

	var pack_dict: Dictionary = {
		"schema_version": Types.SCHEMA_VERSION,
		"pack_id": "community_vol1",
		"title": "Pacote Comunidade",
		"puzzles": [puzzle.to_dict()],
	}
	var pack_res: Dictionary = PuzzleScript.parse_pack_json(JSON.stringify(pack_dict))
	assert_true(bool(pack_res["ok"]))
	assert_eq((pack_res["puzzles"] as Array).size(), 1)


func test_clue_completion_marks_anchored_runs() -> void:
	var rows: PackedStringArray = PackedStringArray(
		[
			"##.##",
			".....",
			"#####",
			".....",
			"#####",
		]
	)
	var puzzle: PuzzleScript = PuzzleScript.from_ascii("clues", "Pistas", rows)
	assert_not_null(puzzle)

	var board: PackedByteArray = PackedByteArray()
	board.resize(25)
	board.fill(Types.CellState.EMPTY)
	# Primeiro bloco completo seguido de X na coluna 2, restante ainda vazio
	board[0] = Types.CellState.FILLED
	board[1] = Types.CellState.FILLED
	board[2] = Types.CellState.CROSSED
	var partial: PackedByteArray = puzzle.get_row_clue_completion(board, 0)
	assert_eq(partial, PackedByteArray([1, 0]))

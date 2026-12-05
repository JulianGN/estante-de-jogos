extends RefCounted
## Value Object imutável de um quebra-cabeça Picross + suporte a schema JSON de pacotes.

const Types = preload("res://games/picross/logic/PicrossTypes.gd")
const PuzzleScript = preload("res://games/picross/logic/PicrossPuzzle.gd")

var id: String = ""
var title: String = ""
var author: String = "Estante"
var category: String = "Clássicos"
var difficulty: CoreTypes.Difficulty = CoreTypes.Difficulty.MEDIUM
var source: Types.PuzzleSource = Types.PuzzleSource.CATALOG
var width: int = 0
var height: int = 0
var solution: PackedByteArray = PackedByteArray()
var row_clues: Array[PackedInt32Array] = []
var col_clues: Array[PackedInt32Array] = []
var max_row_clue_count: int = 1
var max_col_clue_count: int = 1
var filled_total: int = 0


static func from_ascii(
	puzzle_id: String,
	puzzle_title: String,
	rows: PackedStringArray,
	puzzle_difficulty: CoreTypes.Difficulty = CoreTypes.Difficulty.MEDIUM,
	puzzle_category: String = "Clássicos",
	puzzle_author: String = "Estante",
	puzzle_source: Types.PuzzleSource = Types.PuzzleSource.CATALOG,
) -> PuzzleScript:
	var h: int = rows.size()
	if h < Types.MIN_DIMENSION or h > Types.MAX_DIMENSION:
		return null
	var w: int = rows[0].length()
	if not Types.is_valid_dimensions(w, h):
		return null

	var bits: PackedByteArray = PackedByteArray()
	bits.resize(w * h)
	for r: int in range(h):
		var line: String = rows[r]
		if line.length() != w:
			return null
		for c: int in range(w):
			var ch: String = line.substr(c, 1)
			if ch == "#" or ch == "1":
				bits[r * w + c] = 1
			elif ch == "." or ch == "0" or ch == " ":
				bits[r * w + c] = 0
			else:
				return null

	return _build_instance(
		puzzle_id,
		puzzle_title,
		puzzle_author,
		puzzle_category,
		puzzle_difficulty,
		puzzle_source,
		w,
		h,
		bits,
	)


static func from_bits(
	puzzle_id: String,
	puzzle_title: String,
	w: int,
	h: int,
	bits: PackedByteArray,
	puzzle_difficulty: CoreTypes.Difficulty = CoreTypes.Difficulty.MEDIUM,
	puzzle_source: Types.PuzzleSource = Types.PuzzleSource.PROCEDURAL,
	puzzle_category: String = "Aleatório",
	puzzle_author: String = "Gerador",
) -> PuzzleScript:
	if not Types.is_valid_dimensions(w, h):
		return null
	if bits.size() != w * h:
		return null
	var clean_bits: PackedByteArray = PackedByteArray()
	clean_bits.resize(w * h)
	for i: int in range(w * h):
		clean_bits[i] = 1 if bits[i] != 0 else 0
	return _build_instance(
		puzzle_id,
		puzzle_title,
		puzzle_author,
		puzzle_category,
		puzzle_difficulty,
		puzzle_source,
		w,
		h,
		clean_bits,
	)


static func from_dict(raw: Dictionary) -> PuzzleScript:
	var version: int = int(raw.get("schema_version", Types.SCHEMA_VERSION))
	if version != Types.SCHEMA_VERSION:
		return null
	var raw_rows: Variant = raw.get("rows", [])
	if not raw_rows is Array:
		return null
	var rows_arr: Array = raw_rows as Array
	var rows: PackedStringArray = PackedStringArray()
	for entry: Variant in rows_arr:
		rows.append(str(entry))
	if rows.is_empty():
		return null

	var w: int = rows[0].length()
	var h: int = rows.size()
	var diff_str: String = str(raw.get("difficulty", ""))
	var diff: CoreTypes.Difficulty = (
		CoreTypes.difficulty_from_key(diff_str)
		if not diff_str.is_empty()
		else Types.infer_difficulty(w, h)
	)
	var src: Types.PuzzleSource = Types.source_from_key(str(raw.get("source", "custom")))
	var p_id: String = str(raw.get("id", "custom_puzzle")).strip_edges()
	var p_title: String = str(raw.get("title", "Desenho")).strip_edges()
	var p_author: String = str(raw.get("author", "Comunidade")).strip_edges()
	var p_category: String = str(raw.get("category", "Clássicos")).strip_edges()
	return from_ascii(p_id, p_title, rows, diff, p_category, p_author, src)


static func from_json(json_text: String) -> PuzzleScript:
	var json: JSON = JSON.new()
	if json.parse(json_text) != OK or not json.data is Dictionary:
		return null
	return from_dict(json.data as Dictionary)


static func parse_pack_json(json_text: String) -> Dictionary:
	var errors: PackedStringArray = PackedStringArray()
	var json: JSON = JSON.new()
	if json.parse(json_text) != OK or not json.data is Dictionary:
		errors.append("JSON inválido para pacote de Picross.")
		return {"ok": false, "pack_id": "", "title": "", "puzzles": [], "errors": errors}

	var data: Dictionary = json.data as Dictionary
	var version: int = int(data.get("schema_version", Types.SCHEMA_VERSION))
	if version != Types.SCHEMA_VERSION:
		errors.append("Versão de schema não suportada: %d." % version)
		return {"ok": false, "pack_id": "", "title": "", "puzzles": [], "errors": errors}

	var pack_id: String = str(data.get("pack_id", "")).strip_edges()
	var pack_title: String = str(data.get("title", "Pacote")).strip_edges()
	var raw_puzzles: Variant = data.get("puzzles", [])
	if not raw_puzzles is Array:
		errors.append("Campo 'puzzles' deve ser uma lista.")
		return {
			"ok": false,
			"pack_id": pack_id,
			"title": pack_title,
			"puzzles": [],
			"errors": errors,
		}

	var puzzles: Array = []
	var list: Array = raw_puzzles as Array
	for idx: int in range(list.size()):
		var item: Variant = list[idx]
		if not item is Dictionary:
			errors.append("Puzzle na posição %d não é um objeto." % idx)
			continue
		var parsed: PuzzleScript = from_dict(item as Dictionary)
		if parsed == null:
			errors.append("Puzzle inválido na posição %d." % idx)
		else:
			puzzles.append(parsed)

	return {
		"ok": errors.is_empty() and not puzzles.is_empty(),
		"pack_id": pack_id,
		"title": pack_title,
		"puzzles": puzzles,
		"errors": errors,
	}


static func compute_line_clues(line: PackedByteArray) -> PackedInt32Array:
	var clues: PackedInt32Array = PackedInt32Array()
	var run: int = 0
	for val: int in line:
		if val != 0:
			run += 1
		elif run > 0:
			clues.append(run)
			run = 0
	if run > 0:
		clues.append(run)
	if clues.is_empty():
		clues.append(0)
	return clues


static func extract_filled_runs(states: PackedByteArray) -> PackedInt32Array:
	var runs: PackedInt32Array = PackedInt32Array()
	var run: int = 0
	for state: int in states:
		if state == Types.CellState.FILLED:
			run += 1
		elif run > 0:
			runs.append(run)
			run = 0
	if run > 0:
		runs.append(run)
	if runs.is_empty():
		runs.append(0)
	return runs


static func _build_instance(
	puzzle_id: String,
	puzzle_title: String,
	puzzle_author: String,
	puzzle_category: String,
	puzzle_difficulty: CoreTypes.Difficulty,
	puzzle_source: Types.PuzzleSource,
	w: int,
	h: int,
	bits: PackedByteArray,
) -> PuzzleScript:
	var total: int = 0
	for b: int in bits:
		if b != 0:
			total += 1
	if total <= 0:
		return null

	var puzzle: PuzzleScript = PuzzleScript.new()
	puzzle.id = puzzle_id if not puzzle_id.is_empty() else "puzzle"
	puzzle.title = puzzle_title if not puzzle_title.is_empty() else "Desenho"
	puzzle.author = puzzle_author if not puzzle_author.is_empty() else "Estante"
	puzzle.category = puzzle_category if not puzzle_category.is_empty() else "Clássicos"
	puzzle.difficulty = puzzle_difficulty
	puzzle.source = puzzle_source
	puzzle.width = w
	puzzle.height = h
	puzzle.solution = bits
	puzzle.filled_total = total
	puzzle._compute_all_clues()
	return puzzle


func get_cell(row: int, col: int) -> int:
	if row < 0 or row >= height or col < 0 or col >= width:
		return 0
	return int(solution[row * width + col])


func to_ascii_rows() -> PackedStringArray:
	var rows: PackedStringArray = PackedStringArray()
	for r: int in range(height):
		var line: String = ""
		for c: int in range(width):
			line += "#" if solution[r * width + c] != 0 else "."
		rows.append(line)
	return rows


func to_dict() -> Dictionary:
	var rows_arr: Array[String] = []
	for row_str: String in to_ascii_rows():
		rows_arr.append(row_str)
	return {
		"schema_version": Types.SCHEMA_VERSION,
		"id": id,
		"title": title,
		"author": author,
		"category": category,
		"difficulty": CoreTypes.difficulty_to_key(difficulty),
		"source": Types.source_to_key(source),
		"width": width,
		"height": height,
		"rows": rows_arr,
	}


func to_json() -> String:
	return JSON.stringify(to_dict(), "\t")


func row_matches_clues(board: PackedByteArray, row: int) -> bool:
	if row < 0 or row >= height or board.size() != width * height:
		return false
	var states: PackedByteArray = _extract_row_states(board, row)
	return extract_filled_runs(states) == row_clues[row]


func col_matches_clues(board: PackedByteArray, col: int) -> bool:
	if col < 0 or col >= width or board.size() != width * height:
		return false
	var states: PackedByteArray = _extract_col_states(board, col)
	return extract_filled_runs(states) == col_clues[col]


func matches_all_clues(board: PackedByteArray) -> bool:
	if board.size() != width * height:
		return false
	for r: int in range(height):
		if not row_matches_clues(board, r):
			return false
	for c: int in range(width):
		if not col_matches_clues(board, c):
			return false
	return true


func get_row_clue_completion(board: PackedByteArray, row: int) -> PackedByteArray:
	if row < 0 or row >= height or board.size() != width * height:
		return PackedByteArray()
	return _compute_clue_completion(_extract_row_states(board, row), row_clues[row])


func get_col_clue_completion(board: PackedByteArray, col: int) -> PackedByteArray:
	if col < 0 or col >= width or board.size() != width * height:
		return PackedByteArray()
	return _compute_clue_completion(_extract_col_states(board, col), col_clues[col])


func _compute_all_clues() -> void:
	row_clues.clear()
	col_clues.clear()
	max_row_clue_count = 1
	max_col_clue_count = 1

	for r: int in range(height):
		var line: PackedByteArray = PackedByteArray()
		line.resize(width)
		for c: int in range(width):
			line[c] = solution[r * width + c]
		var clues: PackedInt32Array = compute_line_clues(line)
		row_clues.append(clues)
		max_row_clue_count = maxi(max_row_clue_count, clues.size())

	for c: int in range(width):
		var line: PackedByteArray = PackedByteArray()
		line.resize(height)
		for r: int in range(height):
			line[r] = solution[r * width + c]
		var clues: PackedInt32Array = compute_line_clues(line)
		col_clues.append(clues)
		max_col_clue_count = maxi(max_col_clue_count, clues.size())


func _extract_row_states(board: PackedByteArray, row: int) -> PackedByteArray:
	var states: PackedByteArray = PackedByteArray()
	states.resize(width)
	var offset: int = row * width
	for c: int in range(width):
		states[c] = board[offset + c]
	return states


func _extract_col_states(board: PackedByteArray, col: int) -> PackedByteArray:
	var states: PackedByteArray = PackedByteArray()
	states.resize(height)
	for r: int in range(height):
		states[r] = board[r * width + col]
	return states


func _compute_clue_completion(
	states: PackedByteArray,
	clues: PackedInt32Array,
) -> PackedByteArray:
	var done: PackedByteArray = PackedByteArray()
	done.resize(clues.size())
	done.fill(0)

	if extract_filled_runs(states) == clues:
		done.fill(1)
		return done

	if clues.size() == 1 and clues[0] == 0:
		return done

	var n: int = states.size()
	var left_clue: int = 0
	var i: int = 0
	while i < n and left_clue < clues.size():
		if states[i] == Types.CellState.EMPTY:
			break
		if states[i] == Types.CellState.CROSSED:
			i += 1
			continue
		var run_start: int = i
		while i < n and states[i] == Types.CellState.FILLED:
			i += 1
		if i < n and states[i] == Types.CellState.EMPTY:
			break
		var run_len: int = i - run_start
		if run_len == clues[left_clue]:
			done[left_clue] = 1
			left_clue += 1
		else:
			break

	var right_clue: int = clues.size() - 1
	var j: int = n - 1
	while j >= 0 and right_clue >= left_clue:
		if states[j] == Types.CellState.EMPTY:
			break
		if states[j] == Types.CellState.CROSSED:
			j -= 1
			continue
		var run_end: int = j
		while j >= 0 and states[j] == Types.CellState.FILLED:
			j -= 1
		if j >= 0 and states[j] == Types.CellState.EMPTY:
			break
		var run_len: int = run_end - j
		if run_len == clues[right_clue]:
			done[right_clue] = 1
			right_clue -= 1
		else:
			break

	return done

extends RefCounted
## Catálogo determinístico de 12 fases do Aqueduto (4x4, 5x5 e 6x6).
## Cada fase é uma árvore geradora conexa garantidamente solúvel, com par exato.

const Types = preload("res://games/pipes/logic/PipesTypes.gd")
const BoardState = preload("res://games/pipes/logic/PipesBoardState.gd")


static func get_all_levels() -> Array[Dictionary]:
	return [
		# --- FÁCIL (4x4) ---
		{
			"id": "easy_01_nascente",
			"title": "Nascente",
			"difficulty": Types.DIFFICULTY_EASY,
			"cols": 4,
			"rows": 4,
			"seed": 1011,
		},
		{
			"id": "easy_02_ramo",
			"title": "Primeiro Ramo",
			"difficulty": Types.DIFFICULTY_EASY,
			"cols": 4,
			"rows": 4,
			"seed": 2027,
		},
		{
			"id": "easy_03_poco",
			"title": "Canto do Poço",
			"difficulty": Types.DIFFICULTY_EASY,
			"cols": 4,
			"rows": 4,
			"seed": 3049,
		},
		{
			"id": "easy_04_chafariz",
			"title": "Chafariz",
			"difficulty": Types.DIFFICULTY_EASY,
			"cols": 4,
			"rows": 4,
			"seed": 4073,
		},
		# --- MÉDIO (5x5) ---
		{
			"id": "med_01_ponte",
			"title": "Ponte das Águas",
			"difficulty": Types.DIFFICULTY_MEDIUM,
			"cols": 5,
			"rows": 5,
			"seed": 5099,
		},
		{
			"id": "med_02_cruzamento",
			"title": "Encruzilhada",
			"difficulty": Types.DIFFICULTY_MEDIUM,
			"cols": 5,
			"rows": 5,
			"seed": 6121,
		},
		{
			"id": "med_03_jardim",
			"title": "Jardim Antigo",
			"difficulty": Types.DIFFICULTY_MEDIUM,
			"cols": 5,
			"rows": 5,
			"seed": 7151,
		},
		{
			"id": "med_04_reservatorio",
			"title": "Reservatório",
			"difficulty": Types.DIFFICULTY_MEDIUM,
			"cols": 5,
			"rows": 5,
			"seed": 8179,
		},
		# --- DIFÍCIL (6x6) ---
		{
			"id": "hard_01_cisterna",
			"title": "Cisterna",
			"difficulty": Types.DIFFICULTY_HARD,
			"cols": 6,
			"rows": 6,
			"seed": 9203,
		},
		{
			"id": "hard_02_galeria",
			"title": "Galeria Real",
			"difficulty": Types.DIFFICULTY_HARD,
			"cols": 6,
			"rows": 6,
			"seed": 10247,
		},
		{
			"id": "hard_03_eclusa",
			"title": "Grande Eclusa",
			"difficulty": Types.DIFFICULTY_HARD,
			"cols": 6,
			"rows": 6,
			"seed": 11273,
		},
		{
			"id": "hard_04_central",
			"title": "Aqueduto Central",
			"difficulty": Types.DIFFICULTY_HARD,
			"cols": 6,
			"rows": 6,
			"seed": 12301,
		},
	]


static func get_levels_by_difficulty(difficulty: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for lvl: Dictionary in get_all_levels():
		if int(lvl["difficulty"]) == difficulty:
			out.append(lvl)
	return out


static func find_level(level_id: String) -> Dictionary:
	var wanted: String = level_id.strip_edges()
	for lvl: Dictionary in get_all_levels():
		if str(lvl["id"]) == wanted:
			return lvl
	return {}


static func find_index(level_id: String) -> int:
	var levels: Array[Dictionary] = get_all_levels()
	for i in range(levels.size()):
		if str(levels[i]["id"]) == level_id:
			return i
	return -1


static func get_next_level_id(current_id: String) -> String:
	var levels: Array[Dictionary] = get_all_levels()
	var idx: int = find_index(current_id)
	if idx == -1 or idx + 1 >= levels.size():
		return ""
	return str(levels[idx + 1]["id"])


static func get_first_level_id() -> String:
	var all: Array[Dictionary] = get_all_levels()
	return str(all[0]["id"]) if not all.is_empty() else ""


## Constrói o estado inicial embaralhado da fase e calcula o par exato de giros.
static func build_state(level_data: Dictionary) -> RefCounted:
	var cols: int = maxi(2, int(level_data.get("cols", 4)))
	var rows: int = maxi(2, int(level_data.get("rows", 4)))
	var seed_val: int = int(level_data.get("seed", 101))
	var n: int = cols * rows

	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_val

	var base_masks: PackedInt32Array = PackedInt32Array()
	base_masks.resize(n)
	base_masks.fill(0)

	var visited: PackedByteArray = PackedByteArray()
	visited.resize(n)
	visited.fill(0)

	@warning_ignore("integer_division")
	var src_col: int = cols / 2
	@warning_ignore("integer_division")
	var src_row: int = rows / 2
	var source_idx: int = src_row * cols + src_col

	# Gera uma árvore geradora aleatória (DFS com ramificação natural).
	var stack: PackedInt32Array = PackedInt32Array([source_idx])
	visited[source_idx] = 1
	while not stack.is_empty():
		var pick_pos: int = stack.size() - 1
		# Mistura ocasionalmente para criar mais curvas e junções em T.
		if stack.size() > 1 and rng.randf() < 0.35:
			pick_pos = rng.randi_range(0, stack.size() - 1)
		var cur: int = stack[pick_pos]
		var cc: int = cur % cols
		@warning_ignore("integer_division")
		var cr: int = cur / cols

		var neighbors: Array[Dictionary] = []
		for dir_bit: int in Types.ALL_DIRS:
			var delta: Vector2i = Types.dir_delta(dir_bit)
			var nc: int = cc + delta.x
			var nr: int = cr + delta.y
			if nc < 0 or nc >= cols or nr < 0 or nr >= rows:
				continue
			var nb_idx: int = nr * cols + nc
			if visited[nb_idx] == 0:
				neighbors.append({"idx": nb_idx, "dir": dir_bit})

		if neighbors.is_empty():
			stack.remove_at(pick_pos)
			continue

		var chosen: Dictionary = neighbors[rng.randi_range(0, neighbors.size() - 1)]
		var next_idx: int = int(chosen["idx"])
		var dir_bit: int = int(chosen["dir"])
		base_masks[cur] |= dir_bit
		base_masks[next_idx] |= Types.opposite_dir(dir_bit)
		visited[next_idx] = 1
		stack.append(next_idx)

	var fixed_flags: PackedByteArray = PackedByteArray()
	fixed_flags.resize(n)
	fixed_flags.fill(0)
	fixed_flags[source_idx] = 1  # Fonte central fica fixa como referência visual.

	var terminal_flags: PackedByteArray = PackedByteArray()
	terminal_flags.resize(n)
	terminal_flags.fill(0)
	for i in range(n):
		if i != source_idx and Types.connection_count(base_masks[i]) == 1:
			terminal_flags[i] = 1

	var rotations: PackedInt32Array = PackedInt32Array()
	rotations.resize(n)
	rotations.fill(0)

	# Embaralha orientações das peças móveis evitando que a fase comece resolvida.
	for i in range(n):
		if fixed_flags[i] != 0 or base_masks[i] == 0:
			continue
		var kind: Types.PipeKind = Types.kind_from_mask(base_masks[i])
		if kind == Types.PipeKind.CROSS:
			continue
		if rng.randf() < 0.78:
			rotations[i] = rng.randi_range(1, 3)
			if kind == Types.PipeKind.STRAIGHT and rotations[i] == 2:
				rotations[i] = 1

	var st: RefCounted = BoardState.create(
		cols, rows, source_idx, base_masks, rotations, fixed_flags, terminal_flags
	)
	if st.is_won():
		# Garante que ao menos uma peça móvel comece fora da solução.
		for i in range(n):
			if not st.is_fixed(i) and Types.kind_from_mask(base_masks[i]) != Types.PipeKind.CROSS:
				st.rotations[i] = 1
				break
	return st


static func compute_par(level_data: Dictionary) -> int:
	var st: RefCounted = build_state(level_data)
	return int(st.get_min_remaining_turns()) if st != null else 0

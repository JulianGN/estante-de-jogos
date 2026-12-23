extends RefCounted
## Catálogo curado de fases do Klotski 4x5 (pack-ready, sem class_name).
## Os valores de `par` são validados pelo KlotskiSolver (BFS com deslize reto).

const Types = preload("res://games/klotski/logic/KlotskiTypes.gd")
const State = preload("res://games/klotski/logic/KlotskiState.gd")

const G: int = Types.PieceKind.GOAL
const V: int = Types.PieceKind.VERTICAL
const H: int = Types.PieceKind.HORIZONTAL
const S: int = Types.PieceKind.SINGLE


static func get_all_levels() -> Array[Dictionary]:
	return [
		# --- FÁCIL (4 fases introdutórias) ---
		{
			"id": "easy_01_abertura",
			"title": "Abertura",
			"difficulty": Types.DIFFICULTY_EASY,
			"par": 1,
			"pieces":
			[
				[G, 1, 2],
				[V, 0, 0],
				[V, 3, 0],
				[H, 1, 0],
				[S, 0, 2],
				[S, 3, 2],
				[S, 0, 4],
				[S, 3, 4],
			],
		},
		{
			"id": "easy_02_corredor",
			"title": "Corredor Livre",
			"difficulty": Types.DIFFICULTY_EASY,
			"par": 10,
			"pieces":
			[
				[G, 1, 0],
				[V, 0, 0],
				[V, 3, 0],
				[V, 0, 2],
				[V, 3, 2],
				[S, 1, 2],
				[S, 2, 2],
				[S, 0, 4],
				[S, 3, 4],
			],
		},
		{
			"id": "easy_03_degrau",
			"title": "Degrau Livre",
			"difficulty": Types.DIFFICULTY_EASY,
			"par": 12,
			"pieces":
			[
				[G, 1, 1],
				[V, 0, 0],
				[V, 3, 0],
				[V, 0, 2],
				[V, 3, 2],
				[S, 1, 0],
				[S, 2, 0],
				[S, 1, 3],
				[S, 2, 3],
				[S, 0, 4],
				[S, 3, 4],
			],
		},
		{
			"id": "easy_04_estandarte",
			"title": "Estandarte",
			"difficulty": Types.DIFFICULTY_EASY,
			"par": 15,
			"pieces":
			[
				[G, 0, 0],
				[H, 0, 2],
				[H, 0, 3],
				[H, 2, 2],
				[H, 2, 3],
				[V, 3, 0],
				[S, 2, 0],
				[S, 2, 1],
			],
		},
		# --- MÉDIO (4 fases intermediárias) ---
		{
			"id": "med_01_portao",
			"title": "Portão Central",
			"difficulty": Types.DIFFICULTY_MEDIUM,
			"par": 19,
			"pieces":
			[
				[G, 1, 0],
				[V, 0, 0],
				[V, 3, 0],
				[V, 0, 2],
				[V, 3, 2],
				[H, 1, 2],
				[S, 1, 3],
				[S, 2, 3],
			],
		},
		{
			"id": "med_02_guarda",
			"title": "Guarda Central",
			"difficulty": Types.DIFFICULTY_MEDIUM,
			"par": 65,
			"pieces":
			[
				[G, 1, 1],
				[V, 0, 0],
				[V, 3, 0],
				[V, 0, 2],
				[V, 3, 2],
				[H, 1, 3],
				[S, 1, 0],
				[S, 2, 0],
				[S, 0, 4],
				[S, 3, 4],
			],
		},
		{
			"id": "med_03_troca",
			"title": "Troca de Lados",
			"difficulty": Types.DIFFICULTY_MEDIUM,
			"par": 67,
			"pieces":
			[
				[G, 0, 0],
				[V, 2, 0],
				[V, 3, 0],
				[V, 0, 2],
				[V, 3, 2],
				[H, 1, 2],
				[S, 1, 3],
				[S, 2, 3],
				[S, 0, 4],
				[S, 3, 4],
			],
		},
		{
			"id": "med_04_flanco",
			"title": "Flanco Direito",
			"difficulty": Types.DIFFICULTY_MEDIUM,
			"par": 70,
			"pieces":
			[
				[G, 2, 0],
				[V, 0, 0],
				[V, 1, 0],
				[H, 2, 2],
				[V, 0, 2],
				[V, 3, 3],
				[S, 1, 2],
				[S, 1, 3],
				[S, 2, 3],
				[S, 0, 4],
			],
		},
		# --- DIFÍCIL (4 fases clássicas) ---
		{
			"id": "hard_01_emboscada",
			"title": "Emboscada",
			"difficulty": Types.DIFFICULTY_HARD,
			"par": 77,
			"pieces":
			[
				[G, 1, 0],
				[V, 0, 1],
				[V, 3, 1],
				[H, 1, 2],
				[V, 0, 3],
				[V, 3, 3],
				[S, 0, 0],
				[S, 3, 0],
				[S, 1, 3],
				[S, 2, 3],
			],
		},
		{
			"id": "hard_02_flanqueado",
			"title": "Caminho Estreito",
			"difficulty": Types.DIFFICULTY_HARD,
			"par": 79,
			"pieces":
			[
				[G, 1, 0],
				[V, 0, 0],
				[V, 3, 0],
				[S, 0, 2],
				[H, 1, 2],
				[S, 3, 2],
				[V, 0, 3],
				[S, 1, 3],
				[S, 2, 3],
				[V, 3, 3],
			],
		},
		{
			"id": "hard_03_classico",
			"title": "Klotski Clássico",
			"difficulty": Types.DIFFICULTY_HARD,
			"par": 90,
			"pieces":
			[
				[G, 1, 0],
				[V, 0, 0],
				[V, 3, 0],
				[V, 0, 2],
				[V, 3, 2],
				[H, 1, 2],
				[S, 1, 3],
				[S, 2, 3],
				[S, 0, 4],
				[S, 3, 4],
			],
		},
		{
			"id": "hard_04_ponte",
			"title": "Ponte Dupla",
			"difficulty": Types.DIFFICULTY_HARD,
			"par": 110,
			"pieces":
			[
				[G, 1, 0],
				[V, 0, 0],
				[V, 3, 0],
				[H, 0, 2],
				[H, 2, 2],
				[H, 1, 3],
				[S, 0, 3],
				[S, 3, 3],
				[S, 0, 4],
				[S, 3, 4],
			],
		},
	]


static func get_levels_by_difficulty(difficulty: int) -> Array[Dictionary]:
	var target: int = Types.clamp_difficulty(difficulty)
	var out: Array[Dictionary] = []
	for lvl: Dictionary in get_all_levels():
		if int(lvl["difficulty"]) == target:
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


static func build_state(level_data: Dictionary) -> RefCounted:
	var raw_pieces: Array = level_data.get("pieces", []) as Array
	return State.create_from_tuples(raw_pieces)


static func get_next_level_id(current_id: String) -> String:
	var levels: Array[Dictionary] = get_all_levels()
	var idx: int = find_index(current_id)
	if idx == -1 or idx + 1 >= levels.size():
		return ""
	return str(levels[idx + 1]["id"])


static func get_first_level_id(difficulty: int) -> String:
	var group: Array[Dictionary] = get_levels_by_difficulty(difficulty)
	if not group.is_empty():
		return str(group[0]["id"])
	var all: Array[Dictionary] = get_all_levels()
	return str(all[0]["id"]) if not all.is_empty() else ""

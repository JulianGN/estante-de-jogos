extends RefCounted
## Catálogo embutido de fases curadas de Picross em formato ASCII (#/.).

const Types = preload("res://games/picross/logic/PicrossTypes.gd")
const PuzzleScript = preload("res://games/picross/logic/PicrossPuzzle.gd")

const LEVEL_SPECS: Array = [
	# === FÁCIL (5x5) ===
	{
		"id": "easy_heart",
		"title": "Coração",
		"category": "Símbolos",
		"difficulty": CoreTypes.Difficulty.EASY,
		"rows":
		[
			".#.#.",
			"#####",
			"#####",
			".###.",
			"..#..",
		],
	},
	{
		"id": "easy_arrow",
		"title": "Seta",
		"category": "Símbolos",
		"difficulty": CoreTypes.Difficulty.EASY,
		"rows":
		[
			"..#..",
			".###.",
			"#####",
			"..#..",
			"..#..",
		],
	},
	{
		"id": "easy_house",
		"title": "Casa",
		"category": "Construções",
		"difficulty": CoreTypes.Difficulty.EASY,
		"rows":
		[
			"..#..",
			".###.",
			"#####",
			"##.##",
			"##.##",
		],
	},
	{
		"id": "easy_chalice",
		"title": "Cálice",
		"category": "Objetos",
		"difficulty": CoreTypes.Difficulty.EASY,
		"rows":
		[
			"#####",
			".###.",
			"..#..",
			"..#..",
			".###.",
		],
	},
	{
		"id": "easy_tree",
		"title": "Pinheiro",
		"category": "Natureza",
		"difficulty": CoreTypes.Difficulty.EASY,
		"rows":
		[
			"..#..",
			".###.",
			"#####",
			".###.",
			"..#..",
		],
	},
	{
		"id": "easy_flower",
		"title": "Flor",
		"category": "Natureza",
		"difficulty": CoreTypes.Difficulty.EASY,
		"rows":
		[
			".#.#.",
			"#####",
			".###.",
			"..#..",
			".###.",
		],
	},
	{
		"id": "easy_hourglass",
		"title": "Ampulheta",
		"category": "Objetos",
		"difficulty": CoreTypes.Difficulty.EASY,
		"rows":
		[
			"#####",
			".###.",
			"..#..",
			".###.",
			"#####",
		],
	},
	{
		"id": "easy_anchor",
		"title": "Âncora",
		"category": "Náutico",
		"difficulty": CoreTypes.Difficulty.EASY,
		"rows":
		[
			"..#..",
			".###.",
			"..#..",
			"#.#.#",
			".###.",
		],
	},
	{
		"id": "easy_crown",
		"title": "Coroa",
		"category": "Objetos",
		"difficulty": CoreTypes.Difficulty.EASY,
		"rows":
		[
			"#.#.#",
			"#####",
			"#####",
			"#####",
			".###.",
		],
	},
	{
		"id": "easy_music",
		"title": "Nota Musical",
		"category": "Símbolos",
		"difficulty": CoreTypes.Difficulty.EASY,
		"rows":
		[
			"..###",
			"..#.#",
			"..#..",
			"###..",
			"###..",
		],
	},
	# === MÉDIO (10x10) ===
	{
		"id": "med_mushroom",
		"title": "Cogumelo",
		"category": "Natureza",
		"difficulty": CoreTypes.Difficulty.MEDIUM,
		"rows":
		[
			"..######..",
			".########.",
			"##########",
			"##..##..##",
			"##########",
			".########.",
			"...####...",
			"...####...",
			"...####...",
			"..######..",
		],
	},
	{
		"id": "med_boat",
		"title": "Veleiro",
		"category": "Náutico",
		"difficulty": CoreTypes.Difficulty.MEDIUM,
		"rows":
		[
			"....#.....",
			"....##....",
			"....###...",
			"...####...",
			"..#####...",
			".######...",
			"....#.....",
			"##########",
			".########.",
			"..######..",
		],
	},
	{
		"id": "med_cup",
		"title": "Xícara",
		"category": "Objetos",
		"difficulty": CoreTypes.Difficulty.MEDIUM,
		"rows":
		[
			"..#...#...",
			"...#...#..",
			".#######..",
			".########.",
			".#######.#",
			".#######.#",
			".########.",
			".#######..",
			"..#####...",
			"#########.",
		],
	},
	{
		"id": "med_castle",
		"title": "Castelo",
		"category": "Construções",
		"difficulty": CoreTypes.Difficulty.MEDIUM,
		"rows":
		[
			"#.#....#.#",
			"###....###",
			"###.##.###",
			"##########",
			"##########",
			"##.####.##",
			"##########",
			"####..####",
			"####..####",
			"##########",
		],
	},
	{
		"id": "med_rocket",
		"title": "Foguete",
		"category": "Espaço",
		"difficulty": CoreTypes.Difficulty.MEDIUM,
		"rows":
		[
			"....##....",
			"...####...",
			"...####...",
			"..######..",
			"..##..##..",
			"..######..",
			".########.",
			"##########",
			"##.####.##",
			"...####...",
		],
	},
	{
		"id": "med_key",
		"title": "Chave",
		"category": "Objetos",
		"difficulty": CoreTypes.Difficulty.MEDIUM,
		"rows":
		[
			".####.....",
			"##..##....",
			"#....#....",
			"#....#....",
			"##..##....",
			".#########",
			"...#....#.",
			"........##",
			"........#.",
			"........##",
		],
	},
	{
		"id": "med_cat",
		"title": "Gato",
		"category": "Animais",
		"difficulty": CoreTypes.Difficulty.MEDIUM,
		"rows":
		[
			".#......#.",
			".##....##.",
			".########.",
			".##.##.##.",
			".########.",
			"..######..",
			"..######..",
			".########.",
			".########.",
			".##....##.",
		],
	},
	{
		"id": "med_lamp",
		"title": "Lâmpada",
		"category": "Objetos",
		"difficulty": CoreTypes.Difficulty.MEDIUM,
		"rows":
		[
			"...####...",
			"..######..",
			".###..###.",
			".##....##.",
			".###..###.",
			"..######..",
			"...####...",
			"...####...",
			"...####...",
			"....##....",
		],
	},
	# === DIFÍCIL (15x15) ===
	{
		"id": "hard_lighthouse",
		"title": "Farol",
		"category": "Construções",
		"difficulty": CoreTypes.Difficulty.HARD,
		"rows":
		[
			"......###......",
			".....#####.....",
			".....#...#.....",
			"..####...####..",
			"....#######....",
			".....#####.....",
			".....#####.....",
			"....#######....",
			"....##...##....",
			"....#######....",
			"...#########...",
			"...###...###...",
			"...#########...",
			"..###########..",
			"###############",
		],
	},
	{
		"id": "hard_sword",
		"title": "Espada",
		"category": "Objetos",
		"difficulty": CoreTypes.Difficulty.HARD,
		"rows":
		[
			".......#.......",
			"......###......",
			"......###......",
			"......###......",
			"......###......",
			"......###......",
			"......###......",
			"......###......",
			"......###......",
			"....#######....",
			"..###########..",
			"......###......",
			"......###......",
			".....#####.....",
			"......###......",
		],
	},
	{
		"id": "hard_mountain",
		"title": "Montanhas",
		"category": "Natureza",
		"difficulty": CoreTypes.Difficulty.HARD,
		"rows":
		[
			"...........##..",
			"..........####.",
			"...##.....####.",
			"..####.....##..",
			".######........",
			".######...#....",
			"###..###.###...",
			"########.####..",
			"#############..",
			"##############.",
			"###############",
			"###############",
			"###...###...###",
			"###############",
			"###############",
		],
	},
	{
		"id": "hard_tree",
		"title": "Carvalho",
		"category": "Natureza",
		"difficulty": CoreTypes.Difficulty.HARD,
		"rows":
		[
			"....#######....",
			"..###########..",
			".#############.",
			"###############",
			"###############",
			"###..#####..###",
			"###############",
			".#############.",
			"..###########..",
			"....#######....",
			"......###......",
			"......###......",
			"......###......",
			".....#####.....",
			"...#########...",
		],
	},
	{
		"id": "hard_ship",
		"title": "Navio",
		"category": "Náutico",
		"difficulty": CoreTypes.Difficulty.HARD,
		"rows":
		[
			".......#.......",
			".......##......",
			"......####.....",
			".....######....",
			"....########...",
			"...##########..",
			"..############.",
			".......#.......",
			".#############.",
			"###############",
			".#############.",
			"..###########..",
			"...#########...",
			"###############",
			".#############.",
		],
	},
	{
		"id": "hard_shield",
		"title": "Escudo",
		"category": "Objetos",
		"difficulty": CoreTypes.Difficulty.HARD,
		"rows":
		[
			"###############",
			"###############",
			"##...#####...##",
			"##..#######..##",
			"##.########.##.",
			"##.########.##.",
			"###.######.###.",
			"###.######.###.",
			"####.####.####.",
			".####.##.####..",
			"..##########...",
			"...########....",
			"....######.....",
			".....####......",
			"......##.......",
		],
	},
]

static var _cached_levels: Array = []


static func get_all_levels() -> Array:
	if _cached_levels.is_empty():
		for spec_raw: Variant in LEVEL_SPECS:
			var spec: Dictionary = spec_raw as Dictionary
			var rows_arr: Array = spec.get("rows", []) as Array
			var rows: PackedStringArray = PackedStringArray()
			for line: Variant in rows_arr:
				rows.append(str(line))
			var puzzle: PuzzleScript = (
				PuzzleScript
				. from_ascii(
					str(spec.get("id", "")),
					str(spec.get("title", "")),
					rows,
					spec.get("difficulty", CoreTypes.Difficulty.MEDIUM) as CoreTypes.Difficulty,
					str(spec.get("category", "Clássicos")),
					"Estante",
					Types.PuzzleSource.CATALOG,
				)
			)
			if puzzle != null:
				_cached_levels.append(puzzle)
	return _cached_levels.duplicate()


static func get_levels_for_difficulty(difficulty: CoreTypes.Difficulty) -> Array:
	var out: Array = []
	for puzzle: PuzzleScript in get_all_levels():
		if puzzle.difficulty == difficulty:
			out.append(puzzle)
	return out


static func find_by_id(level_id: String) -> PuzzleScript:
	var clean_id: String = level_id.strip_edges()
	for puzzle: PuzzleScript in get_all_levels():
		if puzzle.id == clean_id:
			return puzzle
	return null


static func get_next_uncompleted(
	difficulty: CoreTypes.Difficulty,
	completed_ids: Dictionary,
	current_id: String = "",
) -> PuzzleScript:
	var levels: Array = get_levels_for_difficulty(difficulty)
	if levels.is_empty():
		return null
	for puzzle: PuzzleScript in levels:
		if puzzle.id != current_id and not completed_ids.has(puzzle.id):
			return puzzle
	for idx: int in range(levels.size()):
		var p: PuzzleScript = levels[idx] as PuzzleScript
		if p.id == current_id:
			return levels[(idx + 1) % levels.size()] as PuzzleScript
	return levels[0] as PuzzleScript


static func pick_random_level(
	difficulty: CoreTypes.Difficulty,
	seen_ids: Dictionary,
	current_id: String = "",
	rng: RandomNumberGenerator = null,
) -> Dictionary:
	var levels: Array = get_levels_for_difficulty(difficulty)
	if levels.is_empty():
		return {"puzzle": null, "cycle_reset": false}

	var unseen_other: Array = []
	var unseen_any: Array = []
	var all_other: Array = []
	for item: Variant in levels:
		var p: PuzzleScript = item as PuzzleScript
		if p.id != current_id:
			all_other.append(p)
		if not seen_ids.has(p.id):
			unseen_any.append(p)
			if p.id != current_id:
				unseen_other.append(p)

	var pool: Array = unseen_other
	var cycle_reset: bool = false
	if pool.is_empty():
		pool = unseen_any
	if pool.is_empty():
		cycle_reset = true
		pool = all_other if not all_other.is_empty() else levels

	var active_rng: RandomNumberGenerator = rng
	if active_rng == null:
		active_rng = RandomNumberGenerator.new()
		active_rng.randomize()

	var chosen: PuzzleScript = pool[active_rng.randi_range(0, pool.size() - 1)] as PuzzleScript
	return {"puzzle": chosen, "cycle_reset": cycle_reset}

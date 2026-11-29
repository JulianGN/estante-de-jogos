extends RefCounted
## Constantes, enums e helpers de Ã­ndice/bitmask do Sudoku.
##
## RepresentaÃ§Ã£o: tabuleiro como PackedInt32Array de 81 posiÃ§Ãµes (linha * 9 + coluna),
## 0 = vazio. Candidatos como bitmask de 9 bits (bit d-1 representa o dÃ­gito d).
##
## Sem `class_name`: o mÃ³dulo Ã© pack-ready (scripts em pacotes .pck montados em runtime
## nÃ£o entram no cache global de classes). Referencie via preload.

enum Technique {
	NONE,
	NAKED_SINGLE,
	HIDDEN_SINGLE,
	POINTING,
	CLAIMING,
	NAKED_PAIR,
	HIDDEN_PAIR,
	NAKED_TRIPLE,
	X_WING,
}

const SIZE: int = 9
const BOX: int = 3
const CELLS: int = 81
const ALL_MASK: int = 0x1FF
const UNIT_COUNT: int = 27

static var _units: Array[PackedInt32Array] = []
static var _peers: Array[PackedInt32Array] = []
static var _cell_units: Array[PackedInt32Array] = []
static var _popcount: PackedInt32Array = PackedInt32Array()
static var _digits_of: Array[PackedInt32Array] = []


static func index_of(row: int, col: int) -> int:
	return row * SIZE + col


@warning_ignore("integer_division")
static func row_of(index: int) -> int:
	return index / SIZE


static func col_of(index: int) -> int:
	return index % SIZE


@warning_ignore("integer_division")
static func box_of(index: int) -> int:
	return (row_of(index) / BOX) * BOX + col_of(index) / BOX


static func bit(digit: int) -> int:
	return 1 << (digit - 1)


static func popcount(mask: int) -> int:
	_ensure_tables()
	return _popcount[mask & ALL_MASK]


## Lista dos dÃ­gitos (1..9) presentes em uma mÃ¡scara.
static func digits_of(mask: int) -> PackedInt32Array:
	_ensure_tables()
	return _digits_of[mask & ALL_MASK]


## Ãšnico dÃ­gito de uma mÃ¡scara com exatamente 1 bit (ou 0 se nÃ£o for single).
static func single_digit(mask: int) -> int:
	if popcount(mask) != 1:
		return 0
	return digits_of(mask)[0]


## 27 unidades: 0..8 linhas, 9..17 colunas, 18..26 blocos.
static func units() -> Array[PackedInt32Array]:
	_ensure_tables()
	return _units


static func unit(unit_index: int) -> PackedInt32Array:
	_ensure_tables()
	return _units[unit_index]


## 20 vizinhos (mesma linha, coluna ou bloco) de uma cÃ©lula.
static func peers(index: int) -> PackedInt32Array:
	_ensure_tables()
	return _peers[index]


## As 3 unidades (linha, coluna, bloco) que contÃªm a cÃ©lula.
static func units_of_cell(index: int) -> PackedInt32Array:
	_ensure_tables()
	return _cell_units[index]


static func unit_label(unit_index: int) -> String:
	if unit_index < SIZE:
		return "linha %d" % (unit_index + 1)
	if unit_index < SIZE * 2:
		return "coluna %d" % (unit_index - SIZE + 1)
	return "bloco %d" % (unit_index - SIZE * 2 + 1)


static func cell_label(index: int) -> String:
	return "L%dC%d" % [row_of(index) + 1, col_of(index) + 1]


static func technique_label(technique: Technique) -> String:
	match technique:
		Technique.NAKED_SINGLE:
			return "Candidato Ãšnico"
		Technique.HIDDEN_SINGLE:
			return "PosiÃ§Ã£o Ãšnica"
		Technique.POINTING:
			return "InterseÃ§Ã£o Blocoâ†’Linha"
		Technique.CLAIMING:
			return "InterseÃ§Ã£o Linhaâ†’Bloco"
		Technique.NAKED_PAIR:
			return "Par Nu"
		Technique.HIDDEN_PAIR:
			return "Par Oculto"
		Technique.NAKED_TRIPLE:
			return "Trio Nu"
		Technique.X_WING:
			return "X-Wing"
	return "Nenhuma"


## Peso de cada tÃ©cnica na pontuaÃ§Ã£o de dificuldade.
static func technique_weight(technique: Technique) -> int:
	match technique:
		Technique.NAKED_SINGLE:
			return 1
		Technique.HIDDEN_SINGLE:
			return 2
		Technique.POINTING, Technique.CLAIMING:
			return 5
		Technique.NAKED_PAIR:
			return 8
		Technique.HIDDEN_PAIR:
			return 10
		Technique.NAKED_TRIPLE:
			return 12
		Technique.X_WING:
			return 20
	return 0


static func empty_board() -> PackedInt32Array:
	var board: PackedInt32Array = PackedInt32Array()
	board.resize(CELLS)
	board.fill(0)
	return board


## Serializa o tabuleiro como 81 caracteres ("0" = vazio).
static func board_to_string(board: PackedInt32Array) -> String:
	var parts: PackedStringArray = PackedStringArray()
	for value in board:
		parts.append(str(value))
	return "".join(parts)


## Converte 81 caracteres (dÃ­gitos, "0" ou "." para vazio) em tabuleiro; vazio se invÃ¡lido.
static func board_from_string(text: String) -> PackedInt32Array:
	var clean: String = text.strip_edges()
	if clean.length() != CELLS:
		return PackedInt32Array()
	var board: PackedInt32Array = empty_board()
	for i in range(CELLS):
		var ch: String = clean[i]
		if ch == ".":
			continue
		if not ch.is_valid_int():
			return PackedInt32Array()
		board[i] = ch.to_int()
	return board


## Verifica formato (81 cÃ©lulas, valores 0..9) e ausÃªncia de conflitos.
static func is_board_consistent(board: PackedInt32Array) -> bool:
	if board.size() != CELLS:
		return false
	for value in board:
		if value < 0 or value > SIZE:
			return false
	for unit_cells in units():
		var seen: int = 0
		for cell in unit_cells:
			var value: int = board[cell]
			if value == 0:
				continue
			var b: int = bit(value)
			if seen & b:
				return false
			seen |= b
	return true


static func count_filled(board: PackedInt32Array) -> int:
	var total: int = 0
	for value in board:
		if value != 0:
			total += 1
	return total


## Pré-calcula as tabelas (chamar na thread principal antes de usar em threads de trabalho).
static func warm_up() -> void:
	_ensure_tables()


@warning_ignore("integer_division")
static func _ensure_tables() -> void:
	if not _units.is_empty():
		return

	_popcount.resize(ALL_MASK + 1)
	for mask in range(ALL_MASK + 1):
		var count: int = 0
		var digits: PackedInt32Array = PackedInt32Array()
		for d in range(1, SIZE + 1):
			if mask & (1 << (d - 1)):
				count += 1
				digits.append(d)
		_popcount[mask] = count
		_digits_of.append(digits)

	for r in range(SIZE):
		var row_cells: PackedInt32Array = PackedInt32Array()
		for c in range(SIZE):
			row_cells.append(index_of(r, c))
		_units.append(row_cells)
	for c in range(SIZE):
		var col_cells: PackedInt32Array = PackedInt32Array()
		for r in range(SIZE):
			col_cells.append(index_of(r, c))
		_units.append(col_cells)
	for b in range(SIZE):
		var box_cells: PackedInt32Array = PackedInt32Array()
		var start_row: int = (b / BOX) * BOX
		var start_col: int = (b % BOX) * BOX
		for r in range(start_row, start_row + BOX):
			for c in range(start_col, start_col + BOX):
				box_cells.append(index_of(r, c))
		_units.append(box_cells)

	for i in range(CELLS):
		var cell_units: PackedInt32Array = PackedInt32Array(
			[row_of(i), SIZE + col_of(i), SIZE * 2 + box_of(i)]
		)
		_cell_units.append(cell_units)
		var peer_set: Dictionary = {}
		for u in cell_units:
			for other in _units[u]:
				if other != i:
					peer_set[other] = true
		var peer_list: PackedInt32Array = PackedInt32Array()
		for key: Variant in peer_set.keys():
			peer_list.append(int(key))
		peer_list.sort()
		_peers.append(peer_list)

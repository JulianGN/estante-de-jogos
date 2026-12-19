extends RefCounted
## Conteúdo estático da Central de Ajuda e Dicionário de Ícones do Picross (pack-ready).

const Types = preload("res://games/picross/logic/PicrossTypes.gd")
const PuzzleScript = preload("res://games/picross/logic/PicrossPuzzle.gd")
const SessionScript = preload("res://games/picross/logic/PicrossSession.gd")
const ICON_FILL: Texture2D = preload("res://core/assets/icons/icon_fill.svg")
const ICON_CROSS: Texture2D = preload("res://core/assets/icons/icon_cross.svg")
const ICON_UNDO: Texture2D = preload("res://core/assets/icons/icon_undo.svg")
const ICON_HINT: Texture2D = preload("res://core/assets/icons/icon_hint.svg")
const ICON_LABEL: Texture2D = preload("res://core/assets/icons/icon_label.svg")
const ICON_EYE: Texture2D = preload("res://core/assets/icons/icon_eye.svg")
const ICON_LEVELS: Texture2D = preload("res://core/assets/icons/icon_levels.svg")
const ICON_HELP: Texture2D = preload("res://core/assets/icons/icon_help.svg")
const ICON_CHEVRON_UP: Texture2D = preload("res://core/assets/icons/icon_chevron_up.svg")
const ICON_CHEVRON_DOWN: Texture2D = preload("res://core/assets/icons/icon_chevron_down.svg")


static func configure(help_modal: HelpModal, game_id: String, manager: SaveManagerService) -> void:
	if help_modal == null:
		return
	help_modal.set_save_manager(manager)
	var sections: PackedStringArray = PackedStringArray(
		[
			(
				"OBJETIVO\nUse as pistas numéricas das linhas e colunas "
				+ "para revelar o desenho oculto."
			),
			(
				"COMO LER AS PISTAS\nCada número indica um bloco contínuo "
				+ "de casas preenchidas naquela ordem, separado por pelo menos "
				+ "1 casa vazia."
			),
			(
				"FERRAMENTAS E OPÇÕES\nUse Preencher para pintar e Marcar X "
				+ "para descartar casas vazias. Em Fases você pode alternar "
				+ "Modo Livre e Auto-X."
			),
		]
	)
	help_modal.configure(game_id, "Ajuda · Picross", sections)
	var legend: Array[Dictionary] = [
		{
			"icon": ICON_FILL,
			"label": "Preencher",
			"description": "Pinta as casas que pertencem ao desenho.",
		},
		{
			"icon": ICON_CROSS,
			"label": "Marcar X",
			"description": "Marca casas vazias para ajudar na dedução.",
		},
		{
			"icon": ICON_UNDO,
			"label": "Desfazer",
			"description": "Reverte o último traço.",
		},
		{
			"icon": ICON_HINT,
			"label": "Dica",
			"description": "Resolve ou corrige uma casa por lógica.",
		},
		{
			"icon": ICON_LABEL,
			"label": "Nome",
			"description": "Revela o nome da forma nas fases de catálogo.",
		},
		{
			"icon": ICON_EYE,
			"label": "Ver resultado",
			"description": "Reabre o resumo após terminar a fase.",
		},
		{
			"icon": ICON_LEVELS,
			"label": "Fases e opções",
			"description": "Escolhe fases, grade aleatória, Modo Livre e Auto-X.",
		},
		{
			"icon": ICON_HELP,
			"label": "Ajuda",
			"description": "Abre regras, dicionário de ícones e modo tutorial.",
		},
		{
			"icon": ICON_CHEVRON_UP,
			"label": "Recolher topo",
			"description": "Oculta o cabeçalho e a faixa de título.",
		},
		{
			"icon": ICON_CHEVRON_DOWN,
			"label": "Expandir topo",
			"description": "Exibe novamente o cabeçalho.",
		},
	]
	help_modal.configure_icon_legend(legend)
	help_modal.set_tour_available(true)


static func configure_tour(
	tour_overlay: GuidedTourOverlay,
	game_id: String,
	manager: SaveManagerService,
	info_panel: Control,
	board: Control,
	tool_row: Control,
	action_row: Control,
	levels_btn: Control,
) -> void:
	if tour_overlay == null:
		return
	tour_overlay.set_save_manager(manager)
	var tour_steps: Array[GuidedTourStep] = [
		(
			GuidedTourStep
			. create(
				"title",
				"Nome e Progresso",
				"Acompanhe o percentual concluído e o tamanho da grade atual.",
				info_panel,
			)
		),
		(
			GuidedTourStep
			. create(
				"board",
				"Pistas Numéricas",
				(
					"Cada número indica quantas casas seguidas devem ser preenchidas "
					+ "naquela linha ou coluna, separadas por pelo menos 1 espaço."
				),
				board,
			)
		),
		(
			GuidedTourStep
			. create(
				"tools",
				"Preencher e Marcar X",
				"Pinte as casas do desenho ou marque X nas casas certamente vazias.",
				tool_row,
			)
		),
		(
			GuidedTourStep
			. create(
				"actions",
				"Utilitários",
				"Desfaça traços, peça dica lógica, revele o nome da fase ou abra opções.",
				action_row,
			)
		),
		(
			GuidedTourStep
			. create(
				"levels",
				"Fases e Opções",
				"Escolha fases do catálogo, crie grades aleatórias e alterne Modo Livre ou Auto-X.",
				levels_btn,
			)
		),
	]
	tour_overlay.configure(game_id, tour_steps)


static func build_result(
	session: SessionScript,
	game_id: String,
	difficulty: CoreTypes.Difficulty,
	won: bool,
	reveal_name: bool,
) -> GameResult:
	var p: PuzzleScript = session.puzzle
	var title_str: String = "Aleatório"
	if p != null and p.source == Types.PuzzleSource.CATALOG:
		title_str = p.title if reveal_name else "Forma oculta"
	var score_lbl: String = (
		"Sem Erros"
		if (won and session.rule_mode == Types.RuleMode.CHECKED and session.mistakes == 0)
		else ""
	)
	var summary: PackedStringArray = PackedStringArray(
		[
			"Fase: %s (%d×%d)" % [title_str, p.width, p.height],
			(
				"Modo: %s • Erros: %d • Dicas: %d"
				% [Types.rule_mode_label(session.rule_mode), session.mistakes, session.hints_used]
			),
		]
	)
	var details: Dictionary = {
		"puzzle_id": p.id if p != null else "",
		"mistakes": session.mistakes,
		"hints_used": session.hints_used,
		"rule_mode": Types.rule_mode_to_key(session.rule_mode),
	}
	var outcome: CoreTypes.MatchOutcome = (
		CoreTypes.MatchOutcome.WIN if won else CoreTypes.MatchOutcome.LOSS
	)
	return (
		GameResult
		. create(
			game_id,
			CoreTypes.GameMode.SOLO,
			outcome,
			difficulty,
			"",
			1,
			score_lbl,
			maxi(1, session.elapsed_seconds),
			details,
			true,
			summary,
		)
	)


static func format_result_details(result: GameResult) -> String:
	var lines: PackedStringArray = PackedStringArray()
	if not result.score_label.is_empty():
		lines.append("Pontuação: %s" % result.score_label)
	if result.duration_seconds > 0:
		lines.append("Duração: %s" % CoreTypes.format_duration(result.duration_seconds))
	for line: String in result.summary_lines:
		if not line.strip_edges().is_empty():
			lines.append(line)
	return "\n".join(lines)


static func is_title_visible(session: SessionScript, completed_levels: Dictionary) -> bool:
	if session == null or session.puzzle == null:
		return true
	if session.puzzle.source != Types.PuzzleSource.CATALOG:
		return true
	if session.difficulty == CoreTypes.Difficulty.EASY:
		return true
	if session.title_revealed or session.is_game_over():
		return true
	return completed_levels.has(session.puzzle.id)


static func visible_puzzle_title(session: SessionScript, completed_levels: Dictionary) -> String:
	if session == null or session.puzzle == null:
		return "Picross"
	var p: PuzzleScript = session.puzzle
	if p.source != Types.PuzzleSource.CATALOG:
		return "Grade %d×%d" % [p.width, p.height]
	if is_title_visible(session, completed_levels):
		return p.title
	return "Forma oculta"


static func format_status_text(
	session: SessionScript, completed_levels: Dictionary, reveal_solution: bool
) -> String:
	var p: PuzzleScript = session.puzzle
	var full_name: String = (
		p.title if p.source == Types.PuzzleSource.CATALOG else "Grade %d×%d" % [p.width, p.height]
	)
	if session.status == Types.MatchStatus.WON:
		return "Desenho revelado: %s (%d×%d)!" % [full_name, p.width, p.height]
	if session.status == Types.MatchStatus.LOST:
		if reveal_solution:
			return "Desenho completo: %s (%d×%d)" % [full_name, p.width, p.height]
		return "Limite de erros atingido (%d×%d)." % [p.width, p.height]
	var pct: int = int(round(session.get_progress_ratio() * 100.0))
	return (
		"%s (%d×%d) • %d%%"
		% [visible_puzzle_title(session, completed_levels), p.width, p.height, pct]
	)

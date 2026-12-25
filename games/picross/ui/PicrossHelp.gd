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
	tour_overlay.set_coach_available(true)


static func describe_coach_tip(session: SessionScript) -> Dictionary:
	if session == null:
		return {"found": false, "finished": false, "message": ""}
	if session.is_game_over():
		var msg: String = (
			"Desenho concluído! Parabéns!"
			if session.status == Types.MatchStatus.WON
			else "Limite de erros atingido na partida guiada."
		)
		return {"found": false, "finished": true, "message": msg}
	var hint: Dictionary = session.find_coach_hint()
	if not bool(hint.get("found", false)):
		return {"found": false, "finished": false, "message": "Continue revelando a grade."}
	var r: int = int(hint["row"])
	var c: int = int(hint["col"])
	var target_state: int = int(hint.get("state", Types.CellState.FILLED))
	var verb: String = "Preencha" if target_state == Types.CellState.FILLED else "Marque X em"
	var tool: Types.ToolMode = (
		Types.ToolMode.FILL if target_state == Types.CellState.FILLED else Types.ToolMode.CROSS
	)
	return {
		"found": true,
		"finished": false,
		"row": r,
		"col": c,
		"tool": tool,
		"message": "%s linha %d, coluna %d." % [verb, r + 1, c + 1],
	}


static func refresh_coach(
	tour_overlay: GuidedTourOverlay,
	session: SessionScript,
	board: Control,
) -> void:
	if tour_overlay == null or not tour_overlay.is_coach_active() or session == null:
		return
	var tip: Dictionary = describe_coach_tip(session)
	if bool(tip.get("found", false)):
		board.call("set_hint_cell", int(tip["row"]), int(tip["col"]))
	(
		tour_overlay
		. update_coach_tip(
			str(tip.get("message", "")),
			bool(tip.get("found", false)),
			bool(tip.get("finished", false)),
		)
	)


static func configure_levels_panel(
	levels_list: VBoxContainer,
	width_label: Label,
	height_label: Label,
	free_btn: Button,
	auto_cross_btn: Button,
	custom_w: int,
	custom_h: int,
	free_on: bool,
	auto_cross_on: bool,
) -> void:
	if levels_list == null:
		return
	width_label.text = str(custom_w)
	height_label.text = str(custom_h)
	free_btn.text = "Modo Livre: %s" % ("Sim" if free_on else "Não")
	free_btn.theme_type_variation = &"PrimaryButton" if free_on else &""
	auto_cross_btn.text = "Auto-X: %s" % ("Sim" if auto_cross_on else "Não")
	auto_cross_btn.theme_type_variation = &"PrimaryButton" if auto_cross_on else &""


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
	var record_line: String = RankingFormatter.format_new_record_line(result)
	if not record_line.is_empty():
		lines.append(record_line)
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


static func format_header_subtitle(
	session: SessionScript, difficulty: CoreTypes.Difficulty, rule_mode: Types.RuleMode
) -> String:
	var diff_label: String = CoreTypes.difficulty_label(difficulty)
	var mode_txt: String = "Livre"
	if session != null and session.rule_mode == Types.RuleMode.CHECKED:
		mode_txt = "Erros %d/%d" % [session.mistakes, session.max_mistakes]
	elif session == null and rule_mode == Types.RuleMode.CHECKED:
		mode_txt = "Erros 0/%d" % Types.DEFAULT_MAX_MISTAKES
	return "%s • %s" % [diff_label, mode_txt]


static func format_resume_details(session: SessionScript, completed_levels: Dictionary) -> String:
	return (
		"%s (%d×%d)\nProgresso: %d%% • Tempo: %s"
		% [
			visible_puzzle_title(session, completed_levels),
			session.puzzle.width,
			session.puzzle.height,
			int(round(session.get_progress_ratio() * 100.0)),
			CoreTypes.format_duration(session.elapsed_seconds),
		]
	)


static func apply_coach_step(session: SessionScript) -> Dictionary:
	var tip: Dictionary = describe_coach_tip(session)
	if not bool(tip.get("found", false)):
		return {}
	var row: int = int(tip["row"])
	var col: int = int(tip["col"])
	var tool: Types.ToolMode = int(tip["tool"]) as Types.ToolMode
	return {"row": row, "col": col, "res": session.apply_cell(row, col, tool, -1)}


static func refresh_controls(
	session: SessionScript,
	tool_mode: Types.ToolMode,
	completed_levels: Dictionary,
	fill_btn: Button,
	cross_btn: Button,
	tool_row: Control,
	undo_btn: Button,
	hint_btn: Button,
	title_hint_btn: Button,
	result_btn: Button,
) -> void:
	var is_fill: bool = tool_mode == Types.ToolMode.FILL
	fill_btn.theme_type_variation = &"PrimaryButton" if is_fill else &""
	cross_btn.theme_type_variation = &"" if is_fill else &"PrimaryButton"
	var game_over: bool = session != null and session.is_game_over()
	var blocked: bool = session == null or game_over
	tool_row.visible = not game_over
	undo_btn.visible = not game_over
	hint_btn.visible = not game_over
	undo_btn.disabled = blocked or not session.can_undo()
	hint_btn.disabled = blocked
	var show_title_btn: bool = (
		not game_over
		and session != null
		and session.puzzle != null
		and session.puzzle.source == Types.PuzzleSource.CATALOG
		and session.difficulty != CoreTypes.Difficulty.EASY
	)
	title_hint_btn.visible = show_title_btn
	if show_title_btn:
		var already_visible: bool = is_title_visible(session, completed_levels)
		title_hint_btn.disabled = already_visible
		title_hint_btn.tooltip_text = (
			"Nome já revelado" if already_visible else "Revelar nome da forma"
		)
	result_btn.visible = game_over


static func setup_hud_extras(hud: BaseGameHUD) -> Dictionary:
	var slot: HBoxContainer = hud.get_extra_slot()
	var timer_lbl: Label = Label.new()
	timer_lbl.name = "TimerLabel"
	timer_lbl.text = "00:00"
	timer_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	timer_lbl.add_theme_font_size_override("font_size", 32)
	timer_lbl.add_theme_color_override("font_color", Color(0.14, 0.08, 0.04, 1.0))
	slot.add_child(timer_lbl)

	var setup_btn: Button = Button.new()
	setup_btn.name = "LevelsButton"
	setup_btn.text = ""
	setup_btn.icon = ICON_LEVELS
	setup_btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	setup_btn.expand_icon = true
	setup_btn.tooltip_text = "Fases e opções"
	setup_btn.custom_minimum_size = Vector2(78, 84)
	setup_btn.focus_mode = Control.FOCUS_NONE
	slot.add_child(setup_btn)
	return {"timer": timer_lbl, "setup_btn": setup_btn}


static func format_hint_status(hint: Dictionary) -> String:
	var kind: String = str(hint.get("kind", "deduction"))
	var prefix: String = "Correção" if kind == "fix_error" else "Dica"
	return "%s: linha %d, coluna %d" % [prefix, int(hint["row"]) + 1, int(hint["col"]) + 1]


static func format_solution_preview(puzzle: PuzzleScript) -> String:
	var label_str: String = (
		puzzle.title
		if puzzle.source == Types.PuzzleSource.CATALOG
		else "Grade %d×%d" % [puzzle.width, puzzle.height]
	)
	return "Desenho completo: %s (%d×%d)" % [label_str, puzzle.width, puzzle.height]

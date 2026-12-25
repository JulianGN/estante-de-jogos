extends RefCounted
## Conteúdo da Central de Ajuda, Dicionário de Ícones e Tour do Math Solitaire (pack-ready).

const ICON_UNDO: Texture2D = preload("res://core/assets/icons/icon_undo.svg")
const ICON_HINT: Texture2D = preload("res://core/assets/icons/icon_hint.svg")
const ICON_AUTO: Texture2D = preload("res://core/assets/icons/icon_auto.svg")
const ICON_RESTART: Texture2D = preload("res://core/assets/icons/icon_restart.svg")
const ICON_HELP: Texture2D = preload("res://core/assets/icons/icon_help.svg")
const ICON_CHEVRON_UP: Texture2D = preload("res://core/assets/icons/icon_chevron_up.svg")


static func configure_help(
	help_modal: HelpModal,
	game_id: String,
	save_manager: SaveManagerService,
) -> void:
	if help_modal == null:
		return
	if save_manager != null:
		help_modal.set_save_manager(save_manager)
	var sections: PackedStringArray = PackedStringArray(
		[
			(
				"\n"
				. join(
					[
						"OBJETIVO",
						"• Agrupe todas as equações com o mesmo resultado em suas bandejas.",
						"• As bolinhas verdes mostram o progresso; ao encher, a bandeja libera espaço.",
					]
				)
			),
			(
				"\n"
				. join(
					[
						"CARTAS E BANDEJAS",
						"• Cartas de categoria têm aba dourada e abrem uma bandeja vazia no topo.",
						"• Cartas brancas trazem equações (+, −, ×, ÷) para enviar à bandeja equivalente.",
						"• Toque duas vezes em uma carta de categoria para enviá-la à bandeja vazia.",
					]
				)
			),
			(
				"\n"
				. join(
					[
						"COLUNAS E MONTE",
						"• Empilhe equações de mesmo resultado nas 4 colunas e mova o bloco inteiro.",
						"• O monte vermelho fica à direita na bandeja inferior, com o descarte ao lado.",
						"• Quando o monte acabar, toque em RESTAURAR para reciclar o descarte.",
					]
				)
			),
			(
				"\n"
				. join(
					[
						"MOVIMENTOS E DIFICULDADES",
						"• A barra Movimentos no topo exibe ∞ (livre) no Fácil e no Médio.",
						"• Fácil: 5 grupos (+ −), 4 bandejas e dicas ilimitadas.",
						"• Médio: 7 grupos (+ − ×), 3 bandejas e 3 dicas.",
						"• Difícil: 9 grupos (+ − × ÷), 3 bandejas, limite de 100 jogadas e 1 dica.",
					]
				)
			),
		]
	)
	help_modal.configure(game_id, "Ajuda · Math Solitaire", sections)
	var icon_legend: Array[Dictionary] = [
		{
			"icon": ICON_UNDO,
			"label": "Desfazer",
			"description": "Retorna a última jogada ou compra do monte.",
		},
		{
			"icon": ICON_HINT,
			"label": "Dica",
			"description": "Mostra e explica uma jogada válida na mesa.",
		},
		{
			"icon": ICON_AUTO,
			"label": "Auto",
			"description": "Conclui as bandejas quando todas as cartas estiverem liberadas.",
		},
		{
			"icon": ICON_RESTART,
			"label": "Novo",
			"description": "Inicia uma nova partida após confirmação.",
		},
		{
			"icon": ICON_HELP,
			"label": "Ajuda",
			"description": "Abre regras, dicionário de ícones e modo tutorial.",
		},
		{
			"icon": ICON_CHEVRON_UP,
			"label": "Recolher / Expandir topo",
			"description": "Oculta ou exibe o cabeçalho para ampliar as cartas.",
		},
	]
	help_modal.configure_icon_legend(icon_legend)
	help_modal.set_tour_available(true)


static func configure_tour(
	tour_overlay: GuidedTourOverlay,
	game_id: String,
	save_manager: SaveManagerService,
	animations_enabled: bool,
	stats_row: Control,
	board: Control,
	actions_row: Control,
) -> void:
	if tour_overlay == null:
		return
	tour_overlay.set_save_manager(save_manager)
	tour_overlay.animations_enabled = animations_enabled
	var steps: Array[GuidedTourStep] = [
		(
			GuidedTourStep
			. create(
				"stats",
				"Placar e Limite",
				(
					"Acompanhe os grupos concluídos, as cartas restantes e as jogadas. "
					+ "A barra verde no topo da mesa mostra ∞ ou as jogadas restantes no Difícil."
				),
				stats_row,
			)
		),
		(
			GuidedTourStep
			. create(
				"board",
				"Bandejas, Colunas e Monte",
				(
					"Abra bandejas no topo com cartas de categoria (aba dourada) e acompanhe "
					+ "as bolinhas verdes. O monte vermelho fica à direita na bandeja inferior."
				),
				board,
			)
		),
		(
			GuidedTourStep
			. create(
				"actions",
				"Desfazer, Dica e Auto",
				(
					"Desfaça movimentos sem pressa, peça dicas explicadas ou ative Auto "
					+ "quando não houver mais cartas ocultas bloqueando a mesa."
				),
				actions_row,
			)
		),
	]
	tour_overlay.configure(game_id, steps)
	tour_overlay.set_coach_available(true)

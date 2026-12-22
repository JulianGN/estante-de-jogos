extends RefCounted
## Conteúdo estático da Central de Ajuda, Dicionário de Ícones e Tour Guiado do Buraco (pack-ready).

const ICON_OPEN: Texture2D = preload("res://games/buraco/assets/icons/icon_open.svg")
const ICON_CLOSED: Texture2D = preload("res://games/buraco/assets/icons/icon_closed.svg")
const ICON_MELD: Texture2D = preload("res://games/buraco/assets/icons/icon_meld.svg")
const ICON_EXTEND: Texture2D = preload("res://games/buraco/assets/icons/icon_extend.svg")
const ICON_DISCARD: Texture2D = preload("res://games/buraco/assets/icons/icon_discard.svg")
const ICON_HINT: Texture2D = preload("res://core/assets/icons/icon_hint.svg")
const ICON_SORT: Texture2D = preload("res://games/buraco/assets/icons/icon_sort.svg")
const ICON_UNDO: Texture2D = preload("res://core/assets/icons/icon_undo.svg")
const ICON_RESTART: Texture2D = preload("res://core/assets/icons/icon_restart.svg")
const ICON_HELP: Texture2D = preload("res://core/assets/icons/icon_help.svg")
const ICON_CHEVRON_UP: Texture2D = preload("res://core/assets/icons/icon_chevron_up.svg")
const ICON_CHEVRON_DOWN: Texture2D = preload("res://core/assets/icons/icon_chevron_down.svg")


static func configure_help(
	help_modal: HelpModal, game_id: String, save_manager: SaveManagerService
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
						"MESA",
						"• Esquerda (fundo cobre): Monte.",
						"• Centro (cartas abertas): Lixo.",
						"• Direita (fundo azul): Mortos.",
					]
				)
			),
			(
				"\n"
				. join(
					[
						"SEQUÊNCIAS E CANASTRAS",
						"• Baixe 3+ cartas seguidas do mesmo naipe.",
						"• Até 1 coringa (2) por jogo.",
						"• Selo dourado: Canastra Limpa (+200).",
						"• Selo cobre: Canastra Suja (+100).",
					]
				)
			),
			(
				"\n"
				. join(
					[
						"MODOS",
						"• Aberto: compra do lixo livre.",
						"• Fechado: exige usar o topo do lixo.",
					]
				)
			),
			(
				"\n"
				. join(
					[
						"BATIDA E CONTROLES",
						"• Pegue o morto e tenha 1 canastra limpa.",
						"• Use ▲ e ▼ para recolher topo e rodapé.",
					]
				)
			),
		]
	)
	help_modal.configure(game_id, "Ajuda · Buraco", sections)
	var icon_legend: Array[Dictionary] = [
		{
			"icon": ICON_MELD,
			"label": "Baixar jogo",
			"description": "Baixa 3+ cartas selecionadas do mesmo naipe.",
		},
		{
			"icon": ICON_EXTEND,
			"label": "Encaixar",
			"description": "Adiciona cartas selecionadas a um jogo seu.",
		},
		{
			"icon": ICON_DISCARD,
			"label": "Descartar",
			"description": "Envia a carta selecionada ao lixo e encerra o turno.",
		},
		{
			"icon": ICON_HINT,
			"label": "Dica",
			"description": "Sugere a melhor jogada no momento.",
		},
		{
			"icon": ICON_SORT,
			"label": "Ordenar",
			"description": "Alterna a mão entre ordem por naipe e por valor.",
		},
		{
			"icon": ICON_UNDO,
			"label": "Desfazer",
			"description": "Desfaz baixas e encaixes deste turno antes de descartar.",
		},
		{
			"icon": ICON_OPEN,
			"label": "Buraco Aberto",
			"description": "Compra do lixo liberada a qualquer momento.",
		},
		{
			"icon": ICON_CLOSED,
			"label": "Buraco Fechado",
			"description": "Compra do lixo exige usar a carta do topo em um jogo.",
		},
		{
			"icon": ICON_RESTART,
			"label": "Nova partida",
			"description": "Permite reiniciar escolhendo Aberto ou Fechado.",
		},
		{
			"icon": ICON_HELP,
			"label": "Ajuda",
			"description": "Abre regras, dicionário de ícones e modo tutorial.",
		},
		{
			"icon": ICON_CHEVRON_UP,
			"label": "Recolher / Expandir topo",
			"description": "Oculta ou exibe a barra superior para ampliar a mesa.",
		},
		{
			"icon": ICON_CHEVRON_DOWN,
			"label": "Recolher / Expandir rodapé",
			"description": "Oculta ou exibe os botões inferiores.",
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
	new_game_button: Control,
	board: Control,
	actions_row: Control,
	utils_row: Control,
) -> void:
	if tour_overlay == null:
		return
	tour_overlay.set_save_manager(save_manager)
	tour_overlay.animations_enabled = animations_enabled
	var tour_steps: Array[GuidedTourStep] = [
		(
			GuidedTourStep
			. create(
				"scores",
				"Placar e Modo",
				(
					"Acompanhe seus pontos e os da IA. O ícone de cadeado mostra "
					+ "se a mão atual é Aberta ou Fechada."
				),
				stats_row,
			)
		),
		(
			GuidedTourStep
			. create(
				"new_game",
				"Nova Partida",
				"Use este botão para reiniciar com segurança e escolher entre Aberto ou Fechado.",
				new_game_button,
			)
		),
		(
			GuidedTourStep
			. create(
				"board",
				"Mesa e Mão",
				(
					"Toque no monte ou no lixo para comprar. Depois, selecione cartas "
					+ "da sua mão para baixar, encaixar ou descartar."
				),
				board,
			)
		),
		(
			GuidedTourStep
			. create(
				"actions",
				"Baixar, Encaixar e Descartar",
				(
					"Selecione 3+ cartas do mesmo naipe para Baixar, adicione a um "
					+ "jogo seu em Encaixar ou envie 1 carta ao lixo em Descartar."
				),
				actions_row,
			)
		),
		(
			GuidedTourStep
			. create(
				"utils",
				"Dica, Ordem e Desfazer",
				(
					"Peça uma dica, alterne a ordem das cartas ou desfaça baixas "
					+ "feitas neste turno antes de descartar."
				),
				utils_row,
			)
		),
	]
	tour_overlay.configure(game_id, tour_steps)
	tour_overlay.set_coach_available(true)

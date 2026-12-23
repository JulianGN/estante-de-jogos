extends RefCounted
## Conteúdo estático da Central de Ajuda, legenda de ícones e Tour do Klotski.

const ICON_LEVELS: Texture2D = preload("res://core/assets/icons/icon_levels.svg")
const ICON_HINT: Texture2D = preload("res://core/assets/icons/icon_hint.svg")
const ICON_UNDO: Texture2D = preload("res://core/assets/icons/icon_undo.svg")
const ICON_RESTART: Texture2D = preload("res://core/assets/icons/icon_restart.svg")
const ICON_HELP: Texture2D = preload("res://core/assets/icons/icon_help.svg")
const ICON_CHEVRON_UP: Texture2D = preload("res://core/assets/icons/icon_chevron_up.svg")
const ICON_CHEVRON_DOWN: Texture2D = preload("res://core/assets/icons/icon_chevron_down.svg")


static func get_help_sections() -> PackedStringArray:
	return PackedStringArray(
		[
			(
				"OBJETIVO\nLeve o bloco principal (2×2 carmesim) até a abertura dourada "
				+ "na borda inferior central do tabuleiro."
			),
			(
				"COMO MOVER\nArraste qualquer bloco para os espaços livres ou toque em "
				+ "uma peça e depois no destino destacado. Cada deslize reto (1 ou mais "
				+ "casas na mesma direção) conta como 1 movimento."
			),
			(
				"MAPA DE FASES\nEscolha qualquer desafio diretamente no mapa. Fases "
				+ "verdes já foram concluídas e fases douradas indicam Par Perfeito."
			),
			(
				"PAR E DICAS\nO Par indica o menor número de movimentos possível "
				+ "calculado pelo solver. Use Dica quando precisar ver o próximo "
				+ "movimento ótimo."
			),
		]
	)


static func get_icon_legend() -> Array[Dictionary]:
	return [
		{
			"icon": ICON_LEVELS,
			"label": "Fases",
			"description": "Abre a lista de desafios por dificuldade e seus recordes.",
		},
		{
			"icon": ICON_HINT,
			"label": "Dica",
			"description": "Destaca o próximo movimento ótimo rumo à saída.",
		},
		{
			"icon": ICON_UNDO,
			"label": "Desfazer",
			"description": "Volta o último deslize realizado.",
		},
		{
			"icon": ICON_RESTART,
			"label": "Reiniciar",
			"description": "Volta a fase atual para a posição inicial com confirmação.",
		},
		{
			"icon": ICON_HELP,
			"label": "Ajuda",
			"description": "Abre regras, dicionário de ícones e modo tutorial.",
		},
		{
			"icon": ICON_CHEVRON_UP,
			"label": "Recolher topo",
			"description": "Oculta o cabeçalho e o placar para ampliar o tabuleiro.",
		},
		{
			"icon": ICON_CHEVRON_DOWN,
			"label": "Expandir topo",
			"description": "Exibe novamente o cabeçalho e o placar.",
		},
	]


static func build_tour_steps(
	stats_row: Control,
	board: Control,
	actions_row: Control,
) -> Array[GuidedTourStep]:
	return [
		(
			GuidedTourStep
			. create(
				"stats",
				"Movimentos, Par e Recorde",
				"Acompanhe seus movimentos, compare com o Par mínimo da fase e veja seu recorde.",
				stats_row,
			)
		),
		(
			GuidedTourStep
			. create(
				"board",
				"Tabuleiro e Saída",
				(
					"Arraste blocos ou toque para selecionar e mover. "
					+ "Conduza o bloco carmesim 2×2 até a fenda dourada inferior."
				),
				board,
			)
		),
		(
			GuidedTourStep
			. create(
				"actions",
				"Fases, Dica e Controles",
				"Troque de fase, peça o próximo movimento ótimo, desfaça jogadas ou reinicie.",
				actions_row,
			)
		),
	]

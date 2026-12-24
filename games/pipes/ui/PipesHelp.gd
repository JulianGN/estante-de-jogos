extends RefCounted
## Conteúdo estático da Central de Ajuda, legenda de ícones e Tour do Aqueduto.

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
				"OBJETIVO\nGire os canos de cobre até levar a água da fonte dourada "
				+ "a todas as saídas e peças do tabuleiro, sem deixar pontas abertas."
			),
			(
				"COMO JOGAR\nToque em qualquer cano móvel para girá-lo 90° no sentido "
				+ "horário. Os trechos conectados à fonte ficam azuis na hora."
			),
			(
				"MAPA DE FASES\nEscolha qualquer desafio diretamente no mapa. Fases "
				+ "com check verde já foram concluídas e troféu dourado indica Par Perfeito."
			),
			(
				"DICAS\nO Par mostra o menor número de giros possível. Use Dica para "
				+ "destacar a próxima peça fora de posição."
			),
		]
	)


static func get_icon_legend() -> Array[Dictionary]:
	return [
		{
			"icon": ICON_LEVELS,
			"label": "Fases",
			"description": "Abre o mapa de desafios e mostra quais já foram concluídos.",
		},
		{
			"icon": ICON_HINT,
			"label": "Dica",
			"description": "Destaca uma peça que precisa ser girada para alinhar o fluxo.",
		},
		{
			"icon": ICON_UNDO,
			"label": "Desfazer",
			"description": "Volta o último giro realizado.",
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
				"Giros, Par e Saídas",
				"Acompanhe seus giros, compare com o Par e veja quantas saídas já têm água.",
				stats_row,
			)
		),
		(
			GuidedTourStep
			. create(
				"board",
				"Tabuleiro e Fluxo",
				(
					"Toque nos canos para girar 90°. A fonte dourada fica fixa e a água "
					+ "azul indica todos os trechos já conectados."
				),
				board,
			)
		),
		(
			GuidedTourStep
			. create(
				"actions",
				"Fases, Dica e Controles",
				"Abra o mapa de fases, peça uma dica, desfaça um giro ou reinicie a fase.",
				actions_row,
			)
		),
	]

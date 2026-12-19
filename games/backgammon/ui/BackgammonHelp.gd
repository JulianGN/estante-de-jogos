extends RefCounted
## Conteúdo estático da Central de Ajuda, Dicionário de Ícones e Tour Guiado do Gamão.

const ICON_FAST_FORWARD: Texture2D = preload("res://core/assets/icons/icon_fast_forward.svg")
const ICON_UNDO: Texture2D = preload("res://core/assets/icons/icon_undo.svg")
const ICON_ROLL: Texture2D = preload("res://core/assets/icons/icon_roll.svg")
const ICON_CONFIRM: Texture2D = preload("res://core/assets/icons/icon_confirm.svg")
const ICON_HELP: Texture2D = preload("res://core/assets/icons/icon_help.svg")
const ICON_CHEVRON_UP: Texture2D = preload("res://core/assets/icons/icon_chevron_up.svg")
const ICON_CHEVRON_DOWN: Texture2D = preload("res://core/assets/icons/icon_chevron_down.svg")


static func configure_help(help_modal: HelpModal) -> void:
	if help_modal == null:
		return
	var sections: PackedStringArray = PackedStringArray(
		[
			(
				"OBJETIVO\nLeve suas 15 peças até o seu quadrante final e "
				+ "retire todas do tabuleiro antes do adversário."
			),
			(
				"REGRAS PRINCIPAIS\nUma peça sozinha pode ser capturada e enviada "
				+ "para a barra central. Antes de mover outras peças, você precisa "
				+ "reentrar com as peças da barra."
			),
			(
				"PIPS (B / P)\nMostra a soma de casas que faltam para Brancas (B) "
				+ "e Pretas (P) saírem do tabuleiro. Quanto menor, mais perto da vitória."
			),
		]
	)
	help_modal.configure("backgammon", "Ajuda · Gamão", sections)
	var legend: Array[Dictionary] = [
		{
			"icon": ICON_FAST_FORWARD,
			"label": "Avanço automático",
			"description": "Joga turnos automaticamente para acelerar ou assistir à partida.",
		},
		{
			"icon": ICON_UNDO,
			"label": "Desfazer",
			"description": "Desfaz movimentos feitos neste turno antes de confirmar.",
		},
		{
			"icon": ICON_ROLL,
			"label": "Rolar",
			"description": "Lança os dois dados do turno.",
		},
		{
			"icon": ICON_CONFIRM,
			"label": "Confirmar",
			"description": "Encerra seu turno após usar os dados disponíveis.",
		},
		{
			"icon": ICON_HELP,
			"label": "Ajuda",
			"description": "Abre regras, dicionário de ícones e modo tutorial.",
		},
		{
			"icon": ICON_CHEVRON_UP,
			"label": "Recolher topo",
			"description": "Oculta o cabeçalho para ampliar o tabuleiro.",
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
	board: Control,
	auto_button: Control,
	dice_tray: Control,
	actions_row: Control,
) -> void:
	if tour_overlay == null:
		return
	var tour_steps: Array[GuidedTourStep] = [
		(
			GuidedTourStep
			. create(
				"board",
				"Tabuleiro e Saída",
				(
					"Leve suas 15 peças ao seu quadrante final e retire todas "
					+ "pela bandeja à direita. Peças capturadas vão para a barra central."
				),
				board,
			)
		),
		(
			GuidedTourStep
			. create(
				"auto",
				"Pips e Avanço Automático",
				(
					"B e P mostram quantas casas faltam para cada lado vencer. "
					+ "O botão de avanço rápido joga turnos automaticamente."
				),
				auto_button,
			)
		),
		(
			GuidedTourStep
			. create(
				"dice",
				"Dados do Turno",
				"Aqui ficam os valores rolados. Dados duplos liberam 4 movimentos.",
				dice_tray,
			)
		),
		(
			GuidedTourStep
			. create(
				"actions",
				"Rolar, Desfazer e Confirmar",
				(
					"Toque em Rolar para começar o turno, use Desfazer se mudar "
					+ "de ideia e toque em Confirmar para passar a vez."
				),
				actions_row,
			)
		),
	]
	tour_overlay.configure("backgammon", tour_steps)

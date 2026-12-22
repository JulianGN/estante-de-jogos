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
	tour_overlay.set_coach_available(true)


static func describe_coach_step(
	state: BackgammonState, phase: int, waiting_roll: int, moving: int, confirm: int, over: int
) -> Dictionary:
	if phase == over or BackgammonRules.is_game_over(state):
		var winner: String = (
			"Você venceu!" if state.off_player >= 15 else "Partida guiada concluída."
		)
		return {"action": "done", "message": winner}
	if state.current_turn != BackgammonTypes.Player.PLAYER_ONE:
		return {"action": "wait", "message": "Aguarde a jogada do adversário."}
	if phase == waiting_roll:
		return {"action": "roll", "message": "Toque em Rolar para lançar os dados."}
	if phase == confirm:
		return {"action": "confirm", "message": "Sem mais movimentos. Toque em Confirmar."}
	if phase == moving:
		var seq: BackgammonTurnSequence = choose_best_remaining_sequence(state)
		if seq == null or seq.moves.is_empty():
			return {"action": "confirm", "message": "Toque em Confirmar para passar o turno."}
		var m: BackgammonMove = seq.get_first_move()
		var orig: String = (
			"a barra"
			if m.from_point == BackgammonTypes.BAR_POINT
			else "a casa %d" % (m.from_point + 1)
		)
		var dest: String = (
			"a saída"
			if m.to_point == BackgammonTypes.BEAR_OFF_POINT
			else "a casa %d" % (m.to_point + 1)
		)
		return {
			"action": "move",
			"move": m,
			"message": "Mova de %s para %s (dado %d)." % [orig, dest, m.die_value],
		}
	return {"action": "wait", "message": "Aguarde..."}


static func choose_best_remaining_sequence(state: BackgammonState) -> BackgammonTurnSequence:
	var seqs: Array[BackgammonTurnSequence] = BackgammonRules.get_all_legal_turn_sequences(
		state, state.remaining_dice, true, false
	)
	if seqs.is_empty():
		return null
	var player: BackgammonTypes.Player = state.current_turn
	var best_seq: BackgammonTurnSequence = seqs[0]
	var best_score: float = BackgammonAI.evaluate_state(best_seq.resulting_state, player)
	for i in range(1, seqs.size()):
		var score: float = BackgammonAI.evaluate_state(seqs[i].resulting_state, player)
		if score > best_score:
			best_score = score
			best_seq = seqs[i]
	return best_seq


static func build_result(
	state: BackgammonState,
	mode: CoreTypes.GameMode,
	difficulty: CoreTypes.Difficulty,
	winner_label: String,
	started_msec: int,
) -> GameResult:
	var winner: BackgammonTypes.Player = BackgammonRules.get_winner(state)
	var victory: BackgammonTypes.VictoryType = BackgammonRules.get_victory_type(state)
	var outcome: CoreTypes.MatchOutcome = (
		CoreTypes.MatchOutcome.WIN
		if winner == BackgammonTypes.Player.PLAYER_ONE
		else CoreTypes.MatchOutcome.LOSS
	)
	var elapsed_sec: int = maxi(
		1,
		int(floor(float(Time.get_ticks_msec() - started_msec) / 1000.0)),
	)
	return (
		GameResult
		. create(
			"backgammon",
			mode,
			outcome,
			difficulty,
			winner_label,
			BackgammonTypes.victory_multiplier(victory),
			BackgammonTypes.victory_label(victory),
			elapsed_sec,
			{
				"pips_p1": state.get_pip_count(BackgammonTypes.Player.PLAYER_ONE),
				"pips_p2": state.get_pip_count(BackgammonTypes.Player.PLAYER_TWO),
			},
		)
	)

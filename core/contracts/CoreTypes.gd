class_name CoreTypes
extends RefCounted

enum GameMode { VS_AI, LOCAL_TWO_PLAYERS, SOLO }
enum Difficulty { EASY, MEDIUM, HARD }
enum MatchOutcome { WIN, LOSS, DRAW, ABORTED, FORFEIT }
enum RankingProfile { COMPETITIVE, TIMED_CHALLENGE, TIMED_SOLITAIRE, STAGE_PUZZLE }
enum DeliveryMode { BUNDLED, ON_DEMAND }
enum LaunchIntent { AUTO, RESUME, NEW_GAME }
enum GameCategory { BOARD, CARDS, LOGIC }
enum GameMood { RELAXING, FUN, FAST, CHALLENGING, STRATEGIC }

const FILTER_NONE: int = -1


static func game_mode_to_key(mode: GameMode) -> String:
	match mode:
		GameMode.VS_AI:
			return "vs_ai"
		GameMode.LOCAL_TWO_PLAYERS:
			return "local_two_players"
		GameMode.SOLO:
			return "solo"
	return "vs_ai"


static func game_mode_from_key(key: String) -> GameMode:
	match key.strip_edges().to_lower():
		"local_two_players":
			return GameMode.LOCAL_TWO_PLAYERS
		"solo":
			return GameMode.SOLO
		_:
			return GameMode.VS_AI


static func game_mode_label(mode: GameMode) -> String:
	match mode:
		GameMode.VS_AI:
			return "Contra IA"
		GameMode.LOCAL_TWO_PLAYERS:
			return "2 Jogadores"
		GameMode.SOLO:
			return "Solo"
	return "Desconhecido"


## Modos em que o jogador escolhe uma dificuldade (IA ou desafio solo).
static func mode_uses_difficulty(mode: GameMode) -> bool:
	return mode == GameMode.VS_AI or mode == GameMode.SOLO


static func difficulty_to_key(difficulty: Difficulty) -> String:
	match difficulty:
		Difficulty.EASY:
			return "easy"
		Difficulty.MEDIUM:
			return "medium"
		Difficulty.HARD:
			return "hard"
	return "medium"


static func difficulty_from_key(key: String) -> Difficulty:
	match key.strip_edges().to_lower():
		"easy":
			return Difficulty.EASY
		"hard":
			return Difficulty.HARD
		_:
			return Difficulty.MEDIUM


static func difficulty_label(difficulty: Difficulty) -> String:
	match difficulty:
		Difficulty.EASY:
			return "Fácil"
		Difficulty.MEDIUM:
			return "Médio"
		Difficulty.HARD:
			return "Difícil"
	return "Médio"


static func all_difficulties() -> Array[Difficulty]:
	return [Difficulty.EASY, Difficulty.MEDIUM, Difficulty.HARD]


static func outcome_to_key(outcome: MatchOutcome) -> String:
	match outcome:
		MatchOutcome.WIN:
			return "win"
		MatchOutcome.LOSS:
			return "loss"
		MatchOutcome.DRAW:
			return "draw"
		MatchOutcome.ABORTED:
			return "aborted"
		MatchOutcome.FORFEIT:
			return "forfeit"
	return "aborted"


static func outcome_label(outcome: MatchOutcome) -> String:
	match outcome:
		MatchOutcome.WIN:
			return "Vitória"
		MatchOutcome.LOSS:
			return "Derrota"
		MatchOutcome.DRAW:
			return "Empate"
		MatchOutcome.ABORTED:
			return "Partida Encerrada"
		MatchOutcome.FORFEIT:
			return "Desistência"
	return "Partida Encerrada"


static func delivery_mode_to_key(delivery: DeliveryMode) -> String:
	match delivery:
		DeliveryMode.ON_DEMAND:
			return "on_demand"
	return "bundled"


static func delivery_mode_from_key(key: String) -> DeliveryMode:
	match key.strip_edges().to_lower():
		"on_demand":
			return DeliveryMode.ON_DEMAND
		_:
			return DeliveryMode.BUNDLED


static func launch_intent_to_key(intent: LaunchIntent) -> String:
	match intent:
		LaunchIntent.RESUME:
			return "resume"
		LaunchIntent.NEW_GAME:
			return "new_game"
	return "auto"


static func launch_intent_from_key(key: String) -> LaunchIntent:
	match key.strip_edges().to_lower():
		"resume":
			return LaunchIntent.RESUME
		"new_game":
			return LaunchIntent.NEW_GAME
		_:
			return LaunchIntent.AUTO


## Formata segundos como "mm:ss" (ou "h:mm:ss" acima de 1 hora).
@warning_ignore("integer_division")
static func format_duration(total_seconds: int) -> String:
	var secs: int = maxi(0, total_seconds)
	var hours: int = secs / 3600
	var minutes: int = (secs % 3600) / 60
	var seconds: int = secs % 60
	if hours > 0:
		return "%d:%02d:%02d" % [hours, minutes, seconds]
	return "%02d:%02d" % [minutes, seconds]


static func category_to_key(category: GameCategory) -> String:
	var key: String = "logic"
	match category:
		GameCategory.BOARD:
			key = "board"
		GameCategory.CARDS:
			key = "cards"
		GameCategory.LOGIC:
			key = "logic"
	return key


static func category_from_key(key: String) -> GameCategory:
	var category: GameCategory = GameCategory.LOGIC
	match key.strip_edges().to_lower():
		"board":
			category = GameCategory.BOARD
		"cards":
			category = GameCategory.CARDS
		_:
			category = GameCategory.LOGIC
	return category


static func category_label(category: GameCategory) -> String:
	var label: String = "Lógica"
	match category:
		GameCategory.BOARD:
			label = "Tabuleiro"
		GameCategory.CARDS:
			label = "Baralho"
		GameCategory.LOGIC:
			label = "Lógica"
	return label


static func all_categories() -> Array[GameCategory]:
	return [GameCategory.BOARD, GameCategory.CARDS, GameCategory.LOGIC]


static func mood_to_key(mood: GameMood) -> String:
	var key: String = "challenging"
	match mood:
		GameMood.RELAXING:
			key = "relaxing"
		GameMood.FUN:
			key = "fun"
		GameMood.FAST:
			key = "fast"
		GameMood.CHALLENGING:
			key = "challenging"
		GameMood.STRATEGIC:
			key = "strategic"
	return key


static func mood_from_key(key: String) -> GameMood:
	var mood: GameMood = GameMood.CHALLENGING
	match key.strip_edges().to_lower():
		"relaxing":
			mood = GameMood.RELAXING
		"fun":
			mood = GameMood.FUN
		"fast":
			mood = GameMood.FAST
		"strategic":
			mood = GameMood.STRATEGIC
		_:
			mood = GameMood.CHALLENGING
	return mood


static func mood_label(mood: GameMood) -> String:
	var label: String = "Desafiador"
	match mood:
		GameMood.RELAXING:
			label = "Relaxante"
		GameMood.FUN:
			label = "Divertido"
		GameMood.FAST:
			label = "Rápido"
		GameMood.CHALLENGING:
			label = "Desafiador"
		GameMood.STRATEGIC:
			label = "Estratégico"
	return label


static func all_moods() -> Array[GameMood]:
	return [
		GameMood.RELAXING,
		GameMood.FUN,
		GameMood.FAST,
		GameMood.CHALLENGING,
		GameMood.STRATEGIC,
	]


static func all_ranking_profiles() -> Array[RankingProfile]:
	return [
		RankingProfile.COMPETITIVE,
		RankingProfile.TIMED_CHALLENGE,
		RankingProfile.TIMED_SOLITAIRE,
		RankingProfile.STAGE_PUZZLE,
	]


static func ranking_profile_to_key(profile: RankingProfile) -> String:
	var key: String = "competitive"
	match profile:
		RankingProfile.COMPETITIVE:
			key = "competitive"
		RankingProfile.TIMED_CHALLENGE:
			key = "timed_challenge"
		RankingProfile.TIMED_SOLITAIRE:
			key = "timed_solitaire"
		RankingProfile.STAGE_PUZZLE:
			key = "stage_puzzle"
	return key

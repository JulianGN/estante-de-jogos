extends TestCase


func test_valid_metadata_passes() -> void:
	var meta: GameMetadata = _build_valid_metadata()
	assert_true(meta.is_valid(), "Metadados válidos devem passar.")
	assert_eq(meta.validate().size(), 0)
	assert_eq(meta.get_supported_modes().size(), 2)
	assert_true(meta.supports_mode(CoreTypes.GameMode.VS_AI))
	assert_true(meta.supports_mode(CoreTypes.GameMode.LOCAL_TWO_PLAYERS))
	assert_true(meta.supports_difficulty(CoreTypes.Difficulty.HARD))
	assert_eq(meta.get_default_difficulty(), CoreTypes.Difficulty.MEDIUM)


func test_invalid_id_rejected() -> void:
	var empty_id: GameMetadata = _build_valid_metadata()
	empty_id.id = ""
	assert_false(empty_id.is_valid(), "ID vazio deve falhar.")

	var uppercase_id: GameMetadata = _build_valid_metadata()
	uppercase_id.id = "BackGammon"
	assert_false(uppercase_id.is_valid(), "ID com maiúsculas deve falhar.")

	var spaced_id: GameMetadata = _build_valid_metadata()
	spaced_id.id = "meu jogo"
	assert_false(spaced_id.is_valid(), "ID com espaço deve falhar.")


func test_invalid_title_and_scene_rejected() -> void:
	var no_title: GameMetadata = _build_valid_metadata()
	no_title.title = "   "
	assert_false(no_title.is_valid(), "Título em branco deve falhar.")

	var bad_scene: GameMetadata = _build_valid_metadata()
	bad_scene.scene_path = "games/backgammon/BackgammonGame.gd"
	assert_false(bad_scene.is_valid(), "scene_path inválido deve falhar.")


func test_modes_and_difficulties_invariants() -> void:
	var no_modes: GameMetadata = _build_valid_metadata()
	no_modes.supports_ai = false
	no_modes.supports_local_multiplayer = false
	assert_false(no_modes.is_valid(), "Jogo sem nenhum modo suportado deve falhar.")

	var ai_without_diff: GameMetadata = _build_valid_metadata()
	ai_without_diff.supports_ai = true
	ai_without_diff.supported_difficulties = []
	assert_false(ai_without_diff.is_valid(), "Jogo com IA sem dificuldades deve falhar.")

	var local_only: GameMetadata = _build_valid_metadata()
	local_only.supports_ai = false
	local_only.supports_local_multiplayer = true
	local_only.supported_difficulties = []
	assert_true(local_only.is_valid(), "Jogo só 2 jogadores locais pode não ter dificuldades.")
	assert_false(local_only.supports_difficulty(CoreTypes.Difficulty.EASY))


func test_default_difficulty_fallback() -> void:
	var meta: GameMetadata = _build_valid_metadata()
	meta.supported_difficulties = [CoreTypes.Difficulty.HARD]
	assert_eq(meta.get_default_difficulty(), CoreTypes.Difficulty.HARD)


func test_taxonomy_validation_and_filter_matching() -> void:
	var meta: GameMetadata = _build_valid_metadata()
	assert_eq(meta.get_category_label(), "Tabuleiro")
	assert_true(meta.has_mood(CoreTypes.GameMood.STRATEGIC))
	assert_true(meta.has_mood(CoreTypes.GameMood.CHALLENGING))
	assert_false(meta.has_mood(CoreTypes.GameMood.RELAXING))
	assert_eq(meta.get_mood_labels(), PackedStringArray(["Estratégico", "Desafiador"]))

	assert_true(meta.matches_filter())
	assert_true(meta.matches_filter(CoreTypes.GameCategory.BOARD, CoreTypes.FILTER_NONE))
	assert_true(meta.matches_filter(CoreTypes.FILTER_NONE, CoreTypes.GameMood.STRATEGIC))
	assert_true(meta.matches_filter(CoreTypes.GameCategory.BOARD, CoreTypes.GameMood.CHALLENGING))
	assert_false(meta.matches_filter(CoreTypes.GameCategory.CARDS, CoreTypes.FILTER_NONE))
	assert_false(meta.matches_filter(CoreTypes.FILTER_NONE, CoreTypes.GameMood.FUN))

	var empty_moods: GameMetadata = _build_valid_metadata()
	empty_moods.moods = []
	assert_false(empty_moods.is_valid(), "Jogo sem nenhum clima deve falhar.")

	var duplicate_moods: GameMetadata = _build_valid_metadata()
	duplicate_moods.moods = [CoreTypes.GameMood.FUN, CoreTypes.GameMood.FUN]
	assert_false(duplicate_moods.is_valid(), "Jogo com climas duplicados deve falhar.")


func test_ranking_profile_validation_and_helpers() -> void:
	var comp: GameMetadata = _build_valid_metadata()
	assert_eq(comp.ranking_profile, CoreTypes.RankingProfile.COMPETITIVE)
	assert_false(comp.uses_time_ranking())
	assert_true(comp.tracks_losses())
	assert_false(comp.tracks_forfeits())
	assert_true(comp.tracks_win_rate())
	assert_true(comp.uses_multi_difficulty_ranking())

	var comp_draws: GameMetadata = _build_valid_metadata()
	comp_draws.supports_draws = true
	assert_true(comp_draws.is_valid(), "Jogo competitivo pode habilitar empates.")

	var challenge: GameMetadata = _build_valid_metadata()
	challenge.ranking_profile = CoreTypes.RankingProfile.TIMED_CHALLENGE
	challenge.supports_draws = true
	assert_false(challenge.is_valid(), "Apenas jogos competitivos podem habilitar empates.")
	challenge.supports_draws = false
	assert_true(challenge.is_valid())
	assert_true(challenge.uses_time_ranking())
	assert_true(challenge.tracks_losses())
	assert_false(challenge.tracks_forfeits())

	var solitaire: GameMetadata = _build_valid_metadata()
	solitaire.ranking_profile = CoreTypes.RankingProfile.TIMED_SOLITAIRE
	assert_true(solitaire.is_valid())
	assert_true(solitaire.uses_time_ranking())
	assert_false(solitaire.tracks_losses())
	assert_true(solitaire.tracks_forfeits())
	assert_true(solitaire.tracks_win_rate())

	var puzzle: GameMetadata = _build_valid_metadata()
	puzzle.ranking_profile = CoreTypes.RankingProfile.STAGE_PUZZLE
	puzzle.supported_difficulties = [CoreTypes.Difficulty.EASY]
	assert_true(puzzle.is_valid())
	assert_true(puzzle.uses_time_ranking())
	assert_false(puzzle.tracks_losses())
	assert_false(puzzle.tracks_forfeits())
	assert_false(puzzle.tracks_win_rate())
	assert_false(puzzle.uses_multi_difficulty_ranking())


func _build_valid_metadata() -> GameMetadata:
	var meta: GameMetadata = GameMetadata.new()
	meta.id = "backgammon"
	meta.title = "Gamão"
	meta.description = "Jogo de tabuleiro clássico."
	meta.category = CoreTypes.GameCategory.BOARD
	meta.moods = [CoreTypes.GameMood.STRATEGIC, CoreTypes.GameMood.CHALLENGING]
	meta.scene_path = "res://games/backgammon/ui/BackgammonGame.tscn"
	meta.supports_ai = true
	meta.supports_local_multiplayer = true
	meta.supported_difficulties = [
		CoreTypes.Difficulty.EASY,
		CoreTypes.Difficulty.MEDIUM,
		CoreTypes.Difficulty.HARD,
	]
	return meta

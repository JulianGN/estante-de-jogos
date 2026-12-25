class_name GameMetadata
extends Resource

const PACK_SHA256_LENGTH: int = 64

@export var id: String = ""
@export var title: String = ""
@export_multiline var description: String = ""
@export var category: CoreTypes.GameCategory = CoreTypes.GameCategory.LOGIC
@export var moods: Array[CoreTypes.GameMood] = [CoreTypes.GameMood.CHALLENGING]
@export var icon: Texture2D
@export var accent_color: Color = Color(0.85, 0.55, 0.2, 1.0)
@export_file("*.tscn") var scene_path: String = ""
@export var supports_ai: bool = true
@export var supports_local_multiplayer: bool = false
@export var supports_solo: bool = false
@export var supported_difficulties: Array[CoreTypes.Difficulty] = [
	CoreTypes.Difficulty.EASY,
	CoreTypes.Difficulty.MEDIUM,
	CoreTypes.Difficulty.HARD,
]
@export var enabled: bool = true
@export var sort_order: int = 100

@export_group("Ranking")
@export var ranking_profile: CoreTypes.RankingProfile = CoreTypes.RankingProfile.COMPETITIVE
@export var supports_draws: bool = false

@export_group("Entrega")
## BUNDLED: conteúdo embutido no APK. ON_DEMAND: conteúdo em pacote .pck instalado à parte.
@export var delivery: CoreTypes.DeliveryMode = CoreTypes.DeliveryMode.BUNDLED
## Versão do conteúdo do jogo (incrementar a cada novo pacote publicado).
@export var content_version: int = 1
## SHA-256 (hex minúsculo) esperado do pacote .pck. Obrigatório para ON_DEMAND: como o
## catálogo é distribuído dentro do APK assinado, o hash fixado garante a integridade do pacote.
@export var pack_sha256: String = ""


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	var clean_id: String = id.strip_edges()
	if clean_id.is_empty():
		errors.append("O campo 'id' não pode ser vazio.")
	else:
		var id_regex: RegEx = RegEx.new()
		var compile_err: Error = id_regex.compile("^[a-z0-9_-]+$")
		if compile_err != OK or id_regex.search(clean_id) == null:
			errors.append("O campo 'id' deve conter apenas [a-z0-9_-].")

	if title.strip_edges().is_empty():
		errors.append("O campo 'title' não pode ser vazio.")

	var clean_scene: String = scene_path.strip_edges()
	if not clean_scene.begins_with("res://") or not clean_scene.ends_with(".tscn"):
		errors.append("O campo 'scene_path' deve apontar para uma cena .tscn em res://.")

	if get_supported_modes().is_empty():
		errors.append("O jogo deve suportar ao menos um modo (Solo, IA ou 2 Jogadores).")

	if uses_difficulty() and supported_difficulties.is_empty():
		errors.append("Jogos com IA ou modo Solo devem listar ao menos uma dificuldade.")

	if content_version < 1:
		errors.append("O campo 'content_version' deve ser maior ou igual a 1.")

	if delivery == CoreTypes.DeliveryMode.ON_DEMAND:
		if not is_valid_sha256(pack_sha256):
			errors.append("Jogos ON_DEMAND exigem 'pack_sha256' com 64 caracteres hexadecimais.")

	if not CoreTypes.all_categories().has(category):
		errors.append("O campo 'category' deve conter uma categoria válida.")

	if moods.is_empty():
		errors.append("O jogo deve declarar ao menos um clima.")
	else:
		var valid_moods: Array[CoreTypes.GameMood] = CoreTypes.all_moods()
		var seen_moods: Dictionary = {}
		for mood in moods:
			if not valid_moods.has(mood):
				errors.append("O campo 'moods' contém um clima inválido.")
				break
			if seen_moods.has(mood):
				errors.append("O campo 'moods' não pode conter climas duplicados.")
				break
			seen_moods[mood] = true

	if not icon_path_valid(icon):
		errors.append("O ícone deve ficar no catálogo do app base (res://core/catalog/).")

	if not CoreTypes.all_ranking_profiles().has(ranking_profile):
		errors.append("O campo 'ranking_profile' deve conter um perfil válido.")

	if supports_draws and ranking_profile != CoreTypes.RankingProfile.COMPETITIVE:
		errors.append("Apenas jogos competitivos podem habilitar 'supports_draws'.")

	return errors


func is_valid() -> bool:
	return validate().is_empty()


func uses_difficulty() -> bool:
	return supports_ai or supports_solo


func uses_time_ranking() -> bool:
	return ranking_profile != CoreTypes.RankingProfile.COMPETITIVE


func tracks_losses() -> bool:
	return (
		ranking_profile == CoreTypes.RankingProfile.COMPETITIVE
		or ranking_profile == CoreTypes.RankingProfile.TIMED_CHALLENGE
	)


func tracks_forfeits() -> bool:
	return ranking_profile == CoreTypes.RankingProfile.TIMED_SOLITAIRE


func tracks_win_rate() -> bool:
	return ranking_profile != CoreTypes.RankingProfile.STAGE_PUZZLE


func uses_multi_difficulty_ranking() -> bool:
	return uses_difficulty() and supported_difficulties.size() > 1


func get_supported_modes() -> Array[CoreTypes.GameMode]:
	var modes: Array[CoreTypes.GameMode] = []
	if supports_solo:
		modes.append(CoreTypes.GameMode.SOLO)
	if supports_ai:
		modes.append(CoreTypes.GameMode.VS_AI)
	if supports_local_multiplayer:
		modes.append(CoreTypes.GameMode.LOCAL_TWO_PLAYERS)
	return modes


func supports_mode(mode: CoreTypes.GameMode) -> bool:
	match mode:
		CoreTypes.GameMode.VS_AI:
			return supports_ai
		CoreTypes.GameMode.LOCAL_TWO_PLAYERS:
			return supports_local_multiplayer
		CoreTypes.GameMode.SOLO:
			return supports_solo
	return false


func supports_difficulty(difficulty: CoreTypes.Difficulty) -> bool:
	if not uses_difficulty():
		return false
	return supported_difficulties.has(difficulty)


func get_default_difficulty() -> CoreTypes.Difficulty:
	if supported_difficulties.has(CoreTypes.Difficulty.MEDIUM):
		return CoreTypes.Difficulty.MEDIUM
	if not supported_difficulties.is_empty():
		return supported_difficulties[0]
	return CoreTypes.Difficulty.MEDIUM


func is_on_demand() -> bool:
	return delivery == CoreTypes.DeliveryMode.ON_DEMAND


func get_category_label() -> String:
	return CoreTypes.category_label(category)


func has_mood(mood: CoreTypes.GameMood) -> bool:
	return moods.has(mood)


func get_mood_labels() -> PackedStringArray:
	var labels: PackedStringArray = PackedStringArray()
	for mood in moods:
		labels.append(CoreTypes.mood_label(mood))
	return labels


func matches_filter(
	category_filter: int = CoreTypes.FILTER_NONE,
	mood_filter: int = CoreTypes.FILTER_NONE,
) -> bool:
	if category_filter != CoreTypes.FILTER_NONE and int(category) != category_filter:
		return false
	if mood_filter != CoreTypes.FILTER_NONE and not moods.has(mood_filter as CoreTypes.GameMood):
		return false
	return true


static func icon_path_valid(tex: Texture2D) -> bool:
	if tex == null or tex.resource_path.is_empty():
		return true
	return tex.resource_path.begins_with("res://core/catalog/")


static func is_valid_sha256(value: String) -> bool:
	var clean: String = value.strip_edges().to_lower()
	if clean.length() != PACK_SHA256_LENGTH:
		return false
	return clean.is_valid_hex_number(false)

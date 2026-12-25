class_name SaveManagerService
extends Node

signal stats_updated(game_id: String)
signal settings_updated

const SCHEMA_VERSION: int = 1
const DEFAULT_SAVE_PATH: String = "user://estante_save.json"

var save_file_path: String = DEFAULT_SAVE_PATH

var _data: Dictionary = {}
var _loaded: bool = false


func _ready() -> void:
	load_data()


func load_data() -> void:
	_data = _create_default_data()
	_loaded = true
	if not FileAccess.file_exists(save_file_path):
		return

	var file: FileAccess = FileAccess.open(save_file_path, FileAccess.READ)
	if file == null:
		push_warning(
			"SaveManager: falha ao abrir '%s' (%d)." % [save_file_path, FileAccess.get_open_error()]
		)
		return

	var raw_text: String = file.get_as_text()
	file.close()
	if raw_text.strip_edges().is_empty():
		return

	var json: JSON = JSON.new()
	var parse_err: Error = json.parse(raw_text)
	if parse_err != OK or not json.data is Dictionary:
		push_warning("SaveManager: arquivo '%s' corrompido; usando estado padrão." % save_file_path)
		return

	_data = _normalize_loaded_data(json.data as Dictionary)


func save_data() -> Error:
	_ensure_loaded()
	var file: FileAccess = FileAccess.open(save_file_path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()

	var json_text: String = JSON.stringify(_data, "\t")
	var stored: bool = file.store_string(json_text)
	file.close()
	if not stored:
		return ERR_FILE_CANT_WRITE
	return OK


func reset_all() -> void:
	_data = _create_default_data()
	_loaded = true
	var err: Error = save_data()
	if err != OK:
		push_warning("SaveManager: falha ao salvar reset (%d)." % err)
	settings_updated.emit()


static func compute_win_rate(stats: Dictionary) -> int:
	var played: int = int(stats.get("matches_played", 0))
	if played <= 0:
		return 0
	var wins: int = int(stats.get("wins", 0))
	return int(round(float(wins) * 100.0 / float(played)))


func reset_game_stats(game_id: String) -> void:
	var clean_id: String = game_id.strip_edges()
	if clean_id.is_empty():
		return
	_ensure_loaded()
	var games: Dictionary = _data.get("games", {}) as Dictionary
	if games.has(clean_id):
		var entry: Dictionary = _ensure_game_entry(clean_id)
		entry["stats"] = _create_empty_stats()
		games[clean_id] = entry
		_data["games"] = games
		var err: Error = save_data()
		if err != OK:
			push_warning("SaveManager: falha ao zerar placar de '%s' (%d)." % [clean_id, err])
	stats_updated.emit(clean_id)


func reset_all_stats() -> void:
	_ensure_loaded()
	var games: Dictionary = _data.get("games", {}) as Dictionary
	for game_key: Variant in games.keys():
		var game_id: String = str(game_key)
		var entry: Dictionary = _ensure_game_entry(game_id)
		entry["stats"] = _create_empty_stats()
		games[game_id] = entry
	_data["games"] = games
	var err: Error = save_data()
	if err != OK:
		push_warning("SaveManager: falha ao zerar todos os placares (%d)." % err)
	stats_updated.emit("")


func get_settings() -> Dictionary:
	_ensure_loaded()
	var settings: Dictionary = _data.get("settings", {}) as Dictionary
	return settings.duplicate(true)


func get_setting(key: String, default_value: Variant = null) -> Variant:
	_ensure_loaded()
	var settings: Dictionary = _data.get("settings", {}) as Dictionary
	return settings.get(key, default_value)


func set_setting(key: String, value: Variant) -> void:
	_ensure_loaded()
	var settings: Dictionary = _data.get("settings", {}) as Dictionary
	settings[key] = value
	_data["settings"] = settings
	var err: Error = save_data()
	if err != OK:
		push_warning("SaveManager: falha ao salvar configuração '%s' (%d)." % [key, err])
	settings_updated.emit()


func record_game_result(result: GameResult) -> bool:
	if result == null or not result.is_valid():
		return false
	if result.outcome == CoreTypes.MatchOutcome.ABORTED:
		return false

	_ensure_loaded()
	result.is_new_best_time = false
	result.previous_best_time_seconds = 0
	var game_entry: Dictionary = _ensure_game_entry(result.game_id)
	var stats: Dictionary = game_entry["stats"] as Dictionary
	_apply_outcome_to_stats(stats, result.outcome)

	var is_timed_win: bool = (
		result.timed
		and result.outcome == CoreTypes.MatchOutcome.WIN
		and result.duration_seconds > 0
	)
	if is_timed_win:
		stats["timed_wins"] = int(stats.get("timed_wins", 0)) + 1
		stats["total_win_time_seconds"] = (
			int(stats.get("total_win_time_seconds", 0)) + result.duration_seconds
		)

	if CoreTypes.mode_uses_difficulty(result.mode):
		var diff_key: String = CoreTypes.difficulty_to_key(result.difficulty)
		var by_difficulty: Dictionary = stats.get("by_difficulty", {}) as Dictionary
		var diff_stats: Dictionary = (
			_normalize_diff_stats(by_difficulty[diff_key] as Dictionary)
			if by_difficulty.has(diff_key) and by_difficulty[diff_key] is Dictionary
			else _create_empty_diff_stats()
		)
		diff_stats["matches_played"] = int(diff_stats.get("matches_played", 0)) + 1
		match result.outcome:
			CoreTypes.MatchOutcome.WIN:
				diff_stats["wins"] = int(diff_stats.get("wins", 0)) + 1
			CoreTypes.MatchOutcome.LOSS:
				diff_stats["losses"] = int(diff_stats.get("losses", 0)) + 1
			CoreTypes.MatchOutcome.DRAW:
				diff_stats["draws"] = int(diff_stats.get("draws", 0)) + 1
			CoreTypes.MatchOutcome.FORFEIT:
				diff_stats["forfeits"] = int(diff_stats.get("forfeits", 0)) + 1

		if is_timed_win:
			diff_stats["timed_wins"] = int(diff_stats.get("timed_wins", 0)) + 1
			diff_stats["total_win_time_seconds"] = (
				int(diff_stats.get("total_win_time_seconds", 0)) + result.duration_seconds
			)
			var best_times: Dictionary = stats.get("best_time_by_difficulty", {}) as Dictionary
			var previous: int = int(best_times.get(diff_key, 0))
			if previous <= 0 or result.duration_seconds < previous:
				best_times[diff_key] = result.duration_seconds
				diff_stats["best_time_seconds"] = result.duration_seconds
				result.is_new_best_time = true
				result.previous_best_time_seconds = previous
			else:
				diff_stats["best_time_seconds"] = previous
			stats["best_time_by_difficulty"] = best_times
			var prev_overall: int = int(stats.get("best_time_seconds", 0))
			if prev_overall <= 0 or result.duration_seconds < prev_overall:
				stats["best_time_seconds"] = result.duration_seconds

		by_difficulty[diff_key] = diff_stats
		stats["by_difficulty"] = by_difficulty
	elif is_timed_win:
		var prev_overall: int = int(stats.get("best_time_seconds", 0))
		if prev_overall <= 0 or result.duration_seconds < prev_overall:
			stats["best_time_seconds"] = result.duration_seconds
			result.is_new_best_time = true
			result.previous_best_time_seconds = prev_overall

	if (
		result.outcome == CoreTypes.MatchOutcome.WIN
		and result.record_special_win
		and not result.score_label.strip_edges().is_empty()
	):
		var special_wins: Dictionary = stats.get("special_wins", {}) as Dictionary
		var label_key: String = result.score_label.strip_edges()
		special_wins[label_key] = int(special_wins.get(label_key, 0)) + 1
		stats["special_wins"] = special_wins

	game_entry["stats"] = stats
	var games: Dictionary = _data["games"] as Dictionary
	games[result.game_id] = game_entry
	_data["games"] = games

	var err: Error = save_data()
	if err != OK:
		push_warning(
			"SaveManager: falha ao persistir resultado de '%s' (%d)." % [result.game_id, err]
		)
	stats_updated.emit(result.game_id)
	return true


func get_game_stats(game_id: String) -> Dictionary:
	_ensure_loaded()
	var games: Dictionary = _data.get("games", {}) as Dictionary
	if not games.has(game_id):
		return _create_empty_stats()
	var game_entry: Dictionary = games[game_id] as Dictionary
	var raw_stats: Dictionary = game_entry.get("stats", {}) as Dictionary
	return _normalize_stats_dict(raw_stats)


func get_game_custom_data(game_id: String) -> Dictionary:
	_ensure_loaded()
	var games: Dictionary = _data.get("games", {}) as Dictionary
	if not games.has(game_id):
		return {}
	var game_entry: Dictionary = games[game_id] as Dictionary
	var custom_data: Variant = game_entry.get("custom_data", {})
	if custom_data is Dictionary:
		return (custom_data as Dictionary).duplicate(true)
	return {}


func set_game_custom_data(game_id: String, data: Dictionary) -> Error:
	var clean_id: String = game_id.strip_edges()
	if clean_id.is_empty():
		return ERR_INVALID_PARAMETER
	_ensure_loaded()
	var game_entry: Dictionary = _ensure_game_entry(clean_id)
	game_entry["custom_data"] = data.duplicate(true)
	var games: Dictionary = _data["games"] as Dictionary
	games[clean_id] = game_entry
	_data["games"] = games
	return save_data()


func get_pending_matches(metadata: GameMetadata) -> Array[Dictionary]:
	var pending: Array[Dictionary] = []
	if metadata == null or metadata.id.strip_edges().is_empty():
		return pending
	var data: Dictionary = get_game_custom_data(metadata.id)
	var raw_matches: Variant = data.get("active_matches", {})
	if not raw_matches is Dictionary:
		return pending

	var supported_modes: Array[CoreTypes.GameMode] = metadata.get_supported_modes()
	var default_mode: CoreTypes.GameMode = (
		supported_modes[0] if not supported_modes.is_empty() else CoreTypes.GameMode.SOLO
	)
	var matches_dict: Dictionary = raw_matches as Dictionary
	for diff_key: Variant in matches_dict.keys():
		var raw_entry: Variant = matches_dict[diff_key]
		if not raw_entry is Dictionary or (raw_entry as Dictionary).is_empty():
			continue
		var clean_key: String = str(diff_key).strip_edges().to_lower()
		var diff: CoreTypes.Difficulty = CoreTypes.difficulty_from_key(clean_key)
		if CoreTypes.difficulty_to_key(diff) != clean_key:
			continue
		if metadata.uses_difficulty() and not metadata.supports_difficulty(diff):
			continue

		var entry: Dictionary = raw_entry as Dictionary
		var mode: CoreTypes.GameMode = default_mode
		if entry.has("mode"):
			var parsed_mode: CoreTypes.GameMode = CoreTypes.game_mode_from_key(str(entry["mode"]))
			if metadata.supports_mode(parsed_mode):
				mode = parsed_mode

		(
			pending
			. append(
				{
					"game_id": metadata.id,
					"difficulty": diff,
					"difficulty_key": clean_key,
					"mode": mode,
					"elapsed_seconds": maxi(0, int(entry.get("elapsed_seconds", 0))),
					"saved_at": maxi(0, int(entry.get("saved_at", 0))),
					"summary": str(entry.get("hub_summary", "")).strip_edges(),
				}
			)
		)

	pending.sort_custom(_compare_pending_matches)
	return pending


func has_pending_matches(metadata: GameMetadata) -> bool:
	return not get_pending_matches(metadata).is_empty()


func _compare_pending_matches(a: Dictionary, b: Dictionary) -> bool:
	var saved_a: int = int(a.get("saved_at", 0))
	var saved_b: int = int(b.get("saved_at", 0))
	if saved_a != saved_b:
		return saved_a > saved_b
	return int(a.get("difficulty", 0)) < int(b.get("difficulty", 0))


func _ensure_loaded() -> void:
	if not _loaded:
		load_data()


func _create_default_data() -> Dictionary:
	return {
		"schema_version": SCHEMA_VERSION,
		"settings":
		{
			"sfx_enabled": true,
			"music_enabled": true,
		},
		"games": {},
	}


func _create_empty_stats() -> Dictionary:
	return {
		"matches_played": 0,
		"wins": 0,
		"losses": 0,
		"draws": 0,
		"forfeits": 0,
		"current_streak": 0,
		"best_streak": 0,
		"timed_wins": 0,
		"total_win_time_seconds": 0,
		"best_time_seconds": 0,
		"by_difficulty": {},
		"special_wins": {},
		"best_time_by_difficulty": {},
	}


func _create_empty_diff_stats() -> Dictionary:
	return {
		"matches_played": 0,
		"wins": 0,
		"losses": 0,
		"draws": 0,
		"forfeits": 0,
		"timed_wins": 0,
		"total_win_time_seconds": 0,
		"best_time_seconds": 0,
	}


func _normalize_diff_stats(raw: Dictionary) -> Dictionary:
	var out: Dictionary = _create_empty_diff_stats()
	out["matches_played"] = maxi(0, int(raw.get("matches_played", 0)))
	out["wins"] = maxi(0, int(raw.get("wins", 0)))
	out["losses"] = maxi(0, int(raw.get("losses", 0)))
	out["draws"] = maxi(0, int(raw.get("draws", 0)))
	out["forfeits"] = maxi(0, int(raw.get("forfeits", 0)))
	out["timed_wins"] = maxi(0, int(raw.get("timed_wins", 0)))
	out["total_win_time_seconds"] = maxi(0, int(raw.get("total_win_time_seconds", 0)))
	out["best_time_seconds"] = maxi(0, int(raw.get("best_time_seconds", 0)))
	return out


func _ensure_game_entry(game_id: String) -> Dictionary:
	var games: Dictionary = _data.get("games", {}) as Dictionary
	if not games.has(game_id) or not games[game_id] is Dictionary:
		return {
			"stats": _create_empty_stats(),
			"custom_data": {},
		}
	var entry: Dictionary = games[game_id] as Dictionary
	var raw_stats: Variant = entry.get("stats", {})
	var stats: Dictionary = (
		_normalize_stats_dict(raw_stats as Dictionary)
		if raw_stats is Dictionary
		else _create_empty_stats()
	)
	var raw_custom: Variant = entry.get("custom_data", {})
	var custom_data: Dictionary = (
		(raw_custom as Dictionary).duplicate(true) if raw_custom is Dictionary else {}
	)
	return {
		"stats": stats,
		"custom_data": custom_data,
	}


func _normalize_loaded_data(raw: Dictionary) -> Dictionary:
	var normalized: Dictionary = _create_default_data()
	var raw_settings: Variant = raw.get("settings", {})
	if raw_settings is Dictionary:
		var merged_settings: Dictionary = normalized["settings"] as Dictionary
		var loaded_settings: Dictionary = raw_settings as Dictionary
		for key: Variant in loaded_settings.keys():
			merged_settings[key] = loaded_settings[key]
		normalized["settings"] = merged_settings

	var raw_games: Variant = raw.get("games", {})
	if raw_games is Dictionary:
		var loaded_games: Dictionary = raw_games as Dictionary
		var out_games: Dictionary = {}
		for game_key: Variant in loaded_games.keys():
			var game_id: String = str(game_key)
			var raw_entry: Variant = loaded_games[game_key]
			if raw_entry is Dictionary:
				var entry_dict: Dictionary = raw_entry as Dictionary
				var raw_stats: Variant = entry_dict.get("stats", {})
				var raw_custom: Variant = entry_dict.get("custom_data", {})
				out_games[game_id] = {
					"stats":
					(
						_normalize_stats_dict(raw_stats as Dictionary)
						if raw_stats is Dictionary
						else _create_empty_stats()
					),
					"custom_data":
					(raw_custom as Dictionary).duplicate(true) if raw_custom is Dictionary else {},
				}
		normalized["games"] = out_games

	return normalized


func _normalize_stats_dict(raw: Dictionary) -> Dictionary:
	var stats: Dictionary = _create_empty_stats()
	stats["matches_played"] = maxi(0, int(raw.get("matches_played", 0)))
	stats["wins"] = maxi(0, int(raw.get("wins", 0)))
	stats["losses"] = maxi(0, int(raw.get("losses", 0)))
	stats["draws"] = maxi(0, int(raw.get("draws", 0)))
	stats["forfeits"] = maxi(0, int(raw.get("forfeits", 0)))
	stats["current_streak"] = maxi(0, int(raw.get("current_streak", 0)))
	stats["best_streak"] = maxi(0, int(raw.get("best_streak", 0)))
	stats["timed_wins"] = maxi(0, int(raw.get("timed_wins", 0)))
	stats["total_win_time_seconds"] = maxi(0, int(raw.get("total_win_time_seconds", 0)))
	stats["best_time_seconds"] = maxi(0, int(raw.get("best_time_seconds", 0)))

	var best_times: Dictionary = {}
	var raw_best: Variant = raw.get("best_time_by_difficulty", {})
	if raw_best is Dictionary:
		for key: Variant in (raw_best as Dictionary).keys():
			var seconds: int = int((raw_best as Dictionary)[key])
			if seconds > 0:
				best_times[str(key)] = seconds

	var normalized_by_diff: Dictionary = {}
	var raw_by_diff: Variant = raw.get("by_difficulty", {})
	if raw_by_diff is Dictionary:
		var raw_diff_dict: Dictionary = raw_by_diff as Dictionary
		for key: Variant in raw_diff_dict.keys():
			var diff_key: String = str(key)
			if not raw_diff_dict[key] is Dictionary:
				continue
			var d_norm: Dictionary = _normalize_diff_stats(raw_diff_dict[key] as Dictionary)
			var map_best: int = int(best_times.get(diff_key, 0))
			var d_best: int = int(d_norm.get("best_time_seconds", 0))
			if d_best > 0 and (map_best <= 0 or d_best < map_best):
				best_times[diff_key] = d_best
				map_best = d_best
			elif map_best > 0:
				d_norm["best_time_seconds"] = map_best
			normalized_by_diff[diff_key] = d_norm
	stats["by_difficulty"] = normalized_by_diff
	stats["best_time_by_difficulty"] = best_times

	if int(stats["best_time_seconds"]) <= 0:
		stats["best_time_seconds"] = RankingFormatter.get_overall_best_time(stats)

	var raw_special: Variant = raw.get("special_wins", {})
	if raw_special is Dictionary:
		stats["special_wins"] = (raw_special as Dictionary).duplicate(true)

	return stats


## Retorna o melhor tempo (segundos) registrado para a dificuldade, ou 0 se não houver.
func get_best_time(game_id: String, difficulty: CoreTypes.Difficulty) -> int:
	var stats: Dictionary = get_game_stats(game_id)
	var best_times: Dictionary = stats.get("best_time_by_difficulty", {}) as Dictionary
	return int(best_times.get(CoreTypes.difficulty_to_key(difficulty), 0))


## Retorna o tempo médio (segundos) das vitórias cronometradas na dificuldade, ou 0.
func get_average_time(game_id: String, difficulty: CoreTypes.Difficulty) -> int:
	var stats: Dictionary = get_game_stats(game_id)
	var by_diff: Dictionary = stats.get("by_difficulty", {}) as Dictionary
	var key: String = CoreTypes.difficulty_to_key(difficulty)
	if not by_diff.has(key) or not by_diff[key] is Dictionary:
		return 0
	var d_stats: Dictionary = by_diff[key] as Dictionary
	return (
		RankingFormatter
		. compute_average_time(
			int(d_stats.get("total_win_time_seconds", 0)),
			int(d_stats.get("timed_wins", 0)),
		)
	)


## Retorna o tempo médio (segundos) geral das vitórias cronometradas do jogo, ou 0.
func get_overall_average_time(game_id: String) -> int:
	var stats: Dictionary = get_game_stats(game_id)
	return (
		RankingFormatter
		. compute_average_time(
			int(stats.get("total_win_time_seconds", 0)),
			int(stats.get("timed_wins", 0)),
		)
	)


func _apply_outcome_to_stats(stats: Dictionary, outcome: CoreTypes.MatchOutcome) -> void:
	stats["matches_played"] = int(stats.get("matches_played", 0)) + 1
	match outcome:
		CoreTypes.MatchOutcome.WIN:
			stats["wins"] = int(stats.get("wins", 0)) + 1
			var next_streak: int = int(stats.get("current_streak", 0)) + 1
			stats["current_streak"] = next_streak
			stats["best_streak"] = maxi(int(stats.get("best_streak", 0)), next_streak)
		CoreTypes.MatchOutcome.LOSS:
			stats["losses"] = int(stats.get("losses", 0)) + 1
			stats["current_streak"] = 0
		CoreTypes.MatchOutcome.DRAW:
			stats["draws"] = int(stats.get("draws", 0)) + 1
			stats["current_streak"] = 0
		CoreTypes.MatchOutcome.FORFEIT:
			stats["forfeits"] = int(stats.get("forfeits", 0)) + 1
			stats["current_streak"] = 0

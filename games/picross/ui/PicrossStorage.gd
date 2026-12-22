extends RefCounted
## Helper de persistência isolada do Picross via SaveManagerService (pack-ready, sem class_name).

const Types = preload("res://games/picross/logic/PicrossTypes.gd")
const SessionScript = preload("res://games/picross/logic/PicrossSession.gd")

const GAME_ID: String = Types.GAME_ID


static func save_active_match(manager: SaveManagerService, session: SessionScript) -> void:
	if manager == null or session == null or session.is_game_over() or not session.has_progress():
		return
	var data: Dictionary = manager.get_game_custom_data(GAME_ID)
	var matches: Dictionary = data.get("active_matches", {}) as Dictionary
	var payload: Dictionary = session.to_dict()
	payload["mode"] = CoreTypes.game_mode_to_key(CoreTypes.GameMode.SOLO)
	payload["saved_at"] = int(Time.get_unix_time_from_system())
	payload["hub_summary"] = "Progresso: %d%%" % int(round(session.get_progress_ratio() * 100.0))
	matches[CoreTypes.difficulty_to_key(session.difficulty)] = payload
	data["active_matches"] = matches
	var err: Error = manager.set_game_custom_data(GAME_ID, data)
	if err != OK:
		push_warning("PicrossStorage: falha ao salvar partida (%d)." % err)


static func load_saved_match(
	manager: SaveManagerService,
	difficulty: CoreTypes.Difficulty,
) -> SessionScript:
	if manager == null:
		return null
	var data: Dictionary = manager.get_game_custom_data(GAME_ID)
	var matches: Variant = data.get("active_matches", {})
	if not matches is Dictionary:
		return null
	var raw: Variant = (matches as Dictionary).get(CoreTypes.difficulty_to_key(difficulty), {})
	if not raw is Dictionary or (raw as Dictionary).is_empty():
		return null
	var loaded: SessionScript = SessionScript.from_dict(raw as Dictionary)
	if loaded == null or loaded.is_game_over() or not loaded.has_progress():
		clear_saved_match(manager, difficulty)
		return null
	return loaded


static func clear_saved_match(
	manager: SaveManagerService,
	difficulty: CoreTypes.Difficulty,
) -> void:
	if manager == null:
		return
	var data: Dictionary = manager.get_game_custom_data(GAME_ID)
	var matches: Variant = data.get("active_matches", {})
	if not matches is Dictionary:
		return
	var dict: Dictionary = matches as Dictionary
	if dict.erase(CoreTypes.difficulty_to_key(difficulty)):
		data["active_matches"] = dict
		var err: Error = manager.set_game_custom_data(GAME_ID, data)
		if err != OK:
			push_warning("PicrossStorage: falha ao limpar save (%d)." % err)


static func load_completed_levels(manager: SaveManagerService) -> Dictionary:
	if manager == null:
		return {}
	var data: Dictionary = manager.get_game_custom_data(GAME_ID)
	var completed: Variant = data.get("completed_levels", {})
	return (completed as Dictionary).duplicate(true) if completed is Dictionary else {}


static func record_completed_level(
	manager: SaveManagerService,
	level_id: String,
	elapsed: int,
	mistakes: int,
) -> void:
	if manager == null:
		return
	var data: Dictionary = manager.get_game_custom_data(GAME_ID)
	var completed: Dictionary = load_completed_levels(manager)
	var prev: Dictionary = completed.get(level_id, {}) as Dictionary
	var prev_best: int = int(prev.get("best_time", 0))
	var new_best: int = elapsed if prev_best <= 0 else mini(prev_best, maxi(1, elapsed))
	completed[level_id] = {
		"best_time": maxi(1, new_best),
		"best_mistakes":
		mistakes if prev.is_empty() else mini(int(prev.get("best_mistakes", mistakes)), mistakes),
	}
	data["completed_levels"] = completed
	var err: Error = manager.set_game_custom_data(GAME_ID, data)
	if err != OK:
		push_warning("PicrossStorage: falha ao registrar fase concluída (%d)." % err)


static func load_preferences(manager: SaveManagerService) -> Dictionary:
	var defaults: Dictionary = {"free_mode": false, "auto_cross": true}
	if manager == null:
		return defaults
	var data: Dictionary = manager.get_game_custom_data(GAME_ID)
	var prefs: Variant = data.get("preferences", {})
	if prefs is Dictionary:
		var dict: Dictionary = prefs as Dictionary
		return {
			"free_mode": bool(dict.get("free_mode", false)),
			"auto_cross": bool(dict.get("auto_cross", true)),
		}
	return defaults


static func save_preferences(
	manager: SaveManagerService,
	free_mode: bool,
	auto_cross: bool,
) -> void:
	if manager == null:
		return
	var data: Dictionary = manager.get_game_custom_data(GAME_ID)
	data["preferences"] = {
		"free_mode": free_mode,
		"auto_cross": auto_cross,
	}
	var err: Error = manager.set_game_custom_data(GAME_ID, data)
	if err != OK:
		push_warning("PicrossStorage: falha ao salvar preferências (%d)." % err)


static func load_drawn_levels(
	manager: SaveManagerService,
	difficulty: CoreTypes.Difficulty,
) -> Dictionary:
	var out: Dictionary = {}
	if manager == null:
		return out
	var data: Dictionary = manager.get_game_custom_data(GAME_ID)
	var drawn: Variant = data.get("drawn_levels", {})
	if not drawn is Dictionary:
		return out
	var diff_key: String = CoreTypes.difficulty_to_key(difficulty)
	var list_raw: Variant = (drawn as Dictionary).get(diff_key, [])
	if list_raw is Array:
		for item: Variant in list_raw as Array:
			var id_str: String = str(item).strip_edges()
			if not id_str.is_empty():
				out[id_str] = true
	return out


static func load_last_drawn_level(
	manager: SaveManagerService,
	difficulty: CoreTypes.Difficulty,
	fallback_id: String = "",
) -> String:
	var clean_fallback: String = fallback_id.strip_edges()
	if not clean_fallback.is_empty():
		return clean_fallback
	if manager == null:
		return ""
	var data: Dictionary = manager.get_game_custom_data(GAME_ID)
	var drawn: Variant = data.get("drawn_levels", {})
	if not drawn is Dictionary:
		return ""
	var list_raw: Variant = (drawn as Dictionary).get(CoreTypes.difficulty_to_key(difficulty), [])
	if list_raw is Array:
		var arr: Array = list_raw as Array
		for i: int in range(arr.size() - 1, -1, -1):
			var id_str: String = str(arr[i]).strip_edges()
			if not id_str.is_empty():
				return id_str
	return ""


static func record_drawn_level(
	manager: SaveManagerService,
	difficulty: CoreTypes.Difficulty,
	level_id: String,
	reset_first: bool = false,
) -> void:
	var clean_id: String = level_id.strip_edges()
	if manager == null or clean_id.is_empty():
		return
	var data: Dictionary = manager.get_game_custom_data(GAME_ID)
	var raw_drawn: Variant = data.get("drawn_levels", {})
	var drawn: Dictionary = (
		(raw_drawn as Dictionary).duplicate(true) if raw_drawn is Dictionary else {}
	)
	var diff_key: String = CoreTypes.difficulty_to_key(difficulty)
	var list: Array = []
	if not reset_first:
		var prev_raw: Variant = drawn.get(diff_key, [])
		if prev_raw is Array:
			list = (prev_raw as Array).duplicate()
	list.erase(clean_id)
	list.append(clean_id)
	drawn[diff_key] = list
	data["drawn_levels"] = drawn
	var err: Error = manager.set_game_custom_data(GAME_ID, data)
	if err != OK:
		push_warning("PicrossStorage: falha ao registrar fase sorteada (%d)." % err)

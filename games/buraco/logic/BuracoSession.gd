extends RefCounted
## Fachada de sessão da partida de Buraco com undo do turno, dicas e serialização (pack-ready).

const Types = preload("res://games/buraco/logic/BuracoTypes.gd")
const MeldScript = preload("res://games/buraco/logic/BuracoMeld.gd")
const StateScript = preload("res://games/buraco/logic/BuracoState.gd")
const Rules = preload("res://games/buraco/logic/BuracoRules.gd")
const AI = preload("res://games/buraco/logic/BuracoAI.gd")

var state: StateScript
var difficulty: CoreTypes.Difficulty = CoreTypes.Difficulty.MEDIUM
var sort_mode: Types.SortMode = Types.SortMode.BY_SUIT
var rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _turn_undo_stack: Array[StateScript] = []


static func create(
	p_difficulty: CoreTypes.Difficulty = CoreTypes.Difficulty.MEDIUM,
	p_variant: Types.Variant = Types.Variant.OPEN,
	p_seed: int = 0,
	p_target_score: int = 0,
) -> RefCounted:
	var session: RefCounted = _new_instance()
	session.set("difficulty", p_difficulty)
	var gen: RandomNumberGenerator = RandomNumberGenerator.new()
	gen.seed = p_seed
	session.set("rng", gen)
	var initial_state: StateScript = StateScript.create_initial(
		p_variant, p_seed, Types.Seat.PLAYER, p_target_score
	)
	session.set("state", initial_state)
	return session


func is_game_over() -> bool:
	return state != null and state.phase == Types.Phase.GAME_OVER


func is_player_turn() -> bool:
	return state != null and not is_game_over() and state.current_turn == Types.Seat.PLAYER


func has_progress() -> bool:
	if state == null:
		return false
	return (
		state.turn_number > 1
		or state.phase != Types.Phase.DRAW
		or not state.melds.is_empty()
		or state.took_morto[0]
		or state.took_morto[1]
	)


func can_undo() -> bool:
	return is_player_turn() and not _turn_undo_stack.is_empty()


func toggle_sort_mode() -> Types.SortMode:
	sort_mode = (
		Types.SortMode.BY_RANK if sort_mode == Types.SortMode.BY_SUIT else Types.SortMode.BY_SUIT
	)
	if state != null:
		var sorted: PackedInt32Array = Types.sort_hand(state.get_hand(Types.Seat.PLAYER), sort_mode)
		state.set_hand(Types.Seat.PLAYER, sorted)
	return sort_mode


func sort_player_hand() -> void:
	if state == null:
		return
	state.set_hand(Types.Seat.PLAYER, Types.sort_hand(state.get_hand(Types.Seat.PLAYER), sort_mode))


func draw_from_stock() -> int:
	if not is_player_turn() or not Rules.can_draw_stock(state):
		return -1
	_turn_undo_stack.clear()
	var card: int = Rules.apply_draw_stock(state)
	sort_player_hand()
	return card


func draw_from_discard() -> PackedInt32Array:
	if not is_player_turn() or not Rules.can_draw_discard(state):
		return PackedInt32Array()
	_turn_undo_stack.clear()
	var taken: PackedInt32Array = Rules.apply_draw_discard(state)
	sort_player_hand()
	return taken


func create_meld(selected_cards: PackedInt32Array) -> bool:
	if not is_player_turn() or not Rules.can_create_meld(state, Types.Seat.PLAYER, selected_cards):
		return false
	_push_undo()
	var ok: bool = Rules.apply_create_meld(state, Types.Seat.PLAYER, selected_cards)
	if not ok:
		_turn_undo_stack.pop_back()
		return false
	sort_player_hand()
	return true


func extend_meld(meld_index: int, selected_cards: PackedInt32Array) -> bool:
	if (
		not is_player_turn()
		or not Rules.can_extend_meld(state, Types.Seat.PLAYER, meld_index, selected_cards)
	):
		return false
	_push_undo()
	var ok: bool = Rules.apply_extend_meld(state, Types.Seat.PLAYER, meld_index, selected_cards)
	if not ok:
		_turn_undo_stack.pop_back()
		return false
	sort_player_hand()
	return true


func discard_card(card_instance: int) -> bool:
	if not is_player_turn() or not Rules.can_discard(state, Types.Seat.PLAYER, card_instance):
		return false
	var ok: bool = Rules.apply_discard(state, Types.Seat.PLAYER, card_instance)
	if ok:
		_turn_undo_stack.clear()
		sort_player_hand()
	return ok


func undo() -> bool:
	if not can_undo():
		return false
	var previous: StateScript = _turn_undo_stack.pop_back()
	if previous == null:
		return false
	var keep_seconds: int = state.elapsed_seconds
	state = previous
	state.elapsed_seconds = keep_seconds
	sort_player_hand()
	return true


func step_ai_action() -> Dictionary:
	var result: Dictionary = {"type": AI.ACTION_NONE}
	if state == null or is_game_over() or state.current_turn != Types.Seat.AI:
		return result
	if state.phase == Types.Phase.DRAW:
		var draw_choice: String = AI.choose_draw_action(state, Types.Seat.AI, difficulty, rng)
		if draw_choice == AI.ACTION_DRAW_DISCARD:
			var taken: PackedInt32Array = Rules.apply_draw_discard(state)
			result = {"type": AI.ACTION_DRAW_DISCARD, "count": taken.size()}
		elif draw_choice == AI.ACTION_DRAW_STOCK:
			var card: int = Rules.apply_draw_stock(state)
			result = {"type": AI.ACTION_DRAW_STOCK, "card": card}
		return result

	var action: Dictionary = AI.choose_play_action(state, Types.Seat.AI, difficulty, rng)
	var act_type: String = str(action.get("type", AI.ACTION_NONE))
	var applied: bool = false
	if act_type == AI.ACTION_CREATE_MELD:
		applied = Rules.apply_create_meld(state, Types.Seat.AI, action["cards"] as PackedInt32Array)
	elif act_type == AI.ACTION_EXTEND_MELD:
		applied = (
			Rules
			. apply_extend_meld(
				state,
				Types.Seat.AI,
				int(action["meld_index"]),
				action["cards"] as PackedInt32Array,
			)
		)
	elif act_type == AI.ACTION_DISCARD:
		applied = Rules.apply_discard(state, Types.Seat.AI, int(action["card"]))

	if applied:
		result = action
	else:
		# Fallback seguro para nunca travar turno da IA
		var fallback: int = AI.choose_discard_card(state, Types.Seat.AI, difficulty, rng)
		if fallback >= 0 and Rules.apply_discard(state, Types.Seat.AI, fallback):
			result = {"type": AI.ACTION_DISCARD, "card": fallback}
	return result


func get_hint() -> Dictionary:
	var hint: Dictionary = {"message": "Nenhuma dica disponível no momento."}
	if not is_player_turn():
		return {"message": "Aguarde a vez da IA."}
	if state.phase == Types.Phase.DRAW:
		var draw_choice: String = AI.choose_draw_action(
			state, Types.Seat.PLAYER, CoreTypes.Difficulty.HARD, rng
		)
		if draw_choice == AI.ACTION_DRAW_DISCARD:
			hint = {
				"type": AI.ACTION_DRAW_DISCARD,
				"message":
				"Boa hora para comprar o lixo (%d carta(s))." % state.discard_pile.size(),
			}
		else:
			hint = {
				"type": AI.ACTION_DRAW_STOCK,
				"message": "Compre do monte para buscar cartas melhores.",
			}
		return hint

	var action: Dictionary = AI.choose_play_action(
		state, Types.Seat.PLAYER, CoreTypes.Difficulty.HARD, rng
	)
	var act_type: String = str(action.get("type", AI.ACTION_NONE))
	if act_type == AI.ACTION_CREATE_MELD:
		var cards: PackedInt32Array = action["cards"] as PackedInt32Array
		hint = {
			"type": act_type,
			"cards": cards,
			"message": "Dica: baixe o jogo %s." % _format_cards(cards),
		}
	elif act_type == AI.ACTION_EXTEND_MELD:
		var ext: PackedInt32Array = action["cards"] as PackedInt32Array
		hint = {
			"type": act_type,
			"meld_index": int(action["meld_index"]),
			"cards": ext,
			"message": "Dica: encaixe %s em um jogo seu." % _format_cards(ext),
		}
	elif act_type == AI.ACTION_DISCARD:
		var c: int = int(action["card"])
		hint = {
			"type": act_type,
			"cards": PackedInt32Array([c]),
			"message": "Dica: descarte %s." % Types.card_label(c),
		}
	return hint


func get_score_breakdown(seat: Types.Seat) -> Dictionary:
	return Rules.compute_seat_score(state, seat)


func start_next_hand(new_seed: int) -> void:
	var prev_scores: Array[int] = state.match_scores.duplicate()
	var prev_variant: Types.Variant = state.variant
	var prev_target: int = state.target_score
	var starter: Types.Seat = (
		Types.Seat.AI if state.batida_seat == int(Types.Seat.PLAYER) else Types.Seat.PLAYER
	)
	state = StateScript.create_initial(prev_variant, new_seed, starter, prev_target)
	state.match_scores = prev_scores
	_turn_undo_stack.clear()


func build_hub_summary() -> String:
	var p_pts: int = int(get_score_breakdown(Types.Seat.PLAYER)["total"])
	var ai_pts: int = int(get_score_breakdown(Types.Seat.AI)["total"])
	return "%s · Você %d × %d IA" % [Types.variant_label(state.variant), p_pts, ai_pts]


func to_dict() -> Dictionary:
	return {
		"difficulty": CoreTypes.difficulty_to_key(difficulty),
		"sort_mode": int(sort_mode),
		"state": state.to_dict() if state != null else {},
		"elapsed_seconds": state.elapsed_seconds if state != null else 0,
		"hub_summary": build_hub_summary() if state != null else "",
	}


static func from_dict(data: Dictionary) -> RefCounted:
	if data.is_empty():
		return null
	var raw_state: Variant = data.get("state", {})
	if not raw_state is Dictionary:
		return null
	var loaded_state: StateScript = StateScript.from_dict(raw_state as Dictionary)
	if loaded_state == null:
		return null
	var session: RefCounted = _new_instance()
	session.set("difficulty", CoreTypes.difficulty_from_key(str(data.get("difficulty", "medium"))))
	session.set("sort_mode", int(data.get("sort_mode", 0)) as Types.SortMode)
	session.set("state", loaded_state)
	var gen: RandomNumberGenerator = RandomNumberGenerator.new()
	gen.seed = loaded_state.seed_value + loaded_state.turn_number * 31
	session.set("rng", gen)
	return session


static func _new_instance() -> RefCounted:
	return (load("res://games/buraco/logic/BuracoSession.gd") as GDScript).new()


func _push_undo() -> void:
	_turn_undo_stack.append(state.clone())
	if _turn_undo_stack.size() > 16:
		_turn_undo_stack.remove_at(0)


static func _format_cards(cards: PackedInt32Array) -> String:
	var parts: PackedStringArray = PackedStringArray()
	for c in cards:
		parts.append(Types.card_label(c))
	return " ".join(parts)

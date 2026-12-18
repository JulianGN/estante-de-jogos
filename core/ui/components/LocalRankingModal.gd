class_name LocalRankingModal
extends ColorRect

signal closed
signal stats_changed

var _catalog: Array[GameMetadata] = []
var _save_manager: SaveManagerService
var _pending_reset_id: String = ""
var _pending_reset_all: bool = false

@onready var _close_button: Button = %CloseRankingButton
@onready var _overall_summary_label: Label = %OverallSummaryLabel
@onready var _entries_list: VBoxContainer = %RankingEntriesList
@onready var _confirm_reset_bar: PanelContainer = %ConfirmResetBar
@onready var _confirm_reset_label: Label = %ConfirmResetLabel
@onready var _cancel_reset_button: Button = %CancelResetButton
@onready var _apply_reset_button: Button = %ApplyResetButton
@onready var _reset_all_button: Button = %ResetAllButton


func _ready() -> void:
	var e1: Error = _close_button.pressed.connect(close_ranking)
	var e2: Error = _cancel_reset_button.pressed.connect(_cancel_pending_reset)
	var e3: Error = _apply_reset_button.pressed.connect(_apply_pending_reset)
	var e4: Error = _reset_all_button.pressed.connect(request_reset_all)
	if e1 != OK or e2 != OK or e3 != OK or e4 != OK:
		push_warning("LocalRankingModal: falha ao conectar botões.")

	visible = false
	_confirm_reset_bar.visible = false


func open_ranking(
	catalog: Array[GameMetadata],
	save_manager: SaveManagerService,
) -> void:
	_catalog = catalog.duplicate()
	_save_manager = save_manager
	_pending_reset_id = ""
	_pending_reset_all = false
	visible = true
	if is_node_ready():
		_confirm_reset_bar.visible = false
		_rebuild_entries()


func close_ranking() -> void:
	_pending_reset_id = ""
	_pending_reset_all = false
	visible = false
	if is_node_ready():
		_confirm_reset_bar.visible = false
	closed.emit()


func is_open() -> bool:
	return visible


func get_summary_text() -> String:
	if _overall_summary_label == null:
		return ""
	return _overall_summary_label.text


func request_reset_game(game_id: String) -> void:
	_pending_reset_id = game_id
	_pending_reset_all = false
	if is_node_ready():
		_confirm_reset_label.text = "Zerar placar deste jogo?"
		_confirm_reset_bar.visible = true


func request_reset_all() -> void:
	_pending_reset_id = ""
	_pending_reset_all = true
	if is_node_ready():
		_confirm_reset_label.text = "Zerar o placar de todos os jogos?"
		_confirm_reset_bar.visible = true


func confirm_reset_game(game_id: String) -> void:
	if _save_manager != null:
		_save_manager.reset_game_stats(game_id)
	_pending_reset_id = ""
	_pending_reset_all = false
	if is_node_ready():
		_confirm_reset_bar.visible = false
		_rebuild_entries()
	stats_changed.emit()


func confirm_reset_all() -> void:
	if _save_manager != null:
		_save_manager.reset_all_stats()
	_pending_reset_id = ""
	_pending_reset_all = false
	if is_node_ready():
		_confirm_reset_bar.visible = false
		_rebuild_entries()
	stats_changed.emit()


func handle_back_request() -> bool:
	if not visible:
		return false
	if _confirm_reset_bar != null and _confirm_reset_bar.visible:
		_cancel_pending_reset()
		return true
	close_ranking()
	return true


func _cancel_pending_reset() -> void:
	_pending_reset_id = ""
	_pending_reset_all = false
	if is_node_ready():
		_confirm_reset_bar.visible = false


func _apply_pending_reset() -> void:
	if _pending_reset_all:
		confirm_reset_all()
		return
	if not _pending_reset_id.is_empty():
		confirm_reset_game(_pending_reset_id)


func _rebuild_entries() -> void:
	_clear_children(_entries_list)

	var total_played: int = 0
	var total_wins: int = 0
	var total_draws: int = 0
	var total_losses: int = 0

	for metadata in _catalog:
		var stats: Dictionary = (
			_save_manager.get_game_stats(metadata.id) if _save_manager != null else {}
		)
		total_played += int(stats.get("matches_played", 0))
		total_wins += int(stats.get("wins", 0))
		total_draws += int(stats.get("draws", 0))
		total_losses += int(stats.get("losses", 0))
		_entries_list.add_child(_build_entry_card(metadata, stats))

	var overall_rate: int = (
		int(round(float(total_wins) * 100.0 / float(total_played))) if total_played > 0 else 0
	)
	_overall_summary_label.text = (
		"%d partidas (%d jogos)\n%d Vitórias • %d Empates • %d Derrotas (%d%%)"
		% [total_played, _catalog.size(), total_wins, total_draws, total_losses, overall_rate]
	)
	_reset_all_button.disabled = (total_played == 0)


func _build_entry_card(metadata: GameMetadata, stats: Dictionary) -> PanelContainer:
	var card: PanelContainer = PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.mouse_filter = Control.MOUSE_FILTER_PASS

	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	card.add_child(row)

	var stripe: ColorRect = ColorRect.new()
	stripe.custom_minimum_size = Vector2(10, 0)
	stripe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stripe.color = metadata.accent_color
	row.add_child(stripe)

	var col: VBoxContainer = VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 8)
	row.add_child(col)

	var top_row: HBoxContainer = HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 12)
	col.add_child(top_row)

	var title_lbl: Label = Label.new()
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_lbl.text = metadata.title
	title_lbl.add_theme_font_size_override("font_size", 38)
	title_lbl.add_theme_color_override("font_color", Color(0.14, 0.08, 0.04, 1.0))
	top_row.add_child(title_lbl)

	var played: int = int(stats.get("matches_played", 0))
	var wins: int = int(stats.get("wins", 0))
	var draws: int = int(stats.get("draws", 0))
	var losses: int = int(stats.get("losses", 0))
	var best_streak: int = int(stats.get("best_streak", 0))
	var win_rate: int = SaveManagerService.compute_win_rate(stats)

	var reset_btn: Button = Button.new()
	reset_btn.text = "Zerar"
	reset_btn.custom_minimum_size = Vector2(148, 80)
	reset_btn.mouse_filter = Control.MOUSE_FILTER_PASS
	reset_btn.disabled = (played == 0)
	var conn_err: Error = reset_btn.pressed.connect(request_reset_game.bind(metadata.id))
	if conn_err != OK:
		push_warning("LocalRankingModal: falha ao conectar botão Zerar (%d)." % conn_err)
	top_row.add_child(reset_btn)

	var score_lbl: Label = Label.new()
	score_lbl.text = "%dV • %dE • %dD" % [wins, draws, losses]
	score_lbl.add_theme_font_size_override("font_size", 32)
	score_lbl.add_theme_color_override("font_color", Color(0.14, 0.36, 0.20, 1.0))
	score_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(score_lbl)

	var meta_lbl: Label = Label.new()
	meta_lbl.text = ("%d jogos • %d%% • Seq: %d" % [played, win_rate, best_streak])
	meta_lbl.add_theme_font_size_override("font_size", 30)
	meta_lbl.add_theme_color_override("font_color", Color(0.35, 0.23, 0.13, 1.0))
	meta_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(meta_lbl)

	var details_text: String = _format_extra_stats(stats)
	if not details_text.is_empty():
		var extra_lbl: Label = Label.new()
		extra_lbl.text = details_text
		extra_lbl.add_theme_font_size_override("font_size", 28)
		extra_lbl.add_theme_color_override("font_color", Color(0.72, 0.31, 0.05, 1.0))
		extra_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		col.add_child(extra_lbl)

	return card


func _format_extra_stats(stats: Dictionary) -> String:
	var lines: PackedStringArray = PackedStringArray()

	var by_diff: Variant = stats.get("by_difficulty", {})
	if by_diff is Dictionary and not (by_diff as Dictionary).is_empty():
		var diff_parts: PackedStringArray = PackedStringArray()
		var diff_dict: Dictionary = by_diff as Dictionary
		var diffs: Array[CoreTypes.Difficulty] = CoreTypes.all_difficulties()
		for diff in diffs:
			var key: String = CoreTypes.difficulty_to_key(diff)
			if diff_dict.has(key) and diff_dict[key] is Dictionary:
				var d_stats: Dictionary = diff_dict[key] as Dictionary
				(
					diff_parts
					. append(
						(
							"%s: %dV/%dE/%dD"
							% [
								CoreTypes.difficulty_label(diff),
								int(d_stats.get("wins", 0)),
								int(d_stats.get("draws", 0)),
								int(d_stats.get("losses", 0)),
							]
						)
					)
				)
		if not diff_parts.is_empty():
			lines.append("Por dificuldade: %s" % " • ".join(diff_parts))

	var best: Variant = stats.get("best_time_by_difficulty", {})
	if best is Dictionary and not (best as Dictionary).is_empty():
		var best_dict: Dictionary = best as Dictionary
		var best_parts: PackedStringArray = PackedStringArray()
		for diff in CoreTypes.all_difficulties():
			var key: String = CoreTypes.difficulty_to_key(diff)
			if int(best_dict.get(key, 0)) > 0:
				(
					best_parts
					. append(
						(
							"%s %s"
							% [
								CoreTypes.difficulty_label(diff),
								CoreTypes.format_duration(int(best_dict[key])),
							]
						)
					)
				)
		if not best_parts.is_empty():
			lines.append("Melhor tempo: %s" % " • ".join(best_parts))

	var special: Variant = stats.get("special_wins", {})
	if special is Dictionary and not (special as Dictionary).is_empty():
		var sp_dict: Dictionary = special as Dictionary
		var sp_parts: PackedStringArray = PackedStringArray()
		for sp_key: Variant in sp_dict.keys():
			sp_parts.append("%s: %d" % [str(sp_key), int(sp_dict[sp_key])])
		if not sp_parts.is_empty():
			lines.append("Vitórias especiais: %s" % " • ".join(sp_parts))

	return "\n".join(lines)


func _clear_children(container: Node) -> void:
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()

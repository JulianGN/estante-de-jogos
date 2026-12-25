class_name RankingFormatter
extends RefCounted
## Formata estatísticas de ranking, tempo e recordes de acordo com o perfil do jogo.


static func compute_average_time(total_seconds: int, timed_wins: int) -> int:
	if timed_wins <= 0 or total_seconds <= 0:
		return 0
	return int(round(float(total_seconds) / float(timed_wins)))


static func get_overall_best_time(stats: Dictionary) -> int:
	var direct_best: int = int(stats.get("best_time_seconds", 0))
	if direct_best > 0:
		return direct_best
	var best_map: Variant = stats.get("best_time_by_difficulty", {})
	if not best_map is Dictionary:
		return 0
	var lowest: int = 0
	for key: Variant in (best_map as Dictionary).keys():
		var val: int = int((best_map as Dictionary)[key])
		if val > 0 and (lowest <= 0 or val < lowest):
			lowest = val
	return lowest


static func compute_win_rate(stats: Dictionary) -> int:
	var played: int = int(stats.get("matches_played", 0))
	if played <= 0:
		return 0
	var wins: int = int(stats.get("wins", 0))
	return int(round(float(wins) * 100.0 / float(played)))


static func format_card_stats(metadata: GameMetadata, stats: Dictionary) -> String:
	var played: int = int(stats.get("matches_played", 0))
	var wins: int = int(stats.get("wins", 0))
	var draws: int = int(stats.get("draws", 0))
	var losses: int = int(stats.get("losses", 0))
	var forfeits: int = int(stats.get("forfeits", 0))
	var rate: int = compute_win_rate(stats)
	var best_time: int = get_overall_best_time(stats)
	var profile: CoreTypes.RankingProfile = (
		metadata.ranking_profile if metadata != null else CoreTypes.RankingProfile.COMPETITIVE
	)
	var with_draws: bool = metadata != null and metadata.supports_draws
	var text: String = ""

	match profile:
		CoreTypes.RankingProfile.COMPETITIVE:
			text = _format_competitive_card(played, wins, draws, losses, rate, with_draws)
		CoreTypes.RankingProfile.TIMED_CHALLENGE:
			text = (
				"Placar: 0V • 0D"
				if played <= 0
				else "Placar: %dV • %dD (%d%%)" % [wins, losses, rate]
			)
		CoreTypes.RankingProfile.TIMED_SOLITAIRE:
			text = _format_solitaire_card(played, wins, forfeits, rate)
		CoreTypes.RankingProfile.STAGE_PUZZLE:
			text = _format_stage_label(wins, true)

	if profile != CoreTypes.RankingProfile.COMPETITIVE and best_time > 0:
		text = "%s • Melhor: %s" % [text, CoreTypes.format_duration(best_time)]
	return text


static func format_ranking_primary(metadata: GameMetadata, stats: Dictionary) -> String:
	var wins: int = int(stats.get("wins", 0))
	var draws: int = int(stats.get("draws", 0))
	var losses: int = int(stats.get("losses", 0))
	var forfeits: int = int(stats.get("forfeits", 0))
	var profile: CoreTypes.RankingProfile = (
		metadata.ranking_profile if metadata != null else CoreTypes.RankingProfile.COMPETITIVE
	)
	match profile:
		CoreTypes.RankingProfile.COMPETITIVE:
			if metadata != null and metadata.supports_draws:
				return "%dV • %dE • %dD" % [wins, draws, losses]
			return "%dV • %dD" % [wins, losses]
		CoreTypes.RankingProfile.TIMED_CHALLENGE:
			return "%dV • %dD" % [wins, losses]
		CoreTypes.RankingProfile.TIMED_SOLITAIRE:
			return "%d Concluídas • %d Desistências" % [wins, forfeits]
		CoreTypes.RankingProfile.STAGE_PUZZLE:
			return _format_stage_label(wins, false)
	return "%dV • %dE • %dD" % [wins, draws, losses]


static func format_ranking_meta(metadata: GameMetadata, stats: Dictionary) -> String:
	var played: int = int(stats.get("matches_played", 0))
	var wins: int = int(stats.get("wins", 0))
	var best_streak: int = int(stats.get("best_streak", 0))
	var rate: int = compute_win_rate(stats)
	var profile: CoreTypes.RankingProfile = (
		metadata.ranking_profile if metadata != null else CoreTypes.RankingProfile.COMPETITIVE
	)
	if profile == CoreTypes.RankingProfile.STAGE_PUZZLE:
		return "Nenhuma fase concluída ainda" if wins <= 0 else ""
	if profile == CoreTypes.RankingProfile.TIMED_SOLITAIRE:
		return "%d partidas • %d%% conclusão • Seq: %d" % [played, rate, best_streak]
	return "%d partidas • %d%% • Seq: %d" % [played, rate, best_streak]


static func format_time_block(metadata: GameMetadata, stats: Dictionary) -> String:
	if metadata == null or not metadata.uses_time_ranking():
		return ""
	if metadata.uses_multi_difficulty_ranking():
		return _format_time_by_difficulty(metadata, stats)
	var best: int = get_overall_best_time(stats)
	if best <= 0:
		return ""
	var avg: int = compute_average_time(
		int(stats.get("total_win_time_seconds", 0)),
		int(stats.get("timed_wins", 0)),
	)
	if avg > 0:
		return (
			"Melhor tempo: %s • Média: %s"
			% [CoreTypes.format_duration(best), CoreTypes.format_duration(avg)]
		)
	return "Melhor tempo: %s" % CoreTypes.format_duration(best)


static func format_extra_details(metadata: GameMetadata, stats: Dictionary) -> String:
	var lines: PackedStringArray = PackedStringArray()
	var diff_line: String = _format_difficulty_breakdown(metadata, stats)
	if not diff_line.is_empty():
		lines.append(diff_line)

	var special: Variant = stats.get("special_wins", {})
	if special is Dictionary and not (special as Dictionary).is_empty():
		var sp_dict: Dictionary = special as Dictionary
		var sp_parts: PackedStringArray = PackedStringArray()
		for sp_key: Variant in sp_dict.keys():
			sp_parts.append("%s: %d" % [str(sp_key), int(sp_dict[sp_key])])
		if not sp_parts.is_empty():
			lines.append("Vitórias especiais: %s" % " • ".join(sp_parts))
	return "\n".join(lines)


static func format_new_record_line(result: GameResult) -> String:
	if result == null or not result.is_new_best_time:
		return ""
	if result.previous_best_time_seconds > 0:
		return (
			"Novo recorde de tempo! (anterior: %s)"
			% CoreTypes.format_duration(result.previous_best_time_seconds)
		)
	return "Novo recorde de tempo!"


static func _format_competitive_card(
	played: int,
	wins: int,
	draws: int,
	losses: int,
	rate: int,
	with_draws: bool,
) -> String:
	if with_draws:
		if played <= 0:
			return "Placar: 0V • 0E • 0D"
		return "Placar: %dV • %dE • %dD (%d%%)" % [wins, draws, losses, rate]
	if played <= 0:
		return "Placar: 0V • 0D"
	return "Placar: %dV • %dD (%d%%)" % [wins, losses, rate]


static func _format_solitaire_card(played: int, wins: int, forfeits: int, rate: int) -> String:
	if played <= 0:
		return "0 concluídas"
	if forfeits > 0:
		return "%d concluídas • %d desist. (%d%%)" % [wins, forfeits, rate]
	return "%d concluídas (%d%%)" % [wins, rate]


static func _format_stage_label(wins: int, lowercase: bool) -> String:
	if wins == 1:
		return "1 fase concluída" if lowercase else "1 Fase concluída"
	return "%d fases concluídas" % wins if lowercase else "%d Fases concluídas" % wins


static func _format_time_by_difficulty(metadata: GameMetadata, stats: Dictionary) -> String:
	var by_diff: Dictionary = (
		stats.get("by_difficulty", {}) as Dictionary
		if stats.get("by_difficulty", {}) is Dictionary
		else {}
	)
	var best_map: Dictionary = (
		stats.get("best_time_by_difficulty", {}) as Dictionary
		if stats.get("best_time_by_difficulty", {}) is Dictionary
		else {}
	)
	var lines: PackedStringArray = PackedStringArray()
	for diff in metadata.supported_difficulties:
		var key: String = CoreTypes.difficulty_to_key(diff)
		var d_stats: Dictionary = (
			by_diff.get(key, {}) as Dictionary if by_diff.get(key, {}) is Dictionary else {}
		)
		var best: int = int(d_stats.get("best_time_seconds", 0))
		if best <= 0:
			best = int(best_map.get(key, 0))
		if best <= 0:
			continue
		var avg: int = compute_average_time(
			int(d_stats.get("total_win_time_seconds", 0)),
			int(d_stats.get("timed_wins", 0)),
		)
		if avg > 0:
			(
				lines
				. append(
					(
						"%s: melhor %s • média %s"
						% [
							CoreTypes.difficulty_label(diff),
							CoreTypes.format_duration(best),
							CoreTypes.format_duration(avg),
						]
					)
				)
			)
		else:
			lines.append(
				(
					"%s: melhor %s"
					% [CoreTypes.difficulty_label(diff), CoreTypes.format_duration(best)]
				)
			)
	if lines.is_empty():
		return ""
	return "Tempos:\n%s" % "\n".join(lines)


static func _format_difficulty_breakdown(metadata: GameMetadata, stats: Dictionary) -> String:
	if metadata == null or not metadata.uses_multi_difficulty_ranking():
		return ""
	var by_diff: Variant = stats.get("by_difficulty", {})
	if not by_diff is Dictionary or (by_diff as Dictionary).is_empty():
		return ""
	var diff_dict: Dictionary = by_diff as Dictionary
	var parts: PackedStringArray = PackedStringArray()
	for diff in metadata.supported_difficulties:
		var key: String = CoreTypes.difficulty_to_key(diff)
		if not diff_dict.has(key) or not diff_dict[key] is Dictionary:
			continue
		var d_stats: Dictionary = diff_dict[key] as Dictionary
		var label: String = CoreTypes.difficulty_label(diff)
		var wins: int = int(d_stats.get("wins", 0))
		var draws: int = int(d_stats.get("draws", 0))
		var losses: int = int(d_stats.get("losses", 0))
		var forfeits: int = int(d_stats.get("forfeits", 0))
		match metadata.ranking_profile:
			CoreTypes.RankingProfile.COMPETITIVE:
				if metadata.supports_draws:
					parts.append("%s: %dV/%dE/%dD" % [label, wins, draws, losses])
				else:
					parts.append("%s: %dV/%dD" % [label, wins, losses])
			CoreTypes.RankingProfile.TIMED_CHALLENGE:
				parts.append("%s: %dV/%dD" % [label, wins, losses])
			CoreTypes.RankingProfile.TIMED_SOLITAIRE:
				parts.append("%s: %dC/%dDes" % [label, wins, forfeits])
	if parts.is_empty():
		return ""
	return "Por dificuldade: %s" % " • ".join(parts)

extends TestCase

const TEST_SAVE_PATH: String = "user://test_ranking_audio_save.json"
const MAIN_MENU_SCENE: PackedScene = preload("res://core/ui/MainMenu.tscn")


func test_sound_synth_and_audio_controller_presets() -> void:
	var streams: Array[AudioStreamWAV] = [
		SoundSynth.create_ui_click(),
		SoundSynth.create_dice_roll(),
		SoundSynth.create_piece_move(),
		SoundSynth.create_piece_hit(),
		SoundSynth.create_victory_fanfare(),
		SoundSynth.create_defeat_tone(),
	]
	for wav in streams:
		assert_not_null(wav)
		assert_eq(wav.mix_rate, SoundSynth.MIX_RATE)
		assert_true(wav.data.size() > 0, "WAV gerado deve conter bytes PCM.")

	var audio: AudioControllerService = AudioControllerService.new()
	scene_tree.root.add_child(audio)
	await scene_tree.process_frame

	audio.set_sfx_enabled(false)
	audio.play_preset(AudioControllerService.SfxId.UI_CLICK)
	audio.set_sfx_enabled(true)
	audio.play_preset(AudioControllerService.SfxId.DICE_ROLL)
	assert_true(audio.is_sfx_enabled())

	scene_tree.root.remove_child(audio)
	audio.free()
	await scene_tree.process_frame


func test_main_menu_local_ranking_shows_wed_and_resets() -> void:
	_cleanup_test_file()
	var save_manager: SaveManagerService = SaveManagerService.new()
	save_manager.save_file_path = TEST_SAVE_PATH
	save_manager.load_data()

	assert_true(
		(
			save_manager
			. record_game_result(
				(
					GameResult
					. create(
						"backgammon",
						CoreTypes.GameMode.VS_AI,
						CoreTypes.MatchOutcome.WIN,
						CoreTypes.Difficulty.HARD,
						"Você",
						2,
						"Gammon",
					)
				)
			)
		)
	)
	assert_true(
		(
			save_manager
			. record_game_result(
				(
					GameResult
					. create(
						"backgammon",
						CoreTypes.GameMode.LOCAL_TWO_PLAYERS,
						CoreTypes.MatchOutcome.DRAW,
					)
				)
			)
		)
	)
	assert_true(
		(
			save_manager
			. record_game_result(
				(
					GameResult
					. create(
						"backgammon",
						CoreTypes.GameMode.VS_AI,
						CoreTypes.MatchOutcome.LOSS,
						CoreTypes.Difficulty.MEDIUM,
					)
				)
			)
		)
	)

	var menu: MainMenu = MAIN_MENU_SCENE.instantiate() as MainMenu
	menu.set_save_manager(save_manager)
	scene_tree.root.add_child(menu)
	await scene_tree.process_frame

	menu.open_ranking_modal()
	assert_true(menu.is_ranking_open())
	var modal: LocalRankingModal = menu.get_ranking_modal()
	var summary: String = modal.get_summary_text()
	assert_contains(summary, "3 partidas")
	assert_contains(summary, "1 Vitórias • 1 Empates • 1 Derrotas")
	var entries_list: Control = modal.find_child("RankingEntriesList", true, false) as Control
	assert_not_null(entries_list)
	_assert_no_mouse_filter_stop(entries_list)

	assert_true(menu.handle_back_request(), "Back deve fechar modal de ranking.")
	assert_false(menu.is_ranking_open())

	menu.open_ranking_modal()
	modal.confirm_reset_game("backgammon")
	await scene_tree.process_frame

	var cleared: Dictionary = save_manager.get_game_stats("backgammon")
	assert_eq(int(cleared["matches_played"]), 0)
	assert_contains(modal.get_summary_text(), "0 Vitórias • 0 Empates • 0 Derrotas")

	scene_tree.root.remove_child(menu)
	menu.free()
	save_manager.free()
	await scene_tree.process_frame
	_cleanup_test_file()


func test_ranking_modal_adapts_cards_per_profile_and_times() -> void:
	_cleanup_test_file()
	var save_manager: SaveManagerService = SaveManagerService.new()
	save_manager.save_file_path = TEST_SAVE_PATH
	save_manager.load_data()

	# Buraco (competitivo com empate)
	assert_true(
		(
			save_manager
			. record_game_result(
				(
					GameResult
					. create(
						"buraco",
						CoreTypes.GameMode.VS_AI,
						CoreTypes.MatchOutcome.DRAW,
						CoreTypes.Difficulty.MEDIUM,
					)
				)
			)
		)
	)
	# Sudoku (desafio cronometrado: melhor + média)
	assert_true(
		(
			save_manager
			. record_game_result(
				(
					GameResult
					. create(
						"sudoku",
						CoreTypes.GameMode.SOLO,
						CoreTypes.MatchOutcome.WIN,
						CoreTypes.Difficulty.EASY,
						"",
						1,
						"",
						120,
						{},
						true,
					)
				)
			)
		)
	)
	assert_true(
		(
			save_manager
			. record_game_result(
				(
					GameResult
					. create(
						"sudoku",
						CoreTypes.GameMode.SOLO,
						CoreTypes.MatchOutcome.WIN,
						CoreTypes.Difficulty.EASY,
						"",
						1,
						"",
						180,
						{},
						true,
					)
				)
			)
		)
	)
	# FreeCell (solitário cronometrado: concluídas + desistências + tempos)
	assert_true(
		(
			save_manager
			. record_game_result(
				(
					GameResult
					. create(
						"freecell",
						CoreTypes.GameMode.SOLO,
						CoreTypes.MatchOutcome.WIN,
						CoreTypes.Difficulty.MEDIUM,
						"Você",
						1,
						"150 pts",
						90,
						{},
						true,
					)
				)
			)
		)
	)
	assert_true(
		(
			save_manager
			. record_game_result(
				(
					GameResult
					. create(
						"freecell",
						CoreTypes.GameMode.SOLO,
						CoreTypes.MatchOutcome.FORFEIT,
						CoreTypes.Difficulty.MEDIUM,
						"",
						1,
						"",
						45,
						{},
						false,
					)
				)
			)
		)
	)
	# Klotski (puzzle de fases: sem V/E/D)
	assert_true(
		(
			save_manager
			. record_game_result(
				(
					GameResult
					. create(
						"klotski",
						CoreTypes.GameMode.SOLO,
						CoreTypes.MatchOutcome.WIN,
						CoreTypes.Difficulty.EASY,
						"",
						1,
						"Par Perfeito",
						35,
						{},
						true,
					)
				)
			)
		)
	)

	var menu: MainMenu = MAIN_MENU_SCENE.instantiate() as MainMenu
	menu.set_save_manager(save_manager)
	scene_tree.root.add_child(menu)
	await scene_tree.process_frame

	menu.open_ranking_modal()
	var modal: LocalRankingModal = menu.get_ranking_modal()
	assert_contains(modal.get_summary_text(), "1 Desistências")

	var entries_list: Control = modal.find_child("RankingEntriesList", true, false) as Control
	assert_not_null(entries_list)
	_assert_no_mouse_filter_stop(entries_list)

	var full_text: String = _collect_labels_text(entries_list)
	assert_contains(full_text, "0V • 1E • 0D")
	assert_contains(full_text, "Fácil: melhor 02:00 • média 02:30")
	assert_contains(full_text, "1 Concluídas • 1 Desistências")
	assert_contains(full_text, "1 Fase concluída")
	assert_contains(full_text, "Melhor tempo: 00:35 • Média: 00:35")

	scene_tree.root.remove_child(menu)
	menu.free()
	save_manager.free()
	await scene_tree.process_frame
	_cleanup_test_file()


func _collect_labels_text(node: Node) -> String:
	var parts: PackedStringArray = PackedStringArray()
	if node is Label:
		parts.append((node as Label).text)
	for child in node.get_children():
		var sub: String = _collect_labels_text(child)
		if not sub.is_empty():
			parts.append(sub)
	return "\n".join(parts)


func _assert_no_mouse_filter_stop(node: Control) -> void:
	assert_true(
		node.mouse_filter != Control.MOUSE_FILTER_STOP,
		"Controle '%s' dentro do RankingScroll não pode usar MOUSE_FILTER_STOP." % node.name,
	)
	for child in node.get_children():
		if child is Control:
			_assert_no_mouse_filter_stop(child as Control)


func _cleanup_test_file() -> void:
	if FileAccess.file_exists(TEST_SAVE_PATH):
		var err: Error = DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE_PATH))
		assert_eq(err, OK)

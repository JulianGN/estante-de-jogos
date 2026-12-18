extends TestCase

const TEST_SAVE_PATH: String = "user://test_solo_save.json"
const TEST_PACKS_DIR: String = "user://test_packs"
const TEST_TMP_DIR: String = "user://test_pack_tmp"


func test_solo_mode_metadata_and_session_config() -> void:
	var meta: GameMetadata = _build_solo_metadata()
	assert_true(meta.is_valid(), "Jogo apenas Solo com dificuldades deve ser válido.")
	assert_eq(meta.get_supported_modes(), [CoreTypes.GameMode.SOLO] as Array[CoreTypes.GameMode])
	assert_true(meta.uses_difficulty())
	assert_true(meta.supports_difficulty(CoreTypes.Difficulty.HARD))

	var solo_without_diff: GameMetadata = _build_solo_metadata()
	solo_without_diff.supported_difficulties = []
	assert_false(solo_without_diff.is_valid(), "Solo sem dificuldades deve falhar.")

	var ok_config: GameSessionConfig = GameSessionConfig.create(
		"sudoku_test", CoreTypes.GameMode.SOLO, CoreTypes.Difficulty.EASY
	)
	assert_true(ok_config.is_valid_for(meta))

	meta.supported_difficulties = [CoreTypes.Difficulty.EASY]
	var bad_diff: GameSessionConfig = GameSessionConfig.create(
		"sudoku_test", CoreTypes.GameMode.SOLO, CoreTypes.Difficulty.HARD
	)
	assert_false(bad_diff.is_valid_for(meta), "Dificuldade não suportada no Solo deve falhar.")

	var bad_mode: GameSessionConfig = GameSessionConfig.create(
		"sudoku_test", CoreTypes.GameMode.VS_AI, CoreTypes.Difficulty.EASY
	)
	assert_false(bad_mode.is_valid_for(meta), "Modo não suportado deve falhar.")


func test_core_types_helpers() -> void:
	assert_eq(CoreTypes.game_mode_to_key(CoreTypes.GameMode.SOLO), "solo")
	assert_eq(CoreTypes.game_mode_from_key("solo"), CoreTypes.GameMode.SOLO)
	assert_eq(CoreTypes.game_mode_label(CoreTypes.GameMode.SOLO), "Solo")
	assert_true(CoreTypes.mode_uses_difficulty(CoreTypes.GameMode.SOLO))
	assert_true(CoreTypes.mode_uses_difficulty(CoreTypes.GameMode.VS_AI))
	assert_false(CoreTypes.mode_uses_difficulty(CoreTypes.GameMode.LOCAL_TWO_PLAYERS))
	assert_eq(CoreTypes.format_duration(0), "00:00")
	assert_eq(CoreTypes.format_duration(75), "01:15")
	assert_eq(CoreTypes.format_duration(3725), "1:02:05")
	assert_eq(CoreTypes.delivery_mode_from_key("on_demand"), CoreTypes.DeliveryMode.ON_DEMAND)
	assert_eq(CoreTypes.delivery_mode_to_key(CoreTypes.DeliveryMode.BUNDLED), "bundled")
	assert_eq(CoreTypes.category_to_key(CoreTypes.GameCategory.BOARD), "board")
	assert_eq(CoreTypes.category_to_key(CoreTypes.GameCategory.CARDS), "cards")
	assert_eq(CoreTypes.category_to_key(CoreTypes.GameCategory.LOGIC), "logic")
	assert_eq(CoreTypes.category_from_key("cards"), CoreTypes.GameCategory.CARDS)
	assert_eq(CoreTypes.category_label(CoreTypes.GameCategory.CARDS), "Baralho")
	assert_eq(CoreTypes.all_categories().size(), 3)
	assert_eq(CoreTypes.mood_to_key(CoreTypes.GameMood.RELAXING), "relaxing")
	assert_eq(CoreTypes.mood_from_key("strategic"), CoreTypes.GameMood.STRATEGIC)
	assert_eq(CoreTypes.mood_label(CoreTypes.GameMood.FUN), "Divertido")
	assert_eq(CoreTypes.all_moods().size(), 5)


func test_on_demand_metadata_requires_valid_hash() -> void:
	var meta: GameMetadata = _build_solo_metadata()
	meta.delivery = CoreTypes.DeliveryMode.ON_DEMAND
	assert_false(meta.is_valid(), "ON_DEMAND sem hash deve falhar.")
	meta.pack_sha256 = "abc"
	assert_false(meta.is_valid(), "Hash curto deve falhar.")
	meta.pack_sha256 = "a".repeat(64)
	assert_true(meta.is_valid())
	meta.content_version = 0
	assert_false(meta.is_valid(), "content_version < 1 deve falhar.")


func test_catalog_entries_are_pack_ready() -> void:
	var entries: Array[GameMetadata] = GameCatalog.load_all("res://core/catalog", true)
	assert_true(entries.size() >= 1)
	for meta in entries:
		assert_true(meta.is_valid(), "Entrada '%s' deve ser válida." % meta.id)
		assert_not_null(meta.icon, "Entrada '%s' deve ter ícone." % meta.id)
		if meta.icon != null:
			assert_true(
				meta.icon.resource_path.begins_with("res://core/catalog/"),
				"Ícone de '%s' deve ficar em core/catalog (app base)." % meta.id,
			)
		assert_true(GamePackService.is_installed(meta), "Jogos BUNDLED estão instalados.")


func test_solo_win_records_difficulty_and_best_time() -> void:
	_remove_file(TEST_SAVE_PATH)
	var manager: SaveManagerService = SaveManagerService.new()
	manager.save_file_path = TEST_SAVE_PATH
	manager.load_data()

	assert_true(manager.record_game_result(_solo_result(CoreTypes.MatchOutcome.WIN, 300, true)))
	assert_true(manager.record_game_result(_solo_result(CoreTypes.MatchOutcome.WIN, 420, true)))
	assert_true(manager.record_game_result(_solo_result(CoreTypes.MatchOutcome.WIN, 200, false)))
	assert_true(manager.record_game_result(_solo_result(CoreTypes.MatchOutcome.LOSS, 100, true)))
	assert_eq(manager.get_best_time("sudoku_test", CoreTypes.Difficulty.HARD), 300)
	assert_eq(manager.get_best_time("sudoku_test", CoreTypes.Difficulty.EASY), 0)

	var reloaded: SaveManagerService = SaveManagerService.new()
	reloaded.save_file_path = TEST_SAVE_PATH
	reloaded.load_data()
	var stats: Dictionary = reloaded.get_game_stats("sudoku_test")
	assert_eq(int(stats["matches_played"]), 4)
	var hard: Dictionary = (stats["by_difficulty"] as Dictionary)["hard"] as Dictionary
	assert_eq(int(hard["wins"]), 3)
	assert_eq(int(hard["losses"]), 1)
	assert_eq(reloaded.get_best_time("sudoku_test", CoreTypes.Difficulty.HARD), 300)

	manager.free()
	reloaded.free()
	_remove_file(TEST_SAVE_PATH)


func test_pack_service_verifies_installs_and_mounts_pack() -> void:
	_clean_dir(TEST_PACKS_DIR)
	_clean_dir(TEST_TMP_DIR)
	assert_eq(DirAccess.make_dir_recursive_absolute(TEST_TMP_DIR), OK)

	var payload_path: String = "%s/payload.txt" % TEST_TMP_DIR
	var payload: FileAccess = FileAccess.open(payload_path, FileAccess.WRITE)
	assert_not_null(payload)
	assert_true(payload.store_string("conteudo-do-pacote"))
	payload.close()

	var pack_path: String = "%s/pack.pck" % TEST_TMP_DIR
	var packer: PCKPacker = PCKPacker.new()
	assert_eq(packer.pck_start(pack_path), OK)
	assert_eq(packer.add_file("res://__pack_test__/payload.txt", payload_path), OK)
	assert_eq(packer.flush(), OK)

	var meta: GameMetadata = _build_solo_metadata()
	meta.id = "pack_test"
	meta.delivery = CoreTypes.DeliveryMode.ON_DEMAND
	meta.pack_sha256 = "0".repeat(64)
	assert_false(GamePackService.is_installed(meta, TEST_PACKS_DIR))
	assert_eq(
		GamePackService.install_from_file(meta, pack_path, TEST_PACKS_DIR),
		ERR_FILE_CORRUPT,
		"Hash divergente deve impedir a instalação.",
	)

	meta.pack_sha256 = FileAccess.get_sha256(pack_path)
	assert_eq(GamePackService.install_from_file(meta, pack_path, TEST_PACKS_DIR), OK)
	assert_true(GamePackService.is_installed(meta, TEST_PACKS_DIR))
	assert_true(GamePackService.is_mounted(meta))
	assert_true(FileAccess.file_exists(GamePackService.get_pack_path(meta, TEST_PACKS_DIR)))
	assert_eq(
		FileAccess.get_file_as_string("res://__pack_test__/payload.txt"), "conteudo-do-pacote"
	)

	assert_eq(GamePackService.uninstall(meta, TEST_PACKS_DIR), OK)
	assert_false(GamePackService.is_installed(meta, TEST_PACKS_DIR))

	_clean_dir(TEST_PACKS_DIR)
	_clean_dir(TEST_TMP_DIR)


func _solo_result(outcome: CoreTypes.MatchOutcome, seconds: int, timed: bool) -> GameResult:
	return (
		GameResult
		. create(
			"sudoku_test",
			CoreTypes.GameMode.SOLO,
			outcome,
			CoreTypes.Difficulty.HARD,
			"",
			1,
			"",
			seconds,
			{},
			timed,
		)
	)


func _build_solo_metadata() -> GameMetadata:
	var meta: GameMetadata = GameMetadata.new()
	meta.id = "sudoku_test"
	meta.title = "Sudoku Teste"
	meta.scene_path = "res://games/sudoku/ui/SudokuGame.tscn"
	meta.supports_ai = false
	meta.supports_local_multiplayer = false
	meta.supports_solo = true
	meta.supported_difficulties = CoreTypes.all_difficulties()
	return meta


func _remove_file(path: String) -> void:
	if FileAccess.file_exists(path):
		var err: Error = DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
		assert_eq(err, OK)


func _clean_dir(dir_path: String) -> void:
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return
	for file_name in dir.get_files():
		var err: Error = dir.remove(file_name)
		assert_eq(err, OK)
	var rm_err: Error = DirAccess.remove_absolute(dir_path)
	assert_eq(rm_err, OK)

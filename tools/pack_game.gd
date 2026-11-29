extends SceneTree
## Gera um pacote `.pck` isolado para um jogo em `res://games/<game_id>/`
## e imprime seu SHA-256 para registro no catálogo (`GameMetadata.pack_sha256`).
##
## Uso:
##   godot_console --headless --path . --script res://tools/pack_game.gd -- <game_id> <out.pck>

const EXCLUDED_EXTS: Array[String] = [".uid", ".gdignore", ".tmp", ".bak"]


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() < 2:
		printerr("Uso: -- <game_id> <caminho_saida.pck>")
		quit(1)
		return

	var game_id: String = args[0].strip_edges()
	var out_path: String = args[1].strip_edges()
	var game_root: String = "res://games/%s" % game_id
	if DirAccess.open(game_root) == null:
		printerr("Diretório do jogo não encontrado: %s" % game_root)
		quit(1)
		return

	var files: PackedStringArray = PackedStringArray()
	_collect_files(game_root, files)
	if files.is_empty():
		printerr("Nenhum arquivo encontrado em %s" % game_root)
		quit(1)
		return

	var packer: PCKPacker = PCKPacker.new()
	var start_err: Error = packer.pck_start(out_path)
	if start_err != OK:
		printerr("Falha ao criar pacote '%s' (%d)." % [out_path, start_err])
		quit(1)
		return

	var packed_count: int = 0
	for res_path in files:
		var add_err: Error = packer.add_file(res_path, res_path)
		if add_err != OK:
			printerr("Falha ao adicionar '%s' (%d)." % [res_path, add_err])
			quit(1)
			return
		packed_count += 1

		if res_path.ends_with(".import"):
			var imported_path: String = _read_imported_path(res_path)
			if not imported_path.is_empty() and FileAccess.file_exists(imported_path):
				var imp_err: Error = packer.add_file(imported_path, imported_path)
				if imp_err != OK:
					printerr("Falha ao adicionar recurso importado '%s' (%d)." % [imported_path, imp_err])
					quit(1)
					return
				packed_count += 1

	var flush_err: Error = packer.flush()
	if flush_err != OK:
		printerr("Falha ao finalizar pacote '%s' (%d)." % [out_path, flush_err])
		quit(1)
		return

	var sha256: String = FileAccess.get_sha256(out_path)
	print("PACK_OK files=%d path=%s sha256=%s" % [packed_count, out_path, sha256])
	quit(0)


func _collect_files(dir_path: String, out_files: PackedStringArray) -> void:
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return
	var err: Error = dir.list_dir_begin()
	if err != OK:
		return
	var entry: String = dir.get_next()
	while not entry.is_empty():
		if entry != "." and entry != "..":
			var full_path: String = "%s/%s" % [dir_path.rstrip("/"), entry]
			if dir.current_is_dir():
				_collect_files(full_path, out_files)
			elif not _is_excluded(entry):
				out_files.append(full_path)
		entry = dir.get_next()
	dir.list_dir_end()


func _is_excluded(file_name: String) -> bool:
	for ext in EXCLUDED_EXTS:
		if file_name.ends_with(ext):
			return true
	return false


func _read_imported_path(import_file_path: String) -> String:
	var cfg: ConfigFile = ConfigFile.new()
	if cfg.load(import_file_path) != OK:
		return ""
	return str(cfg.get_value("remap", "path", ""))

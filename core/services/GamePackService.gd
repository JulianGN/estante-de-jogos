class_name GamePackService
extends RefCounted
## Gerencia a instalação de jogos entregues como pacotes `.pck` (ON_DEMAND).
##
## Jogos BUNDLED estão sempre instalados (conteúdo embutido no APK). Jogos ON_DEMAND
## têm seu conteúdo (`games/<id>/...`) em `user://packs/<id>-v<versão>.pck`,
## verificado por SHA-256 contra o hash fixado no catálogo (que vem no APK assinado)
## antes de ser montado com `ProjectSettings.load_resource_pack()`.
##
## O transporte do pacote (download HTTP próprio, Play Asset Delivery ou cópia manual)
## é responsabilidade de um instalador externo, que apenas entrega o arquivo baixado a
## `install_from_file()`. Assim o core não depende de rede nem de APIs da Play Store.

const DEFAULT_PACKS_DIR: String = "user://packs"

static var _mounted_ids: Dictionary = {}


static func get_pack_file_name(metadata: GameMetadata) -> String:
	return "%s-v%d.pck" % [metadata.id, metadata.content_version]


static func get_pack_path(metadata: GameMetadata, packs_dir: String = DEFAULT_PACKS_DIR) -> String:
	return "%s/%s" % [packs_dir.rstrip("/"), get_pack_file_name(metadata)]


static func is_installed(metadata: GameMetadata, packs_dir: String = DEFAULT_PACKS_DIR) -> bool:
	if metadata == null:
		return false
	if not metadata.is_on_demand():
		return true
	if _mounted_ids.has(metadata.id):
		return true
	return verify_pack_file(get_pack_path(metadata, packs_dir), metadata.pack_sha256) == OK


static func is_mounted(metadata: GameMetadata) -> bool:
	if metadata == null:
		return false
	return not metadata.is_on_demand() or _mounted_ids.has(metadata.id)


## Verifica existência e integridade (SHA-256) de um arquivo de pacote.
static func verify_pack_file(file_path: String, expected_sha256: String) -> Error:
	if not GameMetadata.is_valid_sha256(expected_sha256):
		return ERR_INVALID_PARAMETER
	if not FileAccess.file_exists(file_path):
		return ERR_FILE_NOT_FOUND
	var actual: String = FileAccess.get_sha256(file_path)
	if actual.to_lower() != expected_sha256.strip_edges().to_lower():
		return ERR_FILE_CORRUPT
	return OK


## Monta o pacote instalado de um jogo ON_DEMAND (idempotente).
static func mount(metadata: GameMetadata, packs_dir: String = DEFAULT_PACKS_DIR) -> Error:
	if metadata == null:
		return ERR_INVALID_PARAMETER
	if not metadata.is_on_demand() or _mounted_ids.has(metadata.id):
		return OK
	var pack_path: String = get_pack_path(metadata, packs_dir)
	var verify_err: Error = verify_pack_file(pack_path, metadata.pack_sha256)
	if verify_err != OK:
		return verify_err
	if not ProjectSettings.load_resource_pack(pack_path, false):
		return ERR_CANT_OPEN
	_mounted_ids[metadata.id] = true
	return OK


## Monta todos os pacotes ON_DEMAND já instalados. Retorna quantos foram montados.
static func mount_installed_packs(
	catalog: Array[GameMetadata], packs_dir: String = DEFAULT_PACKS_DIR
) -> int:
	var mounted: int = 0
	for metadata in catalog:
		if metadata == null or not metadata.is_on_demand():
			continue
		if _mounted_ids.has(metadata.id):
			continue
		var err: Error = mount(metadata, packs_dir)
		if err == OK:
			mounted += 1
		elif err != ERR_FILE_NOT_FOUND:
			push_warning("GamePackService: pacote de '%s' inválido (%d)." % [metadata.id, err])
	return mounted


## Instala um pacote já baixado/copiado: valida o hash, copia para `packs_dir` e monta.
static func install_from_file(
	metadata: GameMetadata, source_path: String, packs_dir: String = DEFAULT_PACKS_DIR
) -> Error:
	if metadata == null or not metadata.is_on_demand():
		return ERR_INVALID_PARAMETER
	var verify_err: Error = verify_pack_file(source_path, metadata.pack_sha256)
	if verify_err != OK:
		return verify_err
	var dir_err: Error = DirAccess.make_dir_recursive_absolute(packs_dir)
	if dir_err != OK and dir_err != ERR_ALREADY_EXISTS:
		return dir_err
	var target_path: String = get_pack_path(metadata, packs_dir)
	if source_path != target_path:
		var copy_err: Error = DirAccess.copy_absolute(source_path, target_path)
		if copy_err != OK:
			return copy_err
	_remove_outdated_versions(metadata, packs_dir)
	return mount(metadata, packs_dir)


## Remove o pacote do disco. O conteúdo já montado continua acessível até o app reiniciar
## (o Godot não desmonta pacotes em tempo de execução).
static func uninstall(metadata: GameMetadata, packs_dir: String = DEFAULT_PACKS_DIR) -> Error:
	if metadata == null or not metadata.is_on_demand():
		return ERR_INVALID_PARAMETER
	var pack_path: String = get_pack_path(metadata, packs_dir)
	if FileAccess.file_exists(pack_path):
		var err: Error = DirAccess.remove_absolute(pack_path)
		if err != OK:
			return err
	_mounted_ids.erase(metadata.id)
	return OK


static func _remove_outdated_versions(metadata: GameMetadata, packs_dir: String) -> void:
	var dir: DirAccess = DirAccess.open(packs_dir)
	if dir == null:
		return
	var current: String = get_pack_file_name(metadata)
	var prefix: String = "%s-v" % metadata.id
	for file_name in dir.get_files():
		if file_name.begins_with(prefix) and file_name.ends_with(".pck") and file_name != current:
			var err: Error = dir.remove(file_name)
			if err != OK:
				push_warning("GamePackService: falha ao remover '%s' (%d)." % [file_name, err])

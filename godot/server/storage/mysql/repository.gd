extends RefCounted

## Godot-side adapter. The installed MySQL client handles the database protocol,
## authentication and TLS; no service or scripting runtime sits between apps.
var executable := OS.get_environment("MYSQL_CLIENT") if OS.has_environment("MYSQL_CLIENT") else "mariadb"
var defaults_file := OS.get_environment("MYSQL_DEFAULTS_FILE")
var revision := -1
var query_directory := ""

func load_accounts() -> Dictionary:
	var result := _query("SELECT revision, HEX(COALESCE((SELECT JSON_OBJECTAGG(username,payload) FROM ironclad_auth_accounts),JSON_OBJECT())) FROM ironclad_auth_state WHERE id=1;")
	if not result.ok: return {"ok":false}
	var parts := str(result.output).strip_edges().split("\t")
	if parts.size()!=2 or not parts[0].is_valid_int(): return {"ok":false}
	var parser:=JSON.new()
	if parser.parse(parts[1].hex_decode().get_string_from_utf8())!=OK or not parser.data is Dictionary: return {"ok":false}
	revision=int(parts[0])
	return {"ok":true,"accounts":parser.data}

func save_accounts(accounts:Dictionary) -> bool:
	if revision<0: return false
	# Values are UTF-8 hex literals; no account-controlled SQL is interpolated.
	var encoded:=JSON.stringify(accounts).to_utf8_buffer().hex_encode()
	var result:=_query("CALL ironclad_auth_save(%d, CONVERT(0x%s USING utf8mb4));" % [revision,encoded])
	if not result.ok: return false
	var value:=str(result.output).strip_edges()
	if not value.is_valid_int() or int(value)!=revision+1: return false
	revision=int(value)
	return true

func _query(sql:String) -> Dictionary:
	if defaults_file.is_empty() or not FileAccess.file_exists(defaults_file): return {"ok":false}
	if query_directory.is_empty(): return {"ok":false}
	var folder:=ProjectSettings.globalize_path(query_directory)
	# mysql's source command accepts paths, not SQL literals. Restrict generated
	# filenames to remove whitespace/metacharacter ambiguities across clients.
	for symbol in [" ","\t","\n","\r",";","'",'"']:
		if folder.contains(symbol): return {"ok":false}
	if DirAccess.make_dir_recursive_absolute(folder)!=OK: return {"ok":false}
	var filename:=folder.path_join(Crypto.new().generate_random_bytes(16).hex_encode()+".sql")
	var file:=FileAccess.open(filename,FileAccess.WRITE)
	if not file: return {"ok":false}
	# Protect credentials/profile data from other local users before writing.
	if OS.get_name()=="Linux" and FileAccess.set_unix_permissions(filename,384)!=OK:
		file.close(); DirAccess.remove_absolute(filename); return {"ok":false}
	file.store_string(sql); file.close()
	var output:Array=[]
	var code:=OS.execute(executable,PackedStringArray([
		"--defaults-extra-file="+ProjectSettings.globalize_path(defaults_file),
		"--batch","--skip-column-names","--raw","--connect-timeout=5",
		"--execute=source "+filename]),output,false)
	DirAccess.remove_absolute(filename)
	var text:="".join(output)
	return {"ok":code==0,"output":text}

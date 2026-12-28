extends RefCounted

## Whitelisted files staged by the server operator. Never serves repository files,
## database data or credentials. Responses stream with bounded memory per client.
const FILES={"/v1/updates/manifest":"update.json","/v1/updates/content.pck":"content.pck","/v1/updates/android.apk":"android.apk","/v1/updates/windows.zip":"windows.zip"}
var directory:=""

func begin(endpoint:String,client:Dictionary) -> bool:
	if directory.is_empty() or not FILES.has(endpoint): return false
	var path:=directory.path_join(FILES[endpoint])
	if not FileAccess.file_exists(path): return false
	var file:=FileAccess.open(path,FileAccess.READ)
	if not file: return false
	var mime:="application/json" if endpoint.ends_with("manifest") else "application/octet-stream"
	client.download=file
	client.pending=("HTTP/1.1 200 OK\r\nContent-Type: %s\r\nContent-Length: %d\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n" % [mime,file.get_length()]).to_utf8_buffer()
	client.started=Time.get_ticks_msec()
	return true

func send(client:Dictionary) -> bool:
	var file:FileAccess=client.download
	if client.pending.is_empty():
		if file.get_position()>=file.get_length():
			file.close()
			client.socket.disconnect_from_host()
			return true
		client.pending=file.get_buffer(65536)
	var result:Array=client.socket.put_partial_data(client.pending)
	if result[0]!=OK: file.close(); client.socket.disconnect_from_host(); return true
	if int(result[1])>0:
		client.pending=client.pending.slice(int(result[1]))
		client.started=Time.get_ticks_msec()
	return false

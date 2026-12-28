class_name AdminService
extends RefCounted
## Staff sessions, roles and permission checks for registered admin commands, with an audit trail.

signal audit_event(entry:Dictionary)

const ROLE_PERMISSIONS={
	"owner":["server.read","server.control","players.read","players.moderate","content.write","modules.manage","audit.read"],
	"administrator":["server.read","server.control","players.read","players.moderate","content.write","modules.manage","audit.read"],
	"moderator":["server.read","players.read","players.moderate","audit.read"],
	"support":["server.read","players.read"]
}
var sessions:Dictionary={}
var commands:Dictionary={}

func register_command(id:String, permission:String, handler:Callable) -> bool:
	if id.strip_edges().is_empty() or commands.has(id):
		return false
	commands[id]={"permission":permission,"handler":handler}
	return true

func issue_session(admin_id:String, role:String, token:String) -> bool:
	if admin_id.is_empty() or not ROLE_PERMISSIONS.has(role) or token.length()<24:
		return false
	sessions[token]={"admin_id":admin_id,"role":role,"issued_at":Time.get_unix_time_from_system()}
	return true

func revoke_session(token:String):
	sessions.erase(token)

func has_permission(token:String, permission:String) -> bool:
	if not sessions.has(token):
		return false
	var role=sessions[token].role
	return permission in ROLE_PERMISSIONS.get(role,[])

func execute(token:String, command_id:String, payload:Dictionary={}) -> Dictionary:
	if not commands.has(command_id):
		return {"ok":false,"error":"unknown_command"}
	var command=commands[command_id]
	if not has_permission(token,command.permission):
		return {"ok":false,"error":"permission_denied"}
	var result=command.handler.call(payload)
	var entry={"admin_id":sessions[token].admin_id,"command":command_id,"ok":true,"at":Time.get_unix_time_from_system()}
	audit_event.emit(entry)
	return result if result is Dictionary else {"ok":true}

func list_permissions(role:String) -> Array:
	return ROLE_PERMISSIONS.get(role,[])

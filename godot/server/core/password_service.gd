extends "res://core/service_base.gd"
## Password hashing and verification, plus the password policy.

const CryptoType := preload("res://auth_crypto.gd")
const WEAK_PASSWORDS := ["password", "password1", "12345678", "123456789", "qwertyui", "iloveyou", "11111111", "abcd1234", "letmein1"]
## Verified against when the account does not exist so timing does not reveal usernames.
const DUMMY_HASH := "pbkdf2-sha256$600000$00000000000000000000000000000000$0000000000000000000000000000000000000000000000000000000000000000"

var credentials := CryptoType.new()
## Password rounds for this server: the full work factor, except in a Single Player world
## (SINGLE_PLAYER_WORLD=1 and only reachable from its own device, BIND_ADDRESS=127.0.0.1),
## whose one account has a random device-made password; see auth_crypto.gd.
var rounds := CryptoType.ITERATIONS


func _init(context) -> void:
	super(context)
	if OS.get_environment("SINGLE_PLAYER_WORLD") == "1" and OS.get_environment("BIND_ADDRESS") == "127.0.0.1":
		rounds = CryptoType.LOCAL_ITERATIONS
	credentials.iterations = rounds


## Stands in for a missing account's password, at this server's work factor.
func dummy_hash() -> String:
	return DUMMY_HASH.replace("$600000$", "$%d$" % rounds)
## Results of password work already done on worker threads for the current request.
var precomputed: Dictionary = {}


func problem_with(password: String, name: String) -> String:
	if password.length() < 8 or password.length() > 128:
		return "Use a password of 8 to 128 characters."
	if password.to_lower() == name or password.to_lower() in WEAK_PASSWORDS:
		return "That password is too easy to guess."
	return ""


func _hash_key(password: String) -> String:
	return "hash:" + password.sha256_text()


func verify_key(password: String, encoded: String) -> String:
	return "verify:" + encoded.sha256_text() + ":" + password.sha256_text()


func hash_job(password: String) -> Dictionary:
	return {"kind": "hash", "password": password, "key": _hash_key(password)}


func verify_job(password: String, encoded: String) -> Dictionary:
	return {"kind": "verify", "password": password, "encoded": encoded, "key": verify_key(password, encoded)}


func hash_password(password: String) -> String:
	var key := _hash_key(password)
	if precomputed.has(key):
		var done := str(precomputed[key])
		precomputed.erase(key)
		return done
	return credentials.hash_password(password)


func verify_password(password: String, encoded: String) -> bool:
	if encoded.begins_with("pbkdf2-sha256$"):
		var key := verify_key(password, encoded)
		if precomputed.has(key):
			var done := bool(precomputed[key])
			precomputed.erase(key)
			return done
		return credentials.verify(password, encoded)
	if encoded.contains(":"):
		var salt := encoded.get_slice(":", 0)
		return encoded == salt + ":" + (salt + password).sha256_text()
	# One-time compatibility for accounts created by the prototype. Successful login
	# is upgraded to a salted hash immediately.
	return encoded == password.sha256_text()


## Runs on a worker thread. Uses its own crypto object and writes only its own slot.
func run_job(job: Dictionary, results: Array, slot: int) -> void:
	var worker_crypto := CryptoType.new()
	worker_crypto.iterations = rounds
	if str(job.kind) == "hash":
		results[slot] = worker_crypto.hash_password(str(job.password))
	else:
		results[slot] = worker_crypto.verify(str(job.password), str(job.encoded))

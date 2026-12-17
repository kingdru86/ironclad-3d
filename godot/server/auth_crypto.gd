extends RefCounted

## Versioned password format; PBKDF2-HMAC-SHA256, OWASP work factor.
const ITERATIONS := 600000
var crypto := Crypto.new()

func token() -> String:
	return crypto.generate_random_bytes(32).hex_encode()

func hash_password(password:String) -> String:
	var salt := crypto.generate_random_bytes(16)
	return "pbkdf2-sha256$%d$%s$%s" % [ITERATIONS, salt.hex_encode(), _derive(password, salt, ITERATIONS).hex_encode()]

func verify(password:String, encoded:String) -> bool:
	# HMAC refuses an empty key and logs an error on every one of the 600,000 rounds.
	# Stored passwords are 8-128 characters, so anything outside that can never match.
	if password.is_empty() or password.length() > 128: return false
	if not encoded.begins_with("pbkdf2-sha256$"): return false
	var parts := encoded.split("$")
	if parts.size()!=4 or not parts[1].is_valid_int(): return false
	var iterations := int(parts[1])
	if iterations < ITERATIONS or iterations > 1000000: return false
	return crypto.constant_time_compare(_derive(password,parts[2].hex_decode(),iterations), parts[3].hex_decode())

func _derive(password:String, salt:PackedByteArray, iterations:int) -> PackedByteArray:
	var key := password.to_utf8_buffer()
	if key.is_empty(): return PackedByteArray()
	var block := salt.duplicate()
	block.append_array(PackedByteArray([0,0,0,1]))
	var value := crypto.hmac_digest(HashingContext.HASH_SHA256,key,block)
	var output := value.duplicate()
	for _i in range(1,iterations):
		value=crypto.hmac_digest(HashingContext.HASH_SHA256,key,value)
		for index in output.size(): output[index]=output[index]^value[index]
	return output

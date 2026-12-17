extends RefCounted
## Semantic version parsing and constraint matching.
##
## Versions are "major.minor.patch" (no pre-release tags).
## Constraints: "*", "1.2.3", ">=1.2.0", ">1.0.0", "<=2.0.0", "<2.0.0",
## "^1.2.0" (same major), "~1.2.0" (same major and minor), and
## comma-joined combinations such as ">=1.0.0,<2.0.0" (all must hold).


## Returns [major, minor, patch], or an empty array when `text` is invalid.
static func parse(text: Variant) -> Array:
	if typeof(text) != TYPE_STRING:
		return []
	var parts: PackedStringArray = String(text).split(".")
	if parts.size() != 3:
		return []
	var numbers: Array = []
	for part in parts:
		if part.is_empty() or not part.is_valid_int() or part.length() > 6:
			return []
		numbers.append(int(part))
	return numbers


static func is_valid(text: Variant) -> bool:
	return not parse(text).is_empty()


## Returns -1, 0 or 1. Both arguments must be valid versions.
static func compare(a: String, b: String) -> int:
	var left: Array = parse(a)
	var right: Array = parse(b)
	for index in 3:
		if left[index] < right[index]:
			return -1
		if left[index] > right[index]:
			return 1
	return 0


static func is_valid_constraint(constraint: Variant) -> bool:
	if typeof(constraint) != TYPE_STRING:
		return false
	for clause in String(constraint).split(","):
		if not _parse_clause(clause.strip_edges()).has("op"):
			return false
	return true


## True when `version` satisfies every clause of `constraint`.
static func satisfies(version: String, constraint: String) -> bool:
	if not is_valid(version) or not is_valid_constraint(constraint):
		return false
	for clause in constraint.split(","):
		var parsed: Dictionary = _parse_clause(clause.strip_edges())
		if not _clause_holds(version, parsed):
			return false
	return true


static func _parse_clause(clause: String) -> Dictionary:
	if clause == "*":
		return {"op": "*", "version": ""}
	for op in [">=", "<=", ">", "<", "^", "~"]:
		if clause.begins_with(op):
			var rest: String = clause.substr(op.length()).strip_edges()
			return {"op": op, "version": rest} if is_valid(rest) else {}
	return {"op": "=", "version": clause} if is_valid(clause) else {}


static func _clause_holds(version: String, clause: Dictionary) -> bool:
	var op: String = clause["op"]
	var target: String = clause["version"]
	if op == "*":
		return true
	var order: int = compare(version, target)
	match op:
		"=":
			return order == 0
		">=":
			return order >= 0
		">":
			return order > 0
		"<=":
			return order <= 0
		"<":
			return order < 0
		"^":
			return order >= 0 and parse(version)[0] == parse(target)[0]
		"~":
			var have: Array = parse(version)
			var want: Array = parse(target)
			return order >= 0 and have[0] == want[0] and have[1] == want[1]
	return false

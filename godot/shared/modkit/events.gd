extends RefCounted
## Topic based publish/subscribe bus with per-owner cleanup.
##
## Topics are dotted lowercase names ("friends.request_sent"). A subscription
## pattern is an exact topic, a prefix wildcard ("friends.*") or "*".
## Handlers are called synchronously, in subscription order. A handler whose
## target object has been freed is dropped silently, so one broken module
## cannot stop delivery to the others.

var _subscriptions: Array = []


## Subscribes `handler` for `pattern`. `owner` is the module id used by
## unsubscribe_owner() when the module is disabled or removed.
func subscribe(owner: String, pattern: String, handler: Callable) -> bool:
	if owner.is_empty() or not _valid_pattern(pattern) or not handler.is_valid():
		return false
	_subscriptions.append({"owner": owner, "pattern": pattern, "handler": handler})
	return true


func unsubscribe_owner(owner: String) -> int:
	var before: int = _subscriptions.size()
	_subscriptions = _subscriptions.filter(func(entry: Dictionary) -> bool: return entry["owner"] != owner)
	return before - _subscriptions.size()


## Delivers `payload` to every matching handler and returns how many ran.
func publish(topic: String, payload: Dictionary = {}) -> int:
	if not _valid_topic(topic):
		return 0
	var delivered: int = 0
	var snapshot: Array = _subscriptions.duplicate()
	for entry in snapshot:
		if not _matches(entry["pattern"], topic):
			continue
		var handler: Callable = entry["handler"]
		if not handler.is_valid():
			_subscriptions.erase(entry)
			continue
		handler.call(topic, payload.duplicate(true))
		delivered += 1
	return delivered


func subscriber_count(owner: String = "") -> int:
	if owner.is_empty():
		return _subscriptions.size()
	return _subscriptions.filter(func(entry: Dictionary) -> bool: return entry["owner"] == owner).size()


func _matches(pattern: String, topic: String) -> bool:
	if pattern == "*":
		return true
	if pattern.ends_with(".*"):
		return topic.begins_with(pattern.trim_suffix("*"))
	return pattern == topic


func _valid_topic(topic: String) -> bool:
	return not topic.is_empty() and topic.length() <= 96 and topic.to_lower() == topic and not topic.contains("*")


func _valid_pattern(pattern: String) -> bool:
	if pattern == "*":
		return true
	return _valid_topic(pattern.trim_suffix(".*")) if pattern.ends_with(".*") else _valid_topic(pattern)

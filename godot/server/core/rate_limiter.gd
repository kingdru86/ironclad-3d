extends RefCounted
## Fixed-window abuse counters, keyed by bucket name. Bounded and pruned.

const MAX_BUCKETS := 5000
const PRUNE_BATCH := 1000

var buckets: Dictionary = {}


## Returns false when the bucket is over its limit. With consume=false it only
## asks whether a request would be allowed.
func allow(bucket: String, limit: int, window: int, consume := true) -> bool:
	var now := Time.get_unix_time_from_system()
	var entry: Dictionary = buckets.get(bucket, {"count": 0, "reset": now + window})
	if now >= float(entry.reset):
		entry = {"count": 0, "reset": now + window}
	if int(entry.count) >= limit:
		buckets[bucket] = entry
		return false
	if consume:
		entry.count = int(entry.count) + 1
		buckets[bucket] = entry
		if buckets.size() > MAX_BUCKETS:
			_prune(now)
	return true


## Clears one bucket, for example after a successful login.
func forget(bucket: String) -> void:
	buckets.erase(bucket)


func _prune(now: float) -> void:
	for key in buckets.keys():
		if now >= float(buckets[key].reset):
			buckets.erase(key)
	if buckets.size() > MAX_BUCKETS:
		var keys: Array = buckets.keys()
		keys.sort_custom(func(a, b): return float(buckets[a].reset) < float(buckets[b].reset))
		for index in range(0, PRUNE_BATCH):
			buckets.erase(keys[index])

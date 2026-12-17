extends RefCounted
## The small, stable surface of the core that optional modules may use.
## Registered in the service registry as "core.api". Modules get answers, never
## the account table itself, so a module cannot read or edit data it was not given.

var _ctx


func _init(context) -> void:
	_ctx = context


## Whether `viewer` may see the full profile of `target` (both account names).
func can_view_profile(target: String, viewer: String) -> bool:
	return _ctx.profiles.can_view(target, viewer)


func are_friends(first: String, second: String) -> bool:
	return _ctx.friends.are_friends(first, second)


## True when either account has blocked the other. Modules must honor this.
func is_blocked(first: String, second: String) -> bool:
	return _ctx.friends.is_blocked_between(first, second)


## True when the account exists. Use before storing anything keyed by a username.
func account_exists(username: String) -> bool:
	return _ctx.store.accounts.has(username)


## Abuse limiter shared with the core: false when `bucket` is over its limit.
func rate_allow(bucket: String, limit: int, window: int) -> bool:
	return _ctx.rates.allow("module:" + bucket, limit, window)


## Announces something that happened in the core. Topics are namespaced, for
## example "account.registered". Payloads carry public identifiers only.
func announce(topic: String, payload: Dictionary) -> int:
	return _ctx.modules.host.events.publish(topic, payload)

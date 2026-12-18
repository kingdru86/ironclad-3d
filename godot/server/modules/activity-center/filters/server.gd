extends RefCounted
## Activity part "feed filters": narrows GET /v1/activity/feed?filter=... beyond "all".
##   friends   posts by the viewer's friends
##   games     game milestones only (not player posts or announcements)
##   posts     player posts only
## Any other name is refused (400) while this part is on. Without this part every filter is
## ignored and the whole feed is returned.

const ID := "activity-filters"

var _feed


## Joins the activity feed. Does nothing when the activity center is off.
func module_start(context: Dictionary) -> Variant:
	_feed = context["services"].get_service("activity.feed")
	if _feed != null:
		_feed.register_part(ID, self)
	return true


func module_stop(_context: Dictionary) -> void:
	if _feed != null:
		_feed.unregister_part(ID)
	_feed = null


## The filters this part offers: name -> keep(item, context).
func activity_filters() -> Dictionary:
	return {
		"friends": func(item: Dictionary, context: Dictionary) -> bool: return item.author in context.friends,
		"games": func(item: Dictionary, _context: Dictionary) -> bool: return item.kind not in ["post", "announcement"],
		"posts": func(item: Dictionary, _context: Dictionary) -> bool: return item.kind == "post",
	}

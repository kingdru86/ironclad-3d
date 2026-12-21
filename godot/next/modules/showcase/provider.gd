extends RefCounted
## Client side of the Character Showcase: supplies "profile.showcase", which the profile pages
## show under the pictures. On your own profile it is an editor; on another player's profile it
## is a read-only card (or nothing when they have no visible showcase).
## Without this module, or without the server module, profiles simply have no showcase.

const ShowcasePage = preload("res://modules/showcase/showcase_page.gd")


## Registers the profile slot "profile.showcase".
func module_enable(manager) -> bool:
	return manager.register_ui("showcase", "profile.showcase", build_page)


## The module manager removes the slot itself; there is nothing else to undo.
func module_disable(_manager) -> bool:
	return true


## Builds the card. `showcase_user` in the context names the player being viewed (empty for
## your own profile).
func build_page(context: Dictionary):
	var page = ShowcasePage.new()
	page.start(context, "/v1/showcase/")
	page.show_for(str(context.get("showcase_user", "")))
	return page

extends RefCounted
## Client side of the game library and collections: supplies the Collections page of the
## community dashboard. Without this module, or without the server module, the button shows
## a short notice.

const LibraryPage = preload("res://modules/library/library_page.gd")


## Registers the dashboard page slot "page.library".
func module_enable(manager) -> bool:
	return manager.register_ui("library", "page.library", build_page)


## The module manager removes the slot itself; there is nothing else to undo.
func module_disable(_manager) -> bool:
	return true


## Builds the page for the dashboard context.
func build_page(context: Dictionary):
	var page = LibraryPage.new()
	page.start(context, "/v1/library/")
	page.refresh()
	return page

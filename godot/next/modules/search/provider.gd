extends RefCounted
## Community search (client): the SEARCH page (UI slot "page.search") opened from the ⌕ button.
## One box finds players (exact name or User ID), guilds, groups and events; the server decides
## what each player may see.

const SearchPage := preload("res://modules/search/search_page.gd")


func module_enable(manager) -> bool:
	return manager.register_ui("search", "page.search", build_page)


func module_disable(_manager) -> bool:
	return true


func build_page(context: Dictionary) -> Control:
	var page := SearchPage.new()
	page.name = "SearchPage"
	page.context = context
	page.start(context, "/v1/search/")
	return page

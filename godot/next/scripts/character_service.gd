class_name CharacterService
extends RefCounted
## The active character (name, class, level, world) and creating or choosing one.

var active_character := {"name":"Survivor-01", "class":"Warrior", "level":1, "world":"eternal"}

func create_character(name: String, class_id: String) -> Dictionary:
	active_character={"name":name,"class":class_id,"level":1,"world":"eternal"}
	return active_character

func select_character(character: Dictionary) -> void:
	active_character=character.duplicate(true)

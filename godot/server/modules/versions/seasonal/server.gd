extends "res://modules/versions/part.gd"
## Seasonal: long seasons at normal rates. At a season's end its characters move to Eternal and the
## island's generated maps get new layouts (the map listens for the round's end).


func get_version() -> String:
	return "Seasonal"

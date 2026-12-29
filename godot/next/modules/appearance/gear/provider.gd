extends "res://modules/appearance/part.gd"
## Worn armour and held items. A piece's model is found by name:
##   res://modules/appearance/gear/models/<style>_<piece>.glb, or ..._<piece>_male.glb and _female.glb
## where <style> comes from the item's model number and <piece> from its slot, for example
## plate01_chest.glb. Dropping a file in is all it takes. A piece with no model yet shows the plain
## body there, and a style with no file for a piece borrows the first style's.
## Uncommon and better gear has its gold trim in the rarity's colour.

## Item model number -> style. Drops use 0-2 (plate, leather, cloth); 3-8 are townsfolk clothes
## (apron, dress, robe, vest, straw hat, soft cap) for looks the server gives, such as villagers.
## Plate, leather and cloth also come in later styles: a worn piece [model, rarity, style] with
## style 1-7 is <family>02 .. <family>08 (leather05_chest.glb), falling back to the first style.
const STYLES := ["plate01", "leather01", "cloth01", "apron01", "dress01", "robe01", "vest01", "hat01", "cap01"]
## The families that have later styles, and how many styles each has in all.
const FAMILIES := 3
const FAMILY_STYLES := 8
const PIECES := {"head": "head", "shoulders": "shoulders", "chassis": "chest", "arms": "arms", "hands": "hands", "legs": "legs", "drive": "boots"}
const MODEL := "res://modules/appearance/gear/models/%s_%s%s.glb"
## The flat gold the trim is painted in, and what it becomes by rarity (Common keeps it).
const TRIM := Color("fec639")
const RARITY_TRIM := [null, "a3eb91", "66b6ff", "ff5358", "da7cff"]
## Held kind -> model. Kinds that are not here have no model yet, so that hand is empty.
const BLADE := "res://modules/items/models/sword.glb"
const HELD := {"sword": BLADE, "axe": BLADE, "mace": BLADE, "dagger": BLADE, "rapier": BLADE, "claw": BLADE,
	"greatsword": BLADE, "greataxe": BLADE, "warhammer": BLADE, "glaive": BLADE}
## A kind's own model (items/models/<kind>.glb) once it exists; otherwise HELD's stand-in.
const MODELS := "res://modules/items/models/%s.glb"
## Kinds held standing up (actor-motion's "upright" grip), the same list as the items module's.
const UPRIGHT_KINDS := ["crossbow", "quiver"]
## Kinds with their own grip (float, float_read, stand, two_hand), the same map as the items module's.
const KIND_GRIPS := {"orb": "float", "tome": "float_read", "bow": "stand", "staff": "two_hand", "glaive": "two_hand"}
## Kinds that may have their own floating model (<kind>_float.glb: a bare orb, an open tome).
const FLOAT_KINDS := ["orb", "tome"]


func part_id() -> String:
	return "appearance-gear"


func dress(look: Dictionary, recipe: Dictionary) -> void:
	var gear: Dictionary = look["gear"] if look.get("gear") is Dictionary else {}
	for slot: String in PIECES:
		var worn: Variant = gear.get(slot)
		if not worn is Array or worn.size() < 2:
			continue
		var style := int(worn[2]) if worn.size() > 2 else 0
		var path := model_for(PIECES[slot], int(worn[0]), recipe["body"], style)
		if path.is_empty():
			continue
		recipe["pieces"].append({"path": path, "swaps": trim(int(worn[1]))})
		# A helm goes over the hair but leaves the face.
		recipe["hide"].append("hair" if slot == "head" else slot)


## What the actor holds in each hand (nothing once they are gone).
func shown(key: String, look: Dictionary) -> void:
	var hold: Dictionary = look["hold"] if look.get("hold") is Dictionary else {}
	for hand: Array in [["right", "main"], ["left", "off"]]:
		var kind := str(hold.get(hand[1], ""))
		_looks.publish("actor.hold", {"key": key, "hand": hand[0], "model": _model_of(kind), "grip": grip_for(kind)})


## How a held kind is gripped: "upright", a float grip, or "" (like a sword).
static func grip_for(kind: String) -> String:
	return "upright" if UPRIGHT_KINDS.has(kind) else str(KIND_GRIPS.get(kind, ""))


static func model_for(piece: String, model: int, body: String, style := 0) -> String:
	var first: String = STYLES[clampi(model, 0, STYLES.size() - 1)]
	var tries: Array = [first, STYLES[0]]
	if model >= 0 and model < FAMILIES and style > 0:
		tries.push_front(first.trim_suffix("01") + "%02d" % (clampi(style, 1, FAMILY_STYLES - 1) + 1))
	for style_name: String in tries:
		for path: String in [MODEL % [style_name, piece, "_" + body], MODEL % [style_name, piece, ""]]:
			if ResourceLoader.exists(path):
				return path
	return ""


static func trim(rarity: int) -> Dictionary:
	var color: Variant = RARITY_TRIM[clampi(rarity, 0, RARITY_TRIM.size() - 1)]
	return {} if color == null else {TRIM: Color(color)}


## What a hand holds for `kind`: its own model when there is one, else the stand-in ("" for none).
static func _model_of(kind: String) -> String:
	# Floating foci use their own floating model once there is one (a bare orb, an open tome).
	for own: String in [MODELS % (kind + "_float"), MODELS % kind] if FLOAT_KINDS.has(kind) else [MODELS % kind]:
		if not kind.is_empty() and ResourceLoader.exists(own):
			return own
	return str(HELD.get(kind, ""))


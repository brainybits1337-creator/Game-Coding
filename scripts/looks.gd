class_name Looks
## What a worker can look like. A look only holds numbers, so it can be saved and sent to the other player.

const HAIR := ["", "short", "side", "neat", "curls", "afro", "bob", "fringe", "long", "ponytail", "braid"]
const BEARDS := ["", "stubble", "moustache", "goatee", "full"]
const HATS := ["", "helmet", "cap", "beanie", "felt_hat"]
const TOPS := ["shirt", "sweater", "checked", "jacket"]
const TROUSERS := ["jeans", "work_trousers", "dungarees"]
const SHOES := ["boots", "leather_shoes", "sneakers"]
const HAIR_COLORS: Array[Color] = [
	Color(0.13, 0.11, 0.1), Color(0.25, 0.18, 0.13), Color(0.38, 0.27, 0.19), Color(0.5, 0.29, 0.17),
	Color(0.66, 0.53, 0.36), Color(0.8, 0.73, 0.58), Color(0.52, 0.52, 0.52), Color(0.82, 0.82, 0.81)]
const COLORS: Array[Color] = [
	Color(0.18, 0.18, 0.2), Color(0.46, 0.47, 0.48), Color(0.8, 0.78, 0.72), Color(0.53, 0.19, 0.16),
	Color(0.74, 0.4, 0.17), Color(0.76, 0.6, 0.23), Color(0.29, 0.38, 0.24), Color(0.18, 0.37, 0.4),
	Color(0.21, 0.3, 0.46), Color(0.37, 0.46, 0.57), Color(0.41, 0.31, 0.22), Color(0.64, 0.56, 0.43)]
const VESTS: Array[Color] = [Color(0.95, 0.42, 0.12), Color(0.8, 0.9, 0.2)]
const GLOVES: Array[Color] = [Color(0.62, 0.48, 0.31), Color(0.5, 0.51, 0.52), Color(0.82, 0.45, 0.15), Color(0.24, 0.36, 0.55)]
## Skin colours: which texture, and what it is multiplied with.
const SKIN := [
	[0, Color(1.0, 0.97, 0.95)], [0, Color(0.96, 0.87, 0.79)], [0, Color(0.85, 0.7, 0.58)],
	[1, Color(1.5, 1.4, 1.32)], [1, Color(1.12, 1.06, 1.02)], [1, Color(0.78, 0.74, 0.74)]]
const SIZES := [0.93, 0.965, 1.0, 1.035, 1.07]

## Every choice with the number of its options.
const CHOICES := {
	"body": 2, "face": 6, "build": 4, "size": 5, "age": 3, "skin": 6, "eyes": 6,
	"hair": 11, "hair_color": 8, "brows": 3, "beard": 5, "hat": 5, "hat_color": 12,
	"top": 4, "top_color": 12, "trousers": 3, "trousers_color": 12, "vest": 3, "gloves": 5, "shoes": 3,
}
const START := {
	"body": 0, "face": 0, "build": 1, "size": 2, "age": 0, "skin": 0, "eyes": 0,
	"hair": 1, "hair_color": 2, "brows": 0, "beard": 0, "hat": 1, "hat_color": 5,
	"top": 2, "top_color": 3, "trousers": 0, "trousers_color": 9, "vest": 0, "gloves": 1, "shoes": 0,
}


## Fills in what is missing and drops what does not exist, because looks also arrive from other computers.
static func repair(look: Dictionary) -> Dictionary:
	var whole := {}
	for key: String in CHOICES:
		var value: Variant = look.get(key, START[key])
		whole[key] = clampi(value, 0, CHOICES[key] - 1) if value is int else START[key]
	return whole


static func random() -> Dictionary:
	var look := {}
	for key: String in CHOICES:
		look[key] = randi() % CHOICES[key]
	# Not everybody wears everything at once.
	if look.body == 1 or randf() < 0.4:
		look.beard = 0
	for key: String in ["vest", "hat", "gloves"]:
		if randf() < 0.35:
			look[key] = 0
	return look

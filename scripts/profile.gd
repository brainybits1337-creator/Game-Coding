class_name Profile
## Who is playing at this computer: a name, the looks of the own worker and a number that nobody else has.

static var path := "user://profile.cfg"

static var id := ""
static var name := ""
static var look := {}

static var _loaded := false


static func load_once() -> void:
	if _loaded:
		return
	_loaded = true
	var file := ConfigFile.new()
	file.load(path)
	id = str(file.get_value("worker", "id", ""))
	name = tidy(str(file.get_value("worker", "name", "")))
	var saved: Variant = file.get_value("worker", "look", {})
	look = Looks.repair(saved if saved is Dictionary else {})
	if id == "":
		id = Crypto.new().generate_random_bytes(8).hex_encode()
		save()


## False until somebody has dressed the worker for the first time.
static func is_new() -> bool:
	load_once()
	return name == ""


static func save() -> void:
	var file := ConfigFile.new()
	file.set_value("worker", "id", id)
	file.set_value("worker", "name", name)
	file.set_value("worker", "look", look)
	file.save(path)


## Names appear on the other player's screen too, so they stay short and simple.
static func tidy(text: String) -> String:
	return text.strip_escapes().strip_edges().left(16)

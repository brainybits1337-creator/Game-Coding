class_name Album
## Remembers which special finds were ever discovered, across all games.

static var path := "user://album.cfg"

static var _found := {}
static var _loaded := false


static func has(key: String) -> bool:
	_load()
	return _found.has(key)


static func count() -> int:
	_load()
	return _found.size()


## Returns true if the find is new.
static func add(key: String) -> bool:
	if has(key):
		return false
	_found[key] = true
	var file := ConfigFile.new()
	file.set_value("album", "found", _found.keys())
	file.save(path)
	return true


static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	var file := ConfigFile.new()
	if file.load(path) == OK:
		for key: String in file.get_value("album", "found", []):
			if Find.TYPES.has(key):
				_found[key] = true

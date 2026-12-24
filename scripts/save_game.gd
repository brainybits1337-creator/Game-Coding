class_name SaveGame
## Keeps games in a few slots. Every file starts with a short summary for the menu, the world follows.

const SLOTS := 3
const MAGIC := "SCHROTT!"
## Files of another version are ignored.
const VERSION := 1
## No honest world is bigger than this, not even without compression.
const LIMIT := 64 * 1024 * 1024

static var folder := "user://saves"


## What the menu shows about a slot. Empty when there is nothing to continue.
static func summary(slot: int) -> Dictionary:
	return _read_summary(FileAccess.open(_path(slot), FileAccess.READ))


static func read(slot: int) -> Dictionary:
	var file := FileAccess.open(_path(slot), FileAccess.READ)
	if _read_summary(file).is_empty():
		return {}
	return unpack(file.get_buffer(file.get_length() - file.get_position()))


static func write(slot: int, about: Dictionary, world: Dictionary) -> bool:
	DirAccess.make_dir_recursive_absolute(folder)
	# The old file stays until the new one is complete, so that a crash never destroys a game.
	var fresh := _path(slot) + ".new"
	var file := FileAccess.open(fresh, FileAccess.WRITE)
	if file == null:
		return false
	var head := about.duplicate()
	head.version = VERSION
	head.date = Time.get_unix_time_from_system()
	file.store_buffer(MAGIC.to_ascii_buffer())
	file.store_var(head)
	file.store_buffer(pack(world))
	var complete := file.get_error() == OK
	file.close()
	return complete and DirAccess.rename_absolute(fresh, _path(slot)) == OK


static func erase(slot: int) -> void:
	DirAccess.remove_absolute(_path(slot))


## The slot that was played last, or 0 without any saved game.
static func latest() -> int:
	var best := 0
	var date := 0.0
	for slot in range(1, SLOTS + 1):
		var about := summary(slot)
		if not about.is_empty() and about.date > date:
			best = slot
			date = about.date
	return best


## The first empty slot, or 0 when all are in use.
static func free_slot() -> int:
	for slot in range(1, SLOTS + 1):
		if summary(slot).is_empty():
			return slot
	return 0


## Also used to send the world to a second player.
static func pack(world: Dictionary) -> PackedByteArray:
	var plain := var_to_bytes(world)
	var packed := PackedByteArray()
	packed.resize(4)
	packed.encode_u32(0, plain.size())
	packed.append_array(plain.compress(FileAccess.COMPRESSION_ZSTD))
	return packed


static func unpack(packed: PackedByteArray) -> Dictionary:
	if packed.size() < 5 or packed.decode_u32(0) > LIMIT:
		return {}
	var plain := packed.slice(4).decompress(packed.decode_u32(0), FileAccess.COMPRESSION_ZSTD)
	var world: Variant = null if plain.is_empty() else bytes_to_var(plain)
	return world if world is Dictionary else {}


static func _read_summary(file: FileAccess) -> Dictionary:
	if file == null or file.get_buffer(MAGIC.length()) != MAGIC.to_ascii_buffer():
		return {}
	var about: Variant = file.get_var()
	return about if about is Dictionary and about.get("version") == VERSION else {}


static func _path(slot: int) -> String:
	return folder.path_join("game_%d.save" % slot)

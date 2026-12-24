class_name Wares
## Models of everything the shop sells, in their real size. Used on the shelves and as pictures in the menu.

const MODELS := {
	"UP_CLAW": "claw",
	"UP_GRINDER": "grinder",
	"UP_MAGNET": "magnet",
	"UP_VACUUM": "vacuum",
	"UP_LAMP": "helmet",
	"UP_DETECTOR": "detector",
	"UP_PACK": "backpack",
	"UP_DRILL": "drill_diamond",
}


static func create(key: String) -> Node3D:
	return Machine.create_model() if key == "UP_MACHINE" else Junk.model(MODELS[key])

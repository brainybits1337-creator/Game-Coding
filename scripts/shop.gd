class_name Shop
## Prices and effects of everything for sale. Texts live in locale/texts.csv.

const ITEMS := {
	"UP_CLAW": {"prices": [50]},
	"UP_GRINDER": {"prices": [150, 400, 1000]},
	"UP_MAGNET": {"prices": [40, 120, 300, 700, 1500]},
	"UP_VACUUM": {"prices": [90, 220, 500, 1000, 2000]},
	"UP_LAMP": {"prices": [80]},
	"UP_DETECTOR": {"prices": [100, 350]},
	"UP_PACK": {"prices": [60, 180, 400]},
	"UP_MACHINE": {"prices": [700], "needs": "UP_GRINDER"},
	"UP_DRILL": {"prices": [1600], "needs": "UP_MACHINE"},
}

## What Kurt pays for a kilo of loose scrap from each layer.
const SCRAP_PRICES := [0.05, 0.08, 0.14, 0.25]


## The price of the next level, or -1 when it cannot be bought (any more).
static func price(key: String, owned: Dictionary) -> int:
	if is_sold_out(key, owned) or is_locked(key, owned):
		return -1
	return ITEMS[key].prices[owned.get(key, 0)]


static func is_sold_out(key: String, owned: Dictionary) -> bool:
	return owned.get(key, 0) >= ITEMS[key].prices.size()


static func is_locked(key: String, owned: Dictionary) -> bool:
	return ITEMS[key].has("needs") and not owned.has(ITEMS[key].needs)


static func scrap_value(layer: int, kilos: float) -> int:
	return roundi(SCRAP_PRICES[layer] * kilos)


## What a load of finds and scrap is worth.
static func load_value(finds: Array, scrap: Array) -> int:
	var sum := 0
	for key: String in finds:
		sum += Find.TYPES[key].value
	for layer in scrap.size():
		sum += scrap_value(layer, scrap[layer])
	return sum


static func capacity(owned: Dictionary) -> int:
	return 8 + 6 * owned.get("UP_PACK", 0) + 20 * owned.get("UP_MACHINE", 0)


static func scrap_capacity(owned: Dictionary) -> float:
	return 400.0 + 600.0 * owned.get("UP_PACK", 0) + 4800.0 * owned.get("UP_MACHINE", 0)


static func detector_range(owned: Dictionary) -> float:
	return [7.0, 11.0, 16.0][owned.get("UP_DETECTOR", 0)]


## The model of the best tool for the hands.
static func tool_name(owned: Dictionary) -> String:
	return "grinder" if owned.has("UP_GRINDER") else "claw" if owned.has("UP_CLAW") else "crowbar"


static func hand_tool(owned: Dictionary) -> Dictionary:
	var level: int = owned.get("UP_GRINDER", 0)
	if level > 0:
		return {"power": 1, "radius": [1.15, 1.3, 1.45][level - 1], "delay": [0.16, 0.14, 0.12][level - 1]}
	return {"power": 0, "radius": 1.05 if owned.has("UP_CLAW") else 0.8, "delay": 0.36}


## Metres from which loose scrap comes on its own. Without a magnet you have to walk over it.
static func magnet_range(owned: Dictionary) -> float:
	return [1.7, 3.2, 4.4, 5.8, 7.4, 9.5][owned.get("UP_MAGNET", 0)]


## Metres that the vacuum reaches ahead, 0 without one.
static func vacuum_range(owned: Dictionary) -> float:
	return [0.0, 6.0, 8.0, 10.5, 13.5, 17.0][owned.get("UP_VACUUM", 0)]


static func pull_speed(owned: Dictionary) -> float:
	return 8.0 + 1.2 * owned.get("UP_MAGNET", 0) + 1.6 * owned.get("UP_VACUUM", 0)


static func drill_power(owned: Dictionary) -> int:
	return 3 if owned.has("UP_DRILL") else 2

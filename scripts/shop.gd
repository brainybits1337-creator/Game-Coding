class_name Shop
## Prices and effects of everything for sale. Texts live in locale/texts.csv.

const ITEMS := {
	"UP_SHOVEL": {"prices": [50]},
	"UP_HAMMER": {"prices": [150]},
	"UP_PACK": {"prices": [60, 180, 400]},
	"UP_LAMP": {"prices": [80]},
	"UP_DETECTOR": {"prices": [100, 350]},
	"UP_MACHINE": {"prices": [700], "needs": "UP_HAMMER"},
	"UP_DRILL": {"prices": [1600], "needs": "UP_MACHINE"},
}


## The price of the next level, or -1 when it cannot be bought (any more).
static func price(key: String, owned: Dictionary) -> int:
	var item: Dictionary = ITEMS[key]
	var level: int = owned.get(key, 0)
	if level >= item.prices.size() or (item.has("needs") and not owned.has(item.needs)):
		return -1
	return item.prices[level]


static func is_sold_out(key: String, owned: Dictionary) -> bool:
	return owned.get(key, 0) >= ITEMS[key].prices.size()


static func capacity(owned: Dictionary) -> int:
	return 8 + 6 * owned.get("UP_PACK", 0) + 20 * owned.get("UP_MACHINE", 0)


static func detector_range(owned: Dictionary) -> float:
	return [7.0, 11.0, 16.0][owned.get("UP_DETECTOR", 0)]


static func hand_tool(owned: Dictionary) -> Dictionary:
	if owned.has("UP_HAMMER"):
		return {"power": 1, "radius": 1.15, "delay": 0.16}
	return {"power": 0, "radius": 1.05 if owned.has("UP_SHOVEL") else 0.8, "delay": 0.36}


static func drill_power(owned: Dictionary) -> int:
	return 3 if owned.has("UP_DRILL") else 2

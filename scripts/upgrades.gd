class_name Upgrades
## All upgrades. Texts live in locale/texts.csv under the same key.

const LIMITS := {
	"UP_DAMAGE": 8, "UP_RATE": 6, "UP_THRIFT": 4, "UP_MAX": 6, "UP_SPEED": 4,
	"UP_MULTI": 4, "UP_PIERCE": 3, "UP_MAGNET": 3, "UP_DASH": 5,
}


static func pick(taken: Dictionary, count: int) -> Array[String]:
	var open: Array[String] = []
	for key: String in LIMITS:
		if taken.get(key, 0) < LIMITS[key]:
			open.append(key)
	open.shuffle()
	return open.slice(0, count)


static func apply(key: String, player: Player) -> void:
	match key:
		"UP_DAMAGE": player.damage *= 1.35
		"UP_RATE": player.fire_delay /= 1.2
		"UP_THRIFT": player.shot_cost *= 0.75
		"UP_MAX":
			player.max_light += 25.0
			player.feed(25.0)
		"UP_SPEED": player.speed *= 1.12
		"UP_MULTI": player.shots += 1
		"UP_PIERCE": player.pierce += 1
		"UP_MAGNET": player.magnet *= 1.6
		"UP_DASH": player.dash_damage += 3.0

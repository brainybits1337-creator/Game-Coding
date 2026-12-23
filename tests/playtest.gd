extends Node
## Plays the game from the first shovel to the final treasure without input devices.
## godot --headless --fixed-fps 60 res://tests/playtest.tscn [-- --shots=folder]

const GameScene := preload("res://scenes/game.tscn")

var game: Game
var _failures := 0
var _folder := ""
var _slowest := 0
var _walk := {"move": Vector2.ZERO, "jump": false, "dig": false}
var _drive := {"drive": 0.0, "drill": false}


func _ready() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--shots="):
			_folder = argument.trim_prefix("--shots=")
	# Drawing only the captured frames keeps software rendering fast enough.
	RenderingServer.render_loop_enabled = false
	seed(3)
	game = GameScene.instantiate()
	add_child(game)
	await _frames(5)
	await _capture("1_title")
	_check_texts()
	_check_economy()
	game.start()
	game.player.pilot = func() -> Dictionary: return _walk
	await _shovel()
	await _hammer()
	await _machine()
	await _finish()
	print("slowest chunk rebuild: %.1f ms" % (_slowest / 1000.0))
	print("PLAYTEST %s" % ("OK" if _failures == 0 else "FAILED (%d)" % _failures))
	get_tree().quit(1 if _failures else 0)


func _check_texts() -> void:
	for key: String in Shop.ITEMS:
		_expect(tr(key) != key and tr(key + "_D") != key + "_D", "text for " + key)
	for key: String in Find.TYPES:
		_expect(tr(key) != key, "text for " + key)


## Every layer has to pay for the tool that opens the next one, with room to spare.
func _check_economy() -> void:
	var worth := [0, 0, 0, 0]
	for find in game.finds:
		if find.type != "SARCOPHAGUS":
			worth[Terrain.hardness_at(find.position)] += find.value
	print("value per layer: ", worth)
	_expect(worth[0] > 150 * 2, "soil pays for the jackhammer")
	_expect(worth[1] > 700 * 1.5, "clay pays for the vehicle")
	_expect(worth[2] > 1600 * 1.5, "rock pays for the diamond head")
	for find in game.finds:
		_expect(not game.terrain.is_open(find.position), "%s starts buried" % find.type)


func _shovel() -> void:
	await _frames(60)
	_expect(absf(game.player.position.y - 0.85) < 0.3, "player stands on the meadow (%.2f)" % game.player.position.y)
	_walk.move = Vector2(0.0, -1.0)
	await _frames(100)
	_walk.move = Vector2.ZERO
	_expect(game.player.position.z < 7.0, "player walks onto the plot (%.1f)" % game.player.position.z)
	await _capture("2_surface")
	game.view.aim(0.3, -0.7)
	_walk.dig = true
	await _frames(240)
	await _capture("3_digging")
	game.view.aim(0.3, -1.5)
	await _frames(60 * 25)
	_walk.dig = false
	_expect(game.player.position.y < -5.0, "shovel digs down (%.1f m)" % game.player.position.y)
	_expect(game.player.position.y > -9.5, "clay stops the shovel (%.1f m)" % game.player.position.y)
	await _expose("COINS")
	await _capture("4_find")
	await _grab("COINS")
	_expect("COINS" in game.carried, "coins are collected")
	game.winch_up()
	await _frames(30)
	_expect(game.player.position.y > 0.5, "winch returns to the surface")
	game.open_shop()
	_expect(game.money >= 60 and game.carried.is_empty(), "finds are sold (%d)" % game.money)
	_expect(not game.buy("UP_DRILL"), "drill head needs the vehicle")
	game.money = 5000
	await _frames(2)
	game.hud.show_shop(game.money, game.owned)
	await _capture("5_shop")


func _hammer() -> void:
	_expect(game.buy("UP_HAMMER"), "jackhammer can be bought")
	game.resume()
	game.player.position = Vector3(-6.0, 1.5, 0.0)
	game.view.aim(0.0, -1.5)
	_walk.dig = true
	await _frames(60 * 20)
	_walk.dig = false
	_expect(game.player.position.y < -14.0 and game.player.position.y > -19.5,
		"rock stops the jackhammer (%.1f m)" % game.player.position.y)
	await _capture("6_clay")
	for i in 40:
		game.carried.append("COAL")
	var before := game.finds.size()
	await _expose("SKULL")
	await _frames(5)
	_expect(game.finds.size() == before, "full backpack collects nothing")
	game.carried.clear()


func _machine() -> void:
	game.open_shop()
	_expect(game.buy("UP_MACHINE") and game.buy("UP_DRILL") and game.buy("UP_LAMP"), "vehicle can be bought")
	game.resume()
	game.winch_up()
	await _frames(60)
	game.machine.pilot = func() -> Dictionary: return _drive
	await _capture("7_vehicle")
	_expect(Terrain.hardness_at(Surroundings.SHOP) == Terrain.BEDROCK, "no digging outside the fence")
	game.player.position = Vector3(-1.5, 0.9, 10.0)
	game.view.aim(PI - 0.25, -0.02)
	await _frames(5)
	await _capture("7b_shop")
	game.enter_machine()
	game.view.aim(0.25, -0.6)
	_drive = {"drive": 1.0, "drill": true}
	await _frames(60 * 5)
	await _capture("8_drilling")
	# Drive in a spiral, as a player would, until the basalt is reached.
	for i in 60 * 45:
		game.view.aim(game.view.yaw + 0.012, -0.65)
		await get_tree().physics_frame
		if i % 60 == 0:
			game.carried.clear()
		if game.machine.position.y < -29.0:
			break
	_expect(_is_sealed(), "no holes in the tunnel walls")
	_expect(game.machine.position.y < -28.0, "vehicle drills into basalt (%.1f m)" % game.machine.position.y)
	await _capture("9_basalt")
	# Turn towards the middle of the plot, so that there is room to climb.
	var deep := game.machine.position.y
	var inwards := atan2(game.machine.position.x, game.machine.position.z)
	for i in 60 * 5:
		game.view.aim(inwards, 0.6)
		await get_tree().physics_frame
	_expect(game.machine.position.y > deep + 2.5, "vehicle climbs its own tunnel (%.1f m)" % game.machine.position.y)
	_drive = {"drive": 0.0, "drill": false}
	game.leave_machine()
	await _frames(60)
	_expect(not game.terrain.density_at(game.player.position) > 0.0, "driver gets out into open space")


## Rays from the driver have to hit something in every direction.
func _is_sealed() -> bool:
	game.terrain.rebuild(1000)
	var space := game.get_world_3d().direct_space_state
	for i in 200:
		var direction := Vector3(randfn(0.0, 1.0), -absf(randfn(0.0, 1.0)), randfn(0.0, 1.0)).normalized()
		var from := game.machine.global_position
		var query := PhysicsRayQueryParameters3D.create(from, from + direction * 60.0)
		query.exclude = [game.machine.get_rid()]
		if space.intersect_ray(query).is_empty():
			return false
	return true


func _finish() -> void:
	await _expose("SARCOPHAGUS")
	await _capture("a_sarcophagus")
	await _grab("SARCOPHAGUS")
	_expect(game.won and game.state == Game.State.PAUSED, "final treasure wins")
	await _capture("b_won")
	game.start()
	await _frames(3)
	_expect(game.money == 0 and game.owned.is_empty() and not game.won and game.machine == null, "restart resets")


## Cuts a small room next to a find, puts the player there and looks at it.
func _expose(type: String) -> void:
	for find in game.finds:
		if find.type != type:
			continue
		var side := Vector3(-signf(find.position.x + 0.01), 0.0, 0.0)
		var stand := find.position + side * 3.1
		game.terrain.dig(stand + Vector3.UP * 0.3, 1.8, 3)
		game.terrain.dig(find.position + side * 0.8, 1.35, 3)
		game.terrain.rebuild(100)
		game.player.position = stand
		game.player.velocity = Vector3.ZERO
		await _frames(30)
		var look := find.position - game.view.global_position
		game.view.aim(atan2(-look.x, -look.z), atan2(look.y, Vector2(look.x, look.z).length()))
		await _frames(3)
		return
	_expect(false, "%s exists" % type)


func _grab(type: String) -> void:
	for find in game.finds:
		if find.type == type and game.terrain.is_open(find.position) \
				and find.position.distance_to(game.player.position) < 6.0:
			game.player.position = find.position + (game.player.position - find.position) * 0.4
			break
	await _frames(3)


func _frames(count: int) -> void:
	for i in count:
		var begin := Time.get_ticks_usec()
		if not game.terrain.is_settled():
			game.terrain.rebuild(1)
			_slowest = maxi(_slowest, Time.get_ticks_usec() - begin)
		await get_tree().physics_frame


func _expect(condition: bool, what: String) -> void:
	if not condition:
		_failures += 1
		printerr("FAILED: " + what)


func _capture(title: String) -> void:
	if _folder == "":
		return
	RenderingServer.render_loop_enabled = true
	for i in 3:
		await RenderingServer.frame_post_draw
	RenderingServer.render_loop_enabled = false
	get_viewport().get_texture().get_image().save_png(_folder.path_join(title + ".png"))

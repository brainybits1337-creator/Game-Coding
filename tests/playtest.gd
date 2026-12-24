extends Node
## Plays the game from the first pull of the crowbar to the final treasure without input devices.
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
	Album.path = "user://album_test.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Album.path))
	game = GameScene.instantiate()
	add_child(game)
	await _frames(5)
	await _capture("1_title")
	_check_texts()
	_check_economy()
	_check_scrap()
	_check_quality()
	game.start()
	game.player.pilot = func() -> Dictionary: return _walk
	await _crowbar()
	await _magnet_and_vacuum()
	await _grinder()
	await _machine()
	await _album()
	await _finish()
	print("slowest chunk rebuild: %.1f ms" % (_slowest / 1000.0))
	print("PLAYTEST %s" % ("OK" if _failures == 0 else "FAILED (%d)" % _failures))
	get_tree().quit(1 if _failures else 0)


func _check_texts() -> void:
	for key: String in Shop.ITEMS:
		_expect(tr(key) != key and tr(key + "_D") != key + "_D", "text for " + key)
	for key: String in Find.TYPES:
		_expect(tr(key) != key, "text for " + key)
	for i in 4:
		_expect(tr("SCRAP_%d" % i) != "SCRAP_%d" % i, "text for scrap %d" % i)
	for key: String in ["SAY_HELLO", "SAY_SELL", "SAY_SOLD", "SAY_BOUGHT", "SAY_POOR", "SAY_LOCKED", "SAY_OWNED", "LEVEL", "NEEDS", "ALBUM", "SUM", "BUY_TITLE", "PC_TEXT", "PC_HINT"]:
		_expect(tr(key) != key, "text for " + key)


## A full bag should hold about as much value in every layer as intended.
func _check_scrap() -> void:
	for layer in 4:
		var kilos := 0.0
		for i in 2000:
			for item: Junk.Item in Junk._fill_slot(Vector3i(i, 1000 + layer, 0), Vector3.ZERO, layer):
				kilos += item.kilos
				_expect(Junk.mesh(item.kind) != null, "model for " + item.kind)
		print("kilos per slot in layer %d: %.2f" % [layer, kilos / 2000.0])
		_expect(kilos / 2000.0 > 1.4 and kilos / 2000.0 < 5.0, "scrap in layer %d has a sensible weight" % layer)


## Every layer has to pay for the tool that opens the next one, with room to spare.
func _check_economy() -> void:
	var worth := [0, 0, 0, 0]
	for find in game.finds:
		if find.type != "GOLDCAR":
			worth[Terrain.hardness_at(find.position)] += find.value
	print("value per layer: ", worth)
	_expect(worth[0] > 150 * 2, "junk pays for the grinder")
	_expect(worth[1] > 700 * 1.5, "rusty metal pays for the vehicle")
	_expect(worth[2] > 1600 * 1.5, "scrap metal pays for the diamond head")
	for find in game.finds:
		_expect(not game.terrain.is_open(find.position), "%s starts buried" % find.type)


func _crowbar() -> void:
	await _frames(60)
	_expect(absf(game.player.position.y - 0.85) < 0.3, "player stands in the yard (%.2f)" % game.player.position.y)
	_walk.move = Vector2(0.0, -1.0)
	await _frames(100)
	_walk.move = Vector2.ZERO
	_expect(game.player.position.z < 7.0, "player walks onto the heap (%.1f)" % game.player.position.z)
	await _capture("2_surface")
	game.view.aim(0.3, -0.7)
	_walk.dig = true
	await _frames(240)
	await _capture("3_digging")
	game.view.aim(0.3, -1.5)
	await _frames(60 * 25)
	_walk.dig = false
	_expect(game.scrap_kilos() > 100.0, "digging yields scrap (%.0f kg)" % game.scrap_kilos())
	_expect(game.player.position.y < -5.0, "crowbar digs down (%.1f m)" % game.player.position.y)
	_expect(game.player.position.y > -9.5, "rusty metal stops the crowbar (%.1f m)" % game.player.position.y)
	await _expose("RADIO")
	await _capture("4_find")
	await _grab("RADIO")
	_expect("RADIO" in game.carried, "radio is collected")
	game.winch_up()
	await _frames(30)
	_expect(game.player.position.y > 0.5, "winch returns to the surface")
	var worth := game.load_value()
	game.open_shop()
	_expect(game.money == 0 and worth > 65, "nothing is sold without asking")
	await _frames(60)
	_check_screen()
	await _capture("5_shop_sell")
	game.sell_all()
	_expect(game.money == worth and game.carried.is_empty() and game.scrap_kilos() == 0.0, "everything is sold (%d)" % game.money)
	_expect(not game.buy("UP_DRILL"), "drill head needs the vehicle")
	game.money = 9000
	game.hud.show_shop(game)
	await _frames(40)
	await _capture("5_shop_buy")
	game.resume()
	await _frames(40)
	var eyes := game.player.global_position + Vector3.UP * Player.EYES
	_expect(game.view.camera.global_position.distance_to(eyes) < 0.05, "camera returns to the eyes")
	_expect(not game.hud.shop.visible, "shop menu closes")


## The menu has to lie exactly on the glass of the computer.
func _check_screen() -> void:
	var computer := game._surroundings.shop.computer
	var middle := game.get_viewport().get_visible_rect().size / 2.0
	for side: Vector2 in [Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(0.5, 0.5), Vector2(-0.5, 0.5)]:
		var corner := ShopComputer.MIDDLE + Vector3(side.x * ShopComputer.SCREEN.x, -side.y * ShopComputer.SCREEN.y, 0.0)
		var pixel := game.view.camera.unproject_position(computer.to_global(corner))
		_expect(pixel.distance_to(middle + side * ShopMenu.AREA) < 2.0, "menu fits the screen (%s)" % pixel)
	_expect(is_equal_approx(game.hud.shop.modulate.a, 1.0), "shop menu appears")


## Scrap out of reach has to come closer with a magnet and even more so with the vacuum.
func _magnet_and_vacuum() -> void:
	game.resume()
	game.player.position = Vector3(0.0, 1.0, 14.5)
	game.view.aim(PI, -0.35)
	await _frames(30)
	_drop_scrap(4.0)
	await _frames(90)
	_expect(game.scrap_kilos() == 0.0, "without a magnet scrap stays where it is")
	for i in 3:
		_expect(game.buy("UP_MAGNET"), "magnet level %d" % (i + 1))
	await _frames(90)
	_expect(game.scrap_kilos() > 3.9, "magnet attracts scrap (%.1f kg)" % game.scrap_kilos())
	game.scrap.fill(0.0)
	_drop_scrap(6.9)
	await _frames(60)
	_expect(game.scrap_kilos() == 0.0, "scrap is out of reach of the magnet")
	for i in 2:
		_expect(game.buy("UP_VACUUM"), "vacuum level %d" % (i + 1))
	var find := Find.create("TYRE")
	find.position = game.player.position + Vector3(0.0, 0.5, 6.5)
	game.finds.append(find)
	game.add_child(find)
	Input.action_press("suck")
	await _frames(20)
	await _capture("5b_vacuum")
	await _frames(70)
	Input.action_release("suck")
	_expect(game.scrap_kilos() > 3.9, "vacuum sucks in scrap (%.1f kg)" % game.scrap_kilos())
	_expect("TYRE" in game.carried, "vacuum sucks in finds")
	_drop_scrap(4.0)
	game.scrap[0] = Shop.scrap_capacity(game.owned)
	await _frames(60)
	_expect(is_equal_approx(game.scrap_kilos(), Shop.scrap_capacity(game.owned)), "full bag takes no more scrap")
	_expect(not game.loose.pieces.is_empty(), "scrap stays outside when the bag is full")
	game.loose.clear()
	game.scrap.fill(0.0)
	game.carried.clear()
	for i in 400:
		var spot := Vector3(5.0, 4.0, 0.0)
		game.loose.spill(spot, Vector3.ZERO, [_thing(spot, 0, 1.0), _thing(spot, 1, 1.0)] as Array[Junk.Item])
	var kilos := 0.0
	for piece in game.loose.pieces:
		kilos += piece.kilos
	_expect(game.loose.pieces.size() <= LooseScrap.LIMIT and absf(kilos - 800.0) < 0.5, "too much scrap is merged, not lost")
	var begin := Time.get_ticks_usec()
	for i in 20:
		game.loose.advance(0.016, LooseScrap.Pull.new(), 0.0)
	print("moving %d pieces: %.2f ms" % [game.loose.pieces.size(), (Time.get_ticks_usec() - begin) / 20000.0])
	game.loose.clear()


func _drop_scrap(distance: float) -> void:
	game.loose.clear()
	for i in 4:
		var at := game.player.position + Vector3(-1.2 + i * 0.8, 0.0, distance)
		game.loose.spill(at, at + Vector3.UP, [_thing(at, 0, 1.0)] as Array[Junk.Item])


func _check_quality() -> void:
	var quality := Quality.new()
	add_child(quality)
	for i in 600:
		quality.measure(1.0 / 60.0)
	_expect(quality.level == 0, "a fast computer keeps the best picture")
	quality.queue_free()


func _thing(at: Vector3, layer: int, kilos: float) -> Junk.Item:
	var item := Junk.Item.new()
	item.kind = "can_volt"
	item.layer = layer
	item.kilos = kilos
	item.transform = Transform3D(Basis.IDENTITY, at)
	return item


func _album() -> void:
	_expect(Album.count() == 0, "album starts empty")
	var duck := Find.create("DUCK")
	duck.position = game.player.position
	game.finds.append(duck)
	game.add_child(duck)
	game.carried.clear()
	await _frames(3)
	_expect(Album.has("DUCK") and Album.count() == 1, "a special find goes into the album")
	game.scrap = [350.0, 120.0, 600.0, 220.0]
	game.carried.append_array(["ARCADE", "TYRE", "TYRE", "BOTTLES", "COPPER", "ENGINE"])
	Album.add("ROBOT")
	Album.add("UFO")
	game.open_shop()
	await _frames(60)
	await _capture("9b_shop_late")
	game.sell_all()
	game.resume()


func _grinder() -> void:
	_expect(game.buy("UP_GRINDER"), "grinder can be bought")
	game.resume()
	game.player.position = Vector3(-6.0, 1.5, 0.0)
	game.view.aim(0.0, -1.5)
	_walk.dig = true
	await _frames(60 * 20)
	_walk.dig = false
	_expect(game.player.position.y < -14.0 and game.player.position.y > -19.5,
		"scrap metal stops the grinder (%.1f m)" % game.player.position.y)
	await _capture("6_rust")
	for i in 40:
		game.carried.append("BOTTLES")
	var before := game.finds.size()
	await _expose("JUKEBOX")
	await _frames(5)
	_expect(game.finds.size() == before, "full backpack collects nothing")
	game.carried.clear()


func _machine() -> void:
	for key: String in Shop.ITEMS:
		var ware := Wares.create(key) as MeshInstance3D
		_expect(ware != null and ware.mesh != null, "model for " + key)
		ware.free()
	game.open_shop()
	_expect(game.buy("UP_MACHINE") and game.buy("UP_DRILL") and game.buy("UP_LAMP"), "vehicle can be bought")
	game.resume()
	game.winch_up()
	await _frames(60)
	game.machine.pilot = func() -> Dictionary: return _drive
	game.view.aim(atan2(game.player.position.x - Surroundings.MACHINE_SPOT.x, game.player.position.z - Surroundings.MACHINE_SPOT.z), -0.15)
	await _frames(2)
	await _capture("7_vehicle")
	_expect(Terrain.hardness_at(Surroundings.SHOP) == Terrain.BEDROCK, "no digging outside the fence")
	game.player.position = Vector3(-1.5, 0.9, 10.0)
	game.view.aim(PI - 0.25, -0.02)
	await _frames(5)
	await _capture("7b_shop")
	await _park()
	game.enter_machine()
	game.view.aim(0.25, -0.6)
	_drive = {"drive": 1.0, "drill": true}
	await _frames(60 * 5)
	await _capture("8_drilling")
	# Drive in a spiral, as a player would, until the deepest layer is reached.
	for i in 60 * 45:
		game.view.aim(game.view.yaw + 0.012, -0.65)
		await get_tree().physics_frame
		if i % 60 == 0:
			game.carried.clear()
		if game.machine.position.y < -29.0:
			break
	_expect(_is_sealed(), "no holes in the tunnel walls")
	_expect(game.machine.position.y < -28.0, "vehicle drills into the deepest layer (%.1f m)" % game.machine.position.y)
	await _capture("9_electronics")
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


## The vehicle is solid, and nobody gets out into a wall.
func _park() -> void:
	game.player.position = game.machine.position + Vector3(0.0, 0.0, -5.0)
	game.view.aim(PI, 0.0)
	_walk.move = Vector2(0.0, -1.0)
	await _frames(90)
	_walk.move = Vector2.ZERO
	var gap := game.machine.position.z - game.player.position.z
	_expect(gap > 2.2 and gap < 3.0, "the drill head stops people on foot (%.2f m)" % gap)
	game.enter_machine()
	var hut := game._surroundings.shop.position
	game.machine.position = hut + Vector3(5.0, 1.2, 0.3)
	game.view.aim(-PI / 2.0, 0.0)
	await _frames(30)
	game.leave_machine()
	_expect(game.player.position.x > hut.x + 3.6, "driver gets out beside the hut, not inside (%s)" % game.player.position)
	await _frames(30)
	game.enter_machine()
	game.machine.position = Surroundings.MACHINE_SPOT
	game.view.aim(0.0, 0.0)
	await _frames(30)
	game.leave_machine()
	_expect(absf(game.player.position.z - game.machine.position.z - Machine.EXIT) < 0.1, "driver gets out behind the vehicle")
	await _frames(30)


## Rays from the driver have to hit something in every direction.
func _is_sealed() -> bool:
	game.terrain.rebuild(1000)
	var space := game.get_world_3d().direct_space_state
	for i in 200:
		var direction := Vector3(randfn(0.0, 1.0), -absf(randfn(0.0, 1.0)), randfn(0.0, 1.0)).normalized()
		var from := game.machine.global_position
		var query := PhysicsRayQueryParameters3D.create(from, from + direction * 60.0)
		query.collision_mask = 1
		if space.intersect_ray(query).is_empty():
			return false
	return true


func _finish() -> void:
	await _expose("GOLDCAR")
	await _capture("a_goldcar")
	await _grab("GOLDCAR")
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

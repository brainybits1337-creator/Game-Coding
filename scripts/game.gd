class_name Game
extends Node3D
## Connects digging, finds, shop and vehicle.

enum State { TITLE, PLAYING, SHOP, PAUSED }

const START := Vector3(0.0, 1.2, 12.3)
const PICKUP_RANGE := 2.3
const MACHINE_PICKUP_RANGE := 3.4
const SHOP_RANGE := 3.2
const MACHINE_RANGE := 3.0
const WINCH_TIME := 1.2
## The vehicle crushes a part of what it drills through.
const DRILL_SHARE := 0.5
## The vehicle picks up at least from this far away.
const MACHINE_PULL := 4.0
const FIND_PULL_SPEED := 7.0

var state := State.TITLE
var money := 0
var earned := 0
var time := 0.0
var owned := {}
var carried: Array[String] = []
## Kilos of loose scrap from each layer.
var scrap: Array[float] = [0.0, 0.0, 0.0, 0.0]
var finds: Array[Find] = []
var won := false
var driving := false
var terrain: Terrain
var player: Player
var machine: Machine
var loose := LooseScrap.new()
var view := View.new()
var hud := Hud.new()

var _quality := Quality.new()
var _surroundings := Surroundings.new()
var _dust := CPUParticles3D.new()
var _sparks := CPUParticles3D.new()
var _stream := CPUParticles3D.new()
var _winch := 0.0
var _beep_wait := 0.0
var _hint_wait := 0.0
var _scrap_streak := 0.0
var _was_captured := false


func _ready() -> void:
	add_child(_quality)
	add_child(_surroundings)
	add_child(view)
	add_child(hud)
	add_child(loose)
	_build_dust()
	_build_sparks()
	_build_stream()
	player = Player.new(view)
	player.dig_requested.connect(_on_dig)
	add_child(player)
	hud.start_pressed.connect(start)
	hud.resume_pressed.connect(resume)
	hud.shop.buy_pressed.connect(buy)
	hud.shop.sell_pressed.connect(sell_all)
	hud.shop.close_pressed.connect(resume)
	_reset()
	hud.show_title()


func _process(delta: float) -> void:
	if Input.is_action_just_pressed("fullscreen"):
		var full := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
		DisplayServer.window_set_mode(
			DisplayServer.WINDOW_MODE_WINDOWED if full else DisplayServer.WINDOW_MODE_FULLSCREEN)
	terrain.rebuild(2)
	if state != State.PLAYING:
		if state == State.SHOP:
			_look_at_computer()
		var leave_shop := state == State.SHOP and Input.is_action_just_pressed("use")
		if leave_shop or (Input.is_action_just_pressed("pause") and state != State.TITLE):
			resume()
		return
	# Browsers release the mouse on Esc without telling the game about the key.
	var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if Input.is_action_just_pressed("pause") or (_was_captured and not captured):
		pause()
		return
	_was_captured = captured
	time += delta
	_quality.measure(delta)
	_hint_wait -= delta
	_attract(delta)
	_collect()
	_use(delta)
	var here := position_now()
	_surroundings.set_depth(-here.y)
	var brightness := 5.5 if owned.has("UP_LAMP") else 3.0
	view.lamp.light_energy = brightness * clampf(-here.y / 2.5, 0.0, 1.0)
	var strength := _detect(here, delta)
	hud.update_status(self, -here.y + 0.85, strength)


func _unhandled_input(event: InputEvent) -> void:
	if state == State.PLAYING and event is InputEventMouseButton and event.is_pressed():
		_capture_mouse()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and state == State.PLAYING:
		pause()


func start() -> void:
	_reset()
	resume()


func resume() -> void:
	state = State.PLAYING
	hud.hide_menu()
	view.leave()
	view.enabled = true
	player.active = not driving
	if machine:
		machine.driven = driving
		machine.show()
	_capture_mouse()


func pause() -> void:
	_stop(State.PAUSED)
	hud.show_pause()


func open_shop() -> void:
	_stop(State.SHOP)
	_look_at_computer()
	if driving:
		# It might stand between the camera and the screen.
		machine.hide()
	Sfx.play("boot")
	hud.show_shop(self)


## Keeps the glass of the computer right behind the shop menu, also when the window changes.
func _look_at_computer() -> void:
	var height := get_viewport().get_visible_rect().size.y
	view.visit(_surroundings.shop.computer.viewpoint(height, ShopMenu.AREA), ShopComputer.FOV)


func sell_all() -> void:
	var sum := load_value()
	if sum == 0:
		return
	money += sum
	earned += sum
	carried.clear()
	scrap.fill(0.0)
	Sfx.play("sell")
	hud.shop.refresh(self)
	hud.shop.say("SAY_SOLD", sum)


## What everything carried is worth.
func load_value() -> int:
	var sum := 0
	for key in carried:
		sum += Find.TYPES[key].value
	for layer in scrap.size():
		sum += Shop.scrap_value(layer, scrap[layer])
	return sum


func scrap_kilos() -> float:
	var sum := 0.0
	for kilos in scrap:
		sum += kilos
	return sum


func buy(key: String) -> bool:
	var price := Shop.price(key, owned)
	if price < 0:
		hud.shop.say("SAY_OWNED" if Shop.is_sold_out(key, owned) else "SAY_LOCKED")
		return false
	if price > money:
		hud.shop.say("SAY_POOR", price - money)
		Sfx.play("hard")
		return false
	money -= price
	owned[key] = owned.get(key, 0) + 1
	Sfx.play("buy")
	_apply_upgrades()
	hud.shop.refresh(self)
	hud.shop.celebrate(key)
	hud.shop.say("SAY_BOUGHT")
	return true


func enter_machine() -> void:
	driving = true
	player.active = false
	machine.driven = true
	view.pitch_limit = Machine.PITCH_LIMIT
	view.turn(Vector2.ZERO)
	hud.toast(tr("MACHINE_HELP"))


func leave_machine() -> void:
	driving = false
	machine.driven = false
	# The space behind the vehicle has just been cut free or is above ground.
	player.global_position = machine.global_position - view.direction() * 1.7 + Vector3.UP * 0.6
	terrain.dig(player.global_position, 1.3, Shop.drill_power(owned))
	player.active = true
	view.pitch_limit = 1.5


func winch_up() -> void:
	if driving:
		machine.global_position = Surroundings.MACHINE_SPOT
		machine.velocity = Vector3.ZERO
	else:
		player.global_position = START
		player.velocity = Vector3.ZERO
		if load_value() > 0:
			view.aim(PI, 0.0)


func position_now() -> Vector3:
	return machine.global_position if driving else player.global_position


func _reset() -> void:
	if terrain:
		terrain.queue_free()
	for find in finds:
		find.queue_free()
	if machine:
		machine.queue_free()
		machine = null
	terrain = Terrain.new()
	add_child(terrain)
	loose.terrain = terrain
	loose.clear()
	finds = Find.scatter(self)
	money = 0
	earned = 0
	time = 0.0
	owned = {}
	carried.clear()
	scrap.fill(0.0)
	won = false
	driving = false
	player.global_position = START
	player.active = false
	view.pitch_limit = 1.5
	view.aim(0.0, -0.25)
	view.follow(START + Vector3.UP * Player.EYES)
	_apply_upgrades()


func _stop(new_state: State) -> void:
	state = new_state
	view.enabled = false
	_stream.emitting = false
	Sfx.suction(false)
	player.show_vacuum(false, false)
	player.active = false
	if machine:
		machine.driven = false
	_was_captured = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _capture_mouse() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _apply_upgrades() -> void:
	player.tool_delay = Shop.hand_tool(owned).delay
	player.use_tool("grinder" if owned.has("UP_GRINDER") else "claw" if owned.has("UP_CLAW") else "crowbar")
	view.lamp.spot_range = 24.0 if owned.has("UP_LAMP") else 13.0
	if owned.has("UP_MACHINE") and machine == null:
		machine = Machine.new(view)
		machine.drill_requested.connect(_on_drill)
		add_child(machine)
		machine.global_position = Surroundings.MACHINE_SPOT


func _on_dig(point: Vector3) -> void:
	var tool := Shop.hand_tool(owned)
	_cut(point, tool.radius, tool.power, 1.0, "grind" if owned.has("UP_GRINDER") else "dig")


func _on_drill(point: Vector3) -> void:
	_cut(point, Machine.DRILL_RADIUS, Shop.drill_power(owned), DRILL_SHARE, "drill")


func _cut(point: Vector3, radius: float, power: int, share: float, sound: String) -> void:
	loose.spill(point, position_now() + Vector3.UP, terrain.dig(point, radius, power), share)
	var hardness := Terrain.hardness_at(point)
	_dust.global_position = point
	_dust.color = Terrain.color_at(point).darkened(0.15)
	_dust.restart()
	if sound == "grind":
		_sparks.global_position = point
		_sparks.look_at(position_now() + Vector3.UP * 1.5)
		_sparks.restart()
	var stuck := hardness > power
	Sfx.play("hard" if stuck else sound)
	if stuck and _hint_wait <= 0.0:
		_hint_wait = 3.0
		hud.toast(tr("BEDROCK" if hardness == Terrain.BEDROCK else "TOO_HARD"))


## Moves loose scrap and finds towards the player, the magnet or the vacuum.
func _attract(delta: float) -> void:
	var pull := LooseScrap.Pull.new()
	pull.target = position_now() + Vector3.DOWN * 0.2
	pull.magnet = maxf(Shop.magnet_range(owned), MACHINE_PULL if driving else 0.0)
	pull.speed = Shop.pull_speed(owned)
	pull.direction = view.direction()
	var sucking := owned.has("UP_VACUUM") and Input.is_action_pressed("suck")
	if sucking:
		pull.vacuum = Shop.vacuum_range(owned)
	player.show_vacuum(owned.has("UP_VACUUM"), sucking)
	_stream.emitting = sucking
	Sfx.suction(sucking)

	var space := Shop.scrap_capacity(owned) - scrap_kilos()
	var caught := loose.advance(delta, pull, space)
	_scrap_streak = maxf(_scrap_streak - delta * 1.5, 0.0)
	var sum := 0.0
	for layer in scrap.size():
		scrap[layer] += caught[layer]
		sum += caught[layer]
	if sum > 0.0:
		# Rises while more and more comes in.
		_scrap_streak = minf(_scrap_streak + 0.12, 1.0)
		Sfx.play("scrap", 0.8 + _scrap_streak)
	elif space <= 0.01 and _hint_wait <= 0.0 and loose.pieces.any(func(piece: LooseScrap.Piece) -> bool:
			return pull.attracts(piece.position)):
		_hint_wait = 8.0
		hud.toast(tr("SCRAP_FULL"))

	if carried.size() >= Shop.capacity(owned) or not (sucking or owned.has("UP_MAGNET")):
		return
	for find in finds:
		if find.type != Find.GOAL and pull.attracts(find.position) and terrain.is_open(find.position):
			var next := find.position.move_toward(pull.target, FIND_PULL_SPEED * delta)
			if terrain.is_open(next):
				find.position = next


func _collect() -> void:
	var here := position_now()
	var reach := MACHINE_PICKUP_RANGE if driving else PICKUP_RANGE
	for i in range(finds.size() - 1, -1, -1):
		var find := finds[i]
		if find.position.distance_to(here) > reach or not terrain.is_open(find.position):
			continue
		# The final treasure always fits.
		if carried.size() >= Shop.capacity(owned) and find.type != Find.GOAL:
			if _hint_wait <= 0.0:
				_hint_wait = 4.0
				hud.toast(tr("PACK_FULL"))
			continue
		carried.append(find.type)
		finds.remove_at(i)
		find.queue_free()
		var news := tr("FOUND") % [tr("RARITY_%d" % find.rarity), tr(find.type), find.value]
		if find.rarity == Find.Rarity.SPECIAL and Album.add(find.type):
			news = tr("FOUND_NEW") % [tr(find.type), find.value]
		hud.toast(news, Find.RARITY_COLORS[find.rarity])
		Sfx.play("treasure" if find.treasure else "pickup")
		if find.type == Find.GOAL:
			_win()
			return


func _win() -> void:
	won = true
	Sfx.play("win")
	_stop(State.PAUSED)
	hud.show_win(time, earned)


func _use(delta: float) -> void:
	var near_shop := position_now().distance_to(Surroundings.SHOP) < SHOP_RANGE + (1.5 if driving else 0.0)
	var near_machine := machine != null and not driving \
		and player.global_position.distance_to(machine.global_position) < MACHINE_RANGE
	var text := ""
	if near_shop:
		text = tr("USE_SHOP")
	elif near_machine:
		text = tr("USE_MACHINE")
	if Input.is_action_pressed("winch"):
		text = tr("WINCH")
		_winch += delta
		if _winch >= WINCH_TIME:
			_winch = 0.0
			winch_up()
	else:
		_winch = 0.0
	hud.prompt(text)
	if Input.is_action_just_pressed("use"):
		if near_shop:
			open_shop()
		elif near_machine:
			enter_machine()
		elif driving:
			leave_machine()


## Beeps faster and higher the closer the next treasure is.
func _detect(here: Vector3, delta: float) -> float:
	var nearest := INF
	for find in finds:
		if find.treasure:
			nearest = minf(nearest, find.position.distance_to(here))
	var strength := clampf(1.0 - nearest / Shop.detector_range(owned), 0.0, 1.0)
	_beep_wait -= delta
	if strength > 0.0 and _beep_wait <= 0.0:
		_beep_wait = lerpf(1.6, 0.18, strength)
		Sfx.play("beep", lerpf(0.7, 1.5, strength))
	return strength


func _build_dust() -> void:
	var crumb := BoxMesh.new()
	crumb.size = Vector3(0.09, 0.03, 0.07)
	var look := StandardMaterial3D.new()
	look.vertex_color_use_as_albedo = true
	look.vertex_color_is_srgb = true
	crumb.material = look
	var shades := Gradient.new()
	shades.colors = PackedColorArray([Color(0.9, 0.35, 0.3), Color(0.4, 0.55, 0.85), Color(0.95, 0.92, 0.85), Color(0.5, 0.42, 0.34)])
	shades.offsets = PackedFloat32Array([0.0, 0.3, 0.6, 1.0])
	_dust.color_initial_ramp = shades
	_dust.mesh = crumb
	_dust.emitting = false
	_dust.one_shot = true
	_dust.explosiveness = 1.0
	_dust.amount = 18
	_dust.lifetime = 0.6
	_dust.direction = Vector3.UP
	_dust.spread = 80.0
	_dust.initial_velocity_min = 1.5
	_dust.initial_velocity_max = 4.0
	_dust.gravity = Vector3.DOWN * 12.0
	add_child(_dust)


## Sparks of the grinder.
func _build_sparks() -> void:
	var spark := BoxMesh.new()
	spark.size = Vector3(0.012, 0.09, 0.012)
	var look := StandardMaterial3D.new()
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.albedo_color = Color(1.0, 0.72, 0.25)
	spark.material = look
	_sparks.mesh = spark
	_sparks.emitting = false
	_sparks.one_shot = true
	_sparks.explosiveness = 0.7
	_sparks.amount = 26
	_sparks.lifetime = 0.45
	_sparks.direction = Vector3.FORWARD
	_sparks.spread = 38.0
	_sparks.particle_flag_align_y = true
	_sparks.initial_velocity_min = 3.0
	_sparks.initial_velocity_max = 7.0
	_sparks.gravity = Vector3.DOWN * 14.0
	add_child(_sparks)


## Dust that flies into the nozzle while the vacuum is running.
func _build_stream() -> void:
	var speck := BoxMesh.new()
	speck.size = Vector3(0.022, 0.022, 0.3)
	var look := StandardMaterial3D.new()
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.albedo_color = Color(0.95, 0.93, 0.85, 0.55)
	speck.material = look
	_stream.mesh = speck
	_stream.emitting = false
	_stream.local_coords = true
	_stream.amount = 34
	_stream.lifetime = 0.42
	_stream.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_stream.emission_sphere_radius = 1.1
	_stream.position = Vector3(-0.3, -0.25, -5.0)
	_stream.direction = Vector3.BACK
	_stream.spread = 3.0
	_stream.gravity = Vector3.ZERO
	_stream.initial_velocity_min = 9.0
	_stream.initial_velocity_max = 11.0
	view.camera.add_child(_stream)

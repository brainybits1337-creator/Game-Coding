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

var state := State.TITLE
var money := 0
var earned := 0
var time := 0.0
var owned := {}
var carried: Array[String] = []
var finds: Array[Find] = []
var won := false
var driving := false
var terrain: Terrain
var player: Player
var machine: Machine
var view := View.new()
var hud := Hud.new()

var _surroundings := Surroundings.new()
var _dust := CPUParticles3D.new()
var _winch := 0.0
var _beep_wait := 0.0
var _hint_wait := 0.0
var _was_captured := false


func _ready() -> void:
	add_child(_surroundings)
	add_child(view)
	add_child(hud)
	_build_dust()
	player = Player.new(view)
	player.dig_requested.connect(_on_dig)
	add_child(player)
	hud.start_pressed.connect(start)
	hud.resume_pressed.connect(resume)
	hud.buy_pressed.connect(buy)
	_reset()
	hud.show_title()


func _process(delta: float) -> void:
	if Input.is_action_just_pressed("fullscreen"):
		var full := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
		DisplayServer.window_set_mode(
			DisplayServer.WINDOW_MODE_WINDOWED if full else DisplayServer.WINDOW_MODE_FULLSCREEN)
	terrain.rebuild(2)
	if state != State.PLAYING:
		if Input.is_action_just_pressed("pause") and state != State.TITLE:
			resume()
		return
	# Browsers release the mouse on Esc without telling the game about the key.
	var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if Input.is_action_just_pressed("pause") or (_was_captured and not captured):
		pause()
		return
	_was_captured = captured
	time += delta
	_hint_wait -= delta
	_collect()
	_use(delta)
	var here := position_now()
	_surroundings.set_depth(-here.y)
	var brightness := 5.5 if owned.has("UP_LAMP") else 3.0
	view.lamp.light_energy = brightness * clampf(-here.y / 2.5, 0.0, 1.0)
	var strength := _detect(here, delta)
	hud.update_status(money, carried.size(), Shop.capacity(owned), -here.y + 0.85, strength)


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
	view.enabled = true
	player.active = not driving
	if machine:
		machine.driven = driving
	_capture_mouse()


func pause() -> void:
	_stop(State.PAUSED)
	hud.show_pause()


func open_shop() -> void:
	var sum := 0
	for key in carried:
		sum += Find.TYPES[key].value
	carried.clear()
	money += sum
	earned += sum
	if sum > 0:
		hud.toast(tr("SOLD") % sum)
		Sfx.play("sell")
	_stop(State.SHOP)
	hud.show_shop(money, owned)


func buy(key: String) -> bool:
	var price := Shop.price(key, owned)
	if price < 0 or price > money:
		return false
	money -= price
	owned[key] = owned.get(key, 0) + 1
	Sfx.play("buy")
	_apply_upgrades()
	if state == State.SHOP:
		hud.show_shop(money, owned)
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
	finds = Find.scatter(self)
	money = 0
	earned = 0
	time = 0.0
	owned = {}
	carried.clear()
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
	player.active = false
	if machine:
		machine.driven = false
	_was_captured = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _capture_mouse() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _apply_upgrades() -> void:
	player.tool_delay = Shop.hand_tool(owned).delay
	player.use_hammer(owned.has("UP_HAMMER"))
	view.lamp.spot_range = 24.0 if owned.has("UP_LAMP") else 13.0
	if owned.has("UP_MACHINE") and machine == null:
		machine = Machine.new(view)
		machine.drill_requested.connect(_on_drill)
		add_child(machine)
		machine.global_position = Surroundings.MACHINE_SPOT


func _on_dig(point: Vector3) -> void:
	var tool := Shop.hand_tool(owned)
	_cut(point, tool.radius, tool.power, "dig")


func _on_drill(point: Vector3) -> void:
	_cut(point, Machine.DRILL_RADIUS, Shop.drill_power(owned), "drill")


func _cut(point: Vector3, radius: float, power: int, sound: String) -> void:
	terrain.dig(point, radius, power)
	var hardness := Terrain.hardness_at(point)
	_dust.global_position = point
	_dust.color = Terrain.color_at(point)
	_dust.restart()
	var stuck := hardness > power
	Sfx.play("hard" if stuck else sound)
	if stuck and _hint_wait <= 0.0:
		_hint_wait = 3.0
		hud.toast(tr("BEDROCK" if hardness == Terrain.BEDROCK else "TOO_HARD"))


func _collect() -> void:
	var here := position_now()
	var reach := MACHINE_PICKUP_RANGE if driving else PICKUP_RANGE
	for i in range(finds.size() - 1, -1, -1):
		var find := finds[i]
		if find.position.distance_to(here) > reach or not terrain.is_open(find.position):
			continue
		# The final treasure always fits.
		if carried.size() >= Shop.capacity(owned) and find.type != "SARCOPHAGUS":
			if _hint_wait <= 0.0:
				_hint_wait = 4.0
				hud.toast(tr("PACK_FULL"))
			continue
		carried.append(find.type)
		finds.remove_at(i)
		find.queue_free()
		hud.toast(tr("FOUND") % [tr(find.type), find.value])
		Sfx.play("treasure" if find.treasure else "pickup")
		if find.type == "SARCOPHAGUS":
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
	crumb.size = Vector3.ONE * 0.06
	var look := StandardMaterial3D.new()
	look.vertex_color_use_as_albedo = true
	look.vertex_color_is_srgb = true
	crumb.material = look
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

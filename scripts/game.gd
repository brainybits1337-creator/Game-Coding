class_name Game
extends Node3D
## Connects digging, finds, shop, vehicle and both players.
##
## In a game for two, both computers show the same yard. Cuts are passed on right away, because their order
## does not matter. What only one person can have is decided by the computer that opened the game: scrap,
## finds, money and the driver's seat. Without a second player this computer simply decides everything.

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
const SAVE_EVERY := 45.0
## More waiting cuts than this are not spread over several frames any more.
const PATIENCE := 3

var state := State.TITLE
## Where this game is saved, or 0 if it is not.
var slot := 0
var money := 0
var earned := 0
var time := 0.0
var deepest := 0.0
## Bought tools and their levels. They belong to both players, just like the money.
var owned := {}
var carried: Array[String] = []
## Kilos of loose scrap from each layer.
var scrap: Array[float] = [0.0, 0.0, 0.0, 0.0]
var finds: Array[Find] = []
var won := false
## The player in the vehicle, or 0.
var driver := 0
var driving: bool:
	get:
		return driver == multiplayer.get_unique_id()
var terrain: Terrain
var player: Player
var machine: Machine
var loose := LooseScrap.new()
var view := View.new()
var hud := Hud.new()
var menu := MainMenu.new(self)
var team := Team.new(self)

var _quality := Quality.new()
var _surroundings := Surroundings.new()
var _effects := DigEffects.new()
## Cuts that the heap still has to show.
var _cuts: Array[Array] = []
var _winch := 0.0
var _beep_wait := 0.0
var _hint_wait := 0.0
var _save_wait := SAVE_EVERY
var _scrap_streak := 0.0
var _was_captured := false
## Nobody has played in this new yard yet.
var _is_untouched := false


func _ready() -> void:
	Profile.load_once()
	add_child(_quality)
	add_child(_surroundings)
	add_child(view)
	add_child(hud)
	# Messages between two computers find their target by its name.
	loose.name = "Loose"
	loose.caught.connect(_on_caught)
	add_child(loose)
	add_child(_effects)
	view.camera.add_child(_effects.stream)
	player = Player.new(view)
	player.dig_requested.connect(_on_dig)
	add_child(player)
	team.name = "Team"
	add_child(team)
	team.world_received.connect(_on_world_received)
	team.lost.connect(_on_connection_lost)
	hud.shop.buy_pressed.connect(buy)
	hud.shop.sell_pressed.connect(sell_all)
	hud.shop.close_pressed.connect(resume)
	_build()
	add_child(menu)
	to_title()


func _process(delta: float) -> void:
	if Input.is_action_just_pressed("fullscreen"):
		var full := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
		DisplayServer.window_set_mode(
			DisplayServer.WINDOW_MODE_WINDOWED if full else DisplayServer.WINDOW_MODE_FULLSCREEN)
	_apply_cuts()
	terrain.rebuild(2)
	_follow_keys()
	# With two players nobody can stop the time for the other one.
	if state == State.TITLE or (state != State.PLAYING and not team.is_together()):
		return
	time += delta
	_hint_wait -= delta
	player.steering = driving and state == State.PLAYING
	_attract(delta)
	_collect()
	var here := position_now()
	deepest = maxf(deepest, 0.85 - here.y)
	_surroundings.set_depth(-here.y)
	var brightness := 5.5 if owned.has("UP_LAMP") else 3.0
	view.lamp.light_energy = brightness * clampf(-here.y / 2.5, 0.0, 1.0)
	if state == State.PLAYING:
		_quality.measure(delta)
		_use(delta)
		hud.update_status(self, 0.85 - here.y, _detect(here, delta))
	_save_wait -= delta
	if _save_wait <= 0.0:
		save()


func _unhandled_input(event: InputEvent) -> void:
	if state == State.PLAYING and event is InputEventMouseButton and event.is_pressed():
		_capture_mouse()


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_FOCUS_OUT:
			if state == State.PLAYING:
				pause()
		NOTIFICATION_WM_CLOSE_REQUEST:
			quit()


# ---------------------------------------------------------------- from the menu into the yard and back

## Starts a new game. It is saved in this slot, or not at all if it is 0.
func start(new_slot := 0) -> void:
	team.leave()
	slot = new_slot
	if not _is_untouched:
		_build()
	resume()
	save()


func continue_game(old_slot: int) -> bool:
	var world := SaveGame.read(old_slot)
	if world.is_empty():
		return false
	team.leave()
	slot = old_slot
	_build(world)
	resume()
	return true


func to_title() -> void:
	if state != State.TITLE:
		save()
	_stop(State.TITLE)
	team.leave()
	hud.hide_status()
	_surroundings.set_depth(0.0)
	view.lamp.light_energy = 0.0
	if machine:
		# It could be parked where the own worker stands in the title.
		machine.hide()
	menu.show_title()


func resume() -> void:
	# From the title the eyes are there at once. The computer lets go of them slowly.
	view.leave(state == State.TITLE)
	state = State.PLAYING
	_is_untouched = false
	menu.close()
	hud.show_status()
	view.enabled = true
	player.active = not driving
	if machine:
		machine.driven = driving
		machine.show()
	_capture_mouse()


func pause() -> void:
	_stop(State.PAUSED)
	save()
	hud.hide_status()
	menu.show_pause()


func quit() -> void:
	if state != State.TITLE:
		save()
	team.leave(true)
	get_tree().quit()


func save() -> void:
	_save_wait = SAVE_EVERY
	if slot == 0 or not multiplayer.is_server():
		return
	var about := {"money": money, "earned": earned, "time": time, "deepest": deepest, "won": won}
	if SaveGame.write(slot, about, to_world()):
		hud.show_saved()


## Everything about the yard that has to be the same again later, or on the other computer.
func to_world() -> Dictionary:
	_apply_cuts(true)
	var world := {
		"heap": terrain.to_bytes(),
		"finds": finds.map(func(find: Find) -> Array: return find.to_data()),
		"loose": loose.to_data(),
		"money": money, "earned": earned, "time": time, "deepest": deepest, "won": won, "owned": owned,
		"carried": carried, "scrap": scrap, "bags": team.bags,
		"place": [player.global_position, view.yaw, view.pitch],
		"driver": driver,
	}
	if machine:
		world.machine = machine.to_data()
	return world


## The world of the other computer has arrived.
func _on_world_received(world: Dictionary) -> void:
	slot = 0
	_build(world)
	resume()


func _on_connection_lost(reason: String) -> void:
	to_title()
	menu.show_message(reason)


func _build(world := {}) -> void:
	if terrain:
		terrain.queue_free()
	for find in finds:
		find.queue_free()
	if machine:
		machine.free()
		machine = null
	_cuts.clear()
	terrain = Terrain.new(world.get("heap", PackedByteArray()))
	add_child(terrain)
	loose.terrain = terrain
	loose.restore(world.get("loose", []))
	if world.has("finds"):
		finds.clear()
		for data: Array in world.finds:
			finds.append(Find.from_data(data))
			add_child(finds.back())
	else:
		finds = Find.scatter(self)
	money = world.get("money", 0)
	earned = world.get("earned", 0)
	time = world.get("time", 0.0)
	deepest = world.get("deepest", 0.0)
	won = world.get("won", false)
	owned = world.get("owned", {})
	carried.assign(world.get("carried", []))
	scrap.assign(world.get("scrap", [0.0, 0.0, 0.0, 0.0]))
	team.bags = world.get("bags", {})
	driver = 0
	Junk.keep_clear(Junk.CLEAR_ON_FOOT)
	player.active = false
	view.pitch_limit = 1.5
	var place: Array = world.get("place", [START, 0.0, -0.25])
	player.global_position = place[0]
	view.aim(place[1], place[2])
	view.follow(place[0] + Vector3.UP * Player.EYES)
	_apply_upgrades()
	if world.has("machine"):
		machine.restore(world.machine)
		# In a saved game only the owner can still sit in the vehicle.
		_seat(1 if world.driver == 1 else 0)
	_is_untouched = world.is_empty()


func _stop(new_state: State) -> void:
	state = new_state
	view.enabled = false
	_effects.stream.emitting = false
	Sfx.suction(false)
	player.show_vacuum(false, false)
	player.active = false
	player.steering = false
	if machine:
		machine.driven = false
	_was_captured = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _capture_mouse() -> void:
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		view.ignore_jump()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _follow_keys() -> void:
	if get_viewport().gui_get_focus_owner() is LineEdit:
		return
	match state:
		State.PLAYING:
			# Browsers release the mouse on Esc without telling the game about the key.
			var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
			if Input.is_action_just_pressed("pause") or (_was_captured and not captured):
				pause()
			else:
				_was_captured = captured
		State.SHOP:
			_look_at_computer()
			if Input.is_action_just_pressed("use") or Input.is_action_just_pressed("pause"):
				resume()
		State.PAUSED:
			if Input.is_action_just_pressed("pause"):
				resume()


# ---------------------------------------------------------------- digging

func _on_dig(point: Vector3) -> void:
	var tool := Shop.hand_tool(owned)
	_cut(point, tool.radius, tool.power, 1.0, "grind" if owned.has("UP_GRINDER") else "dig")


func _on_drill(point: Vector3) -> void:
	_cut(point, Machine.DRILL_RADIUS, Shop.drill_power(owned), DRILL_SHARE, "drill")


func _cut(point: Vector3, radius: float, power: int, share: float, sound: String) -> void:
	_carve.rpc(point, radius, power, share, sound, position_now() + Vector3.UP)
	var hardness := Terrain.hardness_at(point)
	if hardness > power and _hint_wait <= 0.0:
		_hint_wait = 3.0
		hud.toast(tr("BEDROCK" if hardness == Terrain.BEDROCK else "TOO_HARD"))


@rpc("any_peer", "call_local", "reliable")
func _carve(point: Vector3, radius: float, power: int, share: float, sound: String, eyes: Vector3) -> void:
	_cuts.append([point, minf(radius, 2.0), power, share, eyes])
	if sound == "":
		return
	var who := multiplayer.get_remote_sender_id()
	var mine := who == multiplayer.get_unique_id()
	var effects: DigEffects = _effects if mine else team.effects_of(who)
	if effects:
		effects.hit(point, eyes, sound == "grind")
		Sfx.play("hard" if Terrain.hardness_at(point) > power else sound, 1.0, 1.0 if mine else loudness_at(point))


## Usually one cut at a time, so that the meshes of several cuts are never due in the same frame.
func _apply_cuts(all := false) -> void:
	while not _cuts.is_empty() and (all or terrain.is_settled() or _cuts.size() > PATIENCE):
		var cut: Array = _cuts.pop_front()
		var gained := terrain.dig(cut[0], cut[1], cut[2])
		if multiplayer.is_server() and cut[3] > 0.0:
			loose.spill(cut[0], cut[4], gained, cut[3])


## What the other player gets to know about this one, see Partner.
func activity() -> int:
	var busy := state == State.PLAYING and Input.is_action_pressed("dig")
	return (Partner.DRIVING if driving else 0) \
		| (Partner.SUCKING if _effects.stream.emitting else 0) \
		| (Partner.DIGGING if busy or (driving and machine.drilling) else 0) \
		| (Partner.FULL if scrap_kilos() >= Shop.scrap_capacity(owned) - 0.01 else 0) \
		| (Partner.SHOPPING if state == State.SHOP else 0) \
		| (Partner.FALLING if player.active and not player.is_on_floor() else 0)


func greet(who: int) -> void:
	hud.toast(tr("PARTNER_CAME") % team.name_of(who))
	Sfx.play("buy")


func say_goodbye(who: int) -> void:
	hud.toast(tr("PARTNER_LEFT") % team.name_of(who))
	if multiplayer.is_server() and driver == who:
		_park.rpc(machine.to_data())


## How loud something is that happens at `point` and not in the own hands.
func loudness_at(point: Vector3) -> float:
	return clampf(1.0 - point.distance_to(position_now()) / 22.0, 0.0, 1.0) * 0.6


# ---------------------------------------------------------------- collecting

func position_now() -> Vector3:
	return machine.global_position if driving else player.global_position


## Moves loose scrap and finds towards the players, their magnet or their vacuum.
func _attract(delta: float) -> void:
	var sucking := state == State.PLAYING and owned.has("UP_VACUUM") and Input.is_action_pressed("suck")
	player.show_vacuum(owned.has("UP_VACUUM"), sucking)
	_effects.stream.emitting = sucking
	Sfx.suction(sucking)
	var own := create_pull(position_now(), view.direction(), driving, sucking)
	own.space = Shop.scrap_capacity(owned) - scrap_kilos()
	own.finds = own.finds and carried.size() < Shop.capacity(owned)
	var full := own.space <= 0.01
	var pulls: Array[LooseScrap.Pull] = [own]
	for partner: Partner in team.partners.values():
		pulls.append(partner.create_pull())
	_scrap_streak = maxf(_scrap_streak - delta * 1.5, 0.0)
	loose.advance(delta, pulls)
	if full and _hint_wait <= 0.0 and loose.pieces.any(func(piece: LooseScrap.Piece) -> bool:
			return own.attracts(piece.position)):
		_hint_wait = 8.0
		hud.toast(tr("SCRAP_FULL"))
	for find in finds:
		for pull in pulls:
			if pull.finds and find.type != Find.GOAL and pull.attracts(find.position) and terrain.is_open(find.position):
				var next := find.position.move_toward(pull.target, FIND_PULL_SPEED * delta)
				if terrain.is_open(next):
					find.position = next
				break


## What the tools of somebody at this place attract.
func create_pull(at: Vector3, direction: Vector3, in_cab: bool, sucking: bool) -> LooseScrap.Pull:
	var pull := LooseScrap.Pull.new()
	pull.target = at + Vector3.DOWN * 0.2
	pull.magnet = maxf(Shop.magnet_range(owned), MACHINE_PULL if in_cab else 0.0)
	pull.speed = Shop.pull_speed(owned)
	pull.direction = direction
	pull.finds = sucking or owned.has("UP_MAGNET")
	if sucking:
		pull.vacuum = Shop.vacuum_range(owned)
	return pull


func _on_caught(kilos: PackedFloat32Array) -> void:
	for layer in scrap.size():
		scrap[layer] += kilos[layer]
	# Rises while more and more comes in.
	_scrap_streak = minf(_scrap_streak + 0.12, 1.0)
	Sfx.play("scrap", 0.8 + _scrap_streak)


func _collect() -> void:
	var here := position_now()
	var reach := MACHINE_PICKUP_RANGE if driving else PICKUP_RANGE
	var room := Shop.capacity(owned) - carried.size()
	for find in finds:
		room -= int(find.claimed)
	for i in range(finds.size() - 1, -1, -1):
		var find := finds[i]
		if find.claimed or find.position.distance_to(here) > reach or not terrain.is_open(find.position):
			continue
		# The final treasure always fits.
		if room <= 0 and find.type != Find.GOAL:
			if _hint_wait <= 0.0:
				_hint_wait = 4.0
				hud.toast(tr("PACK_FULL"))
			continue
		room -= 1
		find.claimed = true
		_ask_for_find.rpc_id(1, find.id)


@rpc("any_peer", "call_local", "reliable")
func _ask_for_find(id: int) -> void:
	if multiplayer.is_server() and _find_by_id(id):
		_give_find.rpc(multiplayer.get_remote_sender_id(), id)


@rpc("authority", "call_local", "reliable")
func _give_find(who: int, id: int) -> void:
	var find := _find_by_id(id)
	# A guest whose copy of the yard is still on its way is not there yet.
	if find == null or state == State.TITLE:
		return
	finds.erase(find)
	find.queue_free()
	var mine := who == multiplayer.get_unique_id()
	# What one of them finds goes into the collection of both.
	var is_new := find.rarity == Find.Rarity.SPECIAL and Album.add(find.type)
	var news := tr("FOUND") % [tr("RARITY_%d" % find.rarity), tr(find.type), find.value]
	if mine:
		carried.append(find.type)
		if is_new:
			news = tr("FOUND_NEW") % [tr(find.type), find.value]
	else:
		news = tr("PARTNER_FOUND") % [team.name_of(who), tr(find.type), find.value]
	hud.toast(news, Find.RARITY_COLORS[find.rarity])
	Sfx.play("treasure" if find.treasure else "pickup", 1.0, 1.0 if mine else 0.5)
	if find.type == Find.GOAL:
		_win()


func _find_by_id(id: int) -> Find:
	for find in finds:
		if find.id == id:
			return find
	return null


func _win() -> void:
	won = true
	Sfx.play("win")
	_stop(State.PAUSED)
	save()
	hud.hide_status()
	menu.show_win()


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


# ---------------------------------------------------------------- shop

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


## What everything carried is worth.
func load_value() -> int:
	return Shop.load_value(carried, scrap)


func scrap_kilos() -> float:
	var sum := 0.0
	for kilos in scrap:
		sum += kilos
	return sum


func sell_all() -> void:
	if load_value() == 0:
		return
	var goods := PackedStringArray(carried)
	var kilos := PackedFloat32Array(scrap)
	carried.clear()
	scrap.fill(0.0)
	_sell.rpc_id(1, goods, kilos)


@rpc("any_peer", "call_local", "reliable")
func _sell(goods: PackedStringArray, kilos: PackedFloat32Array) -> void:
	if multiplayer.is_server():
		var sum := Shop.load_value(goods, kilos)
		_pay_out.rpc(multiplayer.get_remote_sender_id(), sum, money + sum, earned + sum)


@rpc("authority", "call_local", "reliable")
func _pay_out(who: int, sum: int, new_money: int, new_earned: int) -> void:
	money = new_money
	earned = new_earned
	hud.shop.refresh(self)
	if who == multiplayer.get_unique_id():
		Sfx.play("sell")
		hud.shop.say("SAY_SOLD", sum)
	else:
		hud.toast(tr("PARTNER_SOLD") % [team.name_of(who), sum])


func buy(key: String) -> bool:
	var price := Shop.price(key, owned)
	if price < 0:
		hud.shop.say("SAY_OWNED" if Shop.is_sold_out(key, owned) else "SAY_LOCKED")
		return false
	if price > money:
		hud.shop.say("SAY_POOR", price - money)
		Sfx.play("hard")
		return false
	_order.rpc_id(1, key)
	return true


@rpc("any_peer", "call_local", "reliable")
func _order(key: String) -> void:
	if not multiplayer.is_server() or not Shop.ITEMS.has(key):
		return
	var price := Shop.price(key, owned)
	if price >= 0 and price <= money:
		_deliver.rpc(multiplayer.get_remote_sender_id(), key, owned.get(key, 0) + 1, money - price)


@rpc("authority", "call_local", "reliable")
func _deliver(who: int, key: String, level: int, new_money: int) -> void:
	money = new_money
	owned[key] = level
	Sfx.play("buy")
	_apply_upgrades()
	hud.shop.refresh(self)
	if who == multiplayer.get_unique_id():
		hud.shop.celebrate(key)
		hud.shop.say("SAY_BOUGHT")
	else:
		hud.toast(tr("PARTNER_BOUGHT") % [team.name_of(who), tr(key)])


func _apply_upgrades() -> void:
	player.tool_delay = Shop.hand_tool(owned).delay
	player.use_tool(Shop.tool_name(owned))
	view.lamp.spot_range = 24.0 if owned.has("UP_LAMP") else 13.0
	if owned.has("UP_MACHINE") and machine == null:
		machine = Machine.new(view)
		machine.drill_requested.connect(_on_drill)
		add_child(machine)
		machine.global_position = Surroundings.MACHINE_SPOT
	if owned.has("UP_DRILL"):
		machine.use_drill("drill_diamond")


# ---------------------------------------------------------------- vehicle, winch and computer

func enter_machine() -> void:
	_board.rpc_id(1)


@rpc("any_peer", "call_local", "reliable")
func _board() -> void:
	if multiplayer.is_server() and machine and driver == 0:
		_seat.rpc(multiplayer.get_remote_sender_id())


## From now on this player drives. With 0 the vehicle stands still.
@rpc("authority", "call_local", "reliable")
func _seat(who: int) -> void:
	if machine == null:
		return
	driver = who
	machine.driven = driving and state == State.PLAYING
	machine.towed = who != 0 and not driving
	if driving:
		player.active = false
		view.pitch_limit = Machine.PITCH_LIMIT
		view.turn(Vector2.ZERO)
		Junk.keep_clear(Junk.CLEAR_IN_CAB)
		hud.toast(tr("MACHINE_HELP"))


func leave_machine() -> void:
	var exit := machine.exit()
	_alight.rpc_id(1, machine.to_data())
	driver = 0
	machine.driven = false
	Junk.keep_clear(Junk.CLEAR_ON_FOOT)
	player.global_position = exit
	# This has to be open right now, no matter how many cuts are waiting.
	terrain.dig(exit, 1.3, Shop.drill_power(owned))
	_carve.rpc(exit, 1.3, Shop.drill_power(owned), 0.0, "", exit)
	player.active = state == State.PLAYING
	view.pitch_limit = 1.5


## The driver got out and says where the vehicle stands.
@rpc("any_peer", "call_local", "reliable")
func _alight(place: Array) -> void:
	if multiplayer.is_server() and driver == multiplayer.get_remote_sender_id():
		_park.rpc(place)


@rpc("authority", "call_local", "reliable")
func _park(place: Array) -> void:
	_seat(0)
	if machine:
		machine.restore(place)


func winch_up() -> void:
	if driving:
		machine.global_position = Surroundings.MACHINE_SPOT
		machine.velocity = Vector3.ZERO
	else:
		player.global_position = START
		player.velocity = Vector3.ZERO
		if load_value() > 0:
			view.aim(PI, 0.0)


func _use(delta: float) -> void:
	var near_shop := position_now().distance_to(Surroundings.SHOP) < SHOP_RANGE + (1.5 if driving else 0.0)
	var near_machine := machine != null and driver == 0 \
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

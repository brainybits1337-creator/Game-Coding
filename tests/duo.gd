extends Node
## Two running games check that they show the same yard. Start one of each at the same time:
## godot --headless --max-fps 60 res://tests/duo.tscn -- --host
## godot --headless --max-fps 60 res://tests/duo.tscn -- --guest
## To test codes between two networks: --code-file=path (host writes, guest reads) and --stun=address:port.

const GameScene := preload("res://scenes/game.tscn")
const SPOTS: Array[Vector3] = [Vector3(-6.0, 0.4, 3.0), Vector3(5.0, 0.4, -4.0)]

var game: Game
## The step that the other computer has finished.
var _their_step := 0
var _my_step := 0
var _their_facts := {}
var _failures := 0
var _host := false
var _code_file := ""


func _ready() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument == "--host":
			_host = true
		elif argument.begins_with("--code-file="):
			_code_file = argument.trim_prefix("--code-file=")
		elif argument.begins_with("--stun="):
			Reach.servers = Array(argument.trim_prefix("--stun=").split(","))
	if _code_file == "":
		Reach.servers = []
	var me := "host" if _host else "guest"
	Album.path = "user://album_duo_%s.cfg" % me
	Profile.path = "user://profile_duo_%s.cfg" % me
	SaveGame.folder = "user://saves_duo_%s" % me
	for path: String in [Album.path, Profile.path]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	for slot in range(1, SaveGame.SLOTS + 1):
		SaveGame.erase(slot)
	Profile.load_once()
	Profile.name = "Hanna" if _host else "Gustav"
	game = GameScene.instantiate()
	# Both games need the same path, because messages find their target by it.
	get_tree().root.add_child.call_deferred(game)
	await _until(func() -> bool: return game.is_node_ready())
	if _host:
		await _open()
	else:
		await _join()
	await _run()
	print("%s %s" % [me.to_upper(), "OK" if _failures == 0 else "FAILED (%d)" % _failures])
	get_tree().quit(1 if _failures else 0)


func _open() -> void:
	game.start(1)
	game.money = 200
	game.scrap = [40.0, 0.0, 0.0, 0.0]
	_expect(await game.team.open(), "the game can be opened")
	if _code_file:
		_write(_code_file, game.team.reach.to_code())
		await _until(func() -> bool: return FileAccess.file_exists(_code_file + ".answer"), 20.0)
		game.team.let_in(Reach.from_text(FileAccess.get_file_as_string(_code_file + ".answer")))
	# Dig all the time, so that the world changes while it is on its way.
	var i := 0
	while not game.team.is_together() and i < 60 * 40:
		i += 1
		if i % 20 == 0 and i < 600:
			game._on_dig(SPOTS[0] + Vector3(randf_range(-2.0, 2.0), -randf() * 3.0, randf_range(-2.0, 2.0)))
		await get_tree().process_frame
	_expect(game.team.is_together(), "somebody has joined")
	for j in 40:
		game._on_dig(SPOTS[0] + Vector3(randf_range(-2.0, 2.0), -randf() * 3.0, randf_range(-2.0, 2.0)))
		await _wait(0.03)


func _join() -> void:
	if _code_file:
		await _until(func() -> bool: return FileAccess.file_exists(_code_file), 20.0)
		await _wait(0.2)
		game.team.join_far(Reach.from_text(FileAccess.get_file_as_string(_code_file)))
		await _until(func() -> bool: return game.team.reach != null, 10.0)
		_write(_code_file + ".answer", game.team.reach.to_code())
	else:
		game.team.neighbours.listen()
		await _until(func() -> bool: return not game.team.neighbours.games.is_empty(), 10.0)
		var found: Array = game.team.neighbours.games.values()
		_expect(found.size() == 1 and found[0].title == "Hanna", "the open game is found in the network")
		game.team.join_near(found[0].address, found[0].port, found[0].token)
	await _until(func() -> bool: return game.team.link == Team.Link.JOINED, 40.0)
	_expect(game.team.link == Team.Link.JOINED and game.state == Game.State.PLAYING, "the guest is in the yard")


func _run() -> void:
	await _both("arrival")
	_expect(game.team.partners.size() == 1, "there is one partner")
	var partner: Partner = game.team.partners.values()[0]
	_expect(partner.title == ("Gustav" if _host else "Hanna"), "the partner has a name")
	_expect(game.scrap_kilos() == (40.0 if _host else 0.0) or _host, "a new guest has an empty bag")
	_expect(game.money == 200, "both know the money")

	# Both dig at the same time.
	game.player.global_position = Vector3(3.0 if _host else -3.0, 1.0, 11.0)
	for i in 50:
		game._on_dig(SPOTS[i % 2] + Vector3(randf_range(-2.5, 2.5), -randf() * 4.0, randf_range(-2.5, 2.5)))
		await _wait(0.02)
	await _both("digging")
	_compare()
	_expect(partner.global_position.distance_to(Vector3(-3.0 if _host else 3.0, 0.85, 11.0)) < 0.4,
		"the partner is where they stand (%s)" % partner.global_position)

	# Both collect with magnets, right between the pieces.
	game.scrap.fill(0.0)
	await _both("magnets")
	var total := _loose_kilos()
	game.owned.UP_MAGNET = 5
	game.player.global_position = SPOTS[0] + Vector3.UP * 1.5 + Vector3(0.5 if _host else -0.5, 0.0, 0.0)
	await _wait(2.0)
	game.player.global_position = Vector3(0.0, 1.0, 14.0)
	game.owned.UP_MAGNET = 0
	await _wait(0.3)
	await _both("collecting")
	_compare()
	if _host:
		# Only the host knows exactly how much lies around.
		var now: float = game.scrap_kilos() + _their_facts.scrap + _loose_kilos()
		_expect(absf(now - total) < 0.6, "no scrap gets lost or doubled (%.2f, %.2f)" % [total, now])
	_expect(game.scrap_kilos() > 0.0, "both get some of the scrap (%.1f)" % game.scrap_kilos())

	# Both want the same find.
	var prize := game.finds[0]
	game.terrain.dig(prize.position, 1.4, 5)
	var before := game.carried.size()
	await _both("prize", {"id": prize.id})
	_expect(_their_facts.id == prize.id, "finds have the same order")
	game.player.global_position = prize.position + Vector3.UP * 0.5
	await _wait(0.6)
	await _meet("grab", {})
	await _wait(0.2)
	var got := game.carried.size() - before
	await _both("grabbed", {"got": got})
	_expect(got + int(_their_facts.got) == 1, "only one of them gets the find (%d, %d)" % [got, _their_facts.got])
	_compare()

	# Selling, and buying when there is only enough money for one of them.
	var worth := game.load_value()
	var money := game.money
	await _both("goods", {"worth": worth})
	game.sell_all()
	await _wait(0.4)
	_expect(game.money == money + worth + int(_their_facts.worth), "all the money goes into one purse")
	_expect(game.load_value() == 0, "the bag is empty after selling")
	await _both("sold")
	game.money = 150
	game.owned.erase("UP_GRINDER")
	await _both("poor")
	game.buy("UP_GRINDER")
	await _wait(0.4)
	_expect(game.money == 0 and game.owned.UP_GRINDER == 1, "one grinder for 150 (%d left)" % game.money)
	await _both("bought")
	game.money = 5000
	await _both("rich")
	if _host:
		game.buy("UP_MACHINE")
	await _until(func() -> bool: return game.machine != null)
	_expect(game.machine != null, "the vehicle stands in both yards")

	# The guest drives, the host watches.
	await _both("vehicle")
	if not _host:
		game.enter_machine()
	await _until(func() -> bool: return game.driver != 0)
	_expect(game.driving == not _host, "the guest is the driver")
	if _host:
		game.enter_machine()
		await _wait(0.3)
		_expect(not game.driving, "there is only one seat")
	else:
		game.machine.pilot = func() -> Dictionary: return {"drive": 1.0, "drill": true}
		game.view.aim(0.35, -0.4)
	await _wait(2.6)
	if not _host:
		game.machine.pilot = func() -> Dictionary: return {"drive": 0.0, "drill": false}
	await _wait(0.6)
	await _both("drive", {"at": game.machine.global_position})
	_expect(game.machine.global_position.distance_to(_their_facts.at) < 0.3,
		"the vehicle is at the same place (%s, %s)" % [game.machine.global_position, _their_facts.at])
	_expect(game.machine.global_position.distance_to(Surroundings.MACHINE_SPOT) > 4.0, "the vehicle has moved")
	if not _host:
		game.leave_machine()
	await _wait(0.4)
	await _both("parked")
	_expect(game.driver == 0, "the seat is free again")
	_compare()

	# The guest leaves with something in the bag and comes back.
	if not _host:
		game.scrap = [1.0, 2.0, 3.0, 4.0]
		game.carried.assign(["TYRE"])
	await _both("leaving")
	if _host:
		await _until(func() -> bool: return not game.team.is_together())
		_expect(not game.team.is_together() and game.state == Game.State.PLAYING, "the host plays on alone")
		game.save()
		var bags: Dictionary = SaveGame.read(1).bags
		_expect(bags.size() == 1 and bags.values()[0].carried == ["TYRE"], "the bag of the guest is saved")
		await _until(func() -> bool: return game.team.is_together())
	else:
		game.to_title()
		_expect(game.team.link == Team.Link.NONE and game.multiplayer.is_server(), "the guest is alone again")
		_their_step = 0
		_my_step = 0
		if _code_file:
			return
		game.team.neighbours.listen()
		await _until(func() -> bool: return not game.team.neighbours.games.is_empty())
		var found: Dictionary = game.team.neighbours.games.values()[0]
		game.team.join_near(found.address, found.port, found.token)
		await _until(func() -> bool: return game.team.link == Team.Link.JOINED)
		_expect(is_equal_approx(game.scrap_kilos(), 10.0) and game.carried == (["TYRE"] as Array[String]), "the guest has the bag again")
		_expect(game.machine != null and game.owned.UP_GRINDER == 1, "the guest sees the vehicle and the tools again")
	if _host:
		await _wait(0.5)
		game.to_title()
	else:
		var reasons := []
		game.team.lost.connect(func(reason: String) -> void: reasons.append(reason))
		await _until(func() -> bool: return game.state == Game.State.TITLE)
		_expect(game.state == Game.State.TITLE and reasons == ["HOST_LEFT"], "the guest returns to the menu when the host leaves")


func _loose_kilos() -> float:
	var sum := 0.0
	for piece in game.loose.pieces:
		sum += piece.kilos
	return sum


## What has to be the same on both computers.
func _facts() -> Dictionary:
	var ids := game.loose.pieces.map(func(piece: LooseScrap.Piece) -> int: return piece.id)
	ids.sort()
	var finds := game.finds.map(func(find: Find) -> int: return find.id)
	return {"heap": hash(game.terrain.to_bytes()), "loose": hash(ids), "pieces": ids.size(), "finds": hash(finds),
		"money": game.money, "earned": game.earned, "owned": str(game.owned)}


func _compare() -> void:
	var mine := _facts()
	for key: String in mine:
		_expect(mine[key] == _their_facts[key], "%s is the same here and there (%s, %s)" % [key, mine[key], _their_facts[key]])


## Waits until both have come this far. Then everything that is still on its way gets a moment to arrive,
## and they exchange what they see.
func _both(step: String, more := {}) -> void:
	await _meet(step, {})
	await _wait(0.25)
	game.to_world()
	var facts := _facts().merged(more)
	facts.scrap = game.scrap_kilos()
	await _meet(step, facts)


func _meet(step: String, facts: Dictionary) -> void:
	_my_step += 1
	_tell.rpc(_my_step, facts)
	await _until(func() -> bool: return _their_step >= _my_step)
	if _their_step < _my_step:
		printerr("FAILED: the other one never reached: " + step)
		get_tree().quit(1)
		await _wait(5.0)


@rpc("any_peer", "reliable")
func _tell(step: int, facts: Dictionary) -> void:
	_their_step = step
	if not facts.is_empty():
		_their_facts = facts


func _write(path: String, text: String) -> void:
	var file := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	file.store_string(text)
	file.close()
	DirAccess.rename_absolute(path + ".tmp", path)


func _until(condition: Callable, patience := 12.0) -> void:
	var begin := Time.get_ticks_msec()
	while not condition.call() and Time.get_ticks_msec() - begin < patience * 1000.0:
		await get_tree().process_frame


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _expect(condition: bool, what: String) -> void:
	if not condition:
		_failures += 1
		printerr("FAILED: " + what)

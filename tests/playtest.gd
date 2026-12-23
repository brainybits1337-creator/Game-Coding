extends Node
## Plays whole nights with a simple bot, much faster than real time.
## godot --headless res://tests/playtest.tscn -- --runs=6 [--shots=folder]

const GameScene := preload("res://scenes/game.tscn")
const DELTA := 1.0 / 60.0

var game: Game
var _aim := Vector2.RIGHT


func _ready() -> void:
	var runs := 6
	var folder := ""
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--runs="):
			runs = int(argument.trim_prefix("--runs="))
		elif argument.begins_with("--shots="):
			folder = argument.trim_prefix("--shots=")
	game = GameScene.instantiate()
	add_child(game)
	game.set_process(false)
	await _capture(folder, "title")
	var failures := _check_rules()
	for run in runs:
		seed(run + 1)
		failures += await _play(run, folder if run == 0 else "")
	print("PLAYTEST %s" % ("OK" if failures == 0 else "FAILED (%d)" % failures))
	get_tree().quit(1 if failures else 0)


func _check_rules() -> int:
	var failures := 0
	# Without any action the light has to run out before dawn.
	game.start()
	game.player.pilot = func() -> Dictionary:
		return {"move": Vector2.ZERO, "aim": Vector2.ZERO, "shoot": false, "dash": false}
	while game.state == Game.State.PLAYING:
		game.step(DELTA)
	failures += _expect(not game.won and game.time < 100.0, "idle player loses (%.0f s)" % game.time)
	# Surviving until the end of the night wins.
	game.start()
	game.player.pilot = _pilot
	game.time = Game.NIGHT - DELTA / 2.0
	game.step(DELTA)
	failures += _expect(game.state == Game.State.OVER and game.won, "dawn wins the run")
	game.start()
	failures += _expect(game.enemies.is_empty() and game.level == 1 and game.time == 0.0, "restart resets")
	for key: String in Upgrades.LIMITS:
		Upgrades.apply(key, game.player)
		failures += _expect(tr(key) != key and tr(key + "_D") != key + "_D", "text for " + key)
	return failures


func _play(run: int, folder: String) -> int:
	game.start()
	game.player.pilot = _pilot
	var slowest := 0
	var most := 0
	var frame := 0
	while game.state != Game.State.OVER:
		if game.state == Game.State.CHOOSING:
			if game.level == 3:
				await _capture(folder, "upgrade")
			game.choose_upgrade(Upgrades.pick(game.taken, 1)[0])
		var begin := Time.get_ticks_usec()
		game.step(DELTA)
		slowest = maxi(slowest, Time.get_ticks_usec() - begin)
		most = maxi(most, game.enemies.size())
		frame += 1
		if frame % 600 == 0:
			await get_tree().process_frame
		if folder != "" and frame in [600, 2400, 6000, 10800, 14700]:
			await _capture(folder, "play_%03d" % int(game.time))
	await _capture(folder, "end")
	print("run %d: %s after %s, level %d, %d kills, max %d enemies, slowest step %.1f ms" % [
		run + 1, "won" if game.won else "lost", Hud.format_time(game.time),
		game.level, game.kills, most, slowest / 1000.0])
	return _expect(game.kills > 0, "bot defeats enemies")


## Keeps away from enemies, collects embers and shoots at the closest target.
func _pilot() -> Dictionary:
	var here := game.player.position
	var flee := Vector2.ZERO
	var nearest: Enemy = null
	var distance := 480.0
	for enemy in game.enemies:
		var gap := here.distance_to(enemy.position) - enemy.radius
		if gap < 190.0:
			flee += (here - enemy.position).normalized() * (190.0 - gap) / 60.0
		if gap < distance:
			distance = gap
			nearest = enemy
	for shot in game.shots:
		if shot.hostile and here.distance_to(shot.position) < 90.0:
			flee += shot.velocity.normalized().orthogonal() * 1.5
	var goal := Vector2.ZERO
	var closest := 420.0
	for ember in game.embers:
		var gap := here.distance_to(ember.position)
		if gap < closest:
			closest = gap
			goal = (ember.position - here).normalized()
	if nearest:
		_aim = (nearest.position - here).normalized()
	return {
		"move": (flee + goal).limit_length(1.0),
		"aim": _aim,
		"shoot": nearest != null,
		"dash": distance < 35.0,
	}


func _expect(condition: bool, what: String) -> int:
	if not condition:
		printerr("FAILED: " + what)
	return 0 if condition else 1


func _capture(folder: String, title: String) -> void:
	if folder == "":
		return
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(folder.path_join(title + ".png"))

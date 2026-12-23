class_name Game
extends Node2D
## Runs one night: spawning, collisions, levelling, winning and losing.

enum State { TITLE, PLAYING, CHOOSING, PAUSED, OVER }

const NIGHT := 300.0
const BOSS_TIME := 240.0
const MAX_ENEMIES := 90
const SPARK_SPEED := 760.0
const SPIT_SPEED := 230.0
const SPIT_DAMAGE := 10.0
const SAVE_PATH := "user://save.cfg"

var state := State.TITLE
var time := 0.0
var kills := 0
var level := 1
var xp := 0
var best := 0.0
var won := false
var player: Player
var enemies: Array[Enemy] = []
var shots: Array[Projectile] = []
var embers: Array[Ember] = []
var taken := {}
var hud := Hud.new()

var _world := Node2D.new()
var _ground := Ground.new()
var _camera := Camera2D.new()
var _darkness := CanvasModulate.new()
var _spawn_wait := 0.0
var _shake := 0.0
var _boss_spawned := false


func _ready() -> void:
	_darkness.color = Color(0.05, 0.05, 0.085)
	add_child(_darkness)
	add_child(_ground)
	add_child(_world)
	add_child(_camera)
	add_child(hud)
	hud.start_pressed.connect(start)
	hud.resume_pressed.connect(_resume)
	hud.upgrade_chosen.connect(choose_upgrade)
	_load_best()
	_reset()
	hud.show_title()


func _process(delta: float) -> void:
	if Input.is_action_just_pressed("fullscreen"):
		var full := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
		DisplayServer.window_set_mode(
			DisplayServer.WINDOW_MODE_WINDOWED if full else DisplayServer.WINDOW_MODE_FULLSCREEN)
	if Input.is_action_just_pressed("pause"):
		if state == State.PLAYING:
			state = State.PAUSED
			hud.show_pause()
		elif state == State.PAUSED:
			_resume()
	step(minf(delta, 0.05))


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and state == State.PLAYING:
		state = State.PAUSED
		hud.show_pause()


func start() -> void:
	_reset()
	state = State.PLAYING
	hud.hide_menu()


## Advances the simulation. Tests call this directly to run faster than real time.
func step(delta: float) -> void:
	if state == State.PLAYING:
		time += delta
		player.step(delta)
		_spawn(delta)
		_step_enemies(delta)
		_step_shots(delta)
		_step_embers(delta)
		hud.update_status(player, float(xp) / xp_needed(), level, NIGHT - time)
		if state == State.PLAYING and time >= NIGHT:
			_finish(true)
	_shake = maxf(_shake - delta * 30.0, 0.0)
	_camera.position = player.position
	_camera.offset = Vector2(randf_range(-1, 1), randf_range(-1, 1)) * _shake
	_ground.follow(player.position, get_viewport_rect().size)


func xp_needed() -> int:
	return 5 + level * 4


func choose_upgrade(key: String) -> void:
	taken[key] = taken.get(key, 0) + 1
	Upgrades.apply(key, player)
	player.safe_time = maxf(player.safe_time, 0.5)
	state = State.PLAYING
	hud.hide_menu()


func _reset() -> void:
	for child in _world.get_children():
		child.queue_free()
	enemies.clear()
	shots.clear()
	embers.clear()
	taken.clear()
	time = 0.0
	kills = 0
	level = 1
	xp = 0
	won = false
	_spawn_wait = 1.0
	_boss_spawned = false
	player = Player.new()
	player.fired.connect(_on_fired)
	player.died.connect(_finish.bind(false))
	_world.add_child(player)


func _resume() -> void:
	state = State.PLAYING
	hud.hide_menu()


func _finish(victory: bool) -> void:
	if state == State.OVER:
		return
	state = State.OVER
	won = victory
	best = maxf(best, time)
	_save_best()
	Sfx.play("win" if victory else "lose")
	hud.show_end(victory, time, kills, best)


func _spawn(delta: float) -> void:
	if time >= BOSS_TIME and not _boss_spawned:
		_boss_spawned = true
		_add_enemy("boss")
		hud.notice("BOSS")
		Sfx.play("boss")
	_spawn_wait -= delta
	if _spawn_wait > 0.0 or enemies.size() >= MAX_ENEMIES:
		return
	_spawn_wait = lerpf(1.25, 0.3, minf(time / BOSS_TIME, 1.0))
	var roll := randf()
	if time > 90.0 and roll < 0.07:
		_add_enemy("brute")
	elif time > 60.0 and roll < 0.2:
		_add_enemy("spitter")
	elif time > 25.0 and roll < 0.45:
		_add_enemy("runner")
	else:
		_add_enemy("shade")


func _add_enemy(type: String) -> void:
	var enemy := Enemy.create(type, 1.0 if type == "boss" else 1.0 + time / 150.0)
	enemy.position = player.position + Vector2.from_angle(randf() * TAU) * randf_range(620.0, 760.0)
	enemy.spat.connect(_on_spat)
	enemies.append(enemy)
	_world.add_child(enemy)


func _step_enemies(delta: float) -> void:
	for i in range(enemies.size() - 1, -1, -1):
		var enemy := enemies[i]
		enemy.step(delta, player.position)
		# Comparing with one random neighbour per frame is enough to keep packs apart.
		var other: Enemy = enemies.pick_random()
		var gap := enemy.position - other.position
		var overlap := enemy.radius + other.radius - gap.length()
		if other != enemy and overlap > 0.0 and enemy.type != "boss":
			enemy.push += gap.normalized() * overlap * 6.0

		var distance := enemy.position.distance_to(player.position)
		if distance > 1500.0 and enemy.type != "boss":
			enemies.remove_at(i)
			enemy.queue_free()
		elif distance < enemy.radius + Player.RADIUS:
			if player.dash_left > 0.0 and player.dash_damage > 0.0:
				if enemy.burn_wait <= 0.0:
					enemy.burn_wait = Player.DASH_TIME
					_damage(enemy, player.dash_damage, player.velocity.normalized())
			else:
				_hurt_player(enemy.hurt, enemy.position)


func _step_shots(delta: float) -> void:
	for i in range(shots.size() - 1, -1, -1):
		var shot := shots[i]
		var alive := shot.step(delta)
		if shot.hostile:
			if alive and shot.position.distance_to(player.position) < Player.RADIUS + 7.0:
				alive = not _hurt_player(shot.damage, shot.position)
		elif alive:
			alive = _hit_enemies(shot)
		if not alive:
			shots.remove_at(i)
			shot.queue_free()


func _hit_enemies(shot: Projectile) -> bool:
	for enemy: Enemy in enemies.duplicate():
		if shot.struck.has(enemy.get_instance_id()):
			continue
		if shot.position.distance_squared_to(enemy.position) > pow(enemy.radius + 7.0, 2.0):
			continue
		shot.struck[enemy.get_instance_id()] = true
		_damage(enemy, shot.damage, shot.velocity.normalized())
		if shot.pierce <= 0:
			return false
		shot.pierce -= 1
	return true


func _damage(enemy: Enemy, amount: float, direction: Vector2) -> void:
	if not enemy.take(amount, direction):
		Sfx.play("hit")
		return
	kills += 1
	Sfx.play("kill")
	for i in enemy.embers:
		var ember := Ember.new()
		ember.position = enemy.position
		embers.append(ember)
		_world.add_child(ember)
	if enemy.type == "boss":
		_shake = 22.0
	enemies.erase(enemy)
	enemy.queue_free()


func _step_embers(delta: float) -> void:
	for i in range(embers.size() - 1, -1, -1):
		var ember := embers[i]
		var collected := ember.step(delta, player)
		if collected:
			player.feed(Ember.LIGHT)
			xp += 1
			Sfx.play("ember")
		if collected or ember.life <= 0.0:
			embers.remove_at(i)
			ember.queue_free()
	if state == State.PLAYING and xp >= xp_needed():
		_level_up()


func _level_up() -> void:
	var options := Upgrades.pick(taken, 3)
	xp -= xp_needed()
	level += 1
	if options.is_empty():
		return
	state = State.CHOOSING
	Sfx.play("level")
	hud.show_upgrades(options)


func _hurt_player(amount: float, from: Vector2) -> bool:
	if state != State.PLAYING or not player.hurt(amount, from):
		return false
	_shake = 10.0
	Sfx.play("hurt")
	if player.light <= 0.0:
		_finish(false)
	return true


func _on_fired(origin: Vector2, direction: Vector2) -> void:
	Sfx.play("shoot")
	for i in player.shots:
		var angle := (i - (player.shots - 1) / 2.0) * 0.14
		_add_shot(Projectile.create(
			origin, direction.rotated(angle) * SPARK_SPEED, player.damage, player.pierce, false))


func _on_spat(origin: Vector2, direction: Vector2) -> void:
	_add_shot(Projectile.create(origin, direction * SPIT_SPEED, SPIT_DAMAGE, 0, true))


func _add_shot(shot: Projectile) -> void:
	shots.append(shot)
	_world.add_child(shot)


func _load_best() -> void:
	var save := ConfigFile.new()
	if save.load(SAVE_PATH) == OK:
		best = save.get_value("score", "best_time", 0.0)


func _save_best() -> void:
	var save := ConfigFile.new()
	save.set_value("score", "best_time", best)
	save.save(SAVE_PATH)

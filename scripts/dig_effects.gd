class_name DigEffects
extends Node3D
## Flying bits, the sparks of the grinder and the dust in front of the vacuum. Every player has a set of these.

## Belongs in front of the nozzle, so it is placed by whoever holds the vacuum.
var stream := CPUParticles3D.new()

var _bits := CPUParticles3D.new()
var _sparks := CPUParticles3D.new()


func _ready() -> void:
	_build_bits()
	_build_sparks()
	_build_stream()


## Something breaks out of the heap at `point`, on the side that looks to `eyes`.
func hit(point: Vector3, eyes: Vector3, grinding: bool) -> void:
	_bits.global_position = point
	_bits.mesh = Junk.mesh("bits_%d" % Terrain.layer_at(point))
	_bits.restart()
	if grinding and not point.is_equal_approx(eyes):
		_sparks.look_at_from_position(point, eyes, Vector3.UP if absf((eyes - point).normalized().y) < 0.99 else Vector3.RIGHT)
		_sparks.restart()


## Bits of the things that are dug out.
func _build_bits() -> void:
	_bits.mesh = Junk.mesh("bits_0")
	_bits.material_override = Junk.create_material()
	_bits.emitting = false
	_bits.one_shot = true
	_bits.explosiveness = 1.0
	_bits.amount = 8
	_bits.lifetime = 0.7
	_bits.particle_flag_rotate_y = true
	_bits.angle_max = 360.0
	_bits.angular_velocity_min = -400.0
	_bits.angular_velocity_max = 400.0
	_bits.direction = Vector3.UP
	_bits.spread = 80.0
	_bits.initial_velocity_min = 1.5
	_bits.initial_velocity_max = 4.0
	_bits.gravity = Vector3.DOWN * 12.0
	add_child(_bits)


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
	stream.mesh = speck
	stream.emitting = false
	stream.local_coords = true
	stream.amount = 34
	stream.lifetime = 0.42
	stream.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	stream.emission_sphere_radius = 1.1
	stream.position = Vector3(-0.3, -0.25, -5.0)
	stream.direction = Vector3.BACK
	stream.spread = 3.0
	stream.gravity = Vector3.ZERO
	stream.initial_velocity_min = 9.0
	stream.initial_velocity_max = 11.0

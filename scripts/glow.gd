class_name Glow
extends Sprite2D
## A soft additive glow that stays visible in the dark.

static var _texture: GradientTexture2D
static var _material: CanvasItemMaterial


static func texture_radial() -> GradientTexture2D:
	if _texture == null:
		var gradient := Gradient.new()
		gradient.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
		gradient.colors = PackedColorArray([
			Color.WHITE, Color(0.45, 0.45, 0.45), Color(0, 0, 0, 0)])
		_texture = GradientTexture2D.new()
		_texture.gradient = gradient
		_texture.fill = GradientTexture2D.FILL_RADIAL
		_texture.fill_from = Vector2(0.5, 0.5)
		_texture.fill_to = Vector2(1.0, 0.5)
		_texture.width = 256
		_texture.height = 256
	return _texture


static func create(radius: float, color: Color) -> Glow:
	if _material == null:
		_material = CanvasItemMaterial.new()
		_material.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		_material.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	var glow := Glow.new()
	glow.texture = texture_radial()
	glow.material = _material
	glow.modulate = color
	glow.set_radius(radius)
	return glow


func set_radius(radius: float) -> void:
	scale = Vector2.ONE * radius / 128.0

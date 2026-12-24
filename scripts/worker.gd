class_name Worker
extends Node3D
## A person as others see them.

var look := {}
## Builds only the arms. That is what players see of themselves.
var only_arms := false
var motion := Motion.new(self)

var _skeleton := Skeleton3D.new()
var _skin := Skin.new()
## Every part of the outfit with everything that decides how it looks, so that only changes are built again.
var _parts := {}
var _built := {}
var _points := PackedVector3Array()


func _ready() -> void:
	add_child(_skeleton)
	dress(look)


func _process(delta: float) -> void:
	if is_visible_in_tree() and not only_arms:
		motion.update(delta)


## Puts on other clothes, or becomes another person.
func dress(new_look: Dictionary) -> void:
	look = Looks.repair(new_look)
	var body := [look.body, look.face, look.build, look.age]
	if _built.get("body") != body:
		_built = {"body": body}
		_points = Tailor.measure(look)
		_grow_bones(Tailor.joints(_points))

	var top: String = Looks.TOPS[look.top]
	var trousers: String = Looks.TROUSERS[look.trousers]
	var hat: String = Looks.HATS[look.hat]
	var tone: Color = Looks.HAIR_COLORS[look.hair_color]
	var white := Color.WHITE
	var bare := [["skin_head", white], ["skin_neck", white]]
	if look.gloves == 0:
		bare.append(["skin_hands", white])
	if top == "shirt":
		bare.append(["skin_arms", white])
	if only_arms:
		bare = bare.slice(2)
	_wear("skin", bare, [look.skin, look.beard, look.hair_color], func() -> Material: return Tailor.skin_material(look),
		{} if only_arms else {"hat": hat})

	var over := []
	if trousers == "dungarees":
		if top == "jacket":
			trousers = "dungarees_low"
		else:
			over.append("dungarees")
	if look.vest > 0:
		over.append("vest")
	var clothes := [
		[top, Looks.COLORS[look.top_color], over],
		[trousers, Looks.COLORS[look.trousers_color], ["vest"] if look.vest > 0 else []],
		[Looks.SHOES[look.shoes], white]]
	if look.vest > 0:
		clothes.append(["vest", Looks.VESTS[look.vest - 1]])
	if only_arms:
		clothes = clothes.slice(0, 1)
	if look.gloves > 0:
		clothes.append(["gloves", Looks.GLOVES[look.gloves - 1]])
	if only_arms:
		_wear("clothes", clothes, [], Tailor.clothes_material, {"arms": true})
		return
	if hat not in ["", "helmet"]:
		clothes.append([hat, Looks.COLORS[look.hat_color]])
	if hat == "cap":
		clothes.append(["cap_brim", Looks.COLORS[look.hat_color]])
	_wear("clothes", clothes, [], Tailor.clothes_material)

	_wear("eyes", [["eyes", white]], [], Tailor.eye_material, {"place": Rect2(look.eyes / 6.0, 0.0, 1.0 / 6.0, 1.0)})
	_wear("lines", [["brows_%d" % look.brows, tone.darkened(0.2)], ["lashes", Color(0.12, 0.1, 0.1)]], [], Tailor.hair_material.bind("lines"))
	var style: String = "hair_" + Looks.HAIR[look.hair]
	_wear("hair", [[style, tone]] if look.hair > 0 else [], [], Tailor.hair_material.bind(style), {"hat": hat})
	var beard: String = Looks.BEARDS[look.beard]
	_wear("beard", [["beard_" + beard, tone]] if look.beard > 1 else [], [], Tailor.beard_material)

	motion.helmet = Tailor.rim(_points, "helmet") if hat == "helmet" else null
	motion.helmet_color = Looks.COLORS[look.hat_color]
	var size: float = Looks.SIZES[look.size]
	_skeleton.scale = Vector3.ONE * size
	_skeleton.position.y = -_parts.clothes.mesh.get_aabb().position.y * size


## Sews one part of the outfit again if something about it has changed.
func _wear(part: String, pieces: Array, more: Array, material: Callable, how := {}) -> void:
	var recipe := [pieces, more, how]
	if _built.get(part) == recipe:
		return
	_built[part] = recipe
	if not _parts.has(part):
		_parts[part] = MeshInstance3D.new()
		_skeleton.add_child(_parts[part])
		_parts[part].skeleton = _parts[part].get_path_to(_skeleton)
	_parts[part].mesh = Tailor.sew(_points, pieces, material.call(), how) if pieces else null
	_parts[part].skin = _skin
	if only_arms:
		_parts[part].cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _grow_bones(places: Array[Vector3]) -> void:
	var bones := Tailor.bones()
	_skeleton.clear_bones()
	_skin = Skin.new()
	for i in bones.size():
		var parent := int(bones[i][1])
		_skeleton.add_bone(bones[i][0])
		_skeleton.set_bone_parent(i, parent)
		_skeleton.set_bone_rest(i, Transform3D(Basis.IDENTITY, places[i * 2] - (places[parent * 2] if parent >= 0 else Vector3.ZERO)))
		_skin.add_bind(i, Transform3D(Basis.IDENTITY, -places[i * 2]))
	_skeleton.reset_bone_poses()
	motion.learn(_skeleton, places)

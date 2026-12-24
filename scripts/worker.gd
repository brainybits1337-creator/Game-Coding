class_name Worker
extends Node3D
## A person as others see them.

var look := {}


func _ready() -> void:
	var body := MeshInstance3D.new()
	body.mesh = CapsuleMesh.new()
	body.position.y = 1.0
	add_child(body)

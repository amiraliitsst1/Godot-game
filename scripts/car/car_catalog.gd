class_name CarCatalog
extends RefCounted
## The cars the player can choose, the saved choice and the model builder
## shared by the garage and the game. To add a car later, add its FBX to the
## project and one entry to CARS.

const SAVE_PATH := "user://garage.cfg"
const DEFAULT_ID := "dena"

## "traffic_id" is the model name TrafficMaterials knows; empty for the Dena.
## speed, accel and handling are the garage bars (0..1). Every car drives with
## the same physics for now, so the bars are the same.
const CARS: Array[Dictionary] = [
	{"id": "dena", "name": "DENA PLUS", "path": "res://assets/models/car/dena-shop.FBX", "traffic_id": "",
		"speed": 0.9, "accel": 0.9, "handling": 0.95},
	{"id": "405", "name": "PEUGEOT 405 SLX", "path": "res://assets/models/traffic/405slx.FBX", "traffic_id": "405slx",
		"speed": 0.9, "accel": 0.9, "handling": 0.95},
	{"id": "pride", "name": "PRIDE 132", "path": "res://assets/models/traffic/132.FBX", "traffic_id": "132",
		"speed": 0.9, "accel": 0.9, "handling": 0.95},
	{"id": "206", "name": "PEUGEOT 206", "path": "res://assets/models/traffic/206h.FBX", "traffic_id": "206h",
		"speed": 0.9, "accel": 0.9, "handling": 0.95},
	{"id": "l90", "name": "TONDAR 90 (L90)", "path": "res://assets/models/traffic/L90.FBX", "traffic_id": "L90",
		"speed": 0.9, "accel": 0.9, "handling": 0.95},
	{"id": "nasim", "name": "SAIPA NASIM", "path": "res://assets/models/traffic/saipa nasim.FBX",
		"traffic_id": "saipa nasim", "speed": 0.9, "accel": 0.9, "handling": 0.95},
	{"id": "zamyad", "name": "ZAMYAD PICKUP", "path": "res://assets/models/traffic/zamyad.FBX",
		"traffic_id": "zamyad", "speed": 0.9, "accel": 0.9, "handling": 0.95},
]


static func index_of(id: String) -> int:
	for i in CARS.size():
		if String(CARS[i]["id"]) == id:
			return i
	return 0


static func get_car(id: String) -> Dictionary:
	return CARS[index_of(id)]


## The saved choice; the Dena Plus when nothing valid is saved.
static func selected_id() -> String:
	var config := ConfigFile.new()
	if config.load(SAVE_PATH) != OK:
		return DEFAULT_ID
	var id := String(config.get_value("garage", "car", DEFAULT_ID))
	return String(CARS[index_of(id)]["id"])


static func select(id: String) -> void:
	var config := ConfigFile.new()
	config.load(SAVE_PATH)
	config.set_value("garage", "car", id)
	var error := config.save(SAVE_PATH)
	if error != OK:
		push_warning("CarCatalog: could not save the selected car (error %d)" % error)


## A new instance of the car model with its materials. Front points to +Z.
static func build_model(id: String) -> Node3D:
	var car := get_car(id)
	var packed := load(String(car["path"])) as PackedScene
	if packed == null:
		return null
	var model := packed.instantiate() as Node3D
	var traffic_id := String(car["traffic_id"])
	if traffic_id == "":
		CarMaterials.apply_to(model, CarMaterials.WHITE_PAINT)
	else:
		# The 405 archive holds a collision box that would hide the car.
		var helper := model.find_child("collider", true, false)
		if helper != null:
			helper.get_parent().remove_child(helper)
			helper.free()
		TrafficMaterials.apply_to(model, traffic_id, TrafficMaterials.WHITE_PAINT)
	return model


## Puts each wheel of a traffic model (tyre, rim and hub cap) under a pivot at
## its centre, so it can spin and steer. model must be a child of space, and
## both must be in the tree. Returns front left, front right, rear left, rear
## right (+X is left, +Z is front), or an empty array if a wheel is missing.
static func make_wheels(model: Node3D, space: Node3D) -> Array[Node3D]:
	var to_space := space.global_transform.affine_inverse()
	var meshes: Array[MeshInstance3D] = []
	var boxes: Array[AABB] = []
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := node as MeshInstance3D
		if mesh_instance.mesh == null:
			continue
		meshes.append(mesh_instance)
		boxes.append(to_space * mesh_instance.global_transform * mesh_instance.mesh.get_aabb())

	var tyres: Array[int] = [-1, -1, -1, -1]
	for i in meshes.size():
		var label := String(meshes[i].name).to_lower()
		if not (label.begins_with("tire") or label.begins_with("wheel") or label.begins_with("cylinder")):
			continue
		var box := boxes[i]
		if box.size.y < 0.35 or box.size.y > 0.95:
			continue
		var centre := box.get_center()
		var slot := (0 if centre.z > 0.0 else 2) + (0 if centre.x > 0.0 else 1)
		if tyres[slot] < 0 or box.size.y > boxes[tyres[slot]].size.y:
			tyres[slot] = i

	var pivots: Array[Node3D] = []
	if tyres.has(-1):
		return pivots
	for slot in 4:
		var tyre := boxes[tyres[slot]]
		var centre := tyre.get_center()
		var pivot := Node3D.new()
		pivot.name = "WheelPivot%d" % slot
		model.add_child(pivot)
		pivot.global_transform = space.global_transform * Transform3D(Basis.IDENTITY, centre)
		for i in meshes.size():
			var box := boxes[i]
			var offset := box.get_center() - centre
			var biggest := maxf(box.size.x, maxf(box.size.y, box.size.z))
			if absf(offset.x) < 0.25 and Vector2(offset.y, offset.z).length() < 0.15 and biggest <= tyre.size.y + 0.04:
				meshes[i].reparent(pivot, true)
		pivots.append(pivot)
	return pivots

class_name CarCatalog
extends RefCounted
## The cars the player can choose, the saved choice and the model builder
## shared by the garage and the game. To add a car later, add its FBX to the
## project and one entry to CARS.

const SAVE_PATH := "user://garage.cfg"
const DEFAULT_ID := "dena"

## "traffic_id" is the model name TrafficMaterials knows; empty for the Dena.
## The performance values multiply the PlayerCar settings, so the Dena Plus
## (all 1.0) keeps its tuning. "pitch" and "volume_db" shape the engine sound.
## These are game values, not factory data.
const CARS: Array[Dictionary] = [
	{"id": "dena", "name": "DENA PLUS", "path": "res://assets/models/car/dena-shop.FBX", "traffic_id": "",
		"speed": 1.0, "power": 1.0, "traction": 1.0, "brake": 1.0, "handling": 1.0,
		"pitch": 1.0, "volume_db": 0.0},
	{"id": "405", "name": "PEUGEOT 405 SLX", "path": "res://assets/models/traffic/405slx.FBX", "traffic_id": "405slx",
		"speed": 0.92, "power": 0.83, "traction": 0.9, "brake": 0.91, "handling": 0.93,
		"pitch": 0.9, "volume_db": 0.0},
	{"id": "pride", "name": "PRIDE 132", "path": "res://assets/models/traffic/132.FBX", "traffic_id": "132",
		"speed": 0.775, "power": 0.65, "traction": 0.78, "brake": 0.78, "handling": 0.9,
		"pitch": 1.18, "volume_db": -1.5},
	{"id": "206", "name": "PEUGEOT 206", "path": "res://assets/models/traffic/206h.FBX", "traffic_id": "206h",
		"speed": 0.9, "power": 0.82, "traction": 0.91, "brake": 0.96, "handling": 1.05,
		"pitch": 1.1, "volume_db": -1.0},
	{"id": "l90", "name": "TONDAR 90 (L90)", "path": "res://assets/models/traffic/L90.FBX", "traffic_id": "L90",
		"speed": 0.86, "power": 0.75, "traction": 0.84, "brake": 0.91, "handling": 0.88,
		"pitch": 0.95, "volume_db": -1.0},
	{"id": "nasim", "name": "SAIPA NASIM", "path": "res://assets/models/traffic/saipa nasim.FBX", "traffic_id": "saipa nasim",
		"speed": 0.735, "power": 0.58, "traction": 0.74, "brake": 0.74, "handling": 0.84,
		"pitch": 1.25, "volume_db": -2.0},
	{"id": "zamyad", "name": "ZAMYAD PICKUP", "path": "res://assets/models/traffic/zamyad.FBX", "traffic_id": "zamyad",
		"speed": 0.625, "power": 0.45, "traction": 0.6, "brake": 0.65, "handling": 0.7,
		"pitch": 0.74, "volume_db": 1.0},
]

## Paint colours to choose from: entries of TrafficMaterials.PALETTE.
const COLOR_COUNT := 10
## Half size of the Dena Plus collision box (width, length) in metres.
const DENA_HALF_SIZE := Vector2(0.92, 2.2)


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


## Half width and half length of the car body, used for every collision.
static func half_size(id: String) -> Vector2:
	var traffic_id := String(get_car(id)["traffic_id"])
	if traffic_id == "":
		return DENA_HALF_SIZE
	# The same measured sizes the traffic uses for these models.
	var spec: Dictionary = TrafficCar.MODEL_SPECS[traffic_id]
	return Vector2(float(spec["half_width"]), float(spec["half_length"]))


## Real performance of a car in this game: top speed (km/h), 0-100 km/h time
## (seconds, without gear changes) and the three garage bars (0..1).
static func stats(id: String) -> Dictionary:
	var base := PlayerCar.new()
	var base_time := _time_to_100(base)
	base.apply_car(id)
	var time := _time_to_100(base)
	var result := {
		"top_kmh": base.max_speed * 3.6,
		"time_100": time,
		"speed": clampf(base.max_speed * 3.6 / 300.0, 0.0, 1.0),
		"accel": clampf(0.95 * base_time / time, 0.0, 1.0),
		"handling": clampf(base.max_side_speed / 18.0, 0.0, 1.0),
	}
	base.free()
	return result


static func _time_to_100(car: PlayerCar) -> float:
	var speed := 0.0
	var time := 0.0
	var step := 1.0 / 60.0
	while speed < 100.0 / 3.6 and time < 60.0:
		var pull := minf(car.traction_acceleration, car.power_to_mass / maxf(speed, 1.0))
		speed += (pull - car.rolling_resistance - car.air_drag * speed * speed) * step
		time += step
	return time


static func color_index(id: String) -> int:
	var config := ConfigFile.new()
	if config.load(SAVE_PATH) != OK:
		return 0
	return clampi(int(config.get_value("colors", id, 0)), 0, COLOR_COUNT - 1)


static func set_color(id: String, index: int) -> void:
	var config := ConfigFile.new()
	config.load(SAVE_PATH)
	config.set_value("colors", id, index)
	var error := config.save(SAVE_PATH)
	if error != OK:
		push_warning("CarCatalog: could not save the colour (error %d)" % error)


static func color_of(index: int) -> Color:
	return TrafficMaterials.PALETTE[index][0] as Color


## Paints the body of model with the saved colour of the car. Only surfaces
## with the body paint material change; glass, lamps, tyres and trim stay.
static func paint(model: Node, id: String) -> void:
	var traffic_id := String(get_car(id)["traffic_id"])
	var index := color_index(id)
	var key := "Dena_CarPaint"
	var material: Material
	if traffic_id == "":
		var body := CarMaterials._paint(CarMaterials.WHITE_PAINT if index == 0 else color_of(index))
		if index != 0:
			body.metallic = float(TrafficMaterials.PALETTE[index][1])
			body.roughness = float(TrafficMaterials.PALETTE[index][2])
		body.resource_name = key
		material = body
	else:
		# The Zamyad paints its textured livery shell.
		key = String(TrafficMaterials.BODY_KEYS.get(traffic_id, "03 - Default"))
		material = TrafficMaterials.material_for(traffic_id, key,
				TrafficMaterials.WHITE_PAINT if index == 0 else color_of(index))
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := node as MeshInstance3D
		if mesh_instance.mesh == null:
			continue
		for surface in mesh_instance.mesh.get_surface_count():
			var active := mesh_instance.get_active_material(surface)
			if active != null and active.resource_name == key:
				mesh_instance.set_surface_override_material(surface, material)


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
	paint(model, id)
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

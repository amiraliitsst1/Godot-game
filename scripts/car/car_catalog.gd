class_name CarCatalog
extends RefCounted
## The cars the player can choose, the saved choice and the model builder
## shared by the garage and the game. To add a car later, add its FBX to the
## project and one entry to CARS.

## The model built into the player scene.
const DEFAULT_ID := "dena"
## The car every player owns from the start.
const STARTER_ID := "pride"

## "traffic_id" is the model name TrafficMaterials knows; empty for the Dena.
## The performance values multiply the PlayerCar settings, so the Dena Plus
## (all 1.0) keeps its tuning. "weight" makes heavier cars steer and answer
## a little slower. "pitch" and "volume_db" shape the engine sound.
## These are game values, not factory data.
const CARS: Array[Dictionary] = [
	{"id": "dena", "price": 12000, "name": "دنا پلاس", "path": "res://assets/models/car/dena-shop.FBX", "traffic_id": "",
		"speed": 1.0, "power": 1.0, "traction": 1.0, "brake": 1.0, "handling": 1.0, "weight": 1.0,
		"pitch": 1.0, "volume_db": 0.0},
	{"id": "405", "price": 9000, "name": "پژو ۴۰۵", "path": "res://assets/models/traffic/405slx.FBX", "traffic_id": "405slx",
		"speed": 0.92, "power": 0.83, "traction": 0.9, "brake": 0.91, "handling": 0.93, "weight": 1.08,
		"pitch": 0.9, "volume_db": 0.0},
	{"id": "pride", "price": 0, "name": "پراید ۱۳۲", "path": "res://assets/models/traffic/132.FBX", "traffic_id": "132",
		"speed": 0.775, "power": 0.65, "traction": 0.78, "brake": 0.78, "handling": 0.9, "weight": 0.86,
		"pitch": 1.18, "volume_db": -1.5},
	{"id": "206", "price": 7000, "name": "پژو ۲۰۶", "path": "res://assets/models/traffic/206h.FBX", "traffic_id": "206h",
		"speed": 0.9, "power": 0.82, "traction": 0.91, "brake": 0.96, "handling": 1.05, "weight": 0.92,
		"pitch": 1.1, "volume_db": -1.0},
	{"id": "l90", "price": 5000, "name": "تندر ۹۰", "path": "res://assets/models/traffic/L90.FBX", "traffic_id": "L90",
		"speed": 0.86, "power": 0.75, "traction": 0.84, "brake": 0.91, "handling": 0.88, "weight": 1.02,
		"pitch": 0.95, "volume_db": -1.0},
	{"id": "nasim", "price": 2500, "name": "سایپا نسیم", "path": "res://assets/models/traffic/saipa nasim.FBX", "traffic_id": "saipa nasim",
		"speed": 0.735, "power": 0.58, "traction": 0.74, "brake": 0.74, "handling": 0.84, "weight": 0.84,
		"pitch": 1.25, "volume_db": -2.0},
	{"id": "zamyad", "price": 1500, "name": "زامیاد", "path": "res://assets/models/traffic/zamyad.FBX", "traffic_id": "zamyad",
		"speed": 0.625, "power": 0.45, "traction": 0.6, "brake": 0.65, "handling": 0.7, "weight": 1.35,
		"pitch": 0.74, "volume_db": 1.0},
]

## Paint colours to choose from: [colour, metallic, roughness]. The first ten
## match TrafficMaterials.PALETTE; entry 0 is the original white.
const COLORS: Array = [
	[Color(0.92, 0.93, 0.94), 0.0, 0.24],    # white
	[Color(0.62, 0.64, 0.67), 0.55, 0.30],   # silver
	[Color(0.30, 0.32, 0.35), 0.25, 0.26],   # grey
	[Color(0.025, 0.028, 0.032), 0.1, 0.22], # black
	[Color(0.52, 0.035, 0.035), 0.1, 0.24],  # dark red
	[Color(0.045, 0.16, 0.42), 0.15, 0.24],  # blue
	[Color(0.035, 0.17, 0.10), 0.15, 0.24],  # dark green
	[Color(0.03, 0.06, 0.16), 0.2, 0.24],    # navy
	[Color(0.66, 0.60, 0.47), 0.3, 0.28],    # champagne
	[Color(0.25, 0.15, 0.09), 0.2, 0.26],    # brown
	[Color(0.80, 0.03, 0.02), 0.15, 0.20],   # racing red
	[Color(0.95, 0.38, 0.02), 0.15, 0.22],   # orange
	[Color(0.95, 0.72, 0.03), 0.1, 0.22],    # yellow
	[Color(0.02, 0.48, 0.52), 0.35, 0.22],   # turquoise
	[Color(0.22, 0.05, 0.40), 0.4, 0.22],    # purple
	[Color(0.20, 0.50, 0.85), 0.4, 0.24],    # sky blue
]
## Rim finishes: [name, colour, metallic, roughness]. Entry 0 is the original.
const RIM_FINISHES: Array = [
	["اصلی", Color(0.78, 0.79, 0.82), 0.9, 0.26],
	["مشکی براق", Color(0.03, 0.03, 0.035), 0.6, 0.18],
	["دودی", Color(0.22, 0.24, 0.27), 0.9, 0.3],
	["کروم", Color(0.97, 0.98, 1.0), 1.0, 0.06],
	["طلایی", Color(0.95, 0.70, 0.22), 1.0, 0.22],
	["برنزی", Color(0.55, 0.33, 0.17), 0.9, 0.3],
	["قرمز", Color(0.70, 0.03, 0.02), 0.4, 0.24],
]
## The separate rim meshes of each model: by node name or by material name.
## The 405 has tyre and rim in one surface, so it is not listed.
const RIM_PARTS: Dictionary = {
	"dena": {"material": "14___3Default"},
	"pride": {"nodes": ["Object058", "Object059", "Object060", "Object061"]},
	"206": {"material": "tire_2"},
	"l90": {"nodes": ["Object048", "Object049", "Object050", "Object051"]},
	"nasim": {"material": "19 - Default"},
	"zamyad": {"nodes": ["Object061", "Object062", "Object063", "Object064"]},
}
const UPGRADES: Array[String] = ["engine", "accel", "handling", "brakes", "stability"]
const MAX_LEVEL := 3
## Half size of the Dena Plus body (width, length) in metres, mirrors
## excluded, so collision starts when the bodies actually touch.
const DENA_HALF_SIZE := Vector2(0.90, 2.18)


static func index_of(id: String) -> int:
	for i in CARS.size():
		if String(CARS[i]["id"]) == id:
			return i
	return 0


static func get_car(id: String) -> Dictionary:
	return CARS[index_of(id)]


## The saved choice; the starter car when nothing valid or owned is saved.
static func selected_id() -> String:
	var id := String(Economy.get_value("garage", "car", STARTER_ID))
	id = String(CARS[index_of(id)]["id"])
	return id if Economy.owns_car(id) else STARTER_ID


## Half width and half length of the car body, used for every collision.
static func half_size(id: String) -> Vector2:
	var traffic_id := String(get_car(id)["traffic_id"])
	if traffic_id == "":
		return DENA_HALF_SIZE
	# The same measured sizes the traffic uses for these models.
	var spec: Dictionary = TrafficCar.MODEL_SPECS[traffic_id]
	return Vector2(float(spec["half_width"]), float(spec["half_length"]))


## Real performance of a car in this game with the given upgrade levels:
## top speed (km/h), 0-100 km/h time (s, without gear changes), lane change
## speed (m/s), braking distance from 100 km/h (m), slide angle (degrees), wet
## grip (0..1) and the three garage bars (0..1).
static func stats(id: String, upgrades: Dictionary) -> Dictionary:
	var stock := PlayerCar.new()
	var stock_time := _time_to_100(stock)
	stock.free()
	var car := PlayerCar.new()
	car.apply_car(id, upgrades)
	var time := _time_to_100(car)
	var result := {
		"top_kmh": car.max_speed * 3.6,
		"time_100": time,
		"lane_speed": car.max_side_speed,
		"brake_m": pow(100.0 / 3.6, 2.0) / (2.0 * car.brake_deceleration),
		"slide": car.slide_slip_angle,
		"wet": car.wet_grip_factor,
		"speed": clampf(car.max_speed * 3.6 / 330.0, 0.0, 1.0),
		"accel": clampf(0.82 * stock_time / time, 0.0, 1.0),
		"handling": clampf(car.max_side_speed / 20.0, 0.0, 1.0),
	}
	car.free()
	return result


static func level(id: String, kind: String) -> int:
	return int(levels(id)[kind])


## Upgrade levels of one car, for every entry of UPGRADES.
static func levels(id: String) -> Dictionary:
	var result := {}
	for kind in UPGRADES:
		var value := int(Economy.get_value("upgrades", id + "." + kind, 0))
		result[kind] = clampi(value, 0, MAX_LEVEL)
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
	return _load_index("colors", id, COLORS.size())


static func set_color(id: String, index: int) -> void:
	Economy.set_value("colors", id, index)


static func color_of(index: int) -> Color:
	return COLORS[index][0] as Color


static func rim_index(id: String) -> int:
	return _load_index("rims", id, RIM_FINISHES.size())


static func set_rim(id: String, index: int) -> void:
	Economy.set_value("rims", id, index)


static func has_rims(id: String) -> bool:
	return RIM_PARTS.has(id)


## Original paint and original rims. Upgrades and bought looks are kept.
static func reset_look(id: String) -> void:
	set_color(id, 0)
	set_rim(id, 0)


## Changes when anything that is loaded with the car changes.
static func setup_key(id: String) -> String:
	return "%d|%d|%s" % [color_index(id), rim_index(id), str(levels(id))]


static func _load_index(section: String, id: String, count: int) -> int:
	return clampi(int(Economy.get_value(section, id, 0)), 0, count - 1)


## Paints the body of model with the saved colour of the car. Only surfaces
## with the body paint material change; glass, lamps, tyres and trim stay.
static func paint(model: Node, id: String, preview := -1) -> void:
	var traffic_id := String(get_car(id)["traffic_id"])
	var index := color_index(id) if preview < 0 else preview
	var key := "Dena_CarPaint"
	var material: Material
	if traffic_id == "":
		var body := CarMaterials._paint(CarMaterials.WHITE_PAINT if index == 0 else color_of(index))
		if index != 0:
			body.metallic = float(COLORS[index][1])
			body.roughness = float(COLORS[index][2])
		body.resource_name = key
		material = body
	else:
		# The Zamyad paints its textured livery shell.
		key = String(TrafficMaterials.BODY_KEYS.get(traffic_id, "03 - Default"))
		material = TrafficMaterials.material_for(traffic_id, key,
				TrafficMaterials.WHITE_PAINT if index == 0 else color_of(index))
		var paint_material := material as StandardMaterial3D
		if paint_material != null and index != 0:
			paint_material.metallic = float(COLORS[index][1])
			paint_material.roughness = float(COLORS[index][2])
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := node as MeshInstance3D
		if mesh_instance.mesh == null:
			continue
		for surface in mesh_instance.mesh.get_surface_count():
			var active := mesh_instance.get_active_material(surface)
			if active != null and active.resource_name == key:
				mesh_instance.set_surface_override_material(surface, material)


## Selects an owned car. A locked car cannot be selected.
static func select(id: String) -> void:
	if Economy.owns_car(id):
		Economy.set_value("garage", "car", id)


## Gives the rim meshes of model the saved finish of the car. A copy of the
## original material is changed, so its texture stays and nothing else (tyres,
## traffic cars) is touched.
static func paint_rims(model: Node, id: String, preview := -1) -> void:
	if not has_rims(id):
		return
	var parts: Dictionary = RIM_PARTS[id]
	var nodes: Array = parts.get("nodes", [])
	var key := String(parts.get("material", ""))
	var index := rim_index(id) if preview < 0 else preview
	var finish: Array = RIM_FINISHES[index]
	var original := index == 0
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := node as MeshInstance3D
		if mesh_instance.mesh == null or (key == "" and not nodes.has(String(mesh_instance.name))):
			continue
		for surface in mesh_instance.mesh.get_surface_count():
			var slot := "stock_rim_%d" % surface
			if not mesh_instance.has_meta(slot):
				var active := mesh_instance.get_active_material(surface)
				if active == null or (key != "" and active.resource_name != key):
					continue
				mesh_instance.set_meta(slot, active)
			var stock := mesh_instance.get_meta(slot) as StandardMaterial3D
			if stock == null:
				continue
			if original:
				mesh_instance.set_surface_override_material(surface, stock)
				continue
			var changed := stock.duplicate() as StandardMaterial3D
			changed.albedo_color = finish[1] as Color
			changed.metallic = float(finish[2])
			changed.roughness = float(finish[3])
			mesh_instance.set_surface_override_material(surface, changed)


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
	paint_rims(model, id)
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

class_name IranCarModels
extends RefCounted
## Optimized low-poly models of two classic Iranian cars that have no FBX in
## the project: the Paykan sedan and the blue Nissan pickup (Nissan Junior).
## The meshes and materials are built once per model by TrafficModelCache and
## merged into one mesh per material group, like every other traffic car.
## Dimensions follow the real cars (metres): front is +Z, origin on the road.

const PROCEDURAL: Array[String] = ["paykan", "nissan"]

static var _materials: Dictionary = {}


static func is_procedural(model_id: String) -> bool:
	return PROCEDURAL.has(model_id)


## A node tree of MeshInstance3D parts with named materials. The cache merges
## it; it is never added to the road as it is.
static func build(model_id: String) -> Node3D:
	var root := Node3D.new()
	root.name = "ProceduralCar"
	if model_id == "nissan":
		_nissan(root)
	else:
		_paykan(root)
	return root


## Paykan sedan: boxy 1970s saloon, 4.26 m long, 1.62 m wide, 1.40 m tall.
static func _paykan(root: Node3D) -> void:
	# Lower body, boot and bonnet.
	_box(root, "body", Vector3(0.0, 0.58, 0.0), Vector3(1.62, 0.54, 4.20))
	_box(root, "body", Vector3(0.0, 0.83, 1.58), Vector3(1.54, 0.12, 1.06))
	_box(root, "body", Vector3(0.0, 0.83, -1.62), Vector3(1.54, 0.12, 0.94))
	# Glass house, painted roof and pillars.
	_box(root, "glass", Vector3(0.0, 1.10, -0.06), Vector3(1.46, 0.54, 1.98))
	_box(root, "body", Vector3(0.0, 1.385, -0.06), Vector3(1.40, 0.07, 1.84))
	for x in [-0.72, 0.72]:
		for z in [-0.98, 0.86]:
			_box(root, "body", Vector3(x, 1.10, z), Vector3(0.07, 0.54, 0.09))
		_box(root, "body", Vector3(x, 1.10, -0.06), Vector3(0.05, 0.54, 0.08))
		# Chrome side strip and door mirror.
		_box(root, "chrome", Vector3(x * 1.14, 0.87, 0.0), Vector3(0.02, 0.035, 3.60))
		_box(root, "body", Vector3(x * 1.20, 1.00, 0.72), Vector3(0.15, 0.08, 0.06))
	# Chrome bumpers, grille and plates.
	_box(root, "chrome", Vector3(0.0, 0.43, 2.13), Vector3(1.68, 0.10, 0.10))
	_box(root, "chrome", Vector3(0.0, 0.43, -2.13), Vector3(1.68, 0.10, 0.10))
	_box(root, "trim", Vector3(0.0, 0.70, 2.115), Vector3(1.10, 0.20, 0.03))
	_box(root, "chrome", Vector3(0.0, 0.70, 2.125), Vector3(1.14, 0.035, 0.03))
	_box(root, "chrome", Vector3(0.0, 0.58, 2.125), Vector3(1.14, 0.035, 0.03))
	_plate(root, 2.17)
	_plate(root, -2.17)
	# Round headlights and rear lamps.
	for x in [-0.60, 0.60]:
		_box(root, "headlight", Vector3(x, 0.79, 2.115), Vector3(0.26, 0.15, 0.03))
		_box(root, "taillight", Vector3(x * 1.04, 0.79, -2.115), Vector3(0.24, 0.15, 0.03))
	# Wheels: radius 0.31 m.
	for x in [-0.73, 0.73]:
		for z in [-1.32, 1.32]:
			_wheel(root, x, z, 0.31, 0.19)


## Blue Nissan pickup: 4.64 m long, 1.69 m wide, cab and open load bed.
static func _nissan(root: Node3D) -> void:
	# Chassis and cab floor.
	_box(root, "body", Vector3(0.0, 0.60, 0.0), Vector3(1.69, 0.58, 4.60))
	_box(root, "body", Vector3(0.0, 0.94, 1.74), Vector3(1.62, 0.10, 1.06))
	# Load bed: dark floor with body-coloured walls and tailgate.
	_box(root, "trim", Vector3(0.0, 0.895, -1.52), Vector3(1.46, 0.03, 1.52))
	for x in [-0.79, 0.79]:
		_box(root, "body", Vector3(x, 0.96, -1.52), Vector3(0.11, 0.13, 1.60))
	_box(root, "body", Vector3(0.0, 0.96, -2.27), Vector3(1.69, 0.13, 0.10))
	_box(root, "body", Vector3(0.0, 0.96, -0.76), Vector3(1.69, 0.13, 0.08))
	# Cab glass, roof and pillars.
	_box(root, "glass", Vector3(0.0, 1.14, 0.44), Vector3(1.56, 0.50, 1.30))
	_box(root, "body", Vector3(0.0, 1.425, 0.44), Vector3(1.50, 0.07, 1.20))
	for x in [-0.76, 0.76]:
		for z in [-0.16, 1.02]:
			_box(root, "body", Vector3(x, 1.14, z), Vector3(0.07, 0.50, 0.09))
		_box(root, "body", Vector3(x * 1.20, 1.02, 0.98), Vector3(0.15, 0.08, 0.06))
	# Chrome bumpers, grille and plates.
	_box(root, "chrome", Vector3(0.0, 0.46, 2.32), Vector3(1.72, 0.10, 0.10))
	_box(root, "chrome", Vector3(0.0, 0.46, -2.32), Vector3(1.72, 0.10, 0.10))
	_box(root, "trim", Vector3(0.0, 0.79, 2.305), Vector3(1.05, 0.22, 0.03))
	_plate(root, 2.36)
	_plate(root, -2.36)
	# Round headlights and rear lamps.
	for x in [-0.64, 0.64]:
		_box(root, "headlight", Vector3(x, 0.82, 2.305), Vector3(0.24, 0.16, 0.03))
		_box(root, "taillight", Vector3(x * 1.06, 0.79, -2.305), Vector3(0.22, 0.16, 0.03))
	# Wheels: radius 0.34 m.
	for x in [-0.75, 0.75]:
		for z in [-1.35, 1.42]:
			_wheel(root, x, z, 0.34, 0.20)


static func _box(root: Node3D, key: String, center: Vector3, size: Vector3) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = _material(key)
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = center
	root.add_child(node)


static func _plate(root: Node3D, z: float) -> void:
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.48, 0.14, 0.02)
	mesh.material = _material("plate")
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = Vector3(0.0, 0.56, z)
	root.add_child(node)


## Tyre and chrome hub cap, axis along X.
static func _wheel(root: Node3D, x: float, z: float, radius: float, width: float) -> void:
	var tyre := CylinderMesh.new()
	tyre.top_radius = radius
	tyre.bottom_radius = radius
	tyre.height = width
	tyre.radial_segments = 14
	tyre.rings = 2
	tyre.material = _material("tyre")
	var wheel := MeshInstance3D.new()
	wheel.mesh = tyre
	wheel.position = Vector3(x, radius, z)
	wheel.rotation.z = PI * 0.5
	root.add_child(wheel)
	var hub := CylinderMesh.new()
	hub.top_radius = radius * 0.56
	hub.bottom_radius = radius * 0.56
	hub.height = width + 0.015
	hub.radial_segments = 12
	hub.rings = 1
	hub.material = _material("chrome")
	var cap := MeshInstance3D.new()
	cap.mesh = hub
	cap.position = wheel.position
	cap.rotation.z = PI * 0.5
	root.add_child(cap)


## Shared material of one part group. The "body" material is replaced by the
## painted material of TrafficMaterials for every car.
static func _material(key: String) -> StandardMaterial3D:
	if _materials.has(key):
		return _materials[key] as StandardMaterial3D
	var material := StandardMaterial3D.new()
	material.resource_name = key
	match key:
		"body":
			material.albedo_color = Color(0.90, 0.91, 0.92)
			material.roughness = 0.24
			material.metallic_specular = 0.55
			material.clearcoat_enabled = true
			material.clearcoat = 1.0
			material.clearcoat_roughness = 0.04
		"glass":
			material.albedo_color = Color(0.035, 0.045, 0.055)
			material.roughness = 0.06
			material.metallic = 0.4
			material.metallic_specular = 0.8
		"trim":
			material.albedo_color = Color(0.045, 0.045, 0.05)
			material.roughness = 0.65
		"chrome":
			material.albedo_color = Color(0.82, 0.84, 0.87)
			material.metallic = 1.0
			material.roughness = 0.14
		"tyre":
			material.albedo_color = Color(0.03, 0.03, 0.033)
			material.roughness = 0.85
		"plate":
			material.albedo_color = Color(0.92, 0.92, 0.88)
			material.roughness = 0.45
		"headlight":
			material.albedo_color = Color(0.95, 0.93, 0.85)
			material.roughness = 0.10
			material.emission_enabled = true
			material.emission = Color(1.0, 0.92, 0.75)
			material.emission_energy_multiplier = 0.5
		"taillight":
			material.albedo_color = Color(0.55, 0.03, 0.03)
			material.roughness = 0.15
			material.emission_enabled = true
			material.emission = Color(0.9, 0.06, 0.04)
			material.emission_energy_multiplier = 0.5
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_materials[key] = material
	return material

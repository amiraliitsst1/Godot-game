class_name CarDamage
extends RefCounted
## Real body damage: pushes the vertices of the car meshes inward around each
## impact and draws scratches there. It works on any car model, so traffic cars
## can use it later (pass the model without its wheels).
##
## All maths uses "car space", the space of the node given to setup(). Meshes
## are copied before they change, so the imported model stays untouched. One
## mesh is updated per physics frame to avoid a hitch on phones.

const SCRATCH_SHADER: Shader = preload("res://shaders/car_scratches.gdshader")
## Largest total movement of one vertex in metres.
const MAX_DISPLACEMENT := 0.3
const MAX_SCRATCH_SPOTS := 10

class Part:
	var node: MeshInstance3D
	var original: Mesh
	var to_car: Transform3D
	var bounds: AABB  # in car space
	var arrays: Array = []
	var rest: Array[PackedVector3Array] = []
	var overlay: ShaderMaterial

var _parts: Array[Part] = []
var _bounds := AABB()
var _queue: Array = []  # [Part, center, direction, radius, depth]
var _spots: Array[Vector4] = []  # xyz = place, w = strength
var _total := 0.0


func setup(space: Node3D, root: Node3D) -> void:
	var space_inverse := space.global_transform.affine_inverse()
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := node as MeshInstance3D
		if not (mesh_instance.mesh is ArrayMesh):
			continue
		var part := Part.new()
		part.node = mesh_instance
		part.original = mesh_instance.mesh
		part.to_car = space_inverse * mesh_instance.global_transform
		part.bounds = part.to_car * mesh_instance.mesh.get_aabb()
		_bounds = part.bounds if _parts.is_empty() else _bounds.merge(part.bounds)
		_parts.append(part)


## contact is the impact place seen from above, both values -1..1
## (x: + is the car's left, y: + is the front). push is the direction of the
## force in car space. severity is 0..1.
func add_impact(contact: Vector2, push: Vector3, severity: float) -> void:
	if _parts.is_empty():
		return
	var s := clampf(severity, 0.0, 1.0)
	var mid := _bounds.get_center()
	var center := Vector3(
			mid.x + contact.x * _bounds.size.x * 0.45,
			_bounds.position.y + _bounds.size.y * 0.38,
			mid.z + contact.y * _bounds.size.z * 0.5)
	var direction := push.normalized()
	if absf(contact.y) > 0.8:
		direction = (direction + Vector3(0.0, -0.2, 0.0)).normalized()  # bumper sags
	var radius := lerpf(0.4, 0.95, s)
	var depth := lerpf(0.035, 0.24, s)
	var reach := AABB(center - Vector3.ONE * radius, Vector3.ONE * radius * 2.0)
	for part in _parts:
		if part.bounds.intersects(reach):
			_queue.append([part, center, direction, radius, depth])
	_add_spot(center, s)
	_total = minf(_total + s * 0.35, 1.0)


## Total damage 0..1.
func get_total() -> float:
	return _total


## Call every physics frame.
func process() -> void:
	if _queue.is_empty():
		return
	var job: Array = _queue.pop_front()
	var part: Part = job[0]
	_dent(part, job[1], job[2], job[3], job[4])


## Restores the factory body.
func repair() -> void:
	_queue.clear()
	_spots.clear()
	_total = 0.0
	for part in _parts:
		if part.overlay == null:
			continue
		_set_mesh(part.node, part.original)
		part.node.material_overlay = null
		part.overlay = null
		part.arrays.clear()
		part.rest.clear()


func _add_spot(center: Vector3, strength: float) -> void:
	for i in _spots.size():
		var spot := _spots[i]
		var near := Vector3(spot.x, spot.y, spot.z).distance_to(center) < 0.3
		if near or (i == _spots.size() - 1 and _spots.size() >= MAX_SCRATCH_SPOTS):
			spot.w = minf(spot.w + strength * 0.5, 1.0)
			_spots[i] = spot
			_update_overlays()
			return
	_spots.append(Vector4(center.x, center.y, center.z, strength))
	_update_overlays()


func _update_overlays() -> void:
	for part in _parts:
		if part.overlay == null:
			continue
		var spots := PackedVector4Array(_spots)
		spots.resize(MAX_SCRATCH_SPOTS)
		part.overlay.set_shader_parameter("spots", spots)
		part.overlay.set_shader_parameter("spot_count", _spots.size())


func _prepare(part: Part) -> void:
	var source := part.original as ArrayMesh
	for surface in source.get_surface_count():
		var arrays := source.surface_get_arrays(surface)
		part.arrays.append(arrays)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		part.rest.append(vertices.duplicate())
	part.overlay = ShaderMaterial.new()
	part.overlay.shader = SCRATCH_SHADER
	part.overlay.set_shader_parameter("to_car", part.to_car)
	_update_overlays()


func _dent(part: Part, center: Vector3, direction: Vector3, radius: float, depth: float) -> void:
	if part.overlay == null:
		_prepare(part)
	var source := part.original as ArrayMesh
	var from_car := part.to_car.affine_inverse()
	var normal_to_car := from_car.basis.transposed()
	var normal_from_car := part.to_car.basis.transposed()
	var result := ArrayMesh.new()
	for surface in part.arrays.size():
		var arrays: Array = part.arrays[surface]
		var rest: PackedVector3Array = part.rest[surface]
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals := PackedVector3Array()
		if arrays[Mesh.ARRAY_NORMAL] != null:
			normals = arrays[Mesh.ARRAY_NORMAL]
		for i in vertices.size():
			var p := part.to_car * rest[i]
			var offset := p - center
			var q2 := offset.length_squared() / (radius * radius)
			if q2 >= 1.0:
				continue
			var w := (1.0 - q2) * (1.0 - q2)
			var a := p.x * 11.0 + p.y * 7.0
			var b := p.z * 9.0 - p.y * 13.0
			var crumple := 1.0 + 0.45 * sin(a) * sin(b)
			var moved := part.to_car * vertices[i] + direction * depth * w * crumple
			vertices[i] = from_car * (p + (moved - p).limit_length(MAX_DISPLACEMENT))
			if i < normals.size():
				# Tilt the normal with the slope of the dent, so light shows it.
				var grad_w := offset * (-4.0 * (1.0 - q2) / (radius * radius))
				var grad_c := 0.45 * (cos(a) * sin(b) * Vector3(11.0, 7.0, 0.0)
						+ sin(a) * cos(b) * Vector3(0.0, -13.0, 9.0))
				var grad := (grad_w * crumple + grad_c * w) * depth
				var n := (normal_to_car * normals[i]).normalized()
				n = (n - grad * direction.dot(n)).normalized()
				normals[i] = (normal_from_car * n).normalized()
		arrays[Mesh.ARRAY_VERTEX] = vertices
		if not normals.is_empty():
			arrays[Mesh.ARRAY_NORMAL] = normals
		# Keep the original surface flags (compressed attributes and custom
		# channels of the imported model), otherwise the new mesh is rejected.
		result.add_surface_from_arrays(source.surface_get_primitive_type(surface), arrays, [], {}, source.surface_get_format(surface))
		result.surface_set_material(surface, source.surface_get_material(surface))
	_set_mesh(part.node, result)
	part.node.material_overlay = part.overlay


## Swaps the mesh and keeps the tuned paint and glass materials.
func _set_mesh(node: MeshInstance3D, mesh: Mesh) -> void:
	var overrides: Array[Material] = []
	for surface in node.get_surface_override_material_count():
		overrides.append(node.get_surface_override_material(surface))
	node.mesh = mesh
	for surface in mini(overrides.size(), node.get_surface_override_material_count()):
		node.set_surface_override_material(surface, overrides[surface])

class_name IranBuildings
extends RefCounted
## Iranian roadside places: fuel station, service complex with a prayer hall,
## brick caravanserai, village houses with wind catchers, and trees.
## Each one is built facing -X (towards a road on its left side).

const BRICK := Color(0.72, 0.47, 0.30)
const BRICK_DARK := Color(0.52, 0.31, 0.20)
const MUD := Color(0.78, 0.62, 0.43)
const PLASTER := Color(0.88, 0.82, 0.70)
const TURQUOISE := Color(0.05, 0.55, 0.60)
const LAPIS := Color(0.07, 0.20, 0.52)
const SHADE := Color(0.16, 0.11, 0.09)
const GLASS := Color(0.12, 0.20, 0.26)
const PAVE := Color(0.30, 0.30, 0.31)
const WHITE := Color(0.92, 0.92, 0.90)
const RED := Color(0.75, 0.08, 0.06)
const WOOD := Color(0.35, 0.23, 0.14)
const STEEL := Color(0.45, 0.47, 0.50)


static func _window_row(mesh: IranMesh, x: float, from_z: float, count: int, step: float,
		y: float, size: Vector2, color: Color) -> void:
	for i in count:
		mesh.arch(Vector3(x, y, from_z + i * step), size.x, size.y, -1.0, color)


static func fuel_station() -> MeshInstance3D:
	var mesh := IranMesh.new()
	mesh.box(Vector3(2.0, 0.02, 0), Vector3(15.0, 0.06, 22.0), PAVE)
	# Canopy with the red and white band of Iranian fuel stations.
	for x in [-2.0, 3.0]:
		for z in [-6.0, 6.0]:
			mesh.cylinder(Vector3(x, 0, z), 0.22, 4.6, WHITE)
	mesh.box(Vector3(0.5, 4.95, 0), Vector3(8.4, 0.7, 15.0), WHITE)
	mesh.box(Vector3(0.5, 4.95, 0), Vector3(8.5, 0.24, 15.1), RED)
	for x in [-1.6, 2.6]:
		for z in [-3.4, 0.0, 3.4]:
			mesh.box(Vector3(x, 0.15, z), Vector3(1.0, 0.24, 1.9), PLASTER)
			mesh.box(Vector3(x, 1.05, z), Vector3(0.55, 1.6, 0.8), RED)
			mesh.box(Vector3(x, 1.45, z), Vector3(0.58, 0.45, 0.6), WHITE)
	# Brick office with arched windows.
	mesh.box(Vector3(7.6, 1.8, 0), Vector3(3.4, 3.6, 9.0), BRICK)
	mesh.box(Vector3(7.6, 3.75, 0), Vector3(3.7, 0.3, 9.3), BRICK_DARK)
	_window_row(mesh, 5.89, -3.0, 4, 2.0, 0.5, Vector2(1.3, 2.3), GLASS)
	return mesh.instance(420.0, true)


static func service_complex() -> MeshInstance3D:
	var mesh := IranMesh.new()
	mesh.box(Vector3(1.0, 0.02, 0), Vector3(14.0, 0.06, 34.0), PAVE)
	# Long restaurant hall with a turquoise tile band.
	mesh.box(Vector3(6.0, 2.2, 5.0), Vector3(6.0, 4.4, 18.0), PLASTER)
	mesh.box(Vector3(6.0, 4.55, 5.0), Vector3(6.3, 0.3, 18.3), BRICK_DARK)
	mesh.box(Vector3(2.97, 3.8, 5.0), Vector3(0.08, 0.6, 18.0), TURQUOISE)
	mesh.box(Vector3(2.95, 3.8, 5.0), Vector3(0.08, 0.14, 18.0), LAPIS)
	_window_row(mesh, 2.98, -2.4, 7, 2.5, 0.3, Vector2(1.8, 3.0), GLASS)
	# Prayer hall: tiled portal, dome and two minarets.
	mesh.box(Vector3(6.4, 2.4, -10.0), Vector3(6.4, 4.8, 8.0), BRICK)
	mesh.box(Vector3(3.1, 3.1, -10.0), Vector3(0.3, 6.2, 4.6), LAPIS)
	mesh.arch(Vector3(2.93, 0.1, -10.0), 3.6, 5.4, -1.0, TURQUOISE)
	mesh.arch(Vector3(2.90, 0.1, -10.0), 2.4, 3.9, -1.0, SHADE)
	mesh.cylinder(Vector3(6.4, 4.8, -10.0), 2.3, 0.9, PLASTER, 16)
	mesh.dome(Vector3(6.4, 5.7, -10.0), 2.45, 3.0, TURQUOISE, 18)
	mesh.cylinder(Vector3(6.4, 8.6, -10.0), 0.06, 0.9, Color(0.85, 0.68, 0.2), 6)
	for z in [-13.2, -6.8]:
		mesh.cylinder(Vector3(3.4, 0, z), 0.42, 8.6, BRICK)
		mesh.cylinder(Vector3(3.4, 6.6, z), 0.60, 0.3, TURQUOISE)
		mesh.cylinder(Vector3(3.4, 8.6, z), 0.55, 0.22, TURQUOISE)
		mesh.dome(Vector3(3.4, 8.8, z), 0.42, 0.75, TURQUOISE, 10)
	return mesh.instance(420.0, true)


static func caravanserai() -> MeshInstance3D:
	var mesh := IranMesh.new()
	mesh.box(Vector3(6.0, 2.3, 0), Vector3(8.0, 4.6, 30.0), MUD)
	mesh.box(Vector3(2.1, 4.75, 0), Vector3(0.45, 0.45, 30.2), BRICK)
	for i in 10:
		var z := -13.5 + i * 3.0
		if absf(z) < 3.6:
			continue
		mesh.arch(Vector3(1.97, 0.4, z), 2.2, 3.5, -1.0, BRICK)
		mesh.arch(Vector3(1.94, 0.4, z), 1.6, 2.8, -1.0, SHADE)
	# Tall entrance portal.
	mesh.box(Vector3(2.0, 3.4, 0), Vector3(1.0, 6.8, 6.4), BRICK)
	mesh.arch(Vector3(1.47, 0.0, 0), 4.6, 6.0, -1.0, BRICK_DARK)
	mesh.arch(Vector3(1.44, 0.0, 0), 2.8, 4.2, -1.0, SHADE)
	mesh.box(Vector3(1.46, 6.4, 0), Vector3(0.1, 0.35, 5.6), TURQUOISE)
	# Round corner towers.
	for z in [-15.0, 15.0]:
		mesh.cylinder(Vector3(2.6, 0, z), 1.6, 5.6, MUD, 12, 1.35)
		mesh.dome(Vector3(2.6, 5.6, z), 1.35, 0.9, BRICK, 12)
	return mesh.instance(420.0, true)


static func village(seed_value: int) -> MeshInstance3D:
	var mesh := IranMesh.new()
	var random := RandomNumberGenerator.new()
	random.seed = seed_value
	for i in 9:
		var at := Vector3(random.randf_range(0.0, 12.0), 0, -24.0 + i * 6.0 + random.randf_range(-1.0, 1.0))
		var size := Vector3(random.randf_range(3.5, 5.5), random.randf_range(2.6, 4.4), random.randf_range(3.6, 5.0))
		var wall := MUD.lerp(PLASTER, random.randf() * 0.7)
		mesh.box(at + Vector3(0, size.y * 0.5, 0), size, wall)
		mesh.box(at + Vector3(0, size.y + 0.12, 0), Vector3(size.x + 0.25, 0.24, size.z + 0.25), BRICK)
		var front := at.x - size.x * 0.5 - 0.02
		mesh.arch(Vector3(front, 0, at.z - 0.9), 1.1, 2.3, -1.0, WOOD)
		mesh.arch(Vector3(front, 0.9, at.z + 0.9), 1.0, 1.5, -1.0, TURQUOISE if i % 3 == 0 else GLASS)
		if i % 4 == 1:
			mesh.dome(at + Vector3(0, size.y + 0.2, 0), size.z * 0.32, 1.2, wall)
		elif i % 4 == 2:
			# Wind catcher.
			var top := at + Vector3(0.6, size.y, 0.8)
			mesh.box(top + Vector3(0, 1.6, 0), Vector3(1.3, 3.2, 1.3), MUD)
			for dz in [-0.3, 0.0, 0.3]:
				mesh.box(top + Vector3(-0.66, 2.5, dz), Vector3(0.04, 1.2, 0.16), SHADE)
			mesh.box(top + Vector3(0, 3.3, 0), Vector3(1.5, 0.2, 1.5), BRICK)
		else:
			# Flat roof with an evaporative cooler.
			mesh.box(at + Vector3(0.5, size.y + 0.55, 0), Vector3(0.9, 0.65, 0.9), STEEL)
	return mesh.instance(380.0, true)


## A row of slim cypresses and poplars, as planted along Iranian roads.
static func trees(count: int, seed_value: int) -> MeshInstance3D:
	var mesh := IranMesh.new()
	var random := RandomNumberGenerator.new()
	random.seed = seed_value
	for i in count:
		var at := Vector3(random.randf_range(-0.6, 0.6), 0, -i * 3.6 + random.randf_range(-0.7, 0.7))
		var tall := random.randf_range(3.6, 6.0)
		var leaf := Color(0.10, 0.27, 0.13).lerp(Color(0.30, 0.45, 0.16), random.randf())
		mesh.cylinder(at, 0.12, 0.9, WOOD, 6)
		mesh.cylinder(at + Vector3(0, 0.7, 0), 0.45, tall * 0.35, leaf, 8, 0.72)
		mesh.cylinder(at + Vector3(0, 0.7 + tall * 0.35, 0), 0.72, tall * 0.65, leaf, 8, 0.02)
	return mesh.instance(260.0, true)


## Mount Damavand with its snow cap, seen far ahead.
static func damavand() -> MeshInstance3D:
	var mesh := IranMesh.new()
	var rock := Color(0.42, 0.47, 0.60)
	var snow := Color(0.95, 0.97, 1.0)
	mesh.cylinder(Vector3(0, -5, 0), 150.0, 80.0, rock, 20, 52.0)
	mesh.cylinder(Vector3(0, 75, 0), 52.0, 34.0, snow, 20, 9.0)
	var node := mesh.instance(0.0)
	var material := IranMesh.material().duplicate() as StandardMaterial3D
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.disable_fog = true
	node.mesh.surface_set_material(0, material)
	return node

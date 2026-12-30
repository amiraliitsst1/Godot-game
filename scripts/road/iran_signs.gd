class_name IranSigns
extends RefCounted
## Road signs in the Iranian style: green guide boards and overhead gantries,
## brown tourist boards, blue service boards, red-bordered triangular warnings
## and round speed limits. All text is Persian with Persian digits.
## Every sign stands on the origin and faces +Z (towards the driver).

const FONT: Font = preload("res://assets/fonts/Vazirmatn-Bold.ttf")
const VIEW := 320.0
const GREEN := Color(0.02, 0.38, 0.22)
const BLUE := Color(0.03, 0.22, 0.56)
const BROWN := Color(0.40, 0.22, 0.10)
const WHITE := Color(0.95, 0.96, 0.94)
const RED := Color(0.80, 0.05, 0.05)
const INK := Color(0.05, 0.05, 0.06)
const POST := Color(0.52, 0.55, 0.58)


static func _label(root: Node3D, text: String, at: Vector3, height: float, color: Color = WHITE,
		align: int = HORIZONTAL_ALIGNMENT_CENTER) -> void:
	var label := Label3D.new()
	label.font = FONT
	label.font_size = 96
	label.pixel_size = height / 96.0
	label.text = text
	label.horizontal_alignment = align as HorizontalAlignment
	label.position = at
	label.modulate = color
	label.outline_size = 0
	label.double_sided = false
	label.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	label.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	label.visibility_range_end = VIEW
	root.add_child(label)


## Board with a white rim, centred on "centre".
static func _board(mesh: IranMesh, centre: Vector3, size: Vector2, color: Color) -> void:
	mesh.box(centre, Vector3(size.x, size.y, 0.06), WHITE)
	mesh.box(centre + Vector3(0, 0, 0.02), Vector3(size.x - 0.10, size.y - 0.10, 0.04), color)


static func _arrow(mesh: IranMesh, at: Vector2, z: float, angle: float, size: float) -> void:
	var turn := func(x: float, y: float) -> Vector2: return at + Vector2(x, y).rotated(angle) * size
	mesh.flat(PackedVector2Array([turn.call(-0.09, -0.5), turn.call(0.09, -0.5), turn.call(0.09, 0.1), turn.call(-0.09, 0.1)]), z, WHITE)
	mesh.flat(PackedVector2Array([turn.call(-0.28, 0.08), turn.call(0.28, 0.08), turn.call(0.0, 0.5)]), z, WHITE)


static func _finish(root: Node3D, mesh: IranMesh) -> Node3D:
	root.add_child(mesh.instance(VIEW))
	return root


## Destinations with distances: [["تهران", "۱۲"], ...], name on the right.
static func guide(rows: Array) -> Node3D:
	var root := Node3D.new()
	var mesh := IranMesh.new()
	var tall := 0.62 * rows.size() + 0.35
	var middle := 2.2 + tall * 0.5
	for x in [-1.2, 1.2]:
		mesh.box(Vector3(x, middle * 0.5, -0.08), Vector3(0.12, middle + 0.2, 0.12), POST)
	_board(mesh, Vector3(0, middle, 0), Vector2(3.9, tall), GREEN)
	for i in rows.size():
		var y := middle + (rows.size() - 1) * 0.31 - i * 0.62
		_label(root, String(rows[i][0]), Vector3(1.75, y, 0.07), 0.46, WHITE, HORIZONTAL_ALIGNMENT_RIGHT)
		_label(root, String(rows[i][1]), Vector3(-1.75, y, 0.07), 0.46, WHITE, HORIZONTAL_ALIGNMENT_LEFT)
	return _finish(root, mesh)


## Overhead gantry across the whole road with one board for each half.
static func gantry(left: String, right: String) -> Node3D:
	var root := Node3D.new()
	var mesh := IranMesh.new()
	for x in [-9.5, 9.5]:
		mesh.cylinder(Vector3(x, 0, 0), 0.20, 7.3, POST)
	for y in [6.0, 7.2]:
		mesh.box(Vector3(0, y, 0), Vector3(19.0, 0.14, 0.14), POST)
	for i in 16:
		mesh.box(Vector3(-8.9 + i * 1.19, 6.6, 0), Vector3(0.08, 1.2, 0.08), POST)
	var texts := [left, right]
	for i in 2:
		var x := -3.8 + i * 7.6
		_board(mesh, Vector3(x, 6.75, 0.14), Vector2(5.6, 1.9), GREEN)
		_label(root, String(texts[i]), Vector3(x, 7.05, 0.21), 0.78)
		for dx in [-1.1, 1.1]:
			_arrow(mesh, Vector2(x + dx, 6.2), 0.19, PI, 0.55)
	return _finish(root, mesh)


static func exit(city: String, number: String) -> Node3D:
	var root := Node3D.new()
	var mesh := IranMesh.new()
	for x in [-1.1, 1.1]:
		mesh.box(Vector3(x, 1.7, -0.08), Vector3(0.12, 3.4, 0.12), POST)
	_board(mesh, Vector3(0, 3.3, 0), Vector2(3.5, 1.7), GREEN)
	_board(mesh, Vector3(0.75, 4.42, 0), Vector2(2.0, 0.55), GREEN)
	_label(root, "خروجی " + number, Vector3(0.75, 4.42, 0.07), 0.36)
	_label(root, city, Vector3(-0.35, 3.3, 0.07), 0.55)
	_arrow(mesh, Vector2(1.3, 3.3), 0.05, -PI * 0.25, 0.9)
	return _finish(root, mesh)


## Brown (tourist) or blue (service) board with a title and a distance.
static func info(title: String, distance: String, color: Color) -> Node3D:
	var root := Node3D.new()
	var mesh := IranMesh.new()
	var wide := maxf(3.6, FONT.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 96).x * 0.46 / 96.0 + 0.5)
	for x in [-wide * 0.3, wide * 0.3]:
		mesh.box(Vector3(x, 1.5, -0.08), Vector3(0.12, 3.0, 0.12), POST)
	_board(mesh, Vector3(0, 3.0, 0), Vector2(wide, 1.5), color)
	_label(root, title, Vector3(0, 3.32, 0.07), 0.46)
	_label(root, distance, Vector3(0, 2.66, 0.07), 0.40)
	return _finish(root, mesh)


static func speed_limit(number: String) -> Node3D:
	var root := Node3D.new()
	var mesh := IranMesh.new()
	mesh.cylinder(Vector3(0, 0, -0.08), 0.07, 3.0, POST, 8)
	mesh.disc(Vector2(0, 2.75), 0.68, -0.02, POST)
	mesh.disc(Vector2(0, 2.75), 0.66, 0.02, RED)
	mesh.disc(Vector2(0, 2.75), 0.52, 0.03, WHITE)
	_label(root, number, Vector3(0, 2.75, 0.05), 0.56, INK)
	return _finish(root, mesh)


## Triangular warning. symbol is "camel", "deer" or "bang".
static func warning(symbol: String, note: String = "") -> Node3D:
	var root := Node3D.new()
	var mesh := IranMesh.new()
	mesh.cylinder(Vector3(0, 0, -0.08), 0.07, 2.6, POST, 8)
	var centre := Vector2(0, 2.75)
	mesh.disc(centre, 1.05, -0.02, POST, 3, PI * 0.5)
	mesh.disc(centre, 1.02, 0.02, RED, 3, PI * 0.5)
	mesh.disc(centre, 0.74, 0.03, WHITE, 3, PI * 0.5)
	var part := func(x: float, y: float, w: float, h: float) -> void:
		mesh.flat(PackedVector2Array([centre + Vector2(x, y), centre + Vector2(x + w, y),
				centre + Vector2(x + w, y + h), centre + Vector2(x, y + h)]), 0.045, INK)
	match symbol:
		"camel", "deer":
			part.call(-0.24, -0.13, 0.40, 0.15)
			for x in [-0.22, -0.12, 0.03, 0.12]:
				part.call(x, -0.31, 0.045, 0.20)
			part.call(0.13, -0.05, 0.07, 0.25)
			part.call(0.13, 0.16, 0.19, 0.08)
			if symbol == "camel":
				mesh.disc(centre + Vector2(-0.08, 0.03), 0.13, 0.046, INK, 12)
			else:
				part.call(0.14, 0.24, 0.025, 0.14)
				part.call(0.23, 0.24, 0.025, 0.14)
		_:
			part.call(-0.05, -0.10, 0.10, 0.42)
			part.call(-0.055, -0.28, 0.11, 0.11)
	if not note.is_empty():
		_board(mesh, Vector3(0, 1.55, 0), Vector2(1.9, 0.55), WHITE)
		_label(root, note, Vector3(0, 1.55, 0.07), 0.32, INK)
	return _finish(root, mesh)


## Small kilometre marker.
static func kilometre(number: String) -> Node3D:
	var root := Node3D.new()
	var mesh := IranMesh.new()
	mesh.box(Vector3(0, 0.55, -0.05), Vector3(0.09, 1.1, 0.09), POST)
	_board(mesh, Vector3(0, 1.35, 0), Vector2(0.85, 0.75), BLUE)
	_label(root, "کیلومتر", Vector3(0, 1.52, 0.07), 0.20)
	_label(root, number, Vector3(0, 1.22, 0.07), 0.34)
	return _finish(root, mesh)


## Name plate of a building, standing near the road.
static func name_plate(text: String, color: Color) -> Node3D:
	var root := Node3D.new()
	var mesh := IranMesh.new()
	for x in [-1.3, 1.3]:
		mesh.box(Vector3(x, 1.9, -0.08), Vector3(0.14, 3.8, 0.14), POST)
	_board(mesh, Vector3(0, 4.3, 0), Vector2(3.8, 1.0), color)
	_label(root, text, Vector3(0, 4.3, 0.07), 0.48)
	return _finish(root, mesh)

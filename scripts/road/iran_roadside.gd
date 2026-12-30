class_name IranRoadside
extends Node3D
## Persian road signs along the highway: city and exit boards, speed limit
## signs, warning and information signs. A fixed pool of signs is built once
## and moved ahead of the player, like the road, so the cost stays constant.
## Signs stay outside the asphalt (x >= 9.6 m) and have no collision, so they
## never change traffic or driving.

const FONT: Font = preload("res://assets/fonts/Vazirmatn-Bold.ttf")
const PERIOD := 420.0
const RECYCLE_BEHIND := 30.0
const SIGN_X := 10.6
const VIEW_DISTANCE := 300.0

const GREEN := Color(0.04, 0.36, 0.20)
const BLUE := Color(0.05, 0.20, 0.50)
const YELLOW := Color(0.95, 0.76, 0.08)
const WHITE := Color(0.95, 0.95, 0.93)
const RED := Color(0.75, 0.06, 0.05)
const INK := Color(0.05, 0.05, 0.06)
const TEXT := Color(0.97, 0.98, 1.0)

## Signs of one period: [z offset, side, kind, lines].
## side -1 is the left shoulder, +1 the right shoulder (the driving side).
const ITEMS: Array = [
	[-28.0, 1, "green", ["تهران  ۱۲ کیلومتر", "قم  ۱۱۰ کیلومتر"]],
	[-92.0, -1, "blue", ["خروجی: پاکدشت", "ورامین  ۸ کیلومتر"]],
	[-150.0, 1, "limit", ["۸۰"]],
	[-218.0, 1, "yellow", ["احتیاط", "چاله در جاده"]],
	[-262.0, -1, "green", ["مشهد  ۳۲۰ کیلومتر", "سمنان  ۹۵ کیلومتر"]],
	[-330.0, 1, "blue", ["سبقت ممنوع", "دوربین کنترل سرعت"]],
	[-388.0, 1, "blue", ["کمربند ایمنی را ببندید", "فاصله ایمنی را حفظ کنید"]],
]

var _player: PlayerCar
var _items: Array[Dictionary] = []
var _materials: Dictionary = {}


func setup(player: PlayerCar) -> void:
	_player = player


func _ready() -> void:
	build_materials()
	var player_z := _player.global_position.z if _player != null else 0.0
	for entry in ITEMS:
		var node := _make_sign(String(entry[2]), entry[3] as Array)
		add_child(node)
		var side := float(entry[1])
		node.position = Vector3(side * SIGN_X, 0.0, player_z + float(entry[0]))
		_items.append({"node": node, "side": side})


func _process(_delta: float) -> void:
	if _player == null:
		return
	var player_z := _player.global_position.z
	for item in _items:
		var node: Node3D = item["node"]
		if node.position.z > player_z + RECYCLE_BEHIND:
			node.position.z -= PERIOD


func build_materials() -> void:
	if not _materials.is_empty():
		return
	_materials["post"] = _mat(Color(0.38, 0.40, 0.43), 0.55, 0.4)
	_materials["green"] = _mat(GREEN, 0.4, 0.05)
	_materials["blue"] = _mat(BLUE, 0.4, 0.05)
	_materials["yellow"] = _mat(YELLOW, 0.45, 0.02)
	_materials["white"] = _mat(WHITE, 0.45, 0.0)
	_materials["red"] = _mat(RED, 0.4, 0.1)
	_materials["ink"] = _mat(INK, 0.5, 0.0)


func _make_sign(kind: String, lines: Array) -> Node3D:
	var root := Node3D.new()
	root.name = "Sign_" + kind
	if kind == "limit":
		# Round speed limit sign on a single post.
		_box(root, "post", Vector3(0.0, 1.55, 0.0), Vector3(0.12, 3.1, 0.12))
		_disc(root, Vector3(0.0, 3.05, 0.08), 0.62, "white", 0.06)
		_disc(root, Vector3(0.0, 3.05, 0.115), 0.63, "red", 0.025)
		_disc(root, Vector3(0.0, 3.05, 0.135), 0.50, "white", 0.02)
		var number := _label(String(lines[0]), INK, 150, 0.0066)
		number.position = Vector3(0.0, 3.05, 0.16)
		root.add_child(number)
		return root
	# Rectangular board on two posts.
	var color_key := kind
	var board_width := 3.5 if lines.size() > 1 else 2.9
	var board_height := 1.55 if lines.size() > 1 else 1.0
	for x in [-board_width * 0.32, board_width * 0.32]:
		_box(root, "post", Vector3(x, 1.6, 0.0), Vector3(0.12, 3.2, 0.12))
	_box(root, "white", Vector3(0.0, 3.35, 0.02), Vector3(board_width + 0.12, board_height + 0.12, 0.07))
	_box(root, color_key, Vector3(0.0, 3.35, 0.05), Vector3(board_width, board_height, 0.07))
	var line_height := 0.56 if lines.size() > 1 else 0.42
	var first_y := 3.35 + (lines.size() - 1) * line_height * 0.5
	for i in lines.size():
		var text_color := INK if kind == "yellow" else TEXT
		var label := _label(String(lines[i]), text_color, 96, 0.0062)
		label.position = Vector3(0.0, first_y - i * line_height, 0.10)
		root.add_child(label)
	return root


func _disc(root: Node3D, at: Vector3, radius: float, key: String, height: float) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 32
	mesh.material = _materials[key] as Material
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = at
	node.rotation.x = PI * 0.5
	node.visibility_range_end = VIEW_DISTANCE
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(node)


func _box(root: Node3D, key: String, center: Vector3, size: Vector3) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = _materials[key] as Material
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = center
	node.visibility_range_end = VIEW_DISTANCE
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(node)
	return node


func _label(text: String, color: Color, font_size: int, pixel_size: float) -> Label3D:
	var label := Label3D.new()
	label.font = FONT
	label.font_size = font_size
	label.pixel_size = pixel_size
	label.text = text
	label.modulate = color
	label.outline_size = 0
	label.shaded = false
	label.double_sided = false
	label.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	label.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	label.visibility_range_end = VIEW_DISTANCE
	return label


func _mat(color: Color, roughness: float, metallic: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	material.metallic = metallic
	return material

class_name IranRoadside
extends Node3D
## The Iranian highway around the road: guard rails, street lights, yellow
## edge lines, road signs, and roadside places. Everything is built once; one
## PERIOD of road repeats ahead of the player, so the cost stays constant.
## Nothing has collision, and it only reads the player.

const PERIOD := 840.0
const CHUNK := 120.0
const BEHIND := 40.0
const SIGN_X := 10.9
const RAIL_X := 8.75

var _player: PlayerCar
## Nodes that are moved PERIOD ahead once they are behind the player.
var _recycled: Array[Node3D] = []
var _lines: Node3D
var _centre_line: MeshInstance3D
var _lamp_heads: Array[MeshInstance3D] = []
var _lamp_lights: Array[OmniLight3D] = []
var _night_strength := 0.0


func setup(player: PlayerCar) -> void:
	_player = player


## Two-way roads get the double yellow line in the middle.
func set_two_way(two_way: bool) -> void:
	_centre_line.visible = two_way


func _ready() -> void:
	_build_lines()
	_build_furniture()
	_build_signs()
	_build_places()


## Street lights for sunset, night and rain: glowing heads everywhere,
## but only the six nearest lamps carry a real light, so phones stay fast.
func set_night_lights(strength: float) -> void:
	_night_strength = clampf(strength, 0.0, 1.0)
	for head in _lamp_heads:
		head.visible = _night_strength > 0.0
	for light in _lamp_lights:
		light.visible = _night_strength > 0.0
		light.light_energy = 2.6 * _night_strength


func _process(_delta: float) -> void:
	if _player == null:
		return
	var player_z := _player.global_position.z
	for node in _recycled:
		var half: float = node.get_meta("half", 0.0)
		while node.position.z - half > player_z + BEHIND:
			node.position.z -= PERIOD
		while node.position.z - half < player_z + BEHIND - PERIOD:
			node.position.z += PERIOD
	# Solid lines look the same wherever they are, so they just follow.
	_lines.position.z = player_z
	if _night_strength > 0.0:
		# Snap the pooled lights to the nearest lamp stations (every 40 m).
		var station := roundf((player_z + 20.0) / 40.0) * 40.0 - 20.0
		var index := 0
		for offset in [40.0, 0.0, -40.0]:
			for side in [-1.0, 1.0]:
				_lamp_lights[index].position = Vector3(side * 7.75, 8.3, station + offset)
				index += 1


## z is the distance down the road from the start of a period.
func _place(node: Node3D, x: float, z: float, half: float = 0.0) -> void:
	node.position = Vector3(x, 0.0, -z)
	node.set_meta("half", half)
	add_child(node)
	_recycled.append(node)


func _build_lines() -> void:
	_lines = Node3D.new()
	add_child(_lines)
	var yellow := Color(0.95, 0.72, 0.05)
	var left := IranMesh.new()
	left.box(Vector3(-7.25, 0.004, -180.0), Vector3(0.16, 0.004, 460.0), yellow)
	left.box(Vector3(7.25, 0.004, -180.0), Vector3(0.16, 0.004, 460.0), Color(0.92, 0.92, 0.90))
	_lines.add_child(left.instance(0.0))
	var centre := IranMesh.new()
	for x in [-0.14, 0.14]:
		centre.box(Vector3(x, 0.006, -180.0), Vector3(0.14, 0.004, 460.0), yellow)
	_centre_line = centre.instance(0.0)
	_centre_line.visible = false
	_lines.add_child(_centre_line)


## Guard rails on both sides, street lights and reflectors, one mesh per chunk.
func _build_furniture() -> void:
	var rail := Color(0.66, 0.69, 0.72)
	var pole := Color(0.42, 0.45, 0.48)
	var mesh := IranMesh.new()
	for side in [-1.0, 1.0]:
		var x: float = side * RAIL_X
		mesh.box(Vector3(x, 0.68, -CHUNK * 0.5), Vector3(0.07, 0.30, CHUNK), rail)
		mesh.box(Vector3(x - side * 0.045, 0.68, -CHUNK * 0.5), Vector3(0.03, 0.09, CHUNK), pole)
		for i in int(CHUNK / 4.0):
			mesh.box(Vector3(x + side * 0.08, 0.40, -i * 4.0), Vector3(0.09, 0.80, 0.12), pole)
			if i % 3 == 0:
				mesh.box(Vector3(x - side * 0.07, 0.70, -i * 4.0), Vector3(0.02, 0.09, 0.09),
						Color(1.0, 0.78, 0.1) if side < 0.0 else Color(0.95, 0.95, 0.95))
	for i in 3:
		var z := -20.0 - i * 40.0
		for side in [-1.0, 1.0]:
			var x: float = side * 9.6
			mesh.cylinder(Vector3(x, 0, z), 0.14, 8.6, pole, 6, 0.08)
			mesh.box(Vector3(x - side * 0.9, 8.55, z), Vector3(1.9, 0.09, 0.09), pole)
			mesh.box(Vector3(x - side * 1.85, 8.48, z), Vector3(0.6, 0.14, 0.28), Color(0.55, 0.55, 0.52))
	var chunk := mesh.instance(360.0)
	var heads := IranMesh.new()
	for i in 3:
		var z := -20.0 - i * 40.0
		for side in [-1.0, 1.0]:
			heads.box(Vector3(side * 7.75, 8.40, z), Vector3(0.55, 0.06, 0.24), Color(1.0, 0.82, 0.45))
	var head_chunk := heads.instance(360.0)
	var head_material := StandardMaterial3D.new()
	head_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	head_material.albedo_color = Color(1.0, 0.82, 0.45)
	head_material.emission_enabled = true
	head_material.emission = Color(1.0, 0.75, 0.38)
	head_material.emission_energy_multiplier = 3.0
	head_chunk.material_override = head_material
	for i in int(PERIOD / CHUNK):
		var node := Node3D.new()
		node.add_child(chunk.duplicate())
		var head := head_chunk.duplicate() as MeshInstance3D
		head.visible = false
		node.add_child(head)
		_lamp_heads.append(head)
		_place(node, 0.0, i * CHUNK - CHUNK, CHUNK)
	chunk.free()
	head_chunk.free()
	for i in 6:
		var light := OmniLight3D.new()
		light.light_color = Color(1.0, 0.78, 0.45)
		light.light_energy = 0.0
		light.omni_range = 30.0
		light.omni_attenuation = 1.4
		light.shadow_enabled = false
		light.visible = false
		add_child(light)
		_lamp_lights.append(light)


func _build_signs() -> void:
	_place(IranSigns.guide([["تهران", "۱۲"], ["قم", "۱۴۸"], ["اصفهان", "۴۵۰"]]), SIGN_X + 1.0, 60.0)
	_place(IranSigns.speed_limit("۱۱۰"), SIGN_X, 105.0)
	_place(IranSigns.info("پمپ بنزین", "۲۰۰ متر", IranSigns.BLUE), SIGN_X + 1.0, 140.0)
	_place(IranSigns.gantry("مشهد", "تهران"), 0.0, 255.0)
	_place(IranSigns.kilometre("۲۵"), SIGN_X - 0.6, 290.0)
	_place(IranSigns.warning("camel", "عبور شتر"), SIGN_X, 320.0)
	_place(IranSigns.info("کاروانسرای عباسی", "۱۵۰ متر", IranSigns.BROWN), SIGN_X + 1.0, 345.0)
	_place(IranSigns.exit("گرمسار", "۲۵"), SIGN_X + 1.0, 440.0)
	_place(IranSigns.speed_limit("۱۲۰"), SIGN_X, 500.0)
	_place(IranSigns.info("مجتمع رفاهی و نمازخانه", "۴۰۰ متر", IranSigns.BLUE), SIGN_X + 1.0, 545.0)
	_place(IranSigns.kilometre("۲۶"), SIGN_X - 0.6, 600.0)
	_place(IranSigns.warning("deer", "عبور حیوانات"), SIGN_X, 680.0)
	_place(IranSigns.gantry("اصفهان", "شیراز"), 0.0, 735.0)
	_place(IranSigns.warning("bang", "احتیاط: چاله"), SIGN_X, 775.0)
	_place(IranSigns.guide([["سمنان", "۹۵"], ["شاهرود", "۲۸۰"], ["مشهد", "۷۹۰"]]), SIGN_X + 1.0, 815.0)


func _build_places() -> void:
	# Right side: fuel station and service complex.
	_place(IranBuildings.fuel_station(), 17.0, 185.0, 12.0)
	_place(IranSigns.name_plate("جایگاه سوخت", IranSigns.BLUE), 13.0, 165.0)
	_place(IranBuildings.service_complex(), 17.0, 590.0, 18.0)
	_place(IranSigns.name_plate("مجتمع رفاهی کویر", IranSigns.GREEN), 12.6, 565.0)
	# Left side: the same buildings turned to face the road.
	var inn := IranBuildings.caravanserai()
	_turned(inn, -19.0, 390.0, 16.0)
	_turned(IranBuildings.village(1404), -20.0, 110.0, 28.0)
	_turned(IranBuildings.village(1357), -24.0, 660.0, 28.0)
	_place(IranBuildings.village(1379), 24.0, 440.0, 28.0)
	for data in [[-13.0, 130.0, 10], [13.5, 30.0, 12], [-13.0, 690.0, 12], [13.5, 455.0, 8], [-13.5, 820.0, 8]]:
		var z: float = data[1]
		_place(IranBuildings.trees(int(data[2]), int(z)), data[0], z, 0.0)


func _turned(node: Node3D, x: float, z: float, half: float) -> void:
	_place(node, x, z, half)
	node.rotation.y = PI

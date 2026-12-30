class_name SpeedCameraManager
extends Node3D
## Iranian speed cameras (دوربین کنترل سرعت) at fixed points of the road.
## Each gantry has a camera, a "دوربین کنترل سرعت" board and a round speed limit
## sign. When the player drives past a gantry faster than its limit, one fine
## is recorded in the Economy save and a Persian notice is shown. It only reads
## the player, so traffic, driving and collisions are not changed.

signal fined(amount: int, speed_kmh: int, limit_kmh: int)

const CAMERA_COUNT := 4
## Distance between two cameras along the road (m).
const SPACING := 420.0
## The first camera is this far ahead of the start line (m).
const FIRST_AHEAD := 210.0
## A camera behind the player by this much is moved to the front again.
const RECYCLE_BEHIND := 45.0
## Speed limits of the cameras, in rotation (km/h).
const LIMITS: Array[int] = [80, 100, 60, 110]
## Fine in toman: light for a small overspeed, heavy for a fast one.
const FINE_LIGHT := 100000
const FINE_HEAVY := 200000
const HEAVY_OVER := 25.0
const TOAST_TIME := 3.5
const FONT: Font = preload("res://assets/fonts/Vazirmatn-Bold.ttf")
const POST_X := 9.3
const BEAM_Y := 6.1

## True while a run is going on. Main switches it on and off.
var running := false
var last_fine := 0
var total_fines := 0

var _player: PlayerCar
var _gantries: Array[Dictionary] = []
var _limit_index := 0
var _toast: Label
var _toast_tween: Tween
var _post_material: StandardMaterial3D
var _beam_material: StandardMaterial3D
var _board_blue: StandardMaterial3D
var _sign_white: StandardMaterial3D
var _sign_red: StandardMaterial3D
var _lens: StandardMaterial3D
var _flash: StandardMaterial3D


func setup(player: PlayerCar) -> void:
	_player = player


func _ready() -> void:
	_make_materials()
	for i in CAMERA_COUNT:
		var gantry := _make_gantry()
		add_child(gantry)
		_gantries.append({"node": gantry, "limit": LIMITS[i % LIMITS.size()], "armed": false})
	_build_toast()
	stop()


## Places the cameras ahead of the player and starts watching his speed.
func start() -> void:
	if _player == null:
		return
	_limit_index = 0
	var player_z := _player.global_position.z
	for i in _gantries.size():
		var entry: Dictionary = _gantries[i]
		var node: Node3D = entry["node"]
		node.position.z = player_z - FIRST_AHEAD - float(i) * SPACING
		entry["armed"] = true
		entry["limit"] = LIMITS[_limit_index % LIMITS.size()]
		_limit_index += 1
		_update_sign(entry)
	running = true
	_toast.modulate.a = 0.0


func stop() -> void:
	running = false


func get_gantry_positions() -> PackedFloat32Array:
	var result := PackedFloat32Array()
	for entry in _gantries:
		result.append((entry["node"] as Node3D).position.z)
	return result


func _physics_process(delta: float) -> void:
	if not running or _player == null:
		return
	var player_z := _player.global_position.z
	for entry in _gantries:
		var node: Node3D = entry["node"]
		if bool(entry["armed"]) and player_z <= node.position.z:
			entry["armed"] = false
			_check(entry)
		if node.position.z > player_z + RECYCLE_BEHIND:
			node.position.z -= float(CAMERA_COUNT) * SPACING
			entry["armed"] = true
			entry["limit"] = LIMITS[_limit_index % LIMITS.size()]
			_limit_index += 1
			_update_sign(entry)


func _check(entry: Dictionary) -> void:
	var limit := int(entry["limit"])
	var speed := _player.get_speed_kmh()
	if _player.get_forward_speed() < 1.0 or speed <= float(limit) + 1.0:
		return
	var amount := FINE_LIGHT if speed - float(limit) <= HEAVY_OVER else FINE_HEAVY
	var speed_int := int(round(speed))
	total_fines += amount
	last_fine = amount
	var total := int(Economy.get_value("fines", "total", 0)) + amount
	var count := int(Economy.get_value("fines", "count", 0)) + 1
	Economy.stage("fines", "total", total)
	Economy.stage("fines", "count", count)
	Economy.stage("fines", "last", amount)
	Economy.save()
	_show_toast("دوربین کنترل سرعت!  سرعت %s در محدوده %s کیلومتر بر ساعت\nجریمه: %s تومان" % [
			Fa.num(speed_int), Fa.num(limit), Fa.num(amount)])
	fined.emit(amount, speed_int, limit)


func _show_toast(text: String) -> void:
	_toast.text = text
	_toast.modulate.a = 1.0
	if _toast_tween != null:
		_toast_tween.kill()
	_toast_tween = create_tween()
	_toast_tween.tween_interval(TOAST_TIME)
	_toast_tween.tween_property(_toast, "modulate:a", 0.0, 0.6)


func _build_toast() -> void:
	var layer := CanvasLayer.new()
	layer.name = "CameraNotice"
	layer.layer = 13
	add_child(layer)
	_toast = Label.new()
	_toast.layout_direction = Control.LAYOUT_DIRECTION_LTR
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.add_theme_font_override("font", FONT)
	_toast.add_theme_font_size_override("font_size", 24)
	_toast.add_theme_color_override("font_color", Color(1.0, 0.82, 0.35))
	_toast.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	_toast.add_theme_constant_override("outline_size", 8)
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_toast)
	_toast.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_toast.offset_top = 150.0
	_toast.offset_bottom = 230.0
	_toast.modulate.a = 0.0


# --- Gantry ---------------------------------------------------------------

func _make_gantry() -> Node3D:
	var root := Node3D.new()
	root.name = "SpeedCamera"
	# Two posts beside the asphalt and a beam over the road.
	for side in [-1.0, 1.0]:
		_box(root, _post_material, Vector3(side * POST_X, BEAM_Y * 0.5, 0.0),
				Vector3(0.26, BEAM_Y, 0.26))
	_box(root, _beam_material, Vector3(0.0, BEAM_Y, 0.0), Vector3(POST_X * 2.0 + 0.26, 0.30, 0.30))
	# Two camera boxes that look at the oncoming lanes (+Z).
	for x in [-2.6, 2.6]:
		_box(root, _post_material, Vector3(x, BEAM_Y - 0.42, 0.12), Vector3(0.34, 0.30, 0.56))
		var lens := CylinderMesh.new()
		lens.top_radius = 0.10
		lens.bottom_radius = 0.10
		lens.height = 0.05
		lens.radial_segments = 12
		lens.material = _lens
		var lens_node := MeshInstance3D.new()
		lens_node.mesh = lens
		lens_node.position = Vector3(x, BEAM_Y - 0.42, 0.42)
		lens_node.rotation.x = PI * 0.5
		root.add_child(lens_node)
		_box(root, _flash, Vector3(x + 0.42, BEAM_Y - 0.40, 0.20), Vector3(0.14, 0.12, 0.10))
	# Blue board over the middle of the beam: "دوربین کنترل سرعت".
	_box(root, _board_blue, Vector3(0.0, BEAM_Y + 0.72, 0.0), Vector3(4.40, 0.92, 0.09))
	_box(root, _sign_white, Vector3(0.0, BEAM_Y + 1.20, 0.0), Vector3(4.50, 0.05, 0.11))
	_box(root, _sign_white, Vector3(0.0, BEAM_Y + 0.24, 0.0), Vector3(4.50, 0.05, 0.11))
	var title := _label("دوربین کنترل سرعت", Color(0.97, 0.98, 1.0), 96, 0.0072)
	title.position = Vector3(0.0, BEAM_Y + 0.72, 0.06)
	root.add_child(title)
	# Round speed limit sign on the right post, facing the traffic.
	var sign_y := 2.85
	var disc := CylinderMesh.new()
	disc.top_radius = 0.62
	disc.bottom_radius = 0.62
	disc.height = 0.06
	disc.radial_segments = 32
	disc.material = _sign_white
	var disc_node := MeshInstance3D.new()
	disc_node.mesh = disc
	disc_node.position = Vector3(POST_X, sign_y, 0.20)
	disc_node.rotation.x = PI * 0.5
	root.add_child(disc_node)
	var ring := TorusMesh.new()
	ring.inner_radius = 0.50
	ring.outer_radius = 0.63
	ring.rings = 32
	ring.ring_segments = 8
	ring.material = _sign_red
	var ring_node := MeshInstance3D.new()
	ring_node.mesh = ring
	ring_node.position = Vector3(POST_X, sign_y, 0.24)
	ring_node.rotation.x = PI * 0.5
	root.add_child(ring_node)
	var number := _label("۸۰", Color(0.05, 0.05, 0.06), 150, 0.0070)
	number.position = Vector3(POST_X, sign_y, 0.28)
	root.add_child(number)
	root.set_meta("number_label", number)
	return root


func _update_sign(entry: Dictionary) -> void:
	var root: Node3D = entry["node"]
	var number := root.get_meta("number_label") as Label3D
	if number != null:
		number.text = Fa.num(int(entry["limit"]))


func _box(root: Node3D, material: Material, center: Vector3, size: Vector3) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = center
	node.visibility_range_end = 280.0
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
	label.visibility_range_end = 280.0
	return label


func _make_materials() -> void:
	_post_material = _mat(Color(0.36, 0.38, 0.41), 0.55, 0.4)
	_beam_material = _mat(Color(0.30, 0.32, 0.35), 0.6, 0.5)
	_board_blue = _mat(Color(0.05, 0.20, 0.50), 0.35, 0.1)
	_sign_white = _mat(Color(0.95, 0.95, 0.93), 0.45, 0.0)
	_sign_red = _mat(Color(0.75, 0.06, 0.05), 0.4, 0.1)
	_lens = _mat(Color(0.02, 0.02, 0.03), 0.08, 0.5)
	_flash = StandardMaterial3D.new()
	_flash.albedo_color = Color(0.95, 0.95, 0.9)
	_flash.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_flash.emission_enabled = true
	_flash.emission = Color(1.0, 0.95, 0.8)
	_flash.emission_energy_multiplier = 1.0


func _mat(color: Color, roughness: float, metallic: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	material.metallic = metallic
	return material

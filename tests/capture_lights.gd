extends Node3D
## Night audit capture: front/rear with lamps lit and cockpit view for a
## few cars. Run with a display (Xvfb):
##   xvfb-run godot --path . tests/capture_lights.tscn
## PNGs land in screenshots/lights/.

const IDS: Array[String] = ["tara", "pride-saba", "tiggo8", "206xs", "shahin", "paykan"]
const SHOTS := ["front", "rear", "cockpit"]

var _i := 0
var _shot := 0
var _wait := 0
var _space: Node3D
var _lights: CarLights
var _cam: Camera3D
var _label: Label


func _ready() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.02, 0.03, 0.06)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.25, 0.30, 0.42)
	e.ambient_light_energy = 0.55
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.glow_enabled = true
	env.environment = e
	add_child(env)
	var moon := DirectionalLight3D.new()
	moon.rotation_degrees = Vector3(-55, 30, 0)
	moon.light_energy = 0.25
	moon.light_color = Color(0.7, 0.8, 1.0)
	add_child(moon)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(40, 40)
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.10, 0.10, 0.12)
	plane.material = gm
	ground.mesh = plane
	add_child(ground)
	_cam = Camera3D.new()
	_cam.fov = 42
	_cam.near = 0.04
	add_child(_cam)
	var layer := CanvasLayer.new()
	add_child(layer)
	_label = Label.new()
	_label.add_theme_font_size_override("font_size", 36)
	_label.position = Vector2(24, 16)
	layer.add_child(_label)
	DirAccess.make_dir_recursive_absolute("res://screenshots/lights")
	_show()


func _show() -> void:
	if _space != null:
		remove_child(_space)
		_space.queue_free()
		_space = null
	if _i >= IDS.size():
		print("CAPTURE_DONE ", IDS.size())
		get_tree().quit()
		return
	var id := IDS[_i]
	# Model space like CarVisuals: front +Z, left +X.
	_space = Node3D.new()
	_space.transform = Transform3D(Basis(Vector3(-1, 0, 0), Vector3(0, 1, 0),
			Vector3(0, 0, -1)), Vector3.ZERO)
	add_child(_space)
	var model := CarCatalog.build_model(id)
	_space.add_child(model)
	var body := Node3D.new()
	_space.add_child(body)
	_lights = CarLights.install(_space, body, id)
	_lights.set_lights(true)
	_lights.set_brake(true)
	_lights.set_reverse(true)
	_lights.set_indicators(-1, false, true)
	# Real beams from the head lamps, like GraphicsDirector.
	for at in [_lights.lamp_position("head_l"), _lights.lamp_position("head_r")]:
		var spot := SpotLight3D.new()
		spot.position = _space.to_global(Vector3(at.x, maxf(at.y, 0.6), at.z))
		spot.rotation_degrees = Vector3(-4, 0, 0)
		spot.light_color = Color(1.0, 0.94, 0.8)
		spot.light_energy = 3.0
		spot.spot_range = 40.0
		spot.spot_angle = 27.0
		add_child(spot)
		spot.set_meta("beam", true)
	_shot = 0
	_wait = 0
	_place_camera()


func _place_camera() -> void:
	var id := IDS[_i]
	var kind: String = SHOTS[_shot]
	_label.text = id + " " + kind
	_cam.fov = 42
	if kind == "front":
		# World: car front faces -Z, its left is -X.
		_cam.global_position = Vector3(-3.4, 1.5, -5.2)
		_cam.look_at(Vector3(0, 0.65, -0.6), Vector3.UP)
	elif kind == "rear":
		_cam.global_position = Vector3(-3.4, 1.6, 5.2)
		_cam.look_at(Vector3(0, 0.7, 0.6), Vector3.UP)
	else:
		_cam.fov = 72
		var eye := _lights.global_transform * _lights.driver_eye()
		_cam.global_position = eye
		_cam.global_basis = Basis.from_euler(Vector3(-0.055, 0, 0))


func _process(_delta: float) -> void:
	_wait += 1
	if _wait < 6:
		return
	_wait = 0
	var image := get_viewport().get_texture().get_image()
	var path := "res://screenshots/lights/%s_%s.png" % [IDS[_i], SHOTS[_shot]]
	image.save_png(path)
	print("SHOT ", path)
	_shot += 1
	if _shot >= SHOTS.size():
		for child in get_children():
			if child.has_meta("beam"):
				remove_child(child)
				child.queue_free()
		_i += 1
		_show()
	else:
		_place_camera()

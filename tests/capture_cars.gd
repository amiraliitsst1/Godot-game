extends Node3D
## Audit capture: front+rear PNG of every new car. Run with a display (Xvfb).
var _ids: Array[String] = []
var _i := 0
var _model: Node3D
var _cam: Camera3D
var _label: Label
var _phase := 0
var _wait := 0

func _ready() -> void:
	for car in CarCatalog.CARS:
		if bool(car.get("glb23", false)):
			_ids.append(String(car["id"]))
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.75, 0.82, 0.9)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.7, 0.75, 0.85)
	e.ambient_light_energy = 0.8
	env.environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 35, 0)
	sun.light_energy = 1.2
	add_child(sun)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(30, 30)
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.35, 0.36, 0.38)
	plane.material = gm
	ground.mesh = plane
	add_child(ground)
	_cam = Camera3D.new()
	_cam.fov = 40
	add_child(_cam)
	var layer := CanvasLayer.new()
	add_child(layer)
	_label = Label.new()
	_label.add_theme_font_size_override("font_size", 36)
	_label.position = Vector2(24, 16)
	layer.add_child(_label)
	DirAccess.make_dir_recursive_absolute("res://screenshots/cars22")
	_show()

func _show() -> void:
	if _model != null:
		remove_child(_model)
		_model.queue_free()
		_model = null
	if _i >= _ids.size():
		print("CAPTURE_DONE ", _ids.size())
		get_tree().quit()
		return
	_model = CarCatalog.build_model(_ids[_i])
	add_child(_model)
	_label.text = _ids[_i]
	_phase = 0
	_wait = 0
	_place_cam(true)

func _place_cam(front: bool) -> void:
	# Model front points +Z.
	var pos := Vector3(4.6, 2.4, 5.6) if front else Vector3(4.6, 2.4, -5.6)
	_cam.look_at_from_position(pos, Vector3(0, 0.55, 0))

func _process(_delta: float) -> void:
	_wait += 1
	if _wait < 6:
		return
	_wait = 0
	var img := get_viewport().get_texture().get_image()
	var suffix := "front" if _phase == 0 else "rear"
	img.save_png("res://screenshots/cars22/%s-%s.png" % [_ids[_i], suffix])
	print("SHOT ", _ids[_i], " ", suffix)
	if _phase == 0:
		_phase = 1
		_place_cam(false)
	else:
		_i += 1
		_show()

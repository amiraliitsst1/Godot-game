extends Node3D
var _wait := 0
var _shots := [["pride132-new", "/home/hatch/workspace/your_files/tyre-pride-closeup.png"], ["dena-plus-new", "/home/hatch/workspace/your_files/tyre-dena-closeup.png"]]
var _index := 0
var _model: Node3D
var _cam: Camera3D
func _ready() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.75, 0.82, 0.9)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.7, 0.75, 0.85)
	e.ambient_light_energy = 0.9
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
	_cam.fov = 38
	add_child(_cam)
	_cam.current = true
	_show()
func _show() -> void:
	if _model:
		remove_child(_model)
		_model.queue_free()
	_model = CarCatalog.build_model(_shots[_index][0])
	add_child(_model)
	_cam.look_at_from_position(Vector3(-2.2, 0.55, 2.6), Vector3(-0.8, 0.30, 1.30))
	_wait = 0
func _process(_delta: float) -> void:
	_wait += 1
	if _wait < 12:
		return
	var img := get_viewport().get_texture().get_image()
	print("save ", _shots[_index][1], " ", img.save_png(_shots[_index][1]))
	_index += 1
	if _index >= _shots.size():
		get_tree().quit()
	else:
		_show()

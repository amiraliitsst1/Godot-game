extends Node3D
var _wait := 0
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
	var original := CarCatalog.exhaust_index("pars-tu5")
	CarCatalog.set_exhaust("pars-tu5", 1)
	var model := CarCatalog.build_model("pars-tu5")
	add_child(model)
	CarCatalog.set_exhaust("pars-tu5", original)
	var cam := Camera3D.new()
	cam.fov = 40
	add_child(cam)
	cam.look_at_from_position(Vector3(-2.9, 0.85, -4.6), Vector3(0, 0.40, -0.7))
	cam.current = true
func _process(_delta: float) -> void:
	_wait += 1
	if _wait < 10:
		return
	var img := get_viewport().get_texture().get_image()
	print("save ", img.save_png("/home/hatch/workspace/your_files/pars-sport-muffler.png"))
	print("SHOT muffler")
	get_tree().quit()

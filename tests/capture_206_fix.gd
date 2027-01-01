extends Node3D
## Close-up captures of the Iranian 206 lamps and body, fixed cameras.
## Usage: godot --path . tests/capture_206_fix.tscn -- before
var _cam: Camera3D
var _phase := 0
var _wait := 0
var _prefix := "before"
const OUT := "/home/hatch/workspace/your_files/peugeot-206-fbx/"

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_prefix = String(args[0])
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color(0.24, 0.48, 0.84)
	sky_material.sky_horizon_color = Color(0.7, 0.8, 0.9)
	sky_material.ground_bottom_color = Color(0.58, 0.52, 0.4)
	sky_material.ground_horizon_color = Color(0.7, 0.8, 0.9)
	var sky := Sky.new()
	sky.sky_material = sky_material
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_color = Color(0.68, 0.74, 0.84)
	environment.ambient_light_energy = 0.7
	environment.ambient_light_sky_contribution = 0.35
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	environment.tonemap_exposure = 0.88
	environment.adjustment_enabled = true
	environment.adjustment_contrast = 1.04
	environment.adjustment_saturation = 1.04
	var world := WorldEnvironment.new()
	world.environment = environment
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48.0, 38.0, 0.0)
	sun.light_energy = 1.15
	sun.shadow_enabled = true
	sun.shadow_opacity = 0.75
	add_child(sun)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(60, 60)
	var gm := StandardMaterial3D.new()
	gm.albedo_texture = preload("res://assets/textures/road/road_asphalt.png")
	gm.roughness = 0.9
	gm.uv1_scale = Vector3(14, 14, 1)
	plane.material = gm
	ground.mesh = plane
	add_child(ground)
	var model := CarCatalog.build_model("206xs")
	add_child(model)
	_cam = Camera3D.new()
	_cam.fov = 38.0
	add_child(_cam)
	_place(0)

func _place(phase: int) -> void:
	# Model front points +Z, left side +X.
	match phase:
		0: # front lamp close-up
			_cam.look_at_from_position(Vector3(1.55, 0.95, 3.15), Vector3(0.35, 0.62, 1.75))
		1: # rear lamp close-up
			_cam.look_at_from_position(Vector3(1.65, 1.05, -3.15), Vector3(0.30, 0.72, -1.80))
		2: # side body close-up
			_cam.look_at_from_position(Vector3(3.6, 1.15, 0.55), Vector3(0.0, 0.62, 0.15))
		3: # full front three-quarter
			_cam.look_at_from_position(Vector3(3.6, 1.70, 4.6), Vector3(0, 0.55, 0))
		4: # full rear three-quarter
			_cam.look_at_from_position(Vector3(3.6, 1.70, -4.6), Vector3(0, 0.55, 0))

func _process(_delta: float) -> void:
	_wait += 1
	if _wait < 12:
		return
	_wait = 0
	var suffix: String = ["frontlamp", "rearlamp", "side", "front", "rear"][_phase]
	var path := OUT + "206fix-%s-%s.png" % [_prefix, suffix]
	get_viewport().get_texture().get_image().save_png(path)
	print("SHOT ", path)
	_phase += 1
	if _phase > 4:
		get_tree().quit()
	else:
		_place(_phase)

extends Node3D
## Before/after capture of the realistic-sample car (Pars TU5) with a fixed
## camera, sun and ground. Usage:
##   godot --path . tests/capture_realistic.tscn -- before
## The environment mirrors scenes/main.tscn (day) so the photos show what
## the player sees in the game, not a studio render.
var _cam: Camera3D
var _phase := 0
var _wait := 0
var _prefix := "before"
var _out := ""

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_prefix = String(args[0])
	_out = ProjectSettings.globalize_path("res://screenshots/realistic")
	DirAccess.make_dir_recursive_absolute(_out)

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
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 70.0
	add_child(sun)
	RenderingServer.directional_soft_shadow_filter_set_quality(
			RenderingServer.SHADOW_QUALITY_SOFT_LOW)

	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(60, 60)
	var gm := StandardMaterial3D.new()
	gm.albedo_texture = preload("res://assets/textures/road/road_asphalt.png")
	gm.roughness = 0.9
	gm.metallic_specular = 0.25
	gm.uv1_scale = Vector3(14, 14, 1)
	gm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	plane.material = gm
	ground.mesh = plane
	add_child(ground)

	var model := CarCatalog.build_model("pars-tu5")
	add_child(model)
	_probe(model)

	_cam = Camera3D.new()
	_cam.fov = 38.0
	add_child(_cam)
	_place_cam(true)

func _probe(model: Node) -> void:
	var seen := {}
	var bounds := AABB()
	var first := true
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null:
			continue
		var box: AABB = mi.global_transform * mi.get_aabb()
		bounds = box if first else bounds.merge(box)
		first = false
		for surface in mi.mesh.get_surface_count():
			var mat := mi.get_active_material(surface) as StandardMaterial3D
			if mat == null:
				continue
			var key := String(mat.resource_name)
			if seen.has(key):
				continue
			seen[key] = true
			print("MAT ", key, " node=", mi.name,
					" albedo=", mat.albedo_color,
					" tex=", mat.albedo_texture != null,
					" metallic=", mat.metallic, " rough=", mat.roughness,
					" spec=", mat.metallic_specular,
					" transp=", mat.transparency,
					" clearcoat=", mat.clearcoat_enabled)
	print("BOUNDS pos=", bounds.position, " size=", bounds.size)

func _place_cam(front: bool) -> void:
	# Model front points +Z. Fixed for before and after.
	var pos := Vector3(4.3, 1.85, 5.3) if front else Vector3(4.3, 1.85, -5.3)
	_cam.look_at_from_position(pos, Vector3(0, 0.55, 0))


func _place_body_cam() -> void:
	# Close-up of the front fender, front door and side trim.
	_cam.look_at_from_position(Vector3(3.3, 1.25, 3.1),
			Vector3(0.45, 0.62, 0.75))

func _process(_delta: float) -> void:
	_wait += 1
	if _wait < 10:
		return
	_wait = 0
	var img := get_viewport().get_texture().get_image()
	var suffix: String = ["front", "rear", "body"][_phase]
	var path := "%s/pars-%s-%s.png" % [_out, _prefix, suffix]
	img.save_png(path)
	print("SHOT ", path)
	if _phase == 0:
		_phase = 1
		_place_cam(false)
	elif _phase == 1:
		_phase = 2
		_place_body_cam()
	else:
		get_tree().quit()

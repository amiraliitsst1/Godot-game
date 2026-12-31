class_name GraphicsDirector
extends Node3D
## Adds the scenery and effects to the running scene and applies the chosen
## quality. It only changes how things look; driving, traffic and controls are
## left alone.

const SCREEN_SHADER := preload("res://shaders/screen_effects.gdshader")
const ASPHALT := preload("res://assets/textures/road/road_asphalt.png")
## Render layer of the player car, which the reflection probe must not see.
const CAR_LAYER := 2
## Direction towards the sun in HIGH: ahead and to the left, low enough to see.
const LOW_SUN := Vector3(-0.46, 0.34, -0.82)

var _player: PlayerCar
var _camera: Camera3D
var _road: RoadManager
var _sun: DirectionalLight3D
var _environment: Environment
var _scenery: Scenery
var _tyres: TyreEffects
var _dust: CPUParticles3D
var _probe: ReflectionProbe
var _screen: MeshInstance3D
var _screen_material: ShaderMaterial
var _sun_basis: Basis
var _quality := GraphicsSettings.MEDIUM

static var _road_normal: Texture2D
static var _road_height: Texture2D
static var _puff_texture: Texture2D


func setup(player: PlayerCar, camera: Camera3D, road: RoadManager, sun: DirectionalLight3D,
		environment: Environment) -> void:
	_player = player
	_camera = camera
	_road = road
	_sun = sun
	_environment = environment
	_sun_basis = sun.basis


func _ready() -> void:
	_scenery = Scenery.new()
	_scenery.name = "Scenery"
	add_child(_scenery)
	# The terrain replaces the flat ground planes of the road.
	for segment in _road._segments:
		segment.layers = 1 | Scenery.REFLECTED_LAYER
		var ground := segment.get_node_or_null("Ground") as Node3D
		if ground != null:
			ground.visible = false
	_tyres = TyreEffects.new()
	_tyres.name = "TyreEffects"
	_tyres.setup(_player)
	add_child(_tyres)
	_dust = _dust_emitter()
	add_child(_dust)

	_screen_material = ShaderMaterial.new()
	_screen_material.shader = SCREEN_SHADER
	# Drawn first of the see-through things, so smoke and dust stay on top.
	_screen_material.render_priority = -100
	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	quad.material = _screen_material
	_screen = MeshInstance3D.new()
	_screen.name = "ScreenEffects"
	_screen.mesh = quad
	_screen.extra_cull_margin = 16384.0
	_screen.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_screen)


func apply(quality: int) -> void:
	_quality = quality
	var high := quality == GraphicsSettings.HIGH
	var low := quality == GraphicsSettings.LOW
	_scenery.set_quality(quality)
	_tyres.set_quality(quality)

	var view := get_viewport()
	view.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][quality]
	view.scaling_3d_scale = 0.77 if low else 1.0

	# Cascaded shadow maps: two cascades, or four with soft edges in HIGH.
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if high \
			else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	_sun.directional_shadow_max_distance = [40.0, 70.0, 100.0][quality]
	_sun.directional_shadow_blend_splits = high
	RenderingServer.directional_shadow_atlas_set_size(1024 if low else 2048, true)
	RenderingServer.directional_soft_shadow_filter_set_quality(
			RenderingServer.SHADOW_QUALITY_SOFT_LOW if high else RenderingServer.SHADOW_QUALITY_HARD)

	if high:
		_sun.basis = Basis.looking_at(-LOW_SUN.normalized(), Vector3.UP)
		_sun.light_color = Color(1.0, 0.9, 0.74)
		_sun.light_energy = 1.3
		_environment.ambient_light_energy = 1.15
	else:
		_sun.basis = _sun_basis
		_sun.light_color = Color.WHITE
		_sun.light_energy = 1.15
		_environment.ambient_light_energy = 0.9

	# Height fog: a light haze that lies low on the ground.
	_environment.fog_height = 3.5
	_environment.fog_height_density = 0.0 if low else 0.012

	_dust.visible = not low
	_dust.emitting = not low
	if not low:
		_dust.amount = 90 if high else 40

	_apply_road_detail()
	_apply_paint()
	_apply_probe()
	_screen.visible = not low
	_screen_material.set_shader_parameter("rays", 0.0)
	_screen_material.set_shader_parameter("blur", 0.0)


func _process(_delta: float) -> void:
	var at := _player.global_position
	_scenery.follow(at.z, _camera.global_position.z)
	_dust.global_position = Vector3(0.0, 0.7, at.z - 28.0)
	if _probe != null:
		_probe.global_position = Vector3(at.x, 2.0, at.z)
	if not _screen.visible:
		return
	_screen.global_position = _camera.global_position
	var size := get_viewport().get_visible_rect().size
	_screen_material.set_shader_parameter("car_uv",
			_camera.unproject_position(at + Vector3(0.0, 0.6, 0.0)) / size)
	_screen_material.set_shader_parameter("blur", smoothstep(18.0, 52.0, _player.get_forward_speed()))
	var sun_point := _camera.global_position + _sun.global_basis.z * 100.0
	var rays := 0.0
	if not _camera.is_position_behind(sun_point):
		_screen_material.set_shader_parameter("sun_uv", _camera.unproject_position(sun_point) / size)
		rays = (0.55 if _quality == GraphicsSettings.HIGH else 0.0) * clampf((-_camera.global_basis.z).dot(_sun.global_basis.z) * 2.0 - 0.6, 0.0, 1.0)
	_screen_material.set_shader_parameter("rays", rays)


## Real-time reflections of the road, terrain, mountains and sky (HIGH only).
func _apply_probe() -> void:
	var wanted := _quality == GraphicsSettings.HIGH
	if wanted and _probe == null:
		_probe = ReflectionProbe.new()
		_probe.name = "CarReflections"
		_probe.size = Vector3(60.0, 24.0, 90.0)
		_probe.max_distance = 260.0
		_probe.update_mode = ReflectionProbe.UPDATE_ALWAYS
		_probe.cull_mask = Scenery.REFLECTED_LAYER
		_probe.enable_shadows = false
		_probe.ambient_mode = ReflectionProbe.AMBIENT_DISABLED
		add_child(_probe)
	elif not wanted and _probe != null:
		remove_child(_probe)
		_probe.queue_free()
		_probe = null


## Asphalt grain: a normal map, plus parallax occlusion mapping in HIGH.
func _apply_road_detail() -> void:
	var material := _road.road_material as StandardMaterial3D
	if material == null:
		return
	var low := _quality == GraphicsSettings.LOW
	if not low and _road_normal == null:
		_make_road_maps()
	material.normal_enabled = not low
	material.normal_texture = null if low else _road_normal
	material.normal_scale = 0.8
	var high := _quality == GraphicsSettings.HIGH
	material.heightmap_enabled = high
	material.heightmap_texture = _road_height if high else null
	material.heightmap_scale = 1.2
	material.heightmap_deep_parallax = high
	material.heightmap_min_layers = 6
	material.heightmap_max_layers = 16


## Height and normal maps made from the asphalt picture of the project.
func _make_road_maps() -> void:
	var image := ASPHALT.get_image()
	if image.is_compressed():
		image.decompress()
	image.clear_mipmaps()
	image.convert(Image.FORMAT_L8)
	# Parallax reads white as deep, and the dark gaps lie between the stones.
	var height_image := image.duplicate() as Image
	var bytes := height_image.get_data()
	for i in bytes.size():
		# Painted lines are flat, not mountains.
		bytes[i] = 128 if bytes[i] > 150 else 255 - clampi((bytes[i] - 20) * 3, 0, 255)
	height_image = Image.create_from_data(height_image.get_width(), height_image.get_height(), false,
			Image.FORMAT_L8, bytes)
	var normal := height_image.duplicate() as Image
	normal.convert(Image.FORMAT_RGBA8)
	var width := normal.get_width()
	var tall := normal.get_height()
	var out := normal.get_data()
	for y in tall:
		for x in width:
			var dx := bytes[y * width + (x + 1) % width] - bytes[y * width + (x + width - 1) % width]
			var dy := bytes[((y + 1) % tall) * width + x] - bytes[((y + tall - 1) % tall) * width + x]
			var n := Vector3(dx / 255.0, dy / 255.0, 1.0).normalized()
			var at := (y * width + x) * 4
			out[at] = int((n.x * 0.5 + 0.5) * 255.0)
			out[at + 1] = int((n.y * 0.5 + 0.5) * 255.0)
			out[at + 2] = int((n.z * 0.5 + 0.5) * 255.0)
			out[at + 3] = 255
	normal = Image.create_from_data(width, tall, false, Image.FORMAT_RGBA8, out)
	normal.generate_mipmaps()
	height_image.generate_mipmaps()
	_road_normal = ImageTexture.create_from_image(normal)
	_road_height = ImageTexture.create_from_image(height_image)


## Metallic paint on the player's car (MEDIUM and HIGH). Works on copies of
## the materials, so traffic and the garage keep theirs.
func _apply_paint() -> void:
	var visuals := _player.get_visuals()
	if visuals == null:
		return
	var metallic := _quality > GraphicsSettings.LOW
	for node in visuals.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := node as MeshInstance3D
		if mesh_instance.mesh == null:
			continue
		mesh_instance.layers = CAR_LAYER
		for surface in mesh_instance.mesh.get_surface_count():
			var meta := "paint_original_%d" % surface
			if mesh_instance.has_meta(meta):
				mesh_instance.set_surface_override_material(surface, mesh_instance.get_meta(meta))
				mesh_instance.remove_meta(meta)
			if not metallic:
				continue
			var material := mesh_instance.get_active_material(surface)
			var painted: Material = null
			if material is StandardMaterial3D and material.clearcoat_enabled \
					and material.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED:
				painted = material.duplicate()
				painted.metallic = maxf(painted.metallic, 0.45)
				painted.roughness = minf(painted.roughness, 0.26)
			elif material is ShaderMaterial and material.shader != null \
					and material.shader.code.contains("paint_metallic"):
				painted = material.duplicate()
				painted.set_shader_parameter("paint_metallic", 0.45)
				painted.set_shader_parameter("paint_roughness", 0.22)
			if painted != null:
				mesh_instance.set_meta(meta, mesh_instance.get_surface_override_material(surface))
				mesh_instance.set_surface_override_material(surface, painted)


## A soft round sprite used for dust and smoke.
static func puff(color: Color) -> QuadMesh:
	if _puff_texture == null:
		var gradient := Gradient.new()
		gradient.set_color(0, Color(1, 1, 1, 1))
		gradient.set_color(1, Color(1, 1, 1, 0))
		var texture := GradientTexture2D.new()
		texture.gradient = gradient
		texture.width = 64
		texture.height = 64
		texture.fill = GradientTexture2D.FILL_RADIAL
		texture.fill_from = Vector2(0.5, 0.5)
		texture.fill_to = Vector2(1.0, 0.5)
		_puff_texture = texture
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/puff.gdshader")
	material.set_shader_parameter("tint", color)
	material.set_shader_parameter("sprite", _puff_texture)
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	quad.material = material
	return quad


## Dust blowing across the road ahead.
func _dust_emitter() -> CPUParticles3D:
	var dust := CPUParticles3D.new()
	dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	dust.name = "Dust"
	dust.mesh = puff(Color(0.82, 0.7, 0.52, 0.1))
	dust.amount = 40
	dust.lifetime = 4.0
	dust.preprocess = 4.0
	dust.local_coords = false
	dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	dust.emission_box_extents = Vector3(22.0, 0.6, 32.0)
	dust.direction = Vector3(1.0, 0.1, 0.0)
	dust.spread = 20.0
	dust.gravity = Vector3.ZERO
	dust.initial_velocity_min = 0.8
	dust.initial_velocity_max = 2.2
	dust.scale_amount_min = 1.2
	dust.scale_amount_max = 3.2
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0))
	fade.set_color(1, Color(1, 1, 1, 0))
	fade.add_point(0.5, Color(1, 1, 1, 1))
	dust.color_ramp = fade
	return dust

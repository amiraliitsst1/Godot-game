class_name TrafficMaterials
extends RefCounted
## Tuned materials for the AI traffic cars that come from irancar.zip.
## The original FBX materials are flat (roughness 1, metallic 0, opaque dark
## glass) and the car body has no texture. This class keeps every original
## mesh and texture of each car and builds a tuned material for every surface.
## Only the body paint material changes with the chosen paint colour, so the
## lights, plates, badges, rims, grilles and tyres stay as the models made them.

const WHITE_PAINT := Color(0.90, 0.91, 0.92)
## The classic light blue of the Iranian Nissan pickup (نیسان آبی).
const NISSAN_BLUE := Color(0.33, 0.57, 0.82)

## Material name of the painted body shell in each model. Zamyad is not in
## this table because its body uses the textured livery paint shader.
const BODY_KEYS := {
	"132": "body",
	"206h": "02 - Default",
	"405slx": "body",
	"L90": "body",
	"saipa nasim": "07 - Default",
	"t_samand": "paint_white", "t_tara": "paint_white", "t_shahin": "paint_white",
	"t_quik": "paint_white", "t_tiba": "paint_white", "t_saba": "paint_white",
}
## A model id that reuses the materials of another model: the police car is an
## L90 and the blue Nissan is the Zamyad pickup (the Iranian Nissan).
const MODEL_ALIAS := {"nissan": "zamyad"}

## Realistic car paint colours: [colour, metallic, roughness].
## White, silver, grey and black are more common in traffic (see PALETTE_WEIGHTS).
const PALETTE: Array = [
	[Color(0.92, 0.93, 0.94), 0.0, 0.24],    # white
	[Color(0.62, 0.64, 0.67), 0.55, 0.30],   # silver
	[Color(0.30, 0.32, 0.35), 0.25, 0.26],   # grey
	[Color(0.025, 0.028, 0.032), 0.1, 0.22], # black
	[Color(0.52, 0.035, 0.035), 0.1, 0.24],  # red
	[Color(0.045, 0.16, 0.42), 0.15, 0.24],  # blue
	[Color(0.035, 0.17, 0.10), 0.15, 0.24],  # dark green
	[Color(0.03, 0.06, 0.16), 0.2, 0.24],    # navy
	[Color(0.66, 0.60, 0.47), 0.3, 0.28],    # champagne beige
	[Color(0.25, 0.15, 0.09), 0.2, 0.26],    # brown
]
const PALETTE_WEIGHTS: Array = [4, 3, 3, 2, 1, 1, 1, 1, 1, 1]

# Original textures of the models (inside the .fbm folders of irancar.zip).
const TEX_132_ATLAS: Texture2D = preload("res://assets/models/traffic/132.fbm/pride132_atlas1.jpg")
const TEX_132_LOGO: Texture2D = preload("res://assets/models/traffic/132.fbm/logo.png")
const TEX_132_PLATE: Texture2D = preload("res://assets/models/traffic/132.fbm/pelakbozorg.jpg")
const TEX_132_WHEEL: Texture2D = preload("res://assets/models/traffic/132.fbm/wheel.png")

const TEX_206_BACK: Texture2D = preload("res://assets/models/traffic/206h.fbm/206-lamp.jpg")
const TEX_206_PLATE: Texture2D = preload("res://assets/models/traffic/206h.fbm/AGSPelak2.jpg")
const TEX_206_FRONT: Texture2D = preload("res://assets/models/traffic/206h.fbm/frontlamp.jpg")
const TEX_206_LOGO: Texture2D = preload("res://assets/models/traffic/206h.fbm/peugeot logo.jpg")
const TEX_206_WHEEL: Texture2D = preload("res://assets/models/traffic/206h.fbm/wheel.png")

const TEX_405_PLATE: Texture2D = preload("res://assets/models/traffic/405slx.fbm/AGSPelak2.jpg")
const TEX_405_BACK: Texture2D = preload("res://assets/models/traffic/405slx.fbm/bl.jpg")
const TEX_405_BADGE: Texture2D = preload("res://assets/models/traffic/405slx.fbm/extra.png")
const TEX_405_FRONT: Texture2D = preload("res://assets/models/traffic/405slx.fbm/fl.jpg")
const TEX_405_LOGO: Texture2D = preload("res://assets/models/traffic/405slx.fbm/logo.jpg")
const TEX_405_TIRE: Texture2D = preload("res://assets/models/traffic/405slx.fbm/tire.jpg")

const TEX_L90_ATLAS: Texture2D = preload("res://assets/models/traffic/L90.fbm/tex1.png")
const TEX_L90_TIRE: Texture2D = preload("res://assets/models/traffic/L90.fbm/tire.jpg")
const TEX_L90_WHEEL: Texture2D = preload("res://assets/models/traffic/L90.fbm/wheel.png")

const TEX_NASIM_FRONT: Texture2D = preload("res://assets/models/traffic/saipa nasim.fbm/Frontlight.jpg")
const TEX_NASIM_BACK: Texture2D = preload("res://assets/models/traffic/saipa nasim.fbm/backlight.jpg")
const TEX_NASIM_PLATE: Texture2D = preload("res://assets/models/traffic/saipa nasim.fbm/pelakbozorg.jpg")
const TEX_NASIM_RIM: Texture2D = preload("res://assets/models/traffic/saipa nasim.fbm/rim.jpg")
const TEX_NASIM_WHEEL: Texture2D = preload("res://assets/models/traffic/saipa nasim.fbm/wheel.png")

const TEX_ZAM_BODY: Texture2D = preload("res://assets/models/traffic/zamyad.fbm/bodycolor2.jpg")
const TEX_ZAM_BODY_NRM: Texture2D = preload("res://assets/models/traffic/zamyad.fbm/bodycolor2_NRM.jpg")
const TEX_ZAM_LAMPS: Texture2D = preload("res://assets/models/traffic/zamyad.fbm/Patrol2.jpg")
const TEX_ZAM_LIGHTS: Texture2D = preload("res://assets/models/traffic/zamyad.fbm/vehiclelights128.png")
const TEX_ZAM_WHEEL: Texture2D = preload("res://assets/models/traffic/zamyad.fbm/wheel.png")

## The Zamyad body has a blue livery texture (bands and the ZAMYAD logo).
## This shader keeps that texture and its normal map, and maps its brightness
## onto the chosen paint colour, so every Zamyad still shows its original
## embossed livery in a different, realistic colour.
const LIVERY_SHADER_CODE := """shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D body_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_texture : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 paint_color : source_color = vec3(0.92, 0.93, 0.94);
uniform float paint_metallic = 0.0;
uniform float paint_roughness = 0.24;

void fragment() {
	float luma = dot(texture(body_texture, UV).rgb, vec3(0.299, 0.587, 0.114));
	float shade = clamp(luma / 0.45, 0.55, 1.3);
	ALBEDO = paint_color * shade;
	NORMAL_MAP = texture(normal_texture, UV).rgb;
	NORMAL_MAP_DEPTH = 0.7;
	METALLIC = paint_metallic;
	ROUGHNESS = paint_roughness;
	SPECULAR = 0.55;
	CLEARCOAT = 1.0;
	CLEARCOAT_ROUGHNESS = 0.04;
}
"""

## The police car is the Samand. Its body texture is baked for its own UV
## layout: white paint with the green Rahvar band, lettering and badge.
const TEX_POLICE_BODY: Texture2D = preload("res://assets/models/traffic/samand_police_body.png")

## Plain surfaces of the police Samand: [colour, metallic, roughness].
const POLICE_SURFACES := {
	"03 - Default": [Color(0.03, 0.03, 0.035), 0.0, 0.55],
	"08 - Default": [Color(0.06, 0.06, 0.065), 0.0, 0.45],
	"07 - Default": [Color(0.04, 0.05, 0.06), 0.2, 0.06],
	"09 - Default": [Color(0.02, 0.02, 0.025), 0.0, 0.10],
	"11 - Default": [Color(0.09, 0.09, 0.095), 0.0, 0.75],
	"13 - Default": [Color(0.55, 0.57, 0.60), 0.6, 0.30],
	"Material #0": [Color(0.12, 0.12, 0.13), 0.0, 0.45],
	"10 - Default": [Color(0.86, 0.88, 0.90), 0.35, 0.16],
	"15 - Default": [Color(0.95, 0.52, 0.05), 0.0, 0.20],
	"20 - 3Default": [Color(0.025, 0.025, 0.027), 0.0, 0.85],
	"14 - 3Default": [Color(0.86, 0.87, 0.89), 0.2, 0.28],
	"24 - 3Default": [Color(0.07, 0.07, 0.075), 0.0, 0.60],
	"21 - Default": [Color(0.06, 0.06, 0.065), 0.0, 0.45],
}

static var _materials: Dictionary = {}
static var _paint_materials: Dictionary = {}
static var _livery_materials: Dictionary = {}
static var _livery_shader: Shader = null


## Applies the tuned materials to every MeshInstance3D below root.
## model_id is the FBX name ("132", "206h", "405slx", "L90", "saipa nasim",
## "zamyad"). body_color is the paint colour of the body.
static func apply_to(root: Node, model_id: String, body_color: Color = WHITE_PAINT) -> void:
	_hide_helper_nodes(root, model_id)
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := node as MeshInstance3D
		if mesh_instance.mesh == null:
			continue
		for surface in mesh_instance.mesh.get_surface_count():
			var source := mesh_instance.get_active_material(surface)
			if source == null:
				continue
			var key := String(source.resource_name)
			var material := _get_material(model_id, key, body_color)
			if material == null:
				continue
			mesh_instance.set_surface_override_material(surface, material)
			var standard := material as StandardMaterial3D
			if standard != null and standard.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
				mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Tuned material for one surface key of a model with the given paint colour.
## Returns null when the key is not a known material of that model.
static func material_for(model_id: String, key: String, body_color: Color = WHITE_PAINT) -> Material:
	return _get_material(model_id, key, body_color)


## Picks a realistic paint colour. lower weight values make white, silver,
## grey and black more common. rng must be a RandomNumberGenerator.
static func pick_paint(rng: RandomNumberGenerator) -> Color:
	var total := 0
	for w in PALETTE_WEIGHTS:
		total += int(w)
	var roll := rng.randi_range(0, total - 1)
	for i in PALETTE.size():
		roll -= int(PALETTE_WEIGHTS[i])
		if roll < 0:
			return PALETTE[i][0] as Color
	return PALETTE[0][0] as Color


## Name of a paint colour, used for checks and debugging.
static func paint_name(color: Color) -> String:
	for entry in PALETTE:
		if (entry[0] as Color).is_equal_approx(color):
			return (entry[0] as Color).to_html(false)
	return color.to_html(false)


static func _paint_params(color: Color) -> Array:
	for entry in PALETTE:
		if (entry[0] as Color).is_equal_approx(color):
			return [float(entry[1]), float(entry[2])]
	return [0.1, 0.24]


static func _hide_helper_nodes(root: Node, model_id: String) -> void:
	# The 405 SLX archive contains a large box mesh named "collider" that is a
	# collision helper, not part of the car. It hides the real car, so hide it.
	if model_id == "405slx":
		var helper := root.find_child("collider", true, false) as MeshInstance3D
		if helper != null:
			helper.visible = false


static func _get_material(model_id: String, key: String, body_color: Color) -> Material:
	if model_id == "dena":
		return _dena_material(key, body_color)
	# The police Samand has its own material set, whatever paint is asked for.
	if model_id == "police":
		return _police_material(key)
	model_id = String(MODEL_ALIAS.get(model_id, model_id))
	# Body paint of the new GLB models: paint_white, paint_white.001,
	# paint_white_mat4 ... (bumpers and mirrors included). Glass, lamps,
	# tyres, rims, plates, chrome and dashboards keep their own materials.
	if key.begins_with("paint_white"):
		return _paint(model_id, body_color, key)
	if BODY_KEYS.has(model_id) and key == String(BODY_KEYS[model_id]):
		return _paint(model_id, body_color)
	if key == "03 - Default" and model_id == "zamyad":
		return _livery_paint(body_color)
	var cache_key := model_id + "|" + key
	if _materials.has(cache_key):
		return _materials[cache_key] as Material
	var material := _build(model_id, key)
	if material != null:
		material.resource_name = key
	_materials[cache_key] = material
	return material


## Surfaces of the police Samand that need tuning. The tail lamps keep their
## own textured materials from the model (null).
static func _police_material(key: String) -> Material:
	var cache_key := "police|" + key
	if _materials.has(cache_key):
		return _materials[cache_key] as Material
	var material: StandardMaterial3D = null
	if key == "02 - Default":
		material = _base(Color.WHITE, 0.24)
		material.albedo_texture = TEX_POLICE_BODY
		material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		material.albedo_color = Color(0.90, 0.91, 0.92)
		material.metallic = 0.1
		material.clearcoat_enabled = true
		material.clearcoat = 1.0
		material.clearcoat_roughness = 0.04
	elif key == "04 - Default":
		material = _base(Color(0.9, 0.95, 1.0, 0.18), 0.05)
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	elif POLICE_SURFACES.has(key):
		var look: Array = POLICE_SURFACES[key]
		material = _base(look[0], float(look[2]))
		material.metallic = look[1]
	if material != null:
		material.resource_name = key
	_materials[cache_key] = material
	return material


static func _paint(model_id: String, color: Color, key := "") -> StandardMaterial3D:
	var cache_key := model_id + "|" + key + "|" + color.to_html(false)
	if _paint_materials.has(cache_key):
		return _paint_materials[cache_key] as StandardMaterial3D
	var params := _paint_params(color)
	var material := _base(color, float(params[1]))
	material.metallic = params[0]
	material.metallic_specular = 0.55
	material.clearcoat_enabled = true
	material.clearcoat = 1.0
	material.clearcoat_roughness = 0.04
	# Keep the original material name of this model, so a later call can find
	# the body surface again when the paint colour changes.
	material.resource_name = key if key != "" else String(BODY_KEYS.get(model_id, "body"))
	if model_id.begins_with("t_") or key.begins_with("paint_white"):
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_paint_materials[cache_key] = material
	return material


## The Dena is the player car model: its tuned materials come from
## CarMaterials and are cached here per paint colour.
static func _dena_material(key: String, body_color: Color) -> Material:
	var cache_key := "dena|" + key + "|" + body_color.to_html(false)
	if _materials.has(cache_key):
		return _materials[cache_key] as Material
	var material: Material = null
	if key == "Dena_CarPaint":
		material = CarMaterials._paint(body_color)
	else:
		material = CarMaterials._build(key, body_color)
	if material != null:
		material.resource_name = key
		_materials[cache_key] = material
	return material


static func _livery_paint(color: Color) -> ShaderMaterial:
	var cache_key := color.to_html(false)
	if _livery_materials.has(cache_key):
		return _livery_materials[cache_key] as ShaderMaterial
	if _livery_shader == null:
		_livery_shader = Shader.new()
		_livery_shader.code = LIVERY_SHADER_CODE
	var params := _paint_params(color)
	var material := ShaderMaterial.new()
	material.shader = _livery_shader
	material.set_shader_parameter("body_texture", TEX_ZAM_BODY)
	material.set_shader_parameter("normal_texture", TEX_ZAM_BODY_NRM)
	material.set_shader_parameter("paint_color", color)
	material.set_shader_parameter("paint_metallic", params[0])
	material.set_shader_parameter("paint_roughness", params[1])
	material.resource_name = "03 - Default"
	_livery_materials[cache_key] = material
	return material


static func _build(model_id: String, key: String) -> Material:
	match model_id:
		"132":
			return _build_132(key)
		"206h":
			return _build_206(key)
		"405slx":
			return _build_405(key)
		"L90":
			return _build_l90(key)
		"saipa nasim":
			return _build_nasim(key)
		"zamyad":
			return _build_zamyad(key)
	return null


static func _build_132(key: String) -> Material:
	match key:
		"atlas132":
			return _lit_texture(TEX_132_ATLAS, 0.15, 0.3)
		"wheel":
			return _tyre(TEX_132_WHEEL)
		"plastic":
			return _plastic(0.045)
		"steel":
			return _metal(Color(0.86, 0.88, 0.9), 0.18)
		"logo":
			return _cutout(TEX_132_LOGO, 0.55, 0.22)
		"license":
			return _plate(TEX_132_PLATE)
		"glass":
			return _glass_dark()
		"black":
			return _matte(Color(0.04, 0.04, 0.045), 0.6)
	return null


static func _build_206(key: String) -> Material:
	match key:
		"backlight":
			return _lit_texture(TEX_206_BACK, 0.1, 0.24)
		"tire_2":
			return _alloy()
		"tire_1":
			return _tyre(TEX_206_WHEEL)
		"21- Default":
			return _lit_texture(TEX_206_FRONT, 0.1, 0.24)
		"07 - Default":
			return _plastic(0.05)
		"20 - Default":
			return _plate(TEX_206_PLATE)
		"lamp_glass":
			return _clear_glass(Color(0.86, 0.92, 1.0), 0.22)
		"logo":
			return _cutout(TEX_206_LOGO, 0.5, 0.24)
		"08 - Default":
			return _glass_dark()
		"kaf":
			return _matte(Color(0.035, 0.035, 0.04), 0.75)
		"steel":
			return _metal(Color(0.86, 0.88, 0.9), 0.2)
	return null


static func _build_405(key: String) -> Material:
	match key:
		"21 - Default":
			return _tyre(TEX_405_TIRE)
		"steel":
			return _metal(Color(0.8, 0.81, 0.84), 0.28)
		"logo":
			return _lit_texture(TEX_405_LOGO, 0.6, 0.22)
		"plastic":
			return _plastic(0.045)
		"glass":
			return _glass_dark()
		"frontLights":
			return _lit_texture(TEX_405_FRONT, 0.1, 0.24)
		"extra":
			return _cutout(TEX_405_BADGE, 0.6, 0.22)
		"22 - Default":
			return _plate(TEX_405_PLATE)
		"405black":
			return _matte(Color(0.02, 0.02, 0.02), 0.6)
		"backLights":
			return _lit_texture(TEX_405_BACK, 0.1, 0.24)
		"Material #37":
			return _matte(Color(0.2, 0.2, 0.2), 0.9)
	return null


static func _build_l90(key: String) -> Material:
	match key:
		"lamps":
			return _cutout(TEX_L90_ATLAS, 0.2, 0.25)
		"glass":
			return _glass_dark()
		"plastic":
			return _plastic(0.075)
		"kaf":
			return _matte(Color(0.035, 0.035, 0.04), 0.75)
		"steel":
			return _alloy()
		"13 - Default":
			return _alloy()
		"tire2":
			return _tyre(TEX_L90_TIRE)
		"tire1":
			return _tyre(TEX_L90_WHEEL)
	return null


static func _build_nasim(key: String) -> Material:
	match key:
		"15 - Default":
			return _tyre(TEX_NASIM_WHEEL)
		"19 - Default":
			return _lit_texture(TEX_NASIM_RIM, 0.5, 0.3)
		"14 - Default":
			return _metal(Color(0.86, 0.88, 0.9), 0.22)
		"02 - Default":
			return _lit_texture(TEX_NASIM_BACK, 0.1, 0.24)
		"01 - Default":
			return _plastic(0.05)
		"13 - Default":
			return _plate(TEX_NASIM_PLATE)
		"03 - Default":
			return _glass_dark()
		"08 - Default":
			return _lit_texture(TEX_NASIM_FRONT, 0.1, 0.24)
		"09 - Default":
			return _matte(Color(0.035, 0.035, 0.04), 0.65)
	return null


static func _build_zamyad(key: String) -> Material:
	match key:
		"15 - Default":
			return _tyre(TEX_ZAM_WHEEL)
		"02 - Default":
			return _glass_dark()
		"19 - Default":
			return _matte(Color(0.045, 0.045, 0.05), 0.68)
		"01 - Default":
			return _plastic(0.09)
		"steel":
			return _metal(Color(0.62, 0.64, 0.67), 0.28)
		"07 - Default":
			return _lit_texture(TEX_ZAM_LAMPS, 0.1, 0.28)
		"14 - Default":
			return _lit_texture(TEX_ZAM_LIGHTS, 0.15, 0.3)
		"Material #31":
			return _metal(Color(0.8, 0.82, 0.85), 0.22)
	return null


static func _base(color: Color, roughness: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return material


static func _textured(texture: Texture2D, tint: Color, metallic: float, roughness: float) -> StandardMaterial3D:
	var material := _base(tint, roughness)
	material.albedo_texture = texture
	material.metallic = metallic
	return material


static func _lit_texture(texture: Texture2D, metallic: float, roughness: float) -> StandardMaterial3D:
	return _textured(texture, Color(1, 1, 1), metallic, roughness)


static func _cutout(texture: Texture2D, metallic: float, roughness: float) -> StandardMaterial3D:
	var material := _textured(texture, Color(1, 1, 1), metallic, roughness)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	material.alpha_scissor_threshold = 0.4
	return material


static func _tyre(texture: Texture2D) -> StandardMaterial3D:
	return _textured(texture, Color(0.86, 0.86, 0.86), 0.0, 0.85)


static func _plate(texture: Texture2D) -> StandardMaterial3D:
	return _textured(texture, Color(1, 1, 1), 0.1, 0.42)


static func _metal(color: Color, roughness: float) -> StandardMaterial3D:
	var material := _base(color, roughness)
	material.metallic = 1.0
	return material


static func _alloy() -> StandardMaterial3D:
	var material := _base(Color(0.78, 0.79, 0.82), 0.26)
	material.metallic = 0.9
	return material


static func _plastic(darkness: float) -> StandardMaterial3D:
	return _matte(Color(darkness, darkness, darkness * 1.08), 0.65)


static func _matte(color: Color, roughness: float) -> StandardMaterial3D:
	return _base(color, roughness)


static func _glass_dark() -> StandardMaterial3D:
	# The traffic models have no interior, so their glass is an opaque glossy
	# dark tint instead of transparent glass (which would look empty).
	var material := _base(Color(0.035, 0.045, 0.055), 0.06)
	material.metallic = 0.4
	material.metallic_specular = 0.8
	return material


static func _clear_glass(tint: Color, opacity: float) -> StandardMaterial3D:
	var material := _base(Color(tint.r, tint.g, tint.b, opacity), 0.03)
	material.metallic = 0.2
	material.metallic_specular = 0.85
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material

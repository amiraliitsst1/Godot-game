class_name CarMaterials
extends RefCounted
## Sets up the look of the Dena Plus model.
## The FBX import gives every material plain white, fully rough paint and no
## glass, so the car looks white and flat. This class keeps the original
## textures of the model and replaces each surface material with a tuned one.
## The tuned materials are also saved in res://scenes/dena_model.tscn, so the
## car looks right in the Godot editor too, not only when the game runs.

const TEX_LIGHTS_ATLAS: Texture2D = preload("res://assets/models/car/dena-shop.fbm/Dena.jpg")
const TEX_GRILL: Texture2D = preload("res://assets/models/car/dena-shop.fbm/Dena_Grills.png")
const TEX_GRILL_NORMAL: Texture2D = preload("res://assets/models/car/dena-shop.fbm/Dena_Grills_Normal.png")
const TEX_TYRE: Texture2D = preload("res://assets/models/car/dena-shop.fbm/Pars_Tire.jpg")

## Glossy white paint of a White IKCO Dena Plus.
const WHITE_PAINT := Color(0.9, 0.91, 0.93)


## Applies tuned materials to every MeshInstance3D below root.
## body_color is the paint colour of the body and the mirror caps.
static func apply_to(root: Node, body_color: Color) -> void:
	var cache := {}
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := node as MeshInstance3D
		if mesh_instance.mesh == null:
			continue
		for surface in mesh_instance.mesh.get_surface_count():
			var source := mesh_instance.get_active_material(surface)
			if source == null:
				continue
			var key := String(source.resource_name)
			if not cache.has(key):
				var made := _build(key, body_color)
				if made != null:
					made.resource_name = key
				cache[key] = made
			var material: StandardMaterial3D = cache[key]
			if material != null:
				mesh_instance.set_surface_override_material(surface, material)
				if material.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
					# Glass and the alpha grill mesh must not cast solid shadows.
					mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Returns the material for one FBX material name, or null to keep the
## imported material as it is.
static func _build(key: String, body_color: Color) -> StandardMaterial3D:
	match key:
		"Dena_CarPaint":
			return _paint(body_color)
		"Dena_Window":
			return _tinted_glass(Color(0.05, 0.07, 0.09), 0.72)
		"Dena_Front_Light_Glass":
			return _clear_glass(Color(0.86, 0.92, 1.0), 0.2)
		"Dena_Back_Light_Glass":
			return _clear_glass(Color(0.95, 0.22, 0.16), 0.28)
		"Dena_Ayne":
			return _metal(Color(0.85, 0.87, 0.9), 0.06)
		"Dena_Navar":
			return _metal(Color(0.86, 0.88, 0.9), 0.12)
		"Dena_Logo":
			return _metal(Color(0.85, 0.87, 0.9), 0.2)
		"14___3Default":
			return _alloy_rim()
		"Dena_Plastic":
			return _matte(Color(0.035, 0.035, 0.04), 0.65)
		"interior":
			return _matte(Color(0.11, 0.11, 0.12), 0.9)
		"11 - Default":
			return _matte(Color(0.17, 0.17, 0.18), 0.9)
		"Dena_Back_Light_White":
			var lens := _matte(Color(0.9, 0.9, 0.88), 0.15)
			lens.emission_enabled = true
			lens.emission = Color(1.0, 0.96, 0.88)
			lens.emission_energy_multiplier = 0.08
			return lens
		"Dena_Back_Light_Red":
			var tail := _matte(Color(0.5, 0.035, 0.03), 0.18)
			tail.emission_enabled = true
			tail.emission = Color(0.7, 0.05, 0.03)
			tail.emission_energy_multiplier = 0.25
			return tail
		"Dena_Details":
			return _textured(TEX_LIGHTS_ATLAS, Color(1, 1, 1), 0.25, 0.25)
		"Dena_Tyre":
			return _textured(TEX_TYRE, Color(1, 1, 1), 0.0, 0.82)
		"Dena_Grils":
			var grill := _textured(TEX_GRILL, Color(0.55, 0.56, 0.58), 0.5, 0.3)
			grill.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			grill.alpha_scissor_threshold = 0.5
			grill.normal_enabled = true
			grill.normal_texture = TEX_GRILL_NORMAL
			return grill
	return null


static func _base(color: Color, roughness: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return material


static func _paint(color: Color) -> StandardMaterial3D:
	# Glossy car paint: a soft base coat under a smooth clear coat that
	# reflects the sky. No metallic value, so white stays clean and bright.
	var material := _base(color, 0.24)
	material.metallic = 0.0
	material.metallic_specular = 0.55
	material.clearcoat_enabled = true
	material.clearcoat = 1.0
	material.clearcoat_roughness = 0.04
	return material


static func _metal(color: Color, roughness: float) -> StandardMaterial3D:
	var material := _base(color, roughness)
	material.metallic = 1.0
	return material


static func _alloy_rim() -> StandardMaterial3D:
	var material := _base(Color(0.78, 0.79, 0.82), 0.26)
	material.metallic = 0.9
	return material


static func _matte(color: Color, roughness: float) -> StandardMaterial3D:
	return _base(color, roughness)


static func _textured(texture: Texture2D, tint: Color, metallic: float, roughness: float) -> StandardMaterial3D:
	var material := _base(tint, roughness)
	material.albedo_texture = texture
	material.metallic = metallic
	return material


static func _tinted_glass(tint: Color, opacity: float) -> StandardMaterial3D:
	var material := _clear_glass(tint, opacity)
	material.metallic = 0.3
	material.roughness = 0.04
	return material


static func _clear_glass(tint: Color, opacity: float) -> StandardMaterial3D:
	var material := _base(Color(tint.r, tint.g, tint.b, opacity), 0.03)
	material.metallic = 0.15
	material.metallic_specular = 0.85
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material

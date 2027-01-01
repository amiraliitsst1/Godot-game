class_name TrafficModelCache
extends RefCounted
## Builds (once per model) the merged mesh of a traffic car: one surface per
## material group, so a whole car needs one MeshInstance3D per group instead of
## the 13-29 separate mesh nodes of the imported FBX. Every car of the same
## model shares the merged mesh; only the paint material differs per car.
## The police car is the Samand with the police kit of PoliceCarKit.

const EmbeddedAssets = preload("res://scripts/car/embedded_assets.gd")

## Only the dormant police model still comes from an old file; every spawned
## traffic car is one of the 22 new FBX models (paths of the garage catalog,
## loaded lazily so unused models cost nothing).
const MODEL_SCENES := {
	"police": preload("res://assets/models/traffic/samand.glb"),
}

const GLB23_PATHS := {
	"paykan": "res://assets/models/cars23/ikco-paykan-1600i.fbx",
	"kia-pride": "res://assets/models/cars23/kia-pride.fbx",
	"pride-saba": "res://assets/models/cars23/saipa-pride-saba.fbx",
	"pride132-new": "res://assets/models/cars23/saipa-pride-132.fbx",
	"pride111": "res://assets/models/cars23/saipa-pride-111.fbx",
	"pride151": "res://assets/models/cars23/saipa-pride-151.fbx",
	"tiba": "res://assets/models/cars23/saipa-tiba.fbx",
	"arisun": "res://assets/models/cars23/ikco-arisun.fbx",
	"quik-r": "res://assets/models/cars23/saipa-quik-r.fbx",
	"runna": "res://assets/models/cars23/ikco-runna.fbx",
	"samand-lx": "res://assets/models/cars23/ikco-samand-lx.fbx",
	"405glx": "res://assets/models/cars23/peugeot-405-glx.fbx",
	"405slx-new": "res://assets/models/cars23/peugeot-405-slx.fbx",
	"tondar90": "res://assets/models/cars23/saipa-tiba-2.fbx",
	"206xs": "res://assets/models/cars23/peugeot-206-xs.fbx",
	"pars-tu5": "res://assets/models/cars23/ikco-peugeot-pars-tu5.fbx",
	"xantia": "res://assets/models/cars23/citroen-xantia.fbx",
	"207": "res://assets/models/cars23/peugeot-207.fbx",
	"shahin": "res://assets/models/cars23/saipa-shahin.fbx",
	"tara": "res://assets/models/cars23/ikco-tara.fbx",
	"dena-plus-new": "res://assets/models/cars23/ikco-dena-plus.fbx",
	"tiggo8": "res://assets/models/cars23/chery-tiggo-8-pro.fbx",
}

## Angles for the automatic mesh LODs (same as the engine mesh importer).
## The full detail mesh is always kept and used up close; only distant cars
## switch to a lighter level.
const LOD_MERGE_ANGLE := 60.0
const LOD_SPLIT_ANGLE := 25.0

static var _cache: Dictionary = {}


static func get_cache(model_id: String) -> Dictionary:
	if _cache.has(model_id):
		return _cache[model_id] as Dictionary
	var instance := _source(model_id)
	var entries: Array = []
	_collect_surfaces(instance, Transform3D.IDENTITY, entries)

	var opaque_buckets := {}
	var opaque_materials := {}
	var clear_buckets := {}
	var clear_materials := {}
	for entry in entries:
		var key: String = entry[0]
		var material: Material = entry[1]
		var standard := material as StandardMaterial3D
		var is_clear := standard != null and standard.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED
		var buckets := clear_buckets if is_clear else opaque_buckets
		var materials := clear_materials if is_clear else opaque_materials
		if not buckets.has(key):
			buckets[key] = []
			materials[key] = material
		(buckets[key] as Array).append([entry[2], entry[3], entry[4]])

	var result := {}
	var opaque := _merge_buckets(opaque_buckets, opaque_materials)
	result["opaque_mesh"] = opaque[0]
	result["opaque_keys"] = opaque[1]
	var clear_part := _merge_buckets(clear_buckets, clear_materials)
	result["clear_mesh"] = clear_part[0]
	result["clear_keys"] = clear_part[1]
	if GLB23_PATHS.has(model_id):
		result["lamps"] = _lamps(instance, model_id)
	instance.free()
	_cache[model_id] = result
	return result


## Function name -> [mesh, material], from the model's own lamp geometry.
static func _lamps(instance: Node3D, model_id: String) -> Dictionary:
	var data := CarLights.lamp_data(instance, model_id)
	var result := {}
	for key in ["head", "tail", "ind_left", "ind_right"]:
		var mesh: ArrayMesh = data["meshes"].get(key)
		if mesh != null:
			result[key] = [mesh, CarLights.glow_material(key, data["positions"])]
	if result.has("tail"):
		result["brake"] = [result["tail"][0], CarLights.glow_material("brake", data["positions"])]
	return result


## An instance of the source model with the tuned materials applied.
static func _source(model_id: String) -> Node3D:
	var instance: Node3D
	if GLB23_PATHS.has(model_id):
		# Lazy load so the extra models cost nothing until first used.
		instance = EmbeddedAssets.load_model(String(GLB23_PATHS[model_id]))
		CarCatalog.add_real_tyres(instance, model_id)
	else:
		instance = (MODEL_SCENES[model_id] as PackedScene).instantiate() as Node3D
	TrafficMaterials.apply_to(instance, model_id, TrafficMaterials.WHITE_PAINT)
	return instance


static func _collect_surfaces(node: Node, xform: Transform3D, out: Array) -> void:
	var next := xform
	if node is Node3D:
		next = xform * (node as Node3D).transform
	if node is MeshInstance3D:
		var mesh_instance := node as MeshInstance3D
		if mesh_instance.visible and mesh_instance.mesh != null:
			var mesh := mesh_instance.mesh
			for surface in mesh.get_surface_count():
				var material := mesh_instance.get_active_material(surface)
				if material == null:
					continue
				out.append([String(material.resource_name), material, mesh, surface, next])
	for child in node.get_children():
		_collect_surfaces(child, next, out)


## Merges the surfaces of each material into one surface and adds automatic
## LODs to the merged mesh.
## Returns [mesh_or_null, PackedStringArray of surface material keys].
static func _merge_buckets(buckets: Dictionary, materials: Dictionary) -> Array:
	var keys := PackedStringArray()
	var importer := ImporterMesh.new()
	for key in buckets:
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		for item in buckets[key]:
			tool.append_from(item[0] as Mesh, int(item[1]), item[2] as Transform3D)
		tool.index()
		var flat := tool.commit()
		if flat == null or flat.get_surface_count() == 0:
			continue
		# The arrays are copied as they are, so every triangle and every
		# vertex of the original model stays in the merged mesh.
		importer.add_surface(Mesh.PRIMITIVE_TRIANGLES,
				flat.surface_get_arrays(0), [], {}, materials[key] as Material,
				String(key), flat.surface_get_format(0))
		keys.append(String(key))
	if keys.is_empty():
		return [null, keys]
	importer.generate_lods(LOD_MERGE_ANGLE, LOD_SPLIT_ANGLE, [])
	return [importer.get_mesh(), keys]

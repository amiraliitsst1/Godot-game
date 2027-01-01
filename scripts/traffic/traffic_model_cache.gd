class_name TrafficModelCache
extends RefCounted
## Builds (once per model) the merged mesh of a traffic car: one surface per
## material group, so a whole car needs one MeshInstance3D per group instead of
## the 13-29 separate mesh nodes of the imported GLB. Every car of the same
## model shares the merged mesh; only the paint material differs per car.
## The police car is the Samand with the police kit of PoliceCarKit.

const EmbeddedAssets = preload("res://scripts/car/embedded_assets.gd")

## Only the dormant police model still comes from an old file; every spawned
## traffic car is one of the 22 new GLB models (paths of the garage catalog,
## loaded lazily so unused models cost nothing).
const MODEL_SCENES := {
	"police": preload("res://assets/models/traffic/samand.glb"),
}

const GLB23_PATHS := {
	"paykan": "res://assets/models/cars23/ikco-paykan-1600i.glb",
	"kia-pride": "res://assets/models/cars23/kia-pride.glb",
	"pride-saba": "res://assets/models/cars23/saipa-pride-saba.glb",
	"pride132-new": "res://assets/models/cars23/saipa-pride-132.glb",
	"pride111": "res://assets/models/cars23/saipa-pride-111.glb",
	"pride151": "res://assets/models/cars23/saipa-pride-151.glb",
	"tiba": "res://assets/models/cars23/saipa-tiba.glb",
	"arisun": "res://assets/models/cars23/ikco-arisun.glb",
	"quik-r": "res://assets/models/cars23/saipa-quik-r.glb",
	"runna": "res://assets/models/cars23/ikco-runna.glb",
	"samand-lx": "res://assets/models/cars23/ikco-samand-lx.glb",
	"405glx": "res://assets/models/cars23/peugeot-405-glx.glb",
	"405slx-new": "res://assets/models/cars23/peugeot-405-slx.glb",
	"tondar90": "res://assets/models/cars23/saipa-tiba-2.glb",
	"206xs": "res://assets/models/cars23/peugeot-206.glb",
	"pars-tu5": "res://assets/models/cars23/ikco-peugeot-pars-tu5.glb",
	"xantia": "res://assets/models/cars23/citroen-xantia.glb",
	"207": "res://assets/models/cars23/peugeot-207.glb",
	"shahin": "res://assets/models/cars23/saipa-shahin.glb",
	"tara": "res://assets/models/cars23/ikco-tara.glb",
	"dena-plus-new": "res://assets/models/cars23/ikco-dena-plus.glb",
	"tiggo8": "res://assets/models/cars23/chery-tiggo-8-pro.glb",
}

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
	instance.free()
	_cache[model_id] = result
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


## Merges the surfaces of each material into one ArrayMesh surface.
## Returns [mesh_or_null, PackedStringArray of surface material keys].
static func _merge_buckets(buckets: Dictionary, materials: Dictionary) -> Array:
	var keys := PackedStringArray()
	var merged: ArrayMesh = null
	for key in buckets:
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		for item in buckets[key]:
			tool.append_from(item[0] as Mesh, int(item[1]), item[2] as Transform3D)
		if merged == null:
			merged = ArrayMesh.new()
		merged = tool.commit(merged)
		var surface_index := merged.get_surface_count() - 1
		merged.surface_set_material(surface_index, materials[key] as Material)
		keys.append(String(key))
	return [merged, keys]

class_name TrafficModelCache
extends RefCounted
## Builds (once per model) the merged mesh of a traffic car: one surface per
## material group, so a whole car needs one MeshInstance3D per group instead of
## the 13-29 separate mesh nodes of the imported FBX. Every car of the same
## model shares the merged mesh; only the paint material differs per car.
## The police car is the Samand with the police kit of PoliceCarKit.

const EmbeddedAssets = preload("res://scripts/car/embedded_assets.gd")

const MODEL_SCENES := {
	"132": preload("res://assets/models/traffic/132.FBX"),
	"206h": preload("res://assets/models/traffic/206h.FBX"),
	"405slx": preload("res://assets/models/traffic/405slx.FBX"),
	"L90": preload("res://assets/models/traffic/L90.FBX"),
	"saipa nasim": preload("res://assets/models/traffic/saipa nasim.FBX"),
	"zamyad": preload("res://assets/models/traffic/zamyad.FBX"),
	"police": preload("res://assets/models/traffic/samand.glb"),
	# The blue Nissan is the same textured pickup in its classic blue.
	"nissan": preload("res://assets/models/traffic/zamyad.FBX"),
	"dena": preload("res://assets/models/car/dena-shop.FBX"),
}

const GLB23_PATHS := {
	"t_samand": "res://assets/models/cars23/ikco-samand-lx.glb",
	"t_tara": "res://assets/models/cars23/ikco-tara.glb",
	"t_shahin": "res://assets/models/cars23/saipa-shahin.glb",
	"t_quik": "res://assets/models/cars23/saipa-quik-r.glb",
	"t_tiba": "res://assets/models/cars23/saipa-tiba.glb",
	"t_saba": "res://assets/models/cars23/saipa-pride-saba.glb",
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
	else:
		instance = (MODEL_SCENES[model_id] as PackedScene).instantiate() as Node3D
	if GLB23_PATHS.has(model_id):
		TrafficMaterials.apply_to(instance, model_id, TrafficMaterials.WHITE_PAINT)
	elif model_id == "dena":
		# The Dena is the player car model; its own material set is reused.
		var helper := instance.find_child("collider", true, false)
		if helper != null:
			helper.get_parent().remove_child(helper)
			helper.free()
		CarMaterials.apply_to(instance, CarMaterials.WHITE_PAINT)
	else:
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

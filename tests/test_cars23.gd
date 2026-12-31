extends Node
## Loads every garage car, builds its model, checks wheels/meshes/materials.
func _ready() -> void:
	var failures := 0
	var space := Node3D.new()
	add_child(space)
	for car in CarCatalog.CARS:
		var id := String(car["id"])
		var model := CarCatalog.build_model(id)
		if model == null:
			print("FAIL ", id, " build_model null"); failures += 1; continue
		space.add_child(model)
		var meshes := model.find_children("*", "MeshInstance3D", true, false)
		var tris := 0
		var surfaces := 0
		var aabb := AABB()
		var first := true
		for n in meshes:
			var mi := n as MeshInstance3D
			if mi.mesh == null: continue
			for s in mi.mesh.get_surface_count():
				surfaces += 1
				var arrays := mi.mesh.surface_get_arrays(s)
				var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
				var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
				tris += (idx.size() if idx.size() > 0 else verts.size()) / 3
				if mi.get_active_material(s) == null:
					print("FAIL ", id, " surface without material ", mi.name); failures += 1
			var box: AABB = mi.global_transform * mi.mesh.get_aabb()
			aabb = box if first else aabb.merge(box)
			first = false
		var wheels: Array = []
		if id != CarCatalog.DEFAULT_ID:
			wheels = CarCatalog.make_wheels(model, space)
			if wheels.size() < 4:
				print("FAIL ", id, " wheels=", wheels.size()); failures += 1
		var half := CarCatalog.half_size(id)
		print("CAR ", id, " meshes=", meshes.size(), " surfaces=", surfaces, " tris=", tris,
			" aabb_size=", aabb.size.snapped(Vector3.ONE * 0.01), " aabb_min_y=", snappedf(aabb.position.y, 0.01),
			" half=", half, " wheels=", wheels.size())
		if tris == 0 or aabb.size.y < 1.0 or aabb.size.z < 3.0:
			print("FAIL ", id, " bad geometry"); failures += 1
		space.remove_child(model)
		model.queue_free()
	print("TOTAL_CARS=", CarCatalog.CARS.size(), " FAILURES=", failures)
	get_tree().quit(1 if failures > 0 else 0)

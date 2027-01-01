extends Node
## Loads every garage car, builds its model, checks wheels/meshes/materials.
## The garage holds exactly the 22 new GLB cars, cheapest first; the seven
## archived old cars are not in the catalog and traffic uses new models only.
## Run: godot --headless --path . tests/test_cars23.tscn
func _ready() -> void:
	var failures := 0
	if CarCatalog.CARS.size() != 22:
		print("FAIL catalog size=", CarCatalog.CARS.size(), " expected 22"); failures += 1
	var previous_price := 0
	for car in CarCatalog.CARS:
		var id := String(car["id"])
		if CarCatalog.ARCHIVED_IDS.has(id) or not String(car["path"]).contains("cars23"):
			print("FAIL archived or non-GLB car in catalog ", id); failures += 1
		var price := int(car["price_toman"])
		if price <= previous_price:
			print("FAIL garage not sorted by price at ", id); failures += 1
		previous_price = price
		if int(car["hp"]) <= 0 or int(car["top_kmh"]) <= 0 \
				or float(car["zero100"]) <= 0.0 or int(car["engine_cc"]) <= 0:
			print("FAIL missing real specs ", id); failures += 1
	for model_id in TrafficCar.MODEL_IDS:
		if not CarCatalog.has_car(model_id):
			print("FAIL traffic model is not a new car ", model_id); failures += 1
	if not CarCatalog.has_car(TrafficCar.AGGRESSIVE_MODEL):
		print("FAIL aggressive traffic model is not a new car"); failures += 1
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
		var wheels := CarCatalog.make_wheels(model, space)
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

extends Node
## Garage order, archived-save migration, per-car paint persistence and
## body-only painting of all 22 new cars, plus the colour panel wiring.
## Restores every saved value it touches.
## Run: godot --headless --path . tests/test_garage_paint.tscn

var _failures := 0


func _check(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	if not ok:
		_failures += 1


func _ready() -> void:
	_test_garage_order()
	_test_archived_save()
	_test_paint_persistence()
	_test_body_only_paint()
	_test_traffic_paint()
	await _test_color_panel()
	await _test_garage_specs()
	print("GARAGE PAINT TEST DONE failures=", _failures)
	get_tree().quit(1 if _failures > 0 else 0)


func _test_garage_order() -> void:
	_check(CarCatalog.CARS.size() == 22, "garage has exactly 22 cars")
	var sorted := true
	var previous := 0
	for car in CarCatalog.CARS:
		sorted = sorted and int(car["price_toman"]) > previous
		previous = int(car["price_toman"])
	_check(sorted, "garage sorted by market price, cheapest first")
	_check(String(CarCatalog.CARS[0]["id"]) == "paykan"
			and String(CarCatalog.CARS[21]["id"]) == "tiggo8",
			"cheapest is Paykan, most expensive is Tiggo 8 Pro")
	var archived_gone := true
	for old_id in CarCatalog.ARCHIVED_IDS:
		archived_gone = archived_gone and not CarCatalog.has_car(old_id)
	_check(archived_gone, "seven archived cars are not selectable")
	var traffic_new := true
	for model_id in TrafficCar.MODEL_IDS:
		traffic_new = traffic_new and CarCatalog.has_car(model_id)
	_check(traffic_new, "traffic uses only the new models")


func _test_archived_save() -> void:
	var original := String(Economy.get_value("garage", "car", ""))
	for old_id in CarCatalog.ARCHIVED_IDS:
		Economy.set_value("garage", "car", old_id)
		_check(CarCatalog.selected_id() == String(CarCatalog.ARCHIVED_IDS[old_id]),
				"archived save %s starts with %s" % [old_id, CarCatalog.selected_id()])
	Economy.set_value("garage", "car", "no-such-car")
	_check(CarCatalog.has_car(CarCatalog.selected_id()),
			"unknown saved car falls back to a new car")
	if original != "":
		Economy.set_value("garage", "car", original)
	else:
		Economy.stage("garage", "car", null)
		Economy.save()


func _test_paint_persistence() -> void:
	var a := "shahin"
	var b := "paykan"
	var saved_a := [CarCatalog.paint_color(a), CarCatalog.paint_finish(a)]
	var saved_b := [CarCatalog.paint_color(b), CarCatalog.paint_finish(b)]
	var key_before := CarCatalog.setup_key(a)
	CarCatalog.set_paint(a, Color(0.1, 0.2, 0.9), 1)
	CarCatalog.set_paint(b, Color(0.9, 0.1, 0.1), 2)
	_check(CarCatalog.paint_color(a).is_equal_approx(Color(0.1, 0.2, 0.9))
			and CarCatalog.paint_finish(a) == 1, "paint colour+finish saved per car (a)")
	_check(CarCatalog.paint_color(b).is_equal_approx(Color(0.9, 0.1, 0.1))
			and CarCatalog.paint_finish(b) == 2, "paint colour+finish saved per car (b)")
	_check(CarCatalog.setup_key(a) != key_before, "setup_key changes with paint")
	CarCatalog.reset_paint(a)
	_check(CarCatalog.paint_color(a).is_equal_approx(CarCatalog.ORIGINAL_PAINT)
			and CarCatalog.paint_finish(a) == 0, "reset returns to original white glossy")
	CarCatalog.set_paint(a, saved_a[0], saved_a[1])
	CarCatalog.set_paint(b, saved_b[0], saved_b[1])
	_check(CarCatalog.paint_color(a).is_equal_approx(saved_a[0])
			and CarCatalog.paint_color(b).is_equal_approx(saved_b[0]),
			"original paints restored")


## Painting every car red/metallic must change every body-paint surface
## (paint_white, paint_white.001, paint_white_mat4 ... bumpers included)
## and no other surface: glass, lamps, tyres, rims, plates, chrome and
## dashboard keep their material, colour and texture.
func _test_body_only_paint() -> void:
	var red := Color(0.85, 0.05, 0.05)
	for car in CarCatalog.CARS:
		var id := String(car["id"])
		var model := CarCatalog.build_model(id)
		if model == null:
			_check(false, "build for paint test: " + id)
			continue
		var before := {}
		var paint_surfaces := 0
		for node in model.find_children("*", "MeshInstance3D", true, false):
			var mi := node as MeshInstance3D
			if mi.mesh == null:
				continue
			for surface in mi.mesh.get_surface_count():
				var material := mi.get_active_material(surface) as StandardMaterial3D
				if material == null:
					continue
				var key := "%s/%d" % [model.get_path_to(mi), surface]
				before[key] = [String(material.resource_name),
						material.albedo_color, material.albedo_texture,
						material.metallic, material.roughness]
				if CarCatalog.is_body_paint(String(material.resource_name)):
					paint_surfaces += 1
		CarCatalog.paint(model, id, red, 1)
		var body_ok := paint_surfaces > 0
		var others_ok := true
		for node in model.find_children("*", "MeshInstance3D", true, false):
			var mi := node as MeshInstance3D
			if mi.mesh == null:
				continue
			for surface in mi.mesh.get_surface_count():
				var material := mi.get_active_material(surface) as StandardMaterial3D
				if material == null:
					continue
				var key := "%s/%d" % [model.get_path_to(mi), surface]
				var old: Array = before[key]
				if CarCatalog.is_body_paint(String(old[0])):
					body_ok = body_ok and material.albedo_color.is_equal_approx(
							Color(red.r, red.g, red.b, material.albedo_color.a)) \
							and is_equal_approx(material.metallic, 0.65) \
							and material.albedo_texture == old[2]
				else:
					others_ok = others_ok and String(material.resource_name) == String(old[0]) \
							and material.albedo_color.is_equal_approx(old[1]) \
							and material.albedo_texture == old[2] \
							and is_equal_approx(material.metallic, float(old[3])) \
							and is_equal_approx(material.roughness, float(old[4]))
		_check(body_ok and others_ok,
				"paint only on body (%d surfaces): %s" % [paint_surfaces, id])
		model.free()


## Traffic merged meshes key surfaces by material name, so the paint
## variants (bumpers/mirrors) must resolve to paint there too.
func _test_traffic_paint() -> void:
	var red := Color(0.85, 0.05, 0.05)
	for key in ["paint_white", "paint_white.001", "paint_white.002", "paint_white_mat4"]:
		var material := TrafficMaterials.material_for("quik-r", key, red) as StandardMaterial3D
		_check(material != null and material.albedo_color.is_equal_approx(red),
				"traffic body paint variant: " + key)
	_check(TrafficMaterials.material_for("quik-r", "glass", red) == null,
			"traffic glass is not painted")


func _test_color_panel() -> void:
	var id := "tara"
	var saved := [CarCatalog.paint_color(id), CarCatalog.paint_finish(id)]
	var model := CarCatalog.build_model(id)
	add_child(model)
	var panel := CustomizePanel.new()
	add_child(panel)
	await get_tree().process_frame
	panel.open(id, model)
	panel._show_tab("color")
	await get_tree().process_frame
	var swatches := 0
	for i in CarCatalog.PAINT_COLORS.size():
		if panel.find_child("PaintColorButton%d" % i, true, false) != null:
			swatches += 1
	_check(swatches == CarCatalog.PAINT_COLORS.size() and swatches >= 24,
			"colour panel has %d ready colours" % swatches)
	var sliders_ok := true
	for channel in 3:
		sliders_ok = sliders_ok and panel.find_child(
				"PaintRgbSlider%d" % channel, true, false) != null
	_check(sliders_ok, "colour panel has RGB sliders")
	var finishes_ok := true
	for i in 3:
		finishes_ok = finishes_ok and panel.find_child(
				"PaintFinishButton%d" % i, true, false) != null
	_check(finishes_ok, "colour panel has glossy/metallic/matte finishes")
	# Pick a ready colour + metallic: preview only, not saved yet.
	(panel.find_child("PaintColorButton4", true, false) as Button).pressed.emit()
	await get_tree().process_frame
	(panel.find_child("PaintFinishButton1", true, false) as Button).pressed.emit()
	await get_tree().process_frame
	_check(CarCatalog.paint_color(id).is_equal_approx(saved[0]),
			"preview does not save before confirm")
	# Cancel reverts the preview.
	(panel.find_child("PaintCancelButton", true, false) as Button).pressed.emit()
	await get_tree().process_frame
	_check(panel._paint_preview.is_equal_approx(saved[0])
			and panel._paint_preview_finish == int(saved[1]),
			"cancel reverts preview to saved paint")
	# Custom RGB + confirm saves.
	var slider := panel.find_child("PaintRgbSlider0", true, false) as HSlider
	slider.value = 200.0
	await get_tree().process_frame
	(panel.find_child("PaintConfirmButton", true, false) as Button).pressed.emit()
	await get_tree().process_frame
	_check(is_equal_approx(CarCatalog.paint_color(id).r, 200.0 / 255.0),
			"custom RGB colour saved on confirm")
	# Original white button.
	(panel.find_child("PaintOriginalButton", true, false) as Button).pressed.emit()
	await get_tree().process_frame
	_check(CarCatalog.paint_color(id).is_equal_approx(CarCatalog.ORIGINAL_PAINT)
			and CarCatalog.paint_finish(id) == 0, "original white button resets paint")
	CarCatalog.set_paint(id, saved[0], saved[1])
	panel.queue_free()
	if is_instance_valid(model):
		model.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame


func _test_garage_specs() -> void:
	var garage := Garage.new()
	add_child(garage)
	await get_tree().process_frame
	garage.open()
	await get_tree().process_frame
	var text := garage._specs_label.text
	_check(text.contains("تومان") and text.contains("اسب بخار")
			and text.contains("کیلومتر/ساعت") and text.contains("صفر تا ۱۰۰")
			and text.contains("سی‌سی"), "garage shows price and real specs")
	_check(garage._count_label.text.contains(Fa.num(22)),
			"garage count shows 22 cars")
	garage.close()
	garage.queue_free()
	await get_tree().process_frame

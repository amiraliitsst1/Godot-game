extends Node
## Headless test of the lamps and cockpit eye of every glb23 car:
## head/tail/indicator/reverse geometry exists at the real lamp
## positions, lights/brake/reverse/indicators/hazards switch the right
## lamps, and the driver eye sits inside the cabin. Also checks the
## cockpit camera toggle. Run:
##   godot --headless --path . tests/test_car_lights.tscn

var _failures := 0


func _check(ok: bool, label: String) -> void:
	if not ok:
		_failures += 1
		print("FAIL ", label)


func _ready() -> void:
	var cars := 0
	for car in CarCatalog.CARS:
		if not bool(car.get("glb23", false)):
			continue
		cars += 1
		_test_car(String(car["id"]))
	_test_camera()
	print("TOTAL_CARS=", cars, " FAILURES=", _failures)
	get_tree().quit(1 if _failures > 0 else 0)


func _test_car(id: String) -> void:
	var half := CarCatalog.half_size(id)
	# Model space like CarVisuals: front +Z, left +X.
	var space := Node3D.new()
	space.transform = Transform3D(Basis(Vector3(-1, 0, 0), Vector3(0, 1, 0),
			Vector3(0, 0, -1)), Vector3.ZERO)
	add_child(space)
	var model := CarCatalog.build_model(id)
	_check(model != null, id + " build_model")
	if model == null:
		space.queue_free()
		return
	space.add_child(model)
	var body := Node3D.new()
	space.add_child(body)
	var lights := CarLights.install(space, body, id)
	_check(lights != null and lights.get_child_count() >= 5, id + " lamp nodes")
	_check(lights.has_node("DashWheel") == CarLights.DASH_FALLBACK.has(id),
			id + " fallback dash only when model has none")

	var counts := lights.tri_counts()
	for key in ["head", "tail", "ind_left", "ind_right", "reverse"]:
		_check(int(counts.get(key, 0)) >= 2, id + " " + key + " geometry")
	_check(counts.size() <= 5, id + " draw calls")

	var head_l := lights.lamp_position("head_l")
	var head_r := lights.lamp_position("head_r")
	var tail_l := lights.lamp_position("tail_l")
	var tail_r := lights.lamp_position("tail_r")
	var indf_l := lights.lamp_position("indf_l")
	var indr_l := lights.lamp_position("indr_l")
	var rev_l := lights.lamp_position("rev_l")
	_check(head_l.z > 0.6 * half.y and head_l.x > 0.2 and head_l.x < half.x + 0.06
			and head_l.y > 0.3 and head_l.y < 1.3, id + " head_l at " + str(head_l))
	_check(head_r.z > 0.6 * half.y and head_r.x < -0.2, id + " head_r")
	_check(tail_l.z < -0.6 * half.y and tail_l.x > 0.2 and tail_l.y > 0.35
			and tail_l.y < 1.35, id + " tail_l at " + str(tail_l))
	_check(tail_r.z < -0.6 * half.y and tail_r.x < -0.2, id + " tail_r")
	_check(indf_l.z > 0.5 * half.y and indf_l.x >= head_l.x - 0.05,
			id + " indf_l at " + str(indf_l))
	_check(indr_l.z < -0.5 * half.y and indr_l.x >= tail_l.x - 0.05,
			id + " indr_l at " + str(indr_l))
	_check(rev_l.z < -0.6 * half.y and rev_l.x > 0.05
			and rev_l.x < indr_l.x, id + " rev_l at " + str(rev_l))

	# Table row (traffic/spotlights) agrees with the detected lamps.
	var table := CarLights.table_positions(id)
	_check(table.size() == 5, id + " table row")
	if table.size() == 5:
		_check((table[0] as Vector3).distance_to(head_l) < 0.30,
				id + " table head near detected")
		_check((table[1] as Vector3).distance_to(tail_l) < 0.30,
				id + " table tail near detected")

	var eye := lights.driver_eye()
	_check(eye.x > 0.2 and eye.x < 0.5 and eye.y > 1.0 and eye.y < 1.45
			and eye.z > -0.5 and eye.z < 0.35, id + " eye at " + str(eye))

	# Switching: every function lights only its own lamps.
	var head_node := lights.get_node("Lamp_head") as MeshInstance3D
	var tail_node := lights.get_node("Lamp_tail") as MeshInstance3D
	var ind_l := lights.get_node("Lamp_ind_left") as MeshInstance3D
	var ind_r := lights.get_node("Lamp_ind_right") as MeshInstance3D
	var rev_node := lights.get_node("Lamp_reverse") as MeshInstance3D
	_check(not head_node.visible and not tail_node.visible, id + " dark at start")
	lights.set_lights(true)
	_check(head_node.visible and tail_node.visible, id + " lights on")
	var tail_mat := tail_node.material_override as ShaderMaterial
	var dim := float(tail_mat.get_shader_parameter("energy"))
	lights.set_brake(true)
	_check(float(tail_mat.get_shader_parameter("energy")) > dim + 0.2, id + " brake brighter")
	lights.set_brake(false)
	_check(tail_node.visible, id + " tail stays with lights")
	lights.set_lights(false)
	_check(not head_node.visible and not tail_node.visible, id + " lights off")
	lights.set_brake(true)
	_check(tail_node.visible, id + " brake without lights")
	lights.set_brake(false)
	lights.set_reverse(true)
	_check(rev_node.visible, id + " reverse on")
	lights.set_reverse(false)
	_check(not rev_node.visible, id + " reverse off")
	lights.set_indicators(-1, false, true)
	_check(ind_l.visible and not ind_r.visible, id + " indicator left")
	lights.set_indicators(-1, false, false)
	_check(not ind_l.visible, id + " indicator blink off")
	lights.set_indicators(1, false, true)
	_check(ind_r.visible and not ind_l.visible, id + " indicator right")
	lights.set_indicators(0, true, true)
	_check(ind_l.visible and ind_r.visible, id + " hazards both")
	lights.set_indicators(0, false, true)
	_check(not ind_l.visible and not ind_r.visible, id + " indicators off")

	print("CAR ", id, " tris=", counts, " head_l=", head_l.snapped(Vector3.ONE * 0.01),
			" tail_l=", tail_l.snapped(Vector3.ONE * 0.01),
			" eye=", eye.snapped(Vector3.ONE * 0.01))
	remove_child(space)
	space.queue_free()


func _test_camera() -> void:
	var target := Node3D.new()
	target.name = "StubCar"
	add_child(target)
	var camera := ChaseCamera.new()
	camera.target_path = NodePath("../StubCar")
	camera.near = 0.3
	add_child(camera)
	_check(not camera.is_cockpit(), "camera starts in chase view")
	_check(camera.toggle_cockpit(), "camera cockpit on")
	_check(camera.near < 0.1, "camera cockpit near plane")
	camera._process(0.016)
	# Eye of the stub: left seat, above the floor, inside the body.
	_check(camera.global_position.distance_to(Vector3(-0.36, 1.18, 0.05)) < 0.01,
			"camera at driver eye " + str(camera.global_position))
	_check((-camera.global_basis.z).dot(Vector3(0, 0, -1)) > 0.99,
			"camera looks forward")
	_check(not camera.toggle_cockpit(), "camera back to chase")
	_check(absf(camera.near - 0.3) < 0.001, "camera near restored")
	remove_child(camera)
	camera.queue_free()
	remove_child(target)
	target.queue_free()

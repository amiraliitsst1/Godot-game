class_name Garage
extends CanvasLayer
## 3D garage with its own small world: the car turns on a platform, drag to
## rotate it, step through the cars and SELECT one. The world is built when
## the garage opens and freed when it closes.

signal back_requested

const AUTO_SPIN := 0.3  # rad/s
const DRAG_SPEED := 0.008  # rad per pixel
const PLATFORM_HEIGHT := 0.14

var _root: Control
var _turntable: Node3D
var _model: Node3D
## Cars already built while the garage is open, by car id.
var _models: Dictionary = {}
var _name_label: Label
var _count_label: Label
var _speed_label: Label
var _select_button: Button
var _bars: Array[ProgressBar] = []
var _index := 0
var _idle := 0.0
var _top_speed_kmh := 0.0


func _ready() -> void:
	layer = 12
	set_process(false)


func open(top_speed_kmh: float) -> void:
	close()
	_top_speed_kmh = top_speed_kmh
	_index = CarCatalog.index_of(CarCatalog.selected_id())
	_build()
	# The road behind is hidden, so do not render it.
	get_viewport().disable_3d = true
	_show_car()
	set_process(true)


func close() -> void:
	set_process(false)
	if _root == null:
		return
	get_viewport().disable_3d = false
	# The car on the platform is freed with the screen; the others are not in it.
	for model: Node3D in _models.values():
		if model.get_parent() == null:
			model.queue_free()
	_models.clear()
	_root.queue_free()
	_root = null
	_model = null
	_bars.clear()


func is_open() -> bool:
	return _root != null


func _process(delta: float) -> void:
	_idle += delta
	if _idle > 2.5:
		_turntable.rotate_y(AUTO_SPIN * delta)


func _show_car() -> void:
	var car: Dictionary = CarCatalog.CARS[_index]
	if _model != null:
		_turntable.remove_child(_model)
	_model = _get_model(String(car["id"]))
	_name_label.text = String(car["name"])
	_count_label.text = "%d / %d" % [_index + 1, CarCatalog.CARS.size()]
	_speed_label.text = "TOP SPEED  %d km/h" % int(round(_top_speed_kmh))
	var keys := ["speed", "accel", "handling"]
	for i in 3:
		create_tween().tween_property(_bars[i], "value", float(car[keys[i]]), 0.3)
	_refresh_select()


## Puts the car on the platform. A car is built only once, so going back and
## forth stays smooth on a phone.
func _get_model(id: String) -> Node3D:
	if _models.has(id):
		var cached: Node3D = _models[id]
		_turntable.add_child(cached)
		return cached
	var model := CarCatalog.build_model(id)
	if model == null:
		return null
	_turntable.add_child(model)
	_models[id] = model
	if id == CarCatalog.DEFAULT_ID:
		# The same detailed lamps the Dena Plus has on the road.
		DenaLights.install(_turntable, model).set_lights(true)
	return model


func _refresh_select() -> void:
	var chosen := String(CarCatalog.CARS[_index]["id"]) == CarCatalog.selected_id()
	_select_button.text = "SELECTED" if chosen else "SELECT"
	_select_button.disabled = chosen


func _step(direction: int) -> void:
	_index = posmod(_index + direction, CarCatalog.CARS.size())
	_show_car()


func _select() -> void:
	CarCatalog.select(String(CarCatalog.CARS[_index]["id"]))
	_refresh_select()


func _on_drag(event: InputEvent) -> void:
	# Touches arrive as mouse events too, so only those are handled.
	var motion := event as InputEventMouseMotion
	if motion != null and motion.button_mask & MOUSE_BUTTON_MASK_LEFT:
		_turntable.rotate_y(motion.relative.x * DRAG_SPEED)
		_idle = 0.0


# --- Scene -----------------------------------------------------------------

func _build() -> void:
	_root = Control.new()
	_root.name = "GarageRoot"
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP

	var container := SubViewportContainer.new()
	container.stretch = true
	container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(container)
	container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var view := SubViewport.new()
	view.own_world_3d = true
	view.msaa_3d = Viewport.MSAA_2X
	container.add_child(view)
	_build_world(view)

	var drag := Control.new()
	drag.name = "DragArea"
	_root.add_child(drag)
	drag.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	drag.gui_input.connect(_on_drag)

	_build_ui()


func _build_world(view: SubViewport) -> void:
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color(0.55, 0.65, 0.85)
	sky_material.sky_horizon_color = Color(0.85, 0.82, 0.78)
	sky_material.ground_horizon_color = Color(0.35, 0.32, 0.3)
	sky_material.ground_bottom_color = Color(0.08, 0.08, 0.09)
	var sky := Sky.new()
	sky.sky_material = sky_material
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.03, 0.04, 0.06)
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.55, 0.6, 0.72)
	environment.ambient_light_energy = 0.5
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	var world := WorldEnvironment.new()
	world.environment = environment
	view.add_child(world)

	var camera := Camera3D.new()
	camera.fov = 38.0
	view.add_child(camera)
	camera.look_at_from_position(Vector3(0.7, 2.2, 7.4), Vector3(0.7, 0.45, 0.0))
	camera.current = true

	var floor_material := _material(Color(0.09, 0.1, 0.12), 0.25)
	var wall_material := _material(Color(0.11, 0.13, 0.17), 0.85)
	_box(view, Vector3(30, 0.1, 24), Vector3(0, -0.05, 0), floor_material)
	_box(view, Vector3(30, 7, 0.3), Vector3(0, 3.5, -6.0), wall_material)
	_box(view, Vector3(0.3, 7, 24), Vector3(-9.0, 3.5, 0), wall_material)
	_box(view, Vector3(0.3, 7, 24), Vector3(10.0, 3.5, 0), wall_material)
	# Lamp strips on the back wall and stripes on the floor.
	var cool := _glow(Color(0.35, 0.75, 1.0))
	var warm := _glow(Color(1.0, 0.62, 0.22))
	for x in [-6.0, -3.0, 3.0, 6.0]:
		_box(view, Vector3(0.14, 3.2, 0.06), Vector3(x, 2.4, -5.82), cool)
	_box(view, Vector3(17, 0.08, 0.06), Vector3(0, 0.55, -5.82), warm)
	for x in [-4.4, 4.4]:
		_box(view, Vector3(0.12, 0.02, 9.0), Vector3(x, 0.01, -0.5), warm)

	var platform := CylinderMesh.new()
	platform.top_radius = 2.75
	platform.bottom_radius = 2.9
	platform.height = PLATFORM_HEIGHT
	platform.radial_segments = 48
	platform.material = _material(Color(0.2, 0.22, 0.26), 0.3)
	var platform_node := MeshInstance3D.new()
	platform_node.mesh = platform
	platform_node.position.y = PLATFORM_HEIGHT * 0.5
	view.add_child(platform_node)
	var ring := TorusMesh.new()
	ring.inner_radius = 2.76
	ring.outer_radius = 2.84
	ring.material = cool
	var ring_node := MeshInstance3D.new()
	ring_node.mesh = ring
	ring_node.position.y = PLATFORM_HEIGHT
	view.add_child(ring_node)

	_turntable = Node3D.new()
	_turntable.position.y = PLATFORM_HEIGHT
	_turntable.rotation.y = 0.65
	view.add_child(_turntable)

	var sun := DirectionalLight3D.new()
	sun.light_energy = 0.9
	sun.shadow_enabled = true
	sun.rotation_degrees = Vector3(-55.0, 30.0, 0.0)
	view.add_child(sun)
	_lamp(view, Vector3(-3.8, 2.8, 2.0), Color(0.55, 0.78, 1.0), 2.2)
	_lamp(view, Vector3(3.8, 2.6, -1.5), Color(1.0, 0.75, 0.45), 2.0)
	_lamp(view, Vector3(0.0, 3.6, 0.5), Color(1.0, 0.98, 0.95), 1.4)


func _build_ui() -> void:
	var safe := UiTheme.safe_margins(get_viewport())
	var back := UiTheme.button("GarageBackButton", "BACK", "dark", Vector2(180, 76), "home")
	back.pressed.connect(back_requested.emit)
	_place(back, Control.PRESET_TOP_LEFT, Vector2(28.0 + safe.x, 22.0 + safe.y))
	var title := UiTheme.label("GARAGE", 38)
	title.custom_minimum_size = Vector2(400, 0)
	_place(title, Control.PRESET_CENTER_TOP, Vector2(-200.0, 24.0 + safe.y))

	var panel := PanelContainer.new()
	var style := UiTheme.box("panel", 40.0)
	style.content_margin_left = 26
	style.content_margin_right = 26
	panel.add_theme_stylebox_override("panel", style)
	var stats := VBoxContainer.new()
	stats.add_theme_constant_override("separation", 8)
	panel.add_child(stats)
	_count_label = UiTheme.label("", 16, UiTheme.MUTED, false)
	stats.add_child(_count_label)
	_bars.clear()
	for title_text in ["SPEED", "ACCELERATION", "HANDLING"]:
		var caption := UiTheme.label(title_text, 18)
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		stats.add_child(caption)
		var bar := ProgressBar.new()
		bar.max_value = 1.0
		bar.step = 0.01
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(230, 14)
		bar.add_theme_stylebox_override("background", _flat(Color(1, 1, 1, 0.12)))
		bar.add_theme_stylebox_override("fill", _flat(UiTheme.ACCENT))
		stats.add_child(bar)
		_bars.append(bar)
	_speed_label = UiTheme.label("", 18, UiTheme.WARM)
	stats.add_child(_speed_label)
	_place(panel, Control.PRESET_CENTER_RIGHT, Vector2(-310.0 - safe.z, -150.0))

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 22)
	var previous := UiTheme.button("PreviousCarButton", "<", "blue", Vector2(120, 96))
	previous.add_theme_font_size_override("font_size", 44)
	previous.pressed.connect(_step.bind(-1))
	row.add_child(previous)
	_name_label = UiTheme.label("", 30)
	_name_label.custom_minimum_size = Vector2(360, 96)
	_name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(_name_label)
	var forward := UiTheme.button("NextCarButton", ">", "blue", Vector2(120, 96))
	forward.add_theme_font_size_override("font_size", 44)
	forward.pressed.connect(_step.bind(1))
	row.add_child(forward)
	_select_button = UiTheme.button("SelectCarButton", "SELECT", "orange", Vector2(260, 96), "check")
	_select_button.pressed.connect(_select)
	row.add_child(_select_button)
	# Width: 120 + 360 + 120 + 260 and three gaps.
	_place(row, Control.PRESET_CENTER_BOTTOM, Vector2(-463.0, -124.0 - safe.w))


## Anchors a control to a screen point and offsets it from there.
func _place(control: Control, preset: Control.LayoutPreset, offset: Vector2) -> void:
	_root.add_child(control)
	control.set_anchors_preset(preset)
	control.offset_left = offset.x
	control.offset_top = offset.y
	control.offset_right = offset.x
	control.offset_bottom = offset.y


func _box(parent: Node, size: Vector3, at: Vector3, material: Material) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = at
	parent.add_child(node)


func _lamp(parent: Node, at: Vector3, color: Color, energy: float) -> void:
	var lamp := OmniLight3D.new()
	lamp.position = at
	lamp.light_color = color
	lamp.light_energy = energy
	lamp.omni_range = 9.0
	parent.add_child(lamp)


func _material(color: Color, roughness: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	return material


func _glow(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	return material


func _flat(color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(7)
	return style

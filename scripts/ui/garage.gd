class_name Garage
extends CanvasLayer
## 3D garage with its own small world: the car turns on a platform, drag to
## rotate it, step through the cars and SELECT one. The world is built when
## the garage opens and freed when it closes.
## Only the car on the platform exists: the previous one is freed on every
## switch, and the world avoids the costly passes (MSAA, real-time shadows)
## because weak phone GPUs can hang on them.

signal back_requested

const EmbeddedAssets = preload("res://scripts/car/embedded_assets.gd")
const AUTO_SPIN := 0.3  # rad/s
const DRAG_SPEED := 0.008  # rad per pixel
const PLATFORM_HEIGHT := 0.14

var _root: Control
var _turntable: Node3D
var _model: Node3D
var _shadow: MeshInstance3D
var _name_label: Label
var _count_label: Label
var _speed_label: Label
var _specs_label: Label
var _select_button: Button
var _bars: Array[ProgressBar] = []
## Parts of the car view that are hidden while customizing.
var _browse: Array[Control] = []
var _customize: CustomizePanel
var _customize_button: Button
var _camera: Camera3D
var _money_label: Label
var _price_label: Label
var _thumb: TextureRect
var _notice_label: Label
var _notice_tween: Tween
var _load_ms := 0.0
var _index := 0
var _idle := 0.0


func _ready() -> void:
	layer = 12
	set_process(false)


func open() -> void:
	close()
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
	if _notice_tween != null and _notice_tween.is_valid():
		_notice_tween.kill()
	_notice_tween = null
	_root.queue_free()
	_root = null
	_model = null
	_bars.clear()
	_browse.clear()
	_customize = null


func is_open() -> bool:
	return _root != null


func _process(delta: float) -> void:
	_idle += delta
	if _idle > 2.5:
		_turntable.rotate_y(AUTO_SPIN * delta)


func _show_car() -> void:
	var car: Dictionary = CarCatalog.CARS[_index]
	var id := String(car["id"])
	var started := Time.get_ticks_usec()
	_free_model()
	_model = _create_model(id)
	var half := CarCatalog.half_size(id)
	_shadow.scale = Vector3(half.x * 2.7, 1.0, half.y * 2.4)
	_load_ms = (Time.get_ticks_usec() - started) / 1000.0
	_name_label.text = String(car["name"])
	var thumb_path := "res://assets/ui/car_thumbs/" + String(car["path"]).get_file().get_basename() + ".jpg"
	_thumb.texture = EmbeddedAssets.load_texture(thumb_path)
	_thumb.visible = _thumb.texture != null
	_count_label.text = "%s از %s" % [Fa.num(_index + 1), Fa.num(CarCatalog.CARS.size())]
	_specs_label.text = "قیمت بازار: %s تومان\nقدرت موتور: %s اسب بخار\nسرعت نهایی: %s کیلومتر/ساعت\nصفر تا ۱۰۰: %s ثانیه\nحجم موتور: %s سی‌سی" % [
			Fa.num(int(car["price_toman"])), Fa.num(int(car["hp"])),
			Fa.num(int(car["top_kmh"])), Fa.dec(float(car["zero100"]), 1),
			Fa.num(int(car["engine_cc"]))]
	var stats := CarCatalog.stats(id, CarCatalog.levels(id))
	_speed_label.text = "در بازی: حداکثر %s کیلومتر/ساعت - صفر تا ۱۰۰ در %s ثانیه" % [
			Fa.num(int(round(float(stats["top_kmh"])))), Fa.dec(float(stats["time_100"]), 1)]
	var keys := ["speed", "accel", "handling"]
	for i in 3:
		_bars[i].create_tween().tween_property(_bars[i], "value", float(stats[keys[i]]), 0.3)
	_refresh_select()


func _free_model() -> void:
	if _model == null:
		return
	# Out of the tree at once, so the next car never shares the platform.
	_turntable.remove_child(_model)
	_model.queue_free()
	_model = null


## Puts a new copy of the car on the platform. Its meshes and textures are
## cached resources, so only the nodes are built again.
func _create_model(id: String) -> Node3D:
	var model := CarCatalog.build_model(id)
	if model == null:
		push_warning("Garage: could not load the car %s" % id)
		return null
	_turntable.add_child(model)
	return model


func _current_id() -> String:
	return String(CarCatalog.CARS[_index]["id"])


## Price line, BUY / SELECT / SELECTED, and whether CUSTOMIZE is offered.
func _refresh_select() -> void:
	var id := _current_id()
	var price := Economy.car_price(id)
	var owned := Economy.owns_car(id)
	_money_label.text = "سکه: %s" % Economy.money_text()
	# The market price in toman is in the specs above; this line is the
	# game-economy state of the car.
	if Economy.is_developer():
		_price_label.text = "رایگان (توسعه‌دهنده)"
	elif owned:
		_price_label.text = "خریداری‌شده"
	else:
		_price_label.text = "قفل - قیمت %s سکه" % Economy.format(price)
	var chosen := owned and id == CarCatalog.selected_id()
	if not owned:
		_select_button.text = "خرید  %s" % Economy.format(price)
	else:
		_select_button.text = "انتخاب‌شده" if chosen else "انتخاب"
	_select_button.disabled = chosen
	_customize_button.visible = owned


func _step(direction: int) -> void:
	_index = posmod(_index + direction, CarCatalog.CARS.size())
	_notice_label.text = ""
	_show_car()


## Closes the customize screen if it is open. False when there is nothing to
## close, so BACK can leave the garage.
func step_back() -> bool:
	if _customize == null or not _customize.visible:
		return false
	_show_customize(false)
	return true


func _show_customize(on: bool) -> void:
	for control in _browse:
		control.visible = not on
	_customize.visible = on
	_notice_label.text = ""
	# A little wider view, so the whole car shows between the two panels.
	_camera.fov = 43.0 if on else 38.0
	if on:
		_customize.open(_current_id(), _model)
	else:
		# The bars and numbers may have changed, and a preview must go.
		_show_car()


func _on_back_pressed() -> void:
	if not step_back():
		back_requested.emit()


## BUY for a locked car, SELECT for an owned one.
func _on_main_button() -> void:
	var id := _current_id()
	var price := Economy.car_price(id)
	if Economy.owns_car(id):
		CarCatalog.select(id)
	elif Economy.buy_car(id):
		_show_notice("خریداری شد! خودرو از آن توست", true)
	elif not Economy.can_pay(price):
		_show_notice("سکه کافی نیست - %s سکه دیگر لازم است" % Economy.format(price - Economy.money()), false)
	else:
		_show_notice("ذخیره نشد - دوباره تلاش کن", false)
	_refresh_select()


func _show_notice(text: String, ok: bool) -> void:
	_money_label.text = "سکه: %s" % Economy.money_text()
	_notice_label.text = text
	_notice_label.add_theme_color_override("font_color",
			Color(0.45, 1.0, 0.55) if ok else Color(1.0, 0.45, 0.4))
	_notice_label.modulate.a = 1.0
	if _notice_tween != null and _notice_tween.is_valid():
		_notice_tween.kill()
	_notice_tween = _notice_label.create_tween()
	_notice_tween.tween_interval(2.5)
	_notice_tween.tween_property(_notice_label, "modulate:a", 0.0, 0.5)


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
	view.msaa_3d = Viewport.MSAA_DISABLED
	view.positional_shadow_atlas_size = 0
	# Edge smoothing that is much lighter on a phone GPU than MSAA. The
	# OpenGL fallback has no FXAA and would only print a warning.
	if RenderingServer.get_rendering_device() != null:
		view.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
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
	# Only used for reflections on the paint; a small map is enough.
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.03, 0.04, 0.06)
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.55, 0.6, 0.72)
	environment.ambient_light_energy = 0.5
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	# Same ACES look as the game, so the paint gloss the player picks in
	# the garage is the gloss he drives with.
	environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	environment.tonemap_exposure = 0.95
	environment.adjustment_enabled = true
	environment.adjustment_contrast = 1.04
	environment.adjustment_saturation = 1.04
	var world := WorldEnvironment.new()
	world.environment = environment
	view.add_child(world)

	var camera := Camera3D.new()
	camera.fov = 38.0
	view.add_child(camera)
	_camera = camera
	camera.look_at_from_position(Vector3(0.7, 2.2, 7.4), Vector3(0.7, 0.15, 0.0))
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
	_shadow = _contact_shadow()
	_turntable.add_child(_shadow)

	var sun := DirectionalLight3D.new()
	sun.light_energy = 0.9
	sun.shadow_enabled = false
	sun.rotation_degrees = Vector3(-55.0, 30.0, 0.0)
	view.add_child(sun)
	_lamp(view, Vector3(-3.8, 2.8, 2.0), Color(0.55, 0.78, 1.0), 2.2)
	_lamp(view, Vector3(3.8, 2.6, -1.5), Color(1.0, 0.75, 0.45), 2.0)
	_lamp(view, Vector3(0.0, 3.6, 0.5), Color(1.0, 0.98, 0.95), 1.4)


## A soft dark patch under the car, instead of a real-time shadow.
func _contact_shadow() -> MeshInstance3D:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	gradient.colors = PackedColorArray([
			Color(0, 0, 0, 0.7), Color(0, 0, 0, 0.5), Color(0, 0, 0, 0.0)])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.width = 64
	texture.height = 64
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_texture = texture
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE
	plane.material = material
	var node := MeshInstance3D.new()
	node.name = "ContactShadow"
	node.mesh = plane
	node.position.y = 0.006
	return node


func _build_ui() -> void:
	var safe := UiTheme.safe_margins(get_viewport())
	# Right-to-left: BACK on the right, CUSTOMIZE and the stats on the left.
	var back := UiTheme.button("GarageBackButton", "بازگشت", "dark", Vector2(180, 76), "home")
	back.pressed.connect(_on_back_pressed)
	_place(back, Control.PRESET_TOP_RIGHT, Vector2(-208.0 - safe.z, 22.0 + safe.y))
	var title := UiTheme.label("گاراژ", 38)
	title.custom_minimum_size = Vector2(400, 0)
	_place(title, Control.PRESET_CENTER_TOP, Vector2(-200.0, 24.0 + safe.y))

	var panel := PanelContainer.new()
	var style := UiTheme.box("panel", 40.0)
	style.content_margin_left = 26
	style.content_margin_right = 26
	panel.add_theme_stylebox_override("panel", style)
	var stats := VBoxContainer.new()
	stats.add_theme_constant_override("separation", 5)
	panel.add_child(stats)
	_thumb = TextureRect.new()
	_thumb.custom_minimum_size = Vector2(230, 56)
	_thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	stats.add_child(_thumb)
	_count_label = UiTheme.label("", 14, UiTheme.MUTED, false)
	stats.add_child(_count_label)
	_bars.clear()
	stats.layout_direction = Control.LAYOUT_DIRECTION_RTL
	for title_text in ["سرعت", "شتاب", "کنترل"]:
		var caption := UiTheme.label(title_text, 16)
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		stats.add_child(caption)
		var bar := ProgressBar.new()
		bar.max_value = 1.0
		bar.step = 0.01
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(230, 10)
		bar.add_theme_stylebox_override("background", _flat(Color(1, 1, 1, 0.12)))
		bar.add_theme_stylebox_override("fill", _flat(UiTheme.ACCENT))
		stats.add_child(bar)
		_bars.append(bar)
	_specs_label = UiTheme.label("", 15, UiTheme.TEXT, false)
	stats.add_child(_specs_label)
	_speed_label = UiTheme.label("", 14, UiTheme.WARM)
	stats.add_child(_speed_label)
	_price_label = UiTheme.label("", 16)
	stats.add_child(_price_label)
	_place(panel, Control.PRESET_CENTER_LEFT, Vector2(28.0 + safe.x, -232.0))

	var row := HBoxContainer.new()
	row.layout_direction = Control.LAYOUT_DIRECTION_RTL
	row.add_theme_constant_override("separation", 22)
	var previous := UiTheme.button("PreviousCarButton", "قبلی", "blue", Vector2(130, 96))
	previous.add_theme_font_size_override("font_size", 24)
	previous.pressed.connect(_step.bind(-1))
	row.add_child(previous)
	_name_label = UiTheme.label("", 30)
	_name_label.custom_minimum_size = Vector2(360, 96)
	_name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(_name_label)
	var forward := UiTheme.button("NextCarButton", "بعدی", "blue", Vector2(130, 96))
	forward.add_theme_font_size_override("font_size", 24)
	forward.pressed.connect(_step.bind(1))
	row.add_child(forward)
	_select_button = UiTheme.button("SelectCarButton", "انتخاب", "orange", Vector2(260, 96), "check")
	_select_button.add_theme_font_size_override("font_size", 24)
	_select_button.pressed.connect(_on_main_button)
	row.add_child(_select_button)
	# Width: 130 + 360 + 130 + 260 and three gaps.
	_place(row, Control.PRESET_CENTER_BOTTOM, Vector2(-473.0, -124.0 - safe.w))

	_customize_button = UiTheme.button("CustomizeButton", "شخصی‌سازی", "blue", Vector2(280, 76), "gear")
	_customize_button.pressed.connect(_show_customize.bind(true))
	_place(_customize_button, Control.PRESET_TOP_LEFT, Vector2(28.0 + safe.x, 22.0 + safe.y))

	_money_label = UiTheme.label("", 26, UiTheme.WARM)
	_money_label.custom_minimum_size = Vector2(500, 0)
	_place(_money_label, Control.PRESET_CENTER_TOP, Vector2(-250.0, 72.0 + safe.y))
	if Economy.is_developer():
		var badge := UiTheme.label("توسعه‌دهنده: %s - همه‌چیز رایگان است" % Economy.DEVELOPER_NAME,
				16, UiTheme.ACCENT)
		badge.custom_minimum_size = Vector2(600, 0)
		_place(badge, Control.PRESET_CENTER_TOP, Vector2(-300.0, 106.0 + safe.y))

	_browse = [panel, row, _customize_button]
	_customize = CustomizePanel.new()
	_customize.name = "Customize"
	_customize.visible = false
	_customize.done.connect(step_back)
	_customize.notice.connect(_show_notice)
	_root.add_child(_customize)

	_notice_label = UiTheme.label("", 24)
	_notice_label.custom_minimum_size = Vector2(700, 0)
	_notice_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_notice_label.add_theme_constant_override("outline_size", 8)
	_notice_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place(_notice_label, Control.PRESET_CENTER_BOTTOM, Vector2(-350.0, -190.0 - safe.w))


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

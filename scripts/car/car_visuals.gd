class_name CarVisuals
extends Node3D
## Animates the wheels of the player car model (the Dena Plus, or the car chosen
## in the garage).
## This node holds the FBX model rotated 180 degrees, so in this node's space
## the car front points to +Z. Steering right is a negative Y rotation here.

## Radius of the tyre in metres, measured from the Dena Plus model.
@export var wheel_radius: float = 0.3265
## Paint colour of the body and the mirror caps.
@export var body_color: Color = CarMaterials.WHITE_PAINT
@export var front_left_wheel: NodePath
@export var front_right_wheel: NodePath
@export var rear_left_wheel: NodePath
@export var rear_right_wheel: NodePath

## Id of the car model that is really loaded.
var car_id := CarCatalog.DEFAULT_ID
## Time the last car took to build, for on-device measurement.
static var last_load_ms := 0.0

var _roll_angle: float = 0.0
var _front_wheels: Array[Node3D] = []
var _rear_wheels: Array[Node3D] = []
var _suspension: CarSuspension
var _damage: CarDamage
var _lights: DenaLights
var _lamp_front: Array[MeshInstance3D] = []
var _lamp_rear: Array[MeshInstance3D] = []
var _lamp_left: Array[MeshInstance3D] = []
var _lamp_right: Array[MeshInstance3D] = []
var _lights_on := false
var _brake_on := false
var _wheel_base: Dictionary = {}


func _ready() -> void:
	var started := Time.get_ticks_usec()
	var uses_dena := not _load_garage_car()
	if uses_dena:
		CarMaterials.apply_to(self, body_color)
		CarCatalog.paint(self, CarCatalog.DEFAULT_ID)
		CarCatalog.paint_rims(self, CarCatalog.DEFAULT_ID)
		_front_wheels = _resolve([front_left_wheel, front_right_wheel])
		_rear_wheels = _resolve([rear_left_wheel, rear_right_wheel])
	if _front_wheels.size() < 2 or _rear_wheels.size() < 2:
		push_warning("CarVisuals: some wheel nodes were not found. Check the wheel NodePaths.")
	for wheel in _front_wheels + _rear_wheels:
		_wheel_base[wheel] = wheel.transform.basis
	_suspension = CarSuspension.new()
	var all_wheels: Array[Node3D] = []
	all_wheels.append_array(_front_wheels)
	all_wheels.append_array(_rear_wheels)
	_suspension.setup(self, all_wheels)
	if _suspension.get_body() != null:
		# The detailed lamps only fit the Dena Plus body.
		if uses_dena:
			_lights = DenaLights.install(self, _suspension.get_body())
		_damage = CarDamage.new()
		_damage.setup(self, _suspension.get_body())
	_build_lamps()
	last_load_ms = (Time.get_ticks_usec() - started) / 1000.0


## Replaces the Dena Plus model with the car saved in the garage. Returns false
## (keeping the Dena) when the Dena is chosen or the other model cannot be used.
## Only the looks change; the driving physics is the same for every car.
func _load_garage_car() -> bool:
	var id := CarCatalog.selected_id()
	if id == CarCatalog.DEFAULT_ID:
		return false
	var model := CarCatalog.build_model(id)
	if model == null:
		return false
	add_child(model)
	var wheels := CarCatalog.make_wheels(model, self)
	if wheels.size() < 4:
		push_warning("CarVisuals: wheels of car '%s' not found, using the Dena Plus." % id)
		remove_child(model)
		model.queue_free()
		return false
	var dena := get_node_or_null("DenaModel")
	if dena != null:
		remove_child(dena)
		dena.queue_free()
	_front_wheels = [wheels[0], wheels[1]]
	_rear_wheels = [wheels[2], wheels[3]]
	wheel_radius = maxf(to_local(wheels[0].global_position).y, 0.2)
	car_id = id
	return true


func _resolve(paths: Array) -> Array[Node3D]:
	var result: Array[Node3D] = []
	for p in paths:
		var node := get_node_or_null(p) as Node3D
		if node != null:
			result.append(node)
	return result


## Call every physics frame. speed is forward speed in m/s, steer_angle is in
## radians and is positive when steering right.
func update_wheels(speed: float, steer_angle: float, delta: float) -> void:
	_roll_angle = wrapf(_roll_angle + speed / wheel_radius * delta, -PI, PI)
	var steer_rotation := -steer_angle
	for wheel in _front_wheels:
		wheel.transform.basis = _wheel_base.get(wheel, Basis.IDENTITY) * Basis.from_euler(Vector3(_roll_angle, steer_rotation, 0.0))
	for wheel in _rear_wheels:
		wheel.transform.basis = _wheel_base.get(wheel, Basis.IDENTITY) * Basis.from_euler(Vector3(_roll_angle, 0.0, 0.0))
	if _suspension != null:
		_suspension.update(delta)
	if _damage != null:
		_damage.process()


## Switches the head, running and tail lamps on or off.
func set_lights(on: bool) -> void:
	_lights_on = on
	if _lights != null:
		_lights.set_lights(on)
	for lamp in _lamp_front:
		lamp.visible = on
	for lamp in _lamp_rear:
		lamp.visible = on or _brake_on


## Indicator lamps: side -1 left, +1 right, 0 off; hazards blink both.
func set_indicators(side: int, hazards: bool, blink_on: bool) -> void:
	for lamp in _lamp_left:
		lamp.visible = blink_on and (hazards or side < 0)
	for lamp in _lamp_right:
		lamp.visible = blink_on and (hazards or side > 0)


## Small glowing lamp boxes at the four corners, for every car model.
## In this node's space the front points to +Z and the left side is +X.
func _build_lamps() -> void:
	var size := CarCatalog.half_size(car_id)
	for side in [-1.0, 1.0]:
		# The Dena already has detailed lamps; other cars get slim lamps
		# sitting flush in the body instead of bars sticking out.
		if _lights == null:
			_lamp_front.append(_lamp(Vector3(side * (size.x - 0.27), 0.72, size.y - 0.10),
					Color(1.0, 0.95, 0.80), Vector3(0.26, 0.10, 0.03)))
			_lamp_rear.append(_lamp(Vector3(side * (size.x - 0.27), 0.76, -size.y + 0.10),
					Color(0.95, 0.10, 0.08), Vector3(0.26, 0.09, 0.03)))
		var indicator_front := _lamp(Vector3(side * (size.x - 0.10), 0.72, size.y - 0.09),
				Color(1.0, 0.60, 0.05), Vector3(0.11, 0.09, 0.03))
		var indicator_rear := _lamp(Vector3(side * (size.x - 0.10), 0.76, -size.y + 0.09),
				Color(1.0, 0.60, 0.05), Vector3(0.11, 0.09, 0.03))
		if side > 0.0:
			_lamp_left.append_array([indicator_front, indicator_rear])
		else:
			_lamp_right.append_array([indicator_front, indicator_rear])
	set_lights(_lights_on)
	set_indicators(0, false, false)


func _lamp(at: Vector3, color: Color, box_size: Vector3) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = box_size
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = 2.2
	mesh.material = material
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = at
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node


## Brightens the tail lamp LEDs while the brake pedal is pressed.
func set_brake(on: bool) -> void:
	_brake_on = on
	for lamp in _lamp_rear:
		lamp.visible = on or _lights_on
	if _lights != null:
		_lights.set_brake(on)


## Forces on the body for squat, dive, roll and engine tremble.
func set_body_load(long_accel: float, lat_accel: float, rpm: float) -> void:
	if _suspension != null:
		_suspension.set_load(long_accel, lat_accel, rpm)


## Total body damage 0..1.
func get_damage() -> float:
	return _damage.get_total() if _damage != null else 0.0


## A crash: dents and scratches the body and jolts it. See CarDamage.add_impact.
func crash(contact: Vector2, push: Vector3, severity: float) -> void:
	if _damage != null:
		_damage.add_impact(contact, push, severity)
	if _suspension != null:
		_suspension.jolt(push, severity)


## A wheel hit a pothole. front and left tell which wheel, strength is 0..1.
func hit_bump(front: bool, left: bool, strength: float) -> void:
	if _suspension != null:
		_suspension.hit(front, left, strength)

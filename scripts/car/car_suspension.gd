class_name CarSuspension
extends RefCounted
## Visual spring-damper suspension of the player car.
## The body (every part of the model except the wheels) is moved under one
## "SprungBody" node that can heave, pitch and roll. Each wheel also has its own
## stiffer spring, so the tyre that hits a pothole drops and bounces back.
## Only the looks move: the driving physics stays on the flat road plane, so a
## pothole can never make the car stick, fly or roll over.

const BODY_FREQUENCY := 11.3  # rad/s, about 1.8 Hz like a soft sedan
const BODY_DAMPING := 0.28
const WHEEL_FREQUENCY := 26.0
const WHEEL_DAMPING := 0.4
## Height of the point the body rotates around, in metres.
const PIVOT := Vector3(0.0, 0.5, 0.0)
## Body angle in radians per m/s^2: dive and squat, and roll in corners.
const PITCH_PER_ACCEL := 0.0038
const ROLL_PER_ACCEL := 0.0052

var _body: Node3D
var _wheels: Array[Node3D] = []
var _wheel_base_y: Array[float] = []
var _wheel_front: Array[bool] = []
var _wheel_left: Array[bool] = []
var _wheel_offset: Array[float] = []
var _wheel_speed: Array[float] = []

# x = heave (m), y = pitch (rad, + nose down), z = roll (rad, + left side up)
var _pos := Vector3.ZERO
var _vel := Vector3.ZERO
## Where the springs rest under the current braking and cornering forces.
var _rest := Vector3.ZERO
var _rpm := 900.0
var _time := 0.0


## model_space is the CarVisuals node: the car front is +Z and its left is +X.
func setup(model_space: Node3D, wheels: Array[Node3D]) -> void:
	if wheels.is_empty():
		return
	var model := wheels[0].get_parent() as Node3D
	_body = Node3D.new()
	_body.name = "SprungBody"
	model_space.add_child(_body)
	for child in model.get_children():
		var part := child as Node3D
		if part != null and not wheels.has(part):
			part.reparent(_body, true)
	for wheel in wheels:
		var local := model_space.to_local(wheel.global_position)
		_wheels.append(wheel)
		_wheel_base_y.append(wheel.position.y)
		_wheel_front.append(local.z > 0.0)
		_wheel_left.append(local.x > 0.0)
		_wheel_offset.append(0.0)
		_wheel_speed.append(0.0)


func hit(front: bool, left: bool, strength: float) -> void:
	var s := clampf(strength, 0.0, 1.0)
	_vel.x -= 0.75 * s
	_vel.y += (0.45 if front else -0.35) * s
	_vel.z += (-0.7 if left else 0.7) * s
	for i in _wheels.size():
		if _wheel_front[i] == front and _wheel_left[i] == left:
			_wheel_speed[i] -= 2.0 * s


## long_accel is + while speeding up, lat_accel is + in a right turn.
func set_load(long_accel: float, lat_accel: float, rpm: float) -> void:
	# Braking dips the nose, accelerating squats the tail, and the body leans
	# to the outside of a corner.
	_rest.y = clampf(-long_accel * PITCH_PER_ACCEL, -0.022, 0.042)
	_rest.z = clampf(-lat_accel * ROLL_PER_ACCEL, -0.048, 0.048)
	_rpm = rpm


func get_body() -> Node3D:
	return _body


## Body shake from a crash. push is the force direction in model space.
func jolt(push: Vector3, strength: float) -> void:
	var s := clampf(strength, 0.0, 1.0)
	_vel.x -= 0.6 * s
	_vel.y -= push.z * 0.8 * s
	_vel.z += push.x * 1.1 * s


func update(delta: float) -> void:
	if _body == null:
		return
	var w2 := BODY_FREQUENCY * BODY_FREQUENCY
	var damp := 2.0 * BODY_DAMPING * BODY_FREQUENCY
	_vel += ((_rest - _pos) * w2 - _vel * damp) * delta
	_pos += _vel * delta
	_pos.x = clampf(_pos.x, -0.09, 0.06)
	_pos.y = clampf(_pos.y, -0.05, 0.05)
	_pos.z = clampf(_pos.z, -0.07, 0.07)

	# A very small engine tremble, a little stronger at high rpm.
	_time += delta
	var tremble := sin(_time * 163.0) * lerpf(0.0009, 0.0016, clampf(_rpm / 6800.0, 0.0, 1.0))
	var basis := Basis.from_euler(Vector3(_pos.y, 0.0, _pos.z))
	_body.transform = Transform3D(basis, PIVOT - basis * PIVOT + Vector3(0.0, _pos.x + tremble, 0.0))

	for i in _wheels.size():
		var speed := _wheel_speed[i]
		speed += (-_wheel_offset[i] * WHEEL_FREQUENCY * WHEEL_FREQUENCY
				- speed * 2.0 * WHEEL_DAMPING * WHEEL_FREQUENCY) * delta
		var offset := clampf(_wheel_offset[i] + speed * delta, -0.08, 0.04)
		_wheel_speed[i] = speed
		_wheel_offset[i] = offset
		_wheels[i].position.y = _wheel_base_y[i] + offset

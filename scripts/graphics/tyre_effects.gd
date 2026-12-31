class_name TyreEffects
extends Node3D
## Skid marks and tyre smoke. Only reads the state of the player car.

const MARKS := 500
const MARK_WIDTH := 0.22

var _player: PlayerCar
var _marks: MultiMesh
var _next := 0
var _last: Array[Vector3] = [Vector3.INF, Vector3.INF]
var _smoke: Array[CPUParticles3D] = []
var _smoke_allowed := true


func setup(player: PlayerCar) -> void:
	_player = player


func _ready() -> void:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(0.015, 0.015, 0.018, 0.55)
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE
	plane.material = material
	_marks = MultiMesh.new()
	_marks.transform_format = MultiMesh.TRANSFORM_3D
	_marks.mesh = plane
	_marks.instance_count = MARKS
	_marks.visible_instance_count = 0
	var node := MultiMeshInstance3D.new()
	node.name = "SkidMarks"
	node.multimesh = _marks
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The instances travel with the car, far from where the node is.
	node.custom_aabb = AABB(Vector3(-20, -1, -10000000), Vector3(40, 2, 20000000))
	add_child(node)
	for i in 2:
		var smoke := _smoke_emitter()
		add_child(smoke)
		_smoke.append(smoke)


func set_quality(quality: int) -> void:
	_smoke_allowed = quality > GraphicsSettings.LOW
	for smoke in _smoke:
		smoke.amount = 36 if quality == GraphicsSettings.HIGH else 18


func is_skidding() -> bool:
	if _player == null or not _player.controls_enabled:
		return false
	var speed := _player.get_forward_speed()
	return (speed > 14.0 and _player._brake > 0.75) or (speed > 10.0 and (_player._drift > 0.08 or _player._slide > 0.2))


func _physics_process(_delta: float) -> void:
	var skidding := is_skidding()
	var wheels: Array[Node3D] = []
	if _player != null and _player.get_visuals() != null:
		wheels = _player.get_visuals()._rear_wheels
	for i in mini(wheels.size(), 2):
		var at := wheels[i].global_position
		at.y = 0.012 + i * 0.001
		_smoke[i].global_position = at + Vector3(0.0, 0.4, 0.35)
		_smoke[i].emitting = skidding and _smoke_allowed
		if not skidding:
			_last[i] = Vector3.INF
			continue
		if _last[i] == Vector3.INF or _last[i].distance_to(at) > 4.0:
			_last[i] = at
			continue
		var along := at - _last[i]
		if along.length() < 0.35:
			continue
		var forward := along.normalized()
		var basis := Basis(forward.cross(Vector3.UP).normalized() * MARK_WIDTH, Vector3.UP, forward * along.length())
		_marks.set_instance_transform(_next, Transform3D(basis, (at + _last[i]) * 0.5))
		_next = (_next + 1) % MARKS
		_marks.visible_instance_count = mini(MARKS, maxi(_marks.visible_instance_count, _next if _next > 0 else MARKS))
		_last[i] = at


func _smoke_emitter() -> CPUParticles3D:
	var smoke := CPUParticles3D.new()
	smoke.mesh = GraphicsDirector.puff(Color(0.85, 0.85, 0.87, 0.3))
	smoke.emitting = false
	# Without this the puffs throw hard dark blobs on the road under a low sun.
	smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	smoke.amount = 30
	smoke.lifetime = 0.9
	smoke.local_coords = false
	smoke.direction = Vector3(0.0, 1.0, 0.4)
	smoke.spread = 35.0
	smoke.initial_velocity_min = 0.6
	smoke.initial_velocity_max = 1.8
	smoke.gravity = Vector3(0.0, 0.5, 0.0)
	smoke.scale_amount_min = 0.6
	smoke.scale_amount_max = 1.0
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, 0.5))
	grow.add_point(Vector2(1.0, 2.0))
	smoke.scale_amount_curve = grow
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 1))
	fade.set_color(1, Color(1, 1, 1, 0))
	smoke.color_ramp = fade
	return smoke

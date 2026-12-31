class_name CrashFeedback
extends Node
## Turns a crash reported by TrafficManager into what the player sees, hears
## and feels: body damage, suspension jolt, a swerve, camera shake and sound.

const SOUNDS: Array[AudioStream] = [
	preload("res://assets/audio/crash/crash_minor.wav"),
	preload("res://assets/audio/crash/crash_medium.wav"),
	preload("res://assets/audio/crash/crash_severe.wav"),
]
const MEDIUM_SEVERITY := 0.25
const SEVERE_SEVERITY := 0.6

@export var traffic_path: NodePath
@export var player_path: NodePath
@export var camera_path: NodePath

var _player: PlayerCar
var _camera: ChaseCamera
var _audio: Array[AudioStreamPlayer] = []
var _next_audio := 0


func _ready() -> void:
	_player = get_node_or_null(player_path) as PlayerCar
	_camera = get_node_or_null(camera_path) as ChaseCamera
	var traffic := get_node_or_null(traffic_path) as TrafficManager
	if _player == null or traffic == null:
		push_warning("CrashFeedback: player or traffic not found.")
		return
	traffic.player_crashed.connect(_on_player_crashed)
	for i in 3:
		var audio := AudioStreamPlayer.new()
		add_child(audio)
		_audio.append(audio)


## contact and push are in PlayerCar space (x + right, y + back).
## contact is normalised to -1..1 over the car's width and length.
func _on_player_crashed(contact: Vector2, push: Vector2, severity: float) -> void:
	_player.apply_crash_deflection(contact, push, severity)
	var visuals := _player.get_visuals()
	if visuals != null:
		# CarVisuals space is turned 180 degrees: +x is left, +z is the front.
		visuals.crash(-contact, Vector3(-push.x, 0.0, -push.y), severity)
	if _camera != null:
		_camera.add_crash_shake(severity)

	var level := 0
	if severity >= SEVERE_SEVERITY:
		level = 2
	elif severity >= MEDIUM_SEVERITY:
		level = 1
	var audio := _audio[_next_audio]
	_next_audio = (_next_audio + 1) % _audio.size()
	audio.stream = SOUNDS[level]
	var gain := clampf(0.45 + severity, 0.0, 1.0) * AudioSettings.get_effects_gain()
	if gain <= 0.001:
		return
	audio.volume_db = linear_to_db(gain)
	audio.pitch_scale = randf_range(0.93, 1.07)
	audio.play()

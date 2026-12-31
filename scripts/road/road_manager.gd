class_name RoadManager
extends Node3D
## Endless straight four-lane highway.
## Builds a fixed number of road segments and moves each one from behind the
## player to the front when the player has passed it. This recycles the same
## nodes and meshes for the whole game, so the cost stays constant.

const LANE_COUNT := 4
const LANE_WIDTH := 3.5
const SHOULDER_WIDTH := 1.0
const ROAD_WIDTH := LANE_COUNT * LANE_WIDTH + 2.0 * SHOULDER_WIDTH  # 16.0 m

## Path to the player car. The road recycles around its Z position.
@export var target_path: NodePath
## Number of segments that exist at the same time.
@export var segment_count: int = 8
## Length of one segment in metres.
@export var segment_length: float = 60.0
## Width of the flat ground around the road in metres.
@export var ground_width: float = 700.0
## How far behind the player a segment can go before it is recycled.
@export var recycle_behind: float = 30.0
## Material of the asphalt (tile covers the road width and 12 m of length).
@export var road_material: Material
## Material of the ground around the road.
@export var ground_material: Material

var _target: Node3D
var _segments: Array[MeshInstance3D] = []
var _road_mesh: PlaneMesh
var _ground_mesh: PlaneMesh


func _ready() -> void:
	_target = get_node_or_null(target_path) as Node3D
	if _target == null:
		push_warning("RoadManager: target not found at %s. The road will not recycle." % str(target_path))

	_road_mesh = PlaneMesh.new()
	_road_mesh.size = Vector2(ROAD_WIDTH, segment_length)
	_road_mesh.material = road_material

	_ground_mesh = PlaneMesh.new()
	_ground_mesh.size = Vector2(ground_width, segment_length)
	_ground_mesh.material = ground_material

	for i in segment_count:
		var segment := MeshInstance3D.new()
		segment.name = "RoadSegment%d" % i
		segment.mesh = _road_mesh
		segment.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		segment.position = Vector3(0.0, 0.0, segment_length * 0.5 - i * segment_length)

		# Ground sits a little lower than the asphalt so it never z-fights.
		var ground := MeshInstance3D.new()
		ground.name = "Ground"
		ground.mesh = _ground_mesh
		ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ground.position = Vector3(0.0, -0.04, 0.0)
		segment.add_child(ground)

		add_child(segment)
		_segments.append(segment)


func _process(_delta: float) -> void:
	if _target == null:
		return
	var player_z := _target.global_position.z
	for segment in _segments:
		# The front edge of the segment (its smallest Z) is behind the player.
		if segment.position.z - segment_length * 0.5 > player_z + recycle_behind:
			segment.position.z -= segment_count * segment_length
		elif segment.position.z + segment_length * 0.5 < player_z - recycle_behind:
			segment.position.z += segment_count * segment_length


## X position of the centre of a lane. Lane 0 is the left lane.
func get_lane_center(lane: int) -> float:
	var clamped := clampi(lane, 0, LANE_COUNT - 1)
	return -ROAD_WIDTH * 0.5 + SHOULDER_WIDTH + LANE_WIDTH * (clamped + 0.5)


## Current Z positions of all segments (used for checks and debugging).
func get_segment_positions() -> PackedFloat32Array:
	var result := PackedFloat32Array()
	for segment in _segments:
		result.append(segment.position.z)
	return result

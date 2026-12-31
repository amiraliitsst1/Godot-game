extends Node3D
## Detailed front and rear lamps of the Dena Plus, built to match the design
## reference photos: black inner housings, satin silver eyebrows, projector and
## faceted reflector bowls, LED running-light strips, and red tail lamps with a
## clear LED panel, dark sweep band and oval LED row.
##
## The imported FBX only holds rough lamp blocks. This class keeps the original
## outer lens shells (so they still fit the body exactly) and builds the inner
## parts as real 3D meshes that follow the lens curve. Only the lamp meshes are
## touched; every other part of the car stays as imported.

const FRONT_ORIGIN := Vector3(0.592, 0.711, 1.999)
const FRONT_U := Vector3(0.7535, 0.0, -0.6574)
const FRONT_N := Vector3(0.6574, 0.0, 0.7535)
const REAR_ORIGIN := Vector3(0.591, 0.876, -1.979)
const REAR_U := Vector3(0.7312, 0.0, 0.6821)
const REAR_N := Vector3(0.6821, 0.0, -0.7312)
const UP := Vector3(0.0, 1.0, 0.0)

## Front lens outline in lamp plane coordinates (u across, v up), +x side.
const FRONT_HULL: Array[Vector2] = [
	Vector2(-0.270, 0.047), Vector2(-0.251, -0.010), Vector2(-0.233, -0.063),
	Vector2(-0.202, -0.092), Vector2(-0.152, -0.088), Vector2(-0.075, -0.081),
	Vector2(-0.021, -0.074), Vector2(0.078, -0.062), Vector2(0.140, -0.053),
	Vector2(0.239, 0.070), Vector2(0.211, 0.077), Vector2(0.137, 0.092),
	Vector2(0.020, 0.079), Vector2(-0.110, 0.065), Vector2(-0.200, 0.054),
]
## Rear lens outline in lamp plane coordinates, +x side.
const REAR_HULL: Array[Vector2] = [
	Vector2(-0.273, -0.122), Vector2(-0.230, -0.118), Vector2(-0.143, -0.113),
	Vector2(-0.054, -0.102), Vector2(0.003, -0.087), Vector2(0.060, -0.064),
	Vector2(0.107, -0.039), Vector2(0.170, 0.008), Vector2(0.220, 0.056),
	Vector2(0.246, 0.090), Vector2(0.266, 0.120), Vector2(0.107, 0.121),
	Vector2(-0.050, 0.120), Vector2(-0.125, 0.118), Vector2(-0.160, 0.104),
	Vector2(-0.178, 0.087), Vector2(-0.190, 0.061), Vector2(-0.205, 0.030),
	Vector2(-0.214, 0.008), Vector2(-0.250, -0.060),
]

class Bucket:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()

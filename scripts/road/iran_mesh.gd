class_name IranMesh
extends RefCounted
## Builds one vertex-coloured mesh from simple solids, so a whole building or
## sign costs a single draw call. Faces are flat shaded.

static var _material: StandardMaterial3D

var _tool := SurfaceTool.new()


func _init() -> void:
	_tool.begin(Mesh.PRIMITIVE_TRIANGLES)


static func material() -> StandardMaterial3D:
	if _material == null:
		_material = StandardMaterial3D.new()
		_material.vertex_color_use_as_albedo = true
		_material.vertex_color_is_srgb = true
		_material.roughness = 0.75
	return _material


## A finished instance of everything added so far.
func instance(view: float = 420.0, shadow: bool = false) -> MeshInstance3D:
	var mesh := _tool.commit()
	mesh.surface_set_material(0, material())
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.visibility_range_end = view
	if not shadow:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


## A triangle that faces "out".
func tri(a: Vector3, b: Vector3, c: Vector3, out: Vector3, color: Color) -> void:
	var normal := (b - a).cross(c - a)
	if normal.length_squared() < 1.0e-10:
		return
	if normal.dot(out) > 0.0:
		var swap := b
		b = c
		c = swap
	normal = normal.normalized()
	if normal.dot(out) < 0.0:
		normal = -normal
	for point in [a, b, c]:
		_tool.set_color(color)
		_tool.set_normal(normal)
		_tool.add_vertex(point)


func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, out: Vector3, color: Color) -> void:
	tri(a, b, c, out, color)
	tri(a, c, d, out, color)


func box(centre: Vector3, size: Vector3, color: Color) -> void:
	var h := size * 0.5
	for axis in 3:
		for direction in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[axis] = direction
			var u := Vector3.ZERO
			u[(axis + 1) % 3] = h[(axis + 1) % 3]
			var v := Vector3.ZERO
			v[(axis + 2) % 3] = h[(axis + 2) % 3]
			var face := centre + n * h[axis]
			quad(face - u - v, face + u - v, face + u + v, face - u + v, n, color)


## A flat polygon in the XY plane facing +Z (convex, any point order around).
func flat(points: PackedVector2Array, z: float, color: Color) -> void:
	for i in range(1, points.size() - 1):
		tri(Vector3(points[0].x, points[0].y, z), Vector3(points[i].x, points[i].y, z),
				Vector3(points[i + 1].x, points[i + 1].y, z), Vector3(0, 0, 1), color)


## Regular polygon (a disc when sides is large) facing +Z.
func disc(centre: Vector2, radius: float, z: float, color: Color, sides: int = 28, turn: float = 0.0) -> void:
	var points := PackedVector2Array()
	for i in sides:
		var a := turn + TAU * i / sides
		points.append(centre + Vector2(cos(a), sin(a)) * radius)
	flat(points, z, color)


## Upright cylinder or cone standing on "base".
func cylinder(base: Vector3, radius: float, height: float, color: Color, sides: int = 10,
		top_radius: float = -1.0) -> void:
	var top := radius if top_radius < 0.0 else top_radius
	var up := Vector3(0, height, 0)
	for i in sides:
		var a := Vector3(cos(TAU * i / sides), 0, sin(TAU * i / sides))
		var b := Vector3(cos(TAU * (i + 1) / sides), 0, sin(TAU * (i + 1) / sides))
		quad(base + a * radius, base + b * radius, base + up + b * top, base + up + a * top, a + b, color)
		tri(base + up, base + up + a * top, base + up + b * top, Vector3.UP, color)


## Half sphere on "base"; a little taller than wide gives an Iranian dome.
func dome(base: Vector3, radius: float, height: float, color: Color, sides: int = 14) -> void:
	var rings := 6
	for r in rings:
		var t0 := PI * 0.5 * r / rings
		var t1 := PI * 0.5 * (r + 1) / rings
		for i in sides:
			var a := Vector3(cos(TAU * i / sides), 0, sin(TAU * i / sides))
			var b := Vector3(cos(TAU * (i + 1) / sides), 0, sin(TAU * (i + 1) / sides))
			var p0 := base + Vector3(0, sin(t0) * height, 0)
			var p1 := base + Vector3(0, sin(t1) * height, 0)
			quad(p0 + a * cos(t0) * radius, p0 + b * cos(t0) * radius,
					p1 + b * cos(t1) * radius, p1 + a * cos(t1) * radius,
					a + b + Vector3(0, 1.2 * t1, 0), color)


## Pointed Persian arch filled with "color", in the plane x = at.x facing side.
func arch(at: Vector3, width: float, height: float, side: float, color: Color) -> void:
	var half := width * 0.5
	var spring := height * 0.62
	var outline: Array[Vector2] = [Vector2(-half, 0), Vector2(half, 0), Vector2(half, spring),
			Vector2(half * 0.72, height * 0.84), Vector2(half * 0.36, height * 0.95), Vector2(0, height),
			Vector2(-half * 0.36, height * 0.95), Vector2(-half * 0.72, height * 0.84), Vector2(-half, spring)]
	for i in range(1, outline.size() - 1):
		tri(at + Vector3(0, outline[0].y, outline[0].x), at + Vector3(0, outline[i].y, outline[i].x),
				at + Vector3(0, outline[i + 1].y, outline[i + 1].x), Vector3(side, 0, 0), color)

extends "res://scripts/car/dena_lights_base.gd"

## State declared here (was in the base class, where it was unused
## and drew GDScript warnings); only this class touches it.
static var _hit_cache: Dictionary = {}  # (u, v, front) -> [point, normal]
var _frame: Dictionary = {}
var _last_normal := Vector3.ZERO
## Mesh and polygon helpers for the Dena Plus lamps.

# ---------------------------------------------------------------- 2D helpers

func _v2(arr: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in arr:
		out.append(p)
	return out


func _shrink(poly: PackedVector2Array, factor: float, center := Vector2.ZERO) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in poly:
		out.append(center + (p - center) * factor)
	return out


func _ellipse(cx: float, cy: float, rx: float, ry: float, segments: int, rot := 0.0) -> PackedVector2Array:
	var out := PackedVector2Array()
	var c := cos(rot)
	var s := sin(rot)
	for i in segments:
		var a := TAU * float(i) / float(segments)
		var x := cos(a) * rx
		var y := sin(a) * ry
		out.append(Vector2(cx + x * c - y * s, cy + x * s + y * c))
	return out


func _rrect(cx: float, cy: float, w: float, h: float, r: float, segs := 3, rot := 0.0) -> PackedVector2Array:
	var out := PackedVector2Array()
	var hw := w * 0.5 - r
	var hh := h * 0.5 - r
	var c := cos(rot)
	var s := sin(rot)
	for corner in [[hw, hh, 0.0], [-hw, hh, 0.5], [-hw, -hh, 1.0], [hw, -hh, 1.5]]:
		for i in segs + 1:
			var a: float = corner[2] * PI + PI * 0.5 * float(i) / float(segs)
			var x: float = corner[0] + cos(a) * r
			var y: float = corner[1] + sin(a) * r
			out.append(Vector2(cx + x * c - y * s, cy + x * s + y * c))
	return out


func _ribbon_poly(path: PackedVector2Array, widths: PackedFloat32Array) -> PackedVector2Array:
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	var n := path.size()
	for i in n:
		var prev := path[maxi(i - 1, 0)]
		var next := path[mini(i + 1, n - 1)]
		var tangent := (next - prev).normalized()
		if tangent == Vector2.ZERO:
			tangent = Vector2(1, 0)
		var normal := Vector2(-tangent.y, tangent.x)
		var half := widths[i] * 0.5
		left.append(path[i] + normal * half)
		right.append(path[i] - normal * half)
	var poly := PackedVector2Array()
	for p in left:
		poly.append(p)
	for i in range(n - 1, -1, -1):
		poly.append(right[i])
	return poly


func _signed_area(poly: PackedVector2Array) -> float:
	var a := 0.0
	for i in poly.size():
		var p := poly[i]
		var q := poly[(i + 1) % poly.size()]
		a += p.x * q.y - q.x * p.y
	return a * 0.5


## Ear-clipping triangulation of a simple polygon. Returns CCW index triples.
func _triangulate(poly: PackedVector2Array) -> PackedInt32Array:
	var out := PackedInt32Array()
	var n := poly.size()
	if n < 3:
		return out
	var ids: Array = []
	if _signed_area(poly) < 0.0:
		for i in range(n - 1, -1, -1):
			ids.append(i)
	else:
		for i in n:
			ids.append(i)
	var guard := 0
	while ids.size() > 3 and guard < n * n + 16:
		guard += 1
		var clipped := false
		for k in ids.size():
			var ia: int = ids[(k - 1 + ids.size()) % ids.size()]
			var ib: int = ids[k]
			var ic: int = ids[(k + 1) % ids.size()]
			var a := poly[ia]
			var b := poly[ib]
			var c := poly[ic]
			if (b - a).cross(c - b) <= 0.0000001:
				continue
			var inside := false
			for j in ids.size():
				var ij: int = ids[j]
				if ij == ia or ij == ib or ij == ic:
					continue
				if _point_in_tri(poly[ij], a, b, c):
					inside = true
					break
			if inside:
				continue
			out.append(ia)
			out.append(ib)
			out.append(ic)
			ids.remove_at(k)
			clipped = true
			break
		if not clipped:
			# Degenerate case: fan the rest.
			for k in range(1, ids.size() - 1):
				out.append(ids[0])
				out.append(ids[k])
				out.append(ids[k + 1])
			ids.clear()
			break
	if ids.size() == 3:
		out.append(ids[0])
		out.append(ids[1])
		out.append(ids[2])
	return out


func _point_in_tri(p: Vector2, a: Vector2, b: Vector2, c: Vector2) -> bool:
	var d1 := (b - a).cross(p - a)
	var d2 := (c - b).cross(p - b)
	var d3 := (a - c).cross(p - c)
	var has_neg := d1 < -0.0000001 or d2 < -0.0000001 or d3 < -0.0000001
	var has_pos := d1 > 0.0000001 or d2 > 0.0000001 or d3 > 0.0000001
	return not (has_neg and has_pos)


# ---------------------------------------------------------------- surface mapping

func _set_frame(origin: Vector3, u: Vector3, n: Vector3, tris: Array, bucket: Dictionary, side: int) -> void:
	# (u, v) counter-clockwise matches Godot's clockwise front face either for
	# the left lamp or for the right lamp, depending on the plane handedness.
	var hand_positive: bool = u.cross(UP).dot(n) > 0.0
	# The area each lens triangle covers in (u, v). A ray along -n can only
	# hit a triangle whose area holds the point, so the others are skipped.
	var areas: Array[Rect2] = []
	for tri in tris:
		var first: Vector3 = tri[0] - origin
		var area := Rect2(first.dot(u), first.y, 0.0, 0.0)
		for k in [1, 2]:
			var corner: Vector3 = tri[k] - origin
			area = area.expand(Vector2(corner.dot(u), corner.y))
		areas.append(area.grow(0.002))
	_frame = {
		"areas": areas, "front": origin == FRONT_ORIGIN,
		"origin": origin, "u": u, "n": n, "tris": tris, "side": side,
		"buckets": bucket, "reverse": hand_positive == (side > 0),
	}


func _ray_tri(o: Vector3, d: Vector3, a: Vector3, b: Vector3, c: Vector3) -> float:
	var e1 := b - a
	var e2 := c - a
	var pv := d.cross(e2)
	var det := e1.dot(pv)
	if absf(det) < 0.00000001:
		return -1.0
	var inv_det := 1.0 / det
	var tv := o - a
	var uu := tv.dot(pv) * inv_det
	if uu < -0.0001 or uu > 1.0001:
		return -1.0
	var qv := tv.cross(e1)
	var vv := d.dot(qv) * inv_det
	if vv < -0.0001 or uu + vv > 1.0001:
		return -1.0
	return e2.dot(qv) * inv_det


## Intersection of the lamp plane with the original lens shell.
func _hit(u: float, v: float) -> Vector3:
	# Both sides and neighbouring triangles ask for the same points.
	var key := Vector3(u, v, 1.0 if _frame.front else 0.0)
	if _hit_cache.has(key):
		var known: Array = _hit_cache[key]
		_last_normal = known[1]
		return known[0]
	var point := _find_hit(u, v)
	_hit_cache[key] = [point, _last_normal]
	return point


func _find_hit(u: float, v: float) -> Vector3:
	var origin: Vector3 = _frame.origin
	var u_axis: Vector3 = _frame.u
	var n_axis: Vector3 = _frame.n
	var base := origin + u_axis * u + UP * v
	var ray_o := base + n_axis * 0.4
	var ray_d := -n_axis
	var best := 1e20
	var best_tri: Array = []
	_last_normal = n_axis
	var areas: Array[Rect2] = _frame.areas
	var tris: Array = _frame.tris
	var at := Vector2(u, v)
	for i in tris.size():
		if not areas[i].has_point(at):
			continue
		var tri: Array = tris[i]
		var t := _ray_tri(ray_o, ray_d, tri[0], tri[1], tri[2])
		if t > 0.0 and t < best:
			best = t
			best_tri = tri
	if best < 1e19:
		_last_normal = _tri_normal(best_tri, n_axis)
		return ray_o + ray_d * best
	# Near the rounded edge the lamp plane can slip just past the lens
	# silhouette. Snap to the closest point of the lens instead of falling
	# back to the flat plane, so parts stay on the curved shell.
	var closest := base
	var closest_d := 1e20
	var closest_tri: Array = []
	for tri in _frame.tris:
		var q := _closest_on_tri(base, tri[0], tri[1], tri[2])
		var dd := q.distance_squared_to(base)
		if dd < closest_d:
			closest_d = dd
			closest = q
			closest_tri = tri
	if not closest_tri.is_empty():
		_last_normal = _tri_normal(closest_tri, n_axis)
	return closest


func _tri_normal(tri: Array, outward: Vector3) -> Vector3:
	var nrm: Vector3 = (tri[1] - tri[0]).cross(tri[2] - tri[0])
	if nrm.length_squared() < 1e-12:
		return outward
	nrm = nrm.normalized()
	return nrm if nrm.dot(outward) >= 0.0 else -nrm


func _closest_on_tri(p: Vector3, a: Vector3, b: Vector3, c: Vector3) -> Vector3:
	var ab := b - a
	var ac := c - a
	var ap := p - a
	var d1 := ab.dot(ap)
	var d2 := ac.dot(ap)
	if d1 <= 0.0 and d2 <= 0.0:
		return a
	var bp := p - b
	var d3 := ab.dot(bp)
	var d4 := ac.dot(bp)
	if d3 >= 0.0 and d4 <= d3:
		return b
	var vc := d1 * d4 - d3 * d2
	if vc <= 0.0 and d1 >= 0.0 and d3 <= 0.0:
		return a + ab * (d1 / (d1 - d3))
	var cp := p - c
	var d5 := ab.dot(cp)
	var d6 := ac.dot(cp)
	if d6 >= 0.0 and d5 <= d6:
		return c
	var vb := d5 * d2 - d1 * d6
	if vb <= 0.0 and d2 >= 0.0 and d6 <= 0.0:
		return a + ac * (d2 / (d2 - d6))
	var va := d3 * d6 - d5 * d4
	if va <= 0.0 and (d4 - d3) >= 0.0 and (d5 - d6) >= 0.0:
		return b + (c - b) * ((d4 - d3) / ((d4 - d3) + (d5 - d6)))
	var denom := 1.0 / (va + vb + vc)
	return a + ab * (vb * denom) + ac * (vc * denom)


## Maps lamp plane point (u, v) to car space, depth metres behind the lens
## (negative depth is in front of the lens).
func _p(u: float, v: float, depth: float) -> Vector3:
	# Offset along the local lens normal, not the lamp plane normal, so parts
	# never slide sideways over the curved outer corner of the lens.
	var surface := _hit(u, v)
	var p := surface - _last_normal * depth
	if int(_frame.side) < 0:
		p.x = -p.x
	return p


func _bucket(name: String, buckets: Dictionary) -> Bucket:
	if not buckets.has(name):
		buckets[name] = Bucket.new()
	return buckets[name]


func _add_tri(buckets: Dictionary, mat: String, a: Vector2, b: Vector2, c: Vector2, da: float, db: float, dc: float) -> void:
	var p0 := _p(a.x, a.y, da)
	var p1 := _p(b.x, b.y, db)
	var p2 := _p(c.x, c.y, dc)
	# (u, v) triangles are counter-clockwise, which is the front face in Godot.
	# Mirroring the right lamp flips the order, so it is reversed back.
	var normal: Vector3 = _frame.n
	if int(_frame.side) < 0:
		normal.x = -normal.x
	var bk := _bucket(mat, buckets)
	if bool(_frame.reverse):
		bk.verts.append(p0)
		bk.verts.append(p2)
		bk.verts.append(p1)
	else:
		bk.verts.append(p0)
		bk.verts.append(p1)
		bk.verts.append(p2)
	bk.normals.append(normal)
	bk.normals.append(normal)
	bk.normals.append(normal)


func _add_poly(buckets: Dictionary, mat: String, poly: PackedVector2Array, depth: float) -> void:
	var idx := _triangulate(poly)
	var i := 0
	while i + 2 < idx.size():
		_add_tri(buckets, mat, poly[idx[i]], poly[idx[i + 1]], poly[idx[i + 2]], depth, depth, depth)
		i += 3


func _add_poly_rot(buckets: Dictionary, mat: String, poly: PackedVector2Array, cx: float, cy: float, rot: float, depth: float) -> void:
	if rot == 0.0:
		_add_poly(buckets, mat, poly, depth)
		return
	var rotated := PackedVector2Array()
	var c := cos(rot)
	var s := sin(rot)
	for p in poly:
		var x := p.x - cx
		var y := p.y - cy
		rotated.append(Vector2(cx + x * c - y * s, cy + x * s + y * c))
	_add_poly(buckets, mat, rotated, depth)


func _add_circle(buckets: Dictionary, mat: String, cx: float, cy: float, rx: float, ry: float, depth: float, segments := 24) -> void:
	_add_poly(buckets, mat, _ellipse(cx, cy, rx, ry, segments), depth)


func _add_ring(buckets: Dictionary, mat: String, cx: float, cy: float, r_in: float, r_out: float, depth: float, segments := 28) -> void:
	var inner := _ellipse(cx, cy, r_in, r_in, segments)
	var outer := _ellipse(cx, cy, r_out, r_out, segments)
	for i in segments:
		var j := (i + 1) % segments
		_add_tri(buckets, mat, outer[i], outer[j], inner[j], depth, depth, depth)
		_add_tri(buckets, mat, outer[i], inner[j], inner[i], depth, depth, depth)


func _add_band(buckets: Dictionary, mat: String, path: PackedVector2Array, widths: PackedFloat32Array, depth: float) -> void:
	# Strip of quads along the centre line. Unlike ear clipping this never
	# breaks into slivers when the band turns tightly around a corner.
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	var n := path.size()
	for i in n:
		var prev := path[maxi(i - 1, 0)]
		var next := path[mini(i + 1, n - 1)]
		var tangent := (next - prev).normalized()
		if tangent == Vector2.ZERO:
			tangent = Vector2(1, 0)
		var normal := Vector2(-tangent.y, tangent.x)
		var half := widths[i] * 0.5
		left.append(path[i] + normal * half)
		right.append(path[i] - normal * half)
	for i in n - 1:
		_add_tri(buckets, mat, left[i], right[i], right[i + 1], depth, depth, depth)
		_add_tri(buckets, mat, left[i], right[i + 1], left[i + 1], depth, depth, depth)


## Ring between two scaled copies of a closed outline.
func _add_outline_ring(buckets: Dictionary, mat: String, poly: PackedVector2Array, scale_outer: float, scale_inner: float, depth: float) -> void:
	var outer := _shrink(poly, scale_outer)
	var inner := _shrink(poly, scale_inner)
	var n := poly.size()
	for i in n:
		var j := (i + 1) % n
		_add_tri(buckets, mat, outer[i], inner[i], inner[j], depth, depth, depth)
		_add_tri(buckets, mat, outer[i], inner[j], outer[j], depth, depth, depth)


## Shallow convex dome with smooth normals (projector lens, bulbs).
func _add_dome(buckets: Dictionary, mat: String, cx: float, cy: float, rx: float, ry: float, depth_rim: float, bulge: float, rings := 5, segments := 24) -> void:
	var bk := _bucket(mat, buckets)
	var n_axis: Vector3 = _frame.n
	var u_axis: Vector3 = _frame.u
	var side: int = int(_frame.side)
	# Grid of rings from centre (ring 0) to rim (ring = rings).
	var grid: Array = []
	for r in rings + 1:
		var t := float(r) / float(rings)
		var row: Array = []
		var dep := depth_rim - bulge * (1.0 - t * t)
		for s in segments:
			var a := TAU * float(s) / float(segments)
			var du := cos(a) * rx * t
			var dv := sin(a) * ry * t
			var p := _p(cx + du, cy + dv, dep)
			var radial := (u_axis * (cos(a) * rx) + UP * (sin(a) * ry)).normalized()
			var slope := (2.0 * bulge * t / maxf((rx + ry) * 0.5, 0.0001))
			var nrm := (n_axis + radial * slope)
			if side < 0:
				nrm.x = -nrm.x
			row.append([p, nrm.normalized()])
		grid.append(row)
	for r in rings:
		for s in segments:
			var s2 := (s + 1) % segments
			var a: Array = grid[r][s]
			var b: Array = grid[r][s2]
			var c: Array = grid[r + 1][s2]
			var d: Array = grid[r + 1][s]
			# centre ring degenerates, but keep triangles simple
			if r == 0:
				_smooth_tri(bk, side, a, b, d)
			else:
				_smooth_tri(bk, side, a, b, c)
				_smooth_tri(bk, side, a, c, d)


func _smooth_tri(bk: Bucket, side: int, a: Array, b: Array, c: Array) -> void:
	var p0: Vector3 = a[0]
	var p1: Vector3 = b[0]
	var p2: Vector3 = c[0]
	var out_n: Vector3 = _frame.n
	if side < 0:
		out_n.x = -out_n.x
	if (p1 - p0).cross(p2 - p0).dot(out_n) > 0.0:
		bk.verts.append(p0); bk.verts.append(p2); bk.verts.append(p1)
		bk.normals.append(a[1]); bk.normals.append(c[1]); bk.normals.append(b[1])
	else:
		bk.verts.append(p0); bk.verts.append(p1); bk.verts.append(p2)
		bk.normals.append(a[1]); bk.normals.append(b[1]); bk.normals.append(c[1])


func _add_faceted_bowl(buckets: Dictionary, mat: String, cx: float, cy: float, rx: float, ry: float, depth_rim: float, bulge: float, rings := 3, segments := 10) -> void:
	var bk := _bucket(mat, buckets)
	var n_axis: Vector3 = _frame.n
	var side: int = int(_frame.side)
	var grid: Array = []
	for r in rings + 1:
		var t := float(r) / float(rings)
		var row: Array = []
		for s in segments:
			var a := TAU * (float(s) + 0.5 * float(r % 2)) / float(segments)
			# flatten the ellipse a little into a rounded trapezoid bowl
			var ex := cos(a) * rx * t
			var ey := sin(a) * ry * t
			var dep := depth_rim - bulge * (1.0 - t * t)
			row.append(_p(cx + ex, cy + ey, dep))
		grid.append(row)
	for r in rings:
		for s in segments:
			var s2 := (s + 1) % segments
			var p0: Vector3 = grid[r][s]
			var p1: Vector3 = grid[r][s2]
			var p2: Vector3 = grid[r + 1][s2]
			var p3: Vector3 = grid[r + 1][s]
			if r == 0:
				_flat_tri(bk, side, p0, p1, p3)
			else:
				_flat_tri(bk, side, p0, p1, p2)
				_flat_tri(bk, side, p0, p2, p3)


func _flat_tri(bk: Bucket, side: int, p0: Vector3, p1: Vector3, p2: Vector3) -> void:
	# Orientation: use the geometric normal to keep facets lit from outside.
	var nrm := (p1 - p0).cross(p2 - p0)
	if nrm.length_squared() < 1e-12:
		return
	nrm = nrm.normalized()
	var out_n: Vector3 = _frame.n
	if side < 0:
		out_n.x = -out_n.x
	if nrm.dot(out_n) > 0.0:
		bk.verts.append(p0); bk.verts.append(p2); bk.verts.append(p1)
	else:
		bk.verts.append(p0); bk.verts.append(p1); bk.verts.append(p2)
		nrm = -nrm
	bk.normals.append(nrm); bk.normals.append(nrm); bk.normals.append(nrm)


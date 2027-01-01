class_name Scenery
extends Node3D
## Terrain with hills and side mountains, far mountain ridge, grass and bushes.
## The road stays flat: the ground only rises well away from it. A fixed number
## of chunks is built once and moved ahead of the player, like the road.

const TERRAIN_SHADER := preload("res://shaders/terrain.gdshader")
const FOLIAGE_SHADER := preload("res://shaders/foliage.gdshader")
const SAND := preload("res://assets/textures/road/ground_sand.png")
const CHUNK := 120.0
const CHUNKS := 7
const PERIOD := CHUNK * CHUNKS
const ROWS := 20
## Columns of one side, metres from the middle of the road.
const COLUMNS: Array[float] = [8.0, 9.5, 11.0, 13.0, 16.0, 20.0, 25.0, 31.0, 38.0, 47.0, 58.0,
		72.0, 90.0, 112.0, 140.0, 175.0, 220.0, 280.0, 350.0]
## Render layer captured by the reflection probe.
const REFLECTED_LAYER := 4
## Instances per chunk for every quality.
const GRASS: Array[int] = [0, 500, 1300]
const BUSHES: Array[int] = [14, 40, 80]

var _noise := FastNoiseLite.new()
var _chunks: Array[Node3D] = []
var _grass: Array[MultiMeshInstance3D] = []
var _bushes: Array[MultiMeshInstance3D] = []
var _pines: Array[MultiMeshInstance3D] = []
var _ridge: MeshInstance3D
var _ridge_material: StandardMaterial3D
var _quality := -1


func _ready() -> void:
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.seed = 1404
	_noise.frequency = 1.0
	var material := _terrain_material()
	for i in CHUNKS:
		var chunk := Node3D.new()
		chunk.name = "Chunk%d" % i
		# Two chunks start behind the player.
		chunk.position.z = CHUNK * (2 - i)
		add_child(chunk)
		var ground := MeshInstance3D.new()
		ground.name = "Terrain"
		ground.mesh = _terrain_mesh(chunk.position.z, material)
		ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ground.layers = 1 | REFLECTED_LAYER
		chunk.add_child(ground)
		_chunks.append(chunk)
	_ridge = _mountain_ridge()
	add_child(_ridge)


## Grass and bushes are rebuilt only when the quality changes.
func set_quality(quality: int) -> void:
	if quality == _quality:
		return
	_quality = quality
	for node in _grass + _bushes + _pines:
		node.get_parent().remove_child(node)
		node.queue_free()
	_grass.clear()
	_bushes.clear()
	_pines.clear()
	var tuft := _cards(3, 0.9, 0.55, _foliage_material(_blade_texture(), 0.07))
	var bush := _cards(4, 1.9, 1.25, _foliage_material(_leaf_texture(), 0.03))
	for i in CHUNKS:
		if GRASS[quality] > 0:
			_grass.append(_scatter(_chunks[i], i, "Grass", tuft, GRASS[quality], 9.4, 42.0,
					Color(0.30, 0.52, 0.20), Color(0.48, 0.62, 0.26), 150.0 if quality == 1 else 200.0))
		var bushes := _scatter(_chunks[i], i + 100, "Bushes", bush, BUSHES[quality], 11.0, 75.0,
				Color(0.16, 0.36, 0.15), Color(0.30, 0.48, 0.20), 330.0)
		if quality == GraphicsSettings.HIGH:
			bushes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		_bushes.append(bushes)
		_pines.append(_pine_rows(_chunks[i], i, quality))


## Moves chunks that fell far behind to the front.
func follow(player_z: float, camera_z: float) -> void:
	for chunk in _chunks:
		while chunk.position.z - CHUNK * 0.5 > player_z + CHUNK * 1.5:
			chunk.position.z -= PERIOD
		while chunk.position.z + CHUNK * 0.5 < player_z - PERIOD + CHUNK * 2.0:
			chunk.position.z += PERIOD
	_ridge.position.z = camera_z


## Ground height; repeats every PERIOD metres along the road.
func height(x: float, z: float) -> float:
	var away := absf(x) - 34.0
	if away <= 0.0:
		return -0.05
	var angle := TAU * z / PERIOD
	var around := PERIOD / TAU
	var cz := cos(angle) * around
	var sz := sin(angle) * around
	var hills := _noise.get_noise_3d(x / 45.0, cz / 45.0, sz / 45.0) * 0.5 + 0.5
	var peaks := 1.0 - absf(_noise.get_noise_3d(x / 80.0 + 31.0, cz / 80.0, sz / 80.0))
	return -0.05 + smoothstep(0.0, 36.0, away) * hills * hills * 7.0 \
			+ smoothstep(45.0, 210.0, away) * pow(peaks, 3.0) * 48.0


func _terrain_material() -> ShaderMaterial:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.03
	noise.fractal_octaves = 4
	var texture := NoiseTexture2D.new()
	texture.width = 256
	texture.height = 256
	texture.seamless = true
	texture.noise = noise
	var material := ShaderMaterial.new()
	material.shader = TERRAIN_SHADER
	material.set_shader_parameter("sand", SAND)
	material.set_shader_parameter("variation", texture)
	return material


func _terrain_mesh(origin_z: float, material: Material) -> ArrayMesh:
	var xs: Array[float] = []
	for i in range(COLUMNS.size() - 1, -1, -1):
		xs.append(-COLUMNS[i])
	xs.append(0.0)
	xs.append_array(COLUMNS)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row in ROWS + 1:
		var z := -CHUNK * 0.5 + CHUNK * row / ROWS
		for x in xs:
			var h := height(x, origin_z + z)
			var dx := height(x + 1.5, origin_z + z) - height(x - 1.5, origin_z + z)
			var dz := height(x, origin_z + z + 1.5) - height(x, origin_z + z - 1.5)
			tool.set_normal(Vector3(-dx, 3.0, -dz).normalized())
			tool.add_vertex(Vector3(x, h, z))
	var width := xs.size()
	for row in ROWS:
		for column in width - 1:
			var a := row * width + column
			var b := a + width
			for index in [a, a + 1, b, a + 1, b + 1, b]:
				tool.add_index(index)
	var mesh := tool.commit()
	mesh.surface_set_material(0, material)
	return mesh


## A ring of hazy peaks far away, so the road ends below mountains.
func _mountain_ridge() -> MeshInstance3D:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steps := 200
	var layers := [[485.0, 34.0, 62.0, Color(0.50, 0.57, 0.72)],
			[462.0, 18.0, 42.0, Color(0.46, 0.49, 0.58)],
			[440.0, 6.0, 26.0, Color(0.40, 0.41, 0.47)]]
	for l in layers.size():
		var radius: float = layers[l][0]
		for i in steps:
			var points: Array[Vector3] = []
			var tops: Array[float] = []
			for end in 2:
				var a := TAU * (i + end) / steps
				var n := _noise.get_noise_3d(cos(a) * 5.0 + l * 9.0, sin(a) * 5.0, 0.0)
				var fine := _noise.get_noise_3d(cos(a) * 17.0, sin(a) * 17.0 + l * 7.0, 3.0)
				tops.append(float(layers[l][1]) + float(layers[l][2]) * pow(clampf(0.5 + n * 0.75 + fine * 0.18, 0.0, 1.0), 1.35))
				points.append(Vector3(sin(a) * radius, -4.0, cos(a) * radius))
			var haze := Color(0.72, 0.8, 0.9)
			var rock: Color = layers[l][3]
			var t0 := points[0] + Vector3(0, tops[0] + 4.0, 0)
			var t1 := points[1] + Vector3(0, tops[1] + 4.0, 0)
			for vertex in [[points[0], haze], [t0, rock], [points[1], haze], [points[1], haze], [t0, rock], [t1, rock]]:
				tool.set_color(vertex[1])
				tool.add_vertex(vertex[0])
	var material := StandardMaterial3D.new()
	_ridge_material = material
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.disable_fog = true
	var mesh := tool.commit()
	mesh.surface_set_material(0, material)
	var node := MeshInstance3D.new()
	node.name = "MountainRidge"
	node.mesh = mesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.layers = 1 | REFLECTED_LAYER
	return node



## Dense pine rows along both sides of the highway, like the reference
## gameplay: two staggered rows per side, one shared low-poly mesh and one
## MultiMesh per chunk, so the whole forest costs a single draw per chunk.
func _pine_rows(chunk: Node3D, seed_value: int, quality: int) -> MultiMeshInstance3D:
	var random := RandomNumberGenerator.new()
	random.seed = 31000 + seed_value
	var spots: Array[Vector3] = []
	var step := 17.0 if quality == 0 else 13.0
	for side in [-1.0, 1.0]:
		for row in 2:
			var x: float = side * (14.5 + row * 6.0)
			var z := -CHUNK * 0.5 + row * step * 0.5 + (step * 0.25 if side > 0.0 else 0.0)
			while z < CHUNK * 0.5:
				spots.append(Vector3(x + random.randf_range(-0.8, 0.8), 0.0,
						z + random.randf_range(-1.6, 1.6)))
				z += step
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = true
	multi.mesh = _pine_mesh()
	multi.instance_count = spots.size()
	for i in spots.size():
		var at := spots[i]
		var size := random.randf_range(0.62, 0.98)
		var basis := Basis(Vector3.UP, random.randf() * TAU).scaled(
				Vector3(size, size * random.randf_range(0.9, 1.25), size))
		multi.set_instance_transform(i, Transform3D(basis,
				Vector3(at.x, height(at.x, chunk.position.z + at.z) - 0.05, at.z)))
		multi.set_instance_color(i, Color(0.75, 0.85, 0.75).lerp(Color(1.1, 1.15, 0.95), random.randf()))
	var node := MultiMeshInstance3D.new()
	node.name = "PineRows"
	node.multimesh = multi
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if quality == GraphicsSettings.HIGH else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_range_end = 420.0
	chunk.add_child(node)
	return node


## One pine: short trunk and three stacked cones, vertex-coloured.
func _pine_mesh() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var trunk := Color(0.32, 0.22, 0.14)
	var leaf := Color(0.10, 0.30, 0.14)
	_cone(tool, 0.16, 0.13, 0.0, 1.3, trunk, 6)
	_cone(tool, 1.55, 0.95, 1.0, 3.0, leaf, 8)
	_cone(tool, 1.15, 0.62, 2.6, 4.6, leaf.lightened(0.08), 8)
	_cone(tool, 0.72, 0.02, 4.1, 6.2, leaf.lightened(0.16), 8)
	tool.generate_normals()
	var mesh := tool.commit()
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.roughness = 0.95
	mesh.surface_set_material(0, material)
	return mesh


func _cone(tool: SurfaceTool, radius_bottom: float, radius_top: float,
		y_bottom: float, y_top: float, color: Color, sides: int) -> void:
	for i in sides:
		var a0 := TAU * i / sides
		var a1 := TAU * (i + 1) / sides
		var b0 := Vector3(cos(a0) * radius_bottom, y_bottom, sin(a0) * radius_bottom)
		var b1 := Vector3(cos(a1) * radius_bottom, y_bottom, sin(a1) * radius_bottom)
		var t0 := Vector3(cos(a0) * radius_top, y_top, sin(a0) * radius_top)
		var t1 := Vector3(cos(a1) * radius_top, y_top, sin(a1) * radius_top)
		for vertex in [b0, b1, t1, b0, t1, t0]:
			tool.set_color(color)
			tool.add_vertex(vertex)


func _scatter(chunk: Node3D, seed_value: int, node_name: String, mesh: Mesh, count: int,
		nearest: float, farthest: float, color_a: Color, color_b: Color, view: float) -> MultiMeshInstance3D:
	var random := RandomNumberGenerator.new()
	random.seed = 7000 + seed_value
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = true
	multi.mesh = mesh
	multi.instance_count = count
	for i in count:
		# More of them near the road, where they can be seen.
		var away := nearest + (farthest - nearest) * pow(random.randf(), 1.6)
		var x := away * (1.0 if random.randf() < 0.5 else -1.0)
		var z := random.randf_range(-CHUNK * 0.5, CHUNK * 0.5)
		var size := random.randf_range(0.6, 1.35)
		var basis := Basis(Vector3.UP, random.randf() * TAU).scaled(Vector3(size, size * random.randf_range(0.8, 1.2), size))
		multi.set_instance_transform(i, Transform3D(basis, Vector3(x, height(x, chunk.position.z + z) - 0.04, z)))
		multi.set_instance_color(i, color_a.lerp(color_b, random.randf()))
	var node := MultiMeshInstance3D.new()
	node.name = node_name
	node.multimesh = multi
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_range_end = view
	chunk.add_child(node)
	return node


## Crossed upright cards with their feet on the ground.
func _cards(count: int, width: float, tall: float, material: Material) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in count:
		var side := Vector3(cos(PI * i / count), 0.0, sin(PI * i / count)) * width * 0.5
		var corners := [[-side, Vector2(0, 1)], [-side + Vector3(0, tall, 0), Vector2(0, 0)],
				[side + Vector3(0, tall, 0), Vector2(1, 0)], [side, Vector2(1, 1)]]
		for index in [0, 1, 2, 0, 2, 3]:
			tool.set_uv(corners[index][1])
			tool.set_normal(Vector3.UP)
			tool.add_vertex(corners[index][0])
	var mesh := tool.commit()
	mesh.surface_set_material(0, material)
	return mesh


func _foliage_material(texture: Texture2D, sway: float) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = FOLIAGE_SHADER
	material.set_shader_parameter("leaves", texture)
	material.set_shader_parameter("sway", sway)
	return material


func _blade_texture() -> Texture2D:
	var image := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	image.fill(Color(0.8, 0.8, 0.8, 0.0))
	var random := RandomNumberGenerator.new()
	random.seed = 11
	for blade in 26:
		var x := random.randf_range(12.0, 52.0)
		var lean := random.randf_range(-16.0, 16.0)
		var tall := random.randf_range(30.0, 62.0)
		var shade := random.randf_range(0.65, 1.0)
		for step in int(tall):
			var t := step / tall
			var px := int(x + lean * t * t)
			for wide in (3 if t < 0.45 else (2 if t < 0.8 else 1)):
				image.set_pixel(clampi(px + wide, 0, 63), 63 - step, Color(shade, shade, shade, 1.0))
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


func _leaf_texture() -> Texture2D:
	var image := Image.create(128, 128, false, Image.FORMAT_RGBA8)
	image.fill(Color(0.7, 0.7, 0.7, 0.0))
	var random := RandomNumberGenerator.new()
	random.seed = 23
	for leaf in 420:
		var angle := random.randf() * TAU
		var away := sqrt(random.randf())
		var centre := Vector2(64.0 + cos(angle) * away * 56.0, 76.0 + sin(angle) * away * 46.0)
		var shade := random.randf_range(0.5, 1.0) * lerpf(1.1, 0.75, centre.y / 128.0)
		var radius := random.randi_range(3, 6)
		for dy in range(-radius, radius + 1):
			for dx in range(-radius, radius + 1):
				if dx * dx + dy * dy * 3 > radius * radius:
					continue
				var px := int(centre.x) + dx
				var py := int(centre.y) + dy
				if px >= 0 and px < 128 and py >= 0 and py < 128:
					image.set_pixel(px, py, Color(shade, shade, shade, 1.0))
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


## Tints the far ridge for the time of day, so the peaks sit in the same
## light as the sky instead of staying pale blue at night.
func set_ridge_tint(tint: Color) -> void:
	if _ridge_material != null:
		_ridge_material.albedo_color = tint

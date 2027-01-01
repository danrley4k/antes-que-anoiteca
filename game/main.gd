extends Node3D
# Trecho de teste: mata brasileira com um riacho, câmera atrás do personagem.

const HALF := 100.0
const CHUNK := 25.0

var rng := RandomNumberGenerator.new()
var noise := FastNoiseLite.new()
var player: Node3D
var legs: Array[Node3D] = []
var arms: Array[Node3D] = []
var knees: Array[Node3D] = []
var elbows: Array[Node3D] = []
var body: Node3D
var cam: Camera3D
var yaw := PI
var pitch := -0.16
var walk_t := 0.0
var move_id := -1
var look_id := -1
var move_from := Vector2.ZERO
var move_vec := Vector2.ZERO
var stick: Control
var info: Label
var buckets := {}

func stream_x(z: float) -> float:
	return sin(z * 0.045) * 12.0 + sin(z * 0.11) * 3.0

func height(x: float, z: float) -> float:
	var d: float = abs(x - stream_x(z))
	var h: float = noise.get_noise_2d(x, z) * 2.4 + smoothstep(6.0, 20.0, d) * 1.6
	# paredões de montanha dos dois lados do vale
	var e := d + noise.get_noise_2d(x * 2.5, z * 2.5) * 6.0
	h += smoothstep(21.0, 27.0, e) * (11.0 + noise.get_noise_2d(x * 0.8 + 40.0, z * 0.8) * 10.0)
	h += smoothstep(31.0, 40.0, e) * (7.0 + noise.get_noise_2d(x * 1.5, z * 1.5 + 70.0) * 9.0)
	h = lerp(-0.6, h, smoothstep(1.6, 6.0, d))
	# praia: o vale desce até o mar
	var praia: float = lerp(0.45, -2.5, smoothstep(-92.0, -112.0, z)) + noise.get_noise_2d(x * 3.0, z * 3.0) * 0.15
	var abre: float = smoothstep(-74.0, -92.0, z) * (1.0 - smoothstep(23.0, 32.0, e))
	h = lerp(h, praia, abre)
	h = lerp(h, -3.0, smoothstep(-104.0, -118.0, z))
	# do outro lado, a serra fecha o vale
	return h + smoothstep(86.0, 104.0, z) * (20.0 + noise.get_noise_2d(x * 2.0, z) * 9.0)

func _beach(z: float, x: float, from: float) -> bool:
	return z < from and height(x, z) < 3.0

func _ready() -> void:
	rng.seed = 7
	noise.seed = 11
	noise.frequency = 0.035
	_sky()
	_ground()
	_water()
	_sea()
	_forest()
	_player()
	cam = Camera3D.new()
	cam.fov = 66
	cam.far = 220
	add_child(cam)
	_hud()
	_camera(1.0)

func _sky() -> void:
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.25, 0.52, 0.8)
	sky_mat.sky_horizon_color = Color(0.72, 0.85, 0.82)
	sky_mat.ground_horizon_color = Color(0.4, 0.55, 0.45)
	var n := FastNoiseLite.new()
	n.seed = 5
	n.frequency = 0.012
	n.fractal_octaves = 5
	var img := Image.create(512, 256, false, Image.FORMAT_RGBA8)
	for y in 256:
		for x in 512:
			var a := TAU * x / 512.0
			var v := n.get_noise_3d(cos(a) * 82.0, y * 2.2, sin(a) * 82.0)
			var c: float = smoothstep(0.02, 0.4, v) * smoothstep(256.0, 150.0, float(y))
			img.set_pixel(x, y, Color(c, c, c * 0.95, c))
	sky_mat.sky_cover = ImageTexture.create_from_image(img)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.48, 0.56, 0.62)
	env.ambient_light_energy = 0.68
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.04
	env.adjustment_contrast = 1.02
	env.glow_enabled = true
	env.glow_intensity = 0.75
	env.glow_bloom = 0.1
	env.fog_enabled = true
	env.fog_light_color = Color(0.38, 0.58, 0.7)
	env.fog_density = 0.01
	env.fog_sky_affect = 0.25
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52, 35, 0)
	sun.light_color = Color(1.0, 0.93, 0.8)
	sun.light_energy = 1.5
	sun.shadow_enabled = true
	sun.shadow_blur = 2.2
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 45.0
	add_child(sun)

func _noise_tex(size: int, freq: float, dark: Color, light: Color, stretch := 1.0) -> ImageTexture:
	var n := FastNoiseLite.new()
	n.seed = int(freq * 1000)
	n.frequency = freq
	n.fractal_octaves = 4
	var img := Image.create(size, size, false, Image.FORMAT_RGB8)
	for y in size:
		for x in size:
			var v: float = clamp(n.get_noise_2d(x * stretch, y) * 0.9 + 0.5, 0.0, 1.0)
			img.set_pixel(x, y, dark.lerp(light, v))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

# mapa de relevo feito de ruído
func _relief(freq: float, strength: float) -> ImageTexture:
	var n := FastNoiseLite.new()
	n.seed = 23
	n.frequency = freq
	var img := n.get_seamless_image(256, 256)
	img.convert(Image.FORMAT_RGBA8)
	img.bump_map_to_normal_map(strength)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

func _leaf_tex(count: int, length: float, colors: Array) -> ImageTexture:
	var s := 128
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.16, 0.34, 0.1, 0.0))
	for i in count:
		var a := rng.randf() * TAU
		var r := sqrt(rng.randf()) * (s * 0.5 - length)
		var c := Vector2(s / 2.0, s / 2.0) + Vector2(cos(a), sin(a)) * r
		var dir := Vector2.from_angle(rng.randf() * TAU)
		var col: Color = colors[rng.randi() % colors.size()]
		for py in range(int(c.y - length), int(c.y + length)):
			for px in range(int(c.x - length), int(c.x + length)):
				if px < 0 or py < 0 or px >= s or py >= s:
					continue
				var d := Vector2(px, py) - c
				var u := d.dot(dir) / length
				var v := d.dot(dir.orthogonal()) / (length * 0.45)
				if u * u + v * v / max(0.15, 1.0 - u * 0.6) <= 1.0:
					var shade := 1.35 if abs(v) < 0.09 else (0.8 if v < 0.0 else 1.05) + u * 0.25
					img.set_pixel(px, py, Color(col.r * shade, col.g * shade, col.b * shade, 1.0))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

func _mat(color: Color, rough := 0.95, tex: Texture2D = null, uv := Vector3.ONE) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.albedo_texture = tex
	m.uv1_scale = uv
	return m

func _leaf_mat(tex: Texture2D, tint := Color.WHITE, sway := 0.12) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://game/leaf.gdshader")
	m.set_shader_parameter("tex", tex)
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("sway", sway)
	return m

func _ground() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var step := 1.25
	var n := int((HALF + 20.0) * 2.0 / step)
	var start := -HALF - 20.0
	for j in n + 1:
		for i in n + 1:
			var x := start + i * step
			var z := start + j * step
			var d: float = abs(x - stream_x(z))
			var grass := Color(0.36, 0.55, 0.16).lerp(Color(0.24, 0.36, 0.11), clamp(noise.get_noise_2d(x * 3.0, z * 3.0) * 2.0 + 0.5, 0.0, 1.0))
			var soil := Color(0.4, 0.29, 0.17)
			var col := grass.lerp(soil, clamp(noise.get_noise_2d(x * 2.0 + 90.0, z * 2.0) * 3.0, 0.0, 0.8))
			col = Color(0.72, 0.62, 0.41).lerp(col, smoothstep(2.2, 4.8, d))
			var slope: float = abs(height(x + 0.8, z) - height(x - 0.8, z)) + abs(height(x, z + 0.8) - height(x, z - 0.8))
			var band := 0.5 + 0.5 * sin(height(x, z) * 1.9 + noise.get_noise_2d(x * 4.0, z * 4.0) * 5.0)
			col = col.lerp(Color(0.24, 0.29, 0.31).lerp(Color(0.46, 0.47, 0.41), band), smoothstep(0.9, 2.2, slope))
			col.a = clamp(smoothstep(5.0, 2.6, d), 0.0, 1.0)
			var areia: float = smoothstep(-76.0, -86.0, z) * (1.0 - smoothstep(0.9, 2.2, slope))
			var molhado := col.a
			col = col.lerp(Color(0.86, 0.74, 0.5), areia)
			col.a = max(molhado, smoothstep(-95.0, -99.0, z))
			st.set_color(col)
			st.set_uv(Vector2(x, z) * 0.22)
			st.add_vertex(Vector3(x, height(x, z), z))
	for j in n:
		for i in n:
			var a := j * (n + 1) + i
			for v in [a, a + 1, a + n + 1, a + 1, a + n + 2, a + n + 1]:
				st.add_index(v)
	st.generate_normals()
	st.generate_tangents()
	var m := ShaderMaterial.new()
	m.shader = load("res://game/ground.gdshader")
	m.set_shader_parameter("grain", _noise_tex(256, 0.07, Color.BLACK, Color.WHITE))
	m.set_shader_parameter("relief", _relief(0.06, 5.0))
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = m
	add_child(mi)

func _water() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 240
	for i in n + 1:
		var z := -94.0 + i * (HALF + 20.0 + 94.0) / n
		for k in 2:
			st.set_uv(Vector2(k, z * 0.2))
			st.set_normal(Vector3.UP)
			st.set_tangent(Plane(1, 0, 0, 1))
			st.add_vertex(Vector3(stream_x(z) - 3.4 + k * 6.8, -0.32, z))
	for i in n:
		var a := i * 2
		for v in [a, a + 1, a + 2, a + 1, a + 3, a + 2]:
			st.add_index(v)
	var fn := FastNoiseLite.new()
	fn.frequency = 0.03
	var nt := NoiseTexture2D.new()
	nt.noise = fn
	nt.seamless = true
	nt.as_normal_map = true
	nt.bump_strength = 5.0
	var m := ShaderMaterial.new()
	m.shader = load("res://game/water.gdshader")
	m.set_shader_parameter("waves", nt)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = m
	add_child(mi)

func _sea() -> void:
	var q := PlaneMesh.new()
	q.size = Vector2(600, 500)
	q.subdivide_width = 150
	q.subdivide_depth = 200
	var fn := FastNoiseLite.new()
	fn.frequency = 0.03
	var nt := NoiseTexture2D.new()
	nt.noise = fn
	nt.seamless = true
	nt.as_normal_map = true
	nt.bump_strength = 6.0
	var m := ShaderMaterial.new()
	m.shader = load("res://game/sea.gdshader")
	m.set_shader_parameter("waves", nt)
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.material_override = m
	mi.position = Vector3(0, -0.34, -344.0)
	add_child(mi)

# ---------- plantas ----------
# cipó curvo com folhas, pendurado de cima para baixo (1 m de comprimento base = 4)
func _vine() -> Array:
	var pts: Array = []
	var radii: Array = []
	var folhas: Array = []
	for i in 13:
		var t := i / 12.0
		var p := Vector3(sin(t * 5.0) * 0.22 * t, -4.0 * t, cos(t * 4.0) * 0.16 * t)
		pts.append(p)
		radii.append(0.05 - t * 0.035)
		if i % 2 == 1:
			folhas.append(p)
	return [_tube(pts, radii, 5, 0.0), _clumps(folhas, 0.22, 3, 0.2)]
func _card(st: SurfaceTool, center: Vector3, basis: Basis, w: float, h: float) -> void:
	var p := [Vector3(-w, -h, 0), Vector3(w, -h, 0), Vector3(w, h, 0), Vector3(-w, h, 0)]
	var uv := [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]
	for i in [0, 1, 2, 0, 2, 3]:
		st.set_uv(uv[i])
		st.set_normal(basis.z)
		st.add_vertex(center + basis * p[i])

func _clumps(centers: Array, radius: float, cards: int, size: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for c in centers:
		for i in cards:
			var off := Vector3(rng.randfn(), rng.randfn() * 0.5, rng.randfn()) * radius * 0.5
			var b := Basis.from_euler(Vector3(rng.randf_range(-1.3, 0.3), rng.randf() * TAU, rng.randf_range(-0.4, 0.4)))
			var s := size * rng.randf_range(0.75, 1.25)
			_card(st, c + off, b, s, s)
	return st.commit()

# tubo ao longo de pontos (tronco curvo e arco de pedra)
func _tube(pts: Array, radii: Array, sides: int, rough: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := []
	for i in pts.size():
		var dir: Vector3 = (pts[min(i + 1, pts.size() - 1)] - pts[max(i - 1, 0)]).normalized()
		var a := dir.cross(Vector3(0, 0, 1)).normalized()
		var b := dir.cross(a).normalized()
		var ring := []
		for k in sides + 1:
			var ang := TAU * (k % sides) / sides
			var r: float = radii[i] * (1.0 + noise.get_noise_2d(i * 23.0, (k % sides) * 31.0) * rough)
			ring.append(pts[i] + (a * cos(ang) + b * sin(ang)) * r)
		rings.append(ring)
	for i in pts.size() - 1:
		for k in sides:
			var q := [rings[i][k], rings[i][k + 1], rings[i + 1][k + 1], rings[i + 1][k]]
			var uv := [Vector2(float(k) / sides, i * 0.25), Vector2(float(k + 1) / sides, i * 0.25), Vector2(float(k + 1) / sides, (i + 1) * 0.25), Vector2(float(k) / sides, (i + 1) * 0.25)]
			for j in [0, 2, 1, 0, 3, 2]:
				st.set_uv(uv[j])
				st.add_vertex(q[j])
	st.generate_normals()
	return st.commit()

func _arch(z: float, stone: Material, frond: Material) -> void:
	var pts: Array = []
	var radii: Array = []
	for i in 25:
		var a := PI * i / 24.0
		pts.append(Vector3(cos(a) * 15.0, sin(a) * 11.5 - 0.8, noise.get_noise_2d(i * 9.0, z) * 2.0))
		radii.append(3.4 - sin(a) * 1.8)
	var mesh := _tube(pts, radii, 10, 0.7)
	for side in [-1.0, 1.0]:
		solids.append(Vector3(stream_x(z) + side * 15.0, z, 3.6))
	var mat: StandardMaterial3D = stone.duplicate()
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.uv1_scale = Vector3(5, 3, 1)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = Vector3(stream_x(z), 0, z)
	add_child(mi)
	var vine := _vine()
	var vine_mat := _mat(Color(0.24, 0.3, 0.09))
	var tuft := _clumps([Vector3.ZERO], 0.5, 5, 0.45)
	var leaf := _leaf_mat(_leaf_tex(60, 13.0, [Color(0.2, 0.44, 0.1), Color(0.36, 0.6, 0.14)]))
	for i in range(4, 21):
		var p: Vector3 = mi.position + pts[i]
		var length := rng.randf_range(1.0, 4.0)
		var under: float = p.y - radii[i] * 0.8
		var vt := Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled_local(Vector3(1, length / 4.0, 1)), Vector3(p.x, under + 0.3, p.z + rng.randf_range(-1.0, 1.0)))
		_add("cipoarco", vine[0], vine_mat, vt, 90.0, false)
		_add("cipoarcof", vine[1], leaf, vt, 90.0, false)
		_add("moita", tuft, leaf, _xf(p.x, p.y + radii[i] * 0.8, p.z, rng.randf_range(1.2, 2.4), rng.randf() * TAU), 100.0, false)

func _flower_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 6:
		var a := TAU * k / 6.0
		var d := Vector3(cos(a), 0, sin(a))
		var side := d.cross(Vector3.UP)
		for v in [Vector3.ZERO, d * 0.11 + side * 0.07 + Vector3.UP * 0.05, d * 0.2 + Vector3.UP * 0.09, Vector3.ZERO, d * 0.2 + Vector3.UP * 0.09, d * 0.11 - side * 0.07 + Vector3.UP * 0.05]:
			st.set_normal(Vector3.UP)
			st.add_vertex(v)
	return st.commit()

# folhas compridas saindo de um ponto (palmeira e samambaia)
func _fronds(top: Vector3, count: int, length: float, width: float, lift: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in count:
		var a := TAU * k / count + rng.randf() * 0.5
		var dir := Vector3(cos(a), 0, sin(a))
		var side := dir.cross(Vector3.UP)
		var pts := []
		for i in 5:
			var t := i / 4.0
			var p := top + dir * length * t + Vector3.UP * (lift * sin(t * PI * 0.8) - t * t * length * 0.3)
			var w := width * sin(PI * (0.12 + t * 0.86))
			pts.append([p - side * w, p + side * w, t])
		for i in 4:
			var q := [pts[i][0], pts[i][1], pts[i + 1][1], pts[i + 1][0]]
			var v := [Vector2(0, pts[i][2]), Vector2(1, pts[i][2]), Vector2(1, pts[i + 1][2]), Vector2(0, pts[i + 1][2])]
			for j in [0, 1, 2, 0, 2, 3]:
				st.set_uv(v[j])
				st.set_normal(Vector3.UP)
				st.add_vertex(q[j])
	return st.commit()

func _frond_tex() -> ImageTexture:
	var s := 128
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.2, 0.4, 0.08, 0.0))
	for y in s:
		for x in s:
			var u: float = abs(x - s / 2.0) / (s / 2.0)
			var cut: bool = fmod(y + u * 40.0, 11.0) > 7.5 and u > 0.12
			if not cut and u < 0.97:
				var c := Color(0.62, 0.7, 0.24) if u < 0.05 else Color(0.22, 0.5, 0.12).lerp(Color(0.46, 0.66, 0.16), u)
				img.set_pixel(x, y, Color(c.r, c.g, c.b, 1.0))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

func _trunk(r_bottom: float, r_top: float, h: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.bottom_radius = r_bottom
	c.top_radius = r_top
	c.height = h
	c.radial_segments = 8
	c.rings = 1
	c.cap_top = false
	c.cap_bottom = false
	return c

# guarda a instância no bloco do mapa; blocos longe não são desenhados
func _add(key: String, mesh: Mesh, mat: Material, t: Transform3D, far: float, shadow: bool) -> void:
	var id := "%s|%d|%d" % [key, floori(t.origin.x / CHUNK), floori(t.origin.z / CHUNK)]
	if not buckets.has(id):
		buckets[id] = {"mesh": mesh, "mat": mat, "far": far, "shadow": shadow, "list": []}
	buckets[id].list.append(t)

func _flush() -> void:
	for id in buckets:
		var b: Dictionary = buckets[id]
		var center := Vector3.ZERO
		for t in b.list:
			center += t.origin
		center /= b.list.size()
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = b.mesh
		mm.instance_count = b.list.size()
		for i in b.list.size():
			var t: Transform3D = b.list[i]
			t.origin -= center
			mm.set_instance_transform(i, t)
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = b.mat
		mi.position = center
		mi.visibility_range_end = b.far
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if b.shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
	buckets.clear()

var solids: Array[Vector3] = [] # x, z, raio

func _xf(x: float, y: float, z: float, s: float, r: float, tilt := 0.0) -> Transform3D:
	return Transform3D(Basis.from_euler(Vector3(tilt, r, 0)).scaled(Vector3(s, s, s)), Vector3(x, y, z))

func _spot(min_d: float) -> Vector2:
	for n in 60:
		var z := rng.randf_range(-HALF, HALF)
		var side := 1.0 if rng.randf() < 0.5 else -1.0
		var d := rng.randf_range(min_d, 21.0) if rng.randf() < 0.86 else rng.randf_range(29.0, 44.0)
		var p := Vector2(stream_x(z) + side * d, z)
		# margem aberta, mata fechada longe do riacho
		if (d > 9.0 or rng.randf() < 0.3) and p.distance_to(Vector2(stream_x(0) + 3.5, 0)) > 5.0:
			return p
	return Vector2(stream_x(60.0) + 18.0, 60.0)

func _forest() -> void:
	var greens := [Color(0.2, 0.46, 0.11), Color(0.32, 0.58, 0.13), Color(0.14, 0.36, 0.12), Color(0.46, 0.65, 0.17)]
	var leaves := _leaf_mat(_leaf_tex(85, 11.0, greens))
	var big_leaves := _leaf_mat(_leaf_tex(34, 19.0, greens), Color(1.08, 1.1, 0.95))
	var frond := _leaf_mat(_frond_tex(), Color.WHITE, 0.2)
	var bark_tex := _noise_tex(128, 0.035, Color(0.72, 0.64, 0.54), Color(1.12, 1.04, 0.92), 6.0)
	var bark := _mat(Color(0.42, 0.31, 0.22), 1.0, bark_tex, Vector3(2, 1, 1))
	var pale := _mat(Color(0.74, 0.72, 0.62), 1.0, bark_tex, Vector3(1, 2, 1))

	var bump := _relief(0.05, 7.0)
	for mm in [bark, pale]:
		mm.normal_enabled = true
		mm.normal_texture = bump
		mm.normal_scale = 0.7
	# árvores grandes de copa cheia
	var trunk_a := _trunk(0.42, 0.24, 8.0)
	var crown_a := _clumps([Vector3(0, 8.6, 0), Vector3(1.9, 7.6, 0.4), Vector3(-1.7, 7.9, -0.8), Vector3(0.3, 7.4, 1.8), Vector3(-0.4, 9.6, -0.3)], 2.0, 11, 0.95)
	var root := _trunk(0.22, 0.03, 1.5)
	var vine := _vine()
	var vine_mat := _mat(Color(0.24, 0.3, 0.09))
	for i in 300:
		var p := _spot(5.0)
		if _beach(p.y, p.x, -76.0):
			continue
		var s := rng.randf_range(0.75, 1.35)
		var y := height(p.x, p.y)
		var r := rng.randf() * TAU
		_add("tronco", trunk_a, bark, _xf(p.x, y + 3.8 * s, p.y, s, r), 75.0, true)
		_add("copa", crown_a, leaves, _xf(p.x, y, p.y, s, r), 85.0, i % 2 == 0)
		for k in 3:
			var a := r + k * 2.1
			_add("raiz", root, bark, Transform3D(Basis.from_euler(Vector3(0, -a, 0.95)).scaled(Vector3(s, s, s)), Vector3(p.x + cos(a) * 0.5 * s, y + 0.3 * s, p.y + sin(a) * 0.5 * s)), 30.0, false)
		solids.append(Vector3(p.x, p.y, 0.45 * s))
		if i % 3 == 0:
			var lado := Vector3(cos(r), 0, sin(r)) * 1.6 * s
			var vt := Transform3D(Basis(Vector3.UP, r).scaled_local(Vector3(s, s * rng.randf_range(0.7, 1.2), s)), Vector3(p.x, y + 7.6 * s, p.y) + lado)
			_add("cipo", vine[0], vine_mat, vt, 45.0, false)
			_add("cipofolha", vine[1], leaves, vt, 45.0, false)

	# embaúbas: tronco fino e claro, folhas grandes no alto
	var trunk_b := _trunk(0.17, 0.1, 7.0)
	var crown_b := _clumps([Vector3(0, 7.2, 0), Vector3(1.0, 6.6, 0.2), Vector3(-0.9, 6.8, 0.5), Vector3(0.1, 6.4, -1.0)], 0.9, 6, 0.75)
	for i in 100:
		var p := _spot(4.0)
		if _beach(p.y, p.x, -78.0):
			continue
		var s := rng.randf_range(0.7, 1.2)
		var y := height(p.x, p.y)
		var r := rng.randf() * TAU
		_add("embauba", trunk_b, pale, _xf(p.x, y + 3.4 * s, p.y, s, r), 70.0, true)
		_add("embaubaf", crown_b, big_leaves, _xf(p.x, y, p.y, s, r), 70.0, true)
		solids.append(Vector3(p.x, p.y, 0.2 * s))

	# palmeiras curvadas sobre o riacho
	var pts: Array = []
	var radii: Array = []
	for k in 17:
		var t := k / 16.0
		pts.append(Vector3(t * t * 2.4, t * 7.0, 0))
		radii.append(lerp(0.27, 0.13, t) * (1.18 if k % 2 == 0 else 1.0))
	var trunk_c := _tube(pts, radii, 8, 0.0)
	var top := Vector3(2.4, 7.0, 0)
	var crown_c := _fronds(top, 9, 3.9, 0.85, 1.7)
	var nut := SphereMesh.new()
	nut.radius = 0.13
	nut.height = 0.31
	nut.radial_segments = 8
	nut.rings = 4
	var nut_mat := _mat(Color(0.62, 0.56, 0.16), 0.5)
	var miolo := _trunk(0.2, 0.06, 0.8)
	var miolo_mat := _mat(Color(0.36, 0.52, 0.14), 0.7)
	for i in 150:
		var z := rng.randf_range(-HALF, HALF)
		var near := i < 100
		var side := 1.0 if rng.randf() < 0.5 else -1.0
		var p := Vector2(stream_x(z) + side * rng.randf_range(4.2, 9.0), z) if near else _spot(6.0)
		if p.y < -96.0 and height(p.x, p.y) < 0.0:
			continue
		var s := rng.randf_range(0.65, 1.15)
		var y := height(p.x, p.y)
		var r := (PI if side > 0 else 0.0) + rng.randf_range(-0.6, 0.6)
		var t := _xf(p.x, y - 0.2, p.y, s, r)
		_add("palmeira", trunk_c, bark, t, 85.0, true)
		_add("palha", crown_c, frond, t, 90.0, true)
		_add("miolo", miolo, miolo_mat, t * Transform3D(Basis(), top + Vector3(0, 0.15, 0)), 60.0, false)
		for k in 3:
			var q: Vector3 = t * (top + Vector3(cos(k * 2.1) * 0.19, -0.22, sin(k * 2.1) * 0.19))
			_add("coco", nut, nut_mat, _xf(q.x, q.y, q.z, s, 0.0), 45.0, false)
		solids.append(Vector3(p.x, p.y, 0.3 * s))

	# arbustos, samambaias, capim, flores e pedras
	var bush := _clumps([Vector3(0, 0.55, 0), Vector3(0.45, 0.35, 0.2), Vector3(-0.4, 0.4, -0.25)], 0.5, 6, 0.42)
	var fern := _fronds(Vector3(0, 0.15, 0), 8, 1.2, 0.26, 0.85)
	var blade := _fronds(Vector3.ZERO, 6, 0.38, 0.045, 0.42)
	var grass := _mat(Color(0.36, 0.56, 0.14))
	grass.cull_mode = BaseMaterial3D.CULL_DISABLED
	for i in 1300:
		var p := _spot(3.6)
		if _beach(p.y, p.x, -80.0):
			continue
		var perto: bool = abs(p.x - stream_x(p.y)) < 16.0
		var s := rng.randf_range(0.35, 0.65) if perto else rng.randf_range(0.8, 1.7)
		_add("arbusto", bush, leaves, _xf(p.x, height(p.x, p.y), p.y, s, rng.randf() * TAU), 38.0, false)
	for i in 1600:
		var p := _spot(3.2)
		if _beach(p.y, p.x, -80.0):
			continue
		_add("samambaia", fern, frond, _xf(p.x, height(p.x, p.y), p.y, rng.randf_range(0.45, 0.9), rng.randf() * TAU), 34.0, false)
	for i in 6000:
		var p := _spot(3.0)
		if _beach(p.y, p.x, -82.0):
			continue
		_add("capim", blade, grass, _xf(p.x, height(p.x, p.y), p.y, rng.randf_range(0.6, 1.5), rng.randf() * TAU), 24.0, false)
	var flower := _flower_mesh()
	var colors := [_mat(Color(1.0, 0.58, 0.04)), _mat(Color(0.85, 0.12, 0.08)), _mat(Color(0.66, 0.16, 0.6))]
	for m in colors:
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var stem := _trunk(0.018, 0.012, 0.6)
	var stem_mat := _mat(Color(0.22, 0.4, 0.08))
	for i in 300:
		var z := rng.randf_range(-HALF, HALF)
		var p := Vector2(stream_x(z) + (1.0 if rng.randf() < 0.5 else -1.0) * rng.randf_range(3.4, 8.0), z)
		if p.y < -82.0:
			continue
		var c := 0 if i % 5 < 3 else (1 if i % 5 == 3 else 2)
		for k in 7:
			var q := p + Vector2(rng.randfn(), rng.randfn()) * 0.5
			var h := rng.randf_range(0.3, 0.75)
			var y := height(q.x, q.y)
			_add("haste", stem, stem_mat, Transform3D(Basis().scaled(Vector3(1, h / 0.6, 1)), Vector3(q.x, y + h / 2.0, q.y)), 22.0, false)
			_add("flor%d" % c, flower, colors[c], _xf(q.x, y + h, q.y, rng.randf_range(0.55, 0.95), rng.randf() * TAU, rng.randf_range(-0.4, 0.4)), 34.0, false)
	var rock := SphereMesh.new()
	rock.radius = 0.7
	rock.height = 1.1
	rock.radial_segments = 8
	rock.rings = 4
	var stone := _mat(Color(0.48, 0.5, 0.45), 0.9, _noise_tex(128, 0.05, Color(0.6, 0.65, 0.55), Color(1.2, 1.2, 1.15)))
	for i in 330:
		var z := rng.randf_range(-HALF, HALF)
		var along := i < 250
		var p := Vector2(stream_x(z) + (1.0 if rng.randf() < 0.5 else -1.0) * rng.randf_range(2.2, 4.2), z) if along else _spot(6.0)
		var s := rng.randf_range(0.25, 0.9) if along else rng.randf_range(0.8, 2.4)
		_add("pedra", rock, stone, _xf(p.x, height(p.x, p.y) + 0.1 * s, p.y, s, rng.randf() * TAU, rng.randf() * 0.4), 65.0, true)
		if s > 0.35:
			solids.append(Vector3(p.x, p.y, 0.66 * s))
	var tall := _fronds(Vector3.ZERO, 7, 0.55, 0.035, 1.0)
	var dry := _mat(Color(0.52, 0.66, 0.17))
	dry.cull_mode = BaseMaterial3D.CULL_DISABLED
	for i in 1300:
		var p := _spot(3.4)
		if _beach(p.y, p.x, -84.0):
			continue
		_add("capimalto", tall, dry, _xf(p.x, height(p.x, p.y), p.y, rng.randf_range(0.4, 0.7), rng.randf() * TAU), 26.0, false)
	stone.normal_enabled = true
	stone.normal_texture = bump
	stone.normal_scale = 1.6
	# blocos de pedra ao pé dos paredões
	for i in 260:
		var z := rng.randf_range(-HALF, HALF)
		var x := stream_x(z) + (1.0 if rng.randf() < 0.5 else -1.0) * rng.randf_range(20.0, 25.0)
		var s := rng.randf_range(2.0, 5.0)
		if z < -108.0:
			continue
		_add("bloco", rock, stone, _xf(x, height(x, z), z, s, rng.randf() * TAU, rng.randf_range(-0.4, 0.4)), 110.0, false)
		solids.append(Vector3(x, z, 0.66 * s))
	_arch(-34.0, stone, frond)
	_arch(-88.0, stone, frond)
	_shafts()
	_steam()
	_flush()

func _steam() -> void:
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var a: float = max(0.0, 1.0 - Vector2(x - 31.5, y - 31.5).length() / 31.5)
			img.set_pixel(x, y, Color(0.86, 0.95, 0.95, a * a * 0.16))
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.billboard_keep_scale = true
	m.proximity_fade_enabled = true
	m.proximity_fade_distance = 0.6
	var q := QuadMesh.new()
	q.size = Vector2(3.2, 1.3)
	for i in 160:
		var z := rng.randf_range(-HALF, HALF)
		if z < -90.0:
			continue
		_add("vapor", q, m, _xf(stream_x(z) + rng.randf_range(-2.0, 2.0), 0.15, z, rng.randf_range(0.7, 1.4), 0.0), 40.0, false)

func _shafts() -> void:
	var grad := Image.create(32, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 32:
			var a: float = sin(PI * (x + 0.5) / 32.0) * sin(PI * (y + 0.5) / 64.0)
			grad.set_pixel(x, y, Color(1.0, 0.86, 0.5, a * a * 0.11))
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(grad)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	var q := QuadMesh.new()
	q.size = Vector2(1.8, 13.0)
	for i in 70:
		var z := rng.randf_range(-HALF, HALF)
		var x := stream_x(z) + rng.randf_range(-16.0, 16.0)
		var t := Transform3D(Basis.from_euler(Vector3(0, rng.randf() * TAU, 0.5)), Vector3(x, height(x, z) + 5.0, z))
		_add("feixe", q, m, t, 45.0, false)

# ---------- personagem ----------
func _part(parent: Node3D, mesh: Mesh, color: Color, pos: Vector3, scl := Vector3.ONE) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	var mat := _mat(color, 0.85)
	mat.rim_enabled = true
	mat.rim = 0.3
	mat.rim_tint = 0.5
	m.material_override = mat
	m.position = pos
	m.scale = scl
	parent.add_child(m)
	return m

func _capsule(r: float, h: float) -> CapsuleMesh:
	var c := CapsuleMesh.new()
	c.radius = r
	c.height = h
	c.radial_segments = 10
	c.rings = 3
	return c

func _ball(r: float) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2.0
	m.radial_segments = 14
	m.rings = 7
	return m

# membro afinando, de cima (0) para baixo
func _limb(parent: Node3D, r0: float, r1: float, length: float, color: Color) -> void:
	var pts: Array = []
	var radii: Array = []
	for i in 5:
		var t := i / 4.0
		pts.append(Vector3(0, -length * t, 0))
		radii.append(lerp(r0, r1, t) * (1.0 + sin(t * PI) * 0.08))
	_part(parent, _tube(pts, radii, 10, 0.0), color, Vector3.ZERO)
	_part(parent, _ball(r0), color, Vector3.ZERO)
	_part(parent, _ball(r1), color, Vector3(0, -length, 0))

func _joint(parent: Node3D, pos: Vector3) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	parent.add_child(n)
	return n

func _player() -> void:
	player = Node3D.new()
	add_child(player)
	body = _joint(player, Vector3.ZERO)
	var skin := Color(0.62, 0.42, 0.28)
	var shirt := Color(0.62, 0.22, 0.13)
	var pants := Color(0.34, 0.3, 0.2)
	var boot := Color(0.17, 0.1, 0.06)
	var pack := Color(0.25, 0.3, 0.16)
	var hair := Color(0.08, 0.05, 0.03)
	for s in [-1.0, 1.0]:
		var leg := _joint(body, Vector3(s * 0.11, 0.94, 0))
		_limb(leg, 0.11, 0.08, 0.44, pants)
		var knee := _joint(leg, Vector3(0, -0.44, 0))
		_limb(knee, 0.08, 0.06, 0.4, pants)
		_limb(_joint(knee, Vector3(0, -0.28, 0)), 0.078, 0.08, 0.16, boot)
		_part(knee, _ball(0.085), boot, Vector3(0, -0.44, 0.07), Vector3(1.0, 0.75, 1.75))
		legs.append(leg)
		knees.append(knee)
		var arm := _joint(body, Vector3(s * 0.27, 1.45, 0))
		arm.rotation.z = s * 0.08
		_limb(arm, 0.085, 0.062, 0.29, shirt)
		var elbow := _joint(arm, Vector3(0, -0.29, 0))
		_limb(elbow, 0.055, 0.038, 0.27, skin)
		_part(elbow, _ball(0.052), skin, Vector3(0, -0.31, 0), Vector3(0.75, 1.15, 1.0))
		arms.append(arm)
		elbows.append(elbow)
		_part(body, _ball(0.03), skin, Vector3(s * 0.142, 1.7, 0), Vector3(0.6, 1.2, 1.0))
		# alças da mochila
		_part(body, _capsule(0.028, 0.46), pack.darkened(0.3), Vector3(s * 0.13, 1.33, -0.155))
	# tronco: quadril, cintura, peito e ombros
	var pts: Array = []
	var radii: Array = []
	for v in [[0.9, 0.16], [1.02, 0.165], [1.14, 0.15], [1.3, 0.2], [1.42, 0.225], [1.5, 0.17], [1.55, 0.07]]:
		pts.append(Vector3(0, v[0], 0))
		radii.append(v[1])
	var tronco := _part(body, _tube(pts, radii, 14, 0.0), shirt, Vector3.ZERO, Vector3(1.15, 1.0, 0.75))
	tronco.name = "tronco"
	_part(body, _ball(0.165), pants, Vector3(0, 0.93, 0), Vector3(1.15, 0.7, 0.8))
	_part(body, _ball(0.17), boot, Vector3(0, 1.03, 0), Vector3(1.15, 0.22, 0.8))
	_part(body, _capsule(0.055, 0.18), skin, Vector3(0, 1.58, 0))
	_part(body, _ball(0.14), skin, Vector3(0, 1.72, 0.01), Vector3(1.0, 1.12, 1.0))
	_part(body, _ball(0.028), skin.darkened(0.08), Vector3(0, 1.7, 0.15))
	_part(body, _ball(0.152), hair, Vector3(0, 1.755, -0.022), Vector3(1.03, 0.98, 1.02))
	# mochila, tampa e saco de dormir enrolado
	_part(body, _capsule(0.165, 0.46), pack, Vector3(0, 1.24, -0.28), Vector3(1.1, 1.0, 0.75))
	_part(body, _ball(0.15), pack.darkened(0.2), Vector3(0, 1.4, -0.31), Vector3(1.2, 0.5, 0.85))
	_part(body, _ball(0.09), pack.darkened(0.15), Vector3(0, 1.14, -0.4), Vector3(1.2, 1.0, 0.6))
	_part(body, _capsule(0.08, 0.46), Color(0.6, 0.48, 0.26), Vector3(0, 1.52, -0.29)).rotation.z = PI / 2
	var z := 0.0
	player.position = Vector3(stream_x(z) + 3.5, height(stream_x(z) + 3.5, z), z)
	player.rotation.y = PI

# paredão e barranco íngreme não se sobem
func can_walk(a: Vector3, b: Vector3) -> bool:
	var h := height(b.x, b.z)
	var run := Vector2(b.x - a.x, b.z - a.z).length()
	return h < 4.2 and (h - a.y) <= run * 0.8 + 0.01

# ---------- controles ----------
func _hud() -> void:
	var fx := CanvasLayer.new()
	fx.layer = 0
	add_child(fx)
	var lens := ColorRect.new()
	lens.set_anchors_preset(Control.PRESET_FULL_RECT)
	lens.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var lm := ShaderMaterial.new()
	lm.shader = load("res://game/lens.gdshader")
	lens.material = lm
	fx.add_child(lens)
	var layer := CanvasLayer.new()
	layer.layer = 1
	add_child(layer)
	info = Label.new()
	info.position = Vector2(30, 20)
	info.add_theme_font_size_override("font_size", 24)
	info.add_theme_color_override("font_outline_color", Color.BLACK)
	info.add_theme_constant_override("outline_size", 6)
	layer.add_child(info)
	stick = Panel.new()
	var box := StyleBoxFlat.new()
	box.bg_color = Color(1, 1, 1, 0.18)
	box.set_corner_radius_all(80)
	stick.add_theme_stylebox_override("panel", box)
	stick.size = Vector2(160, 160)
	stick.visible = false
	stick.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(stick)

func _unhandled_input(e: InputEvent) -> void:
	var w := get_viewport().get_visible_rect().size.x
	if e is InputEventScreenTouch:
		if e.pressed:
			if e.position.x < w * 0.45 and move_id < 0:
				move_id = e.index
				move_from = e.position
				stick.position = e.position - stick.size / 2.0
				stick.visible = true
			elif look_id < 0:
				look_id = e.index
		elif e.index == move_id:
			move_id = -1
			move_vec = Vector2.ZERO
			stick.visible = false
		elif e.index == look_id:
			look_id = -1
	elif e is InputEventScreenDrag:
		if e.index == move_id:
			move_vec = ((e.position - move_from) / 80.0).limit_length(1.0)
		elif e.index == look_id:
			yaw -= e.relative.x * 0.005
			pitch = clamp(pitch - e.relative.y * 0.003, -0.6, 0.15)

func _camera(k: float) -> void:
	var fwd := Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch))
	var head := player.position + Vector3(0, 1.7, 0)
	var right := Vector3(-cos(yaw), 0, sin(yaw))
	var want := head - fwd * 3.6 + right * 0.35 + Vector3(0, 0.25, 0)
	# tronco entre a cabeça e a câmera: aproxima a câmera
	var a := Vector2(head.x, head.z)
	var ab := Vector2(want.x, want.z) - a
	var near := 1.0
	for o in solids:
		var c := Vector2(o.x, o.y) - a
		if c.length_squared() > 36.0 or ab.length_squared() < 0.01:
			continue
		var u := c.dot(ab) / ab.length_squared()
		if u > 0.15 and u < near and (ab * u).distance_to(c) < o.z + 0.15:
			near = u
	if near < 1.0:
		want = head.lerp(want, max(0.6, near - 0.08))
	want.y = max(want.y, height(want.x, want.z) + 0.4)
	cam.position = cam.position.lerp(want, k)
	cam.look_at(head + fwd * 4.0)

func _process(dt: float) -> void:
	var v := move_vec
	v.x += float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A))
	v.y += float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W))
	v = v.limit_length(1.0)
	var fwd := Vector3(sin(yaw), 0, cos(yaw))
	var right := Vector3(-cos(yaw), 0, sin(yaw))
	var dir := fwd * -v.y + right * v.x
	var swing := 0.0
	if dir.length() > 0.08:
		var p := player.position
		var speed := 2.4 if p.y < -0.3 else 4.4 # dentro d'água anda devagar
		p += dir * speed * dt
		for s in solids:
			var d := Vector2(p.x - s.x, p.z - s.y)
			var m: float = s.z + 0.3
			if d.length_squared() < m * m and d.length_squared() > 0.0001:
				d = d.normalized() * m
				p.x = s.x + d.x
				p.z = s.y + d.y
		p.x = clamp(p.x, -HALF + 2.0, HALF - 2.0)
		p.z = clamp(p.z, -102.0, HALF - 2.0)
		var from := player.position
		if not can_walk(from, p):
			if can_walk(from, Vector3(p.x, from.y, from.z)):
				p.z = from.z
			elif can_walk(from, Vector3(from.x, from.y, p.z)):
				p.x = from.x
			else:
				p.x = from.x
				p.z = from.z
		p.y = height(p.x, p.z)
		player.position = p
		player.rotation.y = lerp_angle(player.rotation.y, atan2(dir.x, dir.z), min(1.0, dt * 10.0))
		walk_t += dt * speed * 2.0 * dir.length()
		swing = sin(walk_t) * 0.7
	var k: float = min(1.0, dt * 14.0)
	var andando: bool = absf(swing) > 0.001
	for i in 2:
		var lado := 1.0 if i == 0 else -1.0
		var sw := swing * lado
		legs[i].rotation.x = lerp(legs[i].rotation.x, -sw, k)
		# joelho dobra quando a perna vem para a frente
		var dobra: float = max(0.0, cos(walk_t) * lado) * 1.1 if andando else 0.04
		knees[i].rotation.x = lerp(knees[i].rotation.x, dobra, k)
		arms[i].rotation.x = lerp(arms[i].rotation.x, sw * 0.7, k)
		elbows[i].rotation.x = lerp(elbows[i].rotation.x, -0.45 - sw * 0.3 if andando else -0.12, k)
	body.position.y = lerp(body.position.y, abs(cos(walk_t)) * 0.05 if andando else 0.0, k)
	body.rotation.x = lerp(body.rotation.x, 0.08 if andando else 0.0, k)
	_camera(min(1.0, dt * 12.0))
	info.text = "Antes que Anoiteça · teste %d · %d fps" % [4, Engine.get_frames_per_second()]

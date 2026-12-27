extends Node3D

## Diorama procedural del Nivel 3 "Valle Helado".
## Valle nevado en crepusculo invernal: serpiente de calzada helada, estanque
## congelado con isla y abeto navideno gigante, aldea de cabanas, portal de
## hielo en el spawn, montanas nevadas, aurora y nevada suave.

const XMAS_TREE_SCENE: PackedScene = preload("res://assets/models/env/level_03/xmas_tree.glb")
const CABIN_SCENE: PackedScene = preload("res://assets/models/env/level_03/winter_cabin.glb")
const SNOWMAN_SCENE: PackedScene = preload("res://assets/models/env/level_03/snowman.glb")
const GIFT_SCENE: PackedScene = preload("res://assets/models/env/level_03/gift_pile.glb")
const GATE_SCENE: PackedScene = preload("res://assets/models/env/level_03/ice_gate.glb")
const PINE_HERO_SCENE: PackedScene = preload("res://assets/models/env/level_03/snow_pine_hero.glb")
const PINE_TALL_SCENE: PackedScene = preload("res://assets/models/env/level_03/snow_pine_tall.glb")
const BOULDER_SCENE: PackedScene = preload("res://assets/models/env/level_03/snow_boulder.glb")
const LANTERN_SCENE: PackedScene = preload("res://assets/models/env/level_03/frost_lantern.glb")
const ICE_SCENE: PackedScene = preload("res://assets/models/env/level_03/ice_crystals.glb")
const BASTION_SCENE: PackedScene = preload("res://assets/models/env/level_03/snow_bastion_pad.glb")
const BRAZIER_SCENE: PackedScene = preload("res://assets/models/env/level_03/frost_brazier.glb")

const ROAD_SHADER: Shader = preload("res://shaders/frost_road.gdshader")
const POND_SHADER: Shader = preload("res://shaders/frozen_pond.gdshader")

const ROAD_HALF_WIDTH: float = 1.5
const PLATEAU_Y: float = -0.02
const TERRAIN_EXTENT: float = 33.0
const TERRAIN_SUBDIV: int = 48
const TERRAIN_JITTER: float = 0.22
const SLOT_EXCLUSION: float = 2.7

const POND_CENTER := Vector2(0.0, -5.1)
const POND_RX: float = 2.82
const POND_RZ: float = 1.84
const POND_BASIN_RX: float = 2.95
const POND_BASIN_RZ: float = 2.0
const ICE_Y: float = -0.16

const SNOW_DARK := Color("#859BB8")
const SNOW_MID := Color("#A2B6CE")
const SNOW_LIGHT := Color("#C2D2E2")
const SNOW_BANK := Color("#7C97BC")
const ROCK := Color("#3E485C")
const ROCK_DARK := Color("#2B3348")
const ICE_BED := Color("#12203A")
const CURB_TONES: Array[Color] = [Color("#7F93AE"), Color("#6B809C")]
const MOUNTAIN_SNOW := Color("#A6B9DA")
const BACKDROP_RADIUS: float = 84.0
const AURORA_RADIUS: float = 72.0

var _flicker_lights: Array[OmniLight3D] = []
var _flicker_base: Array[float] = []
var _flicker_phase: Array[float] = []
var _time: float = 0.0
var _rng := RandomNumberGenerator.new()
var _slot_points: Array[Vector2] = []
var _road_samples: PackedVector2Array = PackedVector2Array()


func _ready() -> void:
	_rng.seed = 3303
	call_deferred("_build")


func _process(delta: float) -> void:
	_time += delta
	for i in _flicker_lights.size():
		var light := _flicker_lights[i]
		if not is_instance_valid(light):
			continue
		var flicker := 1.0 + sin(_time * 7.2 + _flicker_phase[i]) * 0.07
		flicker += sin(_time * 12.6 + _flicker_phase[i] * 1.7) * 0.03
		light.light_energy = _flicker_base[i] * flicker


func _build() -> void:
	_gather_slot_points()
	_road_samples = _path_samples_xz()
	_build_terrain()
	_build_mountains()
	_build_twilight_backdrop()
	_build_pond()
	_build_island()
	_build_road()
	_dress_bastions()
	_build_ice_gate()
	_build_citadel_court()
	_build_village()
	_build_centerpiece()
	_build_lanterns()
	_build_forest()
	_build_rocks_and_crystals()
	_build_particles()


# --- Terreno ---

func _build_terrain() -> void:
	var root := Node3D.new()
	root.name = "Terrain"
	add_child(root)

	var ground := MeshInstance3D.new()
	ground.name = "SnowGround"
	ground.mesh = _make_terrain_mesh()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.9
	mat.metallic = 0.0
	ground.material_override = mat
	root.add_child(ground)


func _make_terrain_mesh() -> ArrayMesh:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	for gz in TERRAIN_SUBDIV:
		for gx in TERRAIN_SUBDIV:
			var p00 := _terrain_grid_point(gx, gz)
			var p10 := _terrain_grid_point(gx + 1, gz)
			var p01 := _terrain_grid_point(gx, gz + 1)
			var p11 := _terrain_grid_point(gx + 1, gz + 1)
			_push_faceted(verts, normals, colors, p00, p10, p11)
			_push_faceted(verts, normals, colors, p00, p11, p01)

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _terrain_grid_point(gx: int, gz: int) -> Vector3:
	var step := TERRAIN_EXTENT * 2.0 / float(TERRAIN_SUBDIV)
	var x := -TERRAIN_EXTENT + step * float(gx)
	var z := -TERRAIN_EXTENT + step * float(gz)
	var jitter := _grid_jitter(gx, gz)
	var dist := _min_dist_xz(x, z, _road_samples)
	var corridor := smoothstep(ROAD_HALF_WIDTH + 2.2, ROAD_HALF_WIDTH + 0.5, dist)
	var pond_e := _pond_e(x, z)
	var pond_calm := smoothstep(1.45, 1.0, pond_e)
	jitter *= (1.0 - corridor) * (1.0 - pond_calm)
	var jx := x + jitter.x
	var jz := z + jitter.y
	return Vector3(jx, get_terrain_height(jx, jz), jz)


func _grid_jitter(gx: int, gz: int) -> Vector2:
	var a := _hash2(float(gx) * 1.731 + 0.17, float(gz) * 0.917 + 0.53)
	var b := _hash2(float(gx) * 0.613 + 2.71, float(gz) * 1.397 + 1.29)
	return Vector2((a - 0.5) * TERRAIN_JITTER * 2.0, (b - 0.5) * TERRAIN_JITTER * 2.0)


func _pond_e(x: float, z: float) -> float:
	var dx := (x - POND_CENTER.x) / POND_BASIN_RX
	var dz := (z - POND_CENTER.y) / POND_BASIN_RZ
	return sqrt(dx * dx + dz * dz)


func _path_samples_xz() -> PackedVector2Array:
	var out := PackedVector2Array()
	var path := get_node_or_null("../EnemyPath") as Path3D
	if path == null or path.curve == null:
		return out
	var length := path.curve.get_baked_length()
	var d := 0.0
	while d <= length:
		var p := path.curve.sample_baked(d)
		out.append(Vector2(p.x, p.z))
		d += 0.45
	return out


func _min_dist_xz(x: float, z: float, samples: PackedVector2Array) -> float:
	var point := Vector2(x, z)
	var best := INF
	for s in samples:
		best = minf(best, point.distance_squared_to(s))
	return sqrt(best)


func _push_faceted(
	verts: PackedVector3Array,
	normals: PackedVector3Array,
	colors: PackedColorArray,
	a: Vector3,
	b: Vector3,
	c: Vector3
) -> void:
	var geom := (b - a).cross(c - a).normalized()
	var normal := geom
	if normal.y < 0.0:
		normal = -normal
	if geom.y > 0.0:
		var swap := b
		b = c
		c = swap
	var centroid := (a + b + c) / 3.0
	var col := _terrain_color(centroid, normal)
	verts.append_array([a, b, c])
	normals.append_array([normal, normal, normal])
	colors.append_array([col, col, col])


func get_terrain_height(x: float, z: float) -> float:
	var rim_x := smoothstep(14.2, 24.0, absf(x))
	var rim_n := smoothstep(15.0, 25.0, -z)
	var rim_s := smoothstep(15.5, 24.0, z)
	var rim := clampf(maxf(rim_x, maxf(rim_n, rim_s)), 0.0, 1.0)
	# Paso abierto al norte: hunde el fondo para que asomen el cielo
	# crepuscular, la aurora y las cumbres lejanas.
	var pass_notch := smoothstep(23.0, 9.0, absf(x)) * smoothstep(-11.5, -17.5, z)
	rim *= 1.0 - pass_notch * 0.96

	var ridge := 3.0 + sin(x * 0.19 + z * 0.12) * 1.05 + cos(z * 0.24 - x * 0.1) * 0.68
	var h := PLATEAU_Y + rim * ridge
	h += rim * (
		sin(x * 0.43 + 1.1) * cos(z * 0.31 - 0.6) * 0.48
		+ sin(x * 0.17 + z * 0.21 + 2.2) * 0.28
	)
	h -= pass_notch * 1.5

	var dist_road := _min_dist_xz(x, z, _road_samples)
	var undul := (
		0.10 * sin(x * 0.32 + 0.5) * cos(z * 0.27 - 0.8)
		+ 0.05 * sin(x * 0.17 - z * 0.23 + 1.3)
	)
	h += undul * smoothstep(2.1, 5.2, dist_road)

	# Corredor vial llano.
	var corridor := smoothstep(2.05, 1.5, dist_road)
	h = lerpf(h, PLATEAU_Y, corridor)

	# Hondonada del estanque congelado.
	var pe := _pond_e(x, z)
	var basin := smoothstep(0.98, 0.66, pe)
	h = lerpf(h, -0.42, basin)
	return h


func _terrain_color(centroid: Vector3, normal: Vector3) -> Color:
	var noise := _hash2(centroid.x * 0.5, centroid.z * 0.5)
	var pond_e := _pond_e(centroid.x, centroid.z)
	if centroid.y < -0.18 and pond_e < 1.08:
		return ICE_BED.lerp(Color("#27405E"), noise * 0.5)

	var drift := 0.5 + 0.5 * sin(centroid.x * 0.13 + centroid.z * 0.09)
	drift *= 0.5 + 0.5 * cos(centroid.z * 0.11 - centroid.x * 0.06 + 0.8)
	var snow := SNOW_DARK.lerp(SNOW_MID, 0.25 + drift * 0.75)
	snow = snow.lerp(SNOW_LIGHT, smoothstep(0.8, 3.6, centroid.y) * 0.45)
	# Variacion por faceta para que el facetado low-poly se lea en la nieve.
	snow = snow.lerp(SNOW_LIGHT if noise > 0.5 else SNOW_DARK, absf(noise - 0.5) * 0.22)
	var shore := smoothstep(1.55, 1.05, pond_e)
	snow = snow.lerp(SNOW_BANK, shore * 0.55)

	var slope := 1.0 - clampf(normal.y, 0.0, 1.0)
	var rock := ROCK.lerp(ROCK_DARK, noise * 0.6)
	var blend := clampf(smoothstep(0.32, 0.78, slope), 0.0, 1.0)
	return snow.lerp(rock, blend)


func _hash2(x: float, z: float) -> float:
	var n := sin(x * 12.9898 + z * 78.233) * 43758.5453
	return n - floor(n)


# --- Montanas lejanas ---

func _build_mountains() -> void:
	var root := Node3D.new()
	root.name = "MountainRing"
	add_child(root)

	# Explanada congelada alrededor del valle, con gradiente hacia el
	# horizonte. Su borde norte (z = -38) corta el horizonte justo bajo el
	# paso abierto: deja ver el cielo crepuscular y la aurora.
	var apron := MeshInstance3D.new()
	apron.name = "FrozenPlain"
	apron.mesh = _make_apron_mesh()
	var apron_mat := StandardMaterial3D.new()
	apron_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	apron_mat.vertex_color_use_as_albedo = true
	apron_mat.vertex_color_is_srgb = true
	apron_mat.disable_fog = true
	apron_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	apron.material_override = apron_mat
	root.add_child(apron)

	# Cordilleras continuas en anillo, fuera del terreno (radio 50 > esquina
	# del mapa, 46.7): se recortan como silueta low-poly con cumbres nevadas
	# y nunca atraviesan las laderas nevadas.
	_spawn_ridge_ring(root, 50.0, -16.0, 72, Color("#2E3868"), -5.0, 1.9, -7.4, 1.3, -6.0)
	_spawn_ridge_ring(root, 58.0, -20.0, 60, Color("#3F4676"), -11.5, 1.7, -10.6, 1.2, -9.6)


## Bandeja oscura bajo el valle: gradiente del horizonte (z = -38) hacia
## adelante, para fundir el borde del terreno con el crepusculo.
func _make_apron_mesh() -> ArrayMesh:
	var rows := [
		[-38.0, Color("#4C487C")],
		[-32.0, Color("#343562")],
		[-24.0, Color("#242A50")],
		[-10.0, Color("#1A2142")],
		[50.0, Color("#151B38")],
	]
	var x0 := -54.0
	var x1 := 54.0
	var verts := PackedVector3Array()
	var colors := PackedColorArray()
	for r in range(rows.size() - 1):
		var z0: float = rows[r][0]
		var z1: float = rows[r + 1][0]
		var c0: Color = rows[r][1]
		var c1: Color = rows[r + 1][1]
		var a := Vector3(x0, -3.0, z0)
		var b := Vector3(x1, -3.0, z0)
		var c := Vector3(x1, -3.0, z1)
		var d := Vector3(x0, -3.0, z1)
		verts.append_array([a, d, c, a, c, b])
		colors.append_array([c0, c1, c1, c0, c1, c0])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Anillo montanoso continuo: falda exterior, hombro y cresta irregular.
## Las cumbres miran al centro del valle; la nieve cubre la parte alta.
func _spawn_ridge_ring(
	root: Node3D,
	radius: float,
	base_y: float,
	segs: int,
	rock_col: Color,
	side_base: float,
	side_amp: float,
	north_base: float,
	north_amp: float,
	north_clamp: float
) -> void:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.98
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var base_pts: Array[Vector3] = []
	var shoulder_pts: Array[Vector3] = []
	var ridge_pts: Array[Vector3] = []
	var ridge_h: Array[float] = []
	for i in segs:
		var ang := TAU * float(i) / float(segs)
		var north := clampf(-sin(ang), 0.0, 1.0)
		var nw := north * north
		var waves := sin(ang * 7.0 + 0.7) * 0.58 + sin(ang * 13.0 + 2.1) * 0.4 + sin(ang * 23.0 + 1.3) * 0.2
		var top := lerpf(side_base, north_base, nw) + waves * lerpf(side_amp, north_amp, nw)
		if north > 0.72:
			top = minf(top, north_clamp)
		var ja := ang + _rng.randf_range(-0.022, 0.022)
		var br := radius - 9.0 + _rng.randf_range(-0.8, 0.8)
		var sr := radius - 3.2 + _rng.randf_range(-0.7, 0.7)
		var rr := radius + _rng.randf_range(-1.6, 1.6)
		base_pts.append(Vector3(cos(ja) * br, base_y + _rng.randf_range(-0.4, 0.4), sin(ja) * br))
		shoulder_pts.append(Vector3(
			cos(ja) * sr, lerpf(base_y, top, 0.5) + _rng.randf_range(-0.6, 0.6), sin(ja) * sr
		))
		ridge_pts.append(Vector3(cos(ja) * rr, top, sin(ja) * rr))
		ridge_h.append(top)

	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	for i in segs:
		var j := (i + 1) % segs
		var peak := maxf(ridge_h[i], ridge_h[j])
		_push_wall_tri(verts, normals, colors, base_pts[i], base_pts[j], shoulder_pts[j], rock_col, base_y, peak)
		_push_wall_tri(verts, normals, colors, base_pts[i], shoulder_pts[j], shoulder_pts[i], rock_col, base_y, peak)
		_push_wall_tri(verts, normals, colors, shoulder_pts[i], shoulder_pts[j], ridge_pts[j], rock_col, base_y, peak)
		_push_wall_tri(verts, normals, colors, shoulder_pts[i], ridge_pts[j], ridge_pts[i], rock_col, base_y, peak)

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var ring := MeshInstance3D.new()
	ring.name = "RidgeRing_%d" % int(radius)
	ring.mesh = mesh
	ring.material_override = mat
	root.add_child(ring)


func _push_wall_tri(
	verts: PackedVector3Array,
	normals: PackedVector3Array,
	colors: PackedColorArray,
	a: Vector3,
	b: Vector3,
	c: Vector3,
	rock_col: Color,
	base_y: float,
	peak_y: float
) -> void:
	var centroid := (a + b + c) / 3.0
	var hint := Vector3(-centroid.x, 30.0, -centroid.z).normalized()
	var geom := (b - a).cross(c - a).normalized()
	var normal := geom
	if normal.dot(hint) < 0.0:
		normal = -normal
	# Godot culla caras horarias: el producto cruz debe mirar al reves que
	# la normal de sombreado (que mira al centro del valle).
	if geom.dot(normal) > 0.0:
		var swap := b
		b = c
		c = swap
	verts.append_array([a, b, c])
	normals.append_array([normal, normal, normal])
	var rel_h := clampf((centroid.y - base_y) / maxf(1.0, peak_y - base_y), 0.0, 1.0)
	var snow_amt := smoothstep(0.5, 0.82, rel_h) * clampf(0.55 + normal.y * 0.75, 0.0, 1.0)
	snow_amt = clampf(snow_amt + smoothstep(0.78, 0.95, rel_h) * 0.35, 0.0, 1.0)
	var tone := rock_col.lerp(MOUNTAIN_SNOW, snow_amt)
	tone = tone.lightened(_rng.randf_range(-0.035, 0.055))
	colors.append_array([tone, tone, tone])


# --- Cielo crepuscular y aurora ---

func _build_twilight_backdrop() -> void:
	var steps := 72
	var radius := BACKDROP_RADIUS
	# Filas pensadas para la banda visible sobre el paso norte (y -22..-14
	# en el radio del fondo): resplandor calido en el horizonte, violeta
	# arriba y azul profundo en lo alto.
	var rows := [
		[-40.0, Color("#4A2E62")],
		[-28.0, Color("#7A3E70")],
		[-26.0, Color("#B2507A")],
		[-24.6, Color("#DA6880")],
		[-23.6, Color("#F0847C")],
		[-22.8, Color("#F79278")],
		[-21.8, Color("#EE847E")],
		[-20.6, Color("#D06E8E")],
		[-19.2, Color("#A65C9A")],
		[-17.8, Color("#76509C")],
		[-16.4, Color("#4C448E")],
		[-15.0, Color("#30367C")],
		[-13.4, Color("#222A66")],
		[-11.0, Color("#1A2254")],
		[-6.0, Color("#141B44")],
		[6.0, Color("#0C1230")],
		[30.0, Color("#080B22")],
	]
	var verts := PackedVector3Array()
	var colors := PackedColorArray()
	for row in range(rows.size() - 1):
		var y0: float = rows[row][0]
		var y1: float = rows[row + 1][0]
		var c0: Color = rows[row][1]
		var c1: Color = rows[row + 1][1]
		for i in steps:
			var a0 := TAU * float(i) / float(steps)
			var a1 := TAU * float(i + 1) / float(steps)
			var p00 := Vector3(cos(a0) * radius, y0, sin(a0) * radius)
			var p10 := Vector3(cos(a1) * radius, y0, sin(a1) * radius)
			var p01 := Vector3(cos(a0) * radius, y1, sin(a0) * radius)
			var p11 := Vector3(cos(a1) * radius, y1, sin(a1) * radius)
			verts.append_array([p00, p10, p11, p00, p11, p01])
			colors.append_array([c0, c0, c1, c0, c1, c1])

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var backdrop := MeshInstance3D.new()
	backdrop.name = "TwilightBackdrop"
	backdrop.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.disable_fog = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	backdrop.material_override = mat
	backdrop.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(backdrop)

	_build_aurora(AURORA_RADIUS)


func _build_aurora(base_radius: float) -> void:
	var verts := PackedVector3Array()
	var colors := PackedColorArray()
	for curtain in 3:
		var cols := 40
		var radius := base_radius - float(curtain) * 1.6
		var base_y := -16.2 + float(curtain) * 0.5
		var span := 0.62 - float(curtain) * 0.07
		var phase := 1.4 + float(curtain) * 2.1
		var prev_pts: Array[Vector3] = []
		var prev_cols: Array[Color] = []
		for i in cols + 1:
			var t := float(i) / float(cols)
			var ang := lerpf(-span, span, t)
			var wave := sin(float(i) * 0.85 + phase) * 0.4 + sin(float(i) * 0.33 + phase * 0.6) * 0.35
			var y_bot := base_y + wave
			var y_mid := y_bot + 2.6 + sin(float(i) * 0.55 + phase) * 0.45
			var y_top := y_mid + 2.6 + float(curtain) * 0.25
			var sx := sin(ang) * radius
			var sz := -cos(ang) * radius
			var fade := sin(t * PI)
			fade = clampf(fade * 1.35, 0.0, 1.0)
			var col_bot := Color(0.2, 0.9, 0.6, 0.0)
			var streak := 0.62 + 0.38 * sin(float(i) * 1.7 + phase * 1.3)
			var col_mid := Color(0.26, 0.96, 0.7, 0.26 * fade * streak)
			var col_top := Color(0.52, 0.42, 0.96, 0.0)
			var pts: Array[Vector3] = [
				Vector3(sx, y_bot, sz), Vector3(sx, y_mid, sz), Vector3(sx, y_top, sz)
			]
			var cols3: Array[Color] = [col_bot, col_mid, col_top]
			if i > 0:
				for r in 2:
					var a0 := prev_pts[r]
					var a1 := prev_pts[r + 1]
					var b0 := pts[r]
					var b1 := pts[r + 1]
					var ac0 := prev_cols[r]
					var ac1 := prev_cols[r + 1]
					var bc0 := cols3[r]
					var bc1 := cols3[r + 1]
					verts.append_array([a0, a1, b1, a0, b1, b0])
					colors.append_array([ac0, ac1, bc1, ac0, bc1, bc0])
			prev_pts = pts
			prev_cols = cols3

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var aurora := MeshInstance3D.new()
	aurora.name = "Aurora"
	aurora.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.disable_fog = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	aurora.material_override = mat
	aurora.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(aurora)


# --- Estanque congelado e isla ---

func _build_pond() -> void:
	var rings := 7
	var segs := 46
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	for j in segs:
		var a0 := TAU * float(j) / float(segs)
		var a1 := TAU * float(j + 1) / float(segs)
		for r in rings:
			var r0 := float(r) / float(rings)
			var r1 := float(r + 1) / float(rings)
			var p_in0 := _pond_point(a0, r0)
			var p_in1 := _pond_point(a1, r0)
			var p_out1 := _pond_point(a1, r1)
			var p_out0 := _pond_point(a0, r1)
			var uv_in0 := Vector2(0.5 + cos(a0) * r0 * 0.5, 0.5 + sin(a0) * r0 * 0.5)
			var uv_in1 := Vector2(0.5 + cos(a1) * r0 * 0.5, 0.5 + sin(a1) * r0 * 0.5)
			var uv_out1 := Vector2(0.5 + cos(a1) * r1 * 0.5, 0.5 + sin(a1) * r1 * 0.5)
			var uv_out0 := Vector2(0.5 + cos(a0) * r1 * 0.5, 0.5 + sin(a0) * r1 * 0.5)
			_push_quad(
				verts, normals, uvs, p_in0, p_in1, p_out1, p_out0,
				uv_in0, uv_in1, uv_out1, uv_out0, Vector3.UP
			)

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

	var pond := MeshInstance3D.new()
	pond.name = "FrozenPond"
	pond.mesh = mesh
	var mat := ShaderMaterial.new()
	mat.shader = POND_SHADER
	pond.material_override = mat
	pond.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(pond)


func _pond_point(angle: float, r: float) -> Vector3:
	return Vector3(
		POND_CENTER.x + cos(angle) * POND_RX * r,
		ICE_Y,
		POND_CENTER.y + sin(angle) * POND_RZ * r
	)


## Isla nevada facetada sobre el hielo, con el abeto gigante en la cima.
func _build_island() -> void:
	var segs := 15
	var ring_defs := [[1.04, -0.20], [0.82, 0.07], [0.46, 0.185]]
	var rings: Array = []
	for rd in ring_defs:
		var rr: float = rd[0]
		var ry: float = rd[1]
		var pts: Array[Vector3] = []
		for i in segs:
			var a := TAU * float(i) / float(segs) + _rng.randf_range(-0.08, 0.08)
			var jr := _rng.randf_range(0.93, 1.07)
			var jy := _rng.randf_range(-0.025, 0.025)
			pts.append(Vector3(
				POND_CENTER.x + cos(a) * rr * jr,
				ry + jy if rr < 1.0 else ry,
				POND_CENTER.y + sin(a) * rr * jr
			))
		rings.append(pts)
	var apex := Vector3(POND_CENTER.x + 0.03, 0.22, POND_CENTER.y - 0.02)

	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	for ri in rings.size() - 1:
		var inner: Array[Vector3] = rings[ri]
		var outer: Array[Vector3] = rings[ri + 1]
		for i in segs:
			var i1 := (i + 1) % segs
			_push_island_tri(verts, normals, colors, inner[i], outer[i], outer[i1])
			_push_island_tri(verts, normals, colors, inner[i], outer[i1], inner[i1])
	var top: Array[Vector3] = rings[rings.size() - 1]
	for i in segs:
		var i1 := (i + 1) % segs
		_push_island_tri(verts, normals, colors, top[i], apex, top[i1])

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

	var island := MeshInstance3D.new()
	island.name = "SnowIsland"
	island.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.88
	island.material_override = mat
	add_child(island)


func _push_island_tri(
	verts: PackedVector3Array,
	normals: PackedVector3Array,
	colors: PackedColorArray,
	a: Vector3,
	b: Vector3,
	c: Vector3
) -> void:
	var centroid := (a + b + c) / 3.0
	var outward := Vector3(centroid.x - POND_CENTER.x, 0.75, centroid.z - POND_CENTER.y).normalized()
	var geom := (b - a).cross(c - a)
	if geom.dot(outward) > 0.0:
		var swap := b
		b = c
		c = swap
	verts.append_array([a, b, c])
	normals.append_array([outward, outward, outward])
	var tone := SNOW_MID.lerp(SNOW_LIGHT, _rng.randf_range(0.15, 0.85))
	colors.append_array([tone, tone, tone])


# --- Calzada helada + cordones ---

func _build_road() -> void:
	var path := get_node_or_null("../EnemyPath") as Path3D
	if path == null or path.curve == null:
		return
	var curve := path.curve
	var length := curve.get_baked_length()
	var step := 0.72
	var road_y := 0.07
	var skirt_y := -0.20
	var width := ROAD_HALF_WIDTH * 2.0

	var samples: Array[Vector3] = []
	var sides: Array[Vector3] = []
	var dists: Array[float] = []
	var d := 0.0
	while d < length:
		samples.append(curve.sample_baked(d))
		var ahead := curve.sample_baked(minf(d + 0.12, length))
		var behind := curve.sample_baked(maxf(d - 0.12, 0.0))
		var dir := ahead - behind
		dir.y = 0.0
		if dir.length_squared() < 0.000001:
			dir = Vector3.RIGHT
		dir = dir.normalized()
		sides.append(Vector3(-dir.z, 0.0, dir.x))
		dists.append(d)
		d += step
	samples.append(curve.sample_baked(length))
	var tail := samples[samples.size() - 1] - samples[samples.size() - 2]
	tail.y = 0.0
	tail = tail.normalized()
	sides.append(Vector3(-tail.z, 0.0, tail.x))
	dists.append(length)

	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var curb_transforms: Array[Transform3D] = []
	var curb_colors: Array[Color] = []

	# Prolongacion trasera a traves del portal de hielo.
	var head_dir := samples[1] - samples[0]
	head_dir.y = 0.0
	head_dir = head_dir.normalized()
	var ext_dir := -head_dir
	var ext_side := sides[0]
	var ext_len := 3.9
	var ext_from := samples[0]
	var ext_road_y := road_y + 0.005
	var near_a := Vector3(ext_from.x, ext_road_y, ext_from.z)
	var far_b := Vector3(ext_from.x + ext_dir.x * ext_len, ext_road_y, ext_from.z + ext_dir.z * ext_len)
	var ext_la := near_a + ext_side * ROAD_HALF_WIDTH
	var ext_lb := far_b + ext_side * ROAD_HALF_WIDTH
	var ext_rb := far_b - ext_side * ROAD_HALF_WIDTH
	var ext_ra := near_a - ext_side * ROAD_HALF_WIDTH
	_push_quad(
		verts, normals, uvs, ext_la, ext_lb, ext_rb, ext_ra,
		Vector2(0.0, 0.0), Vector2(0.0, -ext_len), Vector2(width, -ext_len), Vector2(width, 0.0),
		Vector3.UP
	)
	_push_quad(
		verts, normals, uvs,
		ext_la, Vector3(ext_la.x, skirt_y, ext_la.z),
		Vector3(ext_lb.x, skirt_y, ext_lb.z), ext_lb,
		Vector2(0.0, 0.0), Vector2(0.0, 0.0), Vector2(0.0, -ext_len), Vector2(0.0, -ext_len),
		ext_side
	)
	_push_quad(
		verts, normals, uvs,
		Vector3(ext_ra.x, skirt_y, ext_ra.z), ext_ra, ext_rb,
		Vector3(ext_rb.x, skirt_y, ext_rb.z),
		Vector2(width, 0.0), Vector2(width, 0.0), Vector2(width, -ext_len), Vector2(width, -ext_len),
		-ext_side
	)

	for i in samples.size() - 1:
		var a := samples[i]
		var b := samples[i + 1]
		var side_a := sides[i]
		var side_b := sides[i + 1]
		var v0 := dists[i]
		var v1 := dists[i + 1]
		var pa := Vector3(a.x, road_y, a.z)
		var pb := Vector3(b.x, road_y, b.z)
		var left_a := pa + side_a * ROAD_HALF_WIDTH
		var left_b := pb + side_b * ROAD_HALF_WIDTH
		var right_b := pb - side_b * ROAD_HALF_WIDTH
		var right_a := pa - side_a * ROAD_HALF_WIDTH
		_push_quad(
			verts, normals, uvs, left_a, left_b, right_b, right_a,
			Vector2(0.0, v0), Vector2(0.0, v1), Vector2(width, v1), Vector2(width, v0),
			Vector3.UP
		)
		_push_quad(
			verts, normals, uvs,
			left_a, Vector3(left_a.x, skirt_y, left_a.z),
			Vector3(left_b.x, skirt_y, left_b.z), left_b,
			Vector2(0.0, v0), Vector2(0.0, v0), Vector2(0.0, v1), Vector2(0.0, v1),
			side_a
		)
		_push_quad(
			verts, normals, uvs,
			Vector3(right_a.x, skirt_y, right_a.z), right_a, right_b,
			Vector3(right_b.x, skirt_y, right_b.z),
			Vector2(width, v0), Vector2(width, v0), Vector2(width, v1), Vector2(width, v1),
			-side_a
		)

		var mid_dir := b - a
		mid_dir.y = 0.0
		if mid_dir.length_squared() < 0.000001:
			continue
		var slab_basis := Basis(Vector3.UP, atan2(mid_dir.x, mid_dir.z))
		for s: float in [-1.0, 1.0]:
			var off_a := a + side_a * (ROAD_HALF_WIDTH + 0.16) * s
			var off_b := b + side_b * (ROAD_HALF_WIDTH + 0.16) * s
			if (off_b - off_a).length() < step * 0.55:
				continue
			var pos := Vector3((off_a.x + off_b.x) * 0.5, -0.02, (off_a.z + off_b.z) * 0.5)
			curb_transforms.append(Transform3D(slab_basis, pos))
			var tone := CURB_TONES[i % CURB_TONES.size()]
			curb_colors.append(tone.lightened(_hash2(pos.x, pos.z) * 0.08))

	var road := MeshInstance3D.new()
	road.name = "FrozenRoad"
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	road.mesh = mesh
	var mat := ShaderMaterial.new()
	mat.shader = ROAD_SHADER
	road.material_override = mat
	add_child(road)

	_build_curbs(curb_transforms, curb_colors)


func _build_curbs(transforms: Array[Transform3D], colors: Array[Color]) -> void:
	if transforms.is_empty():
		return
	var box := BoxMesh.new()
	box.size = Vector3(0.24, 0.22, 0.6)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = box
	mm.instance_count = transforms.size()
	for i in transforms.size():
		mm.set_instance_transform(i, transforms[i])
		mm.set_instance_color(i, colors[i])
	var curbs := MultiMeshInstance3D.new()
	curbs.name = "RoadCurbs"
	curbs.multimesh = mm
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.82
	curbs.material_override = mat
	add_child(curbs)


func _push_quad(
	verts: PackedVector3Array,
	normals: PackedVector3Array,
	uvs: PackedVector2Array,
	a: Vector3,
	b: Vector3,
	c: Vector3,
	d: Vector3,
	uv_a: Vector2,
	uv_b: Vector2,
	uv_c: Vector2,
	uv_d: Vector2,
	shade_normal: Vector3
) -> void:
	_push_tri(verts, normals, uvs, a, b, c, uv_a, uv_b, uv_c, shade_normal)
	_push_tri(verts, normals, uvs, a, c, d, uv_a, uv_c, uv_d, shade_normal)


func _push_tri(
	verts: PackedVector3Array,
	normals: PackedVector3Array,
	uvs: PackedVector2Array,
	a: Vector3,
	b: Vector3,
	c: Vector3,
	uv_a: Vector2,
	uv_b: Vector2,
	uv_c: Vector2,
	shade_normal: Vector3
) -> void:
	if (b - a).cross(c - a).dot(shade_normal) > 0.0:
		var swap := b
		b = c
		c = swap
		var swap_uv := uv_b
		uv_b = uv_c
		uv_c = swap_uv
	verts.append_array([a, b, c])
	normals.append_array([shade_normal, shade_normal, shade_normal])
	uvs.append_array([uv_a, uv_b, uv_c])


# --- Bastiones de los BuildSlots ---

func _dress_bastions() -> void:
	var slots := get_node_or_null("../BuildSlots") as Node3D
	if slots == null:
		return
	var root := Node3D.new()
	root.name = "BastionPads"
	add_child(root)
	for i in slots.get_child_count():
		var slot := slots.get_child(i) as Node3D
		if slot == null:
			continue
		var pad := BASTION_SCENE.instantiate() as Node3D
		pad.name = "BastionPad%d" % (i + 1)
		pad.position = slot.position
		var s := 0.77 + float(i % 4) * 0.012
		pad.scale = Vector3.ONE * s
		pad.rotation.y = _rng.randf_range(0.0, TAU)
		root.add_child(pad)
		var visual := slot.get_node_or_null("Visual") as Node3D
		if visual != null:
			visual.visible = false
		var ring := slot.get_node_or_null("Ring") as Node3D
		if ring != null:
			ring.position.y = 0.24


# --- Portal de hielo (spawn oeste) ---

func _build_ice_gate() -> void:
	var root := Node3D.new()
	root.name = "IceGate"
	add_child(root)

	var path := get_node_or_null("../EnemyPath") as Path3D
	var start := Vector3(-11.4, 0.0, -9.5)
	var dir := Vector3(0.989, 0.0, 0.146)
	if path != null and path.curve != null:
		start = path.curve.sample_baked(0.0)
		var ahead := path.curve.sample_baked(0.6)
		dir = ahead - start
		dir.y = 0.0
		if dir.length_squared() > 0.000001:
			dir = dir.normalized()
	var gate_pos := start - dir * 2.4
	var yaw := atan2(dir.x, dir.z)

	var gate_root := Node3D.new()
	gate_root.position = Vector3(gate_pos.x, -0.03, gate_pos.z)
	gate_root.rotation.y = yaw
	root.add_child(gate_root)
	_place(GATE_SCENE, gate_root, Vector3.ZERO, 0.0, 1.0)

	# Faroles calidos del portal + resplandor frio del arco.
	for sx: float in [-1.0, 1.0]:
		_add_omni(gate_root, Vector3(sx * 2.42, 3.25, 0.0), Color(1.0, 0.72, 0.36), 1.15, 6.0)
	_add_omni(gate_root, Vector3(0.0, 3.3, 0.0), Color(0.42, 0.78, 1.0), 1.9, 9.5)
	_add_omni(gate_root, Vector3(0.0, 0.9, 0.0), Color(0.5, 0.82, 1.0), 0.8, 5.0)

	var side := Vector3(-dir.z, 0.0, dir.x)
	var crystal_a := gate_pos + side * 5.0 - dir * 1.3
	var crystal_b := gate_pos - side * 5.0 + dir * 1.4
	_place_on_terrain(ICE_SCENE, root, crystal_a.x, crystal_a.z, 0.5, 1.1)
	_place_on_terrain(ICE_SCENE, root, crystal_b.x, crystal_b.z, -0.9, 0.95)

	# Rocas y pinos enmarcando el portal.
	_place_on_terrain(BOULDER_SCENE, root, -15.2, -12.8, 0.4, 1.1)
	_place_on_terrain(BOULDER_SCENE, root, -11.0, -14.8, -0.6, 0.95)
	_place_on_terrain(PINE_TALL_SCENE, root, -16.5, -13.8, 0.3, 0.9)
	_place_on_terrain(PINE_HERO_SCENE, root, -17.2, -10.8, 1.2, 0.85)


# --- Patio de la ciudadela ---

func _build_citadel_court() -> void:
	var base := get_node_or_null("../Base") as Node3D
	var base_pos := Vector3(2.2, 0.0, 9.4)
	var base_yaw := 1.419
	if base != null:
		base_pos = base.position
		base_yaw = base.rotation.y
	var base_basis := Basis(Vector3.UP, base_yaw)
	var root := Node3D.new()
	root.name = "CitadelCourt"
	add_child(root)

	var half := Vector2(2.35, 1.95)
	var center := Vector3(base_pos.x, 0.0, base_pos.z)

	# Losa de piedra helada bajo el torreon.
	var slab := MeshInstance3D.new()
	var slab_mesh := BoxMesh.new()
	slab_mesh.size = Vector3(half.x * 2.0 + 0.2, 0.16, half.y * 2.0 + 0.2)
	slab.mesh = slab_mesh
	slab.position = center + Vector3(0.0, -0.045, 0.0)
	slab.rotation.y = base_yaw
	var slab_mat := StandardMaterial3D.new()
	slab_mat.albedo_color = Color("#46526B")
	slab_mat.roughness = 0.95
	slab.material_override = slab_mat
	root.add_child(slab)

	var transforms: Array[Transform3D] = []
	var cols: Array[Color] = []
	var tones: Array[Color] = [
		Color("#5C6880"), Color("#556078"), Color("#64708A"), Color("#4E5A71")
	]
	var pitch := Vector2(1.08, 0.78)
	for r in 5:
		for c in 5:
			var offset := 0.0 if r % 2 == 0 else pitch.x * 0.5
			var lx := -half.x + pitch.x * (float(c) + 0.5) + offset - 0.15
			var lz := -half.y + pitch.y * (float(r) + 0.5)
			if lx + 0.5 > half.x or lx - 0.5 < -half.x:
				continue
			var world_pos := center + base_basis * Vector3(lx, 0.052, lz)
			transforms.append(Transform3D(base_basis, world_pos))
			cols.append(tones[(r * 3 + c) % tones.size()])

	var tile := BoxMesh.new()
	tile.size = Vector3(1.0, 0.04, 0.7)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = tile
	mm.instance_count = transforms.size()
	for i in transforms.size():
		mm.set_instance_transform(i, transforms[i])
		mm.set_instance_color(i, cols[i])
	var paving := MultiMeshInstance3D.new()
	paving.multimesh = mm
	var paving_mat := StandardMaterial3D.new()
	paving_mat.vertex_color_use_as_albedo = true
	paving_mat.vertex_color_is_srgb = true
	paving_mat.roughness = 0.88
	paving.material_override = paving_mat
	root.add_child(paving)

	var trim_mat := StandardMaterial3D.new()
	trim_mat.albedo_color = Color("#74829C")
	trim_mat.roughness = 0.9
	var trims := [
		[Vector3(half.x * 2.0 + 0.2, 0.12, 0.2), Vector3(0.0, 0.03, -half.y - 0.0)],
		[Vector3(half.x * 2.0 + 0.2, 0.12, 0.2), Vector3(0.0, 0.03, half.y + 0.0)],
		[Vector3(0.2, 0.12, half.y * 2.0 + 0.2), Vector3(-half.x, 0.03, 0.0)],
		[Vector3(0.2, 0.12, half.y * 2.0 + 0.2), Vector3(half.x, 0.03, 0.0)],
	]
	for entry: Array in trims:
		var trim := MeshInstance3D.new()
		var trim_mesh := BoxMesh.new()
		trim_mesh.size = entry[0]
		trim.mesh = trim_mesh
		trim.position = center + base_basis * (entry[1] as Vector3)
		trim.rotation.y = base_yaw
		trim.material_override = trim_mat
		root.add_child(trim)

	# Braseros de escarcha y pinos flanqueando el torreon.
	for sx: float in [-1.0, 1.0]:
		var braz_local := Vector3(sx * 2.4, 0.0, 2.6)
		var braz_world := center + basis * braz_local
		var by := get_terrain_height(braz_world.x, braz_world.z)
		_place(BRAZIER_SCENE, root, Vector3(braz_world.x, by - 0.04, braz_world.z), 0.0, 1.0)
		_add_omni(root, Vector3(braz_world.x, by + 1.35, braz_world.z), Color(0.45, 0.78, 1.0), 1.0, 5.5)

		var pole := sx * 2.9 + (0.3 if sx > 0.0 else 0.0)
		var lane := -0.2 if sx > 0.0 else 1.9
		var pine_local := Vector3(pole, 0.0, lane)
		var pine_world := center + basis * pine_local
		var py := get_terrain_height(pine_world.x, pine_world.z)
		_place(PINE_HERO_SCENE, root, Vector3(pine_world.x, py - 0.12, pine_world.z), sx * 0.8, 1.0)

	# Luz calida del torreon y acento frio en la puerta.
	_add_omni(root, center + base_basis * Vector3(0.0, 2.5, -0.6), Color(1.0, 0.74, 0.4), 1.5, 8.0)
	_add_omni(root, center + base_basis * Vector3(0.0, 1.7, -1.4), Color(0.45, 0.78, 1.0), 0.55, 4.5)


# --- Aldea de invierno y props ---

func _build_village() -> void:
	var root := Node3D.new()
	root.name = "Village"
	add_child(root)

	var cabins := [
		[-10.4, 10.8, -0.38, 0.95],
		[-6.3, 11.4, -0.70, 0.90],
		[9.0, 8.6, -0.30, 0.92],
	]
	for entry: Array in cabins:
		var x: float = entry[0]
		var z: float = entry[1]
		var yaw: float = entry[2]
		var s: float = entry[3]
		var y := get_terrain_height(x, z) - 0.06
		_place(CABIN_SCENE, root, Vector3(x, y, z), yaw, s)
		var front := Vector3(sin(yaw), 0.0, cos(yaw))
		var win_pos := Vector3(x + front.x * 1.9, y + 1.35, z + front.z * 1.9)
		_add_omni(root, win_pos, Color(1.0, 0.68, 0.34), 1.35, 6.2)

	var snowmen := [
		[-12.6, 8.0, -0.55, 1.0],
		[-3.0, 12.0, 0.35, 1.05],
		[11.6, 10.8, -0.45, 0.98],
	]
	for entry: Array in snowmen:
		var x: float = entry[0]
		var z: float = entry[1]
		var yaw: float = entry[2]
		var s: float = entry[3]
		var y := get_terrain_height(x, z) - 0.04
		_place(SNOWMAN_SCENE, root, Vector3(x, y, z), yaw, s)

	var gifts := [
		[-8.4, 9.8, 0.55, 0.9],
		[6.4, 11.4, -0.35, 0.95],
		[7.0, 7.2, 1.05, 0.85],
	]
	for entry: Array in gifts:
		var x: float = entry[0]
		var z: float = entry[1]
		var yaw: float = entry[2]
		var s: float = entry[3]
		var y := get_terrain_height(x, z) - 0.04
		_place(GIFT_SCENE, root, Vector3(x, y, z), yaw, s)


## Abeto gigante sobre la isla del estanque y un regalo a sus pies.
func _build_centerpiece() -> void:
	var root := Node3D.new()
	root.name = "Centerpiece"
	add_child(root)
	var tree_pos := Vector3(POND_CENTER.x, 0.12, POND_CENTER.y)
	_place(XMAS_TREE_SCENE, root, tree_pos, 0.35, 0.78)
	_place(GIFT_SCENE, root, Vector3(POND_CENTER.x + 0.48, 0.11, POND_CENTER.y + 0.32), 0.7, 0.46)
	_add_omni(root, Vector3(tree_pos.x, 3.4, tree_pos.z), Color(1.0, 0.76, 0.42), 1.7, 9.5)
	_add_omni(root, Vector3(tree_pos.x, 1.5, tree_pos.z), Color(0.42, 0.8, 1.0), 0.95, 6.5)


func _build_lanterns() -> void:
	var root := Node3D.new()
	root.name = "FrostLanterns"
	add_child(root)
	var spots := [
		[0.2, -11.5, 0.0],
		[-15.6, 1.2, 0.3],
		[13.9, -1.0, PI],
		[-0.6, -13.4, 0.0],
	]
	for entry: Array in spots:
		var x: float = entry[0]
		var z: float = entry[1]
		var yaw: float = entry[2]
		var y := get_terrain_height(x, z) - 0.06
		_place(LANTERN_SCENE, root, Vector3(x, y, z), yaw, 1.0)
		var arm := Vector3(cos(yaw), 0.0, -sin(yaw)) * 0.48
		_add_omni(root, Vector3(x + arm.x, y + 1.72, z + arm.z), Color(0.62, 0.86, 1.0), 1.2, 6.5)


func _build_forest() -> void:
	var root := Node3D.new()
	root.name = "Forest"
	add_child(root)
	var pines := [
		[-15.8, -8.0, false, 1.0],
		[-17.0, -3.5, true, 1.05],
		[-16.0, 6.6, false, 1.0],
		[-14.8, 8.9, true, 1.05],
		[-15.5, 11.8, false, 0.98],
		[-12.8, 14.2, true, 1.0],
		[15.6, -9.6, false, 1.0],
		[16.2, -2.0, true, 1.05],
		[15.4, 5.4, false, 1.0],
		[14.8, 11.8, true, 1.05],
		[12.2, 13.4, false, 1.0],
		[-9.0, -16.0, true, 1.05],
		[-1.0, -17.0, false, 0.95],
		[6.0, -16.4, true, 1.05],
		[10.5, -15.2, false, 1.0],
		[-12.0, -15.2, false, 1.0],
		[0.6, 13.6, true, 1.05],
		[-13.0, 12.8, false, 1.0],
	]
	for i in pines.size():
		var entry: Array = pines[i]
		var x: float = entry[0]
		var z: float = entry[1]
		var hero: bool = entry[2]
		var s: float = entry[3]
		var scene := PINE_HERO_SCENE if hero else PINE_TALL_SCENE
		var y := get_terrain_height(x, z) - 0.14
		_place(scene, root, Vector3(x, y, z), _rng.randf_range(0.0, TAU), s)

	# Pinos sueltos y pequenos grupos en las laderas y montanas del valle,
	# para que la vegetacion no quede solo pegada al camino.
	var hill_pines := [
		[-21.5, -17.0, false, 0.95], [-24.0, -13.0, true, 1.05], [-19.5, -22.5, false, 0.9],
		[-26.5, -7.0, true, 1.0], [-22.0, -3.5, false, 0.95], [-27.5, 2.0, true, 1.05],
		[-20.5, 4.8, false, 0.9], [-24.5, 9.0, true, 1.0], [-19.0, 14.5, false, 0.95],
		[-25.5, 16.5, true, 1.05], [-17.5, 20.0, false, 0.9], [-21.5, 24.5, true, 1.0],
		[21.0, -19.0, true, 1.0], [24.5, -15.0, false, 0.95], [19.0, -23.5, true, 0.9],
		[26.0, -8.0, false, 1.0], [21.5, -3.5, true, 1.05], [28.0, 2.5, false, 0.95],
		[20.0, 5.0, true, 1.0], [25.0, 10.5, false, 0.95], [18.5, 15.0, true, 1.0],
		[24.0, 18.0, false, 0.9], [17.0, 22.5, true, 1.0], [21.5, 25.0, false, 0.95],
		[-17.0, -28.0, true, 1.0], [17.0, -27.5, false, 0.95],
		[-26.0, -24.0, false, 0.9], [26.0, -23.0, true, 0.95],
	]
	for entry: Array in hill_pines:
		var hx: float = entry[0]
		var hz: float = entry[1]
		var hhero: bool = entry[2]
		var hs: float = entry[3]
		var hscene := PINE_HERO_SCENE if hhero else PINE_TALL_SCENE
		_place_on_terrain(hscene, root, hx, hz, _rng.randf_range(0.0, TAU), hs)


func _build_rocks_and_crystals() -> void:
	var root := Node3D.new()
	root.name = "Props"
	add_child(root)
	var boulders := [
		[-15.0, -1.2, 1.05],
		[-15.3, 4.9, 0.9],
		[15.4, -14.0, 0.95],
		[14.6, -11.8, 1.15],
		[14.2, 8.8, 1.0],
		[-2.2, 14.4, 0.92],
		[2.0, 15.2, 0.88],
		[-23.0, -19.5, 0.95],
		[-24.5, 12.5, 0.9],
		[22.5, 20.5, 0.85],
		[-9.5, -25.5, 0.8],
		[11.0, -24.8, 0.85],
		[27.5, -10.5, 1.0],
		[-28.0, -3.5, 0.9],
	]
	for entry: Array in boulders:
		var x: float = entry[0]
		var z: float = entry[1]
		var s: float = entry[2]
		_place_on_terrain(BOULDER_SCENE, root, x, z, _rng.randf_range(0.0, TAU), s)

	var crystals := [
		[13.6, -12.6, 0.95],
		[-3.4, -15.8, 0.9],
		[9.2, 13.8, 0.95],
		[-11.4, 13.4, 0.85],
		[-27.0, -10.0, 0.8],
		[26.5, -16.0, 0.85],
		[15.5, -25.5, 0.85],
		[-15.5, -26.0, 0.8],
		[27.0, 14.0, 0.85],
		[-27.0, 8.0, 0.8],
	]
	for entry: Array in crystals:
		var x: float = entry[0]
		var z: float = entry[1]
		var s: float = entry[2]
		_place_on_terrain(ICE_SCENE, root, x, z, _rng.randf_range(0.0, TAU), s)


# --- Particulas ---

func _build_particles() -> void:
	var root := Node3D.new()
	root.name = "Atmosphere"
	add_child(root)

	# Nevada suave sobre todo el valle.
	_spawn_particles(
		root, Vector3(0.0, 7.2, -1.0), Vector3(18.0, 4.0, 15.0), 240, 8.5,
		Color(0.88, 0.94, 1.0), 0.08, 0.75,
		Vector3(0.22, -1.0, 0.08), 18.0, Vector3(0.16, -0.16, 0.05), 0.55
	)
	# Polvo de hielo bajo sobre el estanque.
	_spawn_particles(
		root, Vector3(0.0, 0.7, -5.0), Vector3(4.2, 0.7, 2.8), 46, 6.5,
		Color(0.72, 0.9, 1.0), 0.06, 0.3,
		Vector3(0.1, 0.7, 0.1), 26.0, Vector3(0.0, 0.02, 0.0), 0.9
	)
	# Brasas calidas del abeto.
	_spawn_particles(
		root, Vector3(0.0, 3.2, -5.1), Vector3(2.0, 1.3, 1.5), 28, 5.0,
		Color(1.0, 0.78, 0.36), 0.065, 0.42,
		Vector3(0.0, 1.0, 0.0), 28.0, Vector3(0.0, 0.05, 0.0), 0.5
	)
	# Chispas calidas de la aldea.
	_spawn_particles(
		root, Vector3(-8.4, 2.3, 10.6), Vector3(2.6, 0.8, 1.4), 26, 5.0,
		Color(1.0, 0.72, 0.36), 0.06, 0.38,
		Vector3(0.0, 1.0, 0.0), 28.0, Vector3(0.0, 0.05, 0.0), 0.5
	)
	# Vaho helado del portal.
	_spawn_particles(
		root, Vector3(-12.4, 2.8, -9.7), Vector3(2.2, 1.6, 1.4), 30, 5.5,
		Color(0.55, 0.86, 1.0), 0.07, 0.48,
		Vector3(0.3, 0.8, 0.0), 30.0, Vector3(0.0, 0.03, 0.0), 0.6
	)


func _spawn_particles(
	root: Node3D,
	pos: Vector3,
	extents: Vector3,
	amount: int,
	lifetime: float,
	col: Color,
	size: float,
	speed: float,
	dir: Vector3,
	spread: float,
	gravity: Vector3,
	scale_spread: float
) -> void:
	var particles := GPUParticles3D.new()
	particles.position = pos
	particles.amount = amount
	particles.lifetime = lifetime
	particles.preprocess = lifetime
	particles.visibility_aabb = AABB(-extents * 3.0, extents * 6.0)

	var pmat := ParticleProcessMaterial.new()
	pmat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pmat.emission_box_extents = extents
	pmat.direction = dir
	pmat.spread = spread
	pmat.initial_velocity_min = speed * 0.4
	pmat.initial_velocity_max = speed
	pmat.gravity = gravity
	pmat.scale_min = 1.0 - scale_spread
	pmat.scale_max = 1.0 + scale_spread
	particles.process_material = pmat

	var quad := QuadMesh.new()
	quad.size = Vector2(size, size)
	var qmat := StandardMaterial3D.new()
	qmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qmat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	qmat.billboard_keep_scale = true
	qmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qmat.albedo_texture = _make_soft_dot_texture(col)
	qmat.emission_enabled = true
	qmat.emission = col
	qmat.emission_energy_multiplier = 1.5
	quad.material = qmat
	particles.draw_pass_1 = quad
	root.add_child(particles)


func _make_soft_dot_texture(col: Color) -> GradientTexture2D:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	gradient.colors = PackedColorArray([
		Color(col.r, col.g, col.b, 1.0),
		Color(col.r, col.g, col.b, 0.45),
		Color(col.r, col.g, col.b, 0.0),
	])
	var tex := GradientTexture2D.new()
	tex.gradient = gradient
	tex.width = 32
	tex.height = 32
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	return tex


# --- Utilidades ---

func _place(
	scene: PackedScene,
	parent: Node3D,
	pos: Vector3,
	rot_y: float = 0.0,
	scale_factor: float = 1.0
) -> Node3D:
	var node := scene.instantiate() as Node3D
	node.position = pos
	node.rotation.y = rot_y
	node.scale = Vector3.ONE * scale_factor
	parent.add_child(node)
	return node


func _place_on_terrain(
	scene: PackedScene,
	parent: Node3D,
	x: float,
	z: float,
	rot_y: float,
	scale_factor: float
) -> Node3D:
	if _near_slot(x, z):
		return null
	var y := get_terrain_height(x, z) - 0.16
	return _place(scene, parent, Vector3(x, y, z), rot_y, scale_factor)


func _gather_slot_points() -> void:
	_slot_points.clear()
	var slots := get_node_or_null("../BuildSlots") as Node3D
	if slots == null:
		return
	for child in slots.get_children():
		var slot := child as Node3D
		if slot != null:
			_slot_points.append(Vector2(slot.position.x, slot.position.z))


func _near_slot(x: float, z: float) -> bool:
	var p := Vector2(x, z)
	for slot in _slot_points:
		if p.distance_squared_to(slot) < SLOT_EXCLUSION * SLOT_EXCLUSION:
			return true
	return false


func _add_omni(
	parent: Node3D,
	pos: Vector3,
	col: Color,
	energy: float,
	range_m: float
) -> void:
	var light := OmniLight3D.new()
	light.position = pos
	light.light_color = col
	light.light_energy = energy
	light.omni_range = range_m
	light.omni_attenuation = 1.2
	light.shadow_enabled = false
	parent.add_child(light)
	_flicker_lights.append(light)
	_flicker_base.append(energy)
	_flicker_phase.append(_rng.randf_range(0.0, TAU))

extends Node3D

## Diorama procedural del Nivel 1 "El Paso del Bastión".
## Construye en runtime el terreno facetado, la garganta del río, la calzada
## empedrada con cordones, los bastiones de los BuildSlots y toda la
## ambientación (portal, puente, ciudadela, vegetación, luces y partículas).

const GATE_SCENE: PackedScene = preload("res://assets/models/env/level_01/arcane_gate.glb")
const OBELISK_SCENE: PackedScene = preload("res://assets/models/env/level_01/arcane_obelisk.glb")
const BASTION_SCENE: PackedScene = preload("res://assets/models/env/level_01/bastion_pad.glb")
const BRIDGE_SCENE: PackedScene = preload("res://assets/models/env/level_01/stone_bridge.glb")
const FRAME_SCENE: PackedScene = preload("res://assets/models/env/level_01/citadel_fortress_frame.glb")
const LANTERN_SCENE: PackedScene = preload("res://assets/models/env/level_01/lantern_post.glb")
const BRAZIER_SCENE: PackedScene = preload("res://assets/models/env/level_01/brazier.glb")
const PINE_HERO_SCENE: PackedScene = preload("res://assets/models/env/level_01/pine_tree_hero.glb")
const PINE_TALL_SCENE: PackedScene = preload("res://assets/models/env/level_01/pine_tree_tall.glb")
const CLIFF_SCENE: PackedScene = preload("res://assets/models/env/level_01/cliff_rock_cluster.glb")
const BOULDER_SCENE: PackedScene = preload("res://assets/models/env/level_01/moss_boulder.glb")
const BANNER_SCENE: PackedScene = preload("res://assets/models/env/level_01/banner_stand.glb")

const WATER_SHADER: Shader = preload("res://shaders/twilight_water.gdshader")
const ROAD_SHADER: Shader = preload("res://shaders/cobble_road.gdshader")

const GORGE_Z: float = -1.5
const GORGE_DEPTH: float = -2.6
const WATER_Y: float = -1.45
const BRIDGE_HALF: float = 3.58
const PLATEAU_Y: float = -0.12
const ROAD_HALF_WIDTH: float = 1.5
const TERRAIN_EXTENT: float = 30.0
const TERRAIN_SUBDIV: int = 32
## Celdas en Z: la grilla se comprime cerca de la garganta del río para
## mantener definición en los bordes del cauce y facetas amplias en las laderas.
const TERRAIN_SUBDIV_Z: int = 36
const GORGE_REFINE: float = 8.5
const WATER_EXTENT: float = TERRAIN_EXTENT + 16.0
## Radio libre obligatorio alrededor de cada bastión: nada de props encima.
const SLOT_EXCLUSION: float = 2.9
const TERRAIN_JITTER: float = 0.20

const GRASS_DARK := Color("#284A30")
const GRASS_MID := Color("#375E36")
const GRASS_LIGHT := Color("#3E6A3C")
const SLATE := Color("#364052")
const SLATE_DARK := Color("#293242")
const RIVERBED := Color("#16222F")
const CURB_TONES: Array[Color] = [Color("#6F6A64"), Color("#615D57")]

var _flicker_lights: Array[OmniLight3D] = []
var _flicker_base: Array[float] = []
var _flicker_phase: Array[float] = []
var _time: float = 0.0
var _rng := RandomNumberGenerator.new()
var _slot_points: Array[Vector2] = []


func _ready() -> void:
	_rng.seed = 1101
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
	_straighten_path_near_bridge()
	_gather_slot_points()
	_build_terrain()
	_build_mountains()
	_build_sunset_backdrop()
	_build_water()
	_build_road()
	_dress_bastions()
	_build_portal()
	_build_bridge_lanterns()
	_build_west_lanterns()
	_build_citadel_court()
	_build_vegetation()
	_build_gorge_rocks()
	_build_particles()


## Endereza el EnemyPath al entrar y salir del puente, con un embudo suave
## para no quebrar la curva justo en las cabezas.
func _straighten_path_near_bridge() -> void:
	var path := get_node_or_null("../EnemyPath") as Path3D
	if path == null or path.curve == null:
		return
	var curve := path.curve
	for i in curve.point_count:
		var p := curve.get_point_position(i)
		var w := smoothstep(7.0, 3.0, absf(p.z - GORGE_Z))
		if w <= 0.0:
			continue
		curve.set_point_position(i, Vector3(lerpf(p.x, 0.0, w), p.y, p.z))
		var pin := curve.get_point_in(i)
		curve.set_point_in(i, Vector3(lerpf(pin.x, 0.0, w), pin.y, pin.z))
		var pout := curve.get_point_out(i)
		curve.set_point_out(i, Vector3(lerpf(pout.x, 0.0, w), pout.y, pout.z))


# --- Terreno ---

func _build_terrain() -> void:
	var root := Node3D.new()
	root.name = "Terrain"
	add_child(root)

	var ground := MeshInstance3D.new()
	ground.name = "FacetedGround"
	ground.mesh = _make_terrain_mesh()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.92
	mat.metallic = 0.0
	ground.material_override = mat
	root.add_child(ground)


func _make_terrain_mesh() -> ArrayMesh:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var road_samples := _path_samples_xz()

	for gz in TERRAIN_SUBDIV_Z:
		for gx in TERRAIN_SUBDIV:
			var p00 := _terrain_grid_point(gx, gz, road_samples)
			var p10 := _terrain_grid_point(gx + 1, gz, road_samples)
			var p01 := _terrain_grid_point(gx, gz + 1, road_samples)
			var p11 := _terrain_grid_point(gx + 1, gz + 1, road_samples)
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


## Vértice de la grilla con jitter determinista en X/Z (mismo valor para las
## esquinas compartidas, así la malla no se abre). Fuera del corredor del
## camino, para romper el damero regular y lograr facetas low-poly orgánicas.
func _terrain_grid_point(gx: int, gz: int, road_samples: PackedVector2Array) -> Vector3:
	var x := -TERRAIN_EXTENT + TERRAIN_EXTENT * 2.0 * float(gx) / float(TERRAIN_SUBDIV)
	var z := _terrain_z(gz)
	var jitter := _grid_jitter(gx, gz)
	var dist := _min_dist_xz(x, z, road_samples)
	var corridor := smoothstep(ROAD_HALF_WIDTH + 2.4, ROAD_HALF_WIDTH + 0.6, dist)
	jitter *= 1.0 - corridor
	var jx := x + jitter.x
	var jz := z + jitter.y
	return Vector3(jx, get_terrain_height(jx, jz), jz)


## Coordenada Z de la grilla: filas más juntas junto a la garganta del río
## (bordes del cauce nítidos) y más amplias hacia las laderas exteriores.
func _terrain_z(gz: int) -> float:
	var t := -TERRAIN_EXTENT + TERRAIN_EXTENT * 2.0 * float(gz) / float(TERRAIN_SUBDIV_Z)
	var r := t - GORGE_Z
	var q := (r / GORGE_REFINE) * (r / GORGE_REFINE)
	return GORGE_Z + r * (1.0 - 0.45 * exp(-q))


func _grid_jitter(gx: int, gz: int) -> Vector2:
	var a := _hash2(float(gx) * 1.731 + 0.17, float(gz) * 0.917 + 0.53)
	var b := _hash2(float(gx) * 0.613 + 2.71, float(gz) * 1.397 + 1.29)
	return Vector2((a - 0.5) * TERRAIN_JITTER * 2.0, (b - 0.5) * TERRAIN_JITTER * 2.0)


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
	# Godot culla caras con winding horario: invertimos el orden si hace falta
	# para que el triángulo se vea desde arriba. La normal de sombreado mira +Y.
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


## Centro del cauce: serpentea lejos del puente y pasa recto por -1.5 debajo.
func river_center(x: float) -> float:
	var bridge_fade := smoothstep(4.5, 9.5, absf(x))
	var wander := sin(x * 0.22 + 0.7) * 1.35 + sin(x * 0.55 + 2.1) * 0.4
	return GORGE_Z + wander * bridge_fade


## Ancho orgánico del cauce (semi-ancho).
func river_half_width(x: float) -> float:
	return 2.7 + sin(x * 0.23 + 1.7) * 0.4 + sin(x * 0.09 - 0.4) * 0.25


func get_terrain_height(x: float, z: float) -> float:
	var rim_x := smoothstep(9.5, 18.0, absf(x))
	var rim_n := smoothstep(14.0, 24.0, -z)
	var rim_s := smoothstep(14.5, 24.0, z)
	var rim := clampf(maxf(rim_x, maxf(rim_n, rim_s)), 0.0, 1.0)

	# Paso de montaña abierto detrás del portal: baja el relieve verde para
	# que asome el cielo de atardecer entre las siluetas.
	var pass_notch := smoothstep(20.0, 6.0, absf(x)) * smoothstep(-8.0, -16.0, z)
	# Todo el borde norte (también las laderas a los lados del portal) baja un
	# poco para que la franja superior muestre el cielo crepuscular.
	var north_soft := smoothstep(-6.0, -18.0, z)
	rim *= (1.0 - pass_notch * 0.96) * (1.0 - north_soft * 0.26)

	# Ondas amplias y elegantes: nada de serrucho de alta frecuencia.
	var ridge := 3.15 + sin(x * 0.19 + z * 0.12) * 1.1 + cos(z * 0.24 - x * 0.1) * 0.72
	var h := PLATEAU_Y + rim * ridge
	h += rim * (
		sin(x * 0.43 + 1.1) * cos(z * 0.31 - 0.6) * 0.5
		+ sin(x * 0.17 + z * 0.21 + 2.2) * 0.3
	)

	var half_w := river_half_width(x)
	var gorge_d := absf(z - river_center(x))
	var cut := smoothstep(half_w + 0.9, half_w + 3.6, gorge_d)
	h = lerpf(GORGE_DEPTH, h, cut)

	# Estribos del puente: la meseta sube suave hasta y = 0 justo en las cabezas.
	var head_d := absf(absf(z - GORGE_Z) - BRIDGE_HALF)
	var abutment := smoothstep(1.7, 0.0, head_d) * smoothstep(3.2, 1.9, absf(x))
	h = lerpf(h, maxf(h, 0.0), abutment)

	# Desfiladero: hunde el paso detrás del portal para que asome el atardecer.
	h -= pass_notch * 2.2
	return h


func _terrain_color(centroid: Vector3, normal: Vector3) -> Color:
	var noise := _hash2(centroid.x * 0.5, centroid.z * 0.5)
	if centroid.y < -2.9:
		return RIVERBED.lerp(Color("#22303F"), noise * 0.4)

	# Transición amplia y suave entre verdes: sin variación brusca por triángulo.
	var meadow := 0.5 + 0.5 * sin(centroid.x * 0.11 + centroid.z * 0.07)
	meadow *= 0.5 + 0.5 * cos(centroid.z * 0.09 - centroid.x * 0.05)
	var grass := GRASS_DARK.lerp(GRASS_MID, 0.25 + meadow * 0.75)
	grass = grass.lerp(GRASS_LIGHT, smoothstep(1.4, 4.8, centroid.y) * 0.3)
	var slope := 1.0 - clampf(normal.y, 0.0, 1.0)
	var rock := SLATE.lerp(SLATE_DARK, noise * 0.6)
	var deep := clampf((-centroid.y - 1.05) * 0.6, 0.0, 1.0)
	var blend := clampf(smoothstep(0.34, 0.8, slope) + deep, 0.0, 1.0)
	return grass.lerp(rock, blend)


func _hash2(x: float, z: float) -> float:
	var n := sin(x * 12.9898 + z * 78.233) * 43758.5453
	return n - floor(n)


# --- Montañas lejanas ---

func _build_mountains() -> void:
	var root := Node3D.new()
	root.name = "MountainRing"
	add_child(root)

	var skirt := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(190.0, 190.0)
	skirt.mesh = plane
	var skirt_mat := StandardMaterial3D.new()
	skirt_mat.albedo_color = Color("#1B2233")
	skirt_mat.roughness = 1.0
	skirt.material_override = skirt_mat
	skirt.position = Vector3(0.0, -3.2, 0.0)
	root.add_child(skirt)

	_spawn_mountain_layer(root, 30.0, 20, 5.0, 10.0, Color("#242B3D"), -1.8, 7)
	_spawn_mountain_layer(root, 46.0, 24, 10.0, 18.0, Color("#3B384F"), -3.0, 8)


func _spawn_mountain_layer(
	root: Node3D,
	radius: float,
	count: int,
	hmin: float,
	hmax: float,
	col: Color,
	y_base: float,
	segs: int
) -> void:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.98
	for i in count:
		var ang := TAU * float(i) / float(count) + _rng.randf_range(-0.07, 0.07)
		var h := _rng.randf_range(hmin, hmax)
		# Claro al norte: sin picos en el abanico del portal para que asome
		# el cielo de atardecer entre las siluetas laterales.
		var north := clampf(-sin(ang), 0.0, 1.0)
		h *= 1.0 - north * north * 0.92
		var peak := MeshInstance3D.new()
		peak.mesh = _make_ridge_mesh(segs, h, _rng.randf_range(6.0, 11.0), col)
		peak.material_override = mat
		peak.position = Vector3(cos(ang) * radius, y_base, sin(ang) * radius)
		# Despeje del borde derecho de la cámara de juego: los picos del
		# flanco este se corren afuera en +X para que no asomen triángulos
		# oscuros sobre las colinas verdes del encuadre.
		if cos(ang) > 0.34 and sin(ang) > -0.55:
			peak.position.x += 22.0
		peak.rotation.y = _rng.randf_range(0.0, TAU)
		peak.scale = Vector3(1.0, 1.0, _rng.randf_range(0.75, 1.25))
		root.add_child(peak)


## Pico facetado de silueta asimétrica: anillo base irregular, cintura media
## desplazada y cima descentrada. Caras planas (normal por triángulo) para
## una cordillera low-poly real, sin conos lisos.
func _make_ridge_mesh(segs: int, height: float, base_radius: float, col: Color) -> ArrayMesh:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var ring := PackedVector3Array()
	var waist := PackedVector3Array()
	for k in segs:
		var a := TAU * float(k) / float(segs) + _rng.randf_range(-0.16, 0.16)
		var r := base_radius * _rng.randf_range(0.62, 1.28)
		ring.append(Vector3(cos(a) * r, _rng.randf_range(-0.04, 0.06) * height, sin(a) * r))
		var aw := a + _rng.randf_range(-0.22, 0.22)
		var rw := r * _rng.randf_range(0.32, 0.6)
		waist.append(Vector3(cos(aw) * rw, height * _rng.randf_range(0.36, 0.58), sin(aw) * rw))
	var apex := Vector3(
		_rng.randf_range(-0.32, 0.32) * base_radius,
		height * _rng.randf_range(0.88, 1.04),
		_rng.randf_range(-0.32, 0.32) * base_radius
	)
	for k in segs:
		var n1 := (k + 1) % segs
		_push_ridge_tri(verts, normals, colors, ring[k], ring[n1], waist[n1], col)
		_push_ridge_tri(verts, normals, colors, ring[k], waist[n1], waist[k], col)
		_push_ridge_tri(verts, normals, colors, waist[k], waist[n1], apex, col)

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _push_ridge_tri(
	verts: PackedVector3Array,
	normals: PackedVector3Array,
	colors: PackedColorArray,
	a: Vector3,
	b: Vector3,
	c: Vector3,
	col: Color
) -> void:
	var normal := (b - a).cross(c - a).normalized()
	var centroid := (a + b + c) / 3.0
	if normal.dot(Vector3(centroid.x, 0.0, centroid.z)) < 0.0:
		var swap := b
		b = c
		c = swap
		normal = -normal
	verts.append_array([a, b, c])
	normals.append_array([normal, normal, normal])
	var tone := col.lightened(_rng.randf_range(-0.05, 0.09))
	colors.append_array([tone, tone, tone])


## Cielo de atardecer pintado detrás de la cordillera: la cámara mira hacia
## abajo y nunca vería el horizonte real, así que el gradiente cobre-índigo
## se dibuja en un anillo lejano para asomar entre los picos.
func _build_sunset_backdrop() -> void:
	var steps := 72
	var radius := 62.0
	var rows := [
		[-10.0, Color("#2A2238")],
		[-3.0, Color("#5A3440")],
		[0.0, Color("#B85F45")],
		[4.0, Color("#FF9A55")],
		[9.0, Color("#E86A4A")],
		[14.0, Color("#A8554A")],
		[20.0, Color("#6E4055")],
		[28.0, Color("#4A3C60")],
		[38.0, Color("#333055")],
		[50.0, Color("#232C48")],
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
	backdrop.name = "SunsetBackdrop"
	backdrop.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	backdrop.material_override = mat
	backdrop.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(backdrop)


# --- Río ---

func _build_water() -> void:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var step := 0.6
	var x := -WATER_EXTENT
	while x < WATER_EXTENT - 0.01:
		var x0 := x
		var x1 := minf(x + step, WATER_EXTENT)
		var c0 := river_center(x0)
		var c1 := river_center(x1)
		var w0 := river_half_width(x0)
		var w1 := river_half_width(x1)
		var a := Vector3(x0, WATER_Y, c0 - w0)
		var d := Vector3(x0, WATER_Y, c0 + w0)
		var c := Vector3(x1, WATER_Y, c1 + w1)
		var b := Vector3(x1, WATER_Y, c1 - w1)
		# u avanza a lo largo del cauce, v cruza el ancho (0 = orilla norte, 1 = sur).
		verts.append_array([a, d, c, a, c, b])
		normals.append_array([Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP])
		uvs.append_array([
			Vector2(x0, 0.0), Vector2(x0, 1.0), Vector2(x1, 1.0),
			Vector2(x0, 0.0), Vector2(x1, 1.0), Vector2(x1, 0.0),
		])
		x = x1

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

	var water := MeshInstance3D.new()
	water.name = "TwilightRiver"
	water.mesh = mesh
	var mat := ShaderMaterial.new()
	mat.shader = WATER_SHADER
	water.material_override = mat
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(water)


# --- Calzada empedrada + cordones ---

func _build_road() -> void:
	var path := get_node("../EnemyPath") as Path3D
	if path == null or path.curve == null:
		return
	var curve := path.curve
	var length := curve.get_baked_length()
	var step := 0.72
	var road_y := 0.07
	var skirt_y := -0.20
	var width := ROAD_HALF_WIDTH * 2.0

	# Muestras compartidas: así la cinta es continua y no se abanica en curvas.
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
			dir = Vector3.FORWARD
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

	# Aproximación norte: prolonga la calzada 3.5 m hacia -Z atravesando el
	# arco del portal, para que el spawn no muestre el corte de la cinta.
	var ext_from := samples[0]
	var ext_len: float = 3.5
	var ext_a := Vector3(ext_from.x, road_y, ext_from.z + 0.06)
	var ext_b := Vector3(ext_from.x, road_y, ext_from.z - ext_len)
	var ext_a_l := ext_a + Vector3(-ROAD_HALF_WIDTH, 0.0, 0.0)
	var ext_a_r := ext_a + Vector3(ROAD_HALF_WIDTH, 0.0, 0.0)
	var ext_b_l := ext_b + Vector3(-ROAD_HALF_WIDTH, 0.0, 0.0)
	var ext_b_r := ext_b + Vector3(ROAD_HALF_WIDTH, 0.0, 0.0)
	_push_quad(
		verts, normals, uvs, ext_a_l, ext_b_l, ext_b_r, ext_a_r,
		Vector2(0.0, 0.0), Vector2(0.0, ext_len), Vector2(width, ext_len), Vector2(width, 0.0),
		Vector3.UP
	)
	_push_quad(
		verts, normals, uvs,
		ext_a_l, Vector3(ext_a_l.x, skirt_y, ext_a_l.z),
		Vector3(ext_b_l.x, skirt_y, ext_b_l.z), ext_b_l,
		Vector2(0.0, 0.0), Vector2(0.0, 0.0), Vector2(0.0, ext_len), Vector2(0.0, ext_len),
		Vector3.LEFT
	)
	_push_quad(
		verts, normals, uvs,
		Vector3(ext_b_r.x, skirt_y, ext_b_r.z), ext_b_r, ext_a_r,
		Vector3(ext_a_r.x, skirt_y, ext_a_r.z),
		Vector2(width, ext_len), Vector2(width, ext_len), Vector2(width, 0.0), Vector2(width, 0.0),
		Vector3.RIGHT
	)

	for i in samples.size() - 1:
		var a := samples[i]
		var b := samples[i + 1]
		var side_a := sides[i]
		var side_b := sides[i + 1]
		var mid := (a + b) * 0.5
		var over_bridge := absf(mid.z - GORGE_Z) < BRIDGE_HALF + 0.05
		var v0 := dists[i]
		var v1 := dists[i + 1]
		var pa := Vector3(a.x, road_y, a.z)
		var pb := Vector3(b.x, road_y, b.z)
		var left_a := pa + side_a * ROAD_HALF_WIDTH
		var left_b := pb + side_b * ROAD_HALF_WIDTH
		var right_b := pb - side_b * ROAD_HALF_WIDTH
		var right_a := pa - side_a * ROAD_HALF_WIDTH
		# Superficie, UV en metros: u cruza el ancho, v avanza.
		_push_quad(
			verts, normals, uvs, left_a, left_b, right_b, right_a,
			Vector2(0.0, v0), Vector2(0.0, v1), Vector2(width, v1), Vector2(width, v0),
			Vector3.UP
		)
		# Faldas laterales hasta -0.20: cero z-fighting y sin huecos en los bordes.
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

		# Cordones: bloques cortos y parejos; se omiten donde la curva interior
		# comprime los bloques hasta cruzarlos, y sobre el puente (parapetos).
		if over_bridge:
			continue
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
			curb_colors.append(tone.lightened(_hash2(pos.x, pos.z) * 0.06))

	var road := MeshInstance3D.new()
	road.name = "CobbledRoad"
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
	mat.roughness = 0.9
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
	# Godot culla las caras con winding horario: invertimos si hace falta para
	# que la cara se vea desde el lado al que apunta la normal de sombreado.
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
	var slots: Node3D = get_node("../BuildSlots")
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
		var s := 0.76 + float(i % 4) * 0.016
		pad.scale = Vector3.ONE * s
		pad.rotation.y = _rng.randf_range(0.0, TAU)
		root.add_child(pad)
		var visual := slot.get_node_or_null("Visual") as Node3D
		if visual != null:
			visual.visible = false
		var ring := slot.get_node_or_null("Ring") as Node3D
		if ring != null:
			# El bastión tiene un borde que llega a y≈0.19: el anillo dorado
			# debe quedar por encima para brillar nítido sobre la plataforma.
			ring.position.y = 0.24


# --- Portal norte ---

func _build_portal() -> void:
	var root := Node3D.new()
	root.name = "NorthPortal"
	add_child(root)
	_place_on_terrain(GATE_SCENE, root, 0.0, -13.0, 0.0, 1.0)
	_place_on_terrain(OBELISK_SCENE, root, -5.4, -13.8, 0.25, 1.0)
	_place_on_terrain(OBELISK_SCENE, root, 5.4, -13.8, -0.25, 1.0)
	_place_on_terrain(CLIFF_SCENE, root, -8.2, -14.2, 0.9, 1.05)
	_place_on_terrain(CLIFF_SCENE, root, 8.6, -14.2, -0.6, 0.9)
	_add_omni(root, Vector3(0.0, 4.5, -12.8), Color(0.42, 0.6, 1.0), 2.4, 11.0)
	_add_omni(root, Vector3(0.0, 1.8, -11.9), Color(0.62, 0.36, 1.0), 1.2, 5.5)


# --- Faroles del puente ---

func _build_bridge_lanterns() -> void:
	var root := Node3D.new()
	root.name = "BridgeLanterns"
	add_child(root)
	_place(BRIDGE_SCENE, root, Vector3(0.0, 0.0, GORGE_Z), 0.0, 1.0)
	for z: float in [-4.3, 1.3]:
		for x: float in [-1.8, 1.8]:
			var rot := PI if x > 0.0 else 0.0
			_place(LANTERN_SCENE, root, Vector3(x, 0.62, z), rot, 1.0)
			var arm_x := -0.38 * signf(x)
			_add_omni(
				root, Vector3(x + arm_x, 2.05, z), Color(1.0, 0.66, 0.32), 1.35, 6.0
			)


## Dos faroles cálidos iluminan el flanco oeste, donde los bastiones
## izquierdos quedaban demasiado oscuros.
func _build_west_lanterns() -> void:
	var root := Node3D.new()
	root.name = "WestLanterns"
	add_child(root)
	var spots := [[-7.0, -9.8, 0.6], [-10.6, 1.0, -0.5]]
	for spot: Array in spots:
		var x: float = spot[0]
		var z: float = spot[1]
		var y := get_terrain_height(x, z) - 0.18
		_place(LANTERN_SCENE, root, Vector3(x, y, z), spot[2], 1.0)
		_add_omni(
			root, Vector3(x + 0.5, y + 1.55, z), Color(1.0, 0.7, 0.36), 1.5, 7.5
		)


# --- Ciudadela sur ---

func _build_citadel_court() -> void:
	var root := Node3D.new()
	root.name = "CitadelCourt"
	add_child(root)
	_place(FRAME_SCENE, root, Vector3(-0.35, -0.1, 13.6), PI, 0.94)
	_build_court_paving(root)
	# Esquinas traseras internas: braseros cálidos.
	for x: float in [-4.0, 3.3]:
		_place(BRAZIER_SCENE, root, Vector3(x, 0.08, 14.6), 0.0, 1.0)
		_add_omni(root, Vector3(x, 1.55, 14.55), Color(1.0, 0.55, 0.2), 1.2, 5.5)
	# Estandartes flanqueando la parte trasera del torreón.
	for x: float in [-2.45, 1.75]:
		_place(BANNER_SCENE, root, Vector3(x, 0.08, 13.05), PI, 1.0)
	# Integración con el terreno en las esquinas exteriores de la muralla.
	_place_on_terrain(BOULDER_SCENE, root, -6.8, 15.6, 0.4, 1.0)
	_place_on_terrain(BOULDER_SCENE, root, 6.4, 15.6, -0.5, 0.9)
	_place_on_terrain(PINE_TALL_SCENE, root, -7.8, 13.8, 0.2, 1.0)
	_place_on_terrain(PINE_TALL_SCENE, root, 7.4, 13.8, -0.2, 0.95)
	for x: float in [-2.7, 2.7]:
		_place_on_terrain(BRAZIER_SCENE, root, x, 9.9, 0.0, 1.0)
		var by := get_terrain_height(x, 9.9)
		_add_omni(root, Vector3(x, by + 1.5, 9.9), Color(1.0, 0.55, 0.2), 1.15, 6.0)
	for spot: Array in [[-12.6, 14.2, -0.35], [7.8, 11.6, 0.35]]:
		_place_on_terrain(BANNER_SCENE, root, spot[0], spot[1], spot[2], 1.0)
	_add_omni(root, Vector3(-0.35, 3.4, 11.9), Color(1.0, 0.74, 0.36), 1.35, 8.0)
	_add_omni(root, Vector3(-0.35, 2.0, 12.6), Color(0.42, 0.78, 1.0), 0.55, 4.0)


## Patio interior de la Ciudadela: losa de piedra al ras (y = 0.08) con
## adoquines en aparejo trabado y un cordón perimetral más claro.
func _build_court_paving(root: Node3D) -> void:
	var center := Vector3(-0.35, 0.0, 14.0)
	var half := Vector2(4.6, 1.25)

	var slab := MeshInstance3D.new()
	var slab_mesh := BoxMesh.new()
	slab_mesh.size = Vector3(half.x * 2.0, 0.16, half.y * 2.0)
	slab.mesh = slab_mesh
	slab.position = Vector3(center.x, -0.03, center.z)
	var slab_mat := StandardMaterial3D.new()
	slab_mat.albedo_color = Color("#4E4A45")
	slab_mat.roughness = 0.96
	slab.material_override = slab_mat
	root.add_child(slab)

	var transforms: Array[Transform3D] = []
	var cols: Array[Color] = []
	var tones: Array[Color] = [
		Color("#6E6760"), Color("#655F59"), Color("#756E66"), Color("#5D5751")
	]
	var pitch := Vector2(1.1, 0.78)
	for r in 3:
		for c in 8:
			var offset := 0.0 if r % 2 == 0 else pitch.x * 0.5
			var tx := center.x - half.x + pitch.x * (float(c) + 0.5) + offset
			var tz := center.z - half.y + pitch.y * (float(r) + 0.5)
			if tx + 0.52 > center.x + half.x or tx - 0.52 < center.x - half.x:
				continue
			transforms.append(Transform3D(Basis.IDENTITY, Vector3(tx, 0.06, tz)))
			cols.append(tones[(r * 3 + c) % tones.size()])

	var tile := BoxMesh.new()
	tile.size = Vector3(1.04, 0.04, 0.72)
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
	paving_mat.roughness = 0.9
	paving.material_override = paving_mat
	root.add_child(paving)

	var trim_mat := StandardMaterial3D.new()
	trim_mat.albedo_color = Color("#7A736A")
	trim_mat.roughness = 0.92
	var trims := [
		[Vector3(half.x * 2.0, 0.12, 0.22), Vector3(center.x, 0.03, center.z - half.y + 0.11)],
		[Vector3(half.x * 2.0, 0.12, 0.22), Vector3(center.x, 0.03, center.z + half.y - 0.11)],
		[Vector3(0.22, 0.12, half.y * 2.0), Vector3(center.x - half.x + 0.11, 0.03, center.z)],
		[Vector3(0.22, 0.12, half.y * 2.0), Vector3(center.x + half.x - 0.11, 0.03, center.z)],
	]
	for entry: Array in trims:
		var trim := MeshInstance3D.new()
		var trim_mesh := BoxMesh.new()
		trim_mesh.size = entry[0]
		trim.mesh = trim_mesh
		trim.position = entry[1]
		trim.material_override = trim_mat
		root.add_child(trim)


# --- Vegetación, rocas y estandartes ---

func _build_vegetation() -> void:
	var root := Node3D.new()
	root.name = "Props"
	add_child(root)

	var trees := [
		[-11.2, -13.0, true], [-12.0, -10.0, false], [-12.4, -7.4, true],
		[-12.2, 3.8, false], [-12.6, 6.6, true], [-13.2, 10.8, false],
		[-12.4, 9.6, true], [11.0, -13.2, false], [12.0, -10.2, true],
		[12.4, -7.6, false], [12.2, 3.8, true], [12.6, 6.8, false],
		[11.4, 9.6, true], [11.6, 12.4, false],
	]
	for i in trees.size():
		var entry: Array = trees[i]
		var scene := PINE_TALL_SCENE if entry[2] else PINE_HERO_SCENE
		var scale_factor := 0.9 + float(i % 3) * 0.08
		_place_on_terrain(scene, root, entry[0], entry[1], _rng.randf_range(0.0, TAU), scale_factor)

	var rocks := [
		[-13.2, -11.8], [13.4, -11.8], [-13.2, -5.6], [13.2, -5.8],
		[-13.4, 8.8], [13.4, 8.8], [-6.2, 14.0], [6.8, 14.2],
	]
	for i in rocks.size():
		var s := 0.85 + float(i % 3) * 0.12
		_place_on_terrain(CLIFF_SCENE, root, rocks[i][0], rocks[i][1], _rng.randf_range(0.0, TAU), s)

	var boulders := [[-7.6, -6.6], [7.6, 4.6], [8.4, 8.6], [-11.8, 13.4]]
	for i in boulders.size():
		var s := 0.8 + float(i % 2) * 0.15
		_place_on_terrain(BOULDER_SCENE, root, boulders[i][0], boulders[i][1], _rng.randf_range(0.0, TAU), s)

	_place_on_terrain(BANNER_SCENE, root, -5.9, -12.6, 0.4, 1.0)
	_place_on_terrain(BANNER_SCENE, root, 10.0, -7.6, -0.4, 1.0)


## Rocas abrazando los bordes del barranco para romper cualquier línea recta.
func _build_gorge_rocks() -> void:
	var root := Node3D.new()
	root.name = "GorgeRocks"
	add_child(root)
	var i := 0
	for x: float in [-13.5, -10.2, -7.1, -4.6, 4.5, 7.3, 10.4, 13.6]:
		var side := 1.0 if i % 2 == 0 else -1.0
		var edge := river_half_width(x) + 3.2
		var z := river_center(x) + edge * side
		var scene := CLIFF_SCENE if i % 3 != 1 else BOULDER_SCENE
		var s := 0.8 + float(i % 3) * 0.14
		_place_on_terrain(scene, root, x, z, _rng.randf_range(0.0, TAU), s)
		i += 1

	# Encuadre del ingreso/salida de la garganta: riscos y pinos tapan el
	# extremo de la malla de agua a ambos lados del diorama.
	var framing := [
		[-29.2, 1.0, 1.3], [-27.6, -1.0, 1.12], [-26.0, 1.0, 0.96],
		[29.2, 1.0, 1.3], [27.6, -1.0, 1.12], [26.0, 1.0, 0.96],
	]
	for j in framing.size():
		var entry: Array = framing[j]
		var fx: float = entry[0]
		var fside: float = entry[1]
		var fs: float = entry[2]
		var fz := river_center(fx) + (river_half_width(fx) + 2.6) * fside
		_place_on_terrain(CLIFF_SCENE, root, fx, fz, _rng.randf_range(0.0, TAU), fs)
		if j % 2 == 0:
			var inward := -signf(fx) * 2.0
			_place_on_terrain(
				PINE_TALL_SCENE, root, fx + inward, fz + fside * 1.8,
				_rng.randf_range(0.0, TAU), 1.0
			)


# --- Partículas ---

func _build_particles() -> void:
	var root := Node3D.new()
	root.name = "Atmosphere"
	add_child(root)

	_spawn_particles(
		root, Vector3(0.0, 2.2, -1.0), Vector3(14.0, 3.4, 16.0), 70, 8.0,
		Color(1.0, 0.72, 0.3), 0.07, 0.5
	)
	_spawn_particles(
		root, Vector3(0.0, 3.0, -12.6), Vector3(3.4, 2.0, 1.2), 26, 4.5,
		Color(0.4, 0.85, 1.0), 0.06, 0.42
	)
	_spawn_particles(
		root, Vector3(-0.35, 1.6, 11.9), Vector3(1.6, 1.0, 1.2), 20, 4.0,
		Color(1.0, 0.78, 0.34), 0.055, 0.35
	)


func _spawn_particles(
	root: Node3D,
	pos: Vector3,
	extents: Vector3,
	amount: int,
	lifetime: float,
	col: Color,
	size: float,
	speed: float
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
	pmat.direction = Vector3(-0.15, 1.0, 0.1)
	pmat.spread = 26.0
	pmat.initial_velocity_min = speed * 0.4
	pmat.initial_velocity_max = speed
	pmat.gravity = Vector3(0.0, 0.04, 0.0)
	pmat.scale_min = 0.6
	pmat.scale_max = 1.4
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
	qmat.emission_energy_multiplier = 1.8
	quad.material = qmat
	particles.draw_pass_1 = quad
	root.add_child(particles)
	Settings.register_particles(particles, amount)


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
	# Exclusión estricta: ninguna roca, pino, farol ni estandarte dentro del
	# radio libre de un bastión (evita clipping con las torres).
	if _near_slot(x, z):
		return null
	var y := get_terrain_height(x, z) - 0.18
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

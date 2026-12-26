extends Node3D

## Diorama procedural del Nivel 3 "Valle Helado".

const PINE_HERO_SCENE: PackedScene = preload("res://assets/models/env/level_03/snow_pine_hero.glb")
const PINE_TALL_SCENE: PackedScene = preload("res://assets/models/env/level_03/snow_pine_tall.glb")
const BOULDER_SCENE: PackedScene = preload("res://assets/models/env/level_03/snow_boulder.glb")
const LANTERN_SCENE: PackedScene = preload("res://assets/models/env/level_03/frost_lantern.glb")
const ICE_SCENE: PackedScene = preload("res://assets/models/env/level_03/ice_crystals.glb")
const BASTION_SCENE: PackedScene = preload("res://assets/models/env/level_03/snow_bastion_pad.glb")
const BRAZIER_SCENE: PackedScene = preload("res://assets/models/env/level_03/frost_brazier.glb")

const PLATEAU_Y := -0.05
const ROAD_HALF_WIDTH := 1.5
const TERRAIN_EXTENT := 30.0
const TERRAIN_SUBDIV := 32
const SLOT_EXCLUSION := 2.9
const TERRAIN_JITTER := 0.2

const SNOW_DARK := Color("#C7D4E7")
const SNOW_MID := Color("#DCE7F4")
const SNOW_LIGHT := Color("#F2F7FD")
const FROST_ROCK := Color("#6C7A8E")
const FROST_ROCK_DARK := Color("#4A5668")
const SNOW_ROAD := Color("#B7C5D9")
const SKIRT_COLOR := Color("#7C8DA3")

var _flicker_lights: Array[OmniLight3D] = []
var _flicker_base: Array[float] = []
var _flicker_phase: Array[float] = []
var _time := 0.0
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
		var flicker := 1.0 + sin(_time * 5.4 + _flicker_phase[i]) * 0.05
		flicker += sin(_time * 9.8 + _flicker_phase[i] * 1.7) * 0.025
		light.light_energy = _flicker_base[i] * flicker


func _build() -> void:
	_gather_slot_points()
	_road_samples = _path_samples_xz()
	_build_terrain()
	_build_mountains()
	_build_road()
	_build_curbs()
	_dress_bastions()
	_build_spawn_crystals()
	_build_braziers()
	_build_frost_lanterns()
	_build_base_court()
	_build_vegetation()
	_build_particles()


func _build_terrain() -> void:
	var ground := MeshInstance3D.new()
	ground.name = "FacetedGround"
	ground.mesh = _make_terrain_mesh()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.88
	ground.material_override = mat
	add_child(ground)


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
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _terrain_grid_point(gx: int, gz: int) -> Vector3:
	var x := -TERRAIN_EXTENT + TERRAIN_EXTENT * 2.0 * float(gx) / float(TERRAIN_SUBDIV)
	var z := -TERRAIN_EXTENT + TERRAIN_EXTENT * 2.0 * float(gz) / float(TERRAIN_SUBDIV)
	var jitter := _grid_jitter(gx, gz)
	var corridor := smoothstep(ROAD_HALF_WIDTH + 2.4, ROAD_HALF_WIDTH + 0.6, _min_dist_xz(x, z))
	jitter *= 1.0 - corridor
	var jx := x + jitter.x
	var jz := z + jitter.y
	return Vector3(jx, get_terrain_height(jx, jz), jz)


func _grid_jitter(gx: int, gz: int) -> Vector2:
	var a := _hash2(float(gx) * 1.731 + 0.17, float(gz) * 0.917 + 0.53)
	var b := _hash2(float(gx) * 0.613 + 2.71, float(gz) * 1.397 + 1.29)
	return Vector2((a - 0.5) * TERRAIN_JITTER * 2.0, (b - 0.5) * TERRAIN_JITTER * 2.0)


func get_terrain_height(x: float, z: float) -> float:
	var rim_x := smoothstep(10.5, 20.0, absf(x))
	var rim_n := smoothstep(12.5, 22.0, -z)
	var rim_s := smoothstep(12.5, 22.0, z)
	var rim := clampf(maxf(rim_x, maxf(rim_n, rim_s)), 0.0, 1.0)
	rim *= 1.0 - smoothstep(-4.0, -16.0, z) * 0.3
	var ridge := 3.4 + sin(x * 0.17 + z * 0.11) * 1.2 + cos(z * 0.21 - x * 0.09) * 0.8
	var h := PLATEAU_Y + rim * ridge
	var und := sin(x * 0.4 + 1.1) * cos(z * 0.33 - 0.6) * 0.55 + sin(x * 0.16 + z * 0.19 + 2.2) * 0.35
	var corridor := smoothstep(ROAD_HALF_WIDTH + 0.8, ROAD_HALF_WIDTH + 2.6, _min_dist_xz(x, z))
	h += und * (1.0 - rim) * 0.3 * corridor
	return h


func _hash2(a: float, b: float) -> float:
	var v := sin(a * 127.1 + b * 311.7) * 43758.5453
	return v - floorf(v)


func _path_samples_xz() -> PackedVector2Array:
	var path := get_parent().get_node_or_null("EnemyPath") as Path3D
	var out := PackedVector2Array()
	if path == null or path.curve == null:
		return out
	var total := path.curve.get_baked_length()
	var step := 0.45
	var n := int(total / step)
	for i in n + 1:
		var p := path.curve.sample_baked(float(i) * step)
		out.append(Vector2(p.x, p.z))
	return out


func _min_dist_xz(x: float, z: float) -> float:
	if _road_samples.is_empty():
		return 100.0
	var best := 100.0
	for p in _road_samples:
		var d := Vector2(x - p.x, z - p.y).length()
		if d < best:
			best = d
	return best


func _push_faceted(verts: PackedVector3Array, normals: PackedVector3Array, colors: PackedColorArray, a: Vector3, b: Vector3, c: Vector3) -> void:
	var n := (b - a).cross(c - a).normalized()
	if n.y < 0.0:
		var t := a
		a = c
		c = t
		n = -n
	var col := _terrain_color((a + b + c) / 3.0)
	for v in [a, b, c]:
		verts.append(v)
		normals.append(n)
		colors.append(col)


func _terrain_color(p: Vector3) -> Color:
	var rim := clampf((p.y - PLATEAU_Y) / 3.0, 0.0, 1.0)
	var n := _hash2(p.x * 0.37 + 4.2, p.z * 0.41 + 7.9)
	var base := SNOW_DARK.lerp(SNOW_MID, clampf(n * 1.4, 0.0, 1.0))
	base = base.lerp(SNOW_LIGHT, smoothstep(0.35, 0.9, rim))
	base = base.lerp(FROST_ROCK, smoothstep(0.72, 1.0, rim) * 0.75)
	base = base.lerp(FROST_ROCK_DARK, smoothstep(0.9, 1.0, rim) * 0.5)
	return base


func _push_tri(verts: PackedVector3Array, normals: PackedVector3Array, colors: PackedColorArray, a: Vector3, b: Vector3, c: Vector3, col: Color) -> void:
	var n := (b - a).cross(c - a).normalized()
	if n.y < 0.0:
		var t := a
		a = c
		c = t
		n = -n
	for v in [a, b, c]:
		verts.append(v)
		normals.append(n)
		colors.append(col)


func _push_quad(verts: PackedVector3Array, normals: PackedVector3Array, colors: PackedColorArray, a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color) -> void:
	_push_tri(verts, normals, colors, a, b, c, col)
	_push_tri(verts, normals, colors, a, c, d, col)


func _build_mountains() -> void:
	var root := Node3D.new()
	root.name = "Mountains"
	add_child(root)
	_add_skirt(root)
	_add_ridge(root, 30.0, 18, Color("#93A7BE"), 12.0)
	_add_ridge(root, 46.0, 26, Color("#B4C3D6"), 18.0)


func _add_skirt(root: Node3D) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = TERRAIN_EXTENT + 6.0
	mesh.bottom_radius = TERRAIN_EXTENT + 14.0
	mesh.height = 6.0
	mesh.radial_segments = 48
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = Vector3(0, -3.2, 0)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = SKIRT_COLOR
	mat.roughness = 0.9
	mi.material_override = mat
	root.add_child(mi)


func _add_ridge(root: Node3D, radius: float, count: int, color: Color, max_h: float) -> void:
	for i in count:
		var ang := TAU * float(i) / float(count) + (_hash2(float(i), radius) - 0.5) * 0.18
		var dist_north := absf(wrapf(ang + PI * 0.5, -PI, PI))
		if dist_north < 0.5 or cos(ang) > 0.34:
			continue
		var h := max_h * (0.55 + _hash2(float(i) * 3.1, radius) * 0.45)
		var mesh := CylinderMesh.new()
		mesh.top_radius = 0.0
		mesh.bottom_radius = h * 0.95
		mesh.height = h
		mesh.radial_segments = 7
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.position = Vector3(cos(ang) * radius, h * 0.5 - 1.6, sin(ang) * radius)
		mi.rotation.y = _hash2(float(i), radius * 2.0) * TAU
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color.lerp(SNOW_LIGHT, _hash2(float(i) * 7.7, radius) * 0.22)
		mat.roughness = 0.95
		mi.material_override = mat
		root.add_child(mi)


func _build_road() -> void:
	if _road_samples.size() < 2:
		return
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	for i in range(_road_samples.size() - 1):
		var a := _road_samples[i]
		var b := _road_samples[i + 1]
		var dir := (b - a).normalized()
		var perp := Vector2(-dir.y, dir.x) * ROAD_HALF_WIDTH
		var va := Vector3(a.x + perp.x, 0.07, a.y + perp.y)
		var vb := Vector3(a.x - perp.x, 0.07, a.y - perp.y)
		var vc := Vector3(b.x - perp.x, 0.07, b.y - perp.y)
		var vd := Vector3(b.x + perp.x, 0.07, b.y + perp.y)
		var col := SNOW_ROAD.lerp(SNOW_LIGHT, _hash2(a.x * 0.31, a.y * 0.29) * 0.22)
		_push_quad(verts, normals, colors, va, vb, vc, vd, col)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mi := MeshInstance3D.new()
	mi.name = "SnowRoad"
	mi.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.92
	mi.material_override = mat
	add_child(mi)


func _gather_slot_points() -> void:
	_slot_points.clear()
	var slots := get_parent().get_node_or_null("BuildSlots") as Node3D
	if slots == null:
		return
	for slot in slots.get_children():
		var p := (slot as Node3D).global_position
		_slot_points.append(Vector2(p.x, p.z))


func _near_slot(xz: Vector2) -> bool:
	for p in _slot_points:
		if p.distance_to(xz) < SLOT_EXCLUSION:
			return true
	return false


func _build_curbs() -> void:
	if _road_samples.size() < 4:
		return
	var per_side := 0
	for i in range(0, _road_samples.size() - 1, 3):
		per_side += 1
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.instance_count = per_side * 2
	var box := BoxMesh.new()
	box.size = Vector3(0.72, 0.22, 0.5)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.9
	box.material = mat
	mm.mesh = box
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	add_child(mi)
	var idx := 0
	for side in [1.0, -1.0]:
		for i in range(0, _road_samples.size() - 1, 3):
			var a := _road_samples[i]
			var b := _road_samples[i + 1]
			var dir := (b - a).normalized()
			var perp: Vector2 = Vector2(-dir.y, dir.x) * side
			var xform := Transform3D(Basis.from_euler(Vector3(0, atan2(-dir.y, dir.x), 0)), Vector3(a.x + perp.x * (ROAD_HALF_WIDTH + 0.18), 0.05, a.y + perp.y * (ROAD_HALF_WIDTH + 0.18)))
			mm.set_instance_transform(idx, xform)
			var tone := Color("#828C9C") if idx % 2 == 0 else Color("#727C8C")
			mm.set_instance_color(idx, tone.lerp(FROST_ROCK_DARK, _hash2(a.x, a.y) * 0.45))
			idx += 1


func _dress_bastions() -> void:
	var root := Node3D.new()
	root.name = "BastionPads"
	add_child(root)
	var slots := get_parent().get_node_or_null("BuildSlots") as Node3D
	if slots == null:
		return
	for slot in slots.get_children():
		var p := (slot as Node3D).global_position
		var inst := BASTION_SCENE.instantiate() as Node3D
		inst.position = Vector3(p.x, PLATEAU_Y + 0.02, p.z)
		inst.rotation.y = _rng.randf() * TAU
		root.add_child(inst)


func _build_spawn_crystals() -> void:
	var root := Node3D.new()
	root.name = "SpawnCrystals"
	add_child(root)
	_place(root, ICE_SCENE, Vector2(-13.2, -11.2), 0.4, 1.2)
	_place(root, ICE_SCENE, Vector2(-11.0, -11.8), -0.6, 0.9)
	_place(root, ICE_SCENE, Vector2(-13.6, -9.2), 1.2, 0.75)
	_add_omni(root, Vector3(-12.3, 2.2, -10.6), Color(0.45, 0.72, 1.0), 2.0, 9.0)


func _place(parent: Node, scene: PackedScene, xz: Vector2, yaw: float, s: float) -> Node3D:
	var inst := scene.instantiate() as Node3D
	inst.position = Vector3(xz.x, get_terrain_height(xz.x, xz.y) - 0.05, xz.y)
	inst.rotation.y = yaw
	inst.scale = Vector3.ONE * s
	parent.add_child(inst)
	return inst


func _place_on_terrain(parent: Node, scene: PackedScene, xz: Vector2, yaw: float, s: float, min_road_dist: float) -> void:
	if _near_slot(xz) or _min_dist_xz(xz.x, xz.y) < min_road_dist:
		return
	_place(parent, scene, xz, yaw, s)


func _add_omni(parent: Node, pos: Vector3, color: Color, energy: float, range_m: float) -> void:
	var light := OmniLight3D.new()
	light.position = pos
	light.light_color = color
	light.light_energy = energy
	light.omni_range = range_m
	parent.add_child(light)
	_flicker_lights.append(light)
	_flicker_base.append(energy)
	_flicker_phase.append(_rng.randf() * TAU)


func _build_frost_lanterns() -> void:
	var root := Node3D.new()
	root.name = "FrostLanterns"
	add_child(root)
	_place_on_terrain(root, LANTERN_SCENE, Vector2(-12.8, -7.9), 0.6, 1.0, 2.0)
	_place_on_terrain(root, LANTERN_SCENE, Vector2(4.2, -12.3), -0.4, 1.0, 2.0)
	_place_on_terrain(root, LANTERN_SCENE, Vector2(10.2, -7.6), 0.2, 1.0, 2.0)
	_place_on_terrain(root, LANTERN_SCENE, Vector2(-11.3, 0.6), -0.8, 1.0, 2.0)
	_place_on_terrain(root, LANTERN_SCENE, Vector2(11.6, 8.0), 0.9, 1.0, 2.0)
	_place_on_terrain(root, LANTERN_SCENE, Vector2(-1.2, 12.4), -0.3, 1.0, 2.0)
	_add_omni(root, Vector3(-12.8, 1.9, -7.9), Color(0.62, 0.86, 1.0), 1.3, 6.0)
	_add_omni(root, Vector3(10.2, 1.9, -7.6), Color(0.62, 0.86, 1.0), 1.3, 6.0)
	_add_omni(root, Vector3(11.6, 1.9, 8.0), Color(0.62, 0.86, 1.0), 1.3, 6.0)


func _build_braziers() -> void:
	var root := Node3D.new()
	root.name = "Braziers"
	add_child(root)
	_place(root, BRAZIER_SCENE, Vector2(-11.6, 5.4), 0.3, 1.0)
	_place(root, BRAZIER_SCENE, Vector2(-11.6, 10.6), -0.5, 1.0)
	_place(root, ICE_SCENE, Vector2(-12.2, 8.0), 0.8, 1.1)
	_place_on_terrain(root, BOULDER_SCENE, Vector2(-12.2, 5.6), 0.9, 0.9, 2.0)
	_place_on_terrain(root, BOULDER_SCENE, Vector2(-12.0, 10.6), 2.1, 1.0, 2.0)
	_place_on_terrain(root, LANTERN_SCENE, Vector2(-11.4, 6.6), -1.2, 1.0, 2.0)
	_place_on_terrain(root, LANTERN_SCENE, Vector2(-11.4, 9.6), 1.4, 1.0, 2.0)
	_add_omni(root, Vector3(-11.6, 1.8, 5.4), Color(0.55, 0.78, 1.0), 1.2, 5.5)
	_add_omni(root, Vector3(-11.6, 1.8, 10.6), Color(0.55, 0.78, 1.0), 1.2, 5.5)
	_add_sparkles(Vector3(-11.6, 0.8, 5.4), 14)
	_add_sparkles(Vector3(-11.6, 0.8, 10.6), 14)


func _build_base_court() -> void:
	var root := Node3D.new()
	root.name = "BaseCourt"
	add_child(root)
	_place_on_terrain(root, ICE_SCENE, Vector2(-12.0, 5.0), 0.5, 0.8, 2.0)
	_place_on_terrain(root, ICE_SCENE, Vector2(-5.8, 10.8), -0.7, 0.9, 2.0)
	_place_on_terrain(root, BOULDER_SCENE, Vector2(-12.4, 9.6), 1.3, 0.8, 2.0)
	_place_on_terrain(root, BOULDER_SCENE, Vector2(-5.4, 5.6), 2.4, 0.7, 2.0)


func _build_vegetation() -> void:
	var root := Node3D.new()
	root.name = "Vegetation"
	add_child(root)
	_place_on_terrain(root, PINE_HERO_SCENE, Vector2(-15.5, -14.5), 0.3, 1.0, 2.2)
	_place_on_terrain(root, PINE_TALL_SCENE, Vector2(-17.5, -5.5), 1.2, 1.15, 2.2)
	_place_on_terrain(root, PINE_HERO_SCENE, Vector2(-15.5, 4.5), 2.2, 1.0, 2.2)
	_place_on_terrain(root, PINE_TALL_SCENE, Vector2(-16.0, 13.5), 0.7, 1.2, 2.2)
	_place_on_terrain(root, PINE_HERO_SCENE, Vector2(-8.0, 15.5), 1.9, 1.05, 2.2)
	_place_on_terrain(root, PINE_TALL_SCENE, Vector2(2.0, 15.0), 0.4, 1.15, 2.2)
	_place_on_terrain(root, PINE_HERO_SCENE, Vector2(11.0, 13.5), 2.6, 1.0, 2.2)
	_place_on_terrain(root, PINE_TALL_SCENE, Vector2(15.5, 6.0), 1.4, 1.2, 2.2)
	_place_on_terrain(root, PINE_HERO_SCENE, Vector2(16.0, -4.0), 0.9, 1.05, 2.2)
	_place_on_terrain(root, PINE_TALL_SCENE, Vector2(13.0, -12.5), 2.0, 1.1, 2.2)
	_place_on_terrain(root, PINE_HERO_SCENE, Vector2(6.0, -15.0), 0.6, 1.0, 2.2)
	_place_on_terrain(root, PINE_TALL_SCENE, Vector2(-3.0, -15.5), 1.7, 1.15, 2.2)
	_place_on_terrain(root, BOULDER_SCENE, Vector2(-13.5, -6.5), 0.5, 0.8, 2.2)
	_place_on_terrain(root, BOULDER_SCENE, Vector2(12.5, -9.5), 1.8, 1.0, 2.2)
	_place_on_terrain(root, BOULDER_SCENE, Vector2(13.5, 1.5), 2.9, 0.7, 2.2)
	_place_on_terrain(root, BOULDER_SCENE, Vector2(-13.0, 7.5), 0.2, 0.9, 2.2)
	_place_on_terrain(root, BOULDER_SCENE, Vector2(8.0, 13.0), 1.1, 0.75, 2.2)
	_place_on_terrain(root, BOULDER_SCENE, Vector2(-1.0, -14.0), 2.3, 0.85, 2.2)


func _build_particles() -> void:
	var snow := GPUParticles3D.new()
	snow.position = Vector3(0, 7, 0)
	snow.amount = 400
	snow.lifetime = 10.0
	snow.preprocess = 10.0
	snow.visibility_aabb = AABB(Vector3(-17, -1, -15), Vector3(34, 12, 30))
	var snow_mat := ParticleProcessMaterial.new()
	snow_mat.direction = Vector3(0, -1, 0)
	snow_mat.spread = 8.0
	snow_mat.gravity = Vector3(0, -0.9, 0.12)
	snow_mat.initial_velocity_min = 0.5
	snow_mat.initial_velocity_max = 1.2
	snow_mat.scale_min = 0.05
	snow_mat.scale_max = 0.1
	snow_mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	snow_mat.emission_box_extents = Vector3(16, 1.5, 14)
	snow.process_material = snow_mat
	var box := BoxMesh.new()
	box.size = Vector3(1, 0.15, 1)
	var flake := StandardMaterial3D.new()
	flake.albedo_color = Color(0.96, 0.98, 1.0)
	flake.emission_enabled = true
	flake.emission = Color(0.85, 0.9, 1.0)
	flake.emission_energy_multiplier = 0.4
	box.material = flake
	snow.draw_pass_1 = box
	add_child(snow)
	_add_sparkles(Vector3(-12.3, 0.4, -10.6), 26)


func _add_sparkles(pos: Vector3, amount: int) -> void:
	var p := GPUParticles3D.new()
	p.position = pos
	p.amount = amount
	p.lifetime = 2.6
	p.preprocess = 2.6
	p.visibility_aabb = AABB(Vector3(-1.5, -1.5, -1.5), Vector3(3, 3, 3))
	var mat := ParticleProcessMaterial.new()
	mat.direction = Vector3(0, 1, 0)
	mat.spread = 180.0
	mat.gravity = Vector3(0, 0.25, 0)
	mat.initial_velocity_min = 0.2
	mat.initial_velocity_max = 0.6
	mat.scale_min = 0.03
	mat.scale_max = 0.07
	mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	mat.emission_sphere_radius = 0.9
	p.process_material = mat
	var box := BoxMesh.new()
	box.size = Vector3.ONE * 0.06
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.85, 0.93, 1.0)
	m.emission_enabled = true
	m.emission = Color(0.7, 0.85, 1.0)
	m.emission_energy_multiplier = 1.6
	box.material = m
	p.draw_pass_1 = box
	add_child(p)
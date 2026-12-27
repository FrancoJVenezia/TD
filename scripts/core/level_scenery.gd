class_name LevelScenery extends Node3D

## Decora automáticamente un nivel con árboles, rocas y portal de entrada
## respetando el camino y los BuildSlots para dar vida al mapa 3D.

enum Biome { MEADOW, CANYON, SNOW }

@export var biome: Biome = Biome.MEADOW
@export var prop_seed: int = 42
@export var tree_count: int = 34
@export var rock_count: int = 24
@export var area_half_extent: float = 17.5


func _ready() -> void:
	# Esperar a que los @onready del Level padre estén listos.
	call_deferred("_build_scenery")


func _build_scenery() -> void:
	var level := get_parent() as Level
	if level == null:
		return

	var path_points := _sample_path_points(level.enemy_path)
	var slot_positions: Array[Vector3] = []
	for slot in level.get_build_slots():
		if slot is Node3D:
			slot_positions.append((slot as Node3D).global_position)
	var base_pos := level.base.global_position if level.base != null else Vector3.ZERO

	# Portal de entrada en el inicio del camino.
	if not path_points.is_empty():
		_spawn_entry_portal(path_points[0], path_points[mini(1, path_points.size() - 1)])

	var rng := RandomNumberGenerator.new()
	rng.seed = prop_seed

	var trunk_mat: StandardMaterial3D
	var foliage_a: StandardMaterial3D
	var foliage_b: StandardMaterial3D
	var rock_mat: StandardMaterial3D
	match biome:
		Biome.MEADOW:
			trunk_mat = _make_mat(Color(0.32, 0.21, 0.13), 0.9)
			foliage_a = _make_mat(Color(0.14, 0.34, 0.16), 0.82)
			foliage_b = _make_mat(Color(0.18, 0.42, 0.19), 0.8)
			rock_mat = _make_mat(Color(0.42, 0.44, 0.43), 0.92)
		Biome.CANYON:
			trunk_mat = _make_mat(Color(0.36, 0.23, 0.14), 0.9)
			foliage_a = _make_mat(Color(0.76, 0.36, 0.14), 0.82)
			foliage_b = _make_mat(Color(0.86, 0.56, 0.16), 0.8)
			rock_mat = _make_mat(Color(0.62, 0.31, 0.22), 0.92)
		Biome.SNOW:
			trunk_mat = _make_mat(Color(0.30, 0.27, 0.25), 0.9)
			foliage_a = _make_mat(Color(0.88, 0.93, 0.97), 0.82)
			foliage_b = _make_mat(Color(0.78, 0.86, 0.94), 0.8)
			rock_mat = _make_mat(Color(0.72, 0.75, 0.78), 0.92)

	var placed: Array[Vector3] = []
	var attempts := 0
	var trees := 0
	while trees < tree_count and attempts < tree_count * 12:
		attempts += 1
		var p := Vector3(
			rng.randf_range(-area_half_extent, area_half_extent),
			0.0,
			rng.randf_range(-area_half_extent, area_half_extent)
		)
		if not _is_clear(p, path_points, slot_positions, base_pos, placed, 2.5, 2.3, 1.8):
			continue
		placed.append(p)
		_spawn_tree(p, rng.randf_range(0.85, 1.35), trunk_mat, foliage_a if (trees % 2 == 0) else foliage_b)
		trees += 1

	attempts = 0
	var rocks := 0
	while rocks < rock_count and attempts < rock_count * 12:
		attempts += 1
		var p := Vector3(
			rng.randf_range(-area_half_extent, area_half_extent),
			0.0,
			rng.randf_range(-area_half_extent, area_half_extent)
		)
		if not _is_clear(p, path_points, slot_positions, base_pos, placed, 2.1, 1.9, 1.4):
			continue
		placed.append(p)
		_spawn_rock(p, rng.randf_range(0.55, 1.4), rng.randf_range(0.0, TAU), rock_mat)
		rocks += 1


func _sample_path_points(path: Path3D) -> Array[Vector3]:
	var pts: Array[Vector3] = []
	if path == null or path.curve == null:
		return pts
	var baked := path.curve.get_baked_points()
	for i in range(0, baked.size(), 2):
		pts.append(path.to_global(baked[i]))
	return pts


func _is_clear(
	p: Vector3,
	path_points: Array[Vector3],
	slot_positions: Array[Vector3],
	base_pos: Vector3,
	placed: Array[Vector3],
	min_path: float,
	min_slot: float,
	min_prop: float
) -> bool:
	if p.distance_to(Vector3(base_pos.x, 0.0, base_pos.z)) < 3.6:
		return false
	for pp in path_points:
		if Vector2(p.x - pp.x, p.z - pp.z).length() < min_path:
			return false
	for sp in slot_positions:
		if Vector2(p.x - sp.x, p.z - sp.z).length() < min_slot:
			return false
	for ot in placed:
		if Vector2(p.x - ot.x, p.z - ot.z).length() < min_prop:
			return false
	return true


func _spawn_tree(pos: Vector3, s: float, trunk_mat: StandardMaterial3D, leaf_mat: StandardMaterial3D) -> void:
	var root := Node3D.new()
	root.position = pos
	root.scale = Vector3.ONE * s
	add_child(root)

	var trunk := MeshInstance3D.new()
	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.14
	trunk_mesh.bottom_radius = 0.22
	trunk_mesh.height = 0.9
	trunk_mesh.radial_segments = 6
	trunk.mesh = trunk_mesh
	trunk.material_override = trunk_mat
	trunk.position.y = 0.45
	root.add_child(trunk)

	if biome != Biome.CANYON:
		# Pino estilizado de 2 copas cónicas.
		for i in 2:
			var cone := MeshInstance3D.new()
			var cmesh := CylinderMesh.new()
			cmesh.top_radius = 0.04
			cmesh.bottom_radius = 0.85 - i * 0.2
			cmesh.height = 1.25 - i * 0.18
			cmesh.radial_segments = 7
			cone.mesh = cmesh
			cone.material_override = leaf_mat
			cone.position.y = 1.18 + i * 0.65
			root.add_child(cone)
	else:
		# Árbol otoñal de copa baja poligonal.
		var crown := MeshInstance3D.new()
		var smesh := SphereMesh.new()
		smesh.radius = 0.72
		smesh.height = 1.15
		smesh.radial_segments = 7
		smesh.rings = 3
		crown.mesh = smesh
		crown.material_override = leaf_mat
		crown.position.y = 1.25
		root.add_child(crown)


func _spawn_rock(pos: Vector3, s: float, rot_y: float, mat: StandardMaterial3D) -> void:
	var rock := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 0.55
	mesh.height = 0.75 if biome != Biome.CANYON else 1.25
	mesh.radial_segments = 6
	mesh.rings = 2
	rock.mesh = mesh
	rock.material_override = mat
	rock.position = Vector3(pos.x, 0.22 * s, pos.z)
	rock.rotation.y = rot_y
	rock.scale = Vector3(s, s * (0.75 if biome != Biome.CANYON else 1.15), s * 0.85)
	add_child(rock)


func _spawn_entry_portal(start_pos: Vector3, next_pos: Vector3) -> void:
	var portal := Node3D.new()
	portal.name = "SpawnPortal"
	portal.position = Vector3(start_pos.x, 0.0, start_pos.z)
	add_child(portal)
	var look_target := Vector3(next_pos.x, 0.0, next_pos.z)
	if not portal.position.is_equal_approx(look_target):
		portal.look_at(look_target, Vector3.UP)

	var pillar_mat := _make_mat(Color(0.32, 0.31, 0.35), 0.85)
	# Runas del portal: rojas en pradera/cañón, heladas en nieve.
	var rune_color := Color(0.45, 0.75, 0.95) if biome == Biome.SNOW else Color(0.95, 0.32, 0.28)
	var rune_mat := StandardMaterial3D.new()
	rune_mat.albedo_color = rune_color
	rune_mat.emission_enabled = true
	rune_mat.emission = rune_color * 0.9
	rune_mat.emission_energy_multiplier = 1.8

	for side in [-1.15, 1.15]:
		var p := MeshInstance3D.new()
		var pm := BoxMesh.new()
		pm.size = Vector3(0.42, 1.9, 0.42)
		p.mesh = pm
		p.material_override = pillar_mat
		p.position = Vector3(side, 0.95, 0.0)
		portal.add_child(p)

		var orb := MeshInstance3D.new()
		var om := SphereMesh.new()
		om.radius = 0.18
		om.height = 0.36
		orb.mesh = om
		orb.material_override = rune_mat
		orb.position = Vector3(side, 2.05, 0.0)
		portal.add_child(orb)


func _make_mat(col: Color, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	return m

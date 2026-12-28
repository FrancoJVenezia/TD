class_name BuildSlot extends Node3D

const COLOR_IDLE := Color(0.92, 0.76, 0.36, 0.65)
const COLOR_HOVER_FREE := Color(0.32, 0.92, 0.54, 0.92)
const COLOR_HOVER_OCCUPIED := Color(0.42, 0.82, 1.0, 0.85)
const COLOR_SELECTED := Color(0.157, 0.78, 0.435, 1.0)
const GHOST_COLOR_OK := Color(0.25, 0.92, 0.58, 0.45)
const GHOST_COLOR_BLOCKED := Color(0.95, 0.32, 0.32, 0.40)
## Misma altura a la que BuildSlot.place_tower apoya la torre real.
const GHOST_HEIGHT: float = 0.15

var occupant: Tower
var _hovered: bool = false
var _is_selected: bool = false
var _pulse_time: float = 0.0
var _ghost_root: Node3D
var _ghost_range: Node3D

@onready var _ring: MeshInstance3D = $Ring


func _ready() -> void:
	var ring_mat := _ring.material_override as StandardMaterial3D
	if ring_mat != null:
		_ring.material_override = ring_mat.duplicate()
	_pulse_time = randf() * TAU
	_refresh_visual()


func _process(delta: float) -> void:
	if not _ring.visible:
		return
	_pulse_time += delta * (3.2 if _is_selected else 2.4)
	var pulse := 0.5 + 0.5 * sin(_pulse_time)
	var mat := _ring.material_override as StandardMaterial3D
	if _is_selected:
		# Pulso persistente: no depende del hover ni de dónde esté el mouse.
		var selected_scale := 1.12 + 0.05 * pulse
		_ring.scale = Vector3(selected_scale, 0.45, selected_scale)
		if mat != null:
			mat.albedo_color = Color(
				COLOR_SELECTED.r, COLOR_SELECTED.g, COLOR_SELECTED.b, 0.72 + 0.24 * pulse
			)
		return
	var scale_mult := (1.06 if _hovered else 1.0 + 0.03 * pulse)
	_ring.scale = Vector3(scale_mult, 0.45, scale_mult)
	if mat != null and not _hovered and is_free():
		mat.albedo_color = Color(COLOR_IDLE.r, COLOR_IDLE.g, COLOR_IDLE.b, 0.42 + 0.33 * pulse)


func is_free() -> bool:
	return occupant == null or not is_instance_valid(occupant)


func place_tower(tower: Tower) -> void:
	if tower == null or not is_free():
		return
	add_child(tower)
	tower.position = Vector3(0.0, 0.15, 0.0)
	occupant = tower
	_refresh_visual()


func clear() -> void:
	if is_instance_valid(occupant):
		occupant.queue_free()
	occupant = null
	_refresh_visual()


func set_highlight(on: bool) -> void:
	_hovered = on
	_refresh_visual()


## Selección persistente: el anillo queda destacado aunque el mouse se vaya al menú.
func set_selected(selected: bool) -> void:
	if _is_selected == selected:
		return
	_is_selected = selected
	_refresh_visual()


func _refresh_visual() -> void:
	if _ring == null:
		return
	var free := is_free()
	_ring.visible = free or _hovered or _is_selected
	var mat := _ring.material_override as StandardMaterial3D
	if mat == null:
		return
	if _is_selected:
		mat.albedo_color = COLOR_SELECTED
	elif _hovered:
		mat.albedo_color = COLOR_HOVER_FREE if free else COLOR_HOVER_OCCUPIED
	else:
		mat.albedo_color = COLOR_IDLE


## Muestra una torre fantasma translúcida y el alcance de nivel 0 antes de construir.
func show_ghost_preview(tower_data: TowerData, can_afford: bool) -> void:
	clear_ghost_preview()
	if tower_data == null:
		return
	_ghost_root = Node3D.new()
	_ghost_root.name = "GhostPreview"
	_ghost_root.position = Vector3(0.0, GHOST_HEIGHT, 0.0)
	_ghost_root.process_mode = Node.PROCESS_MODE_DISABLED
	if tower_data.model_scene != null:
		var model: Node = tower_data.model_scene.instantiate()
		_sanitize_ghost(model)
		_apply_ghost_material(model, _make_ghost_material(can_afford))
		_ghost_root.add_child(model)
	add_child(_ghost_root)
	_create_ghost_range(_effective_range(tower_data), can_afford)


## Mismo radio que tendrá la torre real: base del .tres + mejoras permanentes.
func _effective_range(tower_data: TowerData) -> float:
	var preview := StatBlock.new()
	preview.set_base(StatId.RANGE, tower_data.attack_range)
	var tags: Array[String] = tower_data.tags.duplicate()
	tags.append(String(tower_data.id))
	MetaProgress.apply_to_stats(preview, tags, UpgradeData.Target.TOWER)
	return preview.get_stat(StatId.RANGE)


## Elimina el fantasma y el anillo de alcance.
func clear_ghost_preview() -> void:
	if is_instance_valid(_ghost_root):
		if _ghost_root.get_parent() != null:
			_ghost_root.get_parent().remove_child(_ghost_root)
		_ghost_root.queue_free()
	_ghost_root = null
	if is_instance_valid(_ghost_range):
		if _ghost_range.get_parent() != null:
			_ghost_range.get_parent().remove_child(_ghost_range)
		_ghost_range.queue_free()
	_ghost_range = null


## Quita scripts, colisiones, partículas y animaciones: el ghost no debe interactuar.
func _sanitize_ghost(node: Node) -> void:
	var nodes: Array[Node] = [node]
	nodes.append_array(node.find_children("*", "", true, false))
	for n: Node in nodes:
		if n.get_script() != null:
			n.set_script(null)
		if n is CollisionShape3D:
			(n as CollisionShape3D).disabled = true
		elif n is CollisionObject3D:
			(n as CollisionObject3D).collision_layer = 0
			(n as CollisionObject3D).collision_mask = 0
		elif n is GPUParticles3D:
			(n as GPUParticles3D).emitting = false
			(n as GPUParticles3D).visible = false
		elif n is CPUParticles3D:
			(n as CPUParticles3D).emitting = false
			(n as CPUParticles3D).visible = false
		elif n is AnimationPlayer:
			(n as AnimationPlayer).active = false
		elif n is AnimationTree:
			(n as AnimationTree).active = false


func _make_ghost_material(can_afford: bool) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = GHOST_COLOR_OK if can_afford else GHOST_COLOR_BLOCKED
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.emission_enabled = true
	mat.emission = mat.albedo_color
	mat.emission_energy_multiplier = 0.55
	mat.cull_mode = BaseMaterial3D.CULL_BACK
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_OPAQUE_ONLY
	mat.no_depth_test = false
	return mat


func _apply_ghost_material(node: Node, material: StandardMaterial3D) -> void:
	var nodes: Array[Node] = [node]
	nodes.append_array(node.find_children("*", "", true, false))
	for n: Node in nodes:
		var mesh := n as MeshInstance3D
		if mesh != null:
			mesh.material_override = material
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Disco + anillo translúcido en el suelo con el alcance base de la torre.
func _create_ghost_range(radius: float, can_afford: bool) -> void:
	var r := maxf(0.5, radius)
	var color: Color = GHOST_COLOR_OK if can_afford else GHOST_COLOR_BLOCKED
	_ghost_range = Node3D.new()
	_ghost_range.name = "GhostRange"
	_ghost_range.position = Vector3(0.0, 0.06, 0.0)
	_ghost_range.process_mode = Node.PROCESS_MODE_DISABLED

	var disc := MeshInstance3D.new()
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = r
	cylinder.bottom_radius = r
	cylinder.height = 0.02
	cylinder.radial_segments = 48
	cylinder.rings = 1
	disc.mesh = cylinder
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	disc.material_override = _make_range_material(Color(color.r, color.g, color.b, 0.10))
	_ghost_range.add_child(disc)

	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.97
	torus.outer_radius = 1.0
	torus.rings = 48
	torus.ring_segments = 6
	ring.mesh = torus
	ring.scale = Vector3(r, 1.0, r)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.material_override = _make_range_material(Color(color.r, color.g, color.b, 0.55))
	_ghost_range.add_child(ring)

	add_child(_ghost_range)


func _make_range_material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = color
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat

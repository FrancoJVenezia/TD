class_name BuildSlot extends Node3D

const COLOR_IDLE := Color(0.92, 0.76, 0.36, 0.65)
const COLOR_HOVER_FREE := Color(0.32, 0.92, 0.54, 0.92)
const COLOR_HOVER_OCCUPIED := Color(0.42, 0.82, 1.0, 0.85)

var occupant: Tower
var _hovered: bool = false
var _pulse_time: float = 0.0

@onready var _visual: MeshInstance3D = $Visual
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
	_pulse_time += delta * 2.4
	var pulse := 0.5 + 0.5 * sin(_pulse_time)
	var scale_mult := (1.06 if _hovered else 1.0 + 0.03 * pulse)
	_ring.scale = Vector3(scale_mult, 0.45, scale_mult)
	var mat := _ring.material_override as StandardMaterial3D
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


func _refresh_visual() -> void:
	if _ring == null:
		return
	var free := is_free()
	_ring.visible = free or _hovered
	var mat := _ring.material_override as StandardMaterial3D
	if mat == null:
		return
	if _hovered:
		mat.albedo_color = COLOR_HOVER_FREE if free else COLOR_HOVER_OCCUPIED
	else:
		mat.albedo_color = COLOR_IDLE

extends Node

signal slot_selected(slot: BuildSlot)
signal slot_hover_changed(slot: BuildSlot)

const SLOT_COLLISION_MASK: int = 1 << 4
const RAY_LENGTH: float = 1000.0
const TOWER_SCENE: PackedScene = preload("res://scenes/towers/tower.tscn")
## Subida de cámara (+z) cuando el BuildMenu taparía el slot seleccionado.
const CAMERA_LIFT: float = 2.5
const CAMERA_LIFT_DURATION: float = 0.25
## Techo absoluto: más z corta el portal superior en L1/L2.
const CAMERA_MAX_Z: float = 20.0
## Margen extra alrededor del dock centrado para decidir si tapa al slot.
const DOCK_MARGIN: float = 28.0

var _hovered: BuildSlot
var _selected: BuildSlot
## Keystone "primera torre gratis": se consume una vez por partida.
var _free_tower_used: bool = false
var _camera: Camera3D
var _camera_base_z: float = 0.0
var _camera_tween: Tween

@onready var _build_menu: BuildMenu = get_node("../TestUI/BuildMenu")
@onready var _tower_panel: TowerPanel = get_node("../TestUI/TowerPanel")


func _ready() -> void:
	_free_tower_used = false
	_tower_panel.close_requested.connect(clear_selection)
	_build_menu.tower_hovered.connect(_on_tower_hovered)
	_build_menu.tower_unhovered.connect(_on_tower_unhovered)
	GameState.state_changed.connect(_on_state_changed)
	_sync_free_tower()


func _physics_process(_delta: float) -> void:
	if GameState.current != GameState.State.PLAYING:
		_set_hovered_slot(null)
		return
	_update_hovered_slot()


func _unhandled_input(event: InputEvent) -> void:
	if GameState.current != GameState.State.PLAYING:
		return
	if not event is InputEventMouseButton:
		return
	var mouse_event := event as InputEventMouseButton

	if mouse_event.button_index == MOUSE_BUTTON_RIGHT:
		if mouse_event.pressed:
			clear_selection()
		return

	if mouse_event.button_index != MOUSE_BUTTON_LEFT:
		return
	# Selecciona al soltar: si fue un arrastre de camara (o sigue siendolo
	# segun el orden de llamadas) no se seleccionan slots.
	if mouse_event.pressed:
		return
	var rig := get_viewport().get_camera_3d() as LevelCamera
	if rig != null and rig.is_panning():
		return
	if _hovered == null:
		clear_selection()
		return

	if _selected != _hovered:
		_deselect_current()
	_selected = _hovered
	slot_selected.emit(_selected)
	get_viewport().set_input_as_handled()


func clear_selection() -> void:
	_build_menu.close()
	_tower_panel.close()
	_deselect_current()


## Suelta el slot activo: apaga el anillo persistente y borra el ghost.
func _deselect_current() -> void:
	_restore_camera()
	if not is_instance_valid(_selected):
		_selected = null
		return
	_selected.set_selected(false)
	_selected.clear_ghost_preview()
	_selected = null


func _update_hovered_slot() -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		_set_hovered_slot(null)
		return

	var mouse := get_viewport().get_mouse_position()
	var ray_origin := camera.project_ray_origin(mouse)
	var ray_end := ray_origin + camera.project_ray_normal(mouse) * RAY_LENGTH
	var query := PhysicsRayQueryParameters3D.create(ray_origin, ray_end)
	query.collide_with_areas = true
	query.collide_with_bodies = false
	query.collision_mask = SLOT_COLLISION_MASK

	var hit := camera.get_world_3d().direct_space_state.intersect_ray(query)
	var slot: BuildSlot
	if not hit.is_empty():
		var collider := hit["collider"] as Node
		if collider is Area3D:
			slot = collider.get_parent() as BuildSlot
	_set_hovered_slot(slot)


func _set_hovered_slot(slot: BuildSlot) -> void:
	if slot == _hovered:
		return
	if is_instance_valid(_hovered):
		_hovered.set_highlight(false)
	_hovered = slot
	if is_instance_valid(_hovered):
		_hovered.set_highlight(true)
	slot_hover_changed.emit(_hovered)


func _on_slot_selected(slot: BuildSlot) -> void:
	if is_instance_valid(_selected) and _selected != slot:
		_deselect_current()
	_selected = slot
	if is_instance_valid(_selected):
		_selected.set_selected(true)
	if slot.is_free():
		_tower_panel.close()
		_sync_free_tower()
		_build_menu.open_for_slot(slot)
		_maybe_lift_camera(slot)
	else:
		_build_menu.close()
		_restore_camera()
		_tower_panel.open_for(slot.occupant)


func _on_tower_hovered(data: TowerData) -> void:
	if not is_instance_valid(_selected) or not _selected.is_free():
		return
	_selected.show_ghost_preview(data, _can_afford_tower(data))


func _on_tower_unhovered() -> void:
	if is_instance_valid(_selected):
		_selected.clear_ghost_preview()


func _on_tower_chosen(data: TowerData) -> void:
	if not is_instance_valid(_selected) or not _selected.is_free():
		return
	var free_build := _is_free_tower_available()
	var cost: int = 0 if free_build else _discounted_cost(data)
	if not Wallet.try_spend(Wallet.GOLD, cost):
		return
	var tower := TOWER_SCENE.instantiate() as Tower
	if tower == null:
		Wallet.add(Wallet.GOLD, cost)
		return
	_selected.place_tower(tower)
	tower.setup(data)
	# Con la torre gratis se invierte 0: venderla no puede dar oro (anti-exploit).
	tower.invested_gold = cost
	if free_build:
		_free_tower_used = true
		_sync_free_tower()
	EventBus.tower_placed.emit(tower)
	_build_menu.close()
	_restore_camera()
	if is_instance_valid(_selected):
		_selected.set_selected(false)
		_selected.clear_ghost_preview()
	_selected = null


## La torre gratis del keystone solo se puede usar una vez por partida.
func _is_free_tower_available() -> bool:
	return MetaProgress.has_effect(&"first_tower_free") and not _free_tower_used


func _can_afford_tower(data: TowerData) -> bool:
	return _is_free_tower_available() or Wallet.can_afford(Wallet.GOLD, _discounted_cost(data))


## Costo en oro con el descuento de construcción del árbol (mínimo 1).
func _discounted_cost(data: TowerData) -> int:
	return maxi(1, int(round(float(data.cost) * MetaProgress.get_build_discount_mult())))


## Refleja el estado de la torre gratis en el menú de construcción.
func _sync_free_tower() -> void:
	_build_menu.set_free_tower_available(_is_free_tower_available())


func _on_upgrade_requested(tower: Tower) -> void:
	if not is_instance_valid(tower) or not tower.can_upgrade():
		return
	var cost := tower.get_upgrade_cost()
	if not Wallet.try_spend(Wallet.GOLD, cost):
		return
	tower.invested_gold += cost
	tower.apply_upgrade()
	EventBus.tower_upgraded.emit(tower)
	_tower_panel.refresh()


func _on_sell_requested(tower: Tower) -> void:
	if not is_instance_valid(tower) or not is_instance_valid(_selected):
		return
	if _selected.occupant != tower:
		return
	Wallet.add(Wallet.GOLD, tower.get_sell_value())
	EventBus.tower_sold.emit(tower)
	_tower_panel.close()
	_selected.set_selected(false)
	_selected.clear_ghost_preview()
	_selected.clear()
	_selected = null
	_restore_camera()


# --- Cámara: subir el slot por encima del dock ---

func _on_state_changed(_from: int, to: int) -> void:
	if to != GameState.State.PLAYING:
		_restore_camera()


## Si el dock inferior taparía el slot, sube la cámara; si no, la deja en su base.
func _maybe_lift_camera(slot: BuildSlot) -> void:
	_resolve_camera()
	if _camera == null or not is_instance_valid(slot):
		return
	var screen_pos := _camera.unproject_position(slot.global_position)
	# El dock es centrado y acotado: solo subimos si de verdad tapa al slot.
	if not _build_menu.get_dock_rect().grow(DOCK_MARGIN).has_point(screen_pos):
		_restore_camera()
		return
	# Tope relativo a la cámara del nivel: los niveles con cámara más atrás que
	# CAMERA_MAX_Z igual pueden subir, y los antiguos conservan su techo.
	var max_z := maxf(CAMERA_MAX_Z, _camera_base_z + CAMERA_LIFT)
	var target_z := clampf(_camera_base_z + CAMERA_LIFT, _camera_base_z, max_z)
	_apply_camera_lift(target_z - _camera_base_z)


func _restore_camera() -> void:
	if _camera == null:
		return
	_apply_camera_lift(0.0)


## Con LevelCamera el desplazamiento se suma al zoom/paneo; si no, se mueve
## directamente la posicion Z como antes.
func _apply_camera_lift(lift: float) -> void:
	if _camera == null:
		return
	var rig := _camera as LevelCamera
	if rig != null:
		rig.set_lift(lift)
		return
	_tween_camera_z(_camera_base_z + lift)


## La cámara del nivel puede entrar al árbol después que este nodo.
func _resolve_camera() -> void:
	if _camera != null:
		return
	_camera = get_viewport().get_camera_3d()
	if _camera != null:
		_camera_base_z = _camera.position.z


func _tween_camera_z(target_z: float) -> void:
	if _camera == null or is_equal_approx(_camera.position.z, target_z):
		return
	if _camera_tween != null and _camera_tween.is_running():
		_camera_tween.kill()
	_camera_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_camera_tween.tween_property(_camera, "position:z", target_z, CAMERA_LIFT_DURATION)

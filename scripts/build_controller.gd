extends Node

signal slot_selected(slot: BuildSlot)
signal slot_hover_changed(slot: BuildSlot)

const SLOT_COLLISION_MASK: int = 1 << 4
const RAY_LENGTH: float = 1000.0
const TOWER_SCENE: PackedScene = preload("res://scenes/towers/tower.tscn")

var _hovered: BuildSlot
var _selected: BuildSlot

@onready var _build_menu: BuildMenu = get_node("../TestUI/BuildMenu")
@onready var _tower_panel: TowerPanel = get_node("../TestUI/TowerPanel")


func _ready() -> void:
	_build_menu.close_requested.connect(clear_selection)
	_tower_panel.close_requested.connect(clear_selection)
	_build_menu.tower_hovered.connect(_on_tower_hovered)
	_build_menu.tower_unhovered.connect(_on_tower_unhovered)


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
	if not mouse_event.pressed:
		return

	if mouse_event.button_index == MOUSE_BUTTON_RIGHT:
		clear_selection()
		return

	if mouse_event.button_index != MOUSE_BUTTON_LEFT:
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
		_build_menu.open_for_slot(slot)
	else:
		_build_menu.close()
		_tower_panel.open_for(slot.occupant)


func _on_tower_hovered(data: TowerData) -> void:
	if not is_instance_valid(_selected) or not _selected.is_free():
		return
	_selected.show_ghost_preview(data, Wallet.can_afford(Wallet.GOLD, data.cost))


func _on_tower_unhovered() -> void:
	if is_instance_valid(_selected):
		_selected.clear_ghost_preview()


func _on_tower_chosen(data: TowerData) -> void:
	if not is_instance_valid(_selected) or not _selected.is_free():
		return
	if not Wallet.try_spend(Wallet.GOLD, data.cost):
		return
	var tower := TOWER_SCENE.instantiate() as Tower
	if tower == null:
		Wallet.add(Wallet.GOLD, data.cost)
		return
	_selected.place_tower(tower)
	tower.setup(data)
	tower.invested_gold = data.cost
	EventBus.tower_placed.emit(tower)
	_build_menu.close()
	if is_instance_valid(_selected):
		_selected.set_selected(false)
		_selected.clear_ghost_preview()
	_selected = null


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

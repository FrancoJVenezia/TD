class_name BuildMenu extends Control

signal tower_chosen(data: TowerData)
signal close_requested

const TOWER_BUTTON: PackedScene = preload("res://scenes/ui/tower_button.tscn")

@export var available_towers: Array[TowerData] = []

@onready var _buttons_container: HBoxContainer = $Panel/VBox/HBoxContainer
@onready var _close_button: Button = $Panel/VBox/Header/CloseButton


func _ready() -> void:
	visible = false
	_close_button.pressed.connect(func() -> void: close_requested.emit())
	Wallet.balance_changed.connect(_on_balance_changed)
	MetaProgress.tower_unlocked.connect(_on_tower_unlocked)
	GameState.state_changed.connect(_on_state_changed)


func open_for_slot(_slot: BuildSlot) -> void:
	_rebuild_buttons()
	visible = true


## Usa las torres del nivel actual si las define; si no, la lista del .tscn.
func _get_available_towers() -> Array[TowerData]:
	var level_data := GameState.current_level_data
	if level_data != null and not level_data.available_towers.is_empty():
		return level_data.available_towers
	return available_towers


func _rebuild_buttons() -> void:
	_clear_buttons()
	for data: TowerData in _get_available_towers():
		if data == null or not MetaProgress.is_tower_unlocked(data):
			continue
		var button := TOWER_BUTTON.instantiate() as TowerButton
		_buttons_container.add_child(button)
		button.setup(data)
		button.set_affordable(Wallet.can_afford(Wallet.GOLD, data.cost))
		button.pressed.connect(_on_tower_button_pressed.bind(data))


func close() -> void:
	visible = false


func _clear_buttons() -> void:
	for child: Node in _buttons_container.get_children():
		_buttons_container.remove_child(child)
		child.queue_free()


func _on_tower_button_pressed(data: TowerData) -> void:
	tower_chosen.emit(data)


func _on_tower_unlocked(_tower_id: StringName) -> void:
	if visible:
		_rebuild_buttons()


func _on_state_changed(_from: int, to: int) -> void:
	if to != GameState.State.PLAYING:
		close()


func _on_balance_changed(currency: StringName, _value: int) -> void:
	if not visible or currency != Wallet.GOLD:
		return
	for child: Node in _buttons_container.get_children():
		var button := child as TowerButton
		if button != null and button.data != null:
			button.set_affordable(Wallet.can_afford(Wallet.GOLD, button.data.cost))

class_name BuildMenu extends Control

signal tower_chosen(data: TowerData)

const TOWER_BUTTON: PackedScene = preload("res://scenes/ui/tower_button.tscn")

@export var available_towers: Array[TowerData] = []

@onready var _buttons_container: HBoxContainer = $Panel/HBoxContainer


func _ready() -> void:
	visible = false
	Wallet.balance_changed.connect(_on_balance_changed)


func open_for_slot(_slot: BuildSlot) -> void:
	_clear_buttons()
	for data: TowerData in available_towers:
		if not data.unlocked_by_default:
			continue
		var button := TOWER_BUTTON.instantiate() as TowerButton
		_buttons_container.add_child(button)
		button.setup(data)
		button.disabled = not Wallet.can_afford(Wallet.GOLD, data.cost)
		button.pressed.connect(_on_tower_button_pressed.bind(data))
	visible = true


func close() -> void:
	visible = false


func _clear_buttons() -> void:
	for child: Node in _buttons_container.get_children():
		child.queue_free()


func _on_tower_button_pressed(data: TowerData) -> void:
	tower_chosen.emit(data)


func _on_balance_changed(currency: StringName, _value: int) -> void:
	if not visible or currency != Wallet.GOLD:
		return
	for child: Node in _buttons_container.get_children():
		var button := child as TowerButton
		if button != null and button.data != null:
			button.disabled = not Wallet.can_afford(Wallet.GOLD, button.data.cost)

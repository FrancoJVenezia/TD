class_name TowerButton extends Button

var data: TowerData

@onready var _icon: TextureRect = $Icon
@onready var _cost_label: Label = $CostLabel


func setup(tower_data: TowerData) -> void:
	data = tower_data
	text = tower_data.display_name
	if is_node_ready():
		_update_presentation()


func _ready() -> void:
	_update_presentation()


func _update_presentation() -> void:
	if data == null:
		return
	_icon.texture = data.icon
	_icon.visible = data.icon != null
	_cost_label.text = str(data.cost)

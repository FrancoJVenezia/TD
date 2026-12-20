class_name TowerButton extends Button

var data: TowerData

@onready var _icon: TextureRect = $Margin/VBox/Icon
@onready var _name_label: Label = $Margin/VBox/NameLabel
@onready var _cost_label: Label = $Margin/VBox/CostRow/CostLabel


func setup(tower_data: TowerData) -> void:
	data = tower_data
	text = ""
	if is_node_ready():
		_update_presentation()


func _ready() -> void:
	text = ""
	_update_presentation()


func set_affordable(affordable: bool) -> void:
	disabled = not affordable
	if is_node_ready():
		var col := Color("#F4CE74") if affordable else Color("#E05A66")
		_cost_label.add_theme_color_override("font_color", col)
		_icon.modulate = Color.WHITE if affordable else Color(0.55, 0.55, 0.62, 0.85)


func _update_presentation() -> void:
	if data == null:
		return
	_icon.texture = data.icon
	_icon.visible = data.icon != null
	_name_label.text = data.display_name
	_cost_label.text = str(data.cost)
	var stat_line := ""
	if data.delivery == TowerData.Delivery.AURA:
		stat_line = "Aura +25%% Daño / +20%% Cadencia · Rango %.1f" % data.attack_range
	else:
		stat_line = "Daño %.0f · Cadencia %.2f/s · Rango %.1f" % [
			data.damage, data.fire_rate, data.attack_range
		]
	tooltip_text = "%s\n%s\n%s" % [data.display_name, data.description, stat_line]

class_name TowerPanel extends Control

signal upgrade_requested(tower: Tower)
signal sell_requested(tower: Tower)

var _tower: Tower

@onready var _name_label: Label = $Panel/VBox/NameLabel
@onready var _level_label: Label = $Panel/VBox/LevelLabel
@onready var _stats_label: Label = $Panel/VBox/StatsLabel
@onready var _upgrade_button: Button = $Panel/VBox/UpgradeButton
@onready var _sell_button: Button = $Panel/VBox/SellButton


func _ready() -> void:
	visible = false
	Wallet.balance_changed.connect(_on_balance_changed)
	_upgrade_button.pressed.connect(_on_upgrade_pressed)
	_sell_button.pressed.connect(_on_sell_pressed)


func open_for(tower: Tower) -> void:
	if not is_instance_valid(tower):
		return
	_disconnect_tower()
	_tower = tower
	_tower.stats.stat_changed.connect(_on_stats_changed)
	visible = true
	refresh()


func close() -> void:
	_disconnect_tower()
	visible = false


func refresh() -> void:
	if not is_instance_valid(_tower):
		close()
		return

	_name_label.text = _tower.data.display_name if _tower.data != null else "Torre"
	_level_label.text = "Nivel %d" % (_tower.level + 1)
	_stats_label.text = "Daño %.1f · Cadencia %.2f/s · Rango %.1f" % [
		_tower.stats.get_stat(StatId.DAMAGE),
		_tower.stats.get_stat(StatId.FIRE_RATE),
		_tower.stats.get_stat(StatId.RANGE),
	]

	if _tower.can_upgrade():
		var cost := _tower.get_upgrade_cost()
		_upgrade_button.text = "Mejorar (%d)" % cost
		_upgrade_button.disabled = not Wallet.can_afford(Wallet.GOLD, cost)
	else:
		_upgrade_button.text = "Máximo"
		_upgrade_button.disabled = true
	_sell_button.text = "Vender (+%d)" % _tower.get_sell_value()


func _disconnect_tower() -> void:
	if is_instance_valid(_tower) and _tower.stats.stat_changed.is_connected(_on_stats_changed):
		_tower.stats.stat_changed.disconnect(_on_stats_changed)
	_tower = null


func _on_stats_changed(_stat: int, _value: float) -> void:
	refresh()


func _on_balance_changed(_currency: StringName, _value: int) -> void:
	if visible:
		refresh()


func _on_upgrade_pressed() -> void:
	if is_instance_valid(_tower):
		upgrade_requested.emit(_tower)


func _on_sell_pressed() -> void:
	if is_instance_valid(_tower):
		sell_requested.emit(_tower)

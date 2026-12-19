class_name TowerPanel extends Control

signal upgrade_requested(tower: Tower)
signal sell_requested(tower: Tower)
signal close_requested

var _tower: Tower

@onready var _icon: TextureRect = $Panel/VBox/Header/Icon
@onready var _name_label: Label = $Panel/VBox/Header/TitleBox/NameLabel
@onready var _level_label: Label = $Panel/VBox/Header/TitleBox/LevelLabel
@onready var _close_button: Button = $Panel/VBox/Header/CloseButton
@onready var _stats_label: Label = $Panel/VBox/StatsBox/StatsLabel
@onready var _target_button: Button = $Panel/VBox/TargetButton
@onready var _upgrade_button: Button = $Panel/VBox/Actions/UpgradeButton
@onready var _sell_button: Button = $Panel/VBox/Actions/SellButton


func _ready() -> void:
	visible = false
	Wallet.balance_changed.connect(_on_balance_changed)
	GameState.state_changed.connect(_on_state_changed)
	_close_button.pressed.connect(func() -> void: close_requested.emit())
	_target_button.pressed.connect(_on_target_pressed)
	_upgrade_button.pressed.connect(_on_upgrade_pressed)
	_sell_button.pressed.connect(_on_sell_pressed)


func open_for(tower: Tower) -> void:
	if not is_instance_valid(tower):
		return
	_disconnect_tower()
	_tower = tower
	_tower.stats.stat_changed.connect(_on_stats_changed)
	_tower.set_range_visible(true)
	visible = true
	refresh()


func close() -> void:
	_disconnect_tower()
	visible = false


func refresh() -> void:
	if not is_instance_valid(_tower):
		close()
		return

	var data := _tower.data
	_icon.texture = data.icon if data != null else null
	_icon.visible = _icon.texture != null
	_name_label.text = data.display_name if data != null else "Torre"
	var max_lvl := (data.upgrade_levels.size() + 1) if data != null else 1
	_level_label.text = "Nivel %d / %d" % [_tower.level + 1, max_lvl]

	if data != null and data.delivery == TowerData.Delivery.AURA:
		var dmg_pct := int(round((0.25 + _tower.level * 0.12) * 100.0))
		var fr_pct := int(round((0.20 + _tower.level * 0.10) * 100.0))
		var rng := _tower.stats.get_stat(StatId.RANGE)
		_stats_label.text = "Buff Daño: +%d%%\nBuff Cadencia: +%d%%\nRango de Aura: %.1f" % [
			dmg_pct, fr_pct, rng
		]
		_target_button.visible = false
	else:
		var dmg := _tower.stats.get_stat(StatId.DAMAGE)
		var fr := _tower.stats.get_stat(StatId.FIRE_RATE)
		var rng := _tower.stats.get_stat(StatId.RANGE)
		var next_hint := ""
		if _tower.can_upgrade():
			var lv := data.upgrade_levels[_tower.level]
			var bonus_parts: Array[String] = []
			if lv.damage_mult > 1.0:
				bonus_parts.append("+%d%% Daño" % int(round((lv.damage_mult - 1.0) * 100.0)))
			if lv.fire_rate_mult > 1.0:
				bonus_parts.append("+%d%% Cad." % int(round((lv.fire_rate_mult - 1.0) * 100.0)))
			if lv.attack_range_mult > 1.0:
				bonus_parts.append("+%d%% Rango" % int(round((lv.attack_range_mult - 1.0) * 100.0)))
			if not bonus_parts.is_empty():
				next_hint = "\nPróx. mejora: " + ", ".join(bonus_parts)
		_stats_label.text = "Daño: %.1f   ·   Cadencia: %.2f/s\nRango: %.1f%s" % [
			dmg, fr, rng, next_hint
		]
		_target_button.visible = true
		_target_button.text = "Objetivo: %s" % _tower.get_target_mode_label()

	if _tower.can_upgrade():
		var cost := _tower.get_upgrade_cost()
		_upgrade_button.text = "Mejorar (%d)" % cost
		_upgrade_button.disabled = not Wallet.can_afford(Wallet.GOLD, cost)
	else:
		_upgrade_button.text = "Máximo"
		_upgrade_button.disabled = true
	_sell_button.text = "Vender (+%d)" % _tower.get_sell_value()


func _disconnect_tower() -> void:
	if is_instance_valid(_tower):
		_tower.set_range_visible(false)
		if _tower.stats.stat_changed.is_connected(_on_stats_changed):
			_tower.stats.stat_changed.disconnect(_on_stats_changed)
	_tower = null


func _on_stats_changed(_stat: int, _value: float) -> void:
	refresh()


func _on_state_changed(_from: int, to: int) -> void:
	if to != GameState.State.PLAYING:
		close()


func _on_balance_changed(_currency: StringName, _value: int) -> void:
	if visible:
		refresh()


func _on_target_pressed() -> void:
	if is_instance_valid(_tower):
		_tower.cycle_target_mode()
		refresh()


func _on_upgrade_pressed() -> void:
	if is_instance_valid(_tower):
		upgrade_requested.emit(_tower)


func _on_sell_pressed() -> void:
	if is_instance_valid(_tower):
		sell_requested.emit(_tower)

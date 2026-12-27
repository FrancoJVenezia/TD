class_name TowerPanel extends Control

## Panel de torre seleccionada: stats en filas (con delta verde al mejorar),
## objetivo segmentado, y acciones con costo/reembolso visibles.

signal upgrade_requested(tower: Tower)
signal sell_requested(tower: Tower)
signal close_requested

const ICON_DAMAGE: Texture2D = preload("res://assets/ui/icons/icon_upg_damage.png")
const ICON_FIRE_RATE: Texture2D = preload("res://assets/ui/icons/icon_upg_fire_rate.png")
const ICON_RANGE: Texture2D = preload("res://assets/ui/icons/icon_upg_range.png")
const ICON_GOLD: Texture2D = preload("res://assets/ui/icons/icon_gold.png")

const COLOR_NAME := Color(0.62, 0.65, 0.70, 1)
const COLOR_UP := Color(0.42, 0.9, 0.62, 1)
const TARGET_LABELS: Array[String] = ["Primero", "Último", "Cercano", "Fuerte"]
const TARGET_TOOLTIPS: Array[String] = [
	"Ataca al enemigo más adelantado en el camino",
	"Ataca al enemigo más atrasado en el camino",
	"Ataca al enemigo más cercano a la torre",
	"Ataca al enemigo con más vida",
]

var _tower: Tower
var _target_buttons: Array[Button] = []

@onready var _icon: TextureRect = $Panel/VBox/Header/Icon
@onready var _name_label: Label = $Panel/VBox/Header/TitleBox/NameLabel
@onready var _level_label: Label = $Panel/VBox/Header/TitleBox/LevelLabel
@onready var _close_button: Button = $Panel/VBox/Header/CloseButton
@onready var _stats_grid: GridContainer = $Panel/VBox/StatsBox/StatsGrid
@onready var _target_box: VBoxContainer = $Panel/VBox/TargetBox
@onready var _target_options: HBoxContainer = $Panel/VBox/TargetBox/TargetOptions
@onready var _upgrade_button: Button = $Panel/VBox/Actions/UpgradeButton
@onready var _sell_button: Button = $Panel/VBox/Actions/SellButton


func _ready() -> void:
	visible = false
	Wallet.balance_changed.connect(_on_balance_changed)
	GameState.state_changed.connect(_on_state_changed)
	_close_button.pressed.connect(func() -> void: close_requested.emit())
	_upgrade_button.pressed.connect(_on_upgrade_pressed)
	_sell_button.pressed.connect(_on_sell_pressed)
	_build_target_buttons()


func _build_target_buttons() -> void:
	var group := ButtonGroup.new()
	group.allow_unpress = false
	for i in TARGET_LABELS.size():
		var button := Button.new()
		button.toggle_mode = true
		button.button_group = group
		button.theme_type_variation = &"SegmentButton"
		button.text = TARGET_LABELS[i]
		button.tooltip_text = TARGET_TOOLTIPS[i]
		button.custom_minimum_size = Vector2(0, 30)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(_on_target_option_pressed.bind(i))
		_target_options.add_child(button)
		_target_buttons.append(button)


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
	var can_upgrade := _tower.can_upgrade()
	var next_level: TowerLevelData = data.upgrade_levels[_tower.level] if can_upgrade and data != null else null

	if data != null and data.delivery == TowerData.Delivery.AURA:
		_refresh_aura_stats(can_upgrade, next_level)
		_target_box.visible = false
	else:
		_refresh_combat_stats(can_upgrade, next_level)
		_target_box.visible = true
		for i in _target_buttons.size():
			_target_buttons[i].set_pressed_no_signal(i == _tower.target_mode)

	if can_upgrade:
		var cost := _tower.get_upgrade_cost()
		var affordable := Wallet.can_afford(Wallet.GOLD, cost)
		_upgrade_button.text = "Mejorar · %d" % cost
		_upgrade_button.icon = ICON_GOLD
		_upgrade_button.disabled = not affordable
		if affordable:
			_upgrade_button.tooltip_text = "Mejora la torre a nivel %d" % (_tower.level + 2)
		else:
			var missing := maxi(0, cost - Wallet.get_balance(Wallet.GOLD))
			_upgrade_button.tooltip_text = "Te faltan %d de oro" % missing
	else:
		_upgrade_button.text = "Nivel máximo"
		_upgrade_button.icon = null
		_upgrade_button.disabled = true
		_upgrade_button.tooltip_text = ""
	_sell_button.text = "Vender · +%d" % _tower.get_sell_value()
	_sell_button.icon = ICON_GOLD


func _refresh_combat_stats(can_upgrade: bool, next_level: TowerLevelData) -> void:
	var preview := _tower.stats.clone()
	if next_level != null:
		_apply_preview_mod(preview, next_level)
	var rows: Array[Dictionary] = []
	rows.append(_stat_row(
		ICON_DAMAGE, "Daño",
		"%.1f" % _tower.stats.get_stat(StatId.DAMAGE),
		_delta_text(can_upgrade, next_level, next_level != null and next_level.damage_mult > 1.0,
			preview.get_stat(StatId.DAMAGE), next_level.damage_mult if next_level != null else 1.0, "%.1f")
	))
	rows.append(_stat_row(
		ICON_FIRE_RATE, "Cadencia",
		"%.2f/s" % _tower.stats.get_stat(StatId.FIRE_RATE),
		_delta_text(can_upgrade, next_level, next_level != null and next_level.fire_rate_mult > 1.0,
			preview.get_stat(StatId.FIRE_RATE), next_level.fire_rate_mult if next_level != null else 1.0, "%.2f")
	))
	rows.append(_stat_row(
		ICON_RANGE, "Rango",
		"%.1f" % _tower.stats.get_stat(StatId.RANGE),
		_delta_text(can_upgrade, next_level, next_level != null and next_level.attack_range_mult > 1.0,
			preview.get_stat(StatId.RANGE), next_level.attack_range_mult if next_level != null else 1.0, "%.1f")
	))
	_fill_stats(rows)


func _refresh_aura_stats(can_upgrade: bool, next_level: TowerLevelData) -> void:
	var lvl := _tower.level
	var dmg_pct := int(round((0.25 + lvl * Tower.AURA_DAMAGE_PER_LEVEL) * 100.0))
	var fr_pct := int(round((0.20 + lvl * Tower.AURA_FIRE_RATE_PER_LEVEL) * 100.0))
	var next_dmg_pct := int(round((0.25 + (lvl + 1) * Tower.AURA_DAMAGE_PER_LEVEL) * 100.0))
	var next_fr_pct := int(round((0.20 + (lvl + 1) * Tower.AURA_FIRE_RATE_PER_LEVEL) * 100.0))
	var preview := _tower.stats.clone()
	if next_level != null:
		_apply_preview_mod(preview, next_level)
	var rng := _tower.stats.get_stat(StatId.RANGE)
	var rng_next := preview.get_stat(StatId.RANGE)
	var range_changed := next_level != null and next_level.attack_range_mult > 1.0
	var rows: Array[Dictionary] = [
		_stat_row(ICON_DAMAGE, "Buff Daño", "+%d%%" % dmg_pct,
			("→ +%d%%" % next_dmg_pct) if can_upgrade else ""),
		_stat_row(ICON_FIRE_RATE, "Buff Cadencia", "+%d%%" % fr_pct,
			("→ +%d%%" % next_fr_pct) if can_upgrade else ""),
		_stat_row(ICON_RANGE, "Rango de Aura", "%.1f" % rng,
			("→ %.1f" % rng_next) if range_changed else ""),
	]
	_fill_stats(rows)


func _apply_preview_mod(preview: StatBlock, next_level: TowerLevelData) -> void:
	var src := &"ui_preview"
	preview.add_modifier(Modifier.new(StatId.DAMAGE, Modifier.Mode.PCT_ADD, next_level.damage_mult - 1.0, src))
	preview.add_modifier(Modifier.new(StatId.FIRE_RATE, Modifier.Mode.PCT_ADD, next_level.fire_rate_mult - 1.0, src))
	preview.add_modifier(Modifier.new(StatId.RANGE, Modifier.Mode.PCT_ADD, next_level.attack_range_mult - 1.0, src))


func _delta_text(can_upgrade: bool, next_level: TowerLevelData, changed: bool,
		next_value: float, mult: float, fmt: String) -> String:
	if not can_upgrade or next_level == null or not changed:
		return ""
	var pct := int(round((mult - 1.0) * 100.0))
	return ("→ " + fmt + " (+%d%%)") % [next_value, pct]


func _stat_row(icon: Texture2D, stat_name: String, value_text: String, delta_text: String) -> Dictionary:
	return {
		"icon": icon, "name": stat_name, "value": value_text, "delta": delta_text,
	}


func _fill_stats(rows: Array[Dictionary]) -> void:
	for child: Node in _stats_grid.get_children():
		_stats_grid.remove_child(child)
		child.queue_free()
	for row: Dictionary in rows:
		var icon := TextureRect.new()
		icon.custom_minimum_size = Vector2(16, 16)
		icon.texture = row["icon"] as Texture2D
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_stats_grid.add_child(icon)

		var name_label := Label.new()
		name_label.text = row["name"] as String
		name_label.add_theme_color_override("font_color", COLOR_NAME)
		name_label.add_theme_font_size_override("font_size", 12)
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_stats_grid.add_child(name_label)

		var value_label := Label.new()
		value_label.text = row["value"] as String
		value_label.add_theme_font_size_override("font_size", 13)
		value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		value_label.custom_minimum_size = Vector2(50, 0)
		value_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_stats_grid.add_child(value_label)

		var delta_label := Label.new()
		delta_label.text = row["delta"] as String
		delta_label.add_theme_color_override("font_color", COLOR_UP)
		delta_label.add_theme_font_size_override("font_size", 12)
		delta_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		delta_label.custom_minimum_size = Vector2(104, 0)
		delta_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_stats_grid.add_child(delta_label)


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


func _on_target_option_pressed(index: int) -> void:
	if is_instance_valid(_tower):
		_tower.set_target_mode(index)
		refresh()


func _on_upgrade_pressed() -> void:
	if is_instance_valid(_tower):
		upgrade_requested.emit(_tower)


func _on_sell_pressed() -> void:
	if is_instance_valid(_tower):
		sell_requested.emit(_tower)

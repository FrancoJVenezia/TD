class_name UpgradesScreen extends Control

## Tienda de mejoras permanentes y desbloqueo de torres con gemas.
## Reacciona por señales a Wallet y MetaProgress.

signal back_pressed

const ICON_GEMS: Texture2D = preload("res://assets/ui/icons/icon_gems.png")
const ICON_UPG_DAMAGE: Texture2D = preload("res://assets/ui/icons/icon_upg_damage.png")
const ICON_UPG_FIRE_RATE: Texture2D = preload("res://assets/ui/icons/icon_upg_fire_rate.png")
const ICON_UPG_RANGE: Texture2D = preload("res://assets/ui/icons/icon_upg_range.png")
const ICON_UPG_GOLD: Texture2D = preload("res://assets/ui/icons/icon_upg_gold.png")
const ICON_UPG_HEALTH: Texture2D = preload("res://assets/ui/icons/icon_health.png")

## Torres que se compran con gemas. Se listan solo si no vienen desbloqueadas.
const SHOP_TOWERS: Array[TowerData] = [
	preload("res://data/towers/support_tower.tres"),
	preload("res://data/towers/alchemist_tower.tres"),
	preload("res://data/towers/tesla_tower.tres"),
	preload("res://data/towers/ballista_tower.tres"),
	preload("res://data/towers/mine_tower.tres"),
	preload("res://data/towers/vortex_tower.tres"),
]

const UPGRADE_ICONS: Dictionary = {
	&"tower_damage": ICON_UPG_DAMAGE,
	&"basic_fire_rate": ICON_UPG_FIRE_RATE,
	&"tower_range": ICON_UPG_RANGE,
	&"enemy_gold": ICON_UPG_GOLD,
	&"base_health": ICON_UPG_HEALTH,
}

@onready var _gems_label: Label = $Margin/Center/Panel/VBox/Header/GemsPill/HBox/GemsLabel
@onready var _list: VBoxContainer = $Margin/Center/Panel/VBox/Scroll/List
@onready var _back_button: Button = $Margin/Center/Panel/VBox/Footer/BackButton


func _ready() -> void:
	visible = false
	_back_button.pressed.connect(func() -> void: back_pressed.emit())
	Wallet.balance_changed.connect(_on_balance_changed)
	MetaProgress.upgrade_purchased.connect(_on_upgrade_purchased)
	MetaProgress.tower_unlocked.connect(_on_tower_unlocked)
	_update_gems_label()
	_build_rows()


func show_shop() -> void:
	visible = true
	_update_gems_label()
	_build_rows()


func _update_gems_label() -> void:
	if _gems_label != null:
		_gems_label.text = str(Wallet.get_balance(Wallet.GEMS))


## El tema global pinta el relleno de rojo (barra de vida del boss): acá va esmeralda.
func _make_progress_fill() -> StyleBoxFlat:
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color("#28C76F")
	fill.corner_radius_top_left = 4
	fill.corner_radius_top_right = 4
	fill.corner_radius_bottom_right = 4
	fill.corner_radius_bottom_left = 4
	return fill


func _build_rows() -> void:
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()

	var upg_header := Label.new()
	upg_header.text = "MEJORAS GLOBALES"
	upg_header.theme_type_variation = &"SectionLabel"
	upg_header.add_theme_font_size_override("font_size", 18)
	_list.add_child(upg_header)

	for upgrade in MetaProgress.get_upgrades():
		_list.add_child(_make_upgrade_card(upgrade))

	_build_tower_section()


func _build_tower_section() -> void:
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 8)
	_list.add_child(gap)

	var title := Label.new()
	title.text = "TORRES DESBLOQUEABLES"
	title.theme_type_variation = &"SectionLabel"
	title.add_theme_font_size_override("font_size", 18)
	_list.add_child(title)

	for tower in SHOP_TOWERS:
		if tower != null and not tower.unlocked_by_default:
			_list.add_child(_make_tower_card(tower))


func _make_upgrade_card(upgrade: UpgradeData) -> PanelContainer:
	var card := PanelContainer.new()
	card.theme_type_variation = &"CardPanel"

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	card.add_child(row)

	var icon_tex: Texture2D = UPGRADE_ICONS.get(upgrade.id, ICON_UPG_DAMAGE)
	var icon := TextureRect.new()
	icon.custom_minimum_size = Vector2(52, 52)
	icon.texture = icon_tex
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(icon)

	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 4)

	var level := MetaProgress.get_level(upgrade.id)
	var top_line := HBoxContainer.new()
	top_line.add_theme_constant_override("separation", 10)

	var title := Label.new()
	title.text = upgrade.display_name
	title.add_theme_font_size_override("font_size", 18)
	top_line.add_child(title)

	var lvl_badge := Label.new()
	lvl_badge.text = "Nv. %d / %d" % [level, upgrade.max_level]
	lvl_badge.add_theme_color_override("font_color", Color("#F0C66B"))
	lvl_badge.add_theme_font_size_override("font_size", 14)
	lvl_badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	top_line.add_child(lvl_badge)
	info.add_child(top_line)

	var desc := Label.new()
	var bonus := upgrade.get_current_bonus_text(level)
	desc.text = "%s · Actual: %s" % [upgrade.description, bonus]
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.add_theme_color_override("font_color", Color("#B6C2D4"))
	desc.add_theme_font_size_override("font_size", 13)
	info.add_child(desc)

	var progress := ProgressBar.new()
	progress.custom_minimum_size = Vector2(0, 8)
	progress.max_value = float(maxi(1, upgrade.max_level))
	progress.value = float(level)
	progress.show_percentage = false
	progress.add_theme_stylebox_override("fill", _make_progress_fill())
	info.add_child(progress)

	row.add_child(info)

	var button := Button.new()
	button.custom_minimum_size = Vector2(86, 40)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.add_theme_constant_override("h_separation", 6)
	button.add_theme_constant_override("icon_max_width", 20)
	button.theme_type_variation = &"PrimaryFlatButton"
	if MetaProgress.is_maxed(upgrade):
		button.text = "Máx."
		button.disabled = true
	else:
		var cost := MetaProgress.get_upgrade_cost(upgrade.id)
		button.text = str(cost)
		button.icon = ICON_GEMS
		button.disabled = not MetaProgress.can_buy(upgrade)
		button.tooltip_text = upgrade.description
		button.pressed.connect(_on_buy_pressed.bind(upgrade))
	row.add_child(button)
	return card


func _make_tower_card(tower_data: TowerData) -> PanelContainer:
	var card := PanelContainer.new()
	card.theme_type_variation = &"CardPanel"

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	card.add_child(row)

	var icon := TextureRect.new()
	icon.custom_minimum_size = Vector2(56, 56)
	icon.texture = tower_data.icon
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(icon)

	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 4)

	var title := Label.new()
	title.text = tower_data.display_name
	title.add_theme_font_size_override("font_size", 18)
	info.add_child(title)

	var description := Label.new()
	description.text = tower_data.description
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	description.add_theme_color_override("font_color", Color("#B6C2D4"))
	description.add_theme_font_size_override("font_size", 13)
	info.add_child(description)

	row.add_child(info)

	var button := Button.new()
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.add_theme_constant_override("h_separation", 6)
	button.add_theme_constant_override("icon_max_width", 20)
	button.theme_type_variation = &"PrimaryFlatButton"
	if MetaProgress.is_tower_unlocked(tower_data):
		button.custom_minimum_size = Vector2(124, 40)
		button.text = "Desbloqueada"
		button.disabled = true
	else:
		button.custom_minimum_size = Vector2(86, 40)
		button.text = str(tower_data.gems_cost)
		button.icon = ICON_GEMS
		button.disabled = not Wallet.can_afford(Wallet.GEMS, tower_data.gems_cost)
		button.tooltip_text = tower_data.description
		button.pressed.connect(_on_unlock_tower_pressed.bind(tower_data))
	row.add_child(button)
	return card


func _on_buy_pressed(upgrade: UpgradeData) -> void:
	MetaProgress.buy(upgrade)


func _on_upgrade_purchased(_id: StringName, _level: int) -> void:
	_build_rows()


func _on_unlock_tower_pressed(tower_data: TowerData) -> void:
	MetaProgress.try_unlock_tower(tower_data)


func _on_tower_unlocked(_tower_id: StringName) -> void:
	_build_rows()


func _on_balance_changed(currency: StringName, _value: int) -> void:
	if currency != Wallet.GEMS:
		return
	_update_gems_label()
	if visible:
		_build_rows()

class_name TowerButton extends Button

## Tarjeta de torre del menú de construcción: rol con color, costo, atajo
## numérico, badge de torre gratis y estado bloqueada (sin desbloquear).

const GOLD_ICON: Texture2D = preload("res://assets/ui/icons/icon_gold.png")
const GEMS_ICON: Texture2D = preload("res://assets/ui/icons/icon_gems.png")
const COLOR_COST_OK := Color("#F4CE74")
const COLOR_COST_MISSING := Color("#E05A66")
const COLOR_TEXT := Color(0.949, 0.945, 0.925, 1)
const COLOR_LOCKED_TEXT := Color(0.62, 0.65, 0.70, 0.9)
const COLOR_GEMS := Color(0.752941, 0.568627, 0.968627, 1)

const ROLE_NAMES := {
	&"damage": "DAÑO",
	&"area": "ÁREA",
	&"control": "CONTROL",
	&"aura": "AURA",
	&"economy": "ECONOMÍA",
	&"chain": "CADENA",
	&"pierce": "PERFORANTE",
	&"dot": "VENENO",
}
const ROLE_COLORS := {
	&"damage": Color("#FF9C7A"),
	&"area": Color("#FFB454"),
	&"control": Color("#6BD4FF"),
	&"aura": Color("#C79BFF"),
	&"economy": Color("#F4CE74"),
	&"chain": Color("#8FE3FF"),
	&"pierce": Color("#F2A65A"),
	&"dot": Color("#8FE38B"),
}

var data: TowerData
var unlocked: bool = true
var _affordable: bool = true
var _free: bool = false
var _hotkey: int = 0
## Costo en oro con descuentos aplicados (-1 = usar data.cost).
var _cost_override: int = -1

@onready var _icon: TextureRect = $Margin/VBox/Icon
@onready var _name_label: Label = $Margin/VBox/NameLabel
@onready var _role_label: Label = $Margin/VBox/RoleLabel
@onready var _cost_icon: TextureRect = $Margin/VBox/CostRow/CostIcon
@onready var _cost_label: Label = $Margin/VBox/CostRow/CostLabel
@onready var _key_badge: Label = $KeyBadge
@onready var _free_badge: PanelContainer = $FreeBadge


## Rol legible de la torre según sus tags/entrega (para color y etiqueta).
static func role_for(tower_data: TowerData) -> StringName:
	if tower_data == null:
		return &"damage"
	if tower_data.delivery == TowerData.Delivery.AURA \
			or tower_data.tags.has("support") or tower_data.tags.has("aura"):
		return &"aura"
	if tower_data.tags.has("economy"):
		return &"economy"
	if tower_data.tags.has("control") or tower_data.tags.has("slow") \
			or tower_data.tags.has("gravity"):
		return &"control"
	if tower_data.tags.has("chain") or tower_data.tags.has("electric"):
		return &"chain"
	if tower_data.tags.has("pierce"):
		return &"pierce"
	if tower_data.tags.has("dot") or tower_data.tags.has("acid"):
		return &"dot"
	if tower_data.delivery == TowerData.Delivery.AREA_PULSE or tower_data.tags.has("aoe"):
		return &"area"
	return &"damage"


## Línea de stats clave que se muestra en el encabezado al hacer hover.
static func stats_text(tower_data: TowerData) -> String:
	if tower_data == null:
		return ""
	if tower_data.delivery == TowerData.Delivery.AURA:
		return "Aura: +25%% daño · +20%% cadencia · Rango %.1f" % tower_data.attack_range
	return "Daño %.0f · Cadencia %.1f/s · Rango %.1f" % [
		tower_data.damage, tower_data.fire_rate, tower_data.attack_range
	]


func setup(tower_data: TowerData, is_unlocked: bool = true) -> void:
	data = tower_data
	unlocked = is_unlocked
	text = ""
	if is_node_ready():
		_update_presentation()


func _ready() -> void:
	text = ""
	_update_presentation()


func set_affordable(affordable: bool) -> void:
	_affordable = affordable
	if is_node_ready():
		_update_presentation()


func set_free(available: bool) -> void:
	_free = available
	if is_node_ready():
		_update_presentation()


func set_hotkey(index: int) -> void:
	_hotkey = index
	if is_node_ready():
		_apply_hotkey()


func set_cost_override(cost: int) -> void:
	_cost_override = cost
	if is_node_ready():
		_update_presentation()


func _apply_hotkey() -> void:
	_key_badge.text = str(_hotkey) if _hotkey > 0 else ""
	_key_badge.visible = _hotkey > 0 and unlocked


func _update_presentation() -> void:
	if data == null or not is_node_ready():
		return
	_icon.texture = data.icon
	_icon.visible = data.icon != null
	_name_label.text = data.display_name

	if not unlocked:
		disabled = true
		_icon.modulate = Color(0.42, 0.44, 0.5, 0.55)
		_name_label.add_theme_color_override("font_color", COLOR_LOCKED_TEXT)
		_role_label.text = "BLOQUEADA"
		_role_label.add_theme_color_override("font_color", COLOR_LOCKED_TEXT)
		_cost_icon.texture = GEMS_ICON
		_cost_label.text = str(data.gems_cost) if data.gems_cost > 0 else "—"
		_cost_label.add_theme_color_override("font_color", COLOR_GEMS)
		_free_badge.visible = false
		_apply_hotkey()
		tooltip_text = "%s\n%s\nBloqueada · Desbloqueala en Mejoras por %d gemas." % [
			data.display_name, data.description, data.gems_cost
		]
		return

	disabled = false
	_icon.modulate = Color.WHITE if _affordable else Color(0.55, 0.55, 0.62, 0.85)
	_name_label.add_theme_color_override("font_color", COLOR_TEXT)
	var role := role_for(data)
	_role_label.text = ROLE_NAMES.get(role, "DAÑO")
	_role_label.add_theme_color_override("font_color", ROLE_COLORS.get(role, COLOR_COST_OK))
	_cost_icon.texture = GOLD_ICON
	_cost_label.text = str(_cost_override if _cost_override >= 0 else data.cost)
	_cost_label.add_theme_color_override("font_color", COLOR_COST_OK if _affordable else COLOR_COST_MISSING)
	_free_badge.visible = _free
	_apply_hotkey()
	tooltip_text = "%s\n%s\n%s" % [data.display_name, data.description, stats_text(data)]

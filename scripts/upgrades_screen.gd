class_name UpgradesScreen extends Control

## Árbol de Habilidades permanente ("Consejo de Torres") y desbloqueo de torres.
## Reacciona por señales a Wallet y MetaProgress.

signal back_pressed

## Líneas conectoras del árbol, dibujadas con _draw().
class TreeLines extends Control:
	const LINE_UNLOCKED: Color = Color("#28C76F")
	const LINE_LOCKED: Color = Color("#4A5260")

	var connections: Array[Dictionary] = []

	func _draw() -> void:
		for connection in connections:
			var from: Vector2 = connection.get("from", Vector2.ZERO)
			var to: Vector2 = connection.get("to", Vector2.ZERO)
			var unlocked: bool = connection.get("unlocked", false)
			var color := LINE_UNLOCKED if unlocked else LINE_LOCKED
			draw_line(from, to, color, 3.0, true)
			draw_circle(from, 3.5, color)
			draw_circle(to, 3.5, color)

const ICON_GEMS: Texture2D = preload("res://assets/ui/icons/icon_gems.png")

## Torres que se compran con gemas. Se listan solo si no vienen desbloqueadas.
const SHOP_TOWERS: Array[TowerData] = [
	preload("res://data/towers/support_tower.tres"),
	preload("res://data/towers/alchemist_tower.tres"),
	preload("res://data/towers/tesla_tower.tres"),
	preload("res://data/towers/ballista_tower.tres"),
	preload("res://data/towers/mine_tower.tres"),
	preload("res://data/towers/vortex_tower.tres"),
]

const BRANCH_ORDER: Array[StringName] = [&"economia", &"arsenal", &"elementos", &"fortaleza"]
const BRANCH_NAMES: Dictionary = {
	&"economia": "Economía",
	&"arsenal": "Arsenal",
	&"elementos": "Elementos",
	&"fortaleza": "Fortaleza",
}

const NODE_SIZE: float = 62.0
const NODE_BADGE_HEIGHT: float = 24.0
const COLUMN_GAP: float = 6.0
const ROW_Y: Array[float] = [64.0, 192.0, 320.0]
const TREE_FALLBACK_WIDTH: float = 852.0
const TAB_ANIM_DURATION: float = 0.25

const COLOR_EMERALD: Color = Color("#28C76F")
const COLOR_GOLD: Color = Color("#F0C66B")
const COLOR_STEEL: Color = Color("#4A5260")
const COLOR_TEXT_DIM: Color = Color("#B6C2D4")
const COLOR_TEXT_MUTED: Color = Color("#6A7280")
const COLOR_NODE_BG: Color = Color("#17191E")
const COLOR_NODE_BG_UNLOCKED: Color = Color("#14241B")
const COLOR_NODE_BG_OWNED: Color = Color("#1C3A2A")
const COLOR_AMBER: Color = Color("#E0A44A")
const COLOR_PANEL_SLATE: Color = Color("#141922")

@onready var _gems_pill: Control = $Margin/Center/Panel/VBox/Header/GemsPill
@onready var _gems_label: Label = $Margin/Center/Panel/VBox/Header/GemsPill/HBox/GemsLabel
@onready var _header_back_button: Button = $Margin/Center/Panel/VBox/Header/HeaderBackButton
@onready var _skills_tab: Button = $Margin/Center/Panel/VBox/Tabs/SkillsTab
@onready var _towers_tab: Button = $Margin/Center/Panel/VBox/Tabs/TowersTab
@onready var _reset_button: Button = $Margin/Center/Panel/VBox/Header/ResetButton
@onready var _skills_page: Control = $Margin/Center/Panel/VBox/Content/MainColumn/SkillsPage
@onready var _tree_area: Control = $Margin/Center/Panel/VBox/Content/MainColumn/SkillsPage/TreeArea
@onready var _towers_page: ScrollContainer = $Margin/Center/Panel/VBox/Content/MainColumn/TowersPage
@onready var _towers_list: VBoxContainer = $Margin/Center/Panel/VBox/Content/MainColumn/TowersPage/TowersList
@onready var _inspector: PanelContainer = $Margin/Center/Panel/VBox/Content/Inspector
@onready var _inspector_box: VBoxContainer = $Margin/Center/Panel/VBox/Content/Inspector/InspectorLayout/InspectorScroll/InspectorBox
@onready var _inspector_footer: VBoxContainer = $Margin/Center/Panel/VBox/Content/Inspector/InspectorLayout/InspectorFooter
@onready var _back_button: Button = $Margin/Center/Panel/VBox/Footer/BackButton

var _lines: TreeLines
var _tab_tween: Tween
var _selected_id: StringName = &""
var _showing_towers: bool = false
var _rebuilding_tree: bool = false
## id -> botón/etiqueta de cada nodo, para re-estilar sin reconstruir el árbol.
var _node_buttons: Dictionary = {}
var _node_badges: Dictionary = {}
var _last_click_id: StringName = &""
var _last_click_msec: int = 0


func _ready() -> void:
	visible = false
	_back_button.pressed.connect(func() -> void: back_pressed.emit())
	_header_back_button.pressed.connect(func() -> void: back_pressed.emit())
	_reset_button.pressed.connect(_on_reset_pressed)
	_skills_tab.pressed.connect(_show_tab.bind(false, true))
	_towers_tab.pressed.connect(_show_tab.bind(true, true))
	_tree_area.resized.connect(_on_tree_area_resized)
	Wallet.balance_changed.connect(_on_balance_changed)
	MetaProgress.tower_unlocked.connect(_on_tower_unlocked)
	MetaProgress.changed.connect(_on_progress_changed)
	_update_gems_label()
	_show_tab(false, false)


func show_shop() -> void:
	visible = true
	_update_gems_label()
	_ensure_selection()
	_build_tree()
	_build_tower_cards()
	_refresh_inspector()


func _show_tab(towers: bool, animate: bool = true) -> void:
	_showing_towers = towers
	_skills_page.visible = not towers
	_towers_page.visible = towers
	_inspector.visible = not towers
	_skills_tab.theme_type_variation = &"GhostButton" if towers else &"PrimaryFlatButton"
	_towers_tab.theme_type_variation = &"PrimaryFlatButton" if towers else &"GhostButton"

	# El tab seleccionado ocupa 2/3 del ancho y el otro 1/3.
	var skills_ratio := 1.0 if towers else 2.0
	var towers_ratio := 2.0 if towers else 1.0
	if animate:
		if _tab_tween != null and _tab_tween.is_valid():
			_tab_tween.kill()
		_tab_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_tab_tween.tween_property(_skills_tab, "size_flags_stretch_ratio", skills_ratio, TAB_ANIM_DURATION)
		_tab_tween.tween_property(_towers_tab, "size_flags_stretch_ratio", towers_ratio, TAB_ANIM_DURATION)
	else:
		_skills_tab.size_flags_stretch_ratio = skills_ratio
		_towers_tab.size_flags_stretch_ratio = towers_ratio

	if towers:
		_build_tower_cards()
	else:
		_build_tree()
		_refresh_inspector()


func _update_gems_label() -> void:
	_gems_label.text = str(Wallet.get_balance(Wallet.GEMS))


func _ensure_selection() -> void:
	if MetaProgress.get_upgrade(_selected_id) != null:
		return
	var all := MetaProgress.get_upgrades()
	if not all.is_empty():
		_selected_id = all[0].id


# --- Árbol de habilidades ---------------------------------------------------

func _build_tree() -> void:
	if _rebuilding_tree:
		return
	_rebuilding_tree = true
	_node_buttons.clear()
	_node_badges.clear()
	for child in _tree_area.get_children():
		_tree_area.remove_child(child)
		child.queue_free()

	var tree_width := _tree_area.size.x
	if tree_width < 200.0:
		tree_width = TREE_FALLBACK_WIDTH
	var column_width := (
		(tree_width - COLUMN_GAP * float(BRANCH_ORDER.size() - 1)) / float(BRANCH_ORDER.size())
	)

	_lines = TreeLines.new()
	_lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lines.set_anchors_preset(Control.PRESET_FULL_RECT)
	_tree_area.add_child(_lines)

	var connections: Array[Dictionary] = []
	for branch_index in BRANCH_ORDER.size():
		var branch := BRANCH_ORDER[branch_index]
		var column_x := float(branch_index) * (column_width + COLUMN_GAP)
		_add_branch_header(branch, column_x, column_width)

		var upgrades := MetaProgress.get_branch_upgrades(branch)
		upgrades.sort_custom(_sort_by_tier_and_lane)
		var rects: Dictionary = {}
		for upgrade in upgrades:
			var node_rect := _node_rect(upgrade, column_x, column_width)
			_make_node(upgrade, node_rect.position)
			rects[upgrade.id] = node_rect

		for upgrade in upgrades:
			if upgrade.tier < 2:
				continue
			var target_rect: Rect2 = rects.get(upgrade.id, Rect2())
			for prereq_id in _visual_parents(upgrade):
				var source_rect: Rect2 = rects.get(prereq_id, Rect2())
				connections.append(_make_connection(source_rect, target_rect, upgrade))

	_lines.connections = connections
	_lines.queue_redraw()
	_rebuilding_tree = false


## Padres visuales de un nodo: sus prerrequisitos o, en keystones, todo el T2 de la rama.
func _visual_parents(upgrade: UpgradeData) -> Array[StringName]:
	var parents: Array[StringName] = []
	if not upgrade.prerequisites.is_empty():
		parents.assign(upgrade.prerequisites)
		return parents
	if upgrade.tier == 3:
		for other in MetaProgress.get_branch_upgrades(upgrade.branch):
			if other.tier == 2:
				parents.append(other.id)
	return parents


func _sort_by_tier_and_lane(a: UpgradeData, b: UpgradeData) -> bool:
	if a.tier != b.tier:
		return a.tier < b.tier
	return a.grid_col < b.grid_col


func _node_rect(upgrade: UpgradeData, column_x: float, column_width: float) -> Rect2:
	var row := clampi(upgrade.tier - 1, 0, ROW_Y.size() - 1)
	var y := ROW_Y[row]
	var x := column_x
	if upgrade.tier == 2:
		var lane := clampi(upgrade.grid_col, 0, 1)
		x += 18.0 + float(lane) * (column_width - NODE_SIZE - 36.0)
	else:
		x += (column_width - NODE_SIZE) * 0.5
	return Rect2(Vector2(x, y), Vector2(NODE_SIZE, NODE_SIZE))


func _make_connection(source: Rect2, target: Rect2, upgrade: UpgradeData) -> Dictionary:
	return {
		"from": source.get_center() + Vector2(0.0, source.size.y * 0.5 + NODE_BADGE_HEIGHT + 2.0),
		"to": target.get_center() - Vector2(0.0, target.size.y * 0.5 + 2.0),
		"unlocked": MetaProgress.is_node_unlocked(upgrade),
	}


func _add_branch_header(branch: StringName, column_x: float, column_width: float) -> void:
	var header := VBoxContainer.new()
	header.position = Vector2(column_x, 0.0)
	header.size = Vector2(column_width, 48.0)
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_theme_constant_override("separation", 0)

	var name_label := Label.new()
	name_label.text = BRANCH_NAMES.get(branch, String(branch))
	name_label.add_theme_font_size_override("font_size", 20)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	header.add_child(name_label)

	var pts_label := Label.new()
	pts_label.text = "%d pts" % MetaProgress.get_branch_points(branch)
	pts_label.add_theme_color_override("font_color", COLOR_GOLD)
	pts_label.add_theme_font_size_override("font_size", 15)
	pts_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	header.add_child(pts_label)

	_tree_area.add_child(header)


func _make_node(upgrade: UpgradeData, node_position: Vector2) -> void:
	var holder := VBoxContainer.new()
	holder.position = node_position
	holder.size = Vector2(NODE_SIZE, NODE_SIZE + NODE_BADGE_HEIGHT)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_theme_constant_override("separation", 2)

	var button := Button.new()
	button.custom_minimum_size = Vector2(NODE_SIZE, NODE_SIZE)
	button.icon = upgrade.icon
	button.expand_icon = true
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.add_theme_constant_override("icon_max_width", 34)
	button.focus_mode = Control.FOCUS_NONE
	button.tooltip_text = upgrade.display_name
	button.gui_input.connect(_on_node_gui_input.bind(upgrade))
	holder.add_child(button)

	var badge := Label.new()
	badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	badge.add_theme_font_size_override("font_size", 14)
	holder.add_child(badge)
	_node_buttons[upgrade.id] = button
	_node_badges[upgrade.id] = badge

	_tree_area.add_child(holder)
	_style_node(button, badge, upgrade)


func _style_node(button: Button, badge: Label, upgrade: UpgradeData) -> void:
	var level := MetaProgress.get_level(upgrade.id)
	var unlocked := MetaProgress.is_node_unlocked(upgrade)
	var is_keystone := upgrade.node_kind == UpgradeData.NodeKind.KEYSTONE
	var selected := upgrade.id == _selected_id

	var bg := COLOR_NODE_BG
	var border := COLOR_STEEL
	if unlocked:
		bg = COLOR_NODE_BG_OWNED if level > 0 else COLOR_NODE_BG_UNLOCKED
		border = COLOR_EMERALD
	if is_keystone:
		border = COLOR_GOLD
	if selected:
		border = border.lightened(0.35)

	var radius := int(NODE_SIZE * 0.5) if is_keystone else (14 if upgrade.tier == 2 else 10)
	var border_width := 3 if selected else 2
	button.add_theme_stylebox_override("normal", _make_node_style(bg, border, radius, border_width))
	button.add_theme_stylebox_override(
		"hover", _make_node_style(bg.lightened(0.06), border.lightened(0.15), radius, border_width)
	)
	button.add_theme_stylebox_override(
		"pressed", _make_node_style(bg.darkened(0.12), border, radius, border_width)
	)
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	button.modulate = Color.WHITE if unlocked else Color(0.62, 0.66, 0.72)

	badge.text = "Nv %d/%d" % [level, upgrade.max_level]
	if level > 0:
		badge.add_theme_color_override("font_color", COLOR_GOLD)
	elif unlocked:
		badge.add_theme_color_override("font_color", COLOR_EMERALD)
	else:
		badge.add_theme_color_override("font_color", COLOR_TEXT_MUTED)


func _make_node_style(bg: Color, border: Color, radius: int, border_width: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(border_width)
	style.set_corner_radius_all(radius)
	style.content_margin_left = 6.0
	style.content_margin_top = 6.0
	style.content_margin_right = 6.0
	style.content_margin_bottom = 6.0
	return style


# --- Inspector --------------------------------------------------------------

func _refresh_inspector() -> void:
	for child in _inspector_box.get_children():
		_inspector_box.remove_child(child)
		child.queue_free()
	for child in _inspector_footer.get_children():
		_inspector_footer.remove_child(child)
		child.queue_free()

	var upgrade := MetaProgress.get_upgrade(_selected_id)
	if upgrade == null:
		var hint := Label.new()
		hint.text = "Seleccioná un nodo del árbol para ver su detalle."
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		hint.add_theme_color_override("font_color", COLOR_TEXT_DIM)
		hint.add_theme_font_size_override("font_size", 17)
		_inspector_box.add_child(hint)
		return

	var level := MetaProgress.get_level(upgrade.id)

	var icon := TextureRect.new()
	icon.texture = upgrade.icon
	icon.custom_minimum_size = Vector2(64, 64)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_inspector_box.add_child(icon)

	var title := Label.new()
	title.text = upgrade.display_name
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.add_theme_font_size_override("font_size", 26)
	_inspector_box.add_child(title)

	var kind := Label.new()
	kind.text = "%s · %s" % [
		_kind_name(upgrade),
		BRANCH_NAMES.get(upgrade.branch, String(upgrade.branch)),
	]
	kind.add_theme_font_size_override("font_size", 16)
	kind.add_theme_color_override(
		"font_color",
		COLOR_GOLD if upgrade.node_kind == UpgradeData.NodeKind.KEYSTONE else COLOR_EMERALD
	)
	_inspector_box.add_child(kind)

	var level_label := Label.new()
	level_label.text = "Nivel %d / %d" % [level, upgrade.max_level]
	level_label.add_theme_font_size_override("font_size", 17)
	level_label.add_theme_color_override("font_color", COLOR_GOLD)
	_inspector_box.add_child(level_label)

	_add_requirements(upgrade)

	# Separador sutil entre el estado y la descripción.
	var separator := HSeparator.new()
	separator.modulate = Color(1.0, 1.0, 1.0, 0.35)
	_inspector_box.add_child(separator)

	var description := Label.new()
	description.text = upgrade.description
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	description.add_theme_font_size_override("font_size", 17)
	description.add_theme_color_override("font_color", COLOR_TEXT_DIM)
	_inspector_box.add_child(description)

	var effect := Label.new()
	var next_level := mini(level + 1, upgrade.max_level)
	if level >= upgrade.max_level:
		effect.text = "Efecto: %s (máximo)" % upgrade.get_current_bonus_text(level)
	else:
		effect.text = "Actual: %s\nSiguiente: %s" % [
			upgrade.get_current_bonus_text(level),
			upgrade.get_current_bonus_text(next_level),
		]
	effect.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	effect.add_theme_font_size_override("font_size", 16)
	effect.add_theme_color_override("font_color", COLOR_EMERALD)
	_inspector_box.add_child(effect)

	if not MetaProgress.is_maxed(upgrade):
		var cost := MetaProgress.get_upgrade_cost(upgrade.id)
		var status_text := ""
		if not MetaProgress.is_node_unlocked(upgrade):
			status_text = "Cumplí los requisitos"
		elif not Wallet.can_afford(Wallet.GEMS, cost):
			status_text = "Te faltan %d gemas" % (cost - Wallet.get_balance(Wallet.GEMS))
		if not status_text.is_empty():
			var status := Label.new()
			status.text = status_text
			status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			status.add_theme_font_size_override("font_size", 15)
			status.add_theme_color_override("font_color", COLOR_TEXT_MUTED)
			_inspector_footer.add_child(status)

	_inspector_footer.add_child(_make_buy_button(upgrade))


func _make_buy_button(upgrade: UpgradeData) -> Button:
	var button := Button.new()
	button.theme_type_variation = &"PrimaryFlatButton"
	button.custom_minimum_size = Vector2(0, 44)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.tooltip_text = upgrade.description
	if MetaProgress.is_maxed(upgrade):
		_add_button_content(button, "Máx.", "", false)
		button.disabled = true
		return button
	var cost := MetaProgress.get_upgrade_cost(upgrade.id)
	var locked := not MetaProgress.is_node_unlocked(upgrade)
	_add_button_content(button, "Bloqueado" if locked else "Comprar", str(cost), true)
	button.disabled = not MetaProgress.can_buy(upgrade)
	if not button.disabled:
		button.pressed.connect(_on_buy_pressed.bind(upgrade))
	return button


## Contenido centrado y compacto del botón: prefijo opcional + ícono de gemas + costo.
func _add_button_content(button: Button, prefix: String, cost_text: String, show_gems: bool) -> void:
	var content := HBoxContainer.new()
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.set_anchors_preset(Control.PRESET_FULL_RECT)
	content.alignment = BoxContainer.ALIGNMENT_CENTER
	content.add_theme_constant_override("separation", 6)
	if not prefix.is_empty():
		content.add_child(_make_button_label(prefix))
	if show_gems:
		var gem := TextureRect.new()
		gem.custom_minimum_size = Vector2(20, 20)
		gem.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		gem.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		gem.texture = ICON_GEMS
		gem.mouse_filter = Control.MOUSE_FILTER_IGNORE
		content.add_child(gem)
	if not cost_text.is_empty():
		content.add_child(_make_button_label(cost_text))
	button.add_child(content)


func _make_button_label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 18)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _kind_name(upgrade: UpgradeData) -> String:
	match upgrade.node_kind:
		UpgradeData.NodeKind.NOTABLE:
			return "Notable"
		UpgradeData.NodeKind.KEYSTONE:
			return "Keystone"
	return "Conector"


## Panel de requisitos pendientes: solo se muestra con el nodo aún bloqueado.
func _add_requirements(upgrade: UpgradeData) -> void:
	if MetaProgress.is_node_unlocked(upgrade):
		return
	if upgrade.required_branch_points <= 0 and upgrade.prerequisites.is_empty():
		return

	var style := StyleBoxFlat.new()
	style.bg_color = COLOR_PANEL_SLATE
	style.border_color = COLOR_AMBER
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	style.content_margin_left = 10.0
	style.content_margin_top = 8.0
	style.content_margin_right = 10.0
	style.content_margin_bottom = 8.0

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", style)
	_inspector_box.add_child(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	panel.add_child(box)

	var header := Label.new()
	header.text = "REQUISITOS"
	header.add_theme_font_size_override("font_size", 14)
	header.add_theme_color_override("font_color", COLOR_AMBER)
	box.add_child(header)

	if upgrade.required_branch_points > 0:
		var required := upgrade.required_branch_points
		var current := MetaProgress.get_branch_points(upgrade.branch)
		if current < required:
			box.add_child(_make_requirement_row(false, "%d pts en %s (%d/%d)" % [
				required,
				BRANCH_NAMES.get(upgrade.branch, String(upgrade.branch)),
				mini(current, required),
				required,
			]))
			var bar := ProgressBar.new()
			bar.custom_minimum_size = Vector2(0, 6)
			bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			bar.show_percentage = false
			bar.min_value = 0
			bar.max_value = required
			bar.value = mini(current, required)
			box.add_child(bar)
			# Los T2 piden puntos de rama y además el T1 previo: mostramos solo
			# los puntos para no duplicar dos requisitos que miden lo mismo.
			return

	for prereq_id in upgrade.prerequisites:
		var level := MetaProgress.get_level(prereq_id)
		if level >= 1:
			continue
		var prereq := MetaProgress.get_upgrade(prereq_id)
		var prereq_name := prereq.display_name if prereq != null else String(prereq_id)
		box.add_child(_make_requirement_row(false, "%s (Nv %d/1)" % [prereq_name, mini(level, 1)]))


func _make_requirement_row(met: bool, text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 0)
	var mark := Label.new()
	mark.text = "✓ " if met else "✗ "
	mark.add_theme_font_size_override("font_size", 16)
	mark.add_theme_color_override("font_color", COLOR_EMERALD if met else COLOR_AMBER)
	row.add_child(mark)
	var body := Label.new()
	body.text = text
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_theme_font_size_override("font_size", 16)
	body.add_theme_color_override("font_color", COLOR_TEXT_DIM)
	row.add_child(body)
	return row


# --- Pestaña de torres ------------------------------------------------------

func _build_tower_cards() -> void:
	for child in _towers_list.get_children():
		_towers_list.remove_child(child)
		child.queue_free()
	for tower in SHOP_TOWERS:
		if tower != null and not tower.unlocked_by_default:
			_towers_list.add_child(_make_tower_card(tower))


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
	title.add_theme_font_size_override("font_size", 22)
	info.add_child(title)

	var description := Label.new()
	description.text = tower_data.description
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	description.add_theme_color_override("font_color", COLOR_TEXT_DIM)
	description.add_theme_font_size_override("font_size", 16)
	info.add_child(description)
	row.add_child(info)

	var button := Button.new()
	button.custom_minimum_size = Vector2(130, 44)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.theme_type_variation = &"PrimaryFlatButton"
	if MetaProgress.is_tower_unlocked(tower_data):
		button.text = "Desbloqueada"
		button.disabled = true
	else:
		_add_button_content(button, "", str(tower_data.gems_cost), true)
		button.disabled = not Wallet.can_afford(Wallet.GEMS, tower_data.gems_cost)
		button.tooltip_text = tower_data.description
		button.pressed.connect(_on_unlock_tower_pressed.bind(tower_data))
	row.add_child(button)
	return card


# --- Callbacks --------------------------------------------------------------

func _on_node_gui_input(event: InputEvent, upgrade: UpgradeData) -> void:
	if not (event is InputEventMouseButton):
		return
	var mouse_event := event as InputEventMouseButton
	if mouse_event.button_index != MOUSE_BUTTON_LEFT or not mouse_event.pressed:
		return

	_selected_id = upgrade.id
	_restyle_nodes()
	_refresh_inspector()

	# Doble clic real o dos clics seguidos sobre el mismo nodo en menos de 400 ms.
	var now := Time.get_ticks_msec()
	var is_double := mouse_event.double_click or (
		_last_click_id == upgrade.id and now - _last_click_msec <= 400
	)
	_last_click_id = upgrade.id
	_last_click_msec = now
	if not is_double:
		return

	if _try_buy_upgrade(upgrade):
		_last_click_id = &""
	else:
		_shake_node(upgrade.id)


## Re-estila los nodos existentes sin destruir el árbol.
func _restyle_nodes() -> void:
	for key in _node_buttons:
		var button: Button = _node_buttons[key]
		var badge: Label = _node_badges.get(key)
		var upgrade := MetaProgress.get_upgrade(key)
		if is_instance_valid(button) and is_instance_valid(badge) and upgrade != null:
			_style_node(button, badge, upgrade)


## Sacudida horizontal sutil cuando el nodo no se puede comprar.
func _shake_node(id: StringName) -> void:
	var button: Button = _node_buttons.get(id)
	if button == null or not is_instance_valid(button):
		return
	var base_x := button.position.x
	var offsets: Array[float] = [7.0, -6.0, 5.0, -3.0, 0.0]
	var tween := create_tween()
	tween.bind_node(button)
	for offset in offsets:
		tween.tween_property(button, "position:x", base_x + offset, 0.04)


func _on_buy_pressed(upgrade: UpgradeData) -> void:
	_try_buy_upgrade(upgrade)


func _on_unlock_tower_pressed(tower_data: TowerData) -> void:
	if MetaProgress.try_unlock_tower(tower_data):
		AudioManager.play_sfx(&"upgrade")
		_pulse_gems_pill()


## Compra la mejora y dispara el feedback. Devuelve false si no se pudo.
func _try_buy_upgrade(upgrade: UpgradeData) -> bool:
	if not MetaProgress.buy(upgrade):
		return false
	AudioManager.play_sfx(&"upgrade")
	# buy() emite `changed` y reconstruye el árbol antes de volver: animamos el botón nuevo.
	_play_purchase_feedback(upgrade.id)
	return true


func _play_purchase_feedback(upgrade_id: StringName) -> void:
	# Espera un frame para que el árbol reconstruido tenga tamaño asignado.
	await get_tree().process_frame
	var button: Button = _node_buttons.get(upgrade_id)
	if button != null and is_instance_valid(button):
		_animate_bought_node(button)
		_spawn_float_text(upgrade_id, "+1 Nv")
	_pulse_gems_pill()


func _animate_bought_node(button: Button) -> void:
	button.pivot_offset = button.size * 0.5
	button.modulate = Color(1.6, 1.5, 1.0)
	var pop := create_tween()
	pop.bind_node(button)
	pop.tween_property(button, "scale", Vector2(1.25, 1.25), 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	pop.tween_property(button, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN_OUT)
	var flash := create_tween()
	flash.bind_node(button)
	flash.tween_property(button, "modulate", Color.WHITE, 0.3)


func _spawn_float_text(upgrade_id: StringName, text: String) -> void:
	var button: Button = _node_buttons.get(upgrade_id)
	if button == null or not is_instance_valid(button):
		return
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.z_index = 10
	label.add_theme_font_size_override("font_size", 16)
	label.add_theme_color_override("font_color", COLOR_GOLD)
	label.position = button.global_position - _tree_area.global_position + Vector2(0, -6)
	_tree_area.add_child(label)
	var tween := create_tween()
	tween.bind_node(label)
	tween.set_parallel(true)
	tween.tween_property(label, "position:y", label.position.y - 34.0, 0.6).set_ease(Tween.EASE_OUT)
	tween.tween_property(label, "modulate:a", 0.0, 0.6).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(label.queue_free)


func _pulse_gems_pill() -> void:
	if _gems_pill == null:
		return
	_gems_pill.pivot_offset = _gems_pill.size * 0.5
	var tween := create_tween()
	tween.bind_node(_gems_pill)
	tween.tween_property(_gems_pill, "scale", Vector2(1.12, 1.12), 0.1).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(_gems_pill, "scale", Vector2.ONE, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN_OUT)


func _on_reset_pressed() -> void:
	MetaProgress.respec_all_upgrades()


func _on_progress_changed() -> void:
	if not visible:
		return
	_build_tree()
	_build_tower_cards()
	_refresh_inspector()


func _on_tower_unlocked(_tower_id: StringName) -> void:
	if visible:
		_build_tower_cards()


func _on_balance_changed(currency: StringName, _value: int) -> void:
	if currency != Wallet.GEMS:
		return
	_update_gems_label()
	if visible and not _showing_towers:
		_refresh_inspector()


func _on_tree_area_resized() -> void:
	if not visible or _showing_towers or _rebuilding_tree:
		return
	_build_tree()

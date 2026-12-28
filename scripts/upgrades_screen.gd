class_name UpgradesScreen extends Control

## Árbol de Mejoras y Torres unificado (F3B / F9.3).
## Constelación radial estilo Path of Exile: pan con inercia, zoom con rueda/pinch/botones
## e inspector lateral. Sin scrollbars.

signal back_pressed

## Fondo cósmico, anillos, núcleo y conexiones, dibujados con _draw() en coordenadas del lienzo.
class TreeLines extends Control:
	const LINE_GOLD: Color = Color("#F0C66B")
	const LINE_EMERALD: Color = Color("#28C76F")
	const LINE_LOCKED: Color = Color("#2A3345")
	const RING_COLOR: Color = Color(0.35, 0.45, 0.62, 0.14)
	const RING_RADII: Array[float] = [195.0, 365.0, 540.0, 705.0]

	var connections: Array[Dictionary] = []
	var root_links: Array[Vector2] = []
	var sector_labels: Array[Dictionary] = []
	var _stars: Array[Dictionary] = []

	func _ready() -> void:
		_build_stars()

	## Estrellas decorativas deterministas alrededor de la constelación.
	func _build_stars() -> void:
		var rng := RandomNumberGenerator.new()
		rng.seed = 0x5CA1AB
		_stars.clear()
		for i in 160:
			var angle := rng.randf_range(0.0, TAU)
			var radius := rng.randf_range(120.0, 1180.0)
			_stars.append({
				"pos": Vector2.from_angle(angle) * radius,
				"r": rng.randf_range(0.8, 2.1),
				"a": rng.randf_range(0.06, 0.28),
				"gold": rng.randf() > 0.72,
			})

	func _draw() -> void:
		var font := get_theme_default_font()
		# Estrellas lejanas.
		for star in _stars:
			var sp: Vector2 = star["pos"]
			var tint := Color(0.95, 0.86, 0.62) if bool(star["gold"]) else Color(0.72, 0.82, 1.0)
			tint.a = float(star["a"])
			draw_circle(sp, float(star["r"]), tint)
		# Anillos del astrolabio.
		for ring_r in RING_RADII:
			draw_arc(Vector2.ZERO, ring_r, 0.0, TAU, 128, RING_COLOR, 1.4, true)
		# Núcleo central: medallón con doble anillo dorado.
		var gold := LINE_GOLD
		draw_circle(Vector2.ZERO, 64.0, Color(gold.r, gold.g, gold.b, 0.05))
		draw_circle(Vector2.ZERO, 44.0, Color(gold.r, gold.g, gold.b, 0.08))
		draw_arc(Vector2.ZERO, 34.0, 0.0, TAU, 64, Color(gold.r, gold.g, gold.b, 0.75), 2.6, true)
		draw_arc(Vector2.ZERO, 23.0, 0.0, TAU, 48, Color(1.0, 0.92, 0.70, 0.52), 1.8, true)
		draw_circle(Vector2.ZERO, 15.0, Color("#1A2030"))
		draw_arc(Vector2.ZERO, 15.0, 0.0, TAU, 32, Color(gold.r, gold.g, gold.b, 0.9), 2.0, true)
		draw_circle(Vector2.ZERO, 5.0, Color(1.0, 0.93, 0.72, 0.95))
		# Líneas radiales suaves del núcleo a los nodos raíz.
		for root_pos in root_links:
			draw_line(Vector2.ZERO, root_pos, Color(gold.r, gold.g, gold.b, 0.22), 2.2, true)
		# Conexiones entre prerequisitos y nodos hijos.
		for connection in connections:
			var from: Vector2 = connection.get("from", Vector2.ZERO)
			var to: Vector2 = connection.get("to", Vector2.ZERO)
			var prereq_owned: bool = connection.get("prereq_owned", false)
			var both_owned: bool = connection.get("both_owned", false)
			if both_owned:
				draw_line(from, to, Color(gold.r, gold.g, gold.b, 0.16), 7.0, true)
				draw_line(from, to, gold, 3.0, true)
			elif prereq_owned:
				draw_line(from, to, Color(gold.r, gold.g, gold.b, 0.10), 7.0, true)
				draw_line(from, to, LINE_EMERALD, 3.0, true)
			else:
				draw_line(from, to, LINE_LOCKED, 2.0, true)
		# Etiquetas flotantes de sector, lejos de cualquier nodo.
		for sector in sector_labels:
			var pos: Vector2 = sector["pos"]
			var color: Color = sector["color"]
			var text := String(sector["label"])
			var font_size := 22
			var text_size := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size)
			draw_string(
				font,
				pos - Vector2(text_size.x * 0.5, 0.0),
				text,
				HORIZONTAL_ALIGNMENT_LEFT,
				-1.0,
				font_size,
				Color(color.r, color.g, color.b, 0.50)
			)


const ICON_GEMS: Texture2D = preload("res://assets/ui/icons/icon_gems.png")
const CURSOR_GRAB_TEXTURE: Texture2D = preload("res://assets/ui/icons/cursor_grab.svg")
const CURSOR_HOTSPOT: Vector2 = Vector2(16, 16)

const SECTORS: Array[Dictionary] = [
	{
		"key": &"general",
		"label": "GENERAL",
		"color": Color("#4FA8D8"),
		"label_angle": -90.0,
		"label_radius": 900.0,
	},
	{
		"key": &"tiradores",
		"label": "TIRADORES",
		"color": Color("#28C76F"),
		"label_angle": -155.0,
		"label_radius": 950.0,
	},
	{
		"key": &"artilleria",
		"label": "ARTILLERÍA",
		"color": Color("#E0A44A"),
		"label_angle": 124.0,
		"label_radius": 880.0,
	},
	{
		"key": &"elemental",
		"label": "ELEMENTAL",
		"color": Color("#A77BFF"),
		"label_angle": -13.0,
		"label_radius": 980.0,
	},
	{
		"key": &"tactico",
		"label": "TÁCTICO",
		"color": Color("#4FD6E8"),
		"label_angle": 56.0,
		"label_radius": 880.0,
	},
]

const SECTOR_NAMES: Dictionary = {
	&"general": "General",
	&"tiradores": "Tiradores",
	&"artilleria": "Artillería",
	&"elemental": "Elemental",
	&"tactico": "Táctico",
}

const ROOT_IDS: Array[StringName] = [
	&"enemy_gold",
	&"base_health",
	&"tower_arrow",
	&"tower_cannon",
	&"tower_frost",
	&"tower_damage",
]

const INITIAL_ZOOM: float = 0.56
const ALL_ZOOM: float = 0.52
const SECTOR_ZOOM: float = 0.78
const MIN_ZOOM: float = 0.36
const MAX_ZOOM: float = 1.45
const ZOOM_STEP: float = 1.12
const DRAG_THRESHOLD: float = 6.0
const INERTIA_DECAY: float = 6.5
const VIEW_TWEEN_DURATION: float = 0.5
const PAN_MARGIN: float = 520.0

const NODE_SIZE_TOWER: float = 86.0
const NODE_SIZE_KEYSTONE: float = 74.0
const NODE_SIZE_DEFAULT: float = 58.0
const ICON_SIZE_TOWER: float = 46.0
const ICON_SIZE_KEYSTONE: float = 38.0
const ICON_SIZE_DEFAULT: float = 30.0
const PILL_HEIGHT: float = 22.0

const COLOR_EMERALD: Color = Color("#28C76F")
const COLOR_GOLD: Color = Color("#F0C66B")
const COLOR_STEEL: Color = Color("#4A5260")
const COLOR_TEXT_DIM: Color = Color("#B6C2D4")
const COLOR_TEXT_MUTED: Color = Color("#6A7280")
const COLOR_NODE_BG: Color = Color("#131822")
const COLOR_NODE_BG_UNLOCKED: Color = Color("#14201C")
const COLOR_NODE_BG_OWNED: Color = Color("#16261F")
const COLOR_AMBER: Color = Color("#E0A44A")
const COLOR_VIOLET: Color = Color("#A77BFF")
const COLOR_CYAN: Color = Color("#4FD6E8")
const COLOR_PANEL_SLATE: Color = Color("#141922")
const COLOR_SELECTED: Color = Color("#FFF4D6")
const COLOR_PILL_BG: Color = Color("#0E131B")
const COLOR_PILL_LOCKED_BORDER: Color = Color("#3A4558")

static var _drag_cursor_ready: bool = false

@onready var _gems_pill: Control = $Margin/Panel/VBox/Header/GemsPill
@onready var _gems_label: Label = $Margin/Panel/VBox/Header/GemsPill/HBox/GemsLabel
@onready var _header_back_button: Button = $Margin/Panel/VBox/Header/HeaderBackButton
@onready var _reset_button: Button = $Margin/Panel/VBox/Header/ResetButton
@onready var _summary_label: Label = $Margin/Panel/VBox/NavBar/SummaryLabel
@onready var _tree_viewport: Control = $Margin/Panel/VBox/Content/TreeViewport
@onready var _tree_canvas: Control = $Margin/Panel/VBox/Content/TreeViewport/TreeCanvas
@onready var _zoom_out_button: Button = $Margin/Panel/VBox/Content/TreeViewport/ZoomControls/ZoomOut
@onready var _zoom_reset_button: Button = $Margin/Panel/VBox/Content/TreeViewport/ZoomControls/ZoomReset
@onready var _zoom_in_button: Button = $Margin/Panel/VBox/Content/TreeViewport/ZoomControls/ZoomIn
@onready var _inspector_scroll: ScrollContainer = $Margin/Panel/VBox/Content/Inspector/InspectorLayout/InspectorScroll
@onready var _inspector_box: VBoxContainer = $Margin/Panel/VBox/Content/Inspector/InspectorLayout/InspectorScroll/InspectorBox
@onready var _inspector_footer: VBoxContainer = $Margin/Panel/VBox/Content/Inspector/InspectorLayout/InspectorFooter

var _lines: TreeLines
var _view_tween: Tween
var _selected_id: StringName = &""
var _rebuilt_once: bool = false
## id -> botón / pill / etiqueta de estado de cada nodo.
var _node_buttons: Dictionary = {}
var _node_pills: Dictionary = {}
var _node_pill_labels: Dictionary = {}
var _node_pill_styles: Dictionary = {}
var _node_pill_borders: Dictionary = {}
var _sector_buttons: Dictionary = {}
var _last_click_id: StringName = &""
var _last_click_msec: int = 0

## Pulso suave de los nodos comprables ahora mismo.
var _pulse_time: float = 0.0
var _pulse_styles: Array[Dictionary] = []

## Vista (pan + zoom) del lienzo.
var _zoom: float = INITIAL_ZOOM
var _pan: Vector2 = Vector2.ZERO
var _last_view_size: Vector2 = Vector2.ZERO

## Arrastre del lienzo (mouse o táctil).
var _pressing: bool = false
var _dragging: bool = false
var _suppress_click: bool = false
var _press_pos: Vector2 = Vector2.ZERO
var _last_pos: Vector2 = Vector2.ZERO
var _velocity: Vector2 = Vector2.ZERO
var _touch_index: int = -1


func _ready() -> void:
	visible = false
	_header_back_button.pressed.connect(func() -> void: back_pressed.emit())
	_reset_button.pressed.connect(_on_reset_pressed)
	_zoom_out_button.pressed.connect(_on_zoom_button_pressed.bind(0.90))
	_zoom_in_button.pressed.connect(_on_zoom_button_pressed.bind(1.12))
	_zoom_reset_button.pressed.connect(_on_zoom_reset_pressed)

	_sector_buttons = {
		&"general": $Margin/Panel/VBox/NavBar/SectorGeneral,
		&"tiradores": $Margin/Panel/VBox/NavBar/SectorTiradores,
		&"artilleria": $Margin/Panel/VBox/NavBar/SectorArtilleria,
		&"elemental": $Margin/Panel/VBox/NavBar/SectorElemental,
		&"tactico": $Margin/Panel/VBox/NavBar/SectorTactico,
		&"all": $Margin/Panel/VBox/NavBar/SectorTodo,
	}
	for sector_key in _sector_buttons:
		var sector_button: Button = _sector_buttons[sector_key]
		sector_button.pressed.connect(_on_sector_pressed.bind(sector_key))

	DragScroll.attach(_inspector_scroll, false, true, false)
	_tree_viewport.resized.connect(_on_viewport_resized)
	Wallet.balance_changed.connect(_on_balance_changed)
	MetaProgress.changed.connect(_on_progress_changed)
	_update_gems_label()


func _input(event: InputEvent) -> void:
	if not visible:
		if _pressing or _dragging:
			_stop_dragging()
		return
	if event is InputEventMagnifyGesture:
		var gesture := event as InputEventMagnifyGesture
		_apply_zoom(_zoom * gesture.factor, _tree_viewport.size * 0.5)
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton:
		_handle_mouse_button(event as InputEventMouseButton)
	elif event is InputEventMouseMotion and _pressing:
		_handle_drag_motion((event as InputEventMouseMotion).position, get_process_delta_time())
	elif event is InputEventScreenTouch:
		_handle_screen_touch(event as InputEventScreenTouch)
	elif event is InputEventScreenDrag and _touch_index == (event as InputEventScreenDrag).index and _pressing:
		var drag := event as InputEventScreenDrag
		_handle_drag_motion(drag.position, get_process_delta_time())


func _handle_mouse_button(mouse_button: InputEventMouseButton) -> void:
	var local_rect := _tree_viewport.get_global_rect()
	if (
		mouse_button.button_index == MOUSE_BUTTON_WHEEL_UP
		or mouse_button.button_index == MOUSE_BUTTON_WHEEL_DOWN
	):
		if mouse_button.pressed and local_rect.has_point(mouse_button.position):
			var local_pos := mouse_button.position - local_rect.position
			var factor := ZOOM_STEP if mouse_button.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / ZOOM_STEP
			_apply_zoom(_zoom * factor, local_pos)
			get_viewport().set_input_as_handled()
		return
	if (
		mouse_button.button_index != MOUSE_BUTTON_LEFT
		and mouse_button.button_index != MOUSE_BUTTON_MIDDLE
	):
		return
	if mouse_button.pressed:
		if local_rect.has_point(mouse_button.position):
			_pressing = true
			_dragging = false
			_suppress_click = false
			_press_pos = mouse_button.position
			_last_pos = mouse_button.position
			_velocity = Vector2.ZERO
			_kill_view_tween()
	elif _pressing and _touch_index == -1:
		var was_dragging := _dragging
		_end_press()
		if was_dragging:
			_suppress_click = true
			get_viewport().set_input_as_handled()


func _handle_screen_touch(touch: InputEventScreenTouch) -> void:
	if touch.pressed:
		if _touch_index == -1 and _tree_viewport.get_global_rect().has_point(touch.position):
			_touch_index = touch.index
			_pressing = true
			_dragging = false
			_suppress_click = false
			_press_pos = touch.position
			_last_pos = touch.position
			_velocity = Vector2.ZERO
			_kill_view_tween()
	elif touch.index == _touch_index:
		_touch_index = -1
		var was_dragging := _dragging
		_end_press()
		if was_dragging:
			_suppress_click = true
			if is_instance_valid(get_viewport()):
				get_viewport().set_input_as_handled()


func _handle_drag_motion(pos: Vector2, delta_time: float) -> void:
	if not _pressing:
		return
	if not _dragging:
		if pos.distance_to(_press_pos) < DRAG_THRESHOLD:
			return
		_dragging = true
		_ensure_drag_cursor()
		Input.set_default_cursor_shape(Input.CURSOR_DRAG)
	var delta := pos - _last_pos
	_last_pos = pos
	if delta.length_squared() > 0.0:
		_pan += delta
		_clamp_pan()
		_apply_transform()
		_velocity = delta / maxf(delta_time, 0.001)
	get_viewport().set_input_as_handled()


func _end_press() -> void:
	_pressing = false
	_dragging = false
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)


func _stop_dragging() -> void:
	_pressing = false
	_dragging = false
	_touch_index = -1
	_velocity = Vector2.ZERO
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)


static func _ensure_drag_cursor() -> void:
	if _drag_cursor_ready:
		return
	Input.set_custom_mouse_cursor(CURSOR_GRAB_TEXTURE, Input.CURSOR_DRAG, CURSOR_HOTSPOT)
	_drag_cursor_ready = true


func _process(delta: float) -> void:
	if not visible:
		return
	_update_inertia(delta)
	if not _pulse_styles.is_empty():
		_pulse_time += delta
		var glow := 0.5 + 0.5 * sin(_pulse_time * 4.0)
		var mix := 0.15 + 0.45 * glow
		for entry in _pulse_styles:
			var style := entry.get("style") as StyleBoxFlat
			var base: Color = entry.get("base", COLOR_GOLD)
			var button := entry.get("button") as Button
			if style != null:
				style.border_color = base.lerp(Color.WHITE, mix)
			if button != null and is_instance_valid(button):
				button.queue_redraw()


func _update_inertia(delta: float) -> void:
	if _pressing or _dragging:
		return
	if _velocity.length_squared() < 4.0:
		_velocity = Vector2.ZERO
		return
	_pan += _velocity * delta
	_clamp_pan()
	_apply_transform()
	_velocity *= exp(-INERTIA_DECAY * delta)


func _apply_zoom(target_zoom: float, anchor_local: Vector2) -> void:
	_kill_view_tween()
	var world_before := (anchor_local - _pan) / _zoom
	_zoom = clampf(target_zoom, MIN_ZOOM, MAX_ZOOM)
	_pan = anchor_local - world_before * _zoom
	_clamp_pan()
	_apply_transform()


func _apply_transform() -> void:
	if _tree_canvas == null:
		return
	_tree_canvas.position = _pan
	_tree_canvas.scale = Vector2.ONE * _zoom


func _clamp_pan() -> void:
	var view_size := _tree_viewport.size
	if view_size.x <= 1.0 or view_size.y <= 1.0:
		return
	var margin := PAN_MARGIN * _zoom
	_pan.x = clampf(_pan.x, -margin, view_size.x + margin)
	_pan.y = clampf(_pan.y, -margin, view_size.y + margin)


func _kill_view_tween() -> void:
	if _view_tween != null and _view_tween.is_valid():
		_view_tween.kill()
	_view_tween = null


func _on_viewport_resized() -> void:
	if _tree_viewport == null:
		return
	var new_size := _tree_viewport.size
	if _last_view_size.x > 1.0 and _last_view_size.y > 1.0:
		_pan += (new_size - _last_view_size) * 0.5
		_clamp_pan()
		_apply_transform()
	_last_view_size = new_size


func _on_zoom_button_pressed(factor: float) -> void:
	if _tree_viewport.size.x <= 1.0:
		return
	_apply_zoom(_zoom * factor, _tree_viewport.size * 0.5)


func _on_zoom_reset_pressed() -> void:
	_animate_view(Vector2.ZERO, INITIAL_ZOOM, true)


func _animate_view(world_center: Vector2, target_zoom: float, animated: bool) -> void:
	var view_size := _tree_viewport.size
	if view_size.x <= 1.0 or view_size.y <= 1.0:
		view_size = Vector2(900.0, 600.0)
	var target_pan := view_size * 0.5 - world_center * target_zoom
	_kill_view_tween()
	_velocity = Vector2.ZERO
	if not animated:
		_zoom = target_zoom
		_pan = target_pan
		_clamp_pan()
		_apply_transform()
		return
	var start_pan := _pan
	var start_zoom := _zoom
	_view_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_view_tween.tween_method(
		_tween_view.bind(start_pan, target_pan, start_zoom, target_zoom),
		0.0,
		1.0,
		VIEW_TWEEN_DURATION
	)


func _tween_view(
	t: float, start_pan: Vector2, target_pan: Vector2, start_zoom: float, target_zoom: float
) -> void:
	_pan = start_pan.lerp(target_pan, t)
	_zoom = lerpf(start_zoom, target_zoom, t)
	_clamp_pan()
	_apply_transform()


func _center_view(animated: bool) -> void:
	_animate_view(Vector2.ZERO, INITIAL_ZOOM, animated)


func show_shop() -> void:
	visible = true
	_update_gems_label()
	_ensure_selection()
	_build_tree()
	_refresh_inspector()
	_last_view_size = _tree_viewport.size
	_center_view(false)
	call_deferred("_deferred_center_on_open")


func _deferred_center_on_open() -> void:
	await get_tree().process_frame
	if visible:
		_last_view_size = _tree_viewport.size
		_center_view(false)


func _update_gems_label() -> void:
	_gems_label.text = str(Wallet.get_balance(Wallet.GEMS))


## Al abrir, prioriza un nodo comprable; si no hay, tower_arrow o enemy_gold.
func _ensure_selection() -> void:
	var current := MetaProgress.get_upgrade(_selected_id)
	if current != null and MetaProgress.can_buy(current):
		return
	for upgrade in MetaProgress.get_upgrades():
		if MetaProgress.can_buy(upgrade):
			_selected_id = upgrade.id
			return
	if current != null:
		return
	var fallback := MetaProgress.get_upgrade(&"tower_arrow")
	if fallback == null:
		fallback = MetaProgress.get_upgrade(&"enemy_gold")
	if fallback == null:
		var all := MetaProgress.get_upgrades()
		if not all.is_empty():
			fallback = all[0]
	if fallback != null:
		_selected_id = fallback.id


func _update_summary() -> void:
	var towers_owned := 0
	var towers_total := 0
	var upgrades_current := 0
	var upgrades_total := 0
	for upgrade in MetaProgress.get_upgrades():
		if upgrade.node_kind == UpgradeData.NodeKind.TOWER_UNLOCK:
			towers_total += 1
			if MetaProgress.get_level(upgrade.id) > 0:
				towers_owned += 1
		else:
			upgrades_current += MetaProgress.get_level(upgrade.id)
			upgrades_total += upgrade.max_level
	_summary_label.text = "Torres: %d/%d · Mejoras: %d/%d" % [
		towers_owned,
		towers_total,
		upgrades_current,
		upgrades_total,
	]


# --- Lienzo y nodos ---------------------------------------------------------

func _build_tree() -> void:
	_node_buttons.clear()
	_node_pills.clear()
	_node_pill_labels.clear()
	_node_pill_styles.clear()
	_node_pill_borders.clear()
	_pulse_styles.clear()
	for child in _tree_canvas.get_children():
		_tree_canvas.remove_child(child)
		child.queue_free()

	var upgrades := MetaProgress.get_upgrades()

	_lines = TreeLines.new()
	_lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lines.position = Vector2.ZERO
	_lines.size = Vector2(1.0, 1.0)
	var sector_labels: Array[Dictionary] = []
	for sector in SECTORS:
		sector_labels.append({
			"pos": Vector2.from_angle(deg_to_rad(float(sector["label_angle"]))) * float(sector["label_radius"]),
			"label": sector["label"],
			"color": sector["color"],
		})
	_lines.sector_labels = sector_labels
	var root_links: Array[Vector2] = []
	for root_id in ROOT_IDS:
		var root_node := MetaProgress.get_upgrade(root_id)
		if root_node != null:
			root_links.append(root_node.tree_pos)
	_lines.root_links = root_links
	_tree_canvas.add_child(_lines)

	for upgrade in upgrades:
		_make_node(upgrade)

	var connections: Array[Dictionary] = []
	for upgrade in upgrades:
		var child_owned := MetaProgress.get_level(upgrade.id) >= 1
		for prereq_id in upgrade.prerequisites:
			var prereq := MetaProgress.get_upgrade(prereq_id)
			if prereq == null:
				continue
			var prereq_owned := MetaProgress.get_level(prereq_id) >= 1
			connections.append({
				"from": prereq.tree_pos,
				"to": upgrade.tree_pos,
				"prereq_owned": prereq_owned,
				"both_owned": prereq_owned and child_owned,
			})

	_lines.connections = connections
	_lines.queue_redraw()
	_rebuilt_once = true
	_update_summary()


func _node_size(upgrade: UpgradeData) -> float:
	match upgrade.node_kind:
		UpgradeData.NodeKind.TOWER_UNLOCK:
			return NODE_SIZE_TOWER
		UpgradeData.NodeKind.KEYSTONE:
			return NODE_SIZE_KEYSTONE
	return NODE_SIZE_DEFAULT


func _icon_size(upgrade: UpgradeData) -> float:
	match upgrade.node_kind:
		UpgradeData.NodeKind.TOWER_UNLOCK:
			return ICON_SIZE_TOWER
		UpgradeData.NodeKind.KEYSTONE:
			return ICON_SIZE_KEYSTONE
	return ICON_SIZE_DEFAULT


func _pill_width(upgrade: UpgradeData) -> float:
	match upgrade.node_kind:
		UpgradeData.NodeKind.TOWER_UNLOCK:
			return 132.0
		UpgradeData.NodeKind.KEYSTONE:
			return 92.0
	return 100.0


func _make_node(upgrade: UpgradeData) -> void:
	var node_size := _node_size(upgrade)
	var icon_size := _icon_size(upgrade)
	var pill_width := _pill_width(upgrade)

	var holder := Control.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.position = upgrade.tree_pos - Vector2(pill_width * 0.5, node_size * 0.5)
	holder.size = Vector2(pill_width, node_size + PILL_HEIGHT + 4.0)

	var button := Button.new()
	button.position = Vector2((pill_width - node_size) * 0.5, 0.0)
	button.size = Vector2(node_size, node_size)
	button.custom_minimum_size = Vector2(node_size, node_size)
	button.focus_mode = Control.FOCUS_NONE
	button.tooltip_text = upgrade.display_name
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.pressed.connect(_on_node_pressed.bind(upgrade))
	holder.add_child(button)

	var icon := TextureRect.new()
	icon.texture = upgrade.icon
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.position = Vector2((node_size - icon_size) * 0.5, (node_size - icon_size) * 0.5)
	icon.size = Vector2(icon_size, icon_size)
	button.add_child(icon)

	# Pill opaco debajo del círculo: nunca lo tapan líneas ni otros textos.
	var pill := PanelContainer.new()
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.z_index = 5
	pill.position = Vector2(0.0, node_size + 2.0)
	pill.custom_minimum_size = Vector2(pill_width, PILL_HEIGHT)
	pill.size = Vector2(pill_width, PILL_HEIGHT)
	holder.add_child(pill)

	var pill_label := Label.new()
	pill_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pill_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	pill_label.clip_text = true
	pill_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill_label.add_theme_font_size_override("font_size", 11)
	pill.add_child(pill_label)

	_tree_canvas.add_child(holder)
	_node_buttons[upgrade.id] = button
	_node_pills[upgrade.id] = pill
	_node_pill_labels[upgrade.id] = pill_label
	_style_node(button, pill, pill_label, upgrade)


func _short_tower_name(upgrade: UpgradeData) -> String:
	var tower := upgrade.unlocks_tower
	var source := tower.display_name if tower != null else upgrade.display_name
	for prefix in ["Torre de ", "Torre ", "Bobina de "]:
		if source.begins_with(prefix):
			source = source.substr(prefix.length())
			break
	return source


func _make_pill_style(border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = COLOR_PILL_BG
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	style.content_margin_left = 4.0
	style.content_margin_right = 4.0
	style.content_margin_top = 1.0
	style.content_margin_bottom = 1.0
	return style


func _style_node(button: Button, pill: PanelContainer, pill_label: Label, upgrade: UpgradeData) -> void:
	var level := MetaProgress.get_level(upgrade.id)
	var unlocked := MetaProgress.is_node_unlocked(upgrade)
	var owned := level > 0
	var affordable := MetaProgress.can_buy(upgrade)
	var is_tower := upgrade.node_kind == UpgradeData.NodeKind.TOWER_UNLOCK
	var is_keystone := upgrade.node_kind == UpgradeData.NodeKind.KEYSTONE
	var is_selected := upgrade.id == _selected_id

	var bg := COLOR_NODE_BG
	if owned:
		bg = COLOR_NODE_BG_OWNED
	elif unlocked:
		bg = COLOR_NODE_BG_UNLOCKED

	var border := COLOR_STEEL
	if is_tower:
		border = COLOR_EMERALD if owned else COLOR_CYAN
	elif is_keystone:
		border = COLOR_VIOLET if owned else COLOR_AMBER
	elif owned:
		border = COLOR_EMERALD
	elif unlocked:
		border = COLOR_EMERALD.darkened(0.25)
	if affordable:
		border = COLOR_GOLD
	if is_selected:
		border = COLOR_SELECTED

	var border_width := 2
	if is_tower:
		border_width = 4
	elif is_keystone or upgrade.node_kind == UpgradeData.NodeKind.NOTABLE:
		border_width = 3
	var glow := 0.0
	if is_tower or is_keystone or is_selected:
		glow = 8.0 if is_selected else 6.0
	if affordable:
		glow = maxf(glow, 5.0)

	var normal := _make_node_style(bg, border, border_width, glow)
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override(
		"hover",
		_make_node_style(bg.lightened(0.06), border.lightened(0.15), border_width, glow)
	)
	button.add_theme_stylebox_override(
		"pressed",
		_make_node_style(bg.darkened(0.12), border, border_width, glow)
	)
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	button.modulate = Color.WHITE if unlocked else Color(0.62, 0.66, 0.72)
	button.tooltip_text = upgrade.display_name

	if affordable:
		_pulse_styles.append({"style": normal, "base": COLOR_GOLD, "button": button})

	# Color de estado para el borde del pill.
	var pill_border := COLOR_PILL_LOCKED_BORDER
	var pill_text_color := COLOR_TEXT_MUTED
	if affordable:
		pill_border = COLOR_GOLD
		pill_text_color = COLOR_GOLD
	elif owned:
		pill_border = COLOR_VIOLET if is_keystone else COLOR_EMERALD
		pill_text_color = COLOR_GOLD if not is_tower else COLOR_EMERALD
	elif unlocked:
		pill_border = COLOR_EMERALD.darkened(0.15)
		pill_text_color = COLOR_EMERALD

	var pill_style := _make_pill_style(pill_border)
	pill.add_theme_stylebox_override("panel", pill_style)
	_node_pill_styles[upgrade.id] = pill_style
	_node_pill_borders[upgrade.id] = pill_border
	pill_label.add_theme_color_override("font_color", pill_text_color)

	if is_tower:
		var short_name := _short_tower_name(upgrade)
		if owned:
			pill_label.text = "%s · ACTIVA" % short_name
		elif unlocked:
			pill_label.text = "%s · 💎 %d" % [short_name, MetaProgress.get_upgrade_cost(upgrade.id)]
		else:
			pill_label.text = "%s · 🔒" % short_name
		return
	if is_keystone:
		if owned:
			pill_label.text = "1/1"
		elif unlocked:
			pill_label.text = "💎 %d" % MetaProgress.get_upgrade_cost(upgrade.id)
		else:
			pill_label.text = "🔒"
		return

	var text := "%d/%d" % [level, upgrade.max_level]
	if level < upgrade.max_level and unlocked:
		text += " · 💎 %d" % MetaProgress.get_upgrade_cost(upgrade.id)
	pill_label.text = text


func _make_node_style(bg: Color, border: Color, border_width: int, glow: float) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(border_width)
	style.set_corner_radius_all(999)
	style.content_margin_left = 4.0
	style.content_margin_top = 4.0
	style.content_margin_right = 4.0
	style.content_margin_bottom = 4.0
	if glow > 0.0:
		style.shadow_color = Color(border.r, border.g, border.b, 0.34)
		style.shadow_size = int(glow)
	return style


## Re-estila los nodos existentes sin destruir el árbol.
func _restyle_nodes() -> void:
	_pulse_styles.clear()
	for key in _node_buttons:
		var button := _node_buttons[key] as Button
		var pill := _node_pills.get(key) as PanelContainer
		var pill_label := _node_pill_labels.get(key) as Label
		var upgrade := MetaProgress.get_upgrade(key)
		if (
			button != null and is_instance_valid(button)
			and pill != null and is_instance_valid(pill)
			and pill_label != null and is_instance_valid(pill_label)
			and upgrade != null
		):
			_style_node(button, pill, pill_label, upgrade)
	# Las conexiones dependen del estado de compra.
	if _lines != null and is_instance_valid(_lines):
		var connections: Array[Dictionary] = []
		for upgrade in MetaProgress.get_upgrades():
			var child_owned := MetaProgress.get_level(upgrade.id) >= 1
			for prereq_id in upgrade.prerequisites:
				var prereq := MetaProgress.get_upgrade(prereq_id)
				if prereq == null:
					continue
				var prereq_owned := MetaProgress.get_level(prereq_id) >= 1
				connections.append({
					"from": prereq.tree_pos,
					"to": upgrade.tree_pos,
					"prereq_owned": prereq_owned,
					"both_owned": prereq_owned and child_owned,
				})
		_lines.connections = connections
		_lines.queue_redraw()


# --- Navegación -------------------------------------------------------------

func _sector_center(sector_key: StringName) -> Vector2:
	var sum := Vector2.ZERO
	var count := 0
	for upgrade in MetaProgress.get_upgrades():
		if upgrade.sector == sector_key:
			sum += upgrade.tree_pos
			count += 1
	if count == 0:
		return Vector2.ZERO
	return sum / float(count)


func _on_sector_pressed(sector_key: StringName) -> void:
	if sector_key == &"all":
		_animate_view(Vector2.ZERO, ALL_ZOOM, true)
		return
	_animate_view(_sector_center(sector_key), SECTOR_ZOOM, true)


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
	var is_tower := (
		upgrade.node_kind == UpgradeData.NodeKind.TOWER_UNLOCK
		and upgrade.unlocks_tower != null
	)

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

	var chips := HBoxContainer.new()
	chips.add_theme_constant_override("separation", 8)
	chips.add_child(_make_chip(_kind_name(upgrade), _kind_color(upgrade)))
	chips.add_child(_make_chip(
		String(SECTOR_NAMES.get(upgrade.sector, String(upgrade.sector))),
		COLOR_TEXT_DIM
	))
	_inspector_box.add_child(chips)

	var description := Label.new()
	description.text = upgrade.description
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	description.add_theme_font_size_override("font_size", 16)
	description.add_theme_color_override("font_color", COLOR_TEXT_DIM)
	_inspector_box.add_child(description)

	if is_tower:
		_add_tower_info(upgrade, level)
	else:
		_add_upgrade_info(upgrade, level)

	_add_footer(upgrade, is_tower)


func _kind_name(upgrade: UpgradeData) -> String:
	if upgrade.node_kind == UpgradeData.NodeKind.TOWER_UNLOCK:
		return "Torre"
	if upgrade.node_kind == UpgradeData.NodeKind.KEYSTONE:
		return "Keystone"
	if upgrade.target == UpgradeData.Target.TOWER:
		return "Mejora de Torre"
	return "Mejora General"


func _kind_color(upgrade: UpgradeData) -> Color:
	if upgrade.node_kind == UpgradeData.NodeKind.TOWER_UNLOCK:
		return COLOR_CYAN
	if upgrade.node_kind == UpgradeData.NodeKind.KEYSTONE:
		return COLOR_VIOLET
	if upgrade.target == UpgradeData.Target.TOWER:
		return COLOR_EMERALD
	return COLOR_GOLD


func _make_chip(text: String, color: Color) -> PanelContainer:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(color.r, color.g, color.b, 0.14)
	style.border_color = Color(color.r, color.g, color.b, 0.55)
	style.set_border_width_all(1)
	style.set_corner_radius_all(10)
	style.content_margin_left = 10.0
	style.content_margin_right = 10.0
	style.content_margin_top = 3.0
	style.content_margin_bottom = 3.0

	var chip := PanelContainer.new()
	chip.add_theme_stylebox_override("panel", style)
	chip.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN

	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 13)
	label.add_theme_color_override("font_color", color.lightened(0.2))
	chip.add_child(label)
	return chip


## Devuelve el VBox interior de un panel informativo para añadirle filas.
func _make_info_panel(title: String, accent: Color = COLOR_GOLD) -> VBoxContainer:
	var style := StyleBoxFlat.new()
	style.bg_color = COLOR_PANEL_SLATE
	style.border_color = Color(accent.r, accent.g, accent.b, 0.55)
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	style.content_margin_left = 12.0
	style.content_margin_top = 10.0
	style.content_margin_right = 12.0
	style.content_margin_bottom = 10.0

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", style)
	_inspector_box.add_child(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	panel.add_child(box)

	var header := Label.new()
	header.text = title
	header.add_theme_font_size_override("font_size", 13)
	header.add_theme_color_override("font_color", accent)
	box.add_child(header)
	return box


func _make_stat_row(label_text: String, value_text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	var name_label := Label.new()
	name_label.text = label_text
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.add_theme_font_size_override("font_size", 15)
	name_label.add_theme_color_override("font_color", COLOR_TEXT_DIM)
	row.add_child(name_label)
	var value_label := Label.new()
	value_label.text = value_text
	value_label.add_theme_font_size_override("font_size", 15)
	value_label.add_theme_color_override("font_color", Color("#F2F0EB"))
	row.add_child(value_label)
	return row


func _format_number(value: float) -> String:
	if is_equal_approx(value, roundf(value)):
		return str(int(roundf(value)))
	return "%.1f" % value


func _add_tower_info(upgrade: UpgradeData, level: int) -> void:
	var tower := upgrade.unlocks_tower
	var level_data: TowerLevelData = null
	if not tower.upgrade_levels.is_empty():
		level_data = tower.upgrade_levels[0]
	var damage_mult := level_data.damage_mult if level_data != null else 1.0
	var rate_mult := level_data.fire_rate_mult if level_data != null else 1.0
	var range_mult := level_data.attack_range_mult if level_data != null else 1.0

	var state := Label.new()
	if level > 0:
		state.text = "Desbloqueada"
		state.add_theme_color_override("font_color", COLOR_EMERALD)
	else:
		state.text = "Costo: %d gemas" % tower.gems_cost
		state.add_theme_color_override("font_color", COLOR_GOLD)
	state.add_theme_font_size_override("font_size", 17)
	_inspector_box.add_child(state)

	var stats := _make_info_panel("STATS BASE", COLOR_CYAN)
	stats.add_child(_make_stat_row("Oro", str(tower.cost)))
	stats.add_child(_make_stat_row("Daño", _format_number(tower.damage * damage_mult)))
	stats.add_child(_make_stat_row("Cadencia", "%.2f/s" % (tower.fire_rate * rate_mult)))
	stats.add_child(_make_stat_row("Alcance", _format_number(tower.attack_range * range_mult)))


func _add_upgrade_info(upgrade: UpgradeData, level: int) -> void:
	var level_label := Label.new()
	level_label.text = "Nivel %d / %d" % [level, upgrade.max_level]
	level_label.add_theme_font_size_override("font_size", 18)
	level_label.add_theme_color_override("font_color", COLOR_GOLD)
	_inspector_box.add_child(level_label)

	var effect_panel := _make_info_panel("EFECTO", COLOR_EMERALD)
	var current := Label.new()
	current.text = "Actual: %s" % upgrade.get_current_bonus_text(level)
	current.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	current.add_theme_font_size_override("font_size", 15)
	current.add_theme_color_override("font_color", COLOR_EMERALD)
	effect_panel.add_child(current)
	if level < upgrade.max_level:
		var next := Label.new()
		next.text = "Siguiente: %s" % upgrade.get_current_bonus_text(level + 1)
		next.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		next.add_theme_font_size_override("font_size", 15)
		next.add_theme_color_override("font_color", COLOR_TEXT_DIM)
		effect_panel.add_child(next)
	else:
		var maxed := Label.new()
		maxed.text = "Nivel máximo alcanzado"
		maxed.add_theme_font_size_override("font_size", 15)
		maxed.add_theme_color_override("font_color", COLOR_TEXT_MUTED)
		effect_panel.add_child(maxed)

	if not MetaProgress.is_node_unlocked(upgrade):
		var req_panel := _make_info_panel("REQUISITOS FALTANTES", COLOR_AMBER)
		var missing := _missing_requirements(upgrade)
		for requirement in missing:
			var row := Label.new()
			row.text = "• %s" % requirement
			row.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			row.add_theme_font_size_override("font_size", 15)
			row.add_theme_color_override("font_color", COLOR_AMBER)
			req_panel.add_child(row)
		if missing.is_empty():
			var ok := Label.new()
			ok.text = "Cumplí los requisitos"
			ok.add_theme_font_size_override("font_size", 15)
			ok.add_theme_color_override("font_color", COLOR_AMBER)
			req_panel.add_child(ok)


func _missing_requirements(upgrade: UpgradeData) -> Array[String]:
	var result: Array[String] = []
	if upgrade.required_branch_points > 0:
		var current := MetaProgress.get_branch_points(upgrade.branch)
		if current < upgrade.required_branch_points:
			result.append("%d pts en %s (%d/%d)" % [
				upgrade.required_branch_points,
				String(SECTOR_NAMES.get(upgrade.branch, String(upgrade.branch))),
				mini(current, upgrade.required_branch_points),
				upgrade.required_branch_points,
			])
	for prereq_id in upgrade.prerequisites:
		if MetaProgress.get_level(prereq_id) >= 1:
			continue
		var prereq := MetaProgress.get_upgrade(prereq_id)
		var prereq_name := prereq.display_name if prereq != null else String(prereq_id)
		result.append(prereq_name)
	return result


func _add_footer(upgrade: UpgradeData, is_tower: bool) -> void:
	var button := Button.new()
	button.theme_type_variation = &"PrimaryFlatButton"
	button.custom_minimum_size = Vector2(0, 52)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.add_theme_font_size_override("font_size", 18)
	button.tooltip_text = upgrade.description

	if MetaProgress.is_maxed(upgrade):
		button.text = "Torre desbloqueada" if is_tower else "Nivel máximo"
		button.disabled = true
	elif not MetaProgress.is_node_unlocked(upgrade):
		button.text = "Bloqueado (faltan requisitos)"
		button.disabled = true
	else:
		var cost := MetaProgress.get_upgrade_cost(upgrade.id)
		var balance := Wallet.get_balance(Wallet.GEMS)
		if cost > balance:
			button.text = "Faltan %d gemas" % (cost - balance)
			button.disabled = true
		else:
			var prefix := "Desbloquear Torre" if is_tower else "Mejorar"
			button.text = "%s (%d gemas)" % [prefix, cost]
			button.disabled = false
			button.pressed.connect(_on_buy_pressed.bind(upgrade))
	_inspector_footer.add_child(button)


# --- Callbacks --------------------------------------------------------------

func _on_node_pressed(upgrade: UpgradeData) -> void:
	if _suppress_click:
		_suppress_click = false
		return

	_selected_id = upgrade.id
	_restyle_nodes()
	_refresh_inspector()

	# Doble clic real o dos clics seguidos sobre el mismo nodo en menos de 400 ms.
	var now := Time.get_ticks_msec()
	var is_double := _last_click_id == upgrade.id and now - _last_click_msec <= 400
	_last_click_id = upgrade.id
	_last_click_msec = now
	if not is_double:
		return

	if _try_buy_upgrade(upgrade):
		_last_click_id = &""
	else:
		_shake_node(upgrade.id)


## Sacudida horizontal sutil cuando el nodo no se puede comprar.
func _shake_node(id: StringName) -> void:
	var button := _node_buttons.get(id) as Button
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


## Compra la mejora y dispara el feedback. Devuelve false si no se pudo.
func _try_buy_upgrade(upgrade: UpgradeData) -> bool:
	if not MetaProgress.buy(upgrade):
		return false
	AudioManager.play_sfx(&"upgrade")
	# buy() emite `changed` y reconstruye el árbol antes de volver: animamos el botón nuevo.
	_play_purchase_feedback(upgrade)
	return true


func _play_purchase_feedback(upgrade: UpgradeData) -> void:
	# Espera un frame para que el árbol reconstruido tenga tamaño asignado.
	await get_tree().process_frame
	var button := _node_buttons.get(upgrade.id) as Button
	if button != null and is_instance_valid(button):
		_animate_bought_node(button)
		var is_tower := upgrade.node_kind == UpgradeData.NodeKind.TOWER_UNLOCK
		_spawn_float_text(upgrade.id, "Torre desbloqueada" if is_tower else "+1 Nv")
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
	var upgrade := MetaProgress.get_upgrade(upgrade_id)
	if upgrade == null:
		return
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.z_index = 10
	label.add_theme_font_size_override("font_size", 16)
	label.add_theme_color_override("font_color", COLOR_GOLD)
	label.position = upgrade.tree_pos + Vector2(-50.0, -_node_size(upgrade) * 0.5 - 22.0)
	_tree_canvas.add_child(label)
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
	_refresh_inspector()


func _on_balance_changed(currency: StringName, _value: int) -> void:
	if currency != Wallet.GEMS:
		return
	_update_gems_label()
	if not visible:
		return
	_restyle_nodes()
	_refresh_inspector()

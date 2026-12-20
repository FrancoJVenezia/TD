class_name BuildMenu extends Control

## Modal inferior apoyado al ras del borde de abajo, separado del bloque de oleadas,
## con arrastre horizontal de mouse para soportar muchas torres futuras.

signal tower_chosen(data: TowerData)
signal tower_hovered(tower_data: TowerData)
signal tower_unhovered
signal close_requested

const TOWER_BUTTON: PackedScene = preload("res://scenes/ui/tower_button.tscn")
const SLIDE_DISTANCE: float = 185.0
const DRAG_THRESHOLD: float = 6.0

@export var available_towers: Array[TowerData] = []

@onready var _panel: PanelContainer = $DrawerAnchor/Panel
@onready var _scroll: ScrollContainer = $DrawerAnchor/Panel/VBox/CardsScroll
@onready var _buttons_container: HBoxContainer = $DrawerAnchor/Panel/VBox/CardsScroll/HBoxContainer
@onready var _close_button: Button = $DrawerAnchor/Panel/VBox/TopStrip/CloseButton
@onready var _gold_label: Label = $DrawerAnchor/Panel/VBox/TopStrip/GoldRef/GoldValue

var _tween: Tween
var _is_open: bool = false
var _dragging: bool = false
var _drag_moved: bool = false
var _drag_start_x: float = 0.0
var _scroll_start_h: int = 0
## Primera torre gratis (keystone): BuildController avisa cuándo está disponible.
var _free_tower_available: bool = false


func _ready() -> void:
	visible = false
	_close_button.pressed.connect(func() -> void: close_requested.emit())
	_scroll.gui_input.connect(_on_scroll_input)
	Wallet.balance_changed.connect(_on_balance_changed)
	MetaProgress.tower_unlocked.connect(_on_tower_unlocked)
	GameState.state_changed.connect(_on_state_changed)


func open_for_slot(_slot: BuildSlot) -> void:
	_rebuild_buttons()
	_gold_label.text = str(Wallet.get_balance(Wallet.GOLD))
	if _is_open and visible:
		return
	_is_open = true
	visible = true
	_animate_slide(true)


## Con la torre gratis disponible, todas las tarjetas se muestran comprables.
func set_free_tower_available(available: bool) -> void:
	if _free_tower_available == available:
		return
	_free_tower_available = available
	if is_node_ready() and visible:
		_refresh_affordability()


func _affordable_for(data: TowerData) -> bool:
	return _free_tower_available or Wallet.can_afford(Wallet.GOLD, data.cost)


func _refresh_affordability() -> void:
	for child: Node in _buttons_container.get_children():
		var button := child as TowerButton
		if button != null and button.data != null:
			button.set_affordable(_affordable_for(button.data))


## Usa las torres del nivel actual si las define; si no, la lista del .tscn.
func _get_available_towers() -> Array[TowerData]:
	var level_data := GameState.current_level_data
	if level_data != null and not level_data.available_towers.is_empty():
		return level_data.available_towers
	return available_towers


func _rebuild_buttons() -> void:
	tower_unhovered.emit()
	_clear_buttons()
	for data: TowerData in _get_available_towers():
		if data == null or not MetaProgress.is_tower_unlocked(data):
			continue
		var button := TOWER_BUTTON.instantiate() as TowerButton
		_buttons_container.add_child(button)
		button.setup(data)
		button.set_affordable(_affordable_for(data))
		button.pressed.connect(_on_tower_button_pressed.bind(data))
		button.mouse_entered.connect(_on_tower_button_hovered.bind(data))
		button.mouse_exited.connect(_on_tower_button_unhovered)
		# Permitir arrastrar con mouse incluso si empezás sobre una tarjeta de torre.
		button.gui_input.connect(_on_scroll_input)


func close() -> void:
	if not _is_open and not visible:
		return
	tower_unhovered.emit()
	_is_open = false
	_animate_slide(false)


func _animate_slide(opening: bool) -> void:
	if _tween != null and _tween.is_running():
		_tween.kill()
	_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC)
	if opening:
		_panel.offset_top = SLIDE_DISTANCE
		_panel.offset_bottom = SLIDE_DISTANCE
		_panel.modulate.a = 0.0
		_tween.set_ease(Tween.EASE_OUT)
		_tween.tween_property(_panel, "offset_top", 0.0, 0.22)
		_tween.tween_property(_panel, "offset_bottom", 0.0, 0.22)
		_tween.tween_property(_panel, "modulate:a", 1.0, 0.16)
	else:
		_tween.set_ease(Tween.EASE_IN)
		_tween.tween_property(_panel, "offset_top", SLIDE_DISTANCE, 0.16)
		_tween.tween_property(_panel, "offset_bottom", SLIDE_DISTANCE, 0.16)
		_tween.tween_property(_panel, "modulate:a", 0.0, 0.14)
		_tween.chain().tween_callback(func() -> void:
			if not _is_open:
				visible = false
		)


func _on_scroll_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_dragging = true
				_drag_moved = false
				_drag_start_x = mb.global_position.x
				_scroll_start_h = _scroll.scroll_horizontal
			else:
				_dragging = false
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_scroll.scroll_horizontal = maxi(0, _scroll.scroll_horizontal - 48)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_scroll.scroll_horizontal += 48
	elif event is InputEventMouseMotion and _dragging:
		var mm := event as InputEventMouseMotion
		var dx := mm.global_position.x - _drag_start_x
		if absf(dx) > DRAG_THRESHOLD:
			_drag_moved = true
		if _drag_moved:
			_scroll.scroll_horizontal = maxi(0, _scroll_start_h - int(dx))


func _clear_buttons() -> void:
	for child: Node in _buttons_container.get_children():
		_buttons_container.remove_child(child)
		child.queue_free()


func _on_tower_button_hovered(data: TowerData) -> void:
	tower_hovered.emit(data)


func _on_tower_button_unhovered() -> void:
	tower_unhovered.emit()


func _on_tower_button_pressed(data: TowerData) -> void:
	if _drag_moved:
		_drag_moved = false
		return
	tower_unhovered.emit()
	tower_chosen.emit(data)


func _on_tower_unlocked(_tower_id: StringName) -> void:
	if visible:
		_rebuild_buttons()


func _on_state_changed(_from: int, to: int) -> void:
	if to != GameState.State.PLAYING:
		tower_unhovered.emit()
		_is_open = false
		visible = false


func _on_balance_changed(currency: StringName, value: int) -> void:
	if currency != Wallet.GOLD:
		return
	_gold_label.text = str(value)
	if not visible:
		return
	_refresh_affordability()

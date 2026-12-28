class_name BuildMenu extends Control

## Dock inferior centrado (ancho máximo, sin pegarse al borde derecho) con
## encabezado contextual, chevrons animados y scrollbar que aparece al scrollear.

signal tower_chosen(data: TowerData)
signal tower_hovered(tower_data: TowerData)
signal tower_unhovered

const TOWER_BUTTON: PackedScene = preload("res://scenes/ui/tower_button.tscn")
const SLIDE_DISTANCE: float = 200.0
const DRAG_THRESHOLD: float = 6.0
const MAX_PANEL_WIDTH: float = 800.0
const MIN_PANEL_WIDTH: float = 520.0
const SIDE_GUTTER: float = 16.0
## Zona reservada abajo a la izquierda para el bloque de oleadas.
const LEFT_SAFE_MAX: float = 296.0
const SCROLL_STEP: float = 146.0
const SCROLL_ANIM_TIME: float = 0.2
const WHEEL_STEP: int = 48
const HINT_DEFAULT: String = "1–9 para elegir · clic derecho para cerrar"
const HINT_FEEDBACK_TIME: float = 1.6

const COLOR_TITLE := Color(0.949, 0.945, 0.925, 1)
const COLOR_HINT := Color(0.784314, 0.752941, 0.713726, 1)
const COLOR_FEEDBACK := Color(0.96, 0.42, 0.45, 1)
const COLOR_FREE := Color(0.42, 0.92, 0.62, 1)
const COLOR_LOCKED := Color(0.62, 0.65, 0.70, 1)

@export var available_towers: Array[TowerData] = []

@onready var _anchor: Control = $DrawerAnchor
@onready var _panel: PanelContainer = $DrawerAnchor/Panel
@onready var _title_label: Label = $DrawerAnchor/Panel/VBox/TopStrip/TitleLabel
@onready var _detail_label: Label = $DrawerAnchor/Panel/VBox/TopStrip/DetailLabel
@onready var _scroll: ScrollContainer = $DrawerAnchor/Panel/VBox/Carousel/CardsScroll
@onready var _buttons_container: HBoxContainer = $DrawerAnchor/Panel/VBox/Carousel/CardsScroll/HBoxContainer
@onready var _left_chevron: Button = $DrawerAnchor/Panel/VBox/Carousel/LeftChevron
@onready var _right_chevron: Button = $DrawerAnchor/Panel/VBox/Carousel/RightChevron

var _tween: Tween
var _is_open: bool = false
var _dragging: bool = false
var _drag_moved: bool = false
var _drag_start_x: float = 0.0
var _scroll_start_h: int = 0
## Primera torre gratis (keystone): BuildController avisa cuándo está disponible.
var _free_tower_available: bool = false
var _hovered_data: TowerData
var _hovered_locked: bool = false
var _hotkey_targets: Array[TowerData] = []
var _hbar: HScrollBar
var _scroll_tween: Tween
var _scrollbar_tween: Tween
var _feedback_seq: int = 0
var _feedback_until_msec: int = 0


func _ready() -> void:
	visible = false
	_anchor.resized.connect(_layout_drawer)
	_layout_drawer()
	_left_chevron.pressed.connect(_scroll_by.bind(-1))
	_right_chevron.pressed.connect(_scroll_by.bind(1))
	_scroll.gui_input.connect(_on_scroll_input)
	_scroll.resized.connect(_queue_scroll_state)
	_hbar = _scroll.get_h_scroll_bar()
	_hbar.value_changed.connect(_on_hbar_value_changed)
	_hbar.modulate.a = 0.0
	Wallet.balance_changed.connect(_on_balance_changed)
	MetaProgress.tower_unlocked.connect(_on_tower_unlocked)
	GameState.state_changed.connect(_on_state_changed)


func open_for_slot(_slot: BuildSlot) -> void:
	_rebuild_buttons()
	_reset_header()
	if _is_open and visible:
		_queue_scroll_state()
		return
	_is_open = true
	visible = true
	_hbar.modulate.a = 0.0
	_layout_drawer()
	_animate_slide(true)
	_grab_first_focus.call_deferred()
	_queue_scroll_state()


## Con la torre gratis disponible, todas las cartas se muestran comprables.
func set_free_tower_available(available: bool) -> void:
	if _free_tower_available == available:
		return
	_free_tower_available = available
	if is_node_ready() and visible:
		_refresh_affordability()
		_refresh_header()


func _affordable_for(data: TowerData) -> bool:
	return _free_tower_available or Wallet.can_afford(Wallet.GOLD, _discounted_cost(data))


## Costo en oro con el descuento de construcción del árbol (mínimo 1).
func _discounted_cost(data: TowerData) -> int:
	return maxi(1, int(round(float(data.cost) * MetaProgress.get_build_discount_mult())))


func _refresh_affordability() -> void:
	for child: Node in _buttons_container.get_children():
		var button := child as TowerButton
		if button == null or button.data == null or not button.unlocked:
			continue
		button.set_affordable(_affordable_for(button.data))
		button.set_free(_free_tower_available)


## Usa las torres del nivel actual si las define; si no, la lista del .tscn.
func _get_available_towers() -> Array[TowerData]:
	var level_data := GameState.current_level_data
	if level_data != null and not level_data.available_towers.is_empty():
		return level_data.available_towers
	return available_towers


func _rebuild_buttons() -> void:
	tower_unhovered.emit()
	_hovered_data = null
	_hovered_locked = false
	_clear_buttons()
	_hotkey_targets.clear()
	var hotkey := 0
	for data: TowerData in _get_available_towers():
		if data == null:
			continue
		var is_unlocked := MetaProgress.is_tower_unlocked(data)
		var button := TOWER_BUTTON.instantiate() as TowerButton
		_buttons_container.add_child(button)
		if is_unlocked:
			hotkey += 1
			_hotkey_targets.append(data)
			button.setup(data, true)
			button.set_cost_override(_discounted_cost(data))
			button.set_hotkey(hotkey if hotkey <= 9 else 0)
			button.set_affordable(_affordable_for(data))
			button.set_free(_free_tower_available)
		else:
			button.setup(data, false)
			button.set_hotkey(0)
		button.pressed.connect(_on_tower_button_pressed.bind(data))
		button.mouse_entered.connect(_on_tower_button_hovered.bind(data))
		button.mouse_exited.connect(_on_tower_button_unhovered)
		# Permitir arrastrar con mouse incluso si empezás sobre una tarjeta de torre.
		button.gui_input.connect(_on_scroll_input)
	_queue_scroll_state()


func close() -> void:
	if not _is_open and not visible:
		return
	tower_unhovered.emit()
	_is_open = false
	_animate_slide(false)


## Rect que ocupará el dock una vez abierto (animado): BuildController lo usa
## para decidir si necesita subir la cámara según qué slot está tapado.
func get_dock_rect() -> Rect2:
	var width := _panel.offset_right - _panel.offset_left
	var left := _panel.offset_left
	var h := _anchor.size.y
	return Rect2(_anchor.global_position.x + left, _anchor.global_position.y, width, h)


func _layout_drawer() -> void:
	var w := _anchor.size.x
	if w <= 0.0:
		w = get_viewport_rect().size.x
	var left_safe := minf(LEFT_SAFE_MAX, w * 0.24)
	var avail := maxf(0.0, w - left_safe - SIDE_GUTTER)
	var width := clampf(avail, minf(MIN_PANEL_WIDTH, avail), MAX_PANEL_WIDTH)
	var left := maxf(left_safe, (w - width) * 0.5)
	left = minf(left, maxf(0.0, w - SIDE_GUTTER - width))
	_panel.offset_left = left
	_panel.offset_right = left + width
	if not _is_open or _panel.modulate.a >= 0.999:
		_panel.offset_top = 0.0
		_panel.offset_bottom = _anchor.size.y
	_queue_scroll_state()


func _animate_slide(opening: bool) -> void:
	if _tween != null and _tween.is_running():
		_tween.kill()
	var h := _anchor.size.y
	_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC)
	if opening:
		_panel.offset_top = SLIDE_DISTANCE
		_panel.offset_bottom = SLIDE_DISTANCE + h
		_panel.modulate.a = 0.0
		_tween.set_ease(Tween.EASE_OUT)
		_tween.tween_property(_panel, "offset_top", 0.0, 0.22)
		_tween.tween_property(_panel, "offset_bottom", h, 0.22)
		_tween.tween_property(_panel, "modulate:a", 1.0, 0.16)
	else:
		_tween.set_ease(Tween.EASE_IN)
		_tween.tween_property(_panel, "offset_top", SLIDE_DISTANCE, 0.16)
		_tween.tween_property(_panel, "offset_bottom", SLIDE_DISTANCE + h, 0.16)
		_tween.tween_property(_panel, "modulate:a", 0.0, 0.14)
		_tween.chain().tween_callback(func() -> void:
			if not _is_open:
				visible = false
		)


# --- Scroll: arrastre, rueda, chevrons animados y scrollbar auto-oculto ---

func _max_scroll() -> float:
	return maxf(0.0, _buttons_container.size.x - _scroll.size.x)


func _queue_scroll_state() -> void:
	_update_scroll_state.call_deferred()


func _update_scroll_state() -> void:
	if not is_node_ready():
		return
	var overflow := _max_scroll() > 1.0
	var scroll := float(_scroll.scroll_horizontal)
	var max_s := _max_scroll()
	_set_chevron_active(_left_chevron, overflow and scroll > 1.0)
	_set_chevron_active(_right_chevron, overflow and scroll < max_s - 1.0)


func _set_chevron_active(chevron: Button, active: bool) -> void:
	if chevron.get_meta(&"active", false) == active:
		return
	chevron.set_meta(&"active", active)
	if chevron.has_meta(&"pulse_tween"):
		var tw := chevron.get_meta(&"pulse_tween") as Tween
		if tw != null and tw.is_valid():
			tw.kill()
	if active:
		chevron.mouse_filter = Control.MOUSE_FILTER_STOP
		var pulse := create_tween().set_loops()
		pulse.tween_property(chevron, "modulate:a", 1.0, 0.5).from(0.4).set_trans(Tween.TRANS_SINE)
		pulse.tween_property(chevron, "modulate:a", 0.4, 0.5).set_trans(Tween.TRANS_SINE)
		chevron.set_meta(&"pulse_tween", pulse)
	else:
		chevron.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var fade := create_tween()
		fade.tween_property(chevron, "modulate:a", 0.0, 0.15)
		chevron.set_meta(&"pulse_tween", fade)


func _scroll_by(direction: int) -> void:
	var target := clampf(float(_scroll.scroll_horizontal) + direction * SCROLL_STEP, 0.0, _max_scroll())
	if _scroll_tween != null and _scroll_tween.is_running():
		_scroll_tween.kill()
	_scroll_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_scroll_tween.tween_method(_apply_scroll_h, float(_scroll.scroll_horizontal), target, SCROLL_ANIM_TIME)
	_reveal_scrollbar()


func _apply_scroll_h(value: float) -> void:
	_scroll.scroll_horizontal = int(round(value))


func _reveal_scrollbar() -> void:
	if _hbar == null or _max_scroll() <= 1.0:
		return
	if _scrollbar_tween != null and _scrollbar_tween.is_running():
		_scrollbar_tween.kill()
	_hbar.modulate.a = 1.0
	_scrollbar_tween = create_tween()
	_scrollbar_tween.tween_interval(0.85)
	_scrollbar_tween.tween_property(_hbar, "modulate:a", 0.0, 0.3)


func _on_hbar_value_changed(_value: float) -> void:
	if visible and _is_open:
		_reveal_scrollbar()
	_update_scroll_state()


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
				# El pressed del botón se emite en este mismo evento; recién después
				# soltamos la marca de arrastre.
				_clear_drag_flag.call_deferred()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_wheel_scroll(-WHEEL_STEP)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_wheel_scroll(WHEEL_STEP)
	elif event is InputEventMouseMotion and _dragging:
		var mm := event as InputEventMouseMotion
		var dx := mm.global_position.x - _drag_start_x
		if absf(dx) > DRAG_THRESHOLD:
			_drag_moved = true
		if _drag_moved:
			_scroll.scroll_horizontal = int(clampf(_scroll_start_h - dx, 0.0, _max_scroll()))
			_reveal_scrollbar()


func _wheel_scroll(delta: int) -> void:
	_scroll.scroll_horizontal = int(clampf(
		float(_scroll.scroll_horizontal) + delta, 0.0, _max_scroll()))
	_reveal_scrollbar()


func _clear_drag_flag() -> void:
	_drag_moved = false


func _input(event: InputEvent) -> void:
	if not visible or not _is_open:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed:
			_dragging = false
			_clear_drag_flag.call_deferred()


func _unhandled_input(event: InputEvent) -> void:
	if not visible or not _is_open or GameState.current != GameState.State.PLAYING:
		return
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	var idx := -1
	if key.keycode >= KEY_1 and key.keycode <= KEY_9:
		idx = key.keycode - KEY_1
	elif key.keycode >= KEY_KP_1 and key.keycode <= KEY_KP_9:
		idx = key.keycode - KEY_KP_1
	if idx < 0 or idx >= _hotkey_targets.size():
		return
	get_viewport().set_input_as_handled()
	_try_choose(_hotkey_targets[idx])


# --- Encabezado contextual ---

func _reset_header() -> void:
	_feedback_until_msec = 0
	_refresh_header()


func _refresh_header() -> void:
	if not is_node_ready():
		return
	if Time.get_ticks_msec() < _feedback_until_msec:
		return
	if _hovered_data != null:
		_title_label.text = _hovered_data.display_name
		_title_label.add_theme_color_override("font_color", COLOR_TITLE)
		if _hovered_locked:
			_detail_label.text = "Bloqueada · Desbloqueala en Mejoras por %d gemas" % _hovered_data.gems_cost
			_detail_label.add_theme_color_override("font_color", COLOR_LOCKED)
		else:
			_detail_label.text = "%s — %s" % [
				TowerButton.stats_text(_hovered_data), _hovered_data.description
			]
			_detail_label.add_theme_color_override("font_color", COLOR_HINT)
	elif _free_tower_available:
		_title_label.text = "★ Primera torre gratis"
		_title_label.add_theme_color_override("font_color", COLOR_FREE)
		_detail_label.text = "Elegí cualquier torre desbloqueada · " + HINT_DEFAULT
		_detail_label.add_theme_color_override("font_color", COLOR_HINT)
	else:
		_title_label.text = "Elegí una torre"
		_title_label.add_theme_color_override("font_color", COLOR_TITLE)
		_detail_label.text = HINT_DEFAULT
		_detail_label.add_theme_color_override("font_color", COLOR_HINT)


func _show_feedback(text: String) -> void:
	_feedback_until_msec = Time.get_ticks_msec() + int(HINT_FEEDBACK_TIME * 1000.0)
	_detail_label.text = text
	_detail_label.add_theme_color_override("font_color", COLOR_FEEDBACK)
	_feedback_seq += 1
	var seq := _feedback_seq
	await get_tree().create_timer(HINT_FEEDBACK_TIME).timeout
	if seq == _feedback_seq and is_inside_tree():
		_feedback_until_msec = 0
		_refresh_header()


# --- Selección ---

func _clear_buttons() -> void:
	for child: Node in _buttons_container.get_children():
		_buttons_container.remove_child(child)
		child.queue_free()


func _grab_first_focus() -> void:
	if not _is_open or not visible:
		return
	for child: Node in _buttons_container.get_children():
		var button := child as TowerButton
		if button != null and button.unlocked and not button.disabled:
			button.grab_focus()
			return


func _find_card(data: TowerData) -> TowerButton:
	for child: Node in _buttons_container.get_children():
		var button := child as TowerButton
		if button != null and button.data == data:
			return button
	return null


func _on_tower_button_hovered(data: TowerData) -> void:
	var focus_owner := get_viewport().gui_get_focus_owner()
	if focus_owner is TowerButton:
		focus_owner.release_focus()
	_hovered_data = data
	_hovered_locked = not MetaProgress.is_tower_unlocked(data)
	_refresh_header()
	if _hovered_locked:
		tower_unhovered.emit()
	else:
		tower_hovered.emit(data)


func _on_tower_button_unhovered() -> void:
	# Diferido: al pasar de una tarjeta a otra el enter puede llegar antes que
	# el exit de la anterior. Solo limpiamos si el mouse no quedó sobre otra.
	_confirm_unhover.call_deferred()


func _confirm_unhover() -> void:
	if not is_inside_tree() or _hovered_data == null:
		return
	var hovered := get_viewport().gui_get_hovered_control()
	if hovered is TowerButton and _buttons_container.is_ancestor_of(hovered):
		return
	_hovered_data = null
	_hovered_locked = false
	_refresh_header()
	tower_unhovered.emit()


func _on_tower_button_pressed(data: TowerData) -> void:
	if _drag_moved:
		_drag_moved = false
		return
	_try_choose(data)


func _try_choose(data: TowerData) -> void:
	if data == null:
		return
	if not MetaProgress.is_tower_unlocked(data):
		_shake_card(data)
		return
	if not _affordable_for(data):
		_shake_card(data)
		var missing := maxi(0, _discounted_cost(data) - Wallet.get_balance(Wallet.GOLD))
		_show_feedback("Te faltan %d de oro para %s" % [missing, data.display_name])
		return
	tower_unhovered.emit()
	tower_chosen.emit(data)


func _shake_card(data: TowerData) -> void:
	var button := _find_card(data)
	if button == null or not is_instance_valid(button):
		return
	var base_x := button.position.x
	var offsets: Array[float] = [6.0, -5.0, 4.0, -2.0, 0.0]
	var tw := create_tween()
	tw.bind_node(button)
	for offset in offsets:
		tw.tween_property(button, "position:x", base_x + offset, 0.04)


# --- Señales de sistemas ---

func _on_tower_unlocked(_tower_id: StringName) -> void:
	if visible:
		_rebuild_buttons()
		_refresh_header()


func _on_state_changed(_from: int, to: int) -> void:
	if to != GameState.State.PLAYING:
		tower_unhovered.emit()
		_is_open = false
		visible = false


func _on_balance_changed(currency: StringName, _value: int) -> void:
	if currency != Wallet.GOLD:
		return
	if not visible:
		return
	_refresh_affordability()

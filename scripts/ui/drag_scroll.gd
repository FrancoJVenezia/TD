class_name DragScroll extends Node

## Permite arrastrar el contenido de un ScrollContainer con clic izquierdo o dedo,
## sin depender de hover. Aplica inercia suave al soltar.

const DRAG_THRESHOLD: float = 6.0
const INERTIA_DECAY: float = 8.0
const CURSOR_GRAB_TEXTURE: Texture2D = preload("res://assets/ui/icons/cursor_grab.svg")
const CURSOR_HOTSPOT: Vector2 = Vector2(16, 16)

static var _cursor_registered: bool = false

var _scroll: ScrollContainer
var _allow_h: bool = false
var _allow_v: bool = true
var _pressing: bool = false
var _dragging: bool = false
var _press_pos: Vector2 = Vector2.ZERO
var _last_pos: Vector2 = Vector2.ZERO
var _velocity: Vector2 = Vector2.ZERO
var _touch_index: int = -1


## Adjunta el arrastre a un ScrollContainer existente y devuelve el helper.
static func attach(
	scroll: ScrollContainer,
	allow_h: bool = false,
	allow_v: bool = true,
	hide_bars: bool = false
) -> DragScroll:
	if scroll == null:
		return null
	_register_drag_cursor()
	if hide_bars:
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
		scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	var helper: DragScroll = null
	for child in scroll.get_children():
		if child is DragScroll:
			helper = child as DragScroll
			break
	if helper == null:
		helper = DragScroll.new()
		helper.name = "DragScroll"
		helper._scroll = scroll
		scroll.add_child(helper)
	helper._allow_h = allow_h
	helper._allow_v = allow_v
	helper.set_process(true)
	return helper


## Registra el ícono de mano agarre como cursor de arrastre (una sola vez).
static func _register_drag_cursor() -> void:
	if _cursor_registered:
		return
	Input.set_custom_mouse_cursor(CURSOR_GRAB_TEXTURE, Input.CURSOR_DRAG, CURSOR_HOTSPOT)
	_cursor_registered = true


func _input(event: InputEvent) -> void:
	if _scroll == null or not is_instance_valid(_scroll) or not _scroll.is_visible_in_tree():
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			if _scroll.get_global_rect().has_point(event.position):
				_pressing = true
				_dragging = false
				_press_pos = event.position
				_last_pos = event.position
				_velocity = Vector2.ZERO
		elif _pressing or _dragging:
			var was_dragging := _dragging
			_end_drag()
			_pressing = false
			if was_dragging:
				get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and _pressing:
		var pos: Vector2 = event.position
		if not _dragging:
			if pos.distance_to(_press_pos) < DRAG_THRESHOLD:
				return
			_dragging = true
			Input.set_default_cursor_shape(Input.CURSOR_DRAG)
		_apply_delta(pos - _last_pos)
		_last_pos = pos
		get_viewport().set_input_as_handled()
	elif event is InputEventScreenTouch:
		if event.pressed:
			if _touch_index == -1 and _scroll.get_global_rect().has_point(event.position):
				_touch_index = event.index
				_pressing = true
				_dragging = false
				_press_pos = event.position
				_last_pos = event.position
				_velocity = Vector2.ZERO
		elif event.index == _touch_index:
			_touch_index = -1
			var was_dragging := _dragging
			_end_drag()
			_pressing = false
			if was_dragging and is_instance_valid(get_viewport()):
				get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag and event.index == _touch_index and _pressing:
		if not _dragging:
			if event.position.distance_to(_press_pos) < DRAG_THRESHOLD:
				return
			_dragging = true
			Input.set_default_cursor_shape(Input.CURSOR_DRAG)
		_apply_delta(event.relative)
		_last_pos = event.position


func _process(delta: float) -> void:
	if _pressing or _dragging:
		return
	if _scroll == null or not is_instance_valid(_scroll) or not _scroll.is_visible_in_tree():
		_velocity = Vector2.ZERO
		return
	if _velocity.length_squared() < 1.0:
		_velocity = Vector2.ZERO
		return
	var before_h := _scroll.scroll_horizontal
	var before_v := _scroll.scroll_vertical
	if _allow_h:
		_scroll.scroll_horizontal = before_h - int(round(_velocity.x * delta))
	if _allow_v:
		_scroll.scroll_vertical = before_v - int(round(_velocity.y * delta))
	var moved_h := _scroll.scroll_horizontal != before_h
	var moved_v := _scroll.scroll_vertical != before_v
	if (not _allow_h or not moved_h) and (not _allow_v or not moved_v):
		_velocity = Vector2.ZERO
		return
	_velocity *= exp(-INERTIA_DECAY * delta)


func _apply_delta(delta_pos: Vector2) -> void:
	if _scroll == null or not is_instance_valid(_scroll):
		return
	if _allow_h:
		_scroll.scroll_horizontal = _scroll.scroll_horizontal - int(round(delta_pos.x))
	if _allow_v:
		_scroll.scroll_vertical = _scroll.scroll_vertical - int(round(delta_pos.y))
	_velocity = delta_pos / maxf(get_process_delta_time(), 0.001)


func _end_drag() -> void:
	_dragging = false
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)


func _exit_tree() -> void:
	if _dragging or _pressing:
		Input.set_default_cursor_shape(Input.CURSOR_ARROW)

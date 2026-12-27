class_name LevelCamera
extends Camera3D

## Camara del nivel con zoom y paneo acotados al encuadre inicial.
## El zoom 1 es la vista mas alejada: al acercarse, el area visible nunca
## sale del encuadre original (no se revela nada que la vista base no muestre).
## Paneo: arrastrar con clic izquierdo o boton del medio del mouse,
## o llevar el puntero a un borde de la pantalla.

const MAX_ZOOM: float = 3.0
const ZOOM_STEP: float = 1.18
const ZOOM_SMOOTH: float = 12.0
const EDGE_MARGIN: float = 16.0
const EDGE_SPEED: float = 11.0
const GROUND_Y: float = 0.0
const LIFT_DURATION: float = 0.25
const NDC_SAMPLE: float = 0.25
const DRAG_THRESHOLD: float = 5.0
const CURSOR_GRAB: Texture2D = preload("res://assets/ui/icons/cursor_grab.svg")

var _ortho: bool = false
var _base_fov: float = 45.0
var _base_size: float = 1.0
var _base_pos: Vector3 = Vector3.ZERO
var _forward: Vector3 = Vector3.FORWARD
var _dist0: float = 1.0
var _focus0: Vector2 = Vector2.ZERO
var _edge_normals: Array[Vector2] = []
var _edge_limits: Array[float] = []
var _edge_margin: Array[float] = []
var _focus: Vector2 = Vector2.ZERO
var _zoom: float = 1.0
var _target_zoom: float = 1.0
var _lift: float = 0.0
var _lift_tween: Tween
var _dragging: bool = false
var _drag_left: bool = false
var _drag_prev: Vector2 = Vector2.ZERO
var _press_pos: Vector2 = Vector2.ZERO
var _left_down: bool = false
var _drag_cursor: bool = false


func _ready() -> void:
	_ortho = projection == PROJECTION_ORTHOGONAL
	_base_fov = fov
	_base_size = size
	_base_pos = position
	_forward = -global_transform.basis.z.normalized()
	_init_bounds()
	_focus = _focus0
	_apply()
	get_viewport().size_changed.connect(_on_viewport_resized)
	GameState.state_changed.connect(_on_state_changed)
	Input.set_custom_mouse_cursor(CURSOR_GRAB, Input.CURSOR_DRAG, Vector2(16.0, 16.0))


func _process(delta: float) -> void:
	_zoom = lerpf(_zoom, _target_zoom, 1.0 - exp(-ZOOM_SMOOTH * delta))
	if absf(_zoom - _target_zoom) < 0.0005:
		_zoom = _target_zoom
	_focus = _clamp_focus(_focus, _zoom)
	if _dragging:
		if _drag_left and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			_stop_drag()
		elif not _drag_left and not Input.is_mouse_button_pressed(MOUSE_BUTTON_MIDDLE):
			_stop_drag()
	if _left_down and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_left_down = false
		if _dragging and _drag_left:
			_stop_drag()
	if _is_playing() and not _dragging:
		_edge_pan(delta)
	_apply()
	_update_cursor()


func _exit_tree() -> void:
	if _drag_cursor:
		Input.set_default_cursor_shape(Input.CURSOR_ARROW)


func _unhandled_input(event: InputEvent) -> void:
	if not _is_playing():
		return
	if event is InputEventMouseButton:
		_handle_mouse_button(event as InputEventMouseButton)
	elif event is InputEventMouseMotion:
		_handle_mouse_motion(event as InputEventMouseMotion)


func _handle_mouse_motion(motion: InputEventMouseMotion) -> void:
	# El clic izquierdo recien pasa a ser arrastre al superar el umbral, asi
	# un clic normal sigue sirviendo para seleccionar slots o botones.
	if not _dragging and _left_down:
		if motion.position.distance_to(_press_pos) < DRAG_THRESHOLD:
			return
		_start_drag(true, motion.position)
	if not _dragging:
		return
	var prev_ground := _screen_to_ground(_drag_prev)
	var next_ground := _screen_to_ground(motion.position)
	_focus += prev_ground - next_ground
	_focus = _clamp_focus(_focus, _zoom)
	_drag_prev = motion.position
	_apply()
	get_viewport().set_input_as_handled()


## El BuildController consulta esto para no seleccionar slots al arrastrar.
func is_panning() -> bool:
	return _dragging


## Desplazamiento temporal en +Z (el BuildController sube la camara cuando el
## dock de construccion taparia un slot). Se suma al paneo y al zoom.
func set_lift(amount: float) -> void:
	if _lift_tween != null and _lift_tween.is_running():
		_lift_tween.kill()
	_lift_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_lift_tween.tween_property(self, "_lift", amount, LIFT_DURATION)


func _is_playing() -> bool:
	return GameState.current == GameState.State.PLAYING


## Mientras se arrastra el puntero pasa a la mano de arrastre.
func _update_cursor() -> void:
	var want := _is_playing() and _dragging
	if want == _drag_cursor:
		return
	_drag_cursor = want
	Input.set_default_cursor_shape(Input.CURSOR_DRAG if want else Input.CURSOR_ARROW)


func _on_state_changed(_from: int, _to: int) -> void:
	if not _is_playing():
		_dragging = false
		_drag_left = false
		_left_down = false
	_update_cursor()


## Al cambiar el tamano de la ventana se recalcula el encuadre base para el
## nuevo aspecto y se conserva el foco relativo.
func _on_viewport_resized() -> void:
	var prev_focus0 := _focus0
	_init_bounds()
	_focus += _focus0 - prev_focus0
	_focus = _clamp_focus(_focus, _zoom)
	_apply()


func _handle_mouse_button(mb: InputEventMouseButton) -> void:
	match mb.button_index:
		MOUSE_BUTTON_WHEEL_UP:
			if mb.pressed:
				_target_zoom = clampf(_target_zoom * ZOOM_STEP, 1.0, MAX_ZOOM)
				get_viewport().set_input_as_handled()
		MOUSE_BUTTON_WHEEL_DOWN:
			if mb.pressed:
				_target_zoom = clampf(_target_zoom / ZOOM_STEP, 1.0, MAX_ZOOM)
				get_viewport().set_input_as_handled()
		MOUSE_BUTTON_MIDDLE:
			if mb.pressed:
				_start_drag(false, mb.position)
			elif _dragging and not _drag_left:
				_stop_drag()
			get_viewport().set_input_as_handled()
		MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_left_down = true
				_press_pos = mb.position
				_drag_prev = mb.position
			else:
				_left_down = false
				if _dragging and _drag_left:
					_stop_drag()
					get_viewport().set_input_as_handled()


func _start_drag(left_button: bool, at: Vector2) -> void:
	_dragging = true
	_drag_left = left_button
	_drag_prev = at


func _stop_drag() -> void:
	_dragging = false
	_drag_left = false


func _init_bounds() -> void:
	_focus0 = _ground_at_ndc(Vector2.ZERO)
	var focus3 := Vector3(_focus0.x, GROUND_Y, _focus0.y)
	_dist0 = maxf(0.1, (focus3 - _base_pos).dot(_forward))
	_edge_normals.clear()
	_edge_limits.clear()
	_edge_margin.clear()
	var corners: Array[Vector2] = []
	for ndc: Vector2 in [
		Vector2(-1.0, -1.0), Vector2(1.0, -1.0), Vector2(1.0, 1.0), Vector2(-1.0, 1.0)
	]:
		corners.append(_ground_at_ndc(ndc))
	for i in corners.size():
		var a := corners[i]
		var b := corners[(i + 1) % corners.size()]
		var edge := b - a
		if edge.length_squared() < 0.000001:
			continue
		var n := Vector2(-edge.y, edge.x).normalized()
		if n.dot(_focus0 - a) < 0.0:
			n = -n
		var limit := n.dot(a)
		_edge_normals.append(n)
		_edge_limits.append(limit)
		# Distancia del foco base a este borde (positiva hacia adentro).
		_edge_margin.append(maxf(0.0, n.dot(_focus0) - limit))


func _aspect() -> float:
	var vp := get_viewport()
	if vp == null:
		return 16.0 / 9.0
	var s := vp.get_visible_rect().size
	if s.x <= 0.0 or s.y <= 0.0:
		return 16.0 / 9.0
	return s.x / s.y


## Punto del plano del suelo (y = GROUND_Y) bajo una NDC, con la pose base.
func _ground_at_ndc(ndc: Vector2) -> Vector2:
	if _ortho:
		var aspect := _aspect()
		var origin := _base_pos + global_transform.basis * Vector3(
			ndc.x * _base_size * aspect * 0.5, ndc.y * _base_size * 0.5, 0.0
		)
		if absf(_forward.y) < 0.0001:
			return Vector2(origin.x, origin.z)
		var t := (GROUND_Y - origin.y) / _forward.y
		var p := origin + _forward * t
		return Vector2(p.x, p.z)
	var half_h := tan(deg_to_rad(_base_fov) * 0.5)
	var dir := global_transform.basis * Vector3(
		ndc.x * half_h * _aspect(), ndc.y * half_h, -1.0
	)
	if dir.y > -0.0001:
		return _focus0
	var t2 := (GROUND_Y - _base_pos.y) / dir.y
	var p2 := _base_pos + dir * t2
	return Vector2(p2.x, p2.z)


## Punto del suelo bajo una posicion de pantalla con la camara actual.
func _screen_to_ground(screen: Vector2) -> Vector2:
	var origin := project_ray_origin(screen)
	var dir := project_ray_normal(screen)
	if dir.y > -0.0001:
		return _focus
	var t := (GROUND_Y - origin.y) / dir.y
	var p := origin + dir * t
	return Vector2(p.x, p.z)


## El encuadre visible es C + (encuadre_base - F0) / zoom. Se restringe C
## (punto del suelo en el centro de pantalla) a los semiplanos que mantienen
## ese encuadre dentro del encuadre base.
func _clamp_focus(c: Vector2, zoom: float) -> Vector2:
	var out := c
	# Varias pasadas de proyeccion sobre los semiplanos: convergen rapido y
	# dejan el foco dentro del encuadre base tambien en un solo llamado.
	for _pass in 8:
		for i in _edge_normals.size():
			var limit := _edge_limits[i] + _edge_margin[i] / zoom
			var under := limit - _edge_normals[i].dot(out)
			if under > 0.0:
				out += _edge_normals[i] * under
	return out


func _edge_pan(delta: float) -> void:
	if _zoom <= 1.001 and _target_zoom <= 1.001:
		return
	var vp := get_viewport()
	if vp == null:
		return
	var rect := vp.get_visible_rect()
	var mouse := vp.get_mouse_position()
	if not rect.has_point(mouse):
		return
	var strength := Vector2.ZERO
	var left := rect.position.x
	var right := rect.end.x
	var top := rect.position.y
	var bottom := rect.end.y
	if mouse.x < left + EDGE_MARGIN:
		strength.x = (mouse.x - (left + EDGE_MARGIN)) / EDGE_MARGIN
	elif mouse.x > right - EDGE_MARGIN:
		strength.x = (mouse.x - (right - EDGE_MARGIN)) / EDGE_MARGIN
	if mouse.y < top + EDGE_MARGIN:
		strength.y = (mouse.y - (top + EDGE_MARGIN)) / EDGE_MARGIN
	elif mouse.y > bottom - EDGE_MARGIN:
		strength.y = (mouse.y - (bottom - EDGE_MARGIN)) / EDGE_MARGIN
	if strength.length_squared() < 0.0004:
		return
	strength = strength.limit_length(1.0)
	var dir_right := (_ground_at_ndc(Vector2(NDC_SAMPLE, 0.0)) - _focus0).normalized()
	var dir_up := (_ground_at_ndc(Vector2(0.0, NDC_SAMPLE)) - _focus0).normalized()
	_focus += (dir_right * strength.x + dir_up * strength.y) * (EDGE_SPEED / _zoom) * delta


func _apply() -> void:
	var ground := Vector3(_focus.x, GROUND_Y, _focus.y)
	var lift_offset := Vector3(0.0, 0.0, _lift)
	if _ortho:
		position = ground - _forward * _dist0 + lift_offset
		size = _base_size / _zoom
	else:
		position = ground - _forward * (_dist0 / _zoom) + lift_offset

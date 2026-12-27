extends Node

## Dueño único del flujo del juego. Ningún otro nodo cambia de escena:
## todos emiten señales y GameState decide.

enum State { MENU, LEVEL_SELECT, PLAYING, PAUSED, DEFEAT, VICTORY, META_SHOP }

signal state_changed(from: State, to: State)

## Transiciones esperadas. Solo avisa si es inválida; no bloquea el flujo.
const _VALID_TRANSITIONS: Dictionary = {
	State.MENU: [State.LEVEL_SELECT, State.PLAYING, State.META_SHOP],
	State.LEVEL_SELECT: [State.MENU, State.PLAYING, State.META_SHOP],
	State.PLAYING: [State.PAUSED, State.DEFEAT, State.VICTORY, State.MENU, State.LEVEL_SELECT],
	State.PAUSED: [State.PLAYING, State.MENU, State.LEVEL_SELECT],
	State.DEFEAT: [State.PLAYING, State.MENU, State.LEVEL_SELECT, State.META_SHOP],
	State.VICTORY: [State.PLAYING, State.MENU, State.LEVEL_SELECT, State.META_SHOP],
	State.META_SHOP: [State.MENU, State.LEVEL_SELECT, State.DEFEAT, State.VICTORY],
}

var current: State = State.MENU
var current_level_data: LevelData
var _level_node: Level = null
var _gems_awarded: bool = false
## Estado desde el que se abrió la tienda, para volver exactamente ahí.
var _meta_return_state: State = State.MENU


func _ready() -> void:
	# La navegación por mouse debe limpiar el foco también con el juego pausado.
	process_mode = Node.PROCESS_MODE_ALWAYS


## Si el mouse se mueve o se hace clic, soltá el foco de teclado/gamepad:
## así ningún botón queda con el borde de foco mientras se navega con mouse.
func _input(event: InputEvent) -> void:
	# En partida Espacio es el modificador de paneo: suelta el foco de
	# cualquier boton para que no se vuelva a activar con Espacio.
	var key := event as InputEventKey
	if (
		current == State.PLAYING
		and key != null
		and key.pressed
		and (key.keycode == KEY_SPACE or key.physical_keycode == KEY_SPACE)
	):
		get_viewport().gui_release_focus()
		return
	var mouse_active := false
	if event is InputEventMouseMotion:
		mouse_active = (event as InputEventMouseMotion).relative.length_squared() > 4.0
	elif event is InputEventMouseButton:
		mouse_active = (event as InputEventMouseButton).pressed
	if not mouse_active:
		return
	var focus_owner := get_viewport().gui_get_focus_owner()
	if focus_owner == null or focus_owner is LineEdit or focus_owner is TextEdit:
		return
	get_viewport().gui_release_focus()


func get_wave_manager() -> WaveManager:
	return _level_node.wave_manager if _level_node != null else null


func get_level() -> Level:
	return _level_node


func change_state(new_state: State) -> void:
	if new_state == current:
		return
	if not _VALID_TRANSITIONS.get(current, []).has(new_state):
		push_warning("GameState: transición inválida %s -> %s" % [
			State.keys()[current], State.keys()[new_state]
		])
	var from := current
	current = new_state
	match new_state:
		State.PLAYING:
			get_tree().paused = false
		State.PAUSED, State.DEFEAT, State.VICTORY:
			get_tree().paused = true
	state_changed.emit(from, new_state)
	EventBus.game_state_changed.emit(from, new_state)


func start_level(data: LevelData) -> void:
	if data == null or data.scene == null:
		push_warning("GameState.start_level: LevelData o escena vacíos")
		return

	current_level_data = data
	_gems_awarded = false
	_unload_level()

	if current != State.LEVEL_SELECT and current != State.PLAYING:
		change_state(State.LEVEL_SELECT)

	_level_node = data.scene.instantiate() as Level
	if _level_node == null:
		push_warning("GameState.start_level: la escena no tiene un nodo Level en la raíz")
		return
	_scene_root().add_child(_level_node)

	var base_health := data.base_health + MetaProgress.get_base_health_bonus()
	_level_node.health.set_max_health(float(base_health), false)
	_level_node.health.current = float(base_health)
	Wallet.reset_run_currency(data.starting_gold + MetaProgress.get_starting_gold_bonus())
	_level_node.wave_manager.setup(data, _level_node.enemy_path)
	# El nivel arranca en fase de preparación: el jugador inicia la oleada 1 cuando esté listo.

	_level_node.health.died.connect(_on_base_died)
	_level_node.wave_manager.all_waves_cleared.connect(_on_all_waves_cleared, CONNECT_ONE_SHOT)

	change_state(State.PLAYING)


func restart_level() -> void:
	if current_level_data == null:
		return
	start_level(current_level_data)


## Continúa la partida en modo infinito sin recargar el nivel ni perder torres.
func continue_endless() -> void:
	if current != State.VICTORY or _level_node == null:
		return
	var wave_manager := get_wave_manager()
	if wave_manager != null:
		wave_manager.enable_endless_mode()
	change_state(State.PLAYING)


func quit_to_menu() -> void:
	_unload_level()
	current_level_data = null
	TimeControl.set_paused(false)
	TimeControl.set_speed(1.0)
	change_state(State.MENU)


## Vuelve al selector de niveles. Si venís de una partida (pausa, derrota o
## victoria) libera el nivel y limpia pausa/velocidad antes de cambiar.
func go_to_level_select() -> void:
	if current in [State.PLAYING, State.PAUSED, State.DEFEAT, State.VICTORY]:
		_unload_level()
		current_level_data = null
	TimeControl.set_paused(false)
	TimeControl.set_speed(1.0)
	change_state(State.LEVEL_SELECT)


## Abre la tienda recordando de dónde vino (MENU, LEVEL_SELECT, DEFEAT o VICTORY).
func open_meta_shop() -> void:
	if current == State.META_SHOP:
		return
	match current:
		State.MENU, State.LEVEL_SELECT, State.DEFEAT, State.VICTORY:
			_meta_return_state = current
		_:
			_meta_return_state = State.MENU
	change_state(State.META_SHOP)


## Vuelve exactamente a la pantalla desde la que se abrió la tienda.
func close_meta_shop() -> void:
	if current != State.META_SHOP:
		return
	change_state(_meta_return_state)


func _scene_root() -> Node:
	return get_tree().current_scene if get_tree().current_scene != null else get_tree().root


func _unload_level() -> void:
	if _level_node == null:
		return
	# ⚠️ remove_child YA: si solo queue_free, por un frame hay dos niveles en el
	# árbol (dos cámaras activas, señales del viejo todavía responden).
	if _level_node.get_parent() != null:
		_level_node.get_parent().remove_child(_level_node)
	_level_node.queue_free()
	_level_node = null


func _on_base_died() -> void:
	_award_run_gems()
	change_state(State.DEFEAT)


func _on_all_waves_cleared() -> void:
	_award_run_gems()
	change_state(State.VICTORY)


## Las gemas de hitos y jefes ya se acreditan al vuelo; acá persistimos el guardado.
func _award_run_gems() -> void:
	if _gems_awarded or _level_node == null:
		return
	_gems_awarded = true
	MetaProgress.save_game()

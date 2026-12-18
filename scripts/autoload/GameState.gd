extends Node

## Dueño único del flujo del juego. Ningún otro nodo cambia de escena:
## todos emiten señales y GameState decide.

enum State { MENU, LEVEL_SELECT, PLAYING, PAUSED, DEFEAT, VICTORY, META_SHOP }

signal state_changed(from: State, to: State)

## Transiciones esperadas. Solo avisa si es inválida; no bloquea el flujo.
const _VALID_TRANSITIONS: Dictionary = {
	State.MENU: [State.LEVEL_SELECT],
	State.LEVEL_SELECT: [State.MENU, State.PLAYING],
	State.PLAYING: [State.PAUSED, State.DEFEAT, State.VICTORY],
	State.PAUSED: [State.PLAYING, State.MENU],
	State.DEFEAT: [State.META_SHOP, State.LEVEL_SELECT, State.PLAYING, State.MENU],
	State.VICTORY: [State.META_SHOP, State.LEVEL_SELECT, State.PLAYING, State.MENU],
	State.META_SHOP: [State.LEVEL_SELECT, State.MENU],
}

var current: State = State.MENU
var current_level_data: LevelData
var _level_node: Level = null
var _gems_awarded: bool = false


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

	_level_node.health.set_max_health(data.base_health, false)
	_level_node.health.current = data.base_health
	Wallet.reset_run_currency(data.starting_gold)
	_level_node.wave_manager.setup(data, _level_node.enemy_path)
	_level_node.wave_manager.start_next_wave()

	_level_node.health.died.connect(_on_base_died)
	_level_node.wave_manager.all_waves_cleared.connect(_on_all_waves_cleared, CONNECT_ONE_SHOT)

	change_state(State.PLAYING)


func restart_level() -> void:
	if current_level_data == null:
		return
	start_level(current_level_data)


func quit_to_menu() -> void:
	_unload_level()
	current_level_data = null
	get_tree().paused = false
	change_state(State.MENU)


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


## Las gems de las boss waves completadas se ganan aunque el run se pierda.
func _award_run_gems() -> void:
	if _gems_awarded or _level_node == null:
		return
	_gems_awarded = true
	var gems := _level_node.wave_manager.get_earned_gems()
	if gems > 0:
		Wallet.add(Wallet.GEMS, gems)

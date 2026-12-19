extends Node

## Pausa y velocidad de simulación. Son cosas DISTINTAS:
## - get_tree().paused congela _process / _physics_process
## - Engine.time_scale los sigue corriendo, más rápido
## Nunca uses time_scale = 0 para pausar.

signal speed_changed(value: float)

const SPEEDS: Array[float] = [1.0, 2.0, 3.0]

var _index: int = 0


func _ready() -> void:
	# Tiene que responder al Espacio también mientras el juego está pausado.
	process_mode = Node.PROCESS_MODE_ALWAYS


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_pause"):
		toggle_pause()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("cycle_speed"):
		cycle_speed()
		get_viewport().set_input_as_handled()


func get_speed() -> float:
	return SPEEDS[_index]


func cycle_speed() -> void:
	_index = (_index + 1) % SPEEDS.size()
	_apply_speed()


func set_speed(speed: float) -> void:
	var index := SPEEDS.find(speed)
	if index < 0:
		return
	_index = index
	_apply_speed()


func toggle_pause() -> void:
	match GameState.current:
		GameState.State.PLAYING:
			pause(true)
		GameState.State.PAUSED:
			pause(false)


## La pausa real la decide GameState (es el dueño del estado del run).
func pause(on: bool) -> void:
	if on:
		GameState.change_state(GameState.State.PAUSED)
	else:
		GameState.change_state(GameState.State.PLAYING)


## Fuerza la pausa del árbol sin pasar por GameState. Solo para limpiezas de
## flujo (volver al menú, cambiar de nivel): GameState sigue siendo el dueño.
func set_paused(on: bool) -> void:
	get_tree().paused = on


func _apply_speed() -> void:
	Engine.time_scale = SPEEDS[_index]
	speed_changed.emit(SPEEDS[_index])

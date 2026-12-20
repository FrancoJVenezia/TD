class_name WaveManager extends Node

signal wave_started(index: int)
signal wave_cleared(index: int)
signal all_waves_cleared()

const ENEMY_SCENE: PackedScene = preload("uid://dcrlrjiiupykg")
## Oro por segundo ahorrado cuando el jugador adelanta la espera entre oleadas.
const SKIP_GOLD_PER_SECOND: float = 2.0
## Bonus fijo de riesgo si el jugador adelanta la siguiente oleada mientras aún hay enemigos vivos.
const ACTIVE_SKIP_GOLD_BONUS: int = 15

var level_data: LevelData
var current_index: int = -1

var _path: Path3D
## Contador GLOBAL de enemigos vivos: puede haber dos oleadas a la vez.
var _alive_count: int = 0
var _spawn_finished: bool = true
## [{group: SpawnGroup, remaining: int, timer: float, delay_remaining: float}]
var _pending: Array = []
var _between_waves_timer: float = 0.0
var _waiting_next_wave: bool = false
var _all_cleared: bool = false
var _cleared_waves: Array[int] = []
var _run_gems_earned: int = 0


func setup(data: LevelData, path: Path3D) -> void:
	level_data = data
	_path = path
	EventBus.enemy_died.connect(_on_enemy_died)
	# ⚠️ También hay que restar cuando el enemigo LLEGA A LA BASE.
	EventBus.enemy_reached_base.connect(_on_enemy_reached_base)
	reset()


## ⚠️ Imprescindible para reiniciar el nivel (F3.4).
func reset() -> void:
	current_index = -1
	_alive_count = 0
	_spawn_finished = true
	_pending.clear()
	_between_waves_timer = 0.0
	_waiting_next_wave = false
	_all_cleared = false
	_cleared_waves.clear()
	_run_gems_earned = 0


## Total de gemas ya ganadas durante este run (hitos + jefes) para mostrar en resumen.
func get_earned_gems() -> int:
	return _run_gems_earned


func add_boss_gems(amount: int) -> void:
	_run_gems_earned += maxi(0, amount)


func is_prep_phase() -> bool:
	return current_index < 0 and not _all_cleared


func is_waiting_next_wave() -> bool:
	return _waiting_next_wave


func get_early_skip_gold() -> int:
	if _waiting_next_wave:
		return int(_between_waves_timer * SKIP_GOLD_PER_SECOND)
	if not is_prep_phase() and current_index < level_data.waves.size() - 1:
		return ACTIVE_SKIP_GOLD_BONUS
	return 0


func get_between_waves_time_left() -> float:
	return maxf(_between_waves_timer, 0.0)


func start_next_wave() -> void:
	if level_data == null or _all_cleared:
		return
	if current_index >= level_data.waves.size() - 1:
		return

	# Adelantar la espera o una oleada activa otorga oro extra (riesgo-recompensa).
	if _waiting_next_wave:
		var bonus := int(_between_waves_timer * SKIP_GOLD_PER_SECOND)
		if bonus > 0:
			Wallet.add(Wallet.GOLD, bonus)
		_waiting_next_wave = false
		_between_waves_timer = 0.0
	elif current_index >= 0:
		Wallet.add(Wallet.GOLD, ACTIVE_SKIP_GOLD_BONUS)

	current_index += 1
	var wave := level_data.waves[current_index]
	for group in wave.groups:
		if group == null or group.enemy_data == null:
			continue
		_pending.append({
			"group": group,
			"remaining": group.count,
			"timer": 0.0,
			"delay_remaining": group.delay,
		})
	_spawn_finished = _pending.is_empty()
	wave_started.emit(current_index)
	EventBus.wave_started.emit(current_index)


func _process(delta: float) -> void:
	if _waiting_next_wave:
		_between_waves_timer -= delta
		if _between_waves_timer > 0.0:
			return
		start_next_wave()

	_tick_spawns(delta)
	_check_cleared()


func _tick_spawns(delta: float) -> void:
	if _pending.is_empty():
		_spawn_finished = true
		return

	for entry in _pending:
		if entry["delay_remaining"] > 0.0:
			entry["delay_remaining"] -= delta
			continue
		if entry["remaining"] <= 0:
			continue
		entry["timer"] -= delta
		while entry["timer"] <= 0.0 and entry["remaining"] > 0:
			_spawn_enemy(entry["group"].enemy_data)
			entry["remaining"] -= 1
			entry["timer"] += maxf(entry["group"].interval, 0.01)

	_spawn_finished = true
	for entry in _pending:
		if entry["remaining"] > 0 or entry["delay_remaining"] > 0.0:
			_spawn_finished = false
			break


func _spawn_enemy(enemy_data: EnemyData) -> void:
	if _path == null:
		return
	var e := ENEMY_SCENE.instantiate() as Enemy
	_path.add_child(e)
	e.setup(enemy_data)
	e.progress = 0.0
	_alive_count += 1
	EventBus.enemy_spawned.emit(e)


func _check_cleared() -> void:
	if _all_cleared or _waiting_next_wave:
		return
	if not _spawn_finished:
		return
	if _alive_count > 0:
		return
	if current_index < 0:
		return

	_cleared_waves.append(current_index)
	var cleared_wave := level_data.waves[current_index]
	if cleared_wave != null and cleared_wave.gems_reward > 0:
		_run_gems_earned += cleared_wave.gems_reward
		Wallet.add(Wallet.GEMS, cleared_wave.gems_reward)
		MetaProgress.save_game()
	wave_cleared.emit(current_index)
	EventBus.wave_cleared.emit(current_index)

	if current_index >= level_data.waves.size() - 1:
		_all_cleared = true
		all_waves_cleared.emit()
		EventBus.all_waves_cleared.emit()
	else:
		_waiting_next_wave = true
		_between_waves_timer = level_data.time_between_waves


func _on_enemy_died(_enemy, _killer_tags: Array) -> void:
	_on_enemy_gone()


func _on_enemy_reached_base(_enemy) -> void:
	_on_enemy_gone()


func _on_enemy_gone() -> void:
	_alive_count = maxi(_alive_count - 1, 0)
	_check_cleared()

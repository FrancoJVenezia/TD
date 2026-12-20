class_name WaveManager extends Node

signal wave_started(index: int)
signal wave_cleared(index: int)
signal all_waves_cleared()

const ENEMY_SCENE: PackedScene = preload("uid://dcrlrjiiupykg")
## Oro por segundo ahorrado cuando el jugador adelanta la espera entre oleadas.
const SKIP_GOLD_PER_SECOND: float = 2.0
## Bonus fijo de riesgo si el jugador adelanta la siguiente oleada mientras aún hay enemigos vivos.
const ACTIVE_SKIP_GOLD_BONUS: int = 15
## Modo infinito: HP × 1.14 por oleada, velocidad suave con techo y gemas cada 5.
const ENDLESS_HP_GROWTH: float = 1.14
const ENDLESS_SPEED_GROWTH: float = 0.02
const ENDLESS_SPEED_CAP: float = 1.45
const ENDLESS_GEM_BASE: int = 2
## Debilidad rotativa del infinito: alterna estos tags por oleada.
const ENDLESS_ROTATING_TAGS := ["basic", "explosive"]

## Rasgos de oleada por múltiplos (picos de tensión).
const TRAIT_BOSS_ASSAULT: StringName = &"boss_assault"
const TRAIT_SWIFT: StringName = &"swift"
const TRAIT_IRONCLAD: StringName = &"ironclad"

var level_data: LevelData
var current_index: int = -1
## Cantidad de oleadas procedurales ya generadas en el infinito (1 = W31).
var endless_index: int = 0

var _path: Path3D
## Contador GLOBAL de enemigos vivos: puede haber dos oleadas a la vez.
var _alive_count: int = 0
var _spawn_finished: bool = true
## [{group, remaining, timer, delay_remaining, wave_number, endless...}]
var _pending: Array = []
var _between_waves_timer: float = 0.0
var _waiting_next_wave: bool = false
var _all_cleared: bool = false
var _cleared_waves: Array[int] = []
var _run_gems_earned: int = 0
## Copia de trabajo de las oleadas: el infinito agrega procedurales al final.
var _runtime_waves: Array[WaveData] = []
var _endless_mode: bool = false
var _endless_health_mult: float = 1.0
var _endless_speed_mult: float = 1.0
## Pool de enemigos del nivel, para armar oleadas infinitas.
var _endless_pool: Array[EnemyData] = []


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
	endless_index = 0
	_alive_count = 0
	_spawn_finished = true
	_pending.clear()
	_between_waves_timer = 0.0
	_waiting_next_wave = false
	_all_cleared = false
	_cleared_waves.clear()
	_run_gems_earned = 0
	_endless_mode = false
	_endless_health_mult = 1.0
	_endless_speed_mult = 1.0
	_runtime_waves.clear()
	_endless_pool.clear()
	if level_data != null:
		_runtime_waves.assign(level_data.waves)
		_build_endless_pool()


## Total de gemas ya ganadas durante este run (hitos + jefes) para mostrar en resumen.
func get_earned_gems() -> int:
	return _run_gems_earned


func add_boss_gems(amount: int) -> void:
	_run_gems_earned += maxi(0, amount)


## Oleadas totales del nivel; en infinito el contador no tiene techo.
func get_wave_count() -> int:
	return _runtime_waves.size()


func is_prep_phase() -> bool:
	return current_index < 0 and not _all_cleared


func is_waiting_next_wave() -> bool:
	return _waiting_next_wave


func is_endless_mode() -> bool:
	return _endless_mode


func get_early_skip_gold() -> int:
	if _waiting_next_wave:
		return int(_between_waves_timer * SKIP_GOLD_PER_SECOND)
	if not is_prep_phase() and (_endless_mode or current_index < level_data.waves.size() - 1):
		return ACTIVE_SKIP_GOLD_BONUS
	return 0


func get_between_waves_time_left() -> float:
	return maxf(_between_waves_timer, 0.0)


func start_next_wave() -> void:
	if level_data == null or (_all_cleared and not _endless_mode):
		return
	if not _endless_mode and current_index >= level_data.waves.size() - 1:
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
	if _endless_mode and current_index >= _runtime_waves.size():
		_runtime_waves.append(_make_endless_wave())
	var wave := _runtime_waves[current_index]
	if wave == null:
		return
	var wave_number := current_index + 1
	for group in wave.groups:
		if group == null or group.enemy_data == null:
			continue
		_pending.append({
			"group": group,
			"remaining": group.count,
			"timer": 0.0,
			"delay_remaining": group.delay,
			"wave_number": wave_number,
			"endless": _endless_mode,
			"endless_hp": _endless_health_mult,
			"endless_speed": _endless_speed_mult,
			"rotating_tag": _endless_rotating_tag(),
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
			_spawn_enemy(entry)
			entry["remaining"] -= 1
			entry["timer"] += maxf(entry["group"].interval, 0.01)

	_spawn_finished = true
	for entry in _pending:
		if entry["remaining"] > 0 or entry["delay_remaining"] > 0.0:
			_spawn_finished = false
			break


func _spawn_enemy(entry: Dictionary) -> void:
	if _path == null:
		return
	var group: SpawnGroup = entry["group"]
	if group == null or group.enemy_data == null:
		return
	var e := ENEMY_SCENE.instantiate() as Enemy
	_path.add_child(e)
	e.setup(group.enemy_data)
	if bool(entry["endless"]):
		e.apply_endless_scaling(float(entry["endless_hp"]), float(entry["endless_speed"]))
		e.add_weak_tag(String(entry["rotating_tag"]))
	e.apply_wave_trait(get_wave_trait(int(entry["wave_number"])))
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
	var cleared_wave: WaveData = null
	if current_index < _runtime_waves.size():
		cleared_wave = _runtime_waves[current_index]
	if cleared_wave != null and cleared_wave.gems_reward > 0:
		_award_gems(cleared_wave.gems_reward)
	wave_cleared.emit(current_index)
	EventBus.wave_cleared.emit(current_index)

	if _endless_mode:
		# Hito de gemas cada 5 oleadas infinitas completadas.
		var endless_ordinal := current_index + 1 - level_data.waves.size()
		if endless_ordinal > 0 and endless_ordinal % 5 == 0:
			_award_gems(ENDLESS_GEM_BASE + floori(endless_ordinal / 10.0))
		_waiting_next_wave = true
		_between_waves_timer = level_data.time_between_waves
		return

	if current_index >= level_data.waves.size() - 1:
		_all_cleared = true
		all_waves_cleared.emit()
		EventBus.all_waves_cleared.emit()
	else:
		_waiting_next_wave = true
		_between_waves_timer = level_data.time_between_waves


# --- Modo infinito ---

## Se llama desde GameState.continue_endless(): mismas torres y base, oleadas
## procedurales ad infinitum a partir de la última del nivel.
func enable_endless_mode() -> void:
	if _endless_mode or level_data == null:
		return
	_endless_mode = true
	_all_cleared = false
	_waiting_next_wave = true
	_between_waves_timer = maxf(level_data.time_between_waves * 0.5, 4.0)


## Oleada procedural: HP exponencial, cantidad progresiva, jefe cada 5 y
## enjambre cada 3, respetando los picos y mesetas de los múltiplos.
func _make_endless_wave() -> WaveData:
	endless_index += 1
	_endless_health_mult = pow(ENDLESS_HP_GROWTH, endless_index)
	_endless_speed_mult = minf(1.0 + ENDLESS_SPEED_GROWTH * endless_index, ENDLESS_SPEED_CAP)

	var wave := WaveData.new()
	wave.is_boss_wave = endless_index % 5 == 0
	if _endless_pool.is_empty():
		return wave

	var base_count := mini(8 + int(endless_index * 1.5), 30)
	if endless_index % 3 == 0:
		# Enjambre: muchos enemigos rápidos del pool.
		var swarm := _endless_pool[endless_index % _endless_pool.size()]
		wave.groups.append(_make_group(swarm, base_count))
	else:
		var main := _endless_pool[endless_index % _endless_pool.size()]
		wave.groups.append(_make_group(main, maxi(4, floori(base_count / 2.0))))
		var secondary := _endless_pool[(endless_index + 3) % _endless_pool.size()]
		if secondary != main:
			wave.groups.append(_make_group(secondary, maxi(3, floori(base_count / 3.0)), 2.5))
	if wave.is_boss_wave:
		var boss_data := _pick_endless_boss()
		if boss_data != null:
			wave.groups.append(_make_group(boss_data, 1 + floori(endless_index / 10.0), 4.0))
	return wave


func _make_group(enemy_data: EnemyData, count: int, delay: float = 0.0) -> SpawnGroup:
	var group := SpawnGroup.new()
	group.enemy_data = enemy_data
	group.count = maxi(1, count)
	group.interval = maxf(0.28, 0.9 - endless_index * 0.01)
	group.delay = delay
	return group


## Alterna la debilidad del infinito para forzar variedad de torres.
func _endless_rotating_tag() -> String:
	return String(ENDLESS_ROTATING_TAGS[endless_index % ENDLESS_ROTATING_TAGS.size()])


func _pick_endless_boss() -> EnemyData:
	var bosses: Array[EnemyData] = []
	for enemy_data in _endless_pool:
		if enemy_data.tags.has("boss"):
			bosses.append(enemy_data)
	if bosses.is_empty():
		return null
	return bosses[endless_index % bosses.size()]


func _build_endless_pool() -> void:
	for wave in level_data.waves:
		if wave == null:
			continue
		for group in wave.groups:
			if group != null and group.enemy_data != null \
				and not _endless_pool.has(group.enemy_data):
				_endless_pool.append(group.enemy_data)


# --- Rasgos por múltiplos de oleada ---

## Rasgo de la oleada: 10 = Asalto del Jefe, 7 = Veloz, 5 = Acorazado.
func get_wave_trait(wave_number: int) -> StringName:
	if wave_number <= 0:
		return &""
	if wave_number % 10 == 0:
		return TRAIT_BOSS_ASSAULT
	if wave_number % 7 == 0:
		return TRAIT_SWIFT
	if wave_number % 5 == 0:
		return TRAIT_IRONCLAD
	return &""


## Texto corto del rasgo para el preview del HUD.
func get_wave_trait_label(wave_number: int) -> String:
	match get_wave_trait(wave_number):
		TRAIT_BOSS_ASSAULT:
			return "Asalto del Jefe: +15% HP"
		TRAIT_SWIFT:
			return "Veloz · Antiespacial: +20% vel."
		TRAIT_IRONCLAD:
			return "Acorazado: +3 armadura"
		_:
			return ""


func _award_gems(amount: int) -> void:
	if amount <= 0:
		return
	_run_gems_earned += amount
	Wallet.add(Wallet.GEMS, amount)
	MetaProgress.save_game()


func _on_enemy_died(_enemy, _killer_tags: Array) -> void:
	_on_enemy_gone()


func _on_enemy_reached_base(_enemy) -> void:
	_on_enemy_gone()


func _on_enemy_gone() -> void:
	_alive_count = maxi(_alive_count - 1, 0)
	_check_cleared()

class_name Level extends Node3D

const CombatVfx := preload("res://scripts/core/combat_vfx.gd")
## Keystone Last Stand: zona final del camino que se despeja al activarse.
const LAST_STAND_ZONE: float = 8.0
## Cuánto se empuja hacia atrás a esos enemigos (para sacarlos de la zona).
const LAST_STAND_PUSH: float = 12.0

@onready var enemy_path: Path3D = $EnemyPath
@onready var base: Node3D = $Base
@onready var build_slots: Node3D = $BuildSlots
@onready var health: Health = $Base/Health
@onready var wave_manager: WaveManager = $WaveManager
@onready var test_ui: CanvasLayer = $TestUI

## Keystone Last Stand: una sola vez por partida (el Level se recrea por run).
var _last_stand_used: bool = false


# El Level no se inicializa solo: GameState lo instancia, resetea el oro y
# arranca las oleadas. Acá solo se conectan las señales propias del nivel.
func _ready() -> void:
	EventBus.enemy_reached_base.connect(on_enemy_reached_base)
	EventBus.enemy_died.connect(_on_enemy_died)
	GameState.state_changed.connect(_on_game_state_changed)
	wave_manager.wave_cleared.connect(_on_wave_cleared)
	_update_test_ui(GameState.current)


func get_spawn_position() -> Vector3:
	return enemy_path.to_global(enemy_path.curve.get_point_position(0))


func get_build_slots() -> Array:
	return build_slots.get_children()


func get_base() -> Node3D:
	return base


func on_enemy_reached_base(enemy: Enemy) -> void:
	var dmg := DamageInfo.new()
	dmg.amount = enemy.data.damage_to_base
	# Last Stand intercepta ANTES de que el daño mate a la base.
	if _try_last_stand(dmg.amount):
		return
	health.take_damage(dmg)
	EventBus.base_damaged.emit(health.current, health.max_health)


## Keystone Last Stand: la primera vez que un golpe sería letal, la base queda
## en 1 de vida y despeja la recta final del camino. Devuelve true si interceptó.
func _try_last_stand(incoming: float) -> bool:
	if _last_stand_used or not MetaProgress.has_effect(&"last_stand"):
		return false
	# Mismo cálculo que Health.take_damage: si no iba a matar, no se consume.
	var effective := maxf(1.0, incoming - health.armor)
	if health.current - effective > 0.0:
		return false
	_last_stand_used = true
	var previous := health.current
	health.current = 1.0
	# La HUD escucha `damaged`: avisa el golpe dejando la vida en 1.
	health.damaged.emit(previous - health.current, health.current)
	EventBus.base_damaged.emit(health.current, health.max_health)
	_push_enemies_from_base()
	CombatVfx.spawn_pulse(
		base, base.global_position, LAST_STAND_ZONE, CombatVfx.COLOR_FROST, 0.6
	)
	print("Last Stand: la base sobrevive con 1 de vida; enemigos finales empujados.")
	return true


## Empuja hacia atrás a los enemigos que están a menos de LAST_STAND_ZONE del final.
func _push_enemies_from_base() -> void:
	var curve_length := enemy_path.curve.get_baked_length()
	if curve_length <= 0.0:
		return
	for node in get_tree().get_nodes_in_group(&"enemies"):
		var enemy := node as Enemy
		if enemy == null or not is_instance_valid(enemy):
			continue
		# Distancia restante al final del camino = largo × (1 - ratio recorrido).
		if curve_length * (1.0 - enemy.progress_ratio) > LAST_STAND_ZONE:
			continue
		enemy.progress = maxf(enemy.progress - LAST_STAND_PUSH, 0.0)


## Interés por oleada y regeneración de base cada 5 oleadas (Árbol de Habilidades).
func _on_wave_cleared(index: int) -> void:
	var rate := MetaProgress.get_wave_interest_rate()
	if rate > 0.0:
		var interest := int(floor(Wallet.get_balance(Wallet.GOLD) * rate))
		Wallet.add(Wallet.GOLD, interest)
	var regen := MetaProgress.get_base_regen_per_5_waves()
	var wave_number := index + 1
	if regen > 0 and wave_number % 5 == 0 and health.current < health.max_health:
		# Health.heal clampea al máximo y emite `healed` (la HUD se refresca).
		health.heal(float(regen))


func _on_enemy_died(enemy: Enemy, _killer_tags: Array) -> void:
	Wallet.add(Wallet.GOLD, enemy.get_gold_reward())
	if enemy.data.gems_reward > 0:
		Wallet.add(Wallet.GEMS, enemy.data.gems_reward)
		wave_manager.add_boss_gems(enemy.data.gems_reward)
		MetaProgress.save_game()


# La UI de construcción/torre solo se muestra en partida.
func _on_game_state_changed(_from: int, to: int) -> void:
	_update_test_ui(to)


func _update_test_ui(state: int) -> void:
	test_ui.visible = state == GameState.State.PLAYING

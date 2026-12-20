class_name Level extends Node3D

@onready var enemy_path: Path3D = $EnemyPath
@onready var base: Node3D = $Base
@onready var build_slots: Node3D = $BuildSlots
@onready var health: Health = $Base/Health
@onready var wave_manager: WaveManager = $WaveManager
@onready var test_ui: CanvasLayer = $TestUI


# El Level no se inicializa solo: GameState lo instancia, resetea el oro y
# arranca las oleadas. Acá solo se conectan las señales propias del nivel.
func _ready() -> void:
	EventBus.enemy_reached_base.connect(on_enemy_reached_base)
	EventBus.enemy_died.connect(_on_enemy_died)
	GameState.state_changed.connect(_on_game_state_changed)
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
	health.take_damage(dmg)
	EventBus.base_damaged.emit(health.current, health.max_health)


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

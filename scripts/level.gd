class_name Level extends Node3D


const LEVEL_DATA_PATH: String = "res://data/levels/level_01.tres"

@onready var tower: Tower = $Tower

@onready var enemy_path: Path3D = $EnemyPath
@onready var base: Node3D = $Base
@onready var build_slots: Node3D = $BuildSlots
@onready var health: Health = $Base/Health
@onready var wave_manager: WaveManager = $WaveManager

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	var level_data: LevelData = load(LEVEL_DATA_PATH)
	Wallet.reset_run_currency(level_data.starting_gold)
	EventBus.enemy_reached_base.connect(on_enemy_reached_base)
	EventBus.enemy_died.connect(_on_enemy_died)
	tower.setup(load("res://data/towers/arrow_tower.tres"))
	wave_manager.setup(level_data, enemy_path)
	wave_manager.start_next_wave()
	print('Vida actual: ', health.current)


func get_spawn_position() -> Vector3:
	return enemy_path.to_global(enemy_path.curve.get_point_position(0))

func get_build_slots() -> Array:
	return build_slots.get_children()

func get_base() -> Node3D:
	return base


func on_enemy_reached_base(enemy: Enemy):
	var dmg = DamageInfo.new()
	dmg.amount = enemy.data.damage_to_base
	health.take_damage(dmg)
	print('llego :', enemy)
	print('el daño que se hace es: ', dmg.amount)
	print('la vida actual es: ', health.current)


func _on_enemy_died(enemy: Enemy, _killer_tags: Array) -> void:
	Wallet.add(Wallet.GOLD, enemy.get_gold_reward())
	if enemy.data.gems_reward > 0:
		Wallet.add(Wallet.GEMS, enemy.data.gems_reward)

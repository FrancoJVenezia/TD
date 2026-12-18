class_name Enemy extends PathFollow3D

var data: EnemyData
var stats := StatBlock.new()
@onready var health: Health = $Health

func setup(enemy_data: EnemyData) -> void:
	data = enemy_data
	stats.set_base(StatId.MOVE_SPEED, data.move_speed)
	stats.set_base(StatId.GOLD_REWARD, float(data.gold_reward))
	health.armor = data.armor
	health.set_max_health(data.max_health, false)
	health.died.connect(_on_died)
	if data.model_scene != null:
		var m := data.model_scene.instantiate()
		$Model.add_child(m)

func _physics_process(delta: float) -> void:
	stats.tick(delta)
	progress += stats.get_stat(StatId.MOVE_SPEED) * delta
	if progress_ratio >= 1.0:
		_reach_base()

func get_gold_reward() -> int:
	return int(stats.get_stat(StatId.GOLD_REWARD))

func _reach_base() -> void:
	EventBus.enemy_reached_base.emit(self)
	queue_free()

func _on_died() -> void:
	EventBus.enemy_died.emit(self, [])
	queue_free()

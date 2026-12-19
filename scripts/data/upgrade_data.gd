class_name UpgradeData extends Resource

## Mejora permanente comprada con gems entre runs.

enum Target { TOWER, ENEMY, BASE }

@export var id: StringName = &"upgrade"
@export var display_name: String = "Mejora"
@export_multiline var description: String = ""
@export var target: Target = Target.TOWER
## Vacío = aplica a todas las torres o enemigos.
@export var target_tags: Array[String] = []
@export var stat: int = StatId.DAMAGE
@export var mode: Modifier.Mode = Modifier.Mode.PCT_ADD
@export var value_per_level: float = 0.08
@export var max_level: int = 5
@export var base_cost: int = 3
@export var cost_growth: float = 1.6


func get_cost(level: int) -> int:
	return int(round(base_cost * pow(cost_growth, level)))


## Contrato #3: sin target_tags aplica a todo; con target_tags exige TODOS.
func matches_tags(entity_tags: Array[String]) -> bool:
	if target_tags.is_empty():
		return true
	for tag in target_tags:
		if not entity_tags.has(tag):
			return false
	return true


## Texto corto del efecto acumulado al nivel dado (lo muestra la pantalla de mejoras).
func get_current_bonus_text(level: int) -> String:
	if level <= 0:
		return "Sin bonus"
	var amount := value_per_level * level
	var stat_name := _stat_display_name()
	match mode:
		Modifier.Mode.FLAT:
			return "+%s %s" % [_format_amount(amount), stat_name]
		Modifier.Mode.PCT_ADD:
			return "+%d%% %s" % [int(round(amount * 100.0)), stat_name]
		Modifier.Mode.PCT_MULT:
			return "x%.2f %s" % [1.0 + amount, stat_name]
	return ""


func _stat_display_name() -> String:
	match stat:
		StatId.DAMAGE:
			return "de daño"
		StatId.FIRE_RATE:
			return "de cadencia"
		StatId.RANGE:
			return "de rango"
		StatId.PROJECTILE_SPEED:
			return "de velocidad de proyectil"
		StatId.MOVE_SPEED:
			return "de velocidad"
		StatId.MAX_HP:
			return "de vida"
		StatId.ARMOR:
			return "de armadura"
		StatId.GOLD_REWARD:
			return "de oro"
	return ""


func _format_amount(amount: float) -> String:
	if is_equal_approx(amount, roundf(amount)):
		return str(int(amount))
	return "%.1f" % amount

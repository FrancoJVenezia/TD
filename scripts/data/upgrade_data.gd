class_name UpgradeData extends Resource

## Mejora permanente comprada con gems entre runs.
## Además de una mejora simple de stat, puede ser un nodo del Árbol de Habilidades
## (rama, tier, prerrequisitos y un efecto mecánico especial vía effect_key).

enum Target { TOWER, ENEMY, BASE }
enum NodeKind { CONNECTOR, NOTABLE, KEYSTONE, TOWER_UNLOCK }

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
## Costo exacto de cada nivel (por índice). Si está vacío se usa la fórmula geométrica.
@export var level_costs: Array[int] = []

## Rama del árbol: economia, arsenal, elementos o fortaleza.
@export var branch: StringName = &"arsenal"
## 1 = Conector, 2 = Notable, 3 = Keystone.
@export var tier: int = 1
@export var node_kind: NodeKind = NodeKind.CONNECTOR
## IDs de nodos que deben tener al menos nivel 1 para desbloquear este.
@export var prerequisites: Array[StringName] = []
## Puntos invertidos en la rama necesarios para desbloquear este nodo.
@export var required_branch_points: int = 0
## Efecto mecánico especial (keystones y efectos que no son un stat simple).
@export var effect_key: StringName = &""
## Posición dentro de la rama: fila = tier - 1, columna = sub-carril (0 o 1).
@export var grid_row: int = 0
@export var grid_col: int = 0
## Si no es null, este nodo representa el desbloqueo de una torre en el árbol.
@export var unlocks_tower: TowerData
## Coordenadas en el lienzo unificado del árbol.
@export var tree_pos: Vector2 = Vector2.ZERO
## Sector del lienzo: general, tiradores, artilleria, elemental o tactico.
@export var sector: StringName = &"general"
@export var icon: Texture2D


func get_cost(level: int) -> int:
	if not level_costs.is_empty():
		return level_costs[clampi(level, 0, level_costs.size() - 1)]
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
	if effect_key != &"":
		return _effect_bonus_text(level)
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


func _effect_bonus_text(level: int) -> String:
	var amount := value_per_level * level
	var pct := int(round(amount * 100.0))
	match effect_key:
		&"starting_gold":
			return "+%d de oro inicial" % int(round(amount))
		&"wave_interest":
			return "+%d%% de interés" % pct
		&"slow_duration":
			return "+%d%% de duración de ralentización" % pct
		&"slowed_bonus_damage":
			return "+%d%% de daño a ralentizados" % pct
		&"splash_radius":
			return "+%d%% de radio de explosión" % pct
		&"double_shot":
			return "%d%% de doble disparo" % pct
		&"sell_refund_bonus":
			return "+%d%% de reembolso" % pct
		&"base_regen_waves":
			return "+%d vida cada 5 oleadas" % int(round(amount))
		&"first_tower_free":
			return "Primera torre gratis"
		&"shatter_on_death":
			return "Explosión al morir (35% de vida máxima)"
		&"last_stand":
			return "Sobrevive una vez con 1 vida"
		&"crit_chance":
			return "%d%% de golpe crítico (x1.75)" % pct
		&"build_discount":
			return "-%d%% costo de torres" % pct
		&"tesla_extra_chain":
			return "+%d salto(s) de rayo" % int(round(amount))
		&"ballista_extra_pierce":
			return "+%d perforación" % int(round(amount))
		&"mine_extra_gold":
			return "+%d%% oro por oleada (Mina)" % pct
	return "Efecto especial"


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

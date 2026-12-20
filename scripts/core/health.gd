class_name Health extends Node

signal damaged(amount: float, current: float)
signal healed(amount: float, current: float)
signal died()

@export var max_health: float = 100.0
@export var armor: float = 0.0 
var current: float

func _ready() -> void:
	current = max_health

# Devuelve el daño realmente aplicado. Un golpe con amount <= 0 (ej. pulso de
# hielo) no toca la vida ni emite señales: solo sirve para aplicar efectos.
func take_damage(info: DamageInfo) -> float:
	if info == null or current <= 0.0 or info.amount <= 0.0:
		return 0.0
	# La perforación ignora un porcentaje de la armadura (Balista Perforante).
	var effective_armor := armor * (1.0 - clampf(info.armor_pierce, 0.0, 1.0))
	var amount := maxf(1.0, info.amount - effective_armor)
	var dealt := minf(amount, current)
	current -= dealt
	damaged.emit(dealt, current)
	
	if current <= 0.0: 
		died.emit()
	return dealt

func heal(amount: float) -> void:
	if current <= 0:
		return
	
	current = min(max_health, current + amount)
	healed.emit(amount, current)

# Inicializa vida y máximo a la vez (setup de enemigos: current = max real).
func init_health(max_hp: float) -> void:
	max_health = max_hp
	current = max_hp

func set_max_health(new_value: float, keep_ratio: bool = true) -> void:
	if keep_ratio and max_health > 0.0:
		var health_ratio = current / max_health
		
		max_health = new_value
		current = new_value * health_ratio
	else:
		max_health = new_value

func is_alive() -> bool:
	return current > 0.0

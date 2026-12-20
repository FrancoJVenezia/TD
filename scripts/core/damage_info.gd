class_name DamageInfo extends RefCounted

var amount: float = 0.0
var splash_radius: float = 0.0
var source_tags: Array[String] = []
var effects: Array[Modifier] = []
# Mecánicas especiales que viajan con el golpe.
var pierce: int = 0
var armor_pierce: float = 0.0
var chain_count: int = 0
var chain_radius: float = 3.5
var chain_falloff: float = 0.85
var dot_dps: float = 0.0
var dot_duration: float = 0.0
var armor_shred: float = 0.0
var armor_shred_duration: float = 0.0
var pull_distance: float = 0.0

func has_effect_on(stat_id: int) -> bool:
	for effect in effects:
		if effect != null and effect.stat == stat_id:
			return true
	return false

## Copia del golpe con el daño escalado (usada por la cadena eléctrica).
func copy_with_multiplier(mult: float) -> DamageInfo:
	var copy := DamageInfo.new()
	copy.amount = amount * mult
	copy.splash_radius = splash_radius
	copy.source_tags = source_tags
	copy.effects = effects
	copy.pierce = pierce
	copy.armor_pierce = armor_pierce
	copy.chain_count = chain_count
	copy.chain_radius = chain_radius
	copy.chain_falloff = chain_falloff
	copy.dot_dps = dot_dps
	copy.dot_duration = dot_duration
	copy.armor_shred = armor_shred
	copy.armor_shred_duration = armor_shred_duration
	copy.pull_distance = pull_distance
	return copy

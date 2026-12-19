class_name DamageInfo extends RefCounted

var amount: float = 0.0
var splash_radius: float = 0.0
var source_tags: Array[String] = []
var effects: Array[Modifier] = []

func has_effect_on(stat_id: int) -> bool:
	for effect in effects:
		if effect != null and effect.stat == stat_id:
			return true
	return false

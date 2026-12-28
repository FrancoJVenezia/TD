class_name Enemy extends PathFollow3D

const CombatVfx := preload("res://scripts/core/combat_vfx.gd")
const ENEMY_GROUP: StringName = &"enemies"
## Rasgos de oleada (mismos StringName que WaveManager).
const TRAIT_BOSS_ASSAULT: StringName = &"boss_assault"
const TRAIT_SWIFT: StringName = &"swift"
const TRAIT_IRONCLAD: StringName = &"ironclad"
const TRAIT_SOURCE: StringName = &"wave_trait"
## Keystone "explosión al morir": radio y % de vida máxima como daño en área.
const SHATTER_RADIUS: float = 2.6
const SHATTER_DAMAGE_RATIO: float = 0.35
const DOT_TICK_INTERVAL: float = 0.5
## Inmunidad al tirón gravitatorio: evita trancar jefes para siempre.
const PULL_IMMUNITY: float = 2.5

var data: EnemyData
var stats := StatBlock.new()
@onready var health: Health = $Health
@onready var _model: Node3D = $Model

var _frosted: bool = false
## Anillo giratorio violeta mientras el Vórtice ralentiza al enemigo.
var _gravity_ring: MeshInstance3D
var _gravity_ring_base_y: float = 0.85
var _gravity_ring_time: float = 0.0
## Evita recompensar o dañar la base dos veces si muerte y llegada coinciden.
var _is_dead: bool = false
## Tags temporales de oleada (rasgos/infinito): nunca mutan el EnemyData compartido.
var _temp_weak_tags: Array[String] = []
var _temp_resist_tags: Array[String] = []
## Corrosión activa: cada entrada es {dps, remaining}.
var _dots: Array[Dictionary] = []
var _dot_elapsed: float = 0.0
var _armor_shred_active: float = 0.0
var _armor_shred_remaining: float = 0.0
var _pull_immunity: float = 0.0
var _hp_bar: MeshInstance3D
var _hp_bar_mat: ShaderMaterial
## Materiales de ralentización compartidos: no tocan los materiales originales del .glb.
static var _frost_overlay: StandardMaterial3D
static var _gravity_overlay: StandardMaterial3D
static var _mixed_overlay: StandardMaterial3D
static var _hp_bar_shader: Shader
static var _hp_bar_mesh: QuadMesh

func _ready() -> void:
	add_to_group(ENEMY_GROUP)
	stats.stat_changed.connect(_on_stat_changed)

func setup(enemy_data: EnemyData) -> void:
	data = enemy_data
	stats.set_base(StatId.MOVE_SPEED, data.move_speed)
	stats.set_base(StatId.GOLD_REWARD, float(data.gold_reward))
	MetaProgress.apply_to_stats(stats, data.tags, UpgradeData.Target.ENEMY)
	health.armor = data.armor
	# Health._ready() ya corrió con el default: acá fijamos current = max real.
	health.init_health(data.max_health)
	health.damaged.connect(_on_damaged)
	health.died.connect(_on_died)
	if data.model_scene != null:
		var model_root := data.model_scene.instantiate() as Node3D
		if model_root != null:
			_model.add_child(model_root)
			if data.tint_color != Color.WHITE:
				_apply_tint(data.tint_color)
	# La escala va solo al modelo visual: las shapes de Jolt no deben escalarse.
	_model.scale = Vector3.ONE * data.scale_multiplier
	if not is_boss():
		_create_health_bar()


func _apply_tint(tint: Color) -> void:
	for child in _model.find_children("*", "MeshInstance3D", true, false):
		var mi := child as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		for surf in mi.mesh.get_surface_count():
			var base_mat := mi.get_active_material(surf)
			if base_mat is StandardMaterial3D:
				var dup := (base_mat as StandardMaterial3D).duplicate() as StandardMaterial3D
				dup.albedo_color = dup.albedo_color * tint
				mi.set_surface_override_material(surf, dup)


## Un enemigo es boss si su EnemyData está marcado con el tag "boss".
func is_boss() -> bool:
	return data != null and data.tags.has("boss")


## Rasgo de oleada (múltiplos de 5/7/10): stats y tags temporales.
func apply_wave_trait(trait_id: StringName) -> void:
	match trait_id:
		TRAIT_BOSS_ASSAULT:
			# +15 % HP y resistencia adicional al daño físico.
			_scale_max_health(1.15)
			_temp_resist_tags.append("physical")
		TRAIT_SWIFT:
			stats.add_modifier(Modifier.new(
				StatId.MOVE_SPEED, Modifier.Mode.PCT_ADD, 0.20, TRAIT_SOURCE
			))
			_temp_resist_tags.append("explosive")
			_temp_weak_tags.append("basic")
		TRAIT_IRONCLAD:
			health.armor += 3.0
			_temp_resist_tags.append("basic")
			_temp_weak_tags.append("explosive")


## Escala del modo infinito: HP multiplicado y velocidad con techo.
func apply_endless_scaling(health_mult: float, speed_mult: float) -> void:
	_scale_max_health(health_mult)
	if speed_mult > 1.0:
		stats.add_modifier(Modifier.new(
			StatId.MOVE_SPEED, Modifier.Mode.PCT_ADD, speed_mult - 1.0, &"endless_speed"
		))


## Debilidad rotativa del infinito, sin tocar los tags del .tres.
func add_weak_tag(tag: String) -> void:
	if not _temp_weak_tags.has(tag):
		_temp_weak_tags.append(tag)


func _scale_max_health(mult: float) -> void:
	if health == null or mult <= 1.0:
		return
	# Se llama al spawnear: reinicializa vida máxima y actual.
	health.init_health(health.max_health * mult)


func _has_weakness(tag: String) -> bool:
	return (data != null and data.weak_tags.has(tag)) or _temp_weak_tags.has(tag)


func _has_resistance(tag: String) -> bool:
	return (data != null and data.resist_tags.has(tag)) or _temp_resist_tags.has(tag)

func _physics_process(delta: float) -> void:
	if _is_dead or not is_instance_valid(health) or not health.is_alive():
		return
	_tick_dots(delta)
	_tick_armor_shred(delta)
	_pull_immunity = maxf(0.0, _pull_immunity - delta)
	stats.tick(delta)
	progress += stats.get_stat(StatId.MOVE_SPEED) * delta
	if progress_ratio >= 1.0:
		_reach_base()

func get_gold_reward() -> int:
	return int(stats.get_stat(StatId.GOLD_REWARD))

## Aplica un golpe completo: daño (si hay) con efectividad elemental + número flotante + efectos.
func apply_damage(info: DamageInfo) -> void:
	if info == null or _is_dead:
		return
	var applied := info
	var eff: int = CombatVfx.Effectiveness.NORMAL
	if info.amount > 0.0 and is_instance_valid(health):
		var mult := 1.0
		for tag in info.source_tags:
			if _has_weakness(tag):
				mult = 1.5
				eff = CombatVfx.Effectiveness.STRONG
				break
		if eff == CombatVfx.Effectiveness.NORMAL:
			for tag in info.source_tags:
				if _has_resistance(tag):
					mult = 0.65
					eff = CombatVfx.Effectiveness.RESIST
					break
		# Árbol de Habilidades: más daño contra enemigos ralentizados.
		if is_slowed():
			mult *= MetaProgress.get_slowed_bonus_damage_mult()
		if not is_equal_approx(mult, 1.0):
			applied = info.copy_with_multiplier(mult)
		var dealt := health.take_damage(applied)
		if eff == CombatVfx.Effectiveness.NORMAL and health.armor > 0.0 and dealt < applied.amount * 0.85:
			eff = CombatVfx.Effectiveness.RESIST
		if dealt > 0.0:
			CombatVfx.spawn_damage_number(get_tree(), global_position, dealt, eff)
	elif info.has_effect_on(StatId.MOVE_SPEED) and not _frosted:
		# Vórtice (gravedad) usa texto violeta propio en vez del celeste de hielo.
		var slow_eff: int = CombatVfx.Effectiveness.FROST
		for effect in info.effects:
			if effect != null and effect.source_tag == &"gravity_slow":
				slow_eff = CombatVfx.Effectiveness.GRAVITY
				break
		CombatVfx.spawn_damage_number(get_tree(), global_position, 0.0, slow_eff)

	if not is_instance_valid(health) or not health.is_alive():
		return
	for effect in applied.effects:
		if effect == null:
			continue
		# Ralentizaciones: el Árbol de Habilidades alarga su duración.
		var duration := effect.duration
		if duration > 0.0 and effect.stat == StatId.MOVE_SPEED and effect.value < 0.0:
			duration *= MetaProgress.get_slow_duration_mult()
		# Copia propia por enemigo: la duración no se comparte entre instancias.
		stats.add_modifier(
			Modifier.new(effect.stat, effect.mode, effect.value, effect.source, duration)
		)
	_apply_special_effects(applied)


## Corrosión (DoT + armadura) y tirón gravitatorio que viajan dentro del DamageInfo.
func _apply_special_effects(info: DamageInfo) -> void:
	if info.dot_dps > 0.0 and info.dot_duration > 0.0:
		_dots.append({"dps": info.dot_dps, "remaining": info.dot_duration})
		CombatVfx.spawn_pulse(
			get_tree().current_scene as Node3D,
			global_position + Vector3.UP * 0.6,
			0.9,
			CombatVfx.COLOR_ACID,
			0.25
		)
	if info.armor_shred > 0.0 and info.armor_shred_duration > 0.0:
		_apply_armor_shred(info.armor_shred, info.armor_shred_duration)
	if info.pull_distance > 0.0:
		apply_pull(info.pull_distance)


## Daño en el tiempo sin spamear números: la barra de vida del enemigo da el feedback.
func _tick_dots(delta: float) -> void:
	if _dots.is_empty():
		return
	_dot_elapsed += delta
	while _dot_elapsed >= DOT_TICK_INTERVAL:
		_dot_elapsed -= DOT_TICK_INTERVAL
		for i in range(_dots.size() - 1, -1, -1):
			var dot: Dictionary = _dots[i]
			var tick_info := DamageInfo.new()
			tick_info.amount = float(dot["dps"]) * DOT_TICK_INTERVAL
			tick_info.source_tags = ["acid"]
			if is_instance_valid(health) and health.is_alive():
				health.take_damage(tick_info)
			var remaining := float(dot["remaining"]) - DOT_TICK_INTERVAL
			if remaining <= 0.0:
				_dots.remove_at(i)
			else:
				dot["remaining"] = remaining
				_dots[i] = dot


## La corrosión más fuerte muerde la armadura; las demás solo refrescan la duración.
func _apply_armor_shred(amount: float, duration: float) -> void:
	if not is_instance_valid(health):
		return
	if amount > _armor_shred_active:
		health.armor += _armor_shred_active
		_armor_shred_active = minf(amount, health.armor)
		health.armor -= _armor_shred_active
	_armor_shred_remaining = maxf(_armor_shred_remaining, duration)


func _tick_armor_shred(delta: float) -> void:
	if _armor_shred_active <= 0.0:
		return
	_armor_shred_remaining -= delta
	if _armor_shred_remaining <= 0.0:
		if is_instance_valid(health):
			health.armor += _armor_shred_active
		_armor_shred_active = 0.0
		_armor_shred_remaining = 0.0


## Tirón hacia atrás en el camino. Devuelve false si está en inmunidad.
func apply_pull(distance: float) -> bool:
	if distance <= 0.0 or _pull_immunity > 0.0 or _is_dead:
		return false
	progress = maxf(0.0, progress - distance)
	_pull_immunity = PULL_IMMUNITY
	return true

## Enemigos vivos dentro de un radio (splash de proyectiles y pulsos).
static func get_alive_in_radius(tree: SceneTree, center: Vector3, radius: float) -> Array[Enemy]:
	var result: Array[Enemy] = []
	if tree == null:
		return result
	for node in tree.get_nodes_in_group(ENEMY_GROUP):
		var enemy := node as Enemy
		if enemy == null or not is_instance_valid(enemy) or not enemy.is_inside_tree():
			continue
		if not is_instance_valid(enemy.health) or not enemy.health.is_alive():
			continue
		if enemy.global_position.distance_to(center) <= radius:
			result.append(enemy)
	return result

func _reach_base() -> void:
	if _is_dead:
		return
	_is_dead = true
	EventBus.enemy_reached_base.emit(self)
	queue_free()

func _on_died() -> void:
	if _is_dead:
		return
	_is_dead = true
	_maybe_shatter()
	EventBus.enemy_died.emit(self, [])
	queue_free()


## Keystone "explosión al morir": si estaba ralentizado, estalla en hielo e
## inflige 35 % de su vida máxima a los enemigos cercanos.
func _maybe_shatter() -> void:
	if not is_instance_valid(health) or not is_slowed():
		return
	if not MetaProgress.has_effect(&"shatter_on_death"):
		return
	var shatter := DamageInfo.new()
	shatter.amount = health.max_health * SHATTER_DAMAGE_RATIO
	shatter.source_tags = ["ice"]
	for other in get_alive_in_radius(get_tree(), global_position, SHATTER_RADIUS):
		other.apply_damage(shatter)
	# VFX sutil de hielo en el lugar de la muerte (el enemigo ya se va a liberar).
	var host := get_tree().current_scene as Node3D
	if host != null:
		CombatVfx.spawn_pulse(host, global_position, SHATTER_RADIUS, CombatVfx.COLOR_FROST, 0.45)


func _on_damaged(_amount: float, current: float) -> void:
	if _hp_bar == null or _hp_bar_mat == null:
		return
	var ratio := clampf(current / maxf(1.0, health.max_health), 0.0, 1.0)
	_hp_bar.visible = ratio < 0.999 and ratio > 0.0
	_hp_bar_mat.set_shader_parameter("fill_ratio", ratio)


func _create_health_bar() -> void:
	if _hp_bar_shader == null:
		_hp_bar_shader = Shader.new()
		_hp_bar_shader.code = """
shader_type spatial;
render_mode unshaded, depth_test_disabled, cull_disabled;
uniform float fill_ratio : hint_range(0.0, 1.0) = 1.0;
void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
		INV_VIEW_MATRIX[0],
		INV_VIEW_MATRIX[1],
		INV_VIEW_MATRIX[2],
		MODEL_MATRIX[3]
	);
}
void fragment() {
	vec2 uv = UV;
	bool border = uv.x < 0.04 || uv.x > 0.96 || uv.y < 0.16 || uv.y > 0.84;
	if (border) {
		ALBEDO = vec3(0.08, 0.10, 0.14);
		ALPHA = 0.92;
	} else {
		float inner_x = (uv.x - 0.04) / 0.92;
		if (inner_x <= fill_ratio) {
			vec3 low_col = vec3(0.92, 0.25, 0.28);
			vec3 mid_col = vec3(0.95, 0.76, 0.22);
			vec3 high_col = vec3(0.24, 0.85, 0.46);
			ALBEDO = fill_ratio > 0.5
				? mix(mid_col, high_col, (fill_ratio - 0.5) * 2.0)
				: mix(low_col, mid_col, fill_ratio * 2.0);
			ALPHA = 0.96;
		} else {
			ALBEDO = vec3(0.14, 0.16, 0.22);
			ALPHA = 0.78;
		}
	}
}
"""
	if _hp_bar_mesh == null:
		_hp_bar_mesh = QuadMesh.new()
		_hp_bar_mesh.size = Vector2(1.05, 0.16)

	_hp_bar_mat = ShaderMaterial.new()
	_hp_bar_mat.shader = _hp_bar_shader
	_hp_bar_mat.set_shader_parameter("fill_ratio", 1.0)

	_hp_bar = MeshInstance3D.new()
	_hp_bar.name = "HealthBar3D"
	_hp_bar.mesh = _hp_bar_mesh
	_hp_bar.material_override = _hp_bar_mat
	_hp_bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_hp_bar.position = Vector3(0.0, 1.55 * data.scale_multiplier, 0.0)
	_hp_bar.visible = false
	add_child(_hp_bar)

## Ralentizado si la velocidad actual quedó por debajo de la base.
func is_slowed() -> bool:
	return stats.get_stat(StatId.MOVE_SPEED) < stats.get_base(StatId.MOVE_SPEED) - 0.01


func _on_stat_changed(stat: int, _value: float) -> void:
	if stat != StatId.MOVE_SPEED:
		return
	_update_slow_visuals()

## Giro y flotación gravitacional del anillo mientras el Vórtice esté activo.
func _process(delta: float) -> void:
	if _gravity_ring == null or not is_instance_valid(_gravity_ring) or not _gravity_ring.visible:
		return
	_gravity_ring_time += delta
	_gravity_ring.rotate_y(delta * 5.5)
	_gravity_ring.position.y = _gravity_ring_base_y + sin(_gravity_ring_time * 4.2) * 0.08

## Elige overlay y anillo según las fuentes activas: escarcha, gravedad o ambas.
func _update_slow_visuals() -> void:
	var has_frost := stats.has_source(&"frost_slow")
	var has_gravity := stats.has_source(&"gravity_slow")
	# Cualquier otra ralentización genérica se pinta como escarcha.
	if is_slowed() and not has_frost and not has_gravity:
		has_frost = true
	_frosted = has_frost or has_gravity
	var overlay: StandardMaterial3D = null
	if has_frost and has_gravity:
		overlay = _get_mixed_overlay()
	elif has_gravity:
		overlay = _get_gravity_overlay()
	elif has_frost:
		overlay = _get_frost_overlay()
	if _model != null:
		for child in _model.find_children("*", "MeshInstance3D", true, false):
			var mesh := child as MeshInstance3D
			if mesh != null:
				mesh.material_overlay = overlay
	_update_gravity_ring(has_gravity)

func _update_gravity_ring(active: bool) -> void:
	if active:
		if _gravity_ring == null or not is_instance_valid(_gravity_ring):
			_gravity_ring = _create_gravity_ring()
			add_child(_gravity_ring)
			_gravity_ring_time = 0.0
		_gravity_ring.visible = true
	elif _gravity_ring != null and is_instance_valid(_gravity_ring):
		_gravity_ring.visible = false

func _create_gravity_ring() -> MeshInstance3D:
	var ring := MeshInstance3D.new()
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var scale_mult := data.scale_multiplier if data != null else 1.0
	var torus := TorusMesh.new()
	torus.inner_radius = 0.42 * scale_mult
	torus.outer_radius = 0.50 * scale_mult
	torus.rings = 24
	torus.ring_segments = 6
	ring.mesh = torus
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = Color(0.68, 0.30, 1.0, 0.72)
	mat.emission_enabled = true
	mat.emission = Color(0.62, 0.24, 1.0)
	mat.emission_energy_multiplier = 2.2
	ring.material_override = mat
	ring.rotation = Vector3(0.35, 0.0, 0.22)
	_gravity_ring_base_y = 0.85 * scale_mult
	ring.position = Vector3(0.0, _gravity_ring_base_y, 0.0)
	return ring

static func _get_frost_overlay() -> StandardMaterial3D:
	if _frost_overlay != null:
		return _frost_overlay
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.45, 0.75, 1.0, 0.35)
	mat.emission_enabled = true
	mat.emission = Color(0.35, 0.7, 1.0)
	mat.emission_energy_multiplier = 0.8
	_frost_overlay = mat
	return _frost_overlay

static func _get_gravity_overlay() -> StandardMaterial3D:
	if _gravity_overlay != null:
		return _gravity_overlay
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.68, 0.30, 1.0, 0.42)
	mat.emission_enabled = true
	mat.emission = Color(0.62, 0.24, 1.0)
	mat.emission_energy_multiplier = 1.4
	_gravity_overlay = mat
	return _gravity_overlay

static func _get_mixed_overlay() -> StandardMaterial3D:
	if _mixed_overlay != null:
		return _mixed_overlay
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.55, 0.45, 1.0, 0.42)
	mat.emission_enabled = true
	mat.emission = Color(0.5, 0.38, 1.0)
	mat.emission_energy_multiplier = 1.1
	_mixed_overlay = mat
	return _mixed_overlay

class_name Tower extends Node3D

const CombatVfx := preload("res://scripts/core/combat_vfx.gd")
const MODIFIER_TICK_INTERVAL: float = 0.1
const SELL_RATIO: float = 0.6
const TOWER_GROUP: StringName = &"towers"
## El aura refresca el buff más seguido de lo que dura: si la torre se vende,
## el buff expira solo en 0.6 s.
const AURA_TICK_INTERVAL: float = 0.25
const AURA_DURATION: float = 0.6
const AURA_DAMAGE_PER_LEVEL: float = 0.12
const AURA_FIRE_RATE_PER_LEVEL: float = 0.10
## Margen extra del Area3D: la hitbox del enemigo infla la detección, así que
## el área queda como broadphase y el filtro fino (XZ) decide el rango real.
const RANGE_BROADPHASE_MARGIN: float = 1.0

var data: TowerData
var level: int = 0
var invested_gold: int = 0
var target_mode: int = TowerData.TargetMode.FIRST
var stats := StatBlock.new()
var _in_range: Array[Enemy] = []
var _current_target: Enemy
var _cooldown: float = 0.0
var _modifier_tick_elapsed: float = 0.0
var _aura_tick_elapsed: float = 0.0
## Multiplicadores acumulados de las mecánicas especiales según el nivel.
var _chain_bonus: int = 0
var _pierce_bonus: int = 0
var _dot_mult: float = 1.0
var _dot_duration_mult: float = 1.0
var _shred_mult: float = 1.0
var _pull_mult: float = 1.0
var _gold_bonus: int = 0
var _head: Node3D
var _crystal: Node3D
var _range_ring: MeshInstance3D

@onready var _model: Node3D = $Model
@onready var _range_area: Area3D = $RangeArea
@onready var _range_shape: CollisionShape3D = $RangeArea/CollisionShape3D
@onready var _projectiles_root: Node3D = get_tree().current_scene.get_node("Projectiles Root")


func _ready() -> void:
	add_to_group(TOWER_GROUP)
	if _range_shape.shape is SphereShape3D:
		_range_shape.shape = _range_shape.shape.duplicate()
	_range_area.area_entered.connect(_on_range_area_entered)
	_range_area.area_exited.connect(_on_range_area_exited)
	stats.stat_changed.connect(_on_stat_changed)
	if data != null:
		_refresh_range()


func _physics_process(delta: float) -> void:
	_modifier_tick_elapsed += delta
	while _modifier_tick_elapsed >= MODIFIER_TICK_INTERVAL:
		stats.tick(MODIFIER_TICK_INTERVAL)
		_modifier_tick_elapsed -= MODIFIER_TICK_INTERVAL
	# La torre de soporte no dispara: reparte buffs y anima su cristal.
	if data != null and data.delivery == TowerData.Delivery.AURA:
		_tick_aura(delta)
		_animate_crystal(delta)
		return
	_cooldown -= delta
	_validate_target()

	if _current_target == null:
		if data == null:
			return
		_current_target = Targeting.pick(_targetable_enemies(), target_mode, global_position)
	if _current_target == null:
		return

	_aim_at(_current_target)
	if _cooldown <= 0.0:
		_fire()
		_cooldown = 1.0 / maxf(0.05, stats.get_stat(StatId.FIRE_RATE))


func setup(tower_data: TowerData) -> void:
	data = tower_data
	target_mode = data.target_mode
	stats.set_base(StatId.DAMAGE, data.damage)
	stats.set_base(StatId.FIRE_RATE, data.fire_rate)
	stats.set_base(StatId.RANGE, data.attack_range)
	stats.set_base(StatId.PROJECTILE_SPEED, data.projectile_speed)
	MetaProgress.apply_to_stats(stats, data.tags, UpgradeData.Target.TOWER)

	# Mina Arcana: paga oro al cerrarse cada oleada mientras siga en pie.
	if data.gold_per_wave > 0:
		EventBus.wave_cleared.connect(_on_wave_cleared)

	if data.model_scene != null:
		_model.add_child(data.model_scene.instantiate())
	if is_node_ready():
		_refresh_range()


func cycle_target_mode() -> void:
	target_mode = (target_mode + 1) % 4
	_current_target = null


func set_target_mode(mode: int) -> void:
	if target_mode == mode:
		return
	target_mode = mode
	_current_target = null


func get_target_mode_label() -> String:
	match target_mode:
		TowerData.TargetMode.FIRST:
			return "Primero"
		TowerData.TargetMode.LAST:
			return "Último"
		TowerData.TargetMode.CLOSEST:
			return "Cercano"
		TowerData.TargetMode.STRONGEST:
			return "Más fuerte"
		_:
			return "Primero"


## Muestra u oculta el anillo 3D de alcance en el suelo al seleccionar la torre.
func set_range_visible(show_ring: bool) -> void:
	if show_ring and _range_ring == null:
		_create_range_ring()
	if _range_ring != null:
		_range_ring.visible = show_ring
		if show_ring:
			_update_range_ring_radius()


func _create_range_ring() -> void:
	var ring := MeshInstance3D.new()
	ring.name = "RangeRing"
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var torus := TorusMesh.new()
	torus.inner_radius = 0.96
	torus.outer_radius = 1.0
	torus.rings = 48
	torus.ring_segments = 8
	ring.mesh = torus

	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var is_aura := data != null and data.delivery == TowerData.Delivery.AURA
	var col := Color(0.95, 0.78, 0.32, 0.75) if is_aura else Color(0.38, 0.84, 1.0, 0.72)
	mat.albedo_color = col
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 1.1
	ring.material_override = mat
	ring.position = Vector3(0.0, 0.08, 0.0)
	add_child(ring)
	_range_ring = ring


func _update_range_ring_radius() -> void:
	if _range_ring == null:
		return
	var r := maxf(0.5, stats.get_stat(StatId.RANGE))
	_range_ring.scale = Vector3(r, 0.25, r)


func can_upgrade() -> bool:
	return data != null and level < data.upgrade_levels.size()


func get_upgrade_cost() -> int:
	if not can_upgrade():
		return 0
	return data.upgrade_levels[level].cost


func apply_upgrade() -> void:
	if not can_upgrade():
		return
	var lv := data.upgrade_levels[level]
	var src := StringName("level_%d" % level)
	stats.add_modifier(Modifier.new(StatId.DAMAGE, Modifier.Mode.PCT_ADD, lv.damage_mult - 1.0, src))
	stats.add_modifier(Modifier.new(StatId.FIRE_RATE, Modifier.Mode.PCT_ADD, lv.fire_rate_mult - 1.0, src))
	stats.add_modifier(Modifier.new(StatId.RANGE, Modifier.Mode.PCT_ADD, lv.attack_range_mult - 1.0, src))
	_chain_bonus += lv.chain_bonus
	_pierce_bonus += lv.pierce_bonus
	_dot_mult *= lv.dot_mult
	_dot_duration_mult *= lv.dot_duration_mult
	_shred_mult *= lv.armor_shred_mult
	_pull_mult *= lv.pull_mult
	_gold_bonus += lv.gold_bonus
	level += 1
	_refresh_range()


func get_sell_value() -> int:
	# Reembolso base + bonus del Árbol de Habilidades, con techo del 95 %.
	var ratio := clampf(SELL_RATIO + MetaProgress.get_sell_refund_bonus(), 0.0, 0.95)
	return int(invested_gold * ratio)


func _validate_target() -> void:
	if _current_target != null and not _is_target_valid(_current_target):
		_current_target = null


func _is_target_valid(enemy: Enemy) -> bool:
	return is_instance_valid(enemy) and enemy.is_inside_tree() \
		and _in_range.has(enemy) and _is_in_firing_range(enemy) \
		and is_instance_valid(enemy.health) and enemy.health.is_alive()


## Distancia horizontal real (XZ): el círculo de rango es plano, así que la
## altura del enemigo o el radio de su hitbox no deben sumar alcance.
func _is_in_firing_range(enemy: Enemy) -> bool:
	if not is_instance_valid(enemy):
		return false
	var flat_self := Vector2(global_position.x, global_position.z)
	var flat_enemy := Vector2(enemy.global_position.x, enemy.global_position.z)
	return flat_self.distance_to(flat_enemy) <= stats.get_stat(StatId.RANGE)


## Candidatos válidos del Area3D que además están dentro del rango exacto.
func _targetable_enemies() -> Array[Enemy]:
	var result: Array[Enemy] = []
	for enemy in _in_range:
		if _is_alive_enemy(enemy) and _is_in_firing_range(enemy):
			result.append(enemy)
	return result


func _aim_at(enemy: Enemy) -> void:
	if _head == null:
		_head = _model.find_child("Head", true, false) as Node3D
	var pivot := _head.global_position if _head != null else _model.global_position
	var flat_target := Vector3(enemy.global_position.x, pivot.y, enemy.global_position.z)
	if pivot.is_equal_approx(flat_target):
		return
	if _head != null:
		_head.look_at(flat_target, Vector3.UP)
	else:
		_model.look_at(flat_target, Vector3.UP)


func _fire() -> void:
	if data == null:
		return
	var info := _build_damage()
	EventBus.tower_fired.emit(self)
	match data.delivery:
		TowerData.Delivery.PROJECTILE:
			if data.projectile_scene == null:
				push_error("TowerData no tiene una escena de proyectil asignada.")
				return
			_launch_projectile(info, _current_target)
			_maybe_double_shot(info)
		TowerData.Delivery.INSTANT:
			_fire_instant(info)
		TowerData.Delivery.AREA_PULSE:
			_fire_area_pulse(info)


## Instancia y configura un proyectil hacia `target` desde el cañón.
func _launch_projectile(info: DamageInfo, target: Enemy) -> void:
	if data == null or data.projectile_scene == null or target == null:
		return
	if not is_instance_valid(target):
		return
	var projectile := data.projectile_scene.instantiate() as Projectile
	if projectile == null:
		push_error("La escena de proyectil no tiene un nodo raíz Projectile.")
		return
	_projectiles_root.add_child(projectile)
	projectile.global_position = $Muzzle.global_position
	projectile.setup(target, stats.get_stat(StatId.PROJECTILE_SPEED), info)


## Keystone de doble disparo: chance de lanzar un segundo proyectil 0.08 s
## después, apuntado a otro enemigo en rango si hay.
func _maybe_double_shot(info: DamageInfo) -> void:
	if randf() >= MetaProgress.get_double_shot_chance():
		return
	var second_target := _pick_second_target()
	if second_target == null:
		return
	# Timer que respeta la pausa del árbol (process_always = false).
	get_tree().create_timer(0.08, false).timeout.connect(
		_launch_projectile.bind(info, second_target), CONNECT_ONE_SHOT
	)


## Segundo objetivo: otro enemigo válido en rango o el actual si sigue vivo.
func _pick_second_target() -> Enemy:
	for enemy in _targetable_enemies():
		if enemy != _current_target:
			return enemy
	return _current_target if _is_alive_enemy(_current_target) else null


## Golpe directo al objetivo y, si hay splash, a los enemigos alrededor.
func _fire_instant(info: DamageInfo) -> void:
	if _current_target == null:
		return
	# Tesla: cadena eléctrica entre enemigos cercanos con daño decreciente.
	if info.chain_count > 1:
		_fire_chain(info)
		return
	_apply_hit(_current_target, info)
	if info.splash_radius > 0.0:
		for enemy in Enemy.get_alive_in_radius(
			get_tree(), _current_target.global_position, info.splash_radius
		):
			if enemy != _current_target:
				_apply_hit(enemy, info)


## Cadena eléctrica: golpea al objetivo y salta al enemigo más cercano al
## último impactado, perdiendo un porcentaje de daño en cada salto.
func _fire_chain(info: DamageInfo) -> void:
	var hit: Array[Enemy] = []
	var current: Enemy = _current_target
	var hop_info := info
	var from_pos: Vector3 = $Muzzle.global_position
	var arcs_host := get_tree().current_scene as Node3D
	for _hop in maxi(1, info.chain_count):
		if current == null:
			break
		if arcs_host != null:
			CombatVfx.spawn_lightning_arc(
				arcs_host,
				from_pos,
				current.global_position + Vector3.UP * 0.6,
				CombatVfx.COLOR_ELECTRIC
			)
		_apply_hit(current, hop_info)
		hit.append(current)
		from_pos = current.global_position + Vector3.UP * 0.6
		hop_info = hop_info.copy_with_multiplier(info.chain_falloff)
		current = _nearest_chain_target(current.global_position, hit, info.chain_radius)


func _nearest_chain_target(center: Vector3, excluded: Array[Enemy], radius: float) -> Enemy:
	var best: Enemy
	var best_dist := INF
	for enemy in Enemy.get_alive_in_radius(get_tree(), center, radius):
		if excluded.has(enemy):
			continue
		var dist := center.distance_squared_to(enemy.global_position)
		if dist < best_dist:
			best = enemy
			best_dist = dist
	return best


## Pulso: si tiene splash_radius explota alrededor del objetivo; si no, pulsa todo el rango de la torre.
func _fire_area_pulse(info: DamageInfo) -> void:
	if info.splash_radius > 0.0 and _current_target != null:
		var center := _current_target.global_position
		for enemy in Enemy.get_alive_in_radius(get_tree(), center, info.splash_radius):
			_apply_hit(enemy, info)
		_spawn_pulse_vfx(info, center, info.splash_radius)
		return
	for enemy in _targetable_enemies():
		_apply_hit(enemy, info)
	_spawn_pulse_vfx(info, global_position, stats.get_stat(StatId.RANGE))


func _apply_hit(enemy: Enemy, info: DamageInfo) -> void:
	enemy.apply_damage(info)


func _is_alive_enemy(enemy: Enemy) -> bool:
	return is_instance_valid(enemy) and enemy.is_inside_tree() \
		and is_instance_valid(enemy.health) and enemy.health.is_alive()


func _spawn_pulse_vfx(info: DamageInfo, center: Vector3, radius: float) -> void:
	CombatVfx.spawn_pulse(self, center, radius, _vfx_color(info))


## Color del pulso según el rol de la torre (ácido, eléctrico, gravedad, arcano).
func _vfx_color(info: DamageInfo) -> Color:
	if data != null:
		if data.tags.has("acid"):
			return CombatVfx.COLOR_ACID
		if data.tags.has("electric"):
			return CombatVfx.COLOR_ELECTRIC
		if data.tags.has("gravity"):
			return CombatVfx.COLOR_GRAVITY
		if data.tags.has("economy"):
			return CombatVfx.COLOR_ARCANE
	if info.has_effect_on(StatId.MOVE_SPEED):
		return CombatVfx.COLOR_FROST
	return CombatVfx.COLOR_EXPLOSION


# --- Economía ---

## Mina Arcana: oro garantizado al cerrarse cada oleada.
func _on_wave_cleared(_index: int) -> void:
	if data == null:
		return
	var amount := data.gold_per_wave + _gold_bonus
	if amount <= 0:
		return
	Wallet.add(Wallet.GOLD, amount)
	CombatVfx.spawn_pulse(self, global_position + Vector3.UP * 0.6, 1.4, CombatVfx.COLOR_GOLD, 0.5)


# --- Aura de soporte ---

func _tick_aura(delta: float) -> void:
	_aura_tick_elapsed += delta
	while _aura_tick_elapsed >= AURA_TICK_INTERVAL:
		_aura_tick_elapsed -= AURA_TICK_INTERVAL
		_apply_aura()


## Refresca buffs temporales sobre las torres no-AURA dentro del rango.
func _apply_aura() -> void:
	var radius := stats.get_stat(StatId.RANGE)
	var source := StringName("aura_%d" % get_instance_id())
	var damage_bonus := 0.25 + level * AURA_DAMAGE_PER_LEVEL
	var fire_rate_bonus := 0.20 + level * AURA_FIRE_RATE_PER_LEVEL
	for node in get_tree().get_nodes_in_group(TOWER_GROUP):
		var other := node as Tower
		if other == null or other == self or not is_instance_valid(other):
			continue
		if other.data == null or other.data.delivery == TowerData.Delivery.AURA:
			continue
		if global_position.distance_to(other.global_position) > radius:
			continue
		other.stats.add_modifier(Modifier.new(
			StatId.DAMAGE, Modifier.Mode.PCT_ADD, damage_bonus, source, AURA_DURATION
		))
		other.stats.add_modifier(Modifier.new(
			StatId.FIRE_RATE, Modifier.Mode.PCT_ADD, fire_rate_bonus, source, AURA_DURATION
		))


func _animate_crystal(delta: float) -> void:
	if _crystal == null:
		_crystal = _model.find_child("Crystal", true, false) as Node3D
		if _crystal == null:
			_crystal = _model.find_child("Head", true, false) as Node3D
	if _crystal != null:
		_crystal.rotate_y(delta * 1.5)


func _build_damage() -> DamageInfo:
	var info := DamageInfo.new()
	info.amount = stats.get_stat(StatId.DAMAGE)
	info.source_tags = data.tags
	# Árbol de Habilidades: radio de explosión ampliado.
	info.splash_radius = data.splash_radius * MetaProgress.get_splash_radius_mult()
	info.pierce = data.pierce_count + _pierce_bonus
	info.armor_pierce = data.armor_pierce
	info.chain_count = data.chain_count + _chain_bonus
	info.chain_radius = data.chain_radius
	info.chain_falloff = data.chain_falloff
	info.dot_dps = data.dot_dps * _dot_mult
	info.dot_duration = data.dot_duration * _dot_duration_mult
	info.armor_shred = data.armor_shred * _shred_mult
	info.armor_shred_duration = data.armor_shred_duration
	info.pull_distance = data.pull_distance * _pull_mult
	for effect in data.effects:
		if effect == null:
			continue
		# Source consistente por efecto: dos torres iguales refrescan, no acumulan.
		var source := effect.source_tag if effect.source_tag != &"" \
			else StringName("effect_%d" % effect.stat)
		info.effects.append(
			Modifier.new(effect.stat, effect.mode, effect.value, source, effect.duration)
		)
	return info


func _refresh_range() -> void:
	var sphere := _range_shape.shape as SphereShape3D
	if sphere == null:
		push_error("RangeArea/CollisionShape3D debe usar SphereShape3D.")
		return
	# Broadphase con margen: el enemigo se detecta un poco antes de entrar al
	# círculo, pero el targeting filtra por distancia XZ exacta.
	sphere.radius = stats.get_stat(StatId.RANGE) + RANGE_BROADPHASE_MARGIN
	_update_range_ring_radius()


func _on_stat_changed(stat: int, _value: float) -> void:
	if stat == StatId.RANGE and is_node_ready():
		_refresh_range()


func _on_range_area_entered(area: Area3D) -> void:
	var enemy := _enemy_from_area(area)
	if enemy == null or _in_range.has(enemy):
		return
	_in_range.append(enemy)
	var exit_callback := _on_enemy_tree_exiting.bind(enemy)
	if not enemy.tree_exiting.is_connected(exit_callback):
		enemy.tree_exiting.connect(exit_callback, CONNECT_ONE_SHOT)


func _on_range_area_exited(area: Area3D) -> void:
	var enemy := _enemy_from_area(area)
	if enemy == null:
		_prune_invalid_enemies()
		return
	if _in_range.has(enemy):
		_in_range.erase(enemy)
		if _current_target == enemy:
			_current_target = null


func _on_enemy_tree_exiting(enemy: Enemy) -> void:
	_in_range.erase(enemy)
	if _current_target == enemy:
		_current_target = null


func _enemy_from_area(area: Area3D) -> Enemy:
	return area.get_parent() as Enemy


func _prune_invalid_enemies() -> void:
	for index in range(_in_range.size() - 1, -1, -1):
		var enemy := _in_range[index]
		if not is_instance_valid(enemy) or not enemy.is_inside_tree():
			if _current_target == enemy:
				_current_target = null
			_in_range.remove_at(index)

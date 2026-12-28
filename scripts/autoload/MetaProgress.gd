extends Node

## Progresión permanente entre runs: niveles de mejoras compradas con gems
## y torres desbloqueadas. Persiste en ConfigFile con un campo de versión.
## Las mejoras forman el Árbol de Habilidades (4 ramas × 3 tiers).

signal upgrade_purchased(upgrade_id: StringName, level: int)
signal tower_unlocked(tower_id: StringName)
## Cambio estructural del árbol (compra, respec) para refrescar la UI.
signal changed

const SAVE_VERSION: int = 1

## Overrideable en tests para no pisar el save real.
var save_path: String = "user://save.cfg"

## Todos los nodos del árbol unificado (se construyen en _ready).
var _upgrades: Array[UpgradeData] = []

## id -> nivel comprado
var _levels: Dictionary = {}
## Torres compradas con gems (las default no hacen falta acá).
var _unlocked_towers: Array[StringName] = []
## Gemas pagadas en mejoras, para el respec exacto.
var _gems_spent_on_upgrades: int = 0


func _ready() -> void:
	_upgrades = SkillTreeCatalog.build_nodes()
	load_game()


func get_upgrades() -> Array[UpgradeData]:
	return _upgrades


func get_upgrade(id: StringName) -> UpgradeData:
	for upgrade in _upgrades:
		if upgrade.id == id:
			return upgrade
	return null


## Nodos de una rama/sector, en el orden en que aparecen en el árbol.
func get_branch_upgrades(branch: StringName) -> Array[UpgradeData]:
	var result: Array[UpgradeData] = []
	for upgrade in _upgrades:
		if upgrade.branch == branch:
			result.append(upgrade)
	return result


func is_tower_unlock_node(upgrade: UpgradeData) -> bool:
	return upgrade != null and upgrade.node_kind == UpgradeData.NodeKind.TOWER_UNLOCK \
		and upgrade.unlocks_tower != null


func get_level(id: StringName) -> int:
	var upgrade := get_upgrade(id)
	if is_tower_unlock_node(upgrade):
		return 1 if is_tower_unlocked(upgrade.unlocks_tower) else 0
	return int(_levels.get(id, 0))


func is_maxed(upgrade: UpgradeData) -> bool:
	if upgrade == null:
		return false
	if is_tower_unlock_node(upgrade):
		return is_tower_unlocked(upgrade.unlocks_tower)
	return get_level(upgrade.id) >= upgrade.max_level


func get_upgrade_cost(id: StringName) -> int:
	var upgrade := get_upgrade(id)
	if upgrade == null:
		return -1
	if is_tower_unlock_node(upgrade):
		if is_tower_unlocked(upgrade.unlocks_tower):
			return -1
		return upgrade.unlocks_tower.gems_cost
	if is_maxed(upgrade):
		return -1
	return upgrade.get_cost(get_level(id))


## Puntos invertidos en una rama = suma de niveles comprados en ella.
func get_branch_points(branch: StringName) -> int:
	var total := 0
	for upgrade in _upgrades:
		if upgrade.branch == branch:
			total += get_level(upgrade.id)
	return total


## Desbloqueado si cumple prerrequisitos y el mínimo de puntos de la rama.
func is_node_unlocked(upgrade: UpgradeData) -> bool:
	if upgrade == null:
		return false
	for prereq_id in upgrade.prerequisites:
		if get_level(prereq_id) < 1:
			return false
	return get_branch_points(upgrade.branch) >= upgrade.required_branch_points


func can_buy(upgrade: UpgradeData) -> bool:
	if upgrade == null or is_maxed(upgrade) or not is_node_unlocked(upgrade):
		return false
	var cost := get_upgrade_cost(upgrade.id)
	if cost < 0:
		return false
	return Wallet.can_afford(Wallet.GEMS, cost)


func buy(upgrade: UpgradeData) -> bool:
	if is_tower_unlock_node(upgrade):
		if not can_buy(upgrade):
			return false
		return try_unlock_tower(upgrade.unlocks_tower)
	if not can_buy(upgrade):
		return false
	var cost := upgrade.get_cost(get_level(upgrade.id))
	if not Wallet.try_spend(Wallet.GEMS, cost):
		return false
	_levels[upgrade.id] = get_level(upgrade.id) + 1
	_gems_spent_on_upgrades += cost
	upgrade_purchased.emit(upgrade.id, _levels[upgrade.id])
	changed.emit()
	save_game()
	return true


## Respec gratis: devuelve todas las gemas gastadas en mejoras y vacía el árbol.
## No borra las torres desbloqueadas. Devuelve las gemas reembolsadas.
func respec_all_upgrades() -> int:
	var refund := _gems_spent_on_upgrades
	if refund <= 0 and not _levels.is_empty():
		refund = _compute_gems_spent()
	_levels.clear()
	_gems_spent_on_upgrades = 0
	if refund > 0:
		Wallet.add(Wallet.GEMS, refund)
	save_game()
	changed.emit()
	return refund


## Suma exacta de lo que costó cada nivel comprado (para saves viejos sin el campo).
func _compute_gems_spent() -> int:
	var total := 0
	for upgrade in _upgrades:
		if is_tower_unlock_node(upgrade):
			continue
		var level := get_level(upgrade.id)
		for i in level:
			total += upgrade.get_cost(i)
	return total


func get_effect_level(effect_key: StringName) -> int:
	var total := 0
	for upgrade in _upgrades:
		if upgrade.effect_key == effect_key:
			total += get_level(upgrade.id)
	return total


func has_effect(effect_key: StringName) -> bool:
	return get_effect_level(effect_key) > 0


## Suma de value_per_level × nivel de todos los nodos con ese efecto.
func _effect_value(effect_key: StringName) -> float:
	var total := 0.0
	for upgrade in _upgrades:
		if upgrade.effect_key == effect_key:
			total += upgrade.value_per_level * get_level(upgrade.id)
	return total


func get_starting_gold_bonus() -> int:
	return int(round(_effect_value(&"starting_gold")))


func get_wave_interest_rate() -> float:
	return _effect_value(&"wave_interest")


func get_slow_duration_mult() -> float:
	return 1.0 + _effect_value(&"slow_duration")


func get_slowed_bonus_damage_mult() -> float:
	return 1.0 + _effect_value(&"slowed_bonus_damage")


func get_splash_radius_mult() -> float:
	return 1.0 + _effect_value(&"splash_radius")


func get_double_shot_chance() -> float:
	return clampf(_effect_value(&"double_shot"), 0.0, 1.0)


func get_sell_refund_bonus() -> float:
	return _effect_value(&"sell_refund_bonus")


func get_base_regen_per_5_waves() -> int:
	return int(round(_effect_value(&"base_regen_waves")))


func get_crit_chance() -> float:
	return clampf(_effect_value(&"crit_chance"), 0.0, 1.0)


func get_build_discount_mult() -> float:
	return clampf(1.0 - _effect_value(&"build_discount"), 0.5, 1.0)


func get_tesla_extra_chains() -> int:
	return int(round(_effect_value(&"tesla_extra_chain")))


func get_ballista_extra_pierce() -> int:
	return int(round(_effect_value(&"ballista_extra_pierce")))


func get_mine_gold_mult() -> float:
	return 1.0 + _effect_value(&"mine_extra_gold")


## Cuántos nodos del árbol se pueden comprar ahora mismo con las gemas actuales.
func count_affordable_nodes() -> int:
	var total := 0
	for upgrade in _upgrades:
		if can_buy(upgrade):
			total += 1
	return total


func has_affordable_node() -> bool:
	for upgrade in _upgrades:
		if can_buy(upgrade):
			return true
	return false


## Una torre está disponible si viene desbloqueada por defecto o se compró.
func is_tower_unlocked(tower_data: TowerData) -> bool:
	if tower_data == null:
		return false
	if tower_data.unlocked_by_default:
		return true
	return _unlocked_towers.has(tower_data.id)


## Compra la torre con gems. Devuelve false si ya estaba o no alcanza el saldo.
func try_unlock_tower(tower_data: TowerData) -> bool:
	if tower_data == null or is_tower_unlocked(tower_data):
		return false
	if tower_data.gems_cost > 0 and not Wallet.try_spend(Wallet.GEMS, tower_data.gems_cost):
		return false
	_unlocked_towers.append(tower_data.id)
	tower_unlocked.emit(tower_data.id)
	changed.emit()
	save_game()
	return true


func get_unlocked_towers() -> Array[StringName]:
	return _unlocked_towers.duplicate()


## Aplica al StatBlock los modifiers de las mejoras que correspondan.
func apply_to_stats(stats: StatBlock, tags: Array[String], target: UpgradeData.Target) -> void:
	for upgrade in _upgrades:
		if upgrade.target != target:
			continue
		# Los desbloqueos de torre no modifican stats.
		if is_tower_unlock_node(upgrade):
			continue
		# Los efectos especiales (keystones y similares) no son stats simples.
		if upgrade.effect_key != &"":
			continue
		var level := get_level(upgrade.id)
		if level <= 0:
			continue
		# BASE no se aplica a stats: solo torres y enemigos, y respetando tags.
		if target != UpgradeData.Target.BASE and not upgrade.matches_tags(tags):
			continue
		var source := StringName("meta_%s" % upgrade.id)
		stats.add_modifier(
			Modifier.new(upgrade.stat, upgrade.mode, upgrade.value_per_level * level, source)
		)


func get_base_health_bonus() -> int:
	var total := 0
	for upgrade in _upgrades:
		if upgrade.target != UpgradeData.Target.BASE or upgrade.effect_key != &"":
			continue
		if is_tower_unlock_node(upgrade):
			continue
		total += int(upgrade.value_per_level * get_level(upgrade.id))
	return total


func save_game() -> void:
	var config := ConfigFile.new()
	config.set_value("meta", "version", SAVE_VERSION)
	config.set_value("meta", "gems", Wallet.get_balance(Wallet.GEMS))
	config.set_value("meta", "gems_spent_on_upgrades", _gems_spent_on_upgrades)
	var tower_ids: Array[String] = []
	for id in _unlocked_towers:
		tower_ids.append(String(id))
	config.set_value("meta", "unlocked_towers", tower_ids)
	for id in _levels:
		config.set_value("upgrades", id, _levels[id])
	var err := config.save(save_path)
	if err != OK:
		push_warning("MetaProgress: no se pudo guardar el save (%d)" % err)


func load_game() -> void:
	_levels.clear()
	_unlocked_towers.clear()
	_gems_spent_on_upgrades = 0
	var config := ConfigFile.new()
	if config.load(save_path) != OK:
		return
	var version := int(config.get_value("meta", "version", 0))
	if version > SAVE_VERSION:
		push_warning("MetaProgress: save de versión %d, más nuevo que el soportado (%d)" % [
			version, SAVE_VERSION
		])
	if config.has_section("upgrades"):
		for key in config.get_section_keys("upgrades"):
			_levels[StringName(key)] = int(config.get_value("upgrades", key))
	for id in config.get_value("meta", "unlocked_towers", []):
		_unlocked_towers.append(StringName(id))
	_gems_spent_on_upgrades = int(
		config.get_value("meta", "gems_spent_on_upgrades", _compute_gems_spent())
	)
	Wallet.set_balance(Wallet.GEMS, int(config.get_value("meta", "gems", 0)))


## Solo para tests o para un "borrar progreso" futuro.
func reset_progress() -> void:
	_levels.clear()
	_unlocked_towers.clear()
	_gems_spent_on_upgrades = 0
	Wallet.set_balance(Wallet.GEMS, 0)
	save_game()

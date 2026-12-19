extends Node

## Progresión permanente entre runs: niveles de mejoras compradas con gems
## y torres desbloqueadas. Persiste en ConfigFile con un campo de versión.

signal upgrade_purchased(upgrade_id: StringName, level: int)
signal tower_unlocked(tower_id: StringName)

const SAVE_VERSION: int = 1

## Overrideable en tests para no pisar el save real.
var save_path: String = "user://save.cfg"

const UPGRADES: Array[UpgradeData] = [
	preload("res://data/upgrades/tower_damage.tres"),
	preload("res://data/upgrades/basic_fire_rate.tres"),
	preload("res://data/upgrades/tower_range.tres"),
	preload("res://data/upgrades/enemy_gold.tres"),
	preload("res://data/upgrades/base_health.tres"),
]

## id -> nivel comprado
var _levels: Dictionary = {}
## Torres compradas con gems (las default no hacen falta acá).
var _unlocked_towers: Array[StringName] = []


func _ready() -> void:
	load_game()


func get_upgrades() -> Array[UpgradeData]:
	return UPGRADES


func get_upgrade(id: StringName) -> UpgradeData:
	for upgrade in UPGRADES:
		if upgrade.id == id:
			return upgrade
	return null


func get_level(id: StringName) -> int:
	return int(_levels.get(id, 0))


func is_maxed(upgrade: UpgradeData) -> bool:
	return get_level(upgrade.id) >= upgrade.max_level


func get_upgrade_cost(id: StringName) -> int:
	var upgrade := get_upgrade(id)
	if upgrade == null or is_maxed(upgrade):
		return -1
	return upgrade.get_cost(get_level(id))


func can_buy(upgrade: UpgradeData) -> bool:
	if upgrade == null or is_maxed(upgrade):
		return false
	return Wallet.can_afford(Wallet.GEMS, upgrade.get_cost(get_level(upgrade.id)))


func buy(upgrade: UpgradeData) -> bool:
	if not can_buy(upgrade):
		return false
	var cost := upgrade.get_cost(get_level(upgrade.id))
	if not Wallet.try_spend(Wallet.GEMS, cost):
		return false
	_levels[upgrade.id] = get_level(upgrade.id) + 1
	upgrade_purchased.emit(upgrade.id, _levels[upgrade.id])
	save_game()
	return true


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
	save_game()
	return true


func get_unlocked_towers() -> Array[StringName]:
	return _unlocked_towers.duplicate()


## Aplica al StatBlock los modifiers de las mejoras que correspondan.
func apply_to_stats(stats: StatBlock, tags: Array[String], target: UpgradeData.Target) -> void:
	for upgrade in UPGRADES:
		if upgrade.target != target:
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
	for upgrade in UPGRADES:
		if upgrade.target != UpgradeData.Target.BASE:
			continue
		total += int(upgrade.value_per_level * get_level(upgrade.id))
	return total


func save_game() -> void:
	var config := ConfigFile.new()
	config.set_value("meta", "version", SAVE_VERSION)
	config.set_value("meta", "gems", Wallet.get_balance(Wallet.GEMS))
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
	Wallet.set_balance(Wallet.GEMS, int(config.get_value("meta", "gems", 0)))


## Solo para tests o para un "borrar progreso" futuro.
func reset_progress() -> void:
	_levels.clear()
	_unlocked_towers.clear()
	Wallet.set_balance(Wallet.GEMS, 0)
	save_game()

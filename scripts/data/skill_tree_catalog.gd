class_name SkillTreeCatalog extends RefCounted

## Catálogo del Árbol de Mejoras Unificado con las Torres (F3A).
## Reutiliza los 16 .tres existentes (clonados para conservar sus IDs) y crea
## en código los nodos nuevos: desbloqueos de torre, stats por torre y efectos.

const ICON_GOLD: Texture2D = preload("res://assets/ui/icons/icon_gold.png")
const ICON_GEMS: Texture2D = preload("res://assets/ui/icons/icon_gems.png")
const ICON_HEALTH: Texture2D = preload("res://assets/ui/icons/icon_health.png")
const ICON_WAVE: Texture2D = preload("res://assets/ui/icons/icon_wave.png")
const ICON_UPG_DAMAGE: Texture2D = preload("res://assets/ui/icons/icon_upg_damage.png")
const ICON_UPG_FIRE_RATE: Texture2D = preload("res://assets/ui/icons/icon_upg_fire_rate.png")
const ICON_UPG_RANGE: Texture2D = preload("res://assets/ui/icons/icon_upg_range.png")
const ICON_UPG_GOLD: Texture2D = preload("res://assets/ui/icons/icon_upg_gold.png")
const ICON_ARROW: Texture2D = preload("res://assets/ui/icons/icon_tower_arrow.png")
const ICON_BALLISTA: Texture2D = preload("res://assets/ui/icons/icon_tower_ballista.png")
const ICON_CANNON: Texture2D = preload("res://assets/ui/icons/icon_tower_cannon.png")
const ICON_ALCHEMIST: Texture2D = preload("res://assets/ui/icons/icon_tower_alchemist.png")
const ICON_FROST: Texture2D = preload("res://assets/ui/icons/icon_tower_frost.png")
const ICON_TESLA: Texture2D = preload("res://assets/ui/icons/icon_tower_tesla.png")
const ICON_VORTEX: Texture2D = preload("res://assets/ui/icons/icon_tower_vortex.png")
const ICON_MINE: Texture2D = preload("res://assets/ui/icons/icon_tower_mine.png")
const ICON_SUPPORT: Texture2D = preload("res://assets/ui/icons/icon_tower_support.png")

const EXISTING := {
	&"enemy_gold": preload("res://data/upgrades/enemy_gold.tres"),
	&"starting_gold": preload("res://data/upgrades/starting_gold.tres"),
	&"wave_interest": preload("res://data/upgrades/wave_interest.tres"),
	&"keystone_first_tower_free": preload("res://data/upgrades/keystone_first_tower_free.tres"),
	&"tower_damage": preload("res://data/upgrades/tower_damage.tres"),
	&"tower_range": preload("res://data/upgrades/tower_range.tres"),
	&"basic_fire_rate": preload("res://data/upgrades/basic_fire_rate.tres"),
	&"keystone_double_shot": preload("res://data/upgrades/keystone_double_shot.tres"),
	&"frost_duration": preload("res://data/upgrades/frost_duration.tres"),
	&"brittle_slow": preload("res://data/upgrades/brittle_slow.tres"),
	&"cannon_blast": preload("res://data/upgrades/cannon_blast.tres"),
	&"keystone_shatter": preload("res://data/upgrades/keystone_shatter.tres"),
	&"base_health": preload("res://data/upgrades/base_health.tres"),
	&"base_regen": preload("res://data/upgrades/base_regen.tres"),
	&"sell_refund": preload("res://data/upgrades/sell_refund.tres"),
	&"keystone_last_stand": preload("res://data/upgrades/keystone_last_stand.tres"),
}

const ARROW_TOWER: TowerData = preload("res://data/towers/arrow_tower.tres")
const BALLISTA_TOWER: TowerData = preload("res://data/towers/ballista_tower.tres")
const CANNON_TOWER: TowerData = preload("res://data/towers/cannon_tower.tres")
const ALCHEMIST_TOWER: TowerData = preload("res://data/towers/alchemist_tower.tres")
const FROST_TOWER: TowerData = preload("res://data/towers/frost_tower.tres")
const TESLA_TOWER: TowerData = preload("res://data/towers/tesla_tower.tres")
const VORTEX_TOWER: TowerData = preload("res://data/towers/vortex_tower.tres")
const MINE_TOWER: TowerData = preload("res://data/towers/mine_tower.tres")
const SUPPORT_TOWER: TowerData = preload("res://data/towers/support_tower.tres")


## Convierte coordenadas polares (grados, radio) a posición cartesiana.
static func _polar(angle_deg: float, radius: float) -> Vector2:
	return Vector2.from_angle(deg_to_rad(angle_deg)) * radius


static func build_nodes() -> Array[UpgradeData]:
	var nodes: Array[UpgradeData] = []

	# --- Rama Norte: general (Economía & Fortaleza) ---
	nodes.append(_reuse(&"enemy_gold", &"general", _polar(-112, 185), []))
	nodes.append(_reuse(&"base_health", &"general", _polar(-68, 185), []))
	nodes.append(_reuse(&"starting_gold", &"general", _polar(-124, 355), [&"enemy_gold"]))
	nodes.append(_reuse(&"wave_interest", &"general", _polar(-100, 355), [&"enemy_gold"]))
	nodes.append(_reuse(&"base_regen", &"general", _polar(-80, 355), [&"base_health"]))
	nodes.append(_reuse(&"sell_refund", &"general", _polar(-56, 355), [&"base_health"]))
	nodes.append(_new_effect(
		&"build_discount", "Descuento de construcción",
		"-5% al costo en oro de las torres por nivel.",
		&"general", _polar(-120, 525), [&"starting_gold"],
		&"build_discount", 0.05, 3, [2, 4, 6], ICON_GOLD, UpgradeData.NodeKind.NOTABLE, 2
	))
	nodes.append(_reuse(&"keystone_first_tower_free", &"general", _polar(-98, 540), [&"wave_interest"]))
	nodes.append(_reuse(&"keystone_last_stand", &"general", _polar(-74, 540), [&"base_regen"]))

	# --- Rama Noroeste: tiradores (Flechas & Ballesta) ---
	nodes.append(_new_tower_unlock(
		&"tower_arrow", "Torre de Flechas",
		"Desbloquea la Torre de Flechas.", ARROW_TOWER, ICON_ARROW,
		&"tiradores", _polar(-162, 195), []
	))
	nodes.append(_reuse(&"basic_fire_rate", &"tiradores", _polar(-146, 365), [&"tower_arrow"]))
	nodes.append(_new_stat(
		&"arrow_damage", "Daño de Flechas",
		"+12% de daño de la Torre de Flechas por nivel.",
		&"tiradores", _polar(-178, 365), [&"tower_arrow"],
		["arrow"], StatId.DAMAGE, 0.12, 3, [4, 6, 8], ICON_ARROW, UpgradeData.NodeKind.NOTABLE, 2
	))
	nodes.append(_reuse(
		&"keystone_double_shot", &"tiradores", _polar(-168, 540),
		[&"basic_fire_rate", &"arrow_damage"]
	))
	nodes.append(_new_tower_unlock(
		&"tower_ballista", "Ballesta",
		"Desbloquea la Ballesta.", BALLISTA_TOWER, ICON_BALLISTA,
		&"tiradores", _polar(-142, 540), [&"basic_fire_rate"]
	))
	nodes.append(_new_effect(
		&"ballista_pierce", "Punta perforante",
		"+1 enemigo perforado por los proyectiles de la Ballesta por nivel.",
		&"tiradores", _polar(-128, 705), [&"tower_ballista"],
		&"ballista_extra_pierce", 1.0, 2, [4, 7], ICON_BALLISTA,
		UpgradeData.NodeKind.NOTABLE, 2
	))
	nodes.append(_new_stat(
		&"ballista_damage", "Daño de Ballesta",
		"+15% de daño de la Ballesta por nivel.",
		&"tiradores", _polar(-152, 705), [&"tower_ballista"],
		["ballista"], StatId.DAMAGE, 0.15, 3, [4, 6, 8], ICON_BALLISTA,
		UpgradeData.NodeKind.NOTABLE, 2
	))
	nodes.append(_new_stat(
		&"ballista_range", "Alcance de Ballesta",
		"+12% de rango de la Ballesta por nivel.",
		&"tiradores", _polar(-142, 860), [&"ballista_damage"],
		["ballista"], StatId.RANGE, 0.12, 2, [5, 8], ICON_UPG_RANGE,
		UpgradeData.NodeKind.NOTABLE, 3
	))

	# --- Rama Suroeste: artilleria (Cañón & Alquimista) ---
	nodes.append(_new_tower_unlock(
		&"tower_cannon", "Cañón",
		"Desbloquea el Cañón.", CANNON_TOWER, ICON_CANNON,
		&"artilleria", _polar(126, 195), []
	))
	nodes.append(_reuse(&"cannon_blast", &"artilleria", _polar(110, 365), [&"tower_cannon"]))
	nodes.append(_new_stat(
		&"cannon_damage", "Daño de Cañón",
		"+14% de daño del Cañón por nivel.",
		&"artilleria", _polar(142, 365), [&"tower_cannon"],
		["cannon"], StatId.DAMAGE, 0.14, 3, [4, 6, 8], ICON_CANNON,
		UpgradeData.NodeKind.NOTABLE, 2
	))
	nodes.append(_new_stat(
		&"cannon_fire_rate", "Cadencia de Cañón",
		"+10% de cadencia del Cañón por nivel.",
		&"artilleria", _polar(150, 540), [&"cannon_damage"],
		["cannon"], StatId.FIRE_RATE, 0.10, 3, [4, 6, 8], ICON_UPG_FIRE_RATE,
		UpgradeData.NodeKind.NOTABLE, 2
	))
	nodes.append(_new_tower_unlock(
		&"tower_alchemist", "Alquimista",
		"Desbloquea el Alquimista.", ALCHEMIST_TOWER, ICON_ALCHEMIST,
		&"artilleria", _polar(114, 540), [&"cannon_blast"]
	))
	nodes.append(_new_stat(
		&"alchemist_damage", "Daño de Alquimista",
		"+15% de daño del Alquimista por nivel.",
		&"artilleria", _polar(98, 705), [&"tower_alchemist"],
		["alchemist"], StatId.DAMAGE, 0.15, 3, [5, 8, 11], ICON_ALCHEMIST,
		UpgradeData.NodeKind.NOTABLE, 2
	))
	nodes.append(_new_stat(
		&"alchemist_range", "Alcance de Alquimista",
		"+12% de rango del Alquimista por nivel.",
		&"artilleria", _polar(128, 705), [&"tower_alchemist"],
		["alchemist"], StatId.RANGE, 0.12, 2, [5, 8], ICON_UPG_RANGE,
		UpgradeData.NodeKind.NOTABLE, 2
	))

	# --- Rama Noreste: elemental (Escarcha, Tesla & Vórtice) ---
	nodes.append(_new_tower_unlock(
		&"tower_frost", "Torre de Escarcha",
		"Desbloquea la Torre de Escarcha.", FROST_TOWER, ICON_FROST,
		&"elemental", _polar(-18, 195), []
	))
	nodes.append(_reuse(&"frost_duration", &"elemental", _polar(-18, 365), [&"tower_frost"]))
	nodes.append(_reuse(&"brittle_slow", &"elemental", _polar(-2, 525), [&"frost_duration"]))
	nodes.append(_reuse(&"keystone_shatter", &"elemental", _polar(-10, 695), [&"brittle_slow"]))
	nodes.append(_new_tower_unlock(
		&"tower_tesla", "Bobina de Tesla",
		"Desbloquea la Bobina de Tesla.", TESLA_TOWER, ICON_TESLA,
		&"elemental", _polar(-34, 535), [&"frost_duration"]
	))
	nodes.append(_new_effect(
		&"tesla_chain", "Salto adicional",
		"+1 salto de rayo de la Bobina de Tesla por nivel.",
		&"elemental", _polar(-44, 705), [&"tower_tesla"],
		&"tesla_extra_chain", 1.0, 2, [4, 7], ICON_TESLA,
		UpgradeData.NodeKind.NOTABLE, 2
	))
	nodes.append(_new_stat(
		&"tesla_damage", "Daño de Tesla",
		"+14% de daño de la Bobina de Tesla por nivel.",
		&"elemental", _polar(-24, 705), [&"tower_tesla"],
		["tesla"], StatId.DAMAGE, 0.14, 3, [4, 6, 8], ICON_TESLA,
		UpgradeData.NodeKind.NOTABLE, 2
	))
	nodes.append(_new_tower_unlock(
		&"tower_vortex", "Vórtice",
		"Desbloquea el Vórtice.", VORTEX_TOWER, ICON_VORTEX,
		&"elemental", _polar(12, 680), [&"brittle_slow"]
	))
	nodes.append(_new_stat(
		&"vortex_range", "Alcance de Vórtice",
		"+15% de rango del Vórtice por nivel.",
		&"elemental", _polar(16, 845), [&"tower_vortex"],
		["vortex"], StatId.RANGE, 0.15, 2, [5, 8], ICON_UPG_RANGE,
		UpgradeData.NodeKind.NOTABLE, 2
	))

	# --- Rama Sureste: tactico (Maestría Global, Mina & Soporte) ---
	nodes.append(_reuse(&"tower_damage", &"tactico", _polar(54, 195), []))
	nodes.append(_reuse(&"tower_range", &"tactico", _polar(38, 365), [&"tower_damage"]))
	nodes.append(_new_effect(
		&"crit_chance", "Golpe crítico",
		"+8% de probabilidad de golpe crítico (x1.75) por nivel.",
		&"tactico", _polar(70, 365), [&"tower_damage"],
		&"crit_chance", 0.08, 3, [3, 5, 8], ICON_UPG_DAMAGE, UpgradeData.NodeKind.NOTABLE, 2
	))
	nodes.append(_new_tower_unlock(
		&"tower_mine", "Mina Arcana",
		"Desbloquea la Mina Arcana.", MINE_TOWER, ICON_MINE,
		&"tactico", _polar(66, 540), [&"crit_chance"]
	))
	nodes.append(_new_effect(
		&"mine_gold", "Veta rica",
		"+25% de oro por oleada de la Mina Arcana por nivel.",
		&"tactico", _polar(78, 705), [&"tower_mine"],
		&"mine_extra_gold", 0.25, 3, [3, 5, 8], ICON_UPG_GOLD,
		UpgradeData.NodeKind.NOTABLE, 2
	))
	nodes.append(_new_stat(
		&"mine_damage", "Daño de Mina",
		"+15% de daño de la Mina Arcana por nivel.",
		&"tactico", _polar(54, 705), [&"tower_mine"],
		["mine"], StatId.DAMAGE, 0.15, 2, [4, 7], ICON_MINE,
		UpgradeData.NodeKind.NOTABLE, 2
	))
	nodes.append(_new_tower_unlock(
		&"tower_support", "Torre de Soporte",
		"Desbloquea la Torre de Soporte.", SUPPORT_TOWER, ICON_SUPPORT,
		&"tactico", _polar(36, 540), [&"tower_range"]
	))
	nodes.append(_new_stat(
		&"support_range", "Alcance de Soporte",
		"+15% de rango de la Torre de Soporte por nivel.",
		&"tactico", _polar(34, 705), [&"tower_support"],
		["support"], StatId.RANGE, 0.15, 2, [5, 8], ICON_UPG_RANGE,
		UpgradeData.NodeKind.NOTABLE, 2
	))

	return nodes


## Clona uno de los .tres existentes y lo reubica en el lienzo unificado.
static func _reuse(
	id: StringName, sector: StringName, pos: Vector2, prereqs: Array[StringName]
) -> UpgradeData:
	var node := (EXISTING[id] as UpgradeData).duplicate() as UpgradeData
	node.branch = sector
	node.sector = sector
	node.tree_pos = pos
	node.prerequisites = prereqs
	node.required_branch_points = 0
	return node


static func _new_tower_unlock(
	id: StringName, display_name: String, desc: String, tower: TowerData, icon: Texture2D,
	sector: StringName, pos: Vector2, prereqs: Array[StringName]
) -> UpgradeData:
	var node := UpgradeData.new()
	node.id = id
	node.display_name = display_name
	node.description = desc
	node.target = UpgradeData.Target.TOWER
	node.node_kind = UpgradeData.NodeKind.TOWER_UNLOCK
	node.unlocks_tower = tower
	node.icon = icon
	node.branch = sector
	node.sector = sector
	node.tree_pos = pos
	node.tier = 1 if prereqs.is_empty() else 2
	node.prerequisites = prereqs
	node.required_branch_points = 0
	node.max_level = 1
	node.base_cost = 0
	node.value_per_level = 0.0
	return node


static func _new_effect(
	id: StringName, display_name: String, desc: String, sector: StringName, pos: Vector2,
	prereqs: Array[StringName], effect_key: StringName, value_per_level: float, max_level: int,
	level_costs: Array[int], icon: Texture2D, node_kind: UpgradeData.NodeKind, tier: int
) -> UpgradeData:
	var node := _new_node(id, display_name, desc, sector, pos, prereqs, icon, node_kind, tier)
	node.effect_key = effect_key
	node.value_per_level = value_per_level
	node.max_level = max_level
	node.base_cost = level_costs[0]
	node.level_costs = level_costs
	return node


static func _new_stat(
	id: StringName, display_name: String, desc: String, sector: StringName, pos: Vector2,
	prereqs: Array[StringName], target_tags: Array[String], stat: int, value_per_level: float,
	max_level: int, level_costs: Array[int], icon: Texture2D, node_kind: UpgradeData.NodeKind,
	tier: int
) -> UpgradeData:
	var node := _new_node(id, display_name, desc, sector, pos, prereqs, icon, node_kind, tier)
	node.target = UpgradeData.Target.TOWER
	node.target_tags = target_tags
	node.stat = stat
	node.mode = Modifier.Mode.PCT_ADD
	node.value_per_level = value_per_level
	node.max_level = max_level
	node.base_cost = level_costs[0]
	node.level_costs = level_costs
	return node


static func _new_node(
	id: StringName, display_name: String, desc: String, sector: StringName, pos: Vector2,
	prereqs: Array[StringName], icon: Texture2D, node_kind: UpgradeData.NodeKind, tier: int
) -> UpgradeData:
	var node := UpgradeData.new()
	node.id = id
	node.display_name = display_name
	node.description = desc
	node.icon = icon
	node.branch = sector
	node.sector = sector
	node.tree_pos = pos
	node.tier = tier
	node.node_kind = node_kind
	node.prerequisites = prereqs
	node.required_branch_points = 0
	return node

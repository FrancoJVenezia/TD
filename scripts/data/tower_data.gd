class_name TowerData extends Resource

enum Delivery { PROJECTILE, INSTANT, AREA_PULSE, AURA }
enum TargetMode { FIRST, LAST, CLOSEST, STRONGEST }

@export var id: StringName = &"arrow"
@export var display_name: String = "Torre Básica"
@export_multiline var description: String = ""
@export var tags: Array[String] = ["basic", "single_target", "physical"]

@export_group("Stats base")
@export var damage: float = 10.0
@export var fire_rate: float = 1.0        # ⚠️ DISPAROS POR SEGUNDO
@export var attack_range: float = 6.0
@export var projectile_speed: float = 20.0

@export_group("Combate")
@export var delivery: Delivery = Delivery.PROJECTILE
@export var target_mode: TargetMode = TargetMode.FIRST
@export var splash_radius: float = 0.0    # 0 = sin área

@export_group("Mecánicas especiales")
@export var chain_count: int = 0          # enemigos alcanzados por la cadena eléctrica
@export var chain_radius: float = 3.5      # distancia máxima entre saltos
@export var chain_falloff: float = 0.85    # daño restante por salto
@export var pierce_count: int = 0          # enemigos atravesados por el proyectil
@export var armor_pierce: float = 0.0      # 0..1 de armadura ignorada
@export var dot_dps: float = 0.0           # daño por segundo (corrosión)
@export var dot_duration: float = 0.0
@export var armor_shred: float = 0.0       # armadura quitada temporalmente
@export var armor_shred_duration: float = 0.0
@export var pull_distance: float = 0.0     # metros hacia atrás en el camino
@export var gold_per_wave: int = 0         # oro garantizado al cerrar cada oleada

@export_group("Economía")
@export var cost: int = 50
@export var upgrade_levels: Array[TowerLevelData] = []

@export_group("Efectos")
@export var effects: Array[EffectData] = []

@export_group("Presentación")
@export var model_scene: PackedScene
@export var projectile_scene: PackedScene
@export var icon: Texture2D

@export_group("Desbloqueo")
@export var unlocked_by_default: bool = true
@export var gems_cost: int = 0

class_name LevelData extends Resource

@export var display_name: String = "Nivel 1"
@export var description: String = ""
@export var difficulty: String = "Normal"
@export var preview_texture: Texture2D
@export var scene: PackedScene           # el .tscn del mapa
@export var waves: Array[WaveData] = []
@export var starting_gold: int = 150
@export var base_health: int = 20
@export var time_between_waves: float = 12.0
@export var available_towers: Array[TowerData] = []
@export var music_id: StringName = &"battle"

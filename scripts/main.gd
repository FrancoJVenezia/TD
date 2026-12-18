extends Node

const LEVEL_01_PATH: String = "res://data/levels/level_01.tres"


func _ready() -> void:
	var data: LevelData = load(LEVEL_01_PATH)
	if data != null:
		GameState.start_level(data)

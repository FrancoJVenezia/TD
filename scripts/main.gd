extends Node

const LEVEL_01_PATH: String = "res://data/levels/level_01.tres"

@onready var _defeat_screen: EndScreen = $UI/DefeatScreen
@onready var _victory_screen: EndScreen = $UI/VictoryScreen
@onready var _menu_screen: Control = $UI/MenuScreen
@onready var _upgrades_screen: Control = $UI/UpgradesScreen
@onready var _play_button: Button = $UI/MenuScreen/Panel/VBox/PlayButton
@onready var _menu_upgrades_button: Button = $UI/MenuScreen/Panel/VBox/UpgradesButton
@onready var _upgrades_back_button: Button = $UI/UpgradesScreen/Panel/VBox/BackButton

var _level_data: LevelData


func _ready() -> void:
	_level_data = load(LEVEL_01_PATH)
	GameState.state_changed.connect(_on_state_changed)
	_defeat_screen.retry_pressed.connect(GameState.restart_level)
	_defeat_screen.menu_pressed.connect(GameState.quit_to_menu)
	_defeat_screen.upgrades_pressed.connect(_open_upgrades)
	_victory_screen.retry_pressed.connect(GameState.restart_level)
	_victory_screen.menu_pressed.connect(GameState.quit_to_menu)
	_victory_screen.upgrades_pressed.connect(_open_upgrades)
	_play_button.pressed.connect(_play)
	_menu_upgrades_button.pressed.connect(_open_upgrades)
	_upgrades_back_button.pressed.connect(GameState.quit_to_menu)
	_play()


func _play() -> void:
	if _level_data != null:
		GameState.start_level(_level_data)


func _open_upgrades() -> void:
	GameState.change_state(GameState.State.META_SHOP)


func _on_state_changed(_from: int, to: int) -> void:
	_defeat_screen.hide_screen()
	_victory_screen.hide_screen()
	_menu_screen.visible = to == GameState.State.MENU
	_upgrades_screen.visible = to == GameState.State.META_SHOP

	match to:
		GameState.State.DEFEAT:
			_defeat_screen.show_result("Derrota", _defeat_detail())
		GameState.State.VICTORY:
			_victory_screen.show_result("¡Victoria!", _victory_detail())


func _defeat_detail() -> String:
	var wm := GameState.get_wave_manager()
	if wm == null:
		return ""
	return "Llegaste a la oleada %d · +%d gems" % [wm.current_index + 1, wm.get_earned_gems()]


func _victory_detail() -> String:
	var wm := GameState.get_wave_manager()
	if wm == null:
		return ""
	return "Completaste las %d oleadas · +%d gems" % [wm.level_data.waves.size(), wm.get_earned_gems()]

extends Node

## Raíz del juego. Conecta las pantallas de UI con GameState y arranca en MENU.

const LEVEL_PATHS: Array[String] = [
	"res://data/levels/level_01.tres",
	"res://data/levels/level_02.tres",
	"res://data/levels/level_03.tres",
]

@export var levels: Array[LevelData] = []

@onready var _backdrop_3d: MenuBackdrop3D = $MenuBackdrop3D
@onready var _menu_screen: MenuScreen = $UI/MenuScreen
@onready var _level_select_screen: LevelSelectScreen = $UI/LevelSelectScreen
@onready var _pause_screen: PauseScreen = $UI/PauseScreen
@onready var _defeat_screen: EndScreen = $UI/DefeatScreen
@onready var _victory_screen: EndScreen = $UI/VictoryScreen
@onready var _upgrades_screen: UpgradesScreen = $UI/UpgradesScreen


func _ready() -> void:
	if levels.is_empty():
		for path in LEVEL_PATHS:
			if ResourceLoader.exists(path):
				var lv := load(path) as LevelData
				if lv != null:
					levels.append(lv)
	_level_select_screen.set_levels(levels)

	GameState.state_changed.connect(_on_state_changed)

	_menu_screen.play_pressed.connect(GameState.go_to_level_select)
	_menu_screen.upgrades_pressed.connect(GameState.open_meta_shop)
	_menu_screen.quit_pressed.connect(_quit_game)
	_menu_screen.focus_item_changed.connect(_backdrop_3d.set_focus_preset)

	_level_select_screen.level_selected.connect(GameState.start_level)
	_level_select_screen.back_pressed.connect(GameState.quit_to_menu)

	_pause_screen.resume_pressed.connect(func() -> void: TimeControl.pause(false))
	_pause_screen.retry_pressed.connect(GameState.restart_level)
	_pause_screen.level_select_pressed.connect(GameState.go_to_level_select)
	_pause_screen.menu_pressed.connect(GameState.quit_to_menu)

	_defeat_screen.retry_pressed.connect(GameState.restart_level)
	_defeat_screen.menu_pressed.connect(GameState.quit_to_menu)
	_defeat_screen.upgrades_pressed.connect(GameState.open_meta_shop)
	_defeat_screen.level_select_pressed.connect(GameState.go_to_level_select)

	_victory_screen.retry_pressed.connect(GameState.restart_level)
	_victory_screen.menu_pressed.connect(GameState.quit_to_menu)
	_victory_screen.upgrades_pressed.connect(GameState.open_meta_shop)
	_victory_screen.level_select_pressed.connect(GameState.go_to_level_select)
	_victory_screen.endless_pressed.connect(GameState.continue_endless)

	_upgrades_screen.back_pressed.connect(GameState.close_meta_shop)

	# El juego siempre inicia en el menú principal, nunca directo en un nivel.
	_on_state_changed(GameState.current, GameState.current)


func _quit_game() -> void:
	MetaProgress.save_game()
	get_tree().quit()


func _on_state_changed(_from: int, to: int) -> void:
	_menu_screen.visible = false
	_level_select_screen.visible = false
	_pause_screen.visible = false
	_defeat_screen.hide_screen()
	_victory_screen.hide_screen()
	_upgrades_screen.visible = false

	# El diorama 3D solo corre cuando no hay un nivel 3D activo.
	var show_diorama := to in [
		GameState.State.MENU,
		GameState.State.LEVEL_SELECT,
		GameState.State.META_SHOP,
	] and GameState.get_level() == null
	_backdrop_3d.set_active(show_diorama)

	match to:
		GameState.State.MENU:
			_menu_screen.show_menu()
		GameState.State.LEVEL_SELECT:
			_level_select_screen.show_select()
		GameState.State.PAUSED:
			_pause_screen.show_pause()
		GameState.State.META_SHOP:
			_upgrades_screen.show_shop()
		GameState.State.DEFEAT:
			_defeat_screen.show_result("DERROTA", _defeat_detail())
		GameState.State.VICTORY:
			_victory_screen.show_result("¡VICTORIA!", _victory_detail(), true)


func _defeat_detail() -> String:
	var wm := GameState.get_wave_manager()
	if wm == null:
		return ""
	if wm.is_endless_mode():
		return "Caíste en el Infinito · Oleada %d · Gemas ganadas: +%d" % [
			wm.current_index + 1,
			wm.get_earned_gems(),
		]
	return "Llegaste a la oleada %d de %d · Gemas ganadas: +%d" % [
		wm.current_index + 1,
		wm.level_data.waves.size(),
		wm.get_earned_gems(),
	]


func _victory_detail() -> String:
	var wm := GameState.get_wave_manager()
	if wm == null:
		return ""
	return "Completaste las %d oleadas · Gemas ganadas: +%d" % [
		wm.level_data.waves.size(),
		wm.get_earned_gems(),
	]

extends Node

## Raíz del juego. Conecta las pantallas de UI con GameState y arranca en MENU.

const LEVEL_PATHS: Array[String] = [
	"res://data/levels/level_01.tres",
	"res://data/levels/level_02.tres",
	"res://data/levels/level_03.tres",
]

@export var levels: Array[LevelData] = []

@onready var _ui_layer: CanvasLayer = $UI
@onready var _backdrop_3d: MenuBackdrop3D = $MenuBackdrop3D
@onready var _menu_screen: MenuScreen = $UI/MenuScreen
@onready var _level_select_screen: LevelSelectScreen = $UI/LevelSelectScreen
@onready var _pause_screen: PauseScreen = $UI/PauseScreen
@onready var _defeat_screen: EndScreen = $UI/DefeatScreen
@onready var _victory_screen: EndScreen = $UI/VictoryScreen
@onready var _upgrades_screen: UpgradesScreen = $UI/UpgradesScreen
@onready var _options_screen: OptionsScreen = $UI/OptionsScreen

var _transitioning: bool = false
var _options_return_screen: Control = null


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
	_menu_screen.options_pressed.connect(_open_options_from.bind(_menu_screen))
	_menu_screen.quit_pressed.connect(_quit_game)
	_menu_screen.focus_item_changed.connect(_backdrop_3d.set_focus_preset)

	_level_select_screen.level_selected.connect(_on_level_selected)
	_level_select_screen.back_pressed.connect(_on_level_select_back)
	_level_select_screen.upgrades_pressed.connect(GameState.open_meta_shop)

	_pause_screen.resume_pressed.connect(func() -> void: TimeControl.pause(false))
	_pause_screen.options_pressed.connect(_open_options_from.bind(_pause_screen))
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
	_options_screen.closed.connect(_on_options_closed)

	# El juego siempre inicia en el menú principal, nunca directo en un nivel.
	_on_state_changed(GameState.current, GameState.current)


func _open_options_from(screen: Control) -> void:
	_options_return_screen = screen
	if screen != null:
		screen.visible = false
	_options_screen.open()


func _on_options_closed() -> void:
	if _options_return_screen != null and is_instance_valid(_options_return_screen):
		_options_return_screen.visible = true
	_options_return_screen = null


func _quit_game() -> void:
	MetaProgress.save_game()
	get_tree().quit()


func _on_level_select_back() -> void:
	if _transitioning:
		return
	GameState.quit_to_menu()


## Expande la imagen de preview del mapa hasta cubrir la pantalla, carga el nivel
## real detrás sin tirones visuales y hace crossfade suave al mapa 3D.
func _on_level_selected(level_data: LevelData, preview_rect: Rect2) -> void:
	if _transitioning:
		return
	if (
		level_data == null
		or level_data.preview_texture == null
		or preview_rect.size.x <= 0.0
		or preview_rect.size.y <= 0.0
	):
		GameState.start_level(level_data)
		return

	_transitioning = true

	var overlay := TextureRect.new()
	overlay.texture = level_data.preview_texture
	overlay.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	overlay.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	overlay.clip_contents = true
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.position = preview_rect.position
	overlay.size = preview_rect.size
	overlay.modulate = Color.WHITE
	_ui_layer.add_child(overlay)

	# Fase 1: expandir el preview hasta cubrir todo el viewport.
	var viewport_size := get_viewport().get_visible_rect().size
	var expand_tween := create_tween().set_parallel(true)
	expand_tween.tween_property(overlay, "position", Vector2.ZERO, 0.42)\
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	expand_tween.tween_property(overlay, "size", viewport_size, 0.42)\
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	expand_tween.tween_property(_level_select_screen, "modulate:a", 0.0, 0.22)\
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	await expand_tween.finished

	# Fase 2: instanciar el nivel real detrás del overlay quieto (sin cortes en la animación).
	GameState.start_level(level_data)
	_level_select_screen.modulate.a = 1.0
	await get_tree().process_frame
	await get_tree().process_frame

	# Fase 3: revelar suavemente el nivel 3D real alineado debajo.
	var reveal_tween := create_tween()
	reveal_tween.tween_property(overlay, "modulate:a", 0.0, 0.28)\
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	await reveal_tween.finished

	overlay.queue_free()
	_transitioning = false


func _on_state_changed(_from: int, to: int) -> void:
	_menu_screen.visible = false
	_level_select_screen.visible = false
	_pause_screen.visible = false
	_defeat_screen.hide_screen()
	_victory_screen.hide_screen()
	_upgrades_screen.visible = false
	_options_screen.visible = false
	_options_return_screen = null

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

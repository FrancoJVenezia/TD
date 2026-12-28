class_name PauseScreen extends Control

## Menú de pausa. Vive en la UI de Main (process_mode ALWAYS) para responder
## mientras el árbol está pausado. Solo emite intenciones.

signal resume_pressed
signal options_pressed
signal retry_pressed
signal level_select_pressed
signal menu_pressed

@onready var _resume_button: Button = $Center/Card/VBox/ResumeButton
@onready var _options_button: Button = $Center/Card/VBox/OptionsButton
@onready var _retry_button: Button = $Center/Card/VBox/RetryButton
@onready var _level_select_button: Button = $Center/Card/VBox/LevelSelectButton
@onready var _menu_button: Button = $Center/Card/VBox/MenuButton


func _ready() -> void:
	visible = false
	_resume_button.pressed.connect(func() -> void: resume_pressed.emit())
	_options_button.pressed.connect(func() -> void: options_pressed.emit())
	_retry_button.pressed.connect(func() -> void: retry_pressed.emit())
	_level_select_button.pressed.connect(func() -> void: level_select_pressed.emit())
	_menu_button.pressed.connect(func() -> void: menu_pressed.emit())


func show_pause() -> void:
	visible = true

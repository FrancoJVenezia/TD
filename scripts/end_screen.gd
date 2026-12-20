class_name EndScreen extends Control

## Pantalla compartida de fin de partida (Derrota / Victoria).

signal retry_pressed
signal menu_pressed
signal upgrades_pressed
signal level_select_pressed
signal endless_pressed

@onready var _title: Label = $Center/Panel/VBox/Title
@onready var _detail: Label = $Center/Panel/VBox/Detail
@onready var _retry: Button = $Center/Panel/VBox/RetryButton
@onready var _menu: Button = $Center/Panel/VBox/MenuButton
@onready var _upgrades: Button = $Center/Panel/VBox/UpgradesButton
@onready var _level_select: Button = $Center/Panel/VBox/LevelSelectButton
## Solo la pantalla de victoria tiene el botón de continuar en infinito.
@onready var _continue: Button = get_node_or_null("Center/Panel/VBox/ContinueButton") as Button


func _ready() -> void:
	visible = false
	_retry.pressed.connect(func() -> void: retry_pressed.emit())
	_menu.pressed.connect(func() -> void: menu_pressed.emit())
	_upgrades.pressed.connect(func() -> void: upgrades_pressed.emit())
	_level_select.pressed.connect(func() -> void: level_select_pressed.emit())
	if _continue != null:
		_continue.pressed.connect(func() -> void: endless_pressed.emit())


func show_result(title: String, detail: String, can_continue: bool = false) -> void:
	_title.text = title
	_detail.text = detail
	if _continue != null:
		_continue.visible = can_continue
	visible = true


func hide_screen() -> void:
	visible = false

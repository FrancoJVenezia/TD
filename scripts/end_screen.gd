class_name EndScreen extends Control

## Pantalla compartida de fin de partida (Derrota / Victoria).

signal retry_pressed
signal menu_pressed
signal upgrades_pressed
signal level_select_pressed

@onready var _title: Label = $Center/Panel/VBox/Title
@onready var _detail: Label = $Center/Panel/VBox/Detail
@onready var _retry: Button = $Center/Panel/VBox/RetryButton
@onready var _menu: Button = $Center/Panel/VBox/MenuButton
@onready var _upgrades: Button = $Center/Panel/VBox/UpgradesButton
@onready var _level_select: Button = $Center/Panel/VBox/LevelSelectButton


func _ready() -> void:
	visible = false
	_retry.pressed.connect(func() -> void: retry_pressed.emit())
	_menu.pressed.connect(func() -> void: menu_pressed.emit())
	_upgrades.pressed.connect(func() -> void: upgrades_pressed.emit())
	_level_select.pressed.connect(func() -> void: level_select_pressed.emit())


func show_result(title: String, detail: String) -> void:
	_title.text = title
	_detail.text = detail
	visible = true
	_retry.grab_focus()


func hide_screen() -> void:
	visible = false

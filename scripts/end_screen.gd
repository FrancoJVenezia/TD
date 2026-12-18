class_name EndScreen extends Control

signal retry_pressed
signal menu_pressed
signal upgrades_pressed

@onready var _title: Label = $Panel/VBox/Title
@onready var _detail: Label = $Panel/VBox/Detail
@onready var _retry: Button = $Panel/VBox/RetryButton
@onready var _menu: Button = $Panel/VBox/MenuButton
@onready var _upgrades: Button = $Panel/VBox/UpgradesButton


func _ready() -> void:
	visible = false
	_retry.pressed.connect(func() -> void: retry_pressed.emit())
	_menu.pressed.connect(func() -> void: menu_pressed.emit())
	_upgrades.pressed.connect(func() -> void: upgrades_pressed.emit())


func show_result(title: String, detail: String) -> void:
	_title.text = title
	_detail.text = detail
	visible = true


func hide_screen() -> void:
	visible = false

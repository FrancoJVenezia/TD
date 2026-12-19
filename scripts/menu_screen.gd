class_name MenuScreen extends Control

## Menú principal. Solo presenta opciones: Main decide el flujo del juego.

signal play_pressed
signal upgrades_pressed
signal quit_pressed

@onready var _play_button: Button = $Content/VBox/PlayButton
@onready var _upgrades_button: Button = $Content/VBox/UpgradesButton
@onready var _quit_button: Button = $Content/VBox/QuitButton
@onready var _gems_label: Label = $Content/VBox/GemsPill/HBox/GemsLabel


func _ready() -> void:
	visible = false
	_play_button.pressed.connect(func() -> void: play_pressed.emit())
	_upgrades_button.pressed.connect(func() -> void: upgrades_pressed.emit())
	_quit_button.pressed.connect(func() -> void: quit_pressed.emit())
	Wallet.balance_changed.connect(_on_balance_changed)
	_update_gems()


## Muestra el menú y deja el foco listo para teclado/gamepad.
func show_menu() -> void:
	visible = true
	_play_button.grab_focus()


func _update_gems() -> void:
	_gems_label.text = str(Wallet.get_balance(Wallet.GEMS))


func _on_balance_changed(currency: StringName, _value: int) -> void:
	if currency == Wallet.GEMS:
		_update_gems()

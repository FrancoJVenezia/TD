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
	Wallet.balance_changed.connect(_on_balance_changed)
	MetaProgress.changed.connect(_update_upgrades_button)


func show_result(title: String, detail: String, can_continue: bool = false) -> void:
	_title.text = title
	_detail.text = detail
	if _continue != null:
		_continue.visible = can_continue
	_update_upgrades_button()
	visible = true


## Resalta el acceso al árbol si hay nodos comprables con las gemas actuales.
func _update_upgrades_button() -> void:
	var count := MetaProgress.count_affordable_nodes()
	if count > 0:
		_upgrades.text = "Árbol de Mejoras (+%d)" % count
		_upgrades.theme_type_variation = &"PrimaryFlatButton"
	else:
		_upgrades.text = "Árbol de Mejoras"
		_upgrades.theme_type_variation = &""


func _on_balance_changed(currency: StringName, _value: int) -> void:
	if currency == Wallet.GEMS:
		_update_upgrades_button()


func hide_screen() -> void:
	visible = false

class_name MenuScreen extends Control

## Menú principal minimalista y moderno sobre el diorama 3D en vivo.
## Sin cajas pesadas: tipografía limpia con barra de acento animada y
## desplazamiento sutil al pasar el cursor o enfocar.

signal play_pressed
signal upgrades_pressed
signal options_pressed
signal quit_pressed
signal focus_item_changed(preset: StringName)

@onready var _play_button: Button = $Margin/Layout/NavList/PlayButton
@onready var _upgrades_button: Button = $Margin/Layout/NavList/UpgradesButton
@onready var _options_button: Button = $Margin/Layout/NavList/OptionsButton
@onready var _quit_button: Button = $Margin/Layout/NavList/QuitButton
@onready var _gems_label: Label = $Margin/Layout/Footer/GemsRow/GemsLabel

var _nav_styles_normal: StyleBoxFlat
var _nav_styles_hover: StyleBoxFlat
var _nav_styles_pressed: StyleBoxFlat
var _nav_styles_danger_hover: StyleBoxFlat


func _ready() -> void:
	visible = false
	_build_frameless_styles()
	_setup_nav_button(_play_button, &"play", false)
	_setup_nav_button(_upgrades_button, &"upgrades", false)
	_setup_nav_button(_options_button, &"options", false)
	_setup_nav_button(_quit_button, &"quit", true)

	_play_button.pressed.connect(func() -> void: play_pressed.emit())
	_upgrades_button.pressed.connect(func() -> void: upgrades_pressed.emit())
	_options_button.pressed.connect(func() -> void: options_pressed.emit())
	_quit_button.pressed.connect(func() -> void: quit_pressed.emit())
	Wallet.balance_changed.connect(_on_balance_changed)
	MetaProgress.changed.connect(_update_upgrades_button)
	_update_gems()
	_update_upgrades_button()


## Muestra el menú con entrada suave y foco inicial en Jugar.
func show_menu() -> void:
	visible = true
	_update_gems()
	_update_upgrades_button()
	modulate.a = 0.0
	var tw := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, "modulate:a", 1.0, 0.35)


func _build_frameless_styles() -> void:
	_nav_styles_normal = StyleBoxFlat.new()
	_nav_styles_normal.bg_color = Color(1, 1, 1, 0.0)
	_nav_styles_normal.border_width_left = 2
	_nav_styles_normal.border_color = Color(1, 1, 1, 0.14)
	_nav_styles_normal.content_margin_left = 18
	_nav_styles_normal.content_margin_right = 18
	_nav_styles_normal.content_margin_top = 10
	_nav_styles_normal.content_margin_bottom = 10

	_nav_styles_hover = StyleBoxFlat.new()
	_nav_styles_hover.bg_color = Color(0.96, 0.90, 0.76, 0.09)
	_nav_styles_hover.border_width_left = 4
	_nav_styles_hover.border_color = Color("#F2C265")
	_nav_styles_hover.content_margin_left = 26
	_nav_styles_hover.content_margin_right = 18
	_nav_styles_hover.content_margin_top = 10
	_nav_styles_hover.content_margin_bottom = 10

	_nav_styles_pressed = StyleBoxFlat.new()
	_nav_styles_pressed.bg_color = Color(0.95, 0.76, 0.40, 0.16)
	_nav_styles_pressed.border_width_left = 4
	_nav_styles_pressed.border_color = Color("#FFE09E")
	_nav_styles_pressed.content_margin_left = 28
	_nav_styles_pressed.content_margin_right = 18
	_nav_styles_pressed.content_margin_top = 10
	_nav_styles_pressed.content_margin_bottom = 10

	_nav_styles_danger_hover = _nav_styles_hover.duplicate()
	_nav_styles_danger_hover.bg_color = Color(0.92, 0.34, 0.38, 0.11)
	_nav_styles_danger_hover.border_color = Color("#E86874")


func _setup_nav_button(btn: Button, preset: StringName, is_danger: bool) -> void:
	_apply_nav_styles(btn, is_danger)
	btn.mouse_entered.connect(func() -> void: focus_item_changed.emit(preset))
	btn.focus_entered.connect(func() -> void: focus_item_changed.emit(preset))


func _apply_nav_styles(btn: Button, is_danger: bool) -> void:
	btn.add_theme_stylebox_override("normal", _nav_styles_normal)
	btn.add_theme_stylebox_override("hover", _nav_styles_danger_hover if is_danger else _nav_styles_hover)
	btn.add_theme_stylebox_override("focus", _nav_styles_danger_hover if is_danger else _nav_styles_hover)
	btn.add_theme_stylebox_override("pressed", _nav_styles_pressed)
	btn.add_theme_color_override("font_color", Color("#C4CCD9"))
	btn.add_theme_color_override("font_hover_color", Color("#FFFDF8"))
	btn.add_theme_color_override("font_focus_color", Color("#FFFDF8"))
	btn.add_theme_color_override("font_pressed_color", Color("#F5CE78"))
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND


## Destaca el acceso al árbol cuando hay compras disponibles con las gemas actuales.
func _update_upgrades_button() -> void:
	var count := MetaProgress.count_affordable_nodes()
	if count > 0:
		_upgrades_button.text = "Árbol de Mejoras (+%d)" % count
		_upgrades_button.theme_type_variation = &"PrimaryFlatButton"
		for style_name in ["normal", "hover", "pressed", "focus"]:
			_upgrades_button.remove_theme_stylebox_override(style_name)
		for color_name in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color"]:
			_upgrades_button.remove_theme_color_override(color_name)
	else:
		_upgrades_button.text = "Árbol de Mejoras"
		_upgrades_button.theme_type_variation = &""
		_apply_nav_styles(_upgrades_button, false)


func _update_gems() -> void:
	var count := Wallet.get_balance(Wallet.GEMS)
	_gems_label.text = "%d GEMAS" % count if count != 1 else "1 GEMA"
	_update_upgrades_button()


func _on_balance_changed(currency: StringName, _value: int) -> void:
	if currency == Wallet.GEMS:
		_update_gems()

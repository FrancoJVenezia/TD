class_name LevelSelectScreen extends Control

## Selector de niveles: una tarjeta por LevelData con preview, info y botón.
## Main le pasa la lista de niveles que conoce.

signal level_selected(level_data: LevelData)
signal back_pressed

@export var levels: Array[LevelData] = []

@onready var _cards: HBoxContainer = $Margin/VBox/CardsScroll/Cards
@onready var _gems_label: Label = $Margin/VBox/Header/GemsPill/HBox/GemsLabel
@onready var _back_button: Button = $Margin/VBox/Footer/BackButton


func _ready() -> void:
	visible = false
	_back_button.pressed.connect(func() -> void: back_pressed.emit())
	Wallet.balance_changed.connect(_on_balance_changed)
	_update_gems()
	_rebuild_cards()


func show_select() -> void:
	visible = true
	_update_gems()
	if _cards.get_child_count() > 0:
		var first_btn := _cards.get_child(0).find_child("*", true, false)
		for child in _cards.get_child(0).find_children("*", "Button", true, false):
			if child is Button:
				(child as Button).grab_focus()
				return
	_back_button.grab_focus()


## Main es el dueño de la lista de niveles: se la inyecta al arrancar.
func set_levels(new_levels: Array[LevelData]) -> void:
	levels = new_levels
	if is_node_ready():
		_rebuild_cards()


func _rebuild_cards() -> void:
	for child in _cards.get_children():
		_cards.remove_child(child)
		child.queue_free()
	for level in levels:
		if level != null:
			_cards.add_child(_make_card(level))


func _make_card(level: LevelData) -> PanelContainer:
	var card := PanelContainer.new()
	card.theme_type_variation = &"CardPanel"
	card.custom_minimum_size = Vector2(340, 0)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	card.add_child(vbox)

	var preview := TextureRect.new()
	preview.custom_minimum_size = Vector2(310, 174)
	preview.texture = level.preview_texture
	preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	preview.clip_contents = true
	vbox.add_child(preview)

	var name_label := Label.new()
	name_label.text = level.display_name
	name_label.add_theme_font_size_override("font_size", 24)
	vbox.add_child(name_label)

	var badge := Label.new()
	badge.text = "%s · %d oleadas" % [level.difficulty, level.waves.size()]
	badge.add_theme_color_override("font_color", Color("#F0C66B"))
	vbox.add_child(badge)

	var description := Label.new()
	description.text = level.description
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	description.size_flags_vertical = Control.SIZE_EXPAND_FILL
	description.modulate = Color(0.78, 0.82, 0.88)
	vbox.add_child(description)

	var play := Button.new()
	play.text = "Jugar mapa"
	play.theme_type_variation = &"PrimaryButton"
	play.custom_minimum_size = Vector2(0, 44)
	play.pressed.connect(_on_level_pressed.bind(level))
	vbox.add_child(play)
	return card


func _on_level_pressed(level: LevelData) -> void:
	level_selected.emit(level)


func _update_gems() -> void:
	_gems_label.text = str(Wallet.get_balance(Wallet.GEMS))


func _on_balance_changed(currency: StringName, _value: int) -> void:
	if currency == Wallet.GEMS:
		_update_gems()

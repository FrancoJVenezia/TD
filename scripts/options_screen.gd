class_name OptionsScreen extends Control

## Menú de opciones (video, audio y calidad de partículas).
## Vive en la UI de Main con process_mode ALWAYS: se abre desde el menú principal
## o desde la pausa y aplica los cambios en vivo a través del autoload Settings.

signal closed

@onready var _screen_mode_option: OptionButton = $Center/Card/Margin/VBox/ScreenModeRow/ScreenModeOption
@onready var _resolution_option: OptionButton = $Center/Card/Margin/VBox/ResolutionRow/ResolutionOption
@onready var _particles_option: OptionButton = $Center/Card/Margin/VBox/ParticlesRow/ParticlesOption
@onready var _master_slider: HSlider = $Center/Card/Margin/VBox/MasterRow/MasterSlider
@onready var _master_value: Label = $Center/Card/Margin/VBox/MasterRow/MasterValue
@onready var _music_slider: HSlider = $Center/Card/Margin/VBox/MusicRow/MusicSlider
@onready var _music_value: Label = $Center/Card/Margin/VBox/MusicRow/MusicValue
@onready var _sfx_slider: HSlider = $Center/Card/Margin/VBox/SfxRow/SfxSlider
@onready var _sfx_value: Label = $Center/Card/Margin/VBox/SfxRow/SfxValue
@onready var _reset_button: Button = $Center/Card/Margin/VBox/Buttons/ResetButton
@onready var _back_button: Button = $Center/Card/Margin/VBox/Buttons/BackButton

var _resolution_presets: Array[Vector2i] = []
var _syncing: bool = false


func _ready() -> void:
	visible = false
	_populate_choices()
	_connect_signals()
	_sync_from_settings()


## Escape cierra las opciones sin propagar la acción (evita despausar desde TimeControl).
func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()


## Sincroniza con Settings, muestra la pantalla y le da el foco a Volver.
func open() -> void:
	_populate_resolution_choices()
	_sync_from_settings()
	visible = true
	modulate.a = 0.0
	var tw := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, "modulate:a", 1.0, 0.18)
	_back_button.grab_focus()


## Persiste los ajustes, oculta la pantalla y avisa a Main para restaurar el origen.
func close() -> void:
	if not visible:
		return
	Settings.save_settings()
	visible = false
	modulate.a = 1.0
	closed.emit()


func _populate_choices() -> void:
	_screen_mode_option.clear()
	_screen_mode_option.add_item("Ventana")
	_screen_mode_option.add_item("Sin bordes")
	_screen_mode_option.add_item("Pantalla completa")

	_particles_option.clear()
	_particles_option.add_item("Desactivadas")
	_particles_option.add_item("Bajas")
	_particles_option.add_item("Medias")
	_particles_option.add_item("Altas")

	_populate_resolution_choices()


func _populate_resolution_choices() -> void:
	_resolution_presets = Settings.get_available_resolutions()
	_resolution_option.clear()
	for res: Vector2i in _resolution_presets:
		_resolution_option.add_item("%d × %d" % [res.x, res.y])


func _connect_signals() -> void:
	_screen_mode_option.item_selected.connect(_on_screen_mode_selected)
	_resolution_option.item_selected.connect(_on_resolution_selected)
	_particles_option.item_selected.connect(_on_particles_selected)
	_master_slider.value_changed.connect(_on_master_changed)
	_music_slider.value_changed.connect(_on_music_changed)
	_sfx_slider.value_changed.connect(_on_sfx_changed)
	_sfx_slider.drag_ended.connect(_on_sfx_drag_ended)
	_reset_button.pressed.connect(_on_reset_pressed)
	_back_button.pressed.connect(close)


func _sync_from_settings() -> void:
	_syncing = true

	_screen_mode_option.select(
		clampi(
			Settings.window_mode,
			Settings.WINDOW_MODE_WINDOWED,
			Settings.WINDOW_MODE_FULLSCREEN
		)
	)
	_resolution_option.disabled = Settings.window_mode != Settings.WINDOW_MODE_WINDOWED

	var res_index := _resolution_presets.find(Settings.resolution)
	if res_index == -1:
		_resolution_presets.append(Settings.resolution)
		_resolution_option.add_item(
			"%d × %d" % [Settings.resolution.x, Settings.resolution.y]
		)
		res_index = _resolution_presets.size() - 1
	_resolution_option.select(res_index)

	_particles_option.select(
		clampi(
			Settings.particle_quality,
			Settings.PARTICLE_QUALITY_DISABLED,
			Settings.PARTICLE_QUALITY_HIGH
		)
	)

	_master_slider.set_value_no_signal(roundf(Settings.master_volume * 100.0))
	_music_slider.set_value_no_signal(roundf(Settings.music_volume * 100.0))
	_sfx_slider.set_value_no_signal(roundf(Settings.sfx_volume * 100.0))
	_update_volume_labels()

	_syncing = false


func _update_volume_labels() -> void:
	_master_value.text = "%d%%" % roundi(_master_slider.value)
	_music_value.text = "%d%%" % roundi(_music_slider.value)
	_sfx_value.text = "%d%%" % roundi(_sfx_slider.value)


func _on_screen_mode_selected(index: int) -> void:
	if _syncing:
		return
	Settings.window_mode = clampi(
		index, Settings.WINDOW_MODE_WINDOWED, Settings.WINDOW_MODE_FULLSCREEN
	)
	Settings.apply_video()
	_resolution_option.disabled = Settings.window_mode != Settings.WINDOW_MODE_WINDOWED
	Settings.save_settings()


func _on_resolution_selected(index: int) -> void:
	if _syncing or index < 0 or index >= _resolution_presets.size():
		return
	Settings.resolution = _resolution_presets[index]
	Settings.apply_video()
	Settings.save_settings()


func _on_particles_selected(index: int) -> void:
	if _syncing:
		return
	Settings.particle_quality = index
	Settings.save_settings()


func _on_master_changed(value: float) -> void:
	if _syncing:
		return
	Settings.master_volume = value / 100.0
	_master_value.text = "%d%%" % roundi(value)
	Settings.apply_audio()


func _on_music_changed(value: float) -> void:
	if _syncing:
		return
	Settings.music_volume = value / 100.0
	_music_value.text = "%d%%" % roundi(value)
	Settings.apply_audio()


func _on_sfx_changed(value: float) -> void:
	if _syncing:
		return
	Settings.sfx_volume = value / 100.0
	_sfx_value.text = "%d%%" % roundi(value)
	Settings.apply_audio()


func _on_sfx_drag_ended(_value_changed: bool) -> void:
	if _syncing:
		return
	AudioManager.play_sfx(&"ui_click", -6.0, 0.98, 1.04, 0)


func _on_reset_pressed() -> void:
	Settings.reset_to_defaults()
	_sync_from_settings()

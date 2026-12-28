extends Node

## Opciones de video, audio y calidad de partículas del juego.
## Persiste en user://settings.cfg y aplica los cambios en vivo sobre
## DisplayServer, buses de AudioServer y partículas del grupo "quality_particles".

signal settings_changed
signal particles_quality_changed(quality: int)
signal audio_settings_changed

const SETTINGS_PATH: String = "user://settings.cfg"

const WINDOW_MODE_WINDOWED: int = 0
const WINDOW_MODE_BORDERLESS: int = 1
const WINDOW_MODE_FULLSCREEN: int = 2

const PARTICLE_QUALITY_DISABLED: int = 0
const PARTICLE_QUALITY_LOW: int = 1
const PARTICLE_QUALITY_MEDIUM: int = 2
const PARTICLE_QUALITY_HIGH: int = 3

const DEFAULT_WINDOW_MODE: int = WINDOW_MODE_WINDOWED
const DEFAULT_RESOLUTION: Vector2i = Vector2i(1280, 720)
const DEFAULT_PARTICLE_QUALITY: int = PARTICLE_QUALITY_HIGH
const DEFAULT_MASTER_VOLUME: float = 1.0
const DEFAULT_MUSIC_VOLUME: float = 0.85
const DEFAULT_SFX_VOLUME: float = 1.0

const BASE_RESOLUTIONS: Array[Vector2i] = [
	Vector2i(1280, 720),
	Vector2i(1366, 768),
	Vector2i(1600, 900),
	Vector2i(1920, 1080),
	Vector2i(2560, 1440),
]

const PARTICLE_GROUP: StringName = &"quality_particles"
const BASE_AMOUNT_META: StringName = &"base_amount"

var window_mode: int = DEFAULT_WINDOW_MODE
var resolution: Vector2i = DEFAULT_RESOLUTION
var particle_quality: int = DEFAULT_PARTICLE_QUALITY:
	set(value):
		var clamped := clampi(value, PARTICLE_QUALITY_DISABLED, PARTICLE_QUALITY_HIGH)
		if particle_quality == clamped:
			return
		particle_quality = clamped
		apply_particles()

var master_volume: float = DEFAULT_MASTER_VOLUME
var music_volume: float = DEFAULT_MUSIC_VOLUME
var sfx_volume: float = DEFAULT_SFX_VOLUME


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	load_settings()
	apply_all()


func load_settings() -> void:
	_set_defaults()
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK:
		return

	window_mode = clampi(
		int(cfg.get_value("video", "window_mode", DEFAULT_WINDOW_MODE)),
		WINDOW_MODE_WINDOWED,
		WINDOW_MODE_FULLSCREEN
	)
	var res_value: Variant = cfg.get_value("video", "resolution", DEFAULT_RESOLUTION)
	if res_value is Vector2i:
		var loaded_res: Vector2i = res_value
		resolution = loaded_res
	elif res_value is Vector2:
		var loaded_vec: Vector2 = res_value
		resolution = Vector2i(loaded_vec)
	particle_quality = clampi(
		int(cfg.get_value("particles", "quality", DEFAULT_PARTICLE_QUALITY)),
		PARTICLE_QUALITY_DISABLED,
		PARTICLE_QUALITY_HIGH
	)
	master_volume = clampf(
		float(cfg.get_value("audio", "master_volume", DEFAULT_MASTER_VOLUME)), 0.0, 1.0
	)
	music_volume = clampf(
		float(cfg.get_value("audio", "music_volume", DEFAULT_MUSIC_VOLUME)), 0.0, 1.0
	)
	sfx_volume = clampf(
		float(cfg.get_value("audio", "sfx_volume", DEFAULT_SFX_VOLUME)), 0.0, 1.0
	)


func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("video", "window_mode", window_mode)
	cfg.set_value("video", "resolution", resolution)
	cfg.set_value("particles", "quality", particle_quality)
	cfg.set_value("audio", "master_volume", master_volume)
	cfg.set_value("audio", "music_volume", music_volume)
	cfg.set_value("audio", "sfx_volume", sfx_volume)
	var err := cfg.save(SETTINGS_PATH)
	if err != OK:
		push_warning("Settings: no se pudo guardar %s (error %d)" % [SETTINGS_PATH, err])


func apply_all() -> void:
	apply_video()
	apply_audio()
	apply_particles()
	settings_changed.emit()


func apply_video() -> void:
	if DisplayServer.get_name() == "headless":
		return

	match window_mode:
		WINDOW_MODE_BORDERLESS:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		WINDOW_MODE_FULLSCREEN:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)
		_:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			var screen := DisplayServer.window_get_current_screen()
			var screen_size := DisplayServer.screen_get_size(screen)
			var target := resolution
			if screen_size.x > 0 and screen_size.y > 0:
				target.x = mini(target.x, screen_size.x)
				target.y = mini(target.y, screen_size.y)
			DisplayServer.window_set_size(target)
			if screen_size.x > 0 and screen_size.y > 0:
				var screen_pos := DisplayServer.screen_get_position(screen)
				var offset := Vector2i(Vector2(screen_size - target) * 0.5)
				DisplayServer.window_set_position(screen_pos + offset)


func apply_audio() -> void:
	_apply_bus_volume(&"Master", master_volume)
	_apply_bus_volume(&"Music", music_volume)
	_apply_bus_volume(&"SFX", sfx_volume)
	audio_settings_changed.emit()


func _apply_bus_volume(bus_name: StringName, volume: float) -> void:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx == -1:
		return
	var clamped := clampf(volume, 0.0, 1.0)
	AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(clamped, 0.001)))
	AudioServer.set_bus_mute(idx, clamped <= 0.001)


func apply_particles() -> void:
	if is_inside_tree():
		for node in get_tree().get_nodes_in_group(PARTICLE_GROUP):
			if node != null and is_instance_valid(node):
				_apply_particles_to_node(node)
	particles_quality_changed.emit(particle_quality)


func get_particle_multiplier() -> float:
	match particle_quality:
		PARTICLE_QUALITY_DISABLED:
			return 0.0
		PARTICLE_QUALITY_LOW:
			return 0.35
		PARTICLE_QUALITY_MEDIUM:
			return 0.7
		_:
			return 1.0


func particles_enabled() -> bool:
	return particle_quality > PARTICLE_QUALITY_DISABLED


func register_particles(node: Node, base_amount: int = -1) -> void:
	if node == null or not is_instance_valid(node):
		return

	if base_amount >= 0:
		node.set_meta(BASE_AMOUNT_META, base_amount)
	elif not node.has_meta(BASE_AMOUNT_META):
		var detected := _get_particle_amount(node)
		if detected >= 0:
			node.set_meta(BASE_AMOUNT_META, detected)

	if node.is_inside_tree() and not node.is_in_group(PARTICLE_GROUP):
		node.add_to_group(PARTICLE_GROUP)

	_apply_particles_to_node(node)


func get_available_resolutions() -> Array[Vector2i]:
	var presets: Array[Vector2i] = []
	presets.append_array(BASE_RESOLUTIONS)
	if DisplayServer.get_name() != "headless":
		var native := DisplayServer.screen_get_size()
		if native.x > 0 and native.y > 0 and not presets.has(native):
			presets.append(native)
	if not presets.has(resolution):
		presets.append(resolution)
	return presets


func reset_to_defaults() -> void:
	_set_defaults()
	apply_all()
	save_settings()


func _set_defaults() -> void:
	window_mode = DEFAULT_WINDOW_MODE
	resolution = DEFAULT_RESOLUTION
	particle_quality = DEFAULT_PARTICLE_QUALITY
	master_volume = DEFAULT_MASTER_VOLUME
	music_volume = DEFAULT_MUSIC_VOLUME
	sfx_volume = DEFAULT_SFX_VOLUME


func _get_particle_amount(node: Node) -> int:
	if node is GPUParticles3D:
		return (node as GPUParticles3D).amount
	if node is CPUParticles3D:
		return (node as CPUParticles3D).amount
	return -1


func _apply_particles_to_node(node: Node) -> void:
	var mult := get_particle_multiplier()
	var enabled := particles_enabled()

	if node is GPUParticles3D:
		var gpu := node as GPUParticles3D
		var gpu_base := int(gpu.get_meta(BASE_AMOUNT_META, maxi(1, gpu.amount)))
		gpu.amount = maxi(1, int(round(float(gpu_base) * mult)))
		gpu.emitting = enabled
		gpu.visible = enabled
	elif node is CPUParticles3D:
		var cpu := node as CPUParticles3D
		var cpu_base := int(cpu.get_meta(BASE_AMOUNT_META, maxi(1, cpu.amount)))
		cpu.amount = maxi(1, int(round(float(cpu_base) * mult)))
		cpu.emitting = enabled
		cpu.visible = enabled

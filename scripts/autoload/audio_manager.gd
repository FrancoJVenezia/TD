extends Node

## Gestor de audio de Bastión Arcano.
## Reproduce SFX generados con IA local (OGG Vorbis) y música ambiental/combate con crossfade.
## Se suscribe a EventBus para desacoplar completamente el audio del combate y la UI.

const POOL_SIZE: int = 32
const BASE_SFX_DB: float = -7.0
const BGM_MENU_DB: float = -15.0
const BGM_BATTLE_DB: float = -16.0
const BGM_PAUSED_DB: float = -23.0

## Tomas extra de cada audio: "sfx_x.ogg" + "sfx_x_b.ogg" + "sfx_x_c.ogg" (las que existan).
const VARIANT_SUFFIXES: Array[String] = ["", "_b", "_c"]

## Compensación de volumen: las tomas conservan su dinámica y promedian más bajo.
const SFX_TRIM_DB: Dictionary = {
	&"arrow": 6.0, &"cannon": 4.5, &"frost": 6.0, &"alchemist": 3.4,
	&"tesla": 2.1, &"ballista": 6.0, &"mine": 6.0, &"vortex": 2.9,
	&"build": 6.0, &"upgrade": 5.1, &"coin": 4.2, &"death": 6.0,
	&"base_hit": 6.0, &"wave": 3.2, &"victory": 5.9, &"defeat": 5.3,
	&"ui_click": 4.2,
}

const SFX_PATHS: Dictionary = {
	&"arrow": "res://assets/audio/sfx/sfx_arrow.ogg",
	&"cannon": "res://assets/audio/sfx/sfx_cannon.ogg",
	&"frost": "res://assets/audio/sfx/sfx_frost.ogg",
	&"alchemist": "res://assets/audio/sfx/sfx_alchemist.ogg",
	&"tesla": "res://assets/audio/sfx/sfx_tesla.ogg",
	&"ballista": "res://assets/audio/sfx/sfx_ballista.ogg",
	&"mine": "res://assets/audio/sfx/sfx_mine.ogg",
	&"vortex": "res://assets/audio/sfx/sfx_vortex.ogg",
	&"build": "res://assets/audio/sfx/sfx_build.ogg",
	&"upgrade": "res://assets/audio/sfx/sfx_upgrade.ogg",
	&"coin": "res://assets/audio/sfx/sfx_coin.ogg",
	&"death": "res://assets/audio/sfx/sfx_death.ogg",
	&"base_hit": "res://assets/audio/sfx/sfx_base_hit.ogg",
	&"wave": "res://assets/audio/sfx/sfx_wave.ogg",
	&"victory": "res://assets/audio/sfx/sfx_victory.ogg",
	&"defeat": "res://assets/audio/sfx/sfx_defeat.ogg",
	&"ui_click": "res://assets/audio/sfx/sfx_ui_click.ogg",
}

const BGM_PATHS: Dictionary = {
	&"menu": "res://assets/audio/music/bgm_menu.ogg",
	&"battle": "res://assets/audio/music/bgm_battle.ogg",
	&"level_01": "res://assets/audio/music/bgm_level_01.ogg",
	&"level_02": "res://assets/audio/music/bgm_level_02.ogg",
	&"level_03": "res://assets/audio/music/bgm_level_03.ogg",
}

var _players: Array[AudioStreamPlayer] = []
var _next_player: int = 0
var _sfx: Dictionary = {}
var _bgm: Dictionary = {}
var _last_play_ms: Dictionary = {}

var _bgm_player: AudioStreamPlayer
var _current_bgm: StringName = &""
var _bgm_tween: Tween


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS

	_ensure_audio_buses()

	for _i in POOL_SIZE:
		var p := AudioStreamPlayer.new()
		p.bus = &"SFX"
		p.volume_db = BASE_SFX_DB
		add_child(p)
		_players.append(p)

	_bgm_player = AudioStreamPlayer.new()
	_bgm_player.bus = &"Music"
	_bgm_player.volume_db = -40.0
	add_child(_bgm_player)
	_bgm_player.finished.connect(_on_bgm_finished)

	# Evita que muchos disparos juntos saturen la salida.
	var limiter := AudioEffectHardLimiter.new()
	limiter.ceiling_db = -0.5
	AudioServer.add_bus_effect(AudioServer.get_bus_index(&"Master"), limiter)

	_load_streams()
	Settings.apply_audio()

	EventBus.tower_fired.connect(_on_tower_fired)
	EventBus.tower_placed.connect(func(_t: Node) -> void: play_sfx(&"build", 1.5, 0.95, 1.05))
	EventBus.tower_upgraded.connect(func(_t: Node) -> void: play_sfx(&"upgrade", 1.0, 0.97, 1.04))
	EventBus.tower_sold.connect(func(_t: Node) -> void: play_sfx(&"coin", 0.0, 0.95, 1.06))
	EventBus.enemy_died.connect(func(_e: Variant, _tags: Array) -> void: play_sfx(&"death", -3.5, 0.88, 1.14, 65))
	EventBus.enemy_reached_base.connect(func(_e: Enemy) -> void: play_sfx(&"base_hit", 2.0, 0.92, 1.03, 90))
	EventBus.wave_started.connect(func(_idx: int) -> void: play_sfx(&"wave", 0.5, 0.97, 1.03))
	EventBus.game_state_changed.connect(_on_state_changed)

	# Escucha clicks en botones de UI de forma ligera y global.
	get_tree().node_added.connect(_on_node_added)
	_hook_existing_buttons(get_tree().root)

	# Inicia el tema de menú si el juego arranca en menú.
	call_deferred("_sync_music_for_state", GameState.current)


func _ensure_audio_buses() -> void:
	for bus_name: StringName in [&"Music", &"SFX"]:
		if AudioServer.get_bus_index(bus_name) != -1:
			continue
		AudioServer.add_bus()
		var idx := AudioServer.bus_count - 1
		AudioServer.set_bus_name(idx, bus_name)
		AudioServer.set_bus_send(idx, &"Master")


func _load_streams() -> void:
	for id: StringName in SFX_PATHS:
		var takes := _load_variants(SFX_PATHS[id])
		if takes.is_empty():
			continue
		var randomizer := AudioStreamRandomizer.new()
		randomizer.playback_mode = AudioStreamRandomizer.PLAYBACK_RANDOM_NO_REPEATS
		for take: AudioStream in takes:
			randomizer.add_stream(-1, take)
		_sfx[id] = randomizer

	for id: StringName in BGM_PATHS:
		var tracks := _load_variants(BGM_PATHS[id])
		if tracks.is_empty():
			continue
		for track: AudioStream in tracks:
			if track is AudioStreamOggVorbis:
				# Con varias versiones no se loopea: al terminar una sigue la otra.
				(track as AudioStreamOggVorbis).loop = tracks.size() == 1
		_bgm[id] = tracks


func _load_variants(base_path: String) -> Array[AudioStream]:
	var result: Array[AudioStream] = []
	for suffix: String in VARIANT_SUFFIXES:
		var path := base_path.get_basename() + suffix + "." + base_path.get_extension()
		if ResourceLoader.exists(path):
			var stream := load(path) as AudioStream
			if stream != null:
				result.append(stream)
	return result


func play_sfx(
	id: StringName,
	db_offset: float = 0.0,
	pitch_min: float = 1.0,
	pitch_max: float = 1.0,
	min_gap_ms: int = 25
) -> void:
	if not _sfx.has(id):
		return
	var now := Time.get_ticks_msec()
	var prev: int = _last_play_ms.get(id, 0)
	if now - prev < min_gap_ms:
		return
	_last_play_ms[id] = now

	var player := _players[_next_player]
	_next_player = (_next_player + 1) % POOL_SIZE
	player.stream = _sfx[id]
	player.volume_db = BASE_SFX_DB + db_offset + float(SFX_TRIM_DB.get(id, 0.0))
	player.pitch_scale = randf_range(pitch_min, pitch_max)
	player.play()


func play_bgm(track_id: StringName, target_db: float) -> void:
	if not _bgm.has(track_id):
		return
	if _current_bgm == track_id and _bgm_player.playing:
		_fade_bgm_to(target_db, 0.35)
		return

	_current_bgm = track_id
	var tracks: Array[AudioStream] = _bgm[track_id]
	var stream: AudioStream = tracks.pick_random()
	if _bgm_tween != null and _bgm_tween.is_running():
		_bgm_tween.kill()

	if _bgm_player.playing:
		_bgm_tween = create_tween()
		_bgm_tween.tween_property(_bgm_player, "volume_db", -38.0, 0.35)
		_bgm_tween.tween_callback(func() -> void:
			_bgm_player.stream = stream
			_bgm_player.play()
		)
		_bgm_tween.tween_property(_bgm_player, "volume_db", target_db, 0.55)
	else:
		_bgm_player.stream = stream
		_bgm_player.volume_db = -36.0
		_bgm_player.play()
		_fade_bgm_to(target_db, 0.65)


func _on_bgm_finished() -> void:
	if not _bgm.has(_current_bgm):
		return
	var tracks: Array[AudioStream] = _bgm[_current_bgm]
	_bgm_player.stream = tracks[(tracks.find(_bgm_player.stream) + 1) % tracks.size()]
	_bgm_player.play()


func _fade_bgm_to(target_db: float, duration: float) -> void:
	if _bgm_tween != null and _bgm_tween.is_running():
		_bgm_tween.kill()
	_bgm_tween = create_tween()
	_bgm_tween.tween_property(_bgm_player, "volume_db", target_db, duration)


func _on_tower_fired(tower: Node) -> void:
	var t := tower as Tower
	if t == null or t.data == null:
		return
	match t.data.id:
		&"arrow":
			play_sfx(&"arrow", -3.0, 0.94, 1.10, 50)
		&"cannon":
			play_sfx(&"cannon", 1.5, 0.90, 1.04, 80)
		&"frost":
			play_sfx(&"frost", -1.5, 0.94, 1.08, 85)
		&"alchemist":
			play_sfx(&"alchemist", -1.0, 0.93, 1.07, 75)
		&"tesla":
			play_sfx(&"tesla", -1.5, 0.94, 1.12, 65)
		&"ballista":
			play_sfx(&"ballista", 0.5, 0.94, 1.05, 75)
		&"mine":
			play_sfx(&"mine", -2.0, 0.95, 1.07, 90)
		&"vortex":
			play_sfx(&"vortex", 0.0, 0.92, 1.05, 110)
		_:
			if t.data.delivery == TowerData.Delivery.AREA_PULSE:
				play_sfx(&"cannon", 0.0, 0.92, 1.04, 80)
			else:
				play_sfx(&"arrow", -3.0, 0.95, 1.08, 55)


func _on_state_changed(_from: int, to: int) -> void:
	if to == GameState.State.VICTORY:
		_fade_bgm_to(-32.0, 0.3)
		play_sfx(&"victory", 2.5, 1.0, 1.0, 100)
	elif to == GameState.State.DEFEAT:
		_fade_bgm_to(-32.0, 0.3)
		play_sfx(&"defeat", 2.5, 1.0, 1.0, 100)
	_sync_music_for_state(to)


func _sync_music_for_state(state: int) -> void:
	match state:
		GameState.State.MENU, GameState.State.LEVEL_SELECT, GameState.State.META_SHOP:
			play_bgm(&"menu", BGM_MENU_DB)
		GameState.State.PLAYING:
			var track_id: StringName = &"battle"
			if GameState.current_level_data != null and _bgm.has(GameState.current_level_data.music_id):
				track_id = GameState.current_level_data.music_id
			play_bgm(track_id, BGM_BATTLE_DB)
		GameState.State.PAUSED:
			if _bgm_player.playing:
				_fade_bgm_to(BGM_PAUSED_DB, 0.25)


func _hook_existing_buttons(root: Node) -> void:
	if root is BaseButton:
		_connect_button(root as BaseButton)
	for child in root.get_children():
		_hook_existing_buttons(child)


func _on_node_added(node: Node) -> void:
	if node is BaseButton:
		_connect_button(node as BaseButton)


func _connect_button(btn: BaseButton) -> void:
	var cb := Callable(self, "_on_ui_button_pressed")
	if not btn.pressed.is_connected(cb):
		btn.pressed.connect(cb)


func _on_ui_button_pressed() -> void:
	play_sfx(&"ui_click", -4.5, 0.96, 1.06, 40)

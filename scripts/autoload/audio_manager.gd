extends Node

## Gestor liviano de efectos de sonido procedurales (sin depender de .wav externos).
## Se suscribe a EventBus para reproducir SFX desacoplados del combate y la UI.

const SAMPLE_RATE: int = 22050
const POOL_SIZE: int = 10

var _players: Array[AudioStreamPlayer] = []
var _next_player: int = 0
var _sfx: Dictionary = {}
var _last_play_ms: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in POOL_SIZE:
		var p := AudioStreamPlayer.new()
		p.volume_db = -10.0
		add_child(p)
		_players.append(p)

	_build_streams()

	EventBus.tower_fired.connect(_on_tower_fired)
	EventBus.tower_placed.connect(func(_t: Node) -> void: play_sfx(&"build", 0.0, 0.96, 1.06))
	EventBus.tower_upgraded.connect(func(_t: Node) -> void: play_sfx(&"upgrade", 1.0, 0.98, 1.04))
	EventBus.tower_sold.connect(func(_t: Node) -> void: play_sfx(&"coin", -1.0, 0.95, 1.05))
	EventBus.enemy_died.connect(func(_e: Variant, _tags: Array) -> void: play_sfx(&"death", -4.0, 0.9, 1.15, 55))
	EventBus.enemy_reached_base.connect(func(_e: Enemy) -> void: play_sfx(&"base_hit", 1.0, 0.92, 1.02, 80))
	EventBus.wave_started.connect(func(_idx: int) -> void: play_sfx(&"wave", -2.0, 0.98, 1.02))
	EventBus.game_state_changed.connect(_on_state_changed)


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
	player.volume_db = -10.0 + db_offset
	player.pitch_scale = randf_range(pitch_min, pitch_max)
	player.play()


func _on_tower_fired(tower: Node) -> void:
	var t := tower as Tower
	if t == null or t.data == null:
		return
	if t.data.delivery == TowerData.Delivery.PROJECTILE:
		play_sfx(&"arrow", -5.0, 0.94, 1.12, 45)
	elif t.data.delivery == TowerData.Delivery.AREA_PULSE:
		if t.data.damage <= 0.0:
			play_sfx(&"frost", -3.0, 0.95, 1.08, 70)
		else:
			play_sfx(&"cannon", 1.5, 0.88, 1.02, 70)
	else:
		play_sfx(&"arrow", -4.0, 0.95, 1.08, 45)


func _on_state_changed(_from: int, to: int) -> void:
	if to == GameState.State.VICTORY:
		play_sfx(&"victory", 2.0)
	elif to == GameState.State.DEFEAT:
		play_sfx(&"defeat", 2.0)


func _build_streams() -> void:
	_sfx[&"arrow"] = _synth_sweep(0.09, 680.0, 260.0, 0.35, 0.25)
	_sfx[&"cannon"] = _synth_sweep(0.24, 150.0, 42.0, 0.65, 0.65)
	_sfx[&"frost"] = _synth_chord(0.22, [880.0, 1318.5, 1760.0], 0.32)
	_sfx[&"build"] = _synth_chord(0.18, [330.0, 440.0, 659.2], 0.42)
	_sfx[&"upgrade"] = _synth_chord(0.28, [440.0, 554.4, 659.2, 880.0], 0.42)
	_sfx[&"coin"] = _synth_chord(0.15, [1046.5, 1568.0], 0.38)
	_sfx[&"death"] = _synth_sweep(0.11, 340.0, 110.0, 0.32, 0.3)
	_sfx[&"base_hit"] = _synth_sweep(0.26, 190.0, 65.0, 0.65, 0.2)
	_sfx[&"wave"] = _synth_chord(0.32, [261.6, 329.6, 392.0], 0.4)
	_sfx[&"victory"] = _synth_chord(0.55, [523.2, 659.2, 784.0, 1046.5], 0.48)
	_sfx[&"defeat"] = _synth_chord(0.55, [220.0, 207.6, 174.6], 0.48)


func _synth_sweep(dur: float, f0: float, f1: float, amp: float, noise_mix: float) -> AudioStreamWAV:
	var n := int(SAMPLE_RATE * dur)
	var data := PackedByteArray()
	data.resize(n * 2)
	var phase := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = int(f0 * 17.0)
	for i in n:
		var t := float(i) / float(n)
		var env := (1.0 - t) * (1.0 - t)
		var freq := lerpf(f0, f1, t)
		phase += TAU * freq / float(SAMPLE_RATE)
		var sig := sin(phase) * (1.0 - noise_mix) + rng.randf_range(-1.0, 1.0) * noise_mix
		var sample := clampi(int(sig * env * amp * 32767.0), -32768, 32767)
		data.encode_s16(i * 2, sample)
	return _make_wav(data)


func _synth_chord(dur: float, freqs: Array, amp: float) -> AudioStreamWAV:
	var n := int(SAMPLE_RATE * dur)
	var data := PackedByteArray()
	data.resize(n * 2)
	var inv := 1.0 / maxf(1.0, float(freqs.size()))
	for i in n:
		var t := float(i) / float(n)
		var attack := minf(1.0, t * 18.0)
		var env := attack * (1.0 - t) * (1.0 - t)
		var sec := float(i) / float(SAMPLE_RATE)
		var sig := 0.0
		for f in freqs:
			sig += sin(TAU * float(f) * sec)
		var sample := clampi(int(sig * inv * env * amp * 32767.0), -32768, 32767)
		data.encode_s16(i * 2, sample)
	return _make_wav(data)


func _make_wav(pcm16: PackedByteArray) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = pcm16
	return wav

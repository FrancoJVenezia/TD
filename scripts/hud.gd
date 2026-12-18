extends CanvasLayer

## HUD: todo se actualiza por señal. La única excepción es el countdown,
## que escribe el label solo cuando cambia el segundo entero.

const SPEEDS: Array[float] = [1.0, 2.0, 3.0]

@onready var _health_label: Label = $Margin/Root/TopBar/HealthLabel
@onready var _gold_label: Label = $Margin/Root/TopBar/GoldLabel
@onready var _wave_label: Label = $Margin/Root/TopBar/WaveLabel
@onready var _next_wave_button: Button = $Margin/Root/BottomBar/NextWaveButton
@onready var _speed_button: Button = $Margin/Root/BottomBar/SpeedButton

var _health: Health
var _last_countdown: int = -1
var _speed_index: int = 0


func _ready() -> void:
	visible = false
	Wallet.balance_changed.connect(_on_balance_changed)
	EventBus.wave_started.connect(_on_wave_started)
	GameState.state_changed.connect(_on_state_changed)
	_next_wave_button.pressed.connect(_on_next_wave_pressed)
	_speed_button.pressed.connect(_on_speed_pressed)
	_gold_label.text = "💰 %d" % Wallet.get_balance(Wallet.GOLD)
	_next_wave_button.text = "Siguiente oleada"
	_next_wave_button.disabled = true


func _process(_delta: float) -> void:
	var wm := GameState.get_wave_manager()
	if wm == null:
		return
	_next_wave_button.disabled = GameState.current != GameState.State.PLAYING
	if not wm.is_waiting_next_wave():
		if _last_countdown != -1:
			_last_countdown = -1
			_next_wave_button.text = "Siguiente oleada"
		return
	var seconds := int(ceil(wm.get_between_waves_time_left()))
	if seconds != _last_countdown:
		_last_countdown = seconds
		_next_wave_button.text = "Siguiente oleada (%ds)" % seconds


func _on_state_changed(_from: int, to: int) -> void:
	visible = to in [
		GameState.State.PLAYING, GameState.State.PAUSED,
		GameState.State.DEFEAT, GameState.State.VICTORY,
	]
	if to != GameState.State.PLAYING:
		return

	Engine.time_scale = 1.0
	_speed_index = 0
	_speed_button.text = "x1"
	_connect_level_health()
	var level := GameState.get_level()
	if level != null:
		_update_health(level.health.current)
		_wave_label.text = "Oleada %d / %d" % [
			level.wave_manager.current_index + 1,
			level.wave_manager.level_data.waves.size(),
		]


func _connect_level_health() -> void:
	if is_instance_valid(_health) and _health.damaged.is_connected(_on_base_damaged):
		_health.damaged.disconnect(_on_base_damaged)
	var level := GameState.get_level()
	_health = level.health if level != null else null
	if _health != null:
		_health.damaged.connect(_on_base_damaged)


func _update_health(value: float) -> void:
	_health_label.text = "❤ %d" % int(value)


func _on_base_damaged(_amount: float, current: float) -> void:
	_update_health(current)


func _on_balance_changed(currency: StringName, value: int) -> void:
	if currency == Wallet.GOLD:
		_gold_label.text = "💰 %d" % value


func _on_wave_started(index: int) -> void:
	var wm := GameState.get_wave_manager()
	if wm == null or wm.level_data == null:
		return
	_wave_label.text = "Oleada %d / %d" % [index + 1, wm.level_data.waves.size()]


func _on_next_wave_pressed() -> void:
	var wm := GameState.get_wave_manager()
	if wm != null:
		wm.start_next_wave()


func _on_speed_pressed() -> void:
	_speed_index = (_speed_index + 1) % SPEEDS.size()
	Engine.time_scale = SPEEDS[_speed_index]
	_speed_button.text = "x%d" % int(SPEEDS[_speed_index])

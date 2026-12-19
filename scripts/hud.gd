extends CanvasLayer

## HUD en partida: actualizado por señales. El único polling liviano es el
## countdown entre oleadas (actualiza el texto solo al cambiar el segundo).

@onready var _health_label: Label = $Margin/Root/TopBar/HealthPill/HBox/HealthLabel
@onready var _gold_label: Label = $Margin/Root/TopBar/GoldPill/HBox/GoldLabel
@onready var _gems_label: Label = $Margin/Root/TopBar/GemsPill/HBox/GemsLabel
@onready var _wave_label: Label = $Margin/Root/TopBar/WavePill/HBox/WaveLabel
@onready var _speed_button: Button = $Margin/Root/TopBar/SpeedButton
@onready var _pause_button: Button = $Margin/Root/TopBar/PauseButton
@onready var _next_wave_button: Button = $Margin/Root/BottomBar/WaveBox/NextWaveButton
@onready var _next_wave_preview: PanelContainer = $Margin/Root/BottomBar/WaveBox/NextWavePreview
@onready var _preview_label: Label = $Margin/Root/BottomBar/WaveBox/NextWavePreview/PreviewLabel
@onready var _boss_bar: PanelContainer = $BossBar
@onready var _boss_name: Label = $BossBar/VBox/BossName
@onready var _boss_health_bar: ProgressBar = $BossBar/VBox/BossHealth
@onready var _boss_hp_label: Label = $BossBar/VBox/BossHpLabel

var _health: Health
var _last_countdown: int = -1
var _boss_enemy: Enemy
var _boss_health: Health


func _ready() -> void:
	visible = false
	_boss_bar.visible = false
	_next_wave_preview.visible = false
	Wallet.balance_changed.connect(_on_balance_changed)
	EventBus.wave_started.connect(_on_wave_started)
	EventBus.enemy_spawned.connect(_on_enemy_spawned)
	EventBus.enemy_died.connect(_on_boss_died)
	EventBus.enemy_reached_base.connect(_on_boss_reached_base)
	GameState.state_changed.connect(_on_state_changed)
	TimeControl.speed_changed.connect(_on_speed_changed)
	_next_wave_button.pressed.connect(_on_next_wave_pressed)
	_speed_button.pressed.connect(TimeControl.cycle_speed)
	_pause_button.pressed.connect(TimeControl.toggle_pause)
	_gold_label.text = str(Wallet.get_balance(Wallet.GOLD))
	_gems_label.text = str(Wallet.get_balance(Wallet.GEMS))
	_on_speed_changed(TimeControl.get_speed())
	_next_wave_button.text = "Siguiente oleada"
	_next_wave_button.disabled = true


func _process(_delta: float) -> void:
	if not visible:
		return
	var wm := GameState.get_wave_manager()
	if wm == null or wm.level_data == null:
		return
	var has_next := wm.current_index + 1 < wm.level_data.waves.size()
	var can_trigger := GameState.current == GameState.State.PLAYING and has_next
	_next_wave_button.visible = has_next
	_next_wave_button.disabled = not can_trigger

	if not wm.is_waiting_next_wave():
		if _last_countdown != -1:
			_last_countdown = -1
			_next_wave_button.text = "Adelantar oleada"
		_update_next_wave_preview(wm)
		return

	var seconds := int(ceil(wm.get_between_waves_time_left()))
	if seconds != _last_countdown:
		_last_countdown = seconds
		_next_wave_button.text = "Siguiente oleada (%ds)" % seconds
	_update_next_wave_preview(wm)


func _on_state_changed(_from: int, to: int) -> void:
	visible = to in [GameState.State.PLAYING, GameState.State.PAUSED]
	_boss_bar.visible = to == GameState.State.PLAYING and _is_boss_alive()
	if to != GameState.State.PLAYING:
		return

	_connect_level_health()
	_gold_label.text = str(Wallet.get_balance(Wallet.GOLD))
	_gems_label.text = str(Wallet.get_balance(Wallet.GEMS))
	var level := GameState.get_level()
	if level != null:
		_update_health(level.health.current)
		_wave_label.text = "Oleada %d / %d" % [
			maxi(1, level.wave_manager.current_index + 1),
			level.wave_manager.level_data.waves.size(),
		]
		_update_next_wave_preview(level.wave_manager)


func _connect_level_health() -> void:
	if is_instance_valid(_health) and _health.damaged.is_connected(_on_base_damaged):
		_health.damaged.disconnect(_on_base_damaged)
	var level := GameState.get_level()
	_health = level.health if level != null else null
	if _health != null:
		_health.damaged.connect(_on_base_damaged)


func _update_health(value: float) -> void:
	_health_label.text = str(int(value))


func _on_base_damaged(_amount: float, current: float) -> void:
	_update_health(current)


func _on_balance_changed(currency: StringName, value: int) -> void:
	if currency == Wallet.GOLD:
		_gold_label.text = str(value)
	elif currency == Wallet.GEMS:
		_gems_label.text = str(value)


func _on_wave_started(index: int) -> void:
	var wm := GameState.get_wave_manager()
	if wm == null or wm.level_data == null:
		return
	_wave_label.text = "Oleada %d / %d" % [index + 1, wm.level_data.waves.size()]
	_update_next_wave_preview(wm)


func _update_next_wave_preview(wm: WaveManager) -> void:
	var next_idx := wm.current_index + 1
	if wm.level_data == null or next_idx >= wm.level_data.waves.size():
		_next_wave_preview.visible = false
		return
	var next_wave: WaveData = wm.level_data.waves[next_idx]
	if next_wave == null or next_wave.groups.is_empty():
		_next_wave_preview.visible = false
		return
	var parts: Array[String] = []
	for grp in next_wave.groups:
		if grp != null and grp.enemy_data != null:
			parts.append("%d× %s" % [grp.count, grp.enemy_data.display_name])
	if parts.is_empty():
		_next_wave_preview.visible = false
		return
	var prefix := "Jefe · " if next_wave.is_boss_wave else "Próx: "
	_preview_label.text = prefix + ", ".join(parts)
	_next_wave_preview.visible = true


func _on_next_wave_pressed() -> void:
	var wm := GameState.get_wave_manager()
	if wm != null:
		wm.start_next_wave()


func _on_speed_changed(value: float) -> void:
	var mult := int(value)
	_speed_button.text = "x%d" % mult
	_speed_button.theme_type_variation = &"PrimaryButton" if mult > 1 else &""


# --- Barra de vida del boss ---

func _on_enemy_spawned(enemy: Node) -> void:
	var boss := enemy as Enemy
	if boss == null or not boss.is_boss():
		return
	_show_boss_bar(boss)


func _show_boss_bar(boss: Enemy) -> void:
	if not is_instance_valid(boss) or not is_instance_valid(boss.health):
		return
	if is_instance_valid(_boss_health) and _boss_health.damaged.is_connected(_on_boss_damaged):
		_boss_health.damaged.disconnect(_on_boss_damaged)
	_boss_enemy = boss
	_boss_health = boss.health
	_boss_name.text = boss.data.display_name
	_boss_health_bar.max_value = _boss_health.max_health
	_update_boss_health(_boss_health.current)
	_boss_health.damaged.connect(_on_boss_damaged)
	_boss_bar.visible = GameState.current == GameState.State.PLAYING


func _update_boss_health(current: float) -> void:
	_boss_health_bar.value = current
	_boss_hp_label.text = "%d / %d HP" % [int(current), int(_boss_health_bar.max_value)]


func _on_boss_damaged(_amount: float, current: float) -> void:
	_update_boss_health(current)


func _on_boss_died(enemy: Node, _killer_tags: Array) -> void:
	if enemy == _boss_enemy:
		_hide_boss_bar()


func _on_boss_reached_base(enemy: Enemy) -> void:
	if enemy == _boss_enemy:
		_hide_boss_bar()


func _is_boss_alive() -> bool:
	return is_instance_valid(_boss_enemy) and is_instance_valid(_boss_health) \
		and _boss_health.is_alive()


func _hide_boss_bar() -> void:
	if is_instance_valid(_boss_health) and _boss_health.damaged.is_connected(_on_boss_damaged):
		_boss_health.damaged.disconnect(_on_boss_damaged)
	_boss_enemy = null
	_boss_health = null
	_boss_bar.visible = false

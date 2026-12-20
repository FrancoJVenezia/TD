extends CanvasLayer

## HUD en partida: actualizado por señales + pulso luminoso sutil en el CTA
## cuando espera que el jugador inicie o adelante una oleada.

const ICON_PLAY: Texture2D = preload("res://assets/ui/icons/icon_play.svg")

@onready var _health_label: Label = $Margin/Root/TopBar/ResourceBar/HBox/HealthGroup/HealthLabel
@onready var _gold_label: Label = $Margin/Root/TopBar/ResourceBar/HBox/GoldGroup/GoldLabel
@onready var _gems_label: Label = $Margin/Root/TopBar/ResourceBar/HBox/GemsGroup/GemsLabel
@onready var _pause_button: Button = $Margin/Root/TopBar/PauseButton
@onready var _wave_label: Label = $Margin/Root/BottomBar/PacingCluster/WaveInfoPill/VBox/WaveHeader/WaveLabel
@onready var _preview_label: Label = $Margin/Root/BottomBar/PacingCluster/WaveInfoPill/VBox/PreviewLabel
@onready var _next_wave_button: Button = $Margin/Root/BottomBar/PacingCluster/ControlsRow/NextWaveButton
@onready var _speed_button: Button = $Margin/Root/BottomBar/PacingCluster/ControlsRow/SpeedButton
@onready var _boss_bar: PanelContainer = $BossBar
@onready var _boss_name: Label = $BossBar/VBox/BossName
@onready var _boss_health_bar: ProgressBar = $BossBar/VBox/BossHealth
@onready var _boss_hp_label: Label = $BossBar/VBox/BossHpLabel

var _health: Health
var _last_level: Level
var _last_countdown: int = -1
var _boss_enemy: Enemy
var _boss_health: Health
var _pulse_time: float = 0.0
var _cta_pulsing: bool = false


func _ready() -> void:
	visible = false
	_boss_bar.visible = false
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
	_next_wave_button.disabled = true


func _process(delta: float) -> void:
	if not visible:
		return
	var wm := GameState.get_wave_manager()
	if wm == null or wm.level_data == null:
		return

	var total := wm.get_wave_count()
	var has_next := wm.is_endless_mode() or wm.current_index + 1 < total
	var playing := GameState.current == GameState.State.PLAYING
	_next_wave_button.visible = has_next
	_next_wave_button.disabled = not (playing and has_next)

	if wm.is_prep_phase():
		_cta_pulsing = playing
		_next_wave_button.theme_type_variation = &"PrimaryButton"
		_next_wave_button.icon = ICON_PLAY
		_next_wave_button.text = "Iniciar oleada 1"
		_last_countdown = -1
	elif wm.is_waiting_next_wave():
		_cta_pulsing = playing
		_next_wave_button.theme_type_variation = &"PrimaryButton"
		_next_wave_button.icon = ICON_PLAY
		var seconds := int(ceil(wm.get_between_waves_time_left()))
		if seconds != _last_countdown:
			_last_countdown = seconds
			var bonus := wm.get_early_skip_gold()
			_next_wave_button.text = "Siguiente (%ds)  +%d" % [seconds, bonus]
	else:
		_cta_pulsing = false
		_next_wave_button.theme_type_variation = &""
		_next_wave_button.icon = null
		var active_label := "Adelantar (+%d)" % wm.get_early_skip_gold()
		if _last_countdown != -1 or _next_wave_button.text != active_label:
			_last_countdown = -1
			_next_wave_button.text = active_label

	# Brillo pulsante visible en el CTA cuando espera iniciar o adelantar entre oleadas.
	if _cta_pulsing:
		_pulse_time += delta * 3.6
		var wave_p := 0.5 + 0.5 * sin(_pulse_time)
		var boost := 1.0 + wave_p * 0.22
		_next_wave_button.self_modulate = Color(boost, boost, boost, 1.0)
	else:
		_next_wave_button.self_modulate = Color.WHITE


func _on_state_changed(_from: int, to: int) -> void:
	visible = to in [GameState.State.PLAYING, GameState.State.PAUSED]
	if to not in [GameState.State.PLAYING, GameState.State.PAUSED]:
		# Fix bug: limpiar siempre la barra del boss al terminar/salir/reintentar un nivel.
		_hide_boss_bar()
		_last_level = null
		return
	if to != GameState.State.PLAYING:
		_boss_bar.visible = false
		return

	var level := GameState.get_level()
	if level != _last_level:
		_last_level = level
		_hide_boss_bar()
	_boss_bar.visible = _is_boss_alive()

	_connect_level_health()
	_gold_label.text = str(Wallet.get_balance(Wallet.GOLD))
	_gems_label.text = str(Wallet.get_balance(Wallet.GEMS))
	if level != null:
		_update_health(level.health.current)
		_refresh_wave_header(level.wave_manager)


func _connect_level_health() -> void:
	if is_instance_valid(_health):
		if _health.damaged.is_connected(_on_base_damaged):
			_health.damaged.disconnect(_on_base_damaged)
		if _health.healed.is_connected(_on_base_damaged):
			_health.healed.disconnect(_on_base_damaged)
	var level := GameState.get_level()
	_health = level.health if level != null else null
	if _health != null:
		_health.damaged.connect(_on_base_damaged)
		# Regeneración del Árbol de Habilidades: misma firma (amount, current).
		_health.healed.connect(_on_base_damaged)


func _update_health(value: float) -> void:
	_health_label.text = str(int(value))


func _on_base_damaged(_amount: float, current: float) -> void:
	_update_health(current)


func _on_balance_changed(currency: StringName, value: int) -> void:
	if currency == Wallet.GOLD:
		_gold_label.text = str(value)
	elif currency == Wallet.GEMS:
		_gems_label.text = str(value)


func _on_wave_started(_index: int) -> void:
	var wm := GameState.get_wave_manager()
	if wm != null:
		_refresh_wave_header(wm)


func _refresh_wave_header(wm: WaveManager) -> void:
	if wm == null or wm.level_data == null:
		return
	var total := wm.get_wave_count()
	if wm.is_endless_mode():
		# Entre oleadas mostramos la próxima (31, 32...), no la última jugada.
		var shown := wm.current_index + 1
		if wm.is_waiting_next_wave():
			shown += 1
		_wave_label.text = "Infinito · Oleada %d" % shown
	elif wm.is_prep_phase():
		_wave_label.text = "Preparación · 0 / %d" % total
	else:
		_wave_label.text = "Oleada %d / %d" % [wm.current_index + 1, total]
	_update_next_wave_preview(wm)


func _update_next_wave_preview(wm: WaveManager) -> void:
	var next_idx := wm.current_index + 1
	if wm.level_data == null:
		_preview_label.visible = false
		return
	var next_number := next_idx + 1
	var trait_label := wm.get_wave_trait_label(next_number)
	if wm.is_endless_mode() and next_idx >= wm.level_data.waves.size():
		_preview_label.text = "Infinito · Oleada %d" % next_number
		if not trait_label.is_empty():
			_preview_label.text += " · " + trait_label
		_preview_label.visible = true
		return
	if next_idx >= wm.level_data.waves.size():
		_preview_label.text = "Última oleada en curso"
		return
	var next_wave: WaveData = wm.level_data.waves[next_idx]
	if next_wave == null or next_wave.groups.is_empty():
		_preview_label.visible = false
		return
	var parts: Array[String] = []
	for grp in next_wave.groups:
		if grp != null and grp.enemy_data != null:
			parts.append("%d× %s" % [grp.count, grp.enemy_data.display_name])
	if parts.is_empty():
		_preview_label.visible = false
		return
	var prefix := "Oleada 1: " if wm.is_prep_phase() else ("Jefe · " if next_wave.is_boss_wave else "Próx: ")
	_preview_label.text = prefix + ", ".join(parts)
	if not trait_label.is_empty():
		_preview_label.text += " · " + trait_label
	_preview_label.visible = true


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

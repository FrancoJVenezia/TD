extends CanvasLayer

## HUD en partida: actualizado por señales + pulso luminoso sutil en el CTA
## cuando espera que el jugador inicie o adelante una oleada.

const ICON_PLAY: Texture2D = preload("res://assets/ui/icons/icon_play.svg")

@onready var _health_group: Control = $Margin/Root/TopBar/ResourceBar/HBox/HealthGroup
@onready var _health_icon: TextureRect = $Margin/Root/TopBar/ResourceBar/HBox/HealthGroup/Icon
@onready var _health_label: Label = $Margin/Root/TopBar/ResourceBar/HBox/HealthGroup/HealthLabel
@onready var _gold_group: Control = $Margin/Root/TopBar/ResourceBar/HBox/GoldGroup
@onready var _gold_label: Label = $Margin/Root/TopBar/ResourceBar/HBox/GoldGroup/GoldLabel
@onready var _gems_label: Label = $Margin/Root/TopBar/ResourceBar/HBox/GemsGroup/GemsLabel
@onready var _float_layer: Control = $FloatLayer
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
var _gold_last: int = 0
var _low_health: bool = false
var _health_pulse_time: float = 0.0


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
	_gold_last = Wallet.get_balance(Wallet.GOLD)
	_on_speed_changed(TimeControl.get_speed())
	_next_wave_button.disabled = true


func _process(delta: float) -> void:
	if not visible:
		return
	if _low_health:
		_health_pulse_time += delta * 6.0
		_health_label.modulate.a = 0.72 + 0.28 * (0.5 + 0.5 * sin(_health_pulse_time))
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
		_reset_hud_feedback()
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
	_gold_last = Wallet.get_balance(Wallet.GOLD)
	if level != null:
		_update_health(level.health.current)
		_refresh_wave_header(level.wave_manager)


func _connect_level_health() -> void:
	if is_instance_valid(_health):
		if _health.damaged.is_connected(_on_base_damaged):
			_health.damaged.disconnect(_on_base_damaged)
		if _health.healed.is_connected(_on_base_healed):
			_health.healed.disconnect(_on_base_healed)
	var level := GameState.get_level()
	_health = level.health if level != null else null
	if _health != null:
		_health.damaged.connect(_on_base_damaged)
		_health.healed.connect(_on_base_healed)


func _update_health(value: float) -> void:
	_health_label.text = str(int(value))
	var max_hp := _health.max_health if is_instance_valid(_health) else 0.0
	_low_health = max_hp > 0.0 and value / max_hp <= 0.3
	if _low_health:
		_health_label.add_theme_color_override("font_color", Color(1.0, 0.42, 0.45, 1.0))
		_health_icon.modulate = Color(1.0, 0.55, 0.55, 1.0)
	else:
		_health_label.remove_theme_color_override("font_color")
		_health_label.modulate.a = 1.0
		_health_icon.modulate = Color.WHITE


func _on_base_damaged(amount: float, current: float) -> void:
	_update_health(current)
	if not visible:
		return
	_flash_label(_health_label, Color(1.7, 0.55, 0.55, 1.0))
	var dmg := int(round(amount))
	if dmg > 0:
		_spawn_float(_health_group, "-%d" % dmg, Color(1.0, 0.45, 0.45, 1.0))


func _on_base_healed(amount: float, current: float) -> void:
	_update_health(current)
	if not visible:
		return
	_flash_label(_health_label, Color(0.7, 1.5, 0.85, 1.0))
	var heal := int(round(amount))
	if heal > 0:
		_spawn_float(_health_group, "+%d" % heal, Color(0.55, 0.95, 0.68, 1.0))


func _reset_hud_feedback() -> void:
	_low_health = false
	_health_label.modulate.a = 1.0
	_health_label.self_modulate = Color.WHITE
	_health_label.remove_theme_color_override("font_color")
	_health_icon.modulate = Color.WHITE
	_gold_label.self_modulate = Color.WHITE
	if _float_layer != null:
		for child: Node in _float_layer.get_children():
			child.queue_free()


func _flash_label(label: Control, flash: Color, duration: float = 0.35) -> void:
	if label.has_meta(&"flash_tween"):
		var prev := label.get_meta(&"flash_tween") as Tween
		if prev != null and prev.is_valid():
			prev.kill()
	label.self_modulate = flash
	var tw := create_tween()
	tw.tween_property(label, "self_modulate", Color.WHITE, duration) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	label.set_meta(&"flash_tween", tw)


## Etiqueta flotante "+/-X" debajo del grupo de recurso; sube y se desvanece.
func _spawn_float(anchor: Control, text: String, color: Color) -> void:
	if _float_layer == null or not is_instance_valid(anchor):
		return
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", 15)
	lbl.add_theme_color_override("font_color", color)
	lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	lbl.add_theme_constant_override("outline_size", 4)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_float_layer.add_child(lbl)
	var rect := anchor.get_global_rect()
	lbl.size = Vector2(40, 20)
	lbl.position = Vector2(rect.position.x + rect.size.x * 0.5 - 20.0, rect.end.y - 6.0)
	var start_y := lbl.position.y
	var tw := create_tween().set_parallel(true)
	tw.tween_property(lbl, "position:y", start_y + 20.0, 0.75) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.75) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(lbl.queue_free)


func _on_balance_changed(currency: StringName, value: int) -> void:
	if currency == Wallet.GOLD:
		var diff := value - _gold_last
		_gold_last = value
		_gold_label.text = str(value)
		if visible and diff != 0:
			var gain := diff > 0
			if gain:
				_flash_label(_gold_label, Color(1.5, 1.45, 1.15, 1.0))
				_spawn_float(_gold_group, "+%d" % diff, Color(0.55, 0.95, 0.68, 1.0))
			else:
				_flash_label(_gold_label, Color(1.5, 0.7, 0.7, 1.0))
				_spawn_float(_gold_group, "%d" % diff, Color(1.0, 0.5, 0.5, 1.0))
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

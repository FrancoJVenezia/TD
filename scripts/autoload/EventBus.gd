extends Node

# --- Combate ---
@warning_ignore("unused_signal")
signal enemy_spawned(enemy: Node)
@warning_ignore("unused_signal")
signal enemy_died(enemy, killer_tags: Array)
@warning_ignore("unused_signal")
signal enemy_reached_base(enemy: Enemy)
@warning_ignore("unused_signal")
signal base_damaged(current: float, max_hp: float)
@warning_ignore("unused_signal")
signal base_destroyed()
@warning_ignore("unused_signal")
signal tower_placed(tower: Node)
@warning_ignore("unused_signal")
signal tower_upgraded(tower: Node)
@warning_ignore("unused_signal")
signal tower_sold(tower: Node)
@warning_ignore("unused_signal")
signal tower_fired(tower: Node)

# --- Economía ---
@warning_ignore("unused_signal")
signal balance_changed(currency: StringName, value: int)

# --- Oleadas ---
@warning_ignore("unused_signal")
signal wave_started(index: int)
@warning_ignore("unused_signal")
signal wave_cleared(index: int)
@warning_ignore("unused_signal")
signal all_waves_cleared()

# --- Juego ---
@warning_ignore("unused_signal")
signal game_state_changed(from: int, to: int)

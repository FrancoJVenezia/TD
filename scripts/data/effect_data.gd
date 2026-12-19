class_name EffectData extends Resource

## Efecto que una torre aplica a un enemigo (slow, debuff, etc.).
## Se aplica como Modifier al StatBlock del enemigo, con duración.

@export var stat: int = StatId.MOVE_SPEED
@export var mode: Modifier.Mode = Modifier.Mode.PCT_ADD
@export var value: float = -0.4
@export var duration: float = 2.0
## Source del Modifier: efectos con el mismo tag se refrescan, no se acumulan.
@export var source_tag: StringName = &""

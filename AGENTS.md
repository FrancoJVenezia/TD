# TD — guía para agentes

Tower defense 3D en **Godot 4.8** (Forward Plus, Jolt Physics, D3D12 en Windows), escrito en **GDScript**. Usar siempre sintaxis y APIs de Godot 4.8; nunca patrones de Godot 3.

- Editor: `F:\Steam\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe`
- Escena principal: `res://scenes/main.tscn` (flujo completo). Nivel suelto: `res://scenes/levels/level_01.tscn`.

## Ahorro de tokens (obligatorio)
- Respondé corto y en español. Nada de resúmenes, planes largos ni repetir código que no cambió.
- Editá con cambios mínimos (diff/patch). No reescribas archivos enteros.
- Leé solo los archivos que necesitás. Buscá con grep antes de abrir un archivo y leé solo el rango de líneas que importa.
- No leas ni busques en: `.godot/`, `addons/`, `assets/` (binarios), `*.import`, `*.uid`, `.git/`.
- Los `.tscn` grandes (niveles) solo se leen si la tarea es sobre esa escena.
- Cargá una skill de `.agents/skills/` solo si la tarea toca ese tema (ver la tabla). Nunca "por las dudas".
- No uses subagentes.

## Arquitectura
- **Autoloads** (`scripts/autoload/`): `EventBus` (señales globales de combate, economía, oleadas y estado), `GameState`, `MetaProgress`, `Wallet`, `TimeControl`, `AudioManager`. Los sistemas se comunican por señales/EventBus, no con referencias directas.
- **Núcleo** (`scripts/core/`): `StatBlock` + `Modifier` (FLAT / PCT_ADD / PCT_MULT, duración opcional; piso 10 % en `MOVE_SPEED` y `FIRE_RATE`), `StatId`, `Health` (vida, armadura, muerte), `DamageInfo`, `targeting`, `combat_vfx`, `level_scenery`.
- **Datos como Resources** (`scripts/data/` define las clases, `data/` tiene las instancias `.tres`): `EnemyData`, `TowerData`, `TowerLevelData`, `LevelData`, `WaveData`, `SpawnGroup`, `EffectData`, `UpgradeData`. El balance se edita en los `.tres`, no en el código.
- **Enemigos**: `Enemy extends PathFollow3D`. Se instancian como hijos del `Path3D` del nivel, no del `Level`.
- **Capas de física**: `world`, `enemy`, `tower_range`, `projectile`, `build_slot`.

## Mobile-First (obligatorio)
- El juego es **mobile-first**: toda la UI y los mapas se arrastran con dedo o clic izquierdo usando el cursor de mano (`Input.CURSOR_DRAG` con `res://assets/ui/icons/cursor_grab.svg`).
- Ninguna acción clave depende de hover.
- Todo `ScrollContainer` usa `DragScroll.attach(...)` para permitir arrastre directo sobre el contenido; scrollbars finos/discretos en listas y descripciones, ocultos en lienzos navegables (mapa y árbol de mejoras).

## Convenciones
- `fire_rate` se mide en **disparos por segundo**.
- Comentarios en español. Tipado estático en GDScript (`:=`, tipos en parámetros y retornos).
- Antes de crear un commit o hacer push, pedir aprobación explícita al usuario y esperar su respuesta en otro mensaje. La aprobación automática de la aplicación no reemplaza esta confirmación.
- Tareas en Trello (desactivado en `.codex/config.toml` para ahorrar tokens): https://trello.com/b/T7cqMdTz/td. Los commits usan los códigos de las tarjetas (`[F0.1]`, `f1.2`…).

## Verificar
Después de cada cambio corré:
```
python tools/ai/verificar.py                      # lint + corre la escena principal
python tools/ai/verificar.py res://scenes/x.tscn  # corre una escena puntual
python tools/ai/verificar.py --solo-lint          # sin abrir Godot, instantáneo
```
Imprime `OK` o una línea por problema, con el arreglo sugerido. No leas los scripts de `tools/ai/`, solo ejecutalos.
Si agregaste un `class_name` nuevo, corré antes: `& "F:\Steam\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe" --headless --path . --import`

## Skills (`.agents/skills/<nombre>/SKILL.md`)
| Tema de la tarea | Skill |
|---|---|
| Sintaxis o patrones de GDScript | godot-gdscript |
| Escenas, instanciar, autoloads | godot-nodes-scenes |
| Editar un `.tscn`/`.tres` como texto | godot-tscn |
| Recursos `.tres` / `Resource` custom | godot-resources |
| Señales y grupos | godot-signals-groups |
| Colisiones, capas, raycasts | godot-physics |
| Luces, materiales, entorno 3D | godot-3d-essentials |
| Shaders | godot-shaders |
| AnimationPlayer, Tween | godot-animation |
| HUD, menús | godot-ui-control |
| Feedback de golpes, shake, hit-stop | game-feel |
| IA de enemigos | game-ai |
| Diseño de tower defense (oleadas, economía) | tower-defense |
| Modelos 3D generados (`assets/sculta/`) | sculta |

## MCP y licencias
- `godot` (Coding-Solo/godot-mcp): configurado en `.codex/config.toml` y `.mcp.json`.
- `godot-ai`: plugin en `addons/godot_ai/` (se configura desde su dock en Godot).
- Trello: desactivado en `.codex/config.toml` para ahorrar tokens.
- Licencias de terceros: `.agents/THIRD_PARTY/`.

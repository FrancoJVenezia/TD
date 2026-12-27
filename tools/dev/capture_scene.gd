extends Node

## Captura una escena y guarda un PNG. Uso: godot --path . res://tools/dev/capture_scene.tscn
## Configurable por línea de comandos con -- (args): ruta_escena frame_n out_png

var _count := 0
var _scene_path := "res://scenes/levels/level_03.tscn"
var _frames := 120
var _out := "res://screenshots/level_03.png"


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() >= 1:
		_scene_path = args[0]
	if args.size() >= 2:
		_frames = int(args[1])
	if args.size() >= 3:
		_out = args[2]
	var packed := load(_scene_path) as PackedScene
	if packed == null:
		push_error("No se pudo cargar: " + _scene_path)
		get_tree().quit(1)
		return
	add_child(packed.instantiate())


func _process(_delta: float) -> void:
	_count += 1
	if _count < _frames:
		return
	var img := get_viewport().get_texture().get_image()
	if img == null:
		push_error("Viewport sin imagen")
		get_tree().quit(1)
		return
	DirAccess.make_dir_recursive_absolute(_out.get_base_dir())
	var err := img.save_png(_out)
	if err != OK:
		push_error("Error guardando PNG: %s" % err)
		get_tree().quit(1)
		return
	print("SCREENSHOT_SAVED ", _out)
	get_tree().quit()
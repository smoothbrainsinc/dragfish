@tool
extends EditorPlugin
## Ctrl+S on a vehicle scene copies its wheel values into that vehicle's .tres.
## Uses no game scripts (the editor can't run them unless they are @tool).

const CONFIG_DIR := "res://vehicles/configs/"

# wheel node property -> WheelConfig property
const PROPS := {
	"wheel_roll_influence": "roll_influence",
	"wheel_radius": "radius",
	"wheel_rest_length": "rest_length",
	"wheel_friction_slip": "friction_slip",
	"suspension_travel": "suspension_travel",
	"suspension_stiffness": "suspension_stiffness",
	"suspension_max_force": "suspension_max_force",
	"damping_compression": "damping_compression",
	"damping_relaxation": "damping_relaxation",
}


func _enter_tree() -> void:
	scene_saved.connect(_on_scene_saved)


func _exit_tree() -> void:
	if scene_saved.is_connected(_on_scene_saved):
		scene_saved.disconnect(_on_scene_saved)


func _on_scene_saved(path: String) -> void:
	if not path.begins_with("res://vehicles/"):
		return
	for f in DirAccess.get_files_at(CONFIG_DIR):
		if f.ends_with(".tres"):
			_sync(CONFIG_DIR + f, path)


func _scene_path_of(cfg: Resource) -> String:
	var p := str(cfg.get("scene_path"))
	if p.begins_with("uid://"):
		var id := ResourceUID.text_to_id(p)
		return ResourceUID.get_id_path(id) if ResourceUID.has_id(id) else ""
	return p


func _sync(cfg_path: String, scene_path: String) -> void:
	var cfg := ResourceLoader.load(cfg_path, "", ResourceLoader.CACHE_MODE_REPLACE)
	if cfg == null or _scene_path_of(cfg) != scene_path:
		return
	var packed := ResourceLoader.load(scene_path, "PackedScene", ResourceLoader.CACHE_MODE_REPLACE) as PackedScene
	if packed == null:
		return

	var root := packed.instantiate()
	var front: VehicleWheel3D = null
	var rear: VehicleWheel3D = null
	for child in root.get_children():
		if child is VehicleWheel3D:
			if child.use_as_steering:
				if front == null:
					front = child
			elif rear == null:
				rear = child
	if front == null or rear == null:
		root.free()
		print("[WheelAutosync] %s: needs a steering wheel and a non-steering wheel, skipped" % scene_path.get_file())
		return

	_copy(cfg, "front_wheel_config", front)
	_copy(cfg, "rear_wheel_config", rear)
	root.free()

	var err := ResourceSaver.save(cfg, cfg_path)
	print("[WheelAutosync] %s -> %s: %s" % [scene_path.get_file(), cfg_path.get_file(), "ok" if err == OK else "FAILED (%d)" % err])


func _copy(cfg: Resource, key: String, wheel: VehicleWheel3D) -> void:
	var wc: Resource = cfg.get(key)
	if wc == null:
		return
	# A wheel config that lives in a shared file would not be saved with the car,
	# so keep a private copy inside the car's own file.
	if not wc.resource_path.is_empty() and not wc.resource_path.begins_with(cfg.resource_path + "::"):
		wc = wc.duplicate(true)
		cfg.set(key, wc)
	for p in PROPS:
		wc.set(PROPS[p], wheel.get(p))

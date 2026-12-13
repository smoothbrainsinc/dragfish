extends Node

@export var underwater_color := Color(0.03, 0.22, 0.32)
@export var underwater_density := 0.045
@export var inner_island_radius := 135.0
@export var outer_lake_radius := 760.0

var _water: WaterSurface
var _env: Environment
var _was_underwater := false

func _ready() -> void:
	# Run after Sky3D / EnvironmentManager so our underwater fog isn't overwritten
	process_priority = 100
	_water = get_parent() as WaterSurface

func _process(_delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if not cam or not _water:
		return

	if not _env:
		var envs := get_tree().root.find_children("*", "WorldEnvironment", true, false)
		for we in envs:
			if we is WorldEnvironment and we.environment:
				_env = we.environment
				break
		if not _env:
			return

	var cam_pos := cam.global_position
	var lake_center := Vector2(_water.global_position.x, _water.global_position.z)
	var dist_from_center := Vector2(cam_pos.x, cam_pos.z).distance_to(lake_center)
	var in_lake_ring := dist_from_center > inner_island_radius and dist_from_center < outer_lake_radius

	var surface_y := _water.get_wave_height(Vector2(cam_pos.x, cam_pos.z))
	var is_underwater := in_lake_ring and (cam_pos.y < surface_y)

	if is_underwater:
		_env.fog_enabled = true
		_env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
		_env.fog_light_color = underwater_color
		_env.fog_density = underwater_density
		_env.fog_sky_affect = 1.0
	elif _was_underwater:
		_env.fog_enabled = false

	_was_underwater = is_underwater

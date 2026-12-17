extends Node
## Game Manager - Vehicle discovery and spawning
## IMPORTANT: Vehicle scenes MUST have VehicleController script attached to VehicleBody3D root

const CARS_FOLDER := "res://vehicles/cars/"
const DEFAULT_PIT := "res://assets/components/pit_area_ui.tscn"

# Every car found in CARS_FOLDER
var available_vehicles: Array[CarSetup] = []

# Selected cars for race
var player_car: CarSetup
var npc_car: CarSetup
var last_raced_car: CarSetup

# Lane assignment (1 = farthest right, counting up going left)
var player_lane: int = 1
var npc_lane: int = 2
var active_lanes: Array[int] = []

# Spawn markers, index 0 = lane 1
var lane_spawns: Array[Marker3D] = []

func _ready() -> void:
	Log.d(Log.Category.RACE, "[GameManager] Initializing...")
	discover_vehicles()

## Load every CarSetup .tres. No setup file = the car is not in the game.
func discover_vehicles() -> void:
	available_vehicles.clear()
	# ResourceLoader lists real resource names in exported builds too
	for file_name in ResourceLoader.list_directory(CARS_FOLDER):
		if not file_name.ends_with(".tres"):
			continue
		var setup := load(CARS_FOLDER + file_name) as CarSetup
		if setup == null or setup.car_class == null or setup.scene_path.is_empty():
			push_warning("[GameManager] Invalid car file: " + file_name)
			continue
		available_vehicles.append(setup)
		Log.d(Log.Category.RACE, "  ✓ %s (%s)" % [setup.vehicle_name, setup.car_class.class_id])

	if available_vehicles.is_empty():
		push_error("[GameManager] No cars found in: " + CARS_FOLDER)
	else:
		Log.d(Log.Category.RACE, "[GameManager] Found %d cars" % available_vehicles.size())

## Get list of available cars
func get_available_vehicles() -> Array[CarSetup]:
	return available_vehicles

## The pit screen for the selected car's class
func pit_scene_path() -> String:
	if player_car and not player_car.car_class.pit_scene.is_empty():
		return player_car.car_class.pit_scene
	return DEFAULT_PIT

## Set spawn point markers. Array must be pre-sorted lane 1..N (index 0 = lane 1).
func set_spawn_markers(markers: Array[Marker3D]) -> void:
	if markers.is_empty():
		push_error("[GameManager] Empty spawn marker array provided!")
		return
	lane_spawns = markers
	Log.d(Log.Category.RACE, "[GameManager] Spawn markers set: %d lanes" % markers.size())

## Spawn vehicle body only (NO script attachment here)
## RaceManager handles script attachment after add_child
func spawn_vehicle(setup: CarSetup, is_player: bool, lane: int) -> VehicleBody3D:
	var config: VehicleConfig = setup.build() if setup else null
	if not config or not config.is_valid():
		push_error("[GameManager] Invalid car for spawn!")
		return null
	if lane_spawns.is_empty():
		push_error("[GameManager] Spawn markers not set! Call set_spawn_markers() first.")
		return null
	if lane < 1 or lane > lane_spawns.size():
		push_error("[GameManager] Lane %d out of range (have %d lanes)!" % [lane, lane_spawns.size()])
		return null

	Log.d(Log.Category.SETUP, setup.describe(config))

	var scene = load(config.scene_path)
	if not scene:
		push_error("[GameManager] Failed to load scene: %s" % config.scene_path)
		return null

	var vehicle_body = scene.instantiate()
	if not vehicle_body:
		push_error("[GameManager] Failed to instantiate scene!")
		return null

	if not vehicle_body is VehicleBody3D:
		push_error("[GameManager] Scene root is not VehicleBody3D! Scene: %s" % config.scene_path)
		vehicle_body.queue_free()
		return null

	var spawn_marker = lane_spawns[lane - 1]
	vehicle_body.set_meta("spawn_lane", lane)
	vehicle_body.set_meta("spawn_marker", spawn_marker)
	vehicle_body.set_meta("is_player", is_player)
	vehicle_body.set_meta("config", config)

	Log.d(Log.Category.RACE, "[GameManager] Created vehicle body for lane %d" % lane)
	return vehicle_body

## Debug info
func get_debug_info() -> String:
	return "Cars: %d, Selected: %s vs %s" % [
		available_vehicles.size(),
		player_car.display_name if player_car else "None",
		npc_car.display_name if npc_car else "None"
	]

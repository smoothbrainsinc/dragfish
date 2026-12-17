# CarClass.gd
# One .tres per class (meth_head, tweeker, broke_fuck).
# Holds EVERY stock value for every car in the class.
# Cars never copy these values - they only store what they change (CarSetup.tune).
# The game never writes to this file.

@tool
class_name CarClass
extends Resource

## tune key prefix -> property on this class that holds the sub-resource
const SUBS := {
	"front": "front_wheel",
	"rear": "rear_wheel",
	"engine": "engine",
	"transmission": "transmission",
	"front_tires": "front_tires",
	"rear_tires": "rear_tires",
}

@export var class_id: String = ""
@export var display_name: String = ""
@export var description: String = ""
@export var tach_face: Texture2D
## This class's pit screen. Empty = the default pit.
@export_file("*.tscn") var pit_scene: String = ""

@export_group("Body")
@export var mass: float = 1000.0
@export var center_of_mass_offset: Vector3 = Vector3.ZERO
@export var drag_coefficient: float = 0.3
@export var frontal_area: float = 2.0
@export var downforce_coefficient: float = 0.0

@export_group("Steering & Brakes")
@export var max_steer_angle: float = 0.4
@export var brake_force: float = 1000.0

@export_group("Wheels")
@export var front_wheel: WheelConfig
@export var rear_wheel: WheelConfig

@export_group("Powertrain")
@export var engine: EngineConfig
@export var transmission: TransmissionConfig
@export var front_tires: TireConfig
@export var rear_tires: TireConfig

@export_group("Pit Rules")
## The ONLY values a car in this class may change.
## Key = tune key, Value = Vector2(min, max).
## Keys: a body property ("downforce_coefficient") or "<part>.<property>"
## where <part> is front, rear, engine, transmission, front_tires, rear_tires
## (example: "front.suspension_travel").
@export var tune_limits: Dictionary = {}


func is_tunable(key: String) -> bool:
	return tune_limits.has(key)


## The class's stock value for a tune key, or null if the key doesn't exist.
func get_stock(key: String) -> Variant:
	var parts := key.split(".")
	if parts.size() == 1:
		return get(key)
	var holder = SUBS.get(parts[0], "")
	if holder.is_empty():
		return null
	var sub: Object = get(holder)
	if sub == null:
		return null
	return sub.get(parts[1])


## Clamp a value to this class's limits for the key.
func clamp_value(key: String, value: Variant) -> Variant:
	var lim = tune_limits.get(key)
	if lim is Vector2 and (typeof(value) == TYPE_FLOAT or typeof(value) == TYPE_INT):
		return clampf(float(value), lim.x, lim.y)
	return value

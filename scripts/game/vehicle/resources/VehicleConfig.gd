# VehicleConfig.gd
# res://scripts/game/vehicle/resources/VehicleConfig.gd
#
# The car as it runs in a race: class stock + the car's tune.
# Built by CarSetup.build(). Never saved to disk.

class_name VehicleConfig
extends Resource

enum ShiftStrategy {
	REDLINE,
	OPTIMAL,
	CONSERVATIVE,
	AGGRESSIVE
}

# Identity
var vehicle_name: String = ""
var display_name: String = ""
var description: String = ""
var car_class: CarClass

# Body
var mass: float = 1000.0
var center_of_mass_offset: Vector3 = Vector3.ZERO
var drag_coefficient: float = 0.3
var frontal_area: float = 2.0
var downforce_coefficient: float = 0.0

# Steering & Brakes
var max_steer_angle: float = 0.4
var brake_force: float = 1000.0

# Wheel Configs
var front_wheel_config: WheelConfig
var rear_wheel_config: WheelConfig

# Powertrain
var engine: EngineConfig
var transmission: TransmissionConfig
var front_tires: TireConfig
var rear_tires: TireConfig

# AI
var ai_reaction_time_min: float = 0.1
var ai_reaction_time_max: float = 0.3
var ai_shift_strategy: int = 0
var ai_consistency: float = 0.05

# Rules
## If false, the pit locks every box for this car.
var is_tunable: bool = true
var scene_path: String = ""

## Apply both wheel configs to the wheels on a VehicleBody3D.
## Call this from the vehicle's _ready(). This is the only place
## wheel physics values are written — never rely on .tscn baked values.
func apply_to_vehicle(vehicle: VehicleBody3D) -> void:
	for child in vehicle.get_children():
		if not child is VehicleWheel3D:
			continue
		if child.use_as_steering:
			front_wheel_config.apply_to_wheel(child)
		else:
			rear_wheel_config.apply_to_wheel(child)
		Log.d(Log.Category.SETUP, "[WheelCfg] %s %s -> radius=%.3f rest=%.2f travel=%.2f friction=%.1f stiffness=%.2f maxForce=%.0f" % [
			vehicle_name, child.name, child.wheel_radius, child.wheel_rest_length,
			child.suspension_travel, child.wheel_friction_slip,
			child.suspension_stiffness, child.suspension_max_force])


func get_horsepower() -> float:
	if not engine:
		return 0.0
	var peak = 0.0
	for rpm in engine.torque_curve:
		var torque = engine.torque_curve[rpm]
		var hp = (torque * rpm) / 5252.0
		if hp > peak:
			peak = hp
	return peak


func is_valid() -> bool:
	return not scene_path.is_empty() and engine != null and transmission != null

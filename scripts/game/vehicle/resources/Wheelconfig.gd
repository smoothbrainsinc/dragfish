# WheelConfig.gd
# res://scripts/game/vehicle/resources/Wheelconfig.gd
#
# Holds the physics values for one axle (front or rear).
# Stock values live in the class file; a car's tune overrides them.
# Wheel radius is geometry: it stays on each car's .tscn wheel nodes.

class_name WheelConfig
extends Resource

@export_group("Motion")
@export var engine_force: float = 0.0
@export var brake: float = 0.0
@export var steering: float = 0.0

@export_group("Wheel")
@export var roll_influence: float = 0.1
@export var rest_length: float = 0.15
@export var friction_slip: float = 10.5

@export_group("Suspension")
@export var suspension_travel: float = 0.2
@export var suspension_stiffness: float = 5.88
@export var suspension_max_force: float = 6000.0

@export_group("Damping")
@export var damping_compression: float = 0.83
@export var damping_relaxation: float = 0.88


## Apply this config to a VehicleWheel3D node.
func apply_to_wheel(wheel: VehicleWheel3D) -> void:
	wheel.engine_force          = engine_force
	wheel.brake                 = brake
	wheel.steering              = steering
	wheel.wheel_roll_influence  = roll_influence
	wheel.wheel_rest_length     = rest_length
	wheel.wheel_friction_slip   = friction_slip
	wheel.suspension_travel     = suspension_travel
	wheel.suspension_stiffness  = suspension_stiffness
	wheel.suspension_max_force  = suspension_max_force
	wheel.damping_compression   = damping_compression
	wheel.damping_relaxation    = damping_relaxation

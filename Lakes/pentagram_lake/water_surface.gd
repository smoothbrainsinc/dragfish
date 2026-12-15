class_name WaterSurface
extends Node3D

@export var water_mesh: MeshInstance3D
@export var water_volume: Area3D

@export_group("Waves")
@export var wave_1_dir := Vector2(1.0, 0.25)
@export var wave_1_steepness := 0.06
@export var wave_1_wavelength := 28.0

@export var wave_2_dir := Vector2(0.35, -0.9)
@export var wave_2_steepness := 0.04
@export var wave_2_wavelength := 14.0

@export var wave_3_dir := Vector2(-0.7, 0.6)
@export var wave_3_steepness := 0.02
@export var wave_3_wavelength := 6.5

var _mat: ShaderMaterial
var _bodies_in_water: Array[Node3D] = []

func _ready() -> void:
	add_to_group("water_surface")
	if not water_volume:
		water_volume = get_node_or_null("WaterVolume") as Area3D
	if water_volume:
		water_volume.body_entered.connect(_on_body_entered)
		water_volume.body_exited.connect(_on_body_exited)
	if water_mesh and water_mesh.material_override is ShaderMaterial:
		_mat = water_mesh.material_override
		_sync_shader_uniforms()

func _on_body_entered(body: Node3D) -> void:
	if not _bodies_in_water.has(body):
		_bodies_in_water.append(body)

func _on_body_exited(body: Node3D) -> void:
	_bodies_in_water.erase(body)

func has_body(body: Node3D) -> bool:
	if not water_volume:
		return true
	return _bodies_in_water.has(body)

func contains_point(world_pos: Vector3) -> bool:
	if not water_volume:
		return true
	var space := get_world_3d().direct_space_state
	var query := PhysicsPointQueryParameters3D.new()
	query.position = world_pos
	query.collide_with_areas = true
	query.collide_with_bodies = false
	for hit in space.intersect_point(query):
		if hit.collider == water_volume:
			return true
	return false

func _sync_shader_uniforms() -> void:
	_mat.set_shader_parameter("wave_1_dir", wave_1_dir)
	_mat.set_shader_parameter("wave_1_steepness", wave_1_steepness)
	_mat.set_shader_parameter("wave_1_wavelength", wave_1_wavelength)
	_mat.set_shader_parameter("wave_2_dir", wave_2_dir)
	_mat.set_shader_parameter("wave_2_steepness", wave_2_steepness)
	_mat.set_shader_parameter("wave_2_wavelength", wave_2_wavelength)
	_mat.set_shader_parameter("wave_3_dir", wave_3_dir)
	_mat.set_shader_parameter("wave_3_steepness", wave_3_steepness)
	_mat.set_shader_parameter("wave_3_wavelength", wave_3_wavelength)

func get_wave_height(world_xz: Vector2) -> float:
	var t := Time.get_ticks_msec() / 1000.0
	var y := global_position.y
	y += _calc_gerstner_y(world_xz, wave_1_dir, wave_1_steepness, wave_1_wavelength, t)
	y += _calc_gerstner_y(world_xz, wave_2_dir, wave_2_steepness, wave_2_wavelength, t)
	y += _calc_gerstner_y(world_xz, wave_3_dir, wave_3_steepness, wave_3_wavelength, t)
	return y

func _calc_gerstner_y(pos: Vector2, dir: Vector2, steepness: float, wavelength: float, t: float) -> float:
	var k := TAU / wavelength
	var c := sqrt(9.8 / k)
	var d := dir.normalized()
	var f := k * (d.dot(pos) - c * t)
	var a := steepness / k
	return a * sin(f)

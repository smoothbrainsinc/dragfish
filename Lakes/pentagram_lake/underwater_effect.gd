extends Node

@export var underwater_color := Color(0.03, 0.26, 0.38)
@export var underwater_density := 0.012
@export var inner_island_radius := 135.0
@export var outer_lake_radius := 760.0
@export var caustics_strength := 0.75
@export var caustics_scale := 0.12

var _water: WaterSurface
var _underwater_env: Environment
var _quad_mesh_instance: MeshInstance3D
var _post_mat: ShaderMaterial
var _was_underwater := false

const UNDERWATER_SPATIAL_SHADER := """
shader_type spatial;
render_mode unshaded, depth_test_disabled, depth_draw_never, cull_disabled;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform vec3 tint_color : source_color = vec3(0.04, 0.36, 0.48);
uniform float water_level = 0.0;
uniform float caustics_strength = 0.75;
uniform float caustics_scale = 0.12;

vec2 hash2(vec2 p) {
	return fract(sin(vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)))) * 43758.5453);
}

float voronoi_caustic(vec2 x, float time_offset) {
	vec2 n = floor(x);
	vec2 f = fract(x);
	float m = 8.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 g = vec2(float(i), float(j));
			vec2 o = hash2(n + g);
			o = 0.5 + 0.5 * sin(time_offset + 6.2831 * o);
			vec2 r = g + o - f;
			float d = dot(r, r);
			m = min(m, d);
		}
	}
	return pow(clamp(1.0 - sqrt(m), 0.0, 1.0), 3.0);
}

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
	vec2 wave_offset = vec2(
		sin(SCREEN_UV.y * 18.0 + TIME * 2.2) * 0.002,
		cos(SCREEN_UV.x * 15.0 + TIME * 1.8) * 0.0018
	);
	vec2 uv = clamp(SCREEN_UV + wave_offset, vec2(0.001), vec2(0.999));
	vec3 col = texture(screen_tex, uv).rgb;

	// Godot 4 Forward+ Reverse-Z depth reconstruction
	float raw_depth = texture(depth_tex, uv).r;
	if (raw_depth > 0.00001) {
		vec3 ndc = vec3(uv * 2.0 - 1.0, raw_depth);
		vec4 view_pos = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
		view_pos.xyz /= view_pos.w;
		vec3 world_pos = (INV_VIEW_MATRIX * vec4(view_pos.xyz, 1.0)).xyz;

		float submerge_depth = water_level - world_pos.y;
		if (submerge_depth > 0.05) {
			vec2 c_uv1 = world_pos.xz * caustics_scale + vec2(TIME * 0.05, TIME * 0.03);
			vec2 c_uv2 = world_pos.xz * (caustics_scale * 1.4) - vec2(TIME * 0.04, TIME * 0.06);
			float c1 = voronoi_caustic(c_uv1, TIME * 1.5);
			float c2 = voronoi_caustic(c_uv2, TIME * 1.2);
			float caustic_web = min(c1, c2) * 2.5 + (c1 + c2) * 0.4;

			float depth_fade = exp(-submerge_depth * 0.02);
			float dist_fade = exp(-length(view_pos.xyz) * 0.012);
			col += vec3(0.45, 0.88, 1.0) * caustic_web * caustics_strength * depth_fade * dist_fade;
		}
	}

	col.r *= 0.65;
	col.g *= 0.92;
	col = mix(col, col * tint_color * 2.0, 0.28);

	float dist = distance(SCREEN_UV, vec2(0.5));
	col *= smoothstep(0.98, 0.38, dist);

	ALBEDO = col;
	ALPHA = 1.0;
}
"""

func _ready() -> void:
	_underwater_env = Environment.new()
	_underwater_env.background_mode = Environment.BG_COLOR
	_underwater_env.background_color = underwater_color
	_underwater_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_underwater_env.ambient_light_color = Color(0.12, 0.45, 0.56)
	_underwater_env.ambient_light_energy = 1.0
	_underwater_env.fog_enabled = true
	_underwater_env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	_underwater_env.fog_light_color = underwater_color
	_underwater_env.fog_density = underwater_density
	_underwater_env.fog_sky_affect = 0.45

	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	quad.flip_faces = true

	_post_mat = ShaderMaterial.new()
	var shd := Shader.new()
	shd.code = UNDERWATER_SPATIAL_SHADER
	_post_mat.shader = shd
	_post_mat.render_priority = 127

	_quad_mesh_instance = MeshInstance3D.new()
	_quad_mesh_instance.sorting_offset = 100.0
	_quad_mesh_instance.mesh = quad
	_quad_mesh_instance.material_override = _post_mat
	_quad_mesh_instance.extra_cull_margin = 16384.0
	_quad_mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_quad_mesh_instance.visible = false
	add_child(_quad_mesh_instance)

	_water = get_parent() as WaterSurface
	if not _water:
		_water = get_tree().get_first_node_in_group("water_surface") as WaterSurface

func _process(_delta: float) -> void:
	if not _water:
		_water = get_tree().get_first_node_in_group("water_surface") as WaterSurface
		if not _water:
			return

	var cam := get_viewport().get_camera_3d()
	if not cam:
		return

	# Keep quad attached to active camera so it is never frustum-culled
	if _quad_mesh_instance.get_parent() != cam:
		_quad_mesh_instance.reparent(cam, false)

	var cam_pos := cam.global_position
	var lake_center := Vector2(_water.global_position.x, _water.global_position.z)
	var dist_from_center := Vector2(cam_pos.x, cam_pos.z).distance_to(lake_center)
	var in_lake_ring := dist_from_center > inner_island_radius and dist_from_center < outer_lake_radius

	var surface_y := _water.get_wave_height(Vector2(cam_pos.x, cam_pos.z))
	var is_underwater := in_lake_ring and (cam_pos.y < surface_y)

	if is_underwater:
		_underwater_env.fog_density = underwater_density
		if cam.environment != _underwater_env:
			cam.environment = _underwater_env
		_quad_mesh_instance.visible = true
		_post_mat.set_shader_parameter("water_level", _water.global_position.y)
		_post_mat.set_shader_parameter("caustics_strength", caustics_strength)
		_post_mat.set_shader_parameter("caustics_scale", caustics_scale)
	elif _was_underwater:
		cam.environment = null
		_quad_mesh_instance.visible = false

	_was_underwater = is_underwater

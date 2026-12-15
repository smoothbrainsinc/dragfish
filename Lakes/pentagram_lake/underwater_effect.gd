extends Node

@export var underwater_color := Color(0.03, 0.26, 0.38)
@export var underwater_density := 0.012
@export var caustics_strength := 0.75
@export var caustics_scale := 0.12

var _water: WaterSurface
var _underwater_env: Environment
var _quad_mesh_instance: MeshInstance3D
var _post_mat: ShaderMaterial
var _was_underwater := false

const UNDERWATER_SPATIAL_SHADER := """
shader_type spatial;
render_mode unshaded, depth_test_disabled, depth_draw_never, cull_disabled, blend_mix;

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform vec3 tint_color : source_color = vec3(0.04, 0.36, 0.48);
uniform float water_level = 0.0;
uniform float caustics_strength = 0.75;
uniform float caustics_scale = 0.12;

float fast_caustic(vec2 uv, float t) {
	vec2 p = mod(uv * 6.2831853, 6.2831853) - 250.0;
	vec2 i = p;
	float c = 1.0;
	float inten = 0.005;

	for (int n = 0; n < 3; n++) {
		float time_step = t * (1.0 - (3.5 / float(n + 1)));
		i = p + vec2(
			cos(time_step - i.x) + sin(time_step + i.y),
			sin(time_step - i.y) + cos(time_step + i.x)
		);
		c += 1.0 / length(vec2(
			p.x / (sin(i.x + time_step) / inten),
			p.y / (cos(i.y + time_step) / inten)
		));
	}
	c /= 3.0;
	c = 1.17 - pow(c, 1.4);
	return pow(abs(c), 7.0);
}

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
	vec3 overlay_col = tint_color * 0.45;
	float overlay_alpha = 0.22;

	// Reconstruct 3D world position from depth buffer to project caustics
	float raw_depth = texture(depth_tex, SCREEN_UV).r;
	if (raw_depth > 0.00001) {
		vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, raw_depth);
		vec4 view_pos = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
		view_pos.xyz /= view_pos.w;
		vec3 world_pos = (INV_VIEW_MATRIX * vec4(view_pos.xyz, 1.0)).xyz;

		float submerge_depth = water_level - world_pos.y;
		if (submerge_depth > 0.05) {
			float caustic_web = fast_caustic(world_pos.xz * caustics_scale * 0.18, TIME * 0.8);
			float depth_fade = exp(-submerge_depth * 0.02);
			float dist_fade = exp(-length(view_pos.xyz) * 0.015);
			float caustic_intensity = clamp(caustic_web * caustics_strength * depth_fade * dist_fade, 0.0, 0.85);

			overlay_col += vec3(0.45, 0.88, 1.0) * caustic_intensity * 1.4;
			overlay_alpha = max(overlay_alpha, caustic_intensity * 0.65);
		}
	}

	// Soft edge vignette
	float dist = distance(SCREEN_UV, vec2(0.5));
	float vignette = smoothstep(0.38, 0.98, dist);
	overlay_col = mix(overlay_col, vec3(0.01, 0.08, 0.14), vignette * 0.7);
	overlay_alpha = max(overlay_alpha, vignette * 0.45);

	ALBEDO = overlay_col;
	ALPHA = overlay_alpha;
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
	var surface_y := _water.get_wave_height(Vector2(cam_pos.x, cam_pos.z))
	var is_underwater := cam_pos.y < surface_y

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

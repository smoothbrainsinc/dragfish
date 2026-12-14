shader_type spatial;
// cull_disabled renders both top and bottom of the water cleanly (no black Snell's window)
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

// --- Water Colors & Depth ---
uniform vec3 shallow_color : source_color = vec3(0.06, 0.42, 0.50);
uniform vec3 deep_color : source_color = vec3(0.01, 0.09, 0.18);
uniform vec3 foam_color : source_color = vec3(0.92, 0.96, 1.0);
uniform float beer_factor : hint_range(0.01, 2.0) = 0.22;
uniform float foam_depth : hint_range(0.05, 5.0) = 2.2;
uniform float foam_cutoff : hint_range(0.0, 1.0) = 0.45;

// --- Gerstner Wave Layers (Shared with CPU Physics) ---
uniform vec2 wave_1_dir = vec2(1.0, 0.25);
uniform float wave_1_steepness : hint_range(0.0, 1.0) = 0.14;
uniform float wave_1_wavelength = 28.0;

uniform vec2 wave_2_dir = vec2(0.35, -0.9);
uniform float wave_2_steepness : hint_range(0.0, 1.0) = 0.10;
uniform float wave_2_wavelength = 14.0;

uniform vec2 wave_3_dir = vec2(-0.7, 0.6);
uniform float wave_3_steepness : hint_range(0.0, 1.0) = 0.06;
uniform float wave_3_wavelength = 6.5;

// --- Surface Detail & Foam Textures ---
uniform sampler2D detail_normal_1 : hint_normal, repeat_enable;
uniform sampler2D detail_normal_2 : hint_normal, repeat_enable;
uniform sampler2D foam_noise : hint_default_white, repeat_enable;
uniform float normal_strength : hint_range(0.0, 2.0) = 0.55;
uniform float refraction_strength : hint_range(0.0, 0.1) = 0.025;

// --- Engine Screen/Depth Buffers ---
uniform sampler2D depth_tex : hint_depth_texture, filter_linear_mipmap;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;

varying vec3 v_world_pos;

vec3 gerstner_wave(vec2 pos, vec2 dir, float steepness, float wavelength, float t, inout vec3 tangent, inout vec3 binormal) {
	float k = 6.2831853 / wavelength;
	float c = sqrt(9.8 / k);
	vec2 d = normalize(dir);
	float f = k * (dot(d, pos) - c * t);
	float a = steepness / k;

	tangent += vec3(
		-d.x * d.x * (steepness * sin(f)),
		d.x * (steepness * cos(f)),
		-d.x * d.y * (steepness * sin(f))
	);
	binormal += vec3(
		-d.x * d.y * (steepness * sin(f)),
		d.y * (steepness * cos(f)),
		-d.y * d.y * (steepness * sin(f))
	);
	return vec3(d.x * (a * cos(f)), a * sin(f), d.y * (a * cos(f)));
}

void vertex() {
	vec3 world_base = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 tangent = vec3(1.0, 0.0, 0.0);
	vec3 binormal = vec3(0.0, 0.0, 1.0);
	vec3 offset = vec3(0.0);

	offset += gerstner_wave(world_base.xz, wave_1_dir, wave_1_steepness, wave_1_wavelength, TIME, tangent, binormal);
	offset += gerstner_wave(world_base.xz, wave_2_dir, wave_2_steepness, wave_2_wavelength, TIME, tangent, binormal);
	offset += gerstner_wave(world_base.xz, wave_3_dir, wave_3_steepness, wave_3_wavelength, TIME, tangent, binormal);

	VERTEX += offset;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	NORMAL = normalize(cross(binormal, tangent));
}

void fragment() {
	// Fix underwater underside normals so looking up never turns black
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}

	// Dual-scrolling micro ripples
	vec2 uv1 = v_world_pos.xz * 0.035 + vec2(TIME * 0.025, TIME * 0.012);
	vec2 uv2 = v_world_pos.xz * 0.085 - vec2(TIME * 0.018, TIME * 0.032);
	vec3 n1 = texture(detail_normal_1, uv1).rgb;
	vec3 n2 = texture(detail_normal_2, uv2).rgb;
	NORMAL_MAP = mix(n1, n2, 0.5);
	NORMAL_MAP_DEPTH = normal_strength;

	// True scene depth behind the water surface
	float raw_depth = texture(depth_tex, SCREEN_UV).r;
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, raw_depth);
	vec4 view_pos = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	view_pos.xyz /= view_pos.w;
	float water_depth = max(0.0, -view_pos.z - (-VERTEX.z));

	// Refracted lakebed + Beer-Lambert depth absorption
	vec2 refract_uv = SCREEN_UV + (NORMAL.xz * refraction_strength * clamp(water_depth, 0.0, 1.0));
	vec3 bg_color = texture(screen_tex, refract_uv).rgb;
	float transmittance = exp(-water_depth * beer_factor);
	vec3 water_body = mix(deep_color, shallow_color, transmittance);
	vec3 final_water = mix(water_body, bg_color * shallow_color, transmittance * 0.75);

	// Animated shoreline & object contact foam (works on inner island + outer shore + car tires)
	float foam_tex_val = texture(foam_noise, v_world_pos.xz * 0.12 + vec2(TIME * 0.02, -TIME * 0.015)).r;
	float edge_factor = 1.0 - smoothstep(0.0, foam_depth, water_depth);
	float foam_mask = smoothstep(foam_cutoff, foam_cutoff + 0.15, edge_factor * foam_tex_val * 1.6);

	// Fresnel reflection boost at grazing angles
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);

	if (FRONT_FACING) {
		ALBEDO = mix(final_water, foam_color, foam_mask);
		ROUGHNESS = mix(0.05, 0.45, foam_mask);
		SPECULAR = mix(0.65, 0.2, foam_mask) + fresnel * 0.25;
		ALPHA = 1.0;
	} else {
		// Looking UP from underwater: bright sun refraction overhead, deep teal toward the horizon
		float up_view = clamp(dot(vec3(0.0, -1.0, 0.0), VIEW), 0.0, 1.0);
		float snell_window = smoothstep(0.35, 0.85, up_view);
		vec3 underwater_surface = mix(deep_color * 1.4, bg_color * vec3(0.55, 0.85, 0.95), snell_window);
		ALBEDO = underwater_surface;
		EMISSION = underwater_surface * 0.45;
		ROUGHNESS = 0.12;
		SPECULAR = 0.8;
		ALPHA = 0.92;
	}

}

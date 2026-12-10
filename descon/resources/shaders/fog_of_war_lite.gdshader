shader_type spatial;
// Versión liviana de FogOfWar para Android/Móviles y Calidad Baja.
// No lee hint_depth_texture ni hint_screen_texture para evitar copias de framebuffer
// en GPUs móviles (TBDR) y reducir drásticamente temperatura y uso de GPU.
render_mode unshaded, depth_draw_never, depth_test_disabled, cull_disabled;

uniform sampler2D vision_texture  : filter_linear, repeat_disable;
uniform sampler2D history_texture : filter_linear, repeat_disable;
uniform sampler2D noise_texture   : filter_linear, repeat_enable;

uniform vec2  map_offset_3d;
uniform vec2  map_size_3d;
uniform float fog_opacity    : hint_range(0.0, 1.0) = 0.96;
uniform float shroud_opacity : hint_range(0.0, 1.0) = 0.44;

uniform vec3  fog_color_dark  : source_color = vec3(0.09, 0.10, 0.12);
uniform vec3  fog_color_mid   : source_color = vec3(0.13, 0.145, 0.17);
uniform float cloud_scale1    = 0.0075;
uniform float cloud_speed1    = 0.012;
uniform float elevation_speed = 0.006;
uniform bool  flip_y          = false;

varying vec2 v_world_xz;

void vertex() {
	vec4 wp = MODEL_MATRIX * vec4(VERTEX, 1.0);
	v_world_xz = wp.xz;
}

void fragment() {
	vec2 fog_uv = (v_world_xz - map_offset_3d) / map_size_3d;
	vec2 clamped_uv = clamp(fog_uv, vec2(0.0), vec2(1.0));
	vec2 s_uv = vec2(clamped_uv.x, flip_y ? 1.0 - clamped_uv.y : clamped_uv.y);

	float edge_dist = min(min(fog_uv.x, 1.0 - fog_uv.x), min(fog_uv.y, 1.0 - fog_uv.y));
	float edge_fade = smoothstep(-0.08, 0.04, edge_dist);
	if (edge_fade <= 0.001) {
		discard;
	}

	float current_vision = texture(vision_texture, s_uv).r;
	if (current_vision >= 0.995) {
		discard;
	}

	float explored = texture(history_texture, s_uv).r;
	float base_vis = max(explored * (1.0 - shroud_opacity), 1.0 - fog_opacity);
	float visibility = base_vis + (1.0 - base_vis) * current_vision;
	float alpha = clamp(1.0 - visibility, 0.0, 1.0) * edge_fade;

	if (alpha <= 0.005) {
		discard;
	}

	vec2 c_uv = v_world_xz * cloud_scale1 + vec2(TIME * cloud_speed1, TIME * elevation_speed);
	float cloud = texture(noise_texture, c_uv).r;
	vec3 fog_col = mix(fog_color_dark, fog_color_mid, smoothstep(0.25, 0.75, cloud));

	ALBEDO = fog_col;
	ALPHA = alpha;
}

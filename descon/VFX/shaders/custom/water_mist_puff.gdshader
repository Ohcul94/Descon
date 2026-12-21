shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, unshaded;

// Bruma / espuma volumetrica suave para particulas de cascada.
// Disuelve los bordes por angulo de vista (fresnel invertido) + ruido sutil,
// eliminando el aspecto de esferas hexagonales planas.

uniform vec4 tint_color : source_color = vec4(0.88, 0.97, 0.94, 1.0);
uniform float edge_softness : hint_range(1.0, 4.0) = 2.1;
uniform float noise_strength : hint_range(0.0, 0.8) = 0.35;
uniform float opacity : hint_range(0.0, 1.0) = 0.55;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
			mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

void fragment() {
	// Fresnel invertido: centro visible, silueta completamente suave
	float ndv = clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0);
	float soft = pow(ndv, edge_softness);

	// Ruido suave animado para textura esponjosa de bruma
	float n = noise(UV * 4.5 + vec2(TIME * 0.4, -TIME * 0.6));
	float puff = soft * mix(1.0, 0.55 + n * 0.8, noise_strength);

	vec3 col = tint_color.rgb * COLOR.rgb;
	ALBEDO = col;
	EMISSION = col * 0.3;
	ALPHA = clamp(puff * COLOR.a * opacity, 0.0, 1.0);
}

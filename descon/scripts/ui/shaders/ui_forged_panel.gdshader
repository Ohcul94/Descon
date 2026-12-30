shader_type canvas_item;

// ==============================================================================
// ui_forged_panel.gdshader - Superficie Obsidiana Ahumada & Hierro Envejecido
// ==============================================================================
// Inspirado en ARPGs oscuros de alta calidad:
// - Sin cuadrícula ni puntos artificiales
// - Textura orgánica de pizarra/hierro forjado muy sutil (ruido suave en capas)
// - Iluminación superior cálida tenue (bronce viejo) y viñeta profunda
// - Compatible 100% con GL Compatibility (PC, Android y WebGL2)
// ==============================================================================

uniform vec4 base_color : source_color = vec4(0.052, 0.048, 0.044, 0.97);
uniform vec4 top_tint : source_color = vec4(0.112, 0.100, 0.084, 0.97);
uniform vec4 patina_color : source_color = vec4(0.46, 0.37, 0.24, 0.045);
uniform float vignette_strength = 0.62;
uniform float grain_strength = 0.024;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float amp = 0.5;
	for (int i = 0; i < 4; i++) {
		v += amp * value_noise(p);
		p *= 2.05;
		amp *= 0.5;
	}
	return v;
}

void fragment() {
	vec2 uv = UV;

	// 1. Gradiente vertical sobrio (hierro oscuro cálido iluminado sutilmente desde arriba)
	float top_glow = pow(1.0 - uv.y, 2.6);
	vec3 col = mix(base_color.rgb, top_tint.rgb, top_glow * 0.9);

	// 2. Ruido orgánico en capas (sensación de metal/pizarra envejecida, cero cuadros)
	float n_large = fbm(uv * vec2(5.5, 6.5));
	float n_fine = fbm(uv * vec2(22.0, 26.0) + vec2(11.3, 4.7));
	float patina = (n_large - 0.5) * 0.036 + (n_fine - 0.5) * 0.018;
	col += vec3(patina * 1.05, patina * 0.95, patina * 0.80);

	// 3. Leve desgaste cálido de bronce en los márgenes interiores
	vec2 edge = min(uv, 1.0 - uv);
	float rim = 1.0 - smoothstep(0.0, 0.14, min(edge.x, edge.y));
	col += patina_color.rgb * rim * n_large * 0.9;

	// 4. Micro-grano metálico muy discreto
	float grain = hash21(floor(uv * 380.0)) - 0.5;
	col += vec3(grain * grain_strength);

	// 5. Viñeta profunda para anclar contraste y legibilidad de las stats
	vec2 centered = (uv - 0.5) * 2.0;
	float vig = clamp(dot(centered, centered) * vignette_strength * 0.45, 0.0, 0.58);
	col *= (1.0 - vig);

	// 6. Sombra de bisel interior pegada al borde del marco
	float inner_ao = smoothstep(0.0, 0.038, min(edge.x, edge.y));
	col *= mix(0.55, 1.0, inner_ao);

	COLOR = vec4(col, base_color.a) * COLOR;
}

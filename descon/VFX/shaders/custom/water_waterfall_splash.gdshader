shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded;

// Base de impacto de cascada: espuma caotica, lenguas de expansion irregulares
// y "saltitos" (rebotes turbulentos) a lo largo de la linea de choque.
// 100% procedural y liviano para GL Compatibility. Sin bordes rectos visibles.

uniform vec4 foam_core_color : source_color = vec4(0.92, 0.99, 0.96, 1.0);
uniform vec4 foam_mid_color : source_color = vec4(0.55, 0.90, 0.72, 1.0);
uniform vec4 water_tint_color : source_color = vec4(0.14, 0.45, 0.30, 1.0);

uniform float flow_speed : hint_range(0.1, 4.0) = 1.65;
uniform float ripple_speed : hint_range(0.1, 3.0) = 1.05;
uniform float ring_count : hint_range(1.0, 6.0) = 2.4;
uniform float foam_scale : hint_range(1.0, 10.0) = 4.2;
uniform float turbulence : hint_range(0.0, 0.7) = 0.42;
uniform float boil_height : hint_range(0.0, 1.2) = 0.46;
uniform float wave_height : hint_range(0.0, 0.4) = 0.14;
uniform float foam_intensity : hint_range(0.2, 2.0) = 1.25;
uniform float base_alpha : hint_range(0.0, 1.0) = 0.92;

varying float v_hop;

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

// 2 octavas para maximo rendimiento en GLES3 / Compatibility
float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 2; i++) {
		v += a * noise(p);
		p *= 2.03;
		a *= 0.5;
	}
	return v;
}

void vertex() {
	vec2 p = (UV - vec2(0.5)) * 2.0;
	float r = length(p);
	// Atenuacion absoluta antes del borde del plano para mantener bordes al ras del agua
	float bounds = 1.0 - smoothstep(0.62, 0.94, r);

	// Zona de choque alargada (donde cae la cortina de agua)
	float line_dist = length(vec2(p.x * 0.55, (p.y + 0.08) * 1.15));
	float impact_zone = 1.0 - smoothstep(0.08, 0.65, line_dist);

	// "Saltitos" desparejos: pulsos turbulentos asimetricos que rebotan hacia arriba
	float hop_n1 = fbm(vec2(p.x * 3.8 + TIME * 0.7, p.y * 3.2 - TIME * 2.4));
	float hop_n2 = noise(vec2(p.x * 6.5 - TIME * 1.9, p.y * 5.0 - TIME * 3.1));
	// Curva aguda para que parezcan saltitos/crestas de agua chocando y no una loma suave
	float hop_peaks = pow(clamp(hop_n1 * 0.65 + hop_n2 * 0.45, 0.0001, 1.0), 2.1) * 1.65;

	// Crestas irregulares que se expanden en rafagas hacia afuera (mas fuerte hacia adelante +Y UV)
	float angle = atan(p.y, p.x);
	float lobe_warp = sin(angle * 3.0 + TIME * 1.4) * 0.14 + cos(angle * 5.0 - TIME * 2.1) * 0.09;
	float choppy_wave = sin((r + lobe_warp) * ring_count * 6.28318 - TIME * ripple_speed * 6.28318);
	float wave_burst = smoothstep(0.25, 0.85, hop_n1);
	float waves = pow(max(0.0001, choppy_wave), 1.6) * wave_height * wave_burst * smoothstep(0.05, 0.35, r);

	float total_hop = (impact_zone * (0.25 + hop_peaks) * boil_height + waves) * bounds;
	VERTEX.y += total_hop;
	v_hop = clamp(total_hop / max(0.05, boil_height), 0.0, 1.0);
}

void fragment() {
	vec2 p = (UV - vec2(0.5)) * 2.0;
	float r = length(p);

	// Garantia absoluta: nunca se ven bordes rectos del quad
	float quad_safety = 1.0 - smoothstep(0.72, 0.97, r);
	if (quad_safety < 0.005) discard;

	vec2 dir = r > 0.001 ? p / r : vec2(0.0, 1.0);
	float t = TIME * flow_speed;

	// Domain warping: deforma el espacio para que la expansion sea organica y desigual
	vec2 warp_vec = vec2(
		fbm(p * 2.6 - dir * (t * 0.65) + vec2(1.7, 3.1)) - 0.5,
		fbm(p * 2.6 - dir * (t * 0.65) + vec2(6.3, 2.4)) - 0.5
	);
	vec2 pw = p + warp_vec * turbulence;

	// Forma irregular por lobulos/lenguas que avanzan y retroceden de forma desigual
	float angle = atan(pw.y, pw.x);
	float lobes = sin(angle * 3.0 + TIME * 1.1) * 0.14
				+ cos(angle * 5.0 - TIME * 1.7) * 0.10
				+ sin(angle * 7.0 + TIME * 2.3) * 0.06;

	// Distancia deformada (mas estirada en X por el ancho de la cascada)
	float rw = length(vec2(pw.x * 0.88, pw.y * 1.02)) + lobes;

	// Ruido radial en rafagas (dos capas a distinta velocidad)
	float n_rad1 = fbm(pw * foam_scale - dir * t);
	float n_rad2 = fbm(pw * (foam_scale * 1.85) - dir * (t * 1.55) + vec2(4.7, 2.3));
	float n_boil = fbm(pw * (foam_scale * 1.35) + vec2(TIME * 1.2, -TIME * 2.2));
	float center_blend = smoothstep(0.0, 0.25, r);
	float foam_n = mix(n_boil, n_rad1 * 0.55 + n_rad2 * 0.45, center_blend);

	// 1) Linea/hervidero de impacto irregular donde cae el chorro (con huecos y picos)
	float impact_d = length(vec2(pw.x * 0.62, (pw.y + 0.06) * 1.15)) + lobes * 0.65;
	float core_zone = 1.0 - smoothstep(0.10, 0.52, impact_d);
	float core_foam = core_zone * smoothstep(0.18, 0.72, foam_n + v_hop * 0.45 + core_zone * 0.25);

	// 2) Rafagas / lenguas expansivas rotas (NO anillos uniformes)
	// Cada sector tiene su propio desfase temporal para que no salga todo a la vez
	float sector_offset = fbm(vec2(angle * 1.6, r * 1.2) + vec2(TIME * 0.25, -TIME * 0.45));
	float burst_mask = smoothstep(0.28, 0.76, fbm(pw * 2.2 - dir * (t * 0.8) + vec2(2.1, 5.4)));

	float phase1 = fract(rw * ring_count - TIME * ripple_speed + sector_offset * 0.65);
	float crest1 = smoothstep(0.0, 0.14, phase1) * (1.0 - smoothstep(0.14, 0.42, phase1));

	float phase2 = fract(rw * (ring_count * 1.55) - TIME * (ripple_speed * 0.82) + sector_offset * 1.1 + 0.37);
	float crest2 = smoothstep(0.0, 0.12, phase2) * (1.0 - smoothstep(0.12, 0.36, phase2));

	float jirones = smoothstep(0.30, 0.74, foam_n);
	float expansion_foam = (crest1 * 0.85 + crest2 * 0.55) * burst_mask * jirones * smoothstep(0.08, 0.32, r);

	// 3) Brillo extra en los "saltitos" (crestas que suben en vertex)
	float hop_foam = smoothstep(0.28, 0.85, v_hop) * smoothstep(0.25, 0.75, n_rad2) * 0.75;

	// 4) Borde organico disuelto en espuma (las lenguas se desvanecen de forma irregular)
	float outer_fade = (1.0 - smoothstep(0.42, 0.92, rw + (0.5 - foam_n) * 0.35)) * quad_safety;
	float churn_halo = (1.0 - smoothstep(0.20, 0.82, rw)) * (0.25 + 0.75 * n_rad1) * outer_fade;

	float foam_mask = clamp((core_foam * 1.15 + expansion_foam * 1.1 + hop_foam) * foam_intensity, 0.0, 1.0);

	// Color: agua agitada -> espuma media -> espuma blanca intensa en los saltitos y choque
	vec3 col = mix(water_tint_color.rgb, foam_mid_color.rgb, smoothstep(0.08, 0.52, foam_mask));
	col = mix(col, foam_core_color.rgb, smoothstep(0.42, 0.88, foam_mask + hop_foam * 0.45));

	float alpha = clamp(max(foam_mask * 0.96, churn_halo * 0.38), 0.0, 1.0);
	alpha *= outer_fade * base_alpha;

	if (alpha < 0.01) discard;

	ALBEDO = col;
	EMISSION = col * (0.22 + foam_mask * 0.28 + hop_foam * 0.2);
	ALPHA = alpha;
}

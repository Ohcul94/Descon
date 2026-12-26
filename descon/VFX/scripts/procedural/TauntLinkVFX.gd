extends Node3D
class_name TauntLinkVFX

## Vínculo 3D volumétrico autoritativo de Provocación (Taunt).
## Todo se renderiza a la altura real de las naves (no en el piso):
## - Collar energético cilíndrico 3D + anillo orbital 3D envolviendo la nave enemiga.
## - Doble punta cónica 3D volumétrica frente al enemigo apuntando al jugador objetivo.
## - Haz tubular cilíndrico 3D con Fresnel y pulsos espirales viajando desde la nave
##   enemiga hasta la nave del jugador que lo provocó.

static var _collar_mesh: CylinderMesh = null
static var _collar_mat: ShaderMaterial = null
static var _orbit_mesh: TorusMesh = null
static var _orbit_mat: StandardMaterial3D = null
static var _beam_mesh: CylinderMesh = null
static var _cone_mesh: CylinderMesh = null
static var _cone_mat: ShaderMaterial = null

const COLLAR_SHADER_CODE := """
shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded, shadows_disabled, fog_disabled;

uniform vec4 color_outer : source_color = vec4(1.0, 0.14, 0.06, 1.0);
uniform vec4 color_inner : source_color = vec4(1.0, 0.72, 0.18, 1.0);

varying float v_h;

void vertex() {
	v_h = clamp((VERTEX.y + 0.575) / 1.15, 0.0, 1.0);
}

void fragment() {
	float v_center = 1.0 - abs(v_h - 0.5) * 2.0;
	float edge_fade = smoothstep(0.0, 0.35, v_center);

	float ang = UV.x * 6.283185 + TIME * 2.4;
	float segments = smoothstep(0.08, 0.48, abs(sin(ang * 2.0)));
	float helix = pow(0.5 + 0.5 * sin(UV.x * 18.8495 - v_h * 6.283185 + TIME * 5.2), 2.5);
	float pulse = 0.84 + 0.16 * sin(TIME * 7.5);

	float ndotv = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float fresnel = mix(0.4, 1.45, pow(1.0 - clamp(ndotv, 0.0, 1.0), 1.15));

	float mid_band = exp(-pow((v_h - 0.5) * 4.5, 2.0)) * (0.55 + 0.55 * segments);
	float mask = (mid_band + helix * 0.42 * edge_fade) * edge_fade * fresnel * pulse;

	vec3 col = mix(color_outer.rgb, color_inner.rgb, clamp(helix * 0.65 + mid_band * 0.4, 0.0, 1.0));
	ALBEDO = col * 2.05;
	ALPHA = clamp(mask, 0.0, 0.86);
}
"""

const CONE_SHADER_CODE := """
shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded, shadows_disabled, fog_disabled;

uniform vec4 color_base : source_color = vec4(1.0, 0.22, 0.08, 1.0);
uniform vec4 color_tip : source_color = vec4(1.0, 0.90, 0.42, 1.0);

varying float v_tip;

void vertex() {
	v_tip = clamp((VERTEX.y + 0.30) / 0.60, 0.0, 1.0);
}

void fragment() {
	float ndotv = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float fresnel = mix(0.55, 1.45, pow(1.0 - clamp(ndotv, 0.0, 1.0), 1.0));
	float pulse = 0.86 + 0.14 * sin(TIME * 9.0);
	vec3 col = mix(color_base.rgb, color_tip.rgb, clamp(v_tip * 0.85, 0.0, 1.0));
	ALBEDO = col * 2.45 * pulse;
	ALPHA = clamp((0.45 + 0.55 * v_tip) * fresnel, 0.0, 0.94);
}
"""

const BEAM_SHADER_CODE := """
shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded, shadows_disabled, fog_disabled;

uniform vec4 color_edge : source_color = vec4(1.0, 0.16, 0.06, 1.0);
uniform vec4 color_core : source_color = vec4(1.0, 0.84, 0.28, 1.0);
uniform float beam_length = 4.0;
uniform float fade_alpha : hint_range(0.0, 1.0) = 1.0;

varying float v_along;

void vertex() {
	// CylinderMesh va de Y = -0.5 (enemigo) a Y = +0.5 (jugador provocador)
	v_along = clamp(VERTEX.y + 0.5, 0.0, 1.0);
}

void fragment() {
	// Desvanecimiento suave en los dos extremos para no chocar brusco con los cascos
	float end_fade = smoothstep(0.0, 0.14, v_along) * smoothstep(1.0, 0.86, v_along);

	// Volumen tubular 3D real usando NORMAL vs VIEW
	float ndotv = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float tube_core = pow(clamp(ndotv, 0.0, 1.0), 1.65);
	float tube_rim = pow(1.0 - clamp(ndotv, 0.0, 1.0), 1.8) * 0.55;

	// Hélices y anillos de energía viajando del enemigo (0) hacia el jugador provocador (1)
	float len_scale = max(beam_length, 1.5);
	float spiral1 = pow(0.5 + 0.5 * sin((v_along * len_scale * 1.25 - TIME * 4.8 + UV.x * 2.0) * 6.283185), 3.0);
	float ring_pulse = pow(0.5 + 0.5 * sin((v_along * len_scale * 0.72 - TIME * 3.6) * 6.283185), 4.0);

	float energy = (tube_core * (0.48 + 0.78 * ring_pulse) + (tube_rim + spiral1 * 0.52) * 0.65) * end_fade;
	vec3 col = mix(color_edge.rgb, color_core.rgb, clamp(tube_core * 0.82 + ring_pulse * 0.45, 0.0, 1.0));

	ALBEDO = col * 2.25;
	ALPHA = clamp(energy * fade_alpha * 0.84, 0.0, 0.90);
}
"""

var _collar_node: MeshInstance3D = null
var _orbit_ring_node: MeshInstance3D = null
var _pointer_front: MeshInstance3D = null
var _pointer_back: MeshInstance3D = null
var _beam_node: MeshInstance3D = null
var _beam_mat: ShaderMaterial = null
var _target_alpha: float = 1.0
var _current_alpha: float = 0.0

static func _ensure_shared_resources() -> void:
	if _collar_mesh != null:
		return

	_collar_mesh = CylinderMesh.new()
	_collar_mesh.top_radius = 1.18
	_collar_mesh.bottom_radius = 1.08
	_collar_mesh.height = 1.15
	_collar_mesh.radial_segments = 32
	_collar_mesh.rings = 1
	_collar_mesh.cap_top = false
	_collar_mesh.cap_bottom = false

	var collar_shader: Shader = Shader.new()
	collar_shader.code = COLLAR_SHADER_CODE
	_collar_mat = ShaderMaterial.new()
	_collar_mat.shader = collar_shader
	_collar_mat.render_priority = 2

	_orbit_mesh = TorusMesh.new()
	_orbit_mesh.inner_radius = 1.14
	_orbit_mesh.outer_radius = 1.22
	_orbit_mesh.rings = 32
	_orbit_mesh.ring_segments = 8

	_orbit_mat = StandardMaterial3D.new()
	_orbit_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_orbit_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_orbit_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_orbit_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_orbit_mat.albedo_color = Color(2.6, 0.65, 0.16, 0.86)
	_orbit_mat.render_priority = 2

	# Tubo 3D sin tapas orientado sobre el eje Y (-0.5 a +0.5)
	_beam_mesh = CylinderMesh.new()
	_beam_mesh.top_radius = 0.15
	_beam_mesh.bottom_radius = 0.15
	_beam_mesh.height = 1.0
	_beam_mesh.radial_segments = 16
	_beam_mesh.rings = 1
	_beam_mesh.cap_top = false
	_beam_mesh.cap_bottom = false

	# Cono 3D volumétrico apuntando hacia +Y
	_cone_mesh = CylinderMesh.new()
	_cone_mesh.top_radius = 0.0
	_cone_mesh.bottom_radius = 0.24
	_cone_mesh.height = 0.60
	_cone_mesh.radial_segments = 6
	_cone_mesh.rings = 1

	var cone_shader: Shader = Shader.new()
	cone_shader.code = CONE_SHADER_CODE
	_cone_mat = ShaderMaterial.new()
	_cone_mat.shader = cone_shader
	_cone_mat.render_priority = 3

func _init() -> void:
	_ensure_shared_resources()
	name = "TauntLinkVFX"
	top_level = true

	_collar_node = MeshInstance3D.new()
	_collar_node.mesh = _collar_mesh
	_collar_node.material_override = _collar_mat
	_collar_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_collar_node)

	_orbit_ring_node = MeshInstance3D.new()
	_orbit_ring_node.mesh = _orbit_mesh
	_orbit_ring_node.material_override = _orbit_mat
	_orbit_ring_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_orbit_ring_node)

	_pointer_front = MeshInstance3D.new()
	_pointer_front.mesh = _cone_mesh
	_pointer_front.material_override = _cone_mat
	_pointer_front.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_pointer_front)

	_pointer_back = MeshInstance3D.new()
	_pointer_back.mesh = _cone_mesh
	_pointer_back.material_override = _cone_mat
	_pointer_back.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_pointer_back)

	var beam_shader: Shader = Shader.new()
	beam_shader.code = BEAM_SHADER_CODE
	_beam_mat = ShaderMaterial.new()
	_beam_mat.shader = beam_shader
	_beam_mat.render_priority = 2

	_beam_node = MeshInstance3D.new()
	_beam_node.mesh = _beam_mesh
	_beam_node.material_override = _beam_mat
	_beam_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_beam_node)

func _build_y_aligned_basis(dir: Vector3) -> Basis:
	var y_axis: Vector3 = dir.normalized()
	var ref_up: Vector3 = Vector3.UP if absf(y_axis.y) < 0.96 else Vector3.RIGHT
	var x_axis: Vector3 = ref_up.cross(y_axis).normalized()
	var z_axis: Vector3 = x_axis.cross(y_axis).normalized()
	return Basis(x_axis, y_axis, z_axis)

func update_link(enemy_pos_3d: Vector3, target_pos_3d: Vector3, delta: float, has_target: bool, ring_scale: float = 1.0) -> void:
	_current_alpha = lerpf(_current_alpha, _target_alpha if has_target else 0.0, clampf(delta * 10.0, 0.0, 1.0))
	var t_sec: float = float(Time.get_ticks_msec()) * 0.001

	# Collar cilíndrico 3D y anillo orbital 3D centrados en la NAVE del enemigo (no en el piso)
	_collar_node.global_position = enemy_pos_3d
	var pulse_scale: float = ring_scale * (0.96 + 0.06 * sin(t_sec * 7.5))
	_collar_node.scale = Vector3(pulse_scale, ring_scale, pulse_scale)

	_orbit_ring_node.global_position = enemy_pos_3d
	_orbit_ring_node.rotation = Vector3(0.45, t_sec * 2.8, 0.28)
	_orbit_ring_node.scale = Vector3(pulse_scale, pulse_scale, pulse_scale)

	if not has_target:
		_beam_node.visible = false
		_pointer_front.visible = false
		_pointer_back.visible = false
		return

	var to_target: Vector3 = target_pos_3d - enemy_pos_3d
	var dist: float = to_target.length()
	if dist < 0.35:
		_beam_node.visible = false
		_pointer_front.visible = false
		_pointer_back.visible = false
		return

	var dir: Vector3 = to_target / dist
	var aligned_basis: Basis = _build_y_aligned_basis(dir)

	# Doble punta cónica 3D volumétrica al frente de la nave enemiga apuntando hacia la nave del jugador
	_pointer_front.visible = true
	_pointer_back.visible = true
	var surge: float = sin(t_sec * 8.5) * 0.14
	var base_offset: float = maxf(1.25, 1.32 * ring_scale) + surge
	var cone_scale: float = clampf(ring_scale * 0.92, 0.78, 1.4)

	_pointer_front.global_position = enemy_pos_3d + dir * (base_offset + 0.38)
	_pointer_front.global_basis = aligned_basis.scaled(Vector3(cone_scale, cone_scale, cone_scale))

	_pointer_back.global_position = enemy_pos_3d + dir * base_offset
	_pointer_back.global_basis = aligned_basis.scaled(Vector3(cone_scale * 0.76, cone_scale * 0.76, cone_scale * 0.76))

	# Haz tubular 3D volumétrico entre el centro de la nave enemiga y el centro de la nave objetivo
	_beam_node.visible = true
	var mid: Vector3 = (enemy_pos_3d + target_pos_3d) * 0.5
	_beam_node.global_position = mid
	_beam_node.global_basis = aligned_basis.scaled(Vector3(1.0, dist, 1.0))

	if _beam_mat:
		_beam_mat.set_shader_parameter("beam_length", dist)
		_beam_mat.set_shader_parameter("fade_alpha", _current_alpha)

@tool
extends Node3D

@export_range(80.0, 800.0, 10.0) var range_px: float = 200.0:
	set(value):
		range_px = value
		_heal_radius_2d = value
		_update_range_visuals()

var _hover_time: float = 0.0
var _scale_factor: float = 0.02
var _z_correction: float = 1.0
var _heal_radius_2d: float = 200.0

var _floating: Node3D
var _core_crystal: MeshInstance3D
var _ring_h: MeshInstance3D
var _ring_v: MeshInstance3D
var _motes: Array[MeshInstance3D] = []
var _beacon_light: OmniLight3D
var _range_disc: MeshInstance3D
var _range_mat: ShaderMaterial
var _range_wall: MeshInstance3D
var _wall_mat: ShaderMaterial
var _ambient_particles: GPUParticles3D
var _pulse_particles: GPUParticles3D
var _pulse_tween: Tween

const _FLARE_TEX: Texture2D = preload("res://VFX/textures/T_VFX_Flare_15.PNG")
const _NOISE_TEX: Texture2D = preload("res://VFX/textures/T_VFX_Noise21d_tiled.png")

func _ready() -> void:
	for child in get_children():
		child.queue_free()
	_motes.clear()
	if range_px > 0.0 and _heal_radius_2d <= 0.0:
		_heal_radius_2d = range_px
	_build_range_disc()
	_build_range_wall()
	_build_beacon_emitter()
	_setup_ambient_particles()
	_setup_pulse_particles()
	_update_range_visuals()

func _process(delta: float) -> void:
	if not is_instance_valid(_floating):
		return
	_hover_time += delta

	_floating.position.y = 0.85 + sin(_hover_time * 1.8) * 0.1
	if is_instance_valid(_core_crystal):
		_core_crystal.rotation.y += delta * 1.2
	if is_instance_valid(_ring_h):
		_ring_h.rotation.y += delta * 1.1
	if is_instance_valid(_ring_v):
		_ring_v.rotation.x += delta * 0.85
		_ring_v.rotation.z += delta * 0.55

	for i in _motes.size():
		var mote := _motes[i]
		if not is_instance_valid(mote):
			continue
		var angle: float = _hover_time * 1.4 + float(i) * TAU / float(maxi(1, _motes.size()))
		var r: float = 0.42 + sin(_hover_time * 1.5 + float(i)) * 0.06
		mote.position = Vector3(cos(angle) * r, sin(_hover_time * 2.4 + i) * 0.1, sin(angle) * r)

func _build_range_disc() -> void:
	_range_disc = MeshInstance3D.new()
	_range_disc.name = "RangeDisc"
	_range_disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_range_disc.position.y = 0.03

	var plane := PlaneMesh.new()
	plane.size = Vector2(2.0, 2.0)
	_range_disc.mesh = plane

	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode blend_mix, depth_draw_never, depth_test_disabled, cull_disabled, unshaded;

uniform vec4 base_color : source_color = vec4(0.15, 0.95, 0.5, 1.0);
uniform vec4 rim_color : source_color = vec4(0.45, 1.55, 0.9, 1.0);
uniform float pulse_progress : hint_range(-0.2, 1.2) = -0.2;
uniform float pulse_alpha : hint_range(0.0, 2.0) = 0.0;
uniform sampler2D noise_tex : source_color;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float inside = 1.0 - smoothstep(0.96, 1.0, r);
	float angle = atan(p.y, p.x);

	float n = texture(noise_tex, vec2(angle / 6.283185 + TIME * 0.05, r * 1.3 - TIME * 0.25)).r;
	float fill = (0.09 + 0.07 * n) * (1.0 - r * 0.35);
	float border = exp(-pow((r - 0.95) * 32.0, 2.0)) * 0.78;
	float inner_ring = exp(-pow((r - 0.22) * 28.0, 2.0)) * 0.35;
	float wave = exp(-pow((r - pulse_progress) * 11.0, 2.0)) * pulse_alpha;

	float alpha = (fill + border + inner_ring + wave) * inside;
	vec3 col = mix(base_color.rgb, rim_color.rgb, clamp(border + wave * 0.8 + inner_ring * 0.5, 0.0, 1.0));

	ALBEDO = col;
	ALPHA = clamp(alpha, 0.0, 0.92);
}
"""
	_range_mat = ShaderMaterial.new()
	_range_mat.render_priority = 2
	_range_mat.shader = sh
	_range_mat.set_shader_parameter("base_color", Color(0.15, 0.95, 0.5, 1.0))
	_range_mat.set_shader_parameter("rim_color", Color(0.45, 1.6, 0.95, 1.0))
	_range_mat.set_shader_parameter("pulse_progress", -0.2)
	_range_mat.set_shader_parameter("pulse_alpha", 0.0)
	_range_mat.set_shader_parameter("noise_tex", _NOISE_TEX)
	_range_disc.material_override = _range_mat
	add_child(_range_disc)

func _build_range_wall() -> void:
	_range_wall = MeshInstance3D.new()
	_range_wall.name = "RangeWall"
	_range_wall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_range_wall.position.y = 1.85

	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.06
	cyl.bottom_radius = 1.0
	cyl.height = 3.7
	cyl.radial_segments = 48
	cyl.rings = 1
	cyl.cap_top = false
	cyl.cap_bottom = false
	_range_wall.mesh = cyl

	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded;

uniform vec4 base_color : source_color = vec4(0.15, 0.95, 0.5, 1.0);
uniform vec4 tip_color : source_color = vec4(0.45, 1.65, 0.95, 1.0);
uniform float wall_alpha : hint_range(0.0, 1.0) = 0.28;
uniform float pulse_boost : hint_range(0.0, 1.5) = 0.0;
uniform sampler2D noise_tex : source_color;

varying float v_h;

void vertex() {
	v_h = clamp((VERTEX.y + 1.85) / 3.7, 0.0, 1.0);
}

void fragment() {
	// Doble capa de ruido subiendo para simular ondas de llamas suaves
	vec2 uv1 = vec2(UV.x * 4.0 + TIME * 0.06, v_h * 2.2 - TIME * 0.75);
	vec2 uv2 = vec2(UV.x * 7.0 - TIME * 0.1, v_h * 3.4 - TIME * 1.15);
	float n1 = texture(noise_tex, uv1).r;
	float n2 = texture(noise_tex, uv2).r;
	float flames = clamp(n1 * 0.6 + n2 * 0.55, 0.0, 1.0);

	// Altura ondulada arriba (evita corte recto/rústico)
	float wave_top = 0.62 + 0.14 * sin(UV.x * 18.84955 + TIME * 2.0) + 0.22 * flames;
	float top_fade = 1.0 - smoothstep(0.22, clamp(wave_top, 0.3, 1.0), v_h);
	float bottom_fade = smoothstep(0.0, 0.12, v_h);

	// Más tenue de frente para no tapar la acción adentro, más notorio en el contorno
	float ndotv = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float rim = mix(0.32, 1.15, pow(1.0 - clamp(ndotv, 0.0, 1.0), 1.15));

	// Brillo sutil en la base conectada con el disco del suelo
	float base_glow = exp(-v_h * 5.5) * 0.55;

	float intensity = (flames * 0.85 + base_glow) * top_fade * bottom_fade * rim;
	vec3 col = mix(base_color.rgb, tip_color.rgb, clamp(flames * 0.7 + base_glow, 0.0, 1.0));

	ALBEDO = col;
	ALPHA = clamp(intensity * (wall_alpha + pulse_boost), 0.0, 0.85);
}
"""
	_wall_mat = ShaderMaterial.new()
	_wall_mat.render_priority = 2
	_wall_mat.shader = sh
	_wall_mat.set_shader_parameter("base_color", Color(0.15, 0.95, 0.5, 1.0))
	_wall_mat.set_shader_parameter("tip_color", Color(0.45, 1.65, 0.95, 1.0))
	_wall_mat.set_shader_parameter("wall_alpha", 0.28)
	_wall_mat.set_shader_parameter("pulse_boost", 0.0)
	_wall_mat.set_shader_parameter("noise_tex", _NOISE_TEX)
	_range_wall.material_override = _wall_mat
	add_child(_range_wall)

func _build_beacon_emitter() -> void:
	# Pedestal en el suelo indicando el punto emisor
	var base_pad := MeshInstance3D.new()
	base_pad.name = "EmitterPad"
	base_pad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pad_mesh := CylinderMesh.new()
	pad_mesh.top_radius = 0.22
	pad_mesh.bottom_radius = 0.34
	pad_mesh.height = 0.1
	pad_mesh.radial_segments = 6
	base_pad.mesh = pad_mesh
	var pad_mat := StandardMaterial3D.new()
	pad_mat.albedo_color = Color(0.12, 0.22, 0.18, 1.0)
	pad_mat.emission_enabled = true
	pad_mat.emission = Color(0.15, 0.95, 0.5, 1.0)
	pad_mat.emission_energy_multiplier = 0.7
	pad_mat.metallic = 0.6
	pad_mat.roughness = 0.35
	base_pad.material_override = pad_mat
	base_pad.position.y = 0.05
	add_child(base_pad)

	# Haz vertical suave que conecta la base con el núcleo emisor
	var beam := MeshInstance3D.new()
	beam.name = "EmitterBeam"
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.04
	cyl.bottom_radius = 0.16
	cyl.height = 0.85
	beam.mesh = cyl
	var beam_mat := StandardMaterial3D.new()
	beam_mat.albedo_color = Color(0.25, 1.35, 0.75, 0.32)
	beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	beam_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beam.material_override = beam_mat
	beam.position.y = 0.45
	add_child(beam)

	# Contenedor flotante del emisor central
	_floating = Node3D.new()
	_floating.name = "FloatingEmitter"
	_floating.position.y = 0.85
	add_child(_floating)

	# Cristal octaédrico central (emisor de las partículas de curación)
	_core_crystal = MeshInstance3D.new()
	_core_crystal.name = "CoreCrystal"
	_core_crystal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var crystal_mesh := SphereMesh.new()
	crystal_mesh.radius = 0.22
	crystal_mesh.height = 0.52
	crystal_mesh.radial_segments = 4
	crystal_mesh.rings = 2
	_core_crystal.mesh = crystal_mesh
	var core_mat := StandardMaterial3D.new()
	core_mat.albedo_color = Color(0.5, 1.6, 1.0, 1.0)
	core_mat.emission_enabled = true
	core_mat.emission = Color(0.35, 1.5, 0.85, 1.0)
	core_mat.emission_energy_multiplier = 2.2
	core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_core_crystal.material_override = core_mat
	_floating.add_child(_core_crystal)

	# Halo aditivo suave alrededor del cristal
	var core_halo := MeshInstance3D.new()
	core_halo.name = "CoreHalo"
	core_halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var halo_mesh := SphereMesh.new()
	halo_mesh.radius = 0.34
	halo_mesh.height = 0.68
	halo_mesh.radial_segments = 16
	halo_mesh.rings = 8
	core_halo.mesh = halo_mesh
	var halo_mat := StandardMaterial3D.new()
	halo_mat.albedo_color = Color(0.25, 1.25, 0.7, 0.22)
	halo_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	halo_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	halo_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	core_halo.material_override = halo_mat
	_floating.add_child(core_halo)

	var mat_ring := StandardMaterial3D.new()
	mat_ring.albedo_color = Color(0.35, 1.5, 0.85, 0.55)
	mat_ring.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat_ring.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat_ring.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	_ring_h = MeshInstance3D.new()
	_ring_h.name = "RingH"
	_ring_h.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var torus_h := TorusMesh.new()
	torus_h.inner_radius = 0.33
	torus_h.outer_radius = 0.38
	_ring_h.mesh = torus_h
	_ring_h.material_override = mat_ring
	_floating.add_child(_ring_h)

	_ring_v = MeshInstance3D.new()
	_ring_v.name = "RingV"
	_ring_v.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var torus_v := TorusMesh.new()
	torus_v.inner_radius = 0.39
	torus_v.outer_radius = 0.43
	_ring_v.mesh = torus_v
	_ring_v.material_override = mat_ring
	_ring_v.rotation_degrees = Vector3(58, 0, 22)
	_floating.add_child(_ring_v)

	var mat_mote := StandardMaterial3D.new()
	mat_mote.albedo_color = Color(0.55, 1.8, 1.1, 0.9)
	mat_mote.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat_mote.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat_mote.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	for i in range(4):
		var mote := MeshInstance3D.new()
		mote.name = "Mote%d" % i
		mote.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var ms := SphereMesh.new()
		ms.radius = 0.045
		ms.height = 0.09
		ms.radial_segments = 10
		ms.rings = 6
		mote.mesh = ms
		mote.material_override = mat_mote
		_floating.add_child(mote)
		_motes.append(mote)

	_beacon_light = OmniLight3D.new()
	_beacon_light.light_color = Color(0.3, 1.0, 0.6)
	_beacon_light.light_energy = 1.1
	_beacon_light.omni_range = 6.5
	_floating.add_child(_beacon_light)

func _make_flare_particle_material(grad_colors: PackedColorArray, grad_offsets: PackedFloat32Array) -> Dictionary:
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.billboard_keep_scale = true
	mat.albedo_texture = _FLARE_TEX

	var grad := Gradient.new()
	grad.offsets = grad_offsets
	grad.colors = grad_colors
	var grad_tex := GradientTexture1D.new()
	grad_tex.gradient = grad

	return {"mat": mat, "grad_tex": grad_tex}

func _setup_ambient_particles() -> void:
	var parts := GPUParticles3D.new()
	parts.name = "AmbientInside"
	parts.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parts.position.y = 0.12
	parts.amount = 24
	parts.lifetime = 1.6
	parts.one_shot = false
	parts.explosiveness = 0.0

	var res := _make_flare_particle_material(
		PackedColorArray([
			Color(0.25, 1.3, 0.7, 0.0),
			Color(0.4, 1.6, 0.9, 0.75),
			Color(0.2, 1.1, 0.6, 0.4),
			Color(0.15, 0.85, 0.45, 0.0)
		]),
		PackedFloat32Array([0.0, 0.22, 0.7, 1.0])
	)
	parts.material_override = res["mat"]

	var qm := QuadMesh.new()
	qm.size = Vector2(0.48, 0.48)
	parts.draw_pass_1 = qm

	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pm.emission_ring_axis = Vector3(0, 1, 0)
	pm.emission_ring_height = 0.2
	pm.emission_ring_inner_radius = 0.25
	pm.emission_ring_radius = 3.6
	pm.direction = Vector3.UP
	pm.spread = 18.0
	pm.gravity = Vector3(0, 0.12, 0)
	pm.initial_velocity_min = 0.35
	pm.initial_velocity_max = 0.85
	pm.scale_min = 0.18
	pm.scale_max = 0.36
	pm.color_ramp = res["grad_tex"]
	parts.process_material = pm

	add_child(parts)
	parts.emitting = true
	_ambient_particles = parts

func _setup_pulse_particles() -> void:
	var parts := GPUParticles3D.new()
	parts.name = "PulseBurstParticles"
	parts.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parts.position.y = 0.75
	parts.amount = 64
	parts.lifetime = 0.75
	parts.one_shot = true
	parts.explosiveness = 0.88
	parts.randomness = 0.25
	parts.emitting = false

	var res := _make_flare_particle_material(
		PackedColorArray([
			Color(0.55, 1.9, 1.1, 0.0),
			Color(0.45, 1.8, 0.95, 0.95),
			Color(0.2, 1.25, 0.65, 0.5),
			Color(0.15, 0.9, 0.45, 0.0)
		]),
		PackedFloat32Array([0.0, 0.12, 0.65, 1.0])
	)
	parts.material_override = res["mat"]

	var qm := QuadMesh.new()
	qm.size = Vector2(0.9, 0.9)
	parts.draw_pass_1 = qm

	var scale_curve := Curve.new()
	scale_curve.add_point(Vector2(0.0, 0.1))
	scale_curve.add_point(Vector2(0.2, 1.0))
	scale_curve.add_point(Vector2(1.0, 0.0))
	var scale_tex := CurveTexture.new()
	scale_tex.curve = scale_curve

	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.22
	pm.direction = Vector3(1, 0.15, 0)
	pm.spread = 180.0
	pm.flatness = 0.82
	pm.gravity = Vector3(0, -0.35, 0)
	pm.initial_velocity_min = 3.2
	pm.initial_velocity_max = 6.2
	pm.damping_min = 1.6
	pm.damping_max = 2.8
	pm.scale_min = 0.55
	pm.scale_max = 1.05
	pm.scale_curve = scale_tex
	pm.color_ramp = res["grad_tex"]
	parts.process_material = pm

	add_child(parts)
	_pulse_particles = parts

func _update_range_visuals() -> void:
	var radius_3d: float = maxf(_heal_radius_2d, 80.0) * _scale_factor
	if is_instance_valid(_range_disc):
		_range_disc.scale = Vector3(radius_3d, 1.0, radius_3d * _z_correction)
	if is_instance_valid(_range_wall):
		_range_wall.scale = Vector3(radius_3d, 1.0, radius_3d * _z_correction)
	if is_instance_valid(_ambient_particles):
		_ambient_particles.scale = Vector3(1.0, 1.0, _z_correction)
		if _ambient_particles.process_material is ParticleProcessMaterial:
			var apm := _ambient_particles.process_material as ParticleProcessMaterial
			apm.emission_ring_radius = maxf(radius_3d * 0.9, 0.5)
	if is_instance_valid(_pulse_particles):
		_pulse_particles.scale = Vector3(1.0, 1.0, _z_correction)
		if _pulse_particles.process_material is ParticleProcessMaterial:
			var ppm := _pulse_particles.process_material as ParticleProcessMaterial
			var speed: float = radius_3d / 0.55
			ppm.initial_velocity_min = speed * 0.65
			ppm.initial_velocity_max = speed * 1.15

func pulse(radius_2d: float = 200.0) -> void:
	if radius_2d > 0.0:
		_heal_radius_2d = radius_2d
	_update_range_visuals()

	if is_instance_valid(_pulse_particles):
		_pulse_particles.restart()
		_pulse_particles.emitting = true

	if is_instance_valid(_pulse_tween):
		_pulse_tween.kill()
	_pulse_tween = create_tween()
	_pulse_tween.set_parallel(true)

	if is_instance_valid(_range_mat):
		_range_mat.set_shader_parameter("pulse_progress", 0.0)
		_range_mat.set_shader_parameter("pulse_alpha", 1.15)
		_pulse_tween.tween_method(func(v: float):
			if is_instance_valid(_range_mat):
				_range_mat.set_shader_parameter("pulse_progress", v)
		, 0.0, 1.02, 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_pulse_tween.tween_method(func(v: float):
			if is_instance_valid(_range_mat):
				_range_mat.set_shader_parameter("pulse_alpha", v)
		, 1.15, 0.0, 0.6)

	if is_instance_valid(_wall_mat):
		_wall_mat.set_shader_parameter("pulse_boost", 0.25)
		_pulse_tween.tween_method(func(v: float):
			if is_instance_valid(_wall_mat):
				_wall_mat.set_shader_parameter("pulse_boost", v)
		, 0.25, 0.0, 0.55)

	if is_instance_valid(_core_crystal):
		_core_crystal.scale = Vector3(1.5, 1.5, 1.5)
		_pulse_tween.tween_property(_core_crystal, "scale", Vector3.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	if is_instance_valid(_beacon_light):
		_beacon_light.light_energy = 2.6
		_pulse_tween.tween_property(_beacon_light, "light_energy", 1.1, 0.45)

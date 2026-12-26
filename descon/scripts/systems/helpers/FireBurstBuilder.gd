class_name FireBurstBuilder
extends RefCounted

# ============================================================
# Constructores de explosiones circulares de fuego 3D (CPU y
# GPU con colisión contra Domo de Supervivencia).
# Extraído de EntityManager.gd.
# ============================================================

const CONE_FIRE_TEX = preload("res://VFX/textures/T_VFX_FireBall_s1_alpha.jpg")
const CONE_SPARK_TEX = preload("res://VFX/textures/T_VFX_sparks42.jpg")


static func make_circle_fire_burst(r3d: float, has_terrain: bool) -> Node3D:
	var root = Node3D.new()
	root.name = "CircleBurstRoot"
	var y_base = 0.1 if not has_terrain else 0.06

	var gather = CPUParticles3D.new()
	gather.name = "CircleGather"
	gather.amount = 160
	gather.lifetime = 0.55
	gather.explosiveness = 0.08
	gather.randomness = 0.7
	gather.one_shot = true
	gather.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	gather.emission_sphere_radius = maxf(r3d * 0.1, 0.05)
	gather.direction = Vector3(0, 0.25, 0)
	gather.spread = 88.0
	gather.gravity = Vector3(0, 0.4, 0)
	gather.initial_velocity_min = 0.3
	gather.initial_velocity_max = 1.2
	gather.scale_amount_min = 0.8
	gather.scale_amount_max = 1.7
	var ga_curve = Curve.new()
	ga_curve.add_point(Vector2(0.0, 0.25))
	ga_curve.add_point(Vector2(0.2, 1.0))
	ga_curve.add_point(Vector2(0.75, 0.9))
	ga_curve.add_point(Vector2(1.0, 0.15))
	gather.scale_amount_curve = ga_curve
	var ga_grad = Gradient.new()
	ga_grad.set_color(0, Color(1.7, 1.15, 0.4, 1.0))
	ga_grad.add_point(0.35, Color(1.4, 0.6, 0.1, 0.95))
	ga_grad.set_color(1, Color(0.8, 0.2, 0.02, 0.4))
	gather.color_ramp = ga_grad
	var ga_mesh = QuadMesh.new()
	ga_mesh.size = Vector2(1.1, 1.4)
	gather.mesh = ga_mesh
	var ga_mat = StandardMaterial3D.new()
	ga_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ga_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	ga_mat.vertex_color_use_as_albedo = true
	ga_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ga_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	ga_mat.albedo_texture = CONE_FIRE_TEX
	ga_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	gather.material_override = ga_mat
	gather.position.y = y_base
	gather.emitting = false
	root.add_child(gather)

	var burst = CPUParticles3D.new()
	burst.name = "CircleFireBurst"
	burst.amount = 220
	burst.lifetime = 0.95
	burst.explosiveness = 1.0
	burst.randomness = 0.45
	burst.one_shot = true
	burst.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	burst.emission_sphere_radius = maxf(r3d * 0.12, 0.05)
	burst.direction = Vector3(0, 0.18, 0)
	burst.spread = 88.0
	burst.gravity = Vector3(0, 0.15, 0)
	burst.initial_velocity_min = r3d * 1.25
	burst.initial_velocity_max = r3d * 1.9
	burst.scale_amount_min = 0.9
	burst.scale_amount_max = 1.9
	var g_curve = Curve.new()
	g_curve.add_point(Vector2(0.0, 0.55))
	g_curve.add_point(Vector2(0.12, 1.0))
	g_curve.add_point(Vector2(0.7, 0.85))
	g_curve.add_point(Vector2(1.0, 0.0))
	burst.scale_amount_curve = g_curve
	var g_grad = Gradient.new()
	g_grad.set_color(0, Color(1.7, 1.15, 0.4, 1.0))
	g_grad.add_point(0.22, Color(1.4, 0.6, 0.1, 0.95))
	g_grad.add_point(0.6, Color(0.95, 0.28, 0.04, 0.75))
	g_grad.set_color(1, Color(0.35, 0.05, 0.0, 0.0))
	burst.color_ramp = g_grad
	var g_mesh = QuadMesh.new()
	g_mesh.size = Vector2(1.2, 1.55)
	burst.mesh = g_mesh
	var g_mat = StandardMaterial3D.new()
	g_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	g_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	g_mat.vertex_color_use_as_albedo = true
	g_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	g_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	g_mat.albedo_texture = CONE_FIRE_TEX
	g_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	burst.material_override = g_mat
	burst.position.y = y_base
	burst.emitting = false
	root.add_child(burst)

	var sparks = CPUParticles3D.new()
	sparks.name = "CircleSparkBurst"
	sparks.amount = 120
	sparks.lifetime = 1.05
	sparks.explosiveness = 1.0
	sparks.one_shot = true
	sparks.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	sparks.emission_sphere_radius = maxf(r3d * 0.1, 0.04)
	sparks.direction = Vector3(0, 0.15, 0)
	sparks.spread = 88.0
	sparks.gravity = Vector3(0, -0.35, 0)
	sparks.initial_velocity_min = r3d * 1.4
	sparks.initial_velocity_max = r3d * 2.15
	sparks.scale_amount_min = 0.28
	sparks.scale_amount_max = 0.6
	var s_grad = Gradient.new()
	s_grad.set_color(0, Color(2.5, 1.7, 0.6, 1.0))
	s_grad.add_point(0.45, Color(1.5, 0.6, 0.12, 0.9))
	s_grad.set_color(1, Color(0.5, 0.1, 0.0, 0.0))
	sparks.color_ramp = s_grad
	var s_mesh = QuadMesh.new()
	s_mesh.size = Vector2(0.36, 0.36)
	sparks.mesh = s_mesh
	var s_mat = StandardMaterial3D.new()
	s_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	s_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	s_mat.vertex_color_use_as_albedo = true
	s_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	s_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	s_mat.albedo_texture = CONE_SPARK_TEX
	s_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	sparks.material_override = s_mat
	sparks.position.y = y_base
	sparks.emitting = false
	root.add_child(sparks)

	var tw = root.create_tween()
	tw.tween_interval(0.01)
	tw.tween_callback(func():
		if is_instance_valid(gather):
			gather.restart()
			gather.emitting = true
	)
	tw.tween_interval(0.22)
	tw.tween_callback(func():
		if is_instance_valid(burst):
			burst.restart()
			burst.emitting = true
		if is_instance_valid(sparks):
			sparks.restart()
			sparks.emitting = true
	)
	return root


static func make_gpu_burst_particles(cfg: Dictionary) -> GPUParticles3D:
	var p = GPUParticles3D.new()
	p.name = str(cfg.get("name", "BurstParticles"))
	p.amount = int(cfg.get("amount", 100))
	p.lifetime = float(cfg.get("lifetime", 1.0))
	p.one_shot = true
	p.explosiveness = float(cfg.get("explosiveness", 1.0))
	p.randomness = float(cfg.get("randomness", 0.4))
	p.fixed_fps = 60
	p.interpolate = true
	p.local_coords = false
	p.visibility_aabb = cfg.get("vis_aabb", AABB(Vector3(-12, -6, -12), Vector3(24, 12, 24)))
	p.position.y = float(cfg.get("y", 0.0))

	var pm = ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = float(cfg.get("emission_radius", 0.1))
	pm.direction = cfg.get("direction", Vector3.UP)
	pm.spread = float(cfg.get("spread", 88.0))
	pm.gravity = cfg.get("gravity", Vector3.ZERO)
	pm.initial_velocity_min = float(cfg.get("vel_min", 1.0))
	pm.initial_velocity_max = float(cfg.get("vel_max", 2.0))
	pm.scale_min = float(cfg.get("scale_min", 1.0))
	pm.scale_max = float(cfg.get("scale_max", 1.0))
	if cfg.get("curve") is Curve:
		pm.scale_curve = cfg.get("curve") as Curve
	if cfg.get("gradient") is Gradient:
		pm.color_ramp = cfg.get("gradient") as Gradient
	pm.collision_mode = ParticleProcessMaterial.COLLISION_RIGID
	pm.collision_bounce = float(cfg.get("bounce", 0.3))
	pm.collision_friction = float(cfg.get("friction", 0.7))
	p.process_material = pm

	var quad = QuadMesh.new()
	quad.size = cfg.get("quad", Vector2(1.2, 1.55))
	var mat = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	if cfg.get("texture") is Texture2D:
		mat.albedo_texture = cfg.get("texture") as Texture2D
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	quad.material = mat
	p.draw_pass_1 = quad
	p.emitting = false
	return p


static func make_circle_fire_burst_shielded(r3d: float, has_terrain: bool) -> Node3D:
	var root = Node3D.new()
	root.name = "CircleBurstRoot"
	var y_base = 0.1 if not has_terrain else 0.06

	var travel = r3d * 2.6 + 4.0
	var vis = AABB(Vector3(-travel, -travel * 0.6, -travel), Vector3(travel * 2.0, travel * 1.6, travel * 2.0))

	var ga_curve = Curve.new()
	ga_curve.add_point(Vector2(0.0, 0.25))
	ga_curve.add_point(Vector2(0.2, 1.0))
	ga_curve.add_point(Vector2(0.75, 0.9))
	ga_curve.add_point(Vector2(1.0, 0.15))
	var ga_grad = Gradient.new()
	ga_grad.set_color(0, Color(1.7, 1.15, 0.4, 1.0))
	ga_grad.add_point(0.35, Color(1.4, 0.6, 0.1, 0.95))
	ga_grad.set_color(1, Color(0.8, 0.2, 0.02, 0.4))
	var gather = make_gpu_burst_particles({
		"name": "CircleGather", "amount": 160, "lifetime": 0.55, "explosiveness": 0.08,
		"randomness": 0.7, "emission_radius": maxf(r3d * 0.1, 0.05),
		"direction": Vector3(0, 0.25, 0), "spread": 88.0, "gravity": Vector3(0, 0.4, 0),
		"vel_min": 0.3, "vel_max": 1.2, "scale_min": 0.8, "scale_max": 1.7,
		"curve": ga_curve, "gradient": ga_grad, "quad": Vector2(1.1, 1.4),
		"texture": CONE_FIRE_TEX, "y": y_base, "vis_aabb": vis
	})
	root.add_child(gather)

	var g_curve = Curve.new()
	g_curve.add_point(Vector2(0.0, 0.55))
	g_curve.add_point(Vector2(0.12, 1.0))
	g_curve.add_point(Vector2(0.7, 0.85))
	g_curve.add_point(Vector2(1.0, 0.0))
	var g_grad = Gradient.new()
	g_grad.set_color(0, Color(1.7, 1.15, 0.4, 1.0))
	g_grad.add_point(0.22, Color(1.4, 0.6, 0.1, 0.95))
	g_grad.add_point(0.6, Color(0.95, 0.28, 0.04, 0.75))
	g_grad.set_color(1, Color(0.35, 0.05, 0.0, 0.0))
	var burst = make_gpu_burst_particles({
		"name": "CircleFireBurst", "amount": 220, "lifetime": 0.95, "explosiveness": 1.0,
		"randomness": 0.45, "emission_radius": maxf(r3d * 0.12, 0.05),
		"direction": Vector3(0, 0.18, 0), "spread": 88.0, "gravity": Vector3(0, 0.15, 0),
		"vel_min": r3d * 1.25, "vel_max": r3d * 1.9,
		"scale_min": 0.9, "scale_max": 1.9,
		"curve": g_curve, "gradient": g_grad, "quad": Vector2(1.2, 1.55),
		"texture": CONE_FIRE_TEX, "y": y_base, "vis_aabb": vis,
		"bounce": 0.35, "friction": 0.65
	})
	root.add_child(burst)

	var s_grad = Gradient.new()
	s_grad.set_color(0, Color(2.5, 1.7, 0.6, 1.0))
	s_grad.add_point(0.45, Color(1.5, 0.6, 0.12, 0.9))
	s_grad.set_color(1, Color(0.5, 0.1, 0.0, 0.0))
	var sparks = make_gpu_burst_particles({
		"name": "CircleSparkBurst", "amount": 120, "lifetime": 1.05, "explosiveness": 1.0,
		"emission_radius": maxf(r3d * 0.1, 0.04),
		"direction": Vector3(0, 0.15, 0), "spread": 88.0, "gravity": Vector3(0, -0.35, 0),
		"vel_min": r3d * 1.4, "vel_max": r3d * 2.15,
		"scale_min": 0.28, "scale_max": 0.6,
		"gradient": s_grad, "quad": Vector2(0.36, 0.36),
		"texture": CONE_SPARK_TEX, "y": y_base, "vis_aabb": vis,
		"bounce": 0.5, "friction": 0.5
	})
	root.add_child(sparks)

	var tw = root.create_tween()
	tw.tween_interval(0.01)
	tw.tween_callback(func():
		if is_instance_valid(gather):
			gather.restart()
			gather.emitting = true
	)
	tw.tween_interval(0.22)
	tw.tween_callback(func():
		if is_instance_valid(burst):
			burst.restart()
			burst.emitting = true
		if is_instance_valid(sparks):
			sparks.restart()
			sparks.emitting = true
	)
	return root


static func create_dome_particle_colliders(parent: Node, center_world: Vector3, r3d: float) -> Node3D:
	var root = Node3D.new()
	root.name = "DomeParticleColliders"
	if is_instance_valid(parent):
		parent.add_child(root)
	root.position = center_world
	var radius = maxf(r3d, 0.15)
	for z_off in [-0.5, 0.0, 0.5]:
		var col = GPUParticlesCollisionSphere3D.new()
		col.name = "DomeCollider_%d" % int(round((z_off + 0.5) * 2.0))
		col.radius = radius
		col.position = Vector3(0.0, 0.0, z_off * radius)
		root.add_child(col)
	return root

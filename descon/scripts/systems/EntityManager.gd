extends Node

# EntityManager.gd (v1.0 - Gestor de Entidades de Red Desacoplado)

var world = null

var remote_players = {}
var enemies = {}
var enemy_pool = []
var active_areas = {} # Cache de zonas de efecto (Humo, etc)
var healer_totem_targets = {} # Targets targeteables del Oráculo
var frost_last_pos = {} # Ultimo punto del camino de escarcha por caster {ownerId: {p: Vector2, t: int}}
var _frost_flake_tex: Texture2D = null # Copo de nieve procedural, generado una sola vez
var loot_drops = {} # Cache de botines activos en el mapa
var resource_nodes = {} # Cache de nodos de recursos recolectables {node_id: ResourceNode}
var _pending_resource_nodes: Array = [] # Nodos recibidos antes de que el mundo esté listo
var active_laser_tracking = {} # Indicadores que siguen al jugador {enemy_id: {indicator, target_id}}
var active_wind_walls = {} # Paredes de viento en fase de carga {wall_id: Node2D}
var active_fireballs = {} # Bolas de fuego dinámicas (tipo sol) {enemy_id_mId: Node2D} (v901.0)
var active_meteors = {} # Meteoritos activos {key: {warn_3d, meteor_3d, fall_s, landed}} (v411)
var active_meteor_zones = {} # Zonas persistentes de meteoritos {mId: {zone_2d, elapsed}}
var death_marks = {} # Marks de Ejecución Directa {mark_key: {enemy_id, node, target_id}}
var active_ascensions = {} # Saltos de Ascensión Telúrica {enemy_id: {node, tw_offsets, warn_timer, beam_3d}} (v414)
var enemy_cast_visuals = {} # Casteo generico enemigo {enemyId: {mId: {visual3D, bg, fg, label, startTime, duration, enemyNode}}}
var boss_action_handler: BossActionHandler = null
var basic_attack_vfx: Node = null
var _recently_dead_enemy_pos: Dictionary = {}
const _DAMAGE_TEXT_SCRIPT = preload("res://scripts/ui/DamageText.gd")
var _vfx_ult_bloom_scene: PackedScene = null
var _vfx_ult_sanctuary_scene: PackedScene = null
var _vfx_ult_disruptor_scene: PackedScene = null
var _vfx_ult_fortress_scene: PackedScene = null
var _vfx_smoke_storm_scene: PackedScene = null
var _vfx_wind_barrier_scene: PackedScene = null
var _vfx_resurrection_beam_scene: PackedScene = null
var _vfx_ult_phantom_scene: PackedScene = null
var zone_cleanup_timer = 0.0
const ZONE_CLEANUP_INTERVAL = 1.0
var is_in_strange_dimension: bool = false

const ENEMY_SCENE = preload("res://scenes/entities/Enemy.tscn")
const SHIP_SCENE = preload("res://scenes/entities/Ship.tscn")
const LOOT_DROP_SCRIPT = preload("res://scripts/entities/LootDrop.gd")
const RESOURCE_NODE_SCRIPT = preload("res://scripts/entities/ResourceNode.gd")
const WIND_BARRIER_VFX_SCENE = "res://VFX/scenes/shields/VFX_Shield_green_plane.tscn"
const VFX_SHIELD_GREEN_SCENE = "res://VFX/scenes/shields/VFX_Shield_green.tscn"
const BASIC_ATTACK_VFX_SCRIPT = preload("res://VFX/scripts/visuals/BasicAttackVFX.gd")
const BEACON_3D_SCRIPT = preload("res://VFX/scripts/procedural/Beacon3D.gd")
const METEOR_ZONE_SCRIPT = preload("res://VFX/scripts/visuals/MeteorZoneVisual.gd")
const FOLLOW_ORB_3D_SCRIPT = preload("res://scripts/entities/projectiles/FollowOrb3D.gd")

# Texturas precargadas estáticamente
const TEX_CURACION_TRANSP = preload("res://VFX/textures/skills/Curacion(Transp).png")
const SMOKE_TEXTURE = preload("res://VFX/textures/T_VFX_Smoke_4_alpha.PNG")
const FROST_GLOW_TEX = preload("res://VFX/textures/T_VFX_Glo31.png")
const FROST_STREAK_TEX = preload("res://VFX/textures/T_VFX_sparks112.jpg")
const TEX_ESFERA_AZUL_1 = preload("res://assets/Esferas/EsferaAzul1.png")
const TEX_ESFERA_VERDE_1 = preload("res://assets/Esferas/EsferaVerde1.png")
const CONE_FIRE_TEX = preload("res://VFX/textures/T_VFX_FireBall_s1_alpha.jpg")
const CONE_SPARK_TEX = preload("res://VFX/textures/T_VFX_sparks42.jpg")

# --- Flyweight Static Cache para Tormenta de Hielo (Zero Allocation / Zero Shader Hitch) ---
static var _is_charging_ground_mat: StandardMaterial3D = null
static var _is_charging_ring_mat: StandardMaterial3D = null
static var _is_ground_mat: StandardMaterial3D = null
static var _is_ring_outer_mat: StandardMaterial3D = null
static var _is_spike_mesh: CylinderMesh = null
static var _is_spike_mat: StandardMaterial3D = null
static var _is_spike_ppm_template: ParticleProcessMaterial = null
static var _is_spike_grad_tex: GradientTexture1D = null
static var _is_fog_mesh: SphereMesh = null
static var _is_fog_mat: StandardMaterial3D = null
static var _is_fog_ppm_template: ParticleProcessMaterial = null

# --- Flyweight Static Cache para Shockwave 3D de Definitivas (Zero Shader Hitch) ---
static var _ult_disc_mesh: CylinderMesh = null
static var _ult_ring_mesh: TorusMesh = null
static var _ult_disc_mat_template: StandardMaterial3D = null
static var _ult_ring_mat_template: StandardMaterial3D = null

static func _ensure_ult_shockwave_static_cache() -> void:
	if _ult_disc_mesh != null:
		return
	_ult_disc_mesh = CylinderMesh.new()
	_ult_disc_mesh.top_radius = 1.0
	_ult_disc_mesh.bottom_radius = 1.0
	_ult_disc_mesh.height = 0.015

	_ult_ring_mesh = TorusMesh.new()
	_ult_ring_mesh.outer_radius = 1.0
	_ult_ring_mesh.inner_radius = 0.95

	_ult_disc_mat_template = StandardMaterial3D.new()
	_ult_disc_mat_template.albedo_color = Color(1.0, 0.35, 0.15, 0.28)
	_ult_disc_mat_template.emission_enabled = true
	_ult_disc_mat_template.emission = Color(1.0, 0.35, 0.15)
	_ult_disc_mat_template.emission_energy_multiplier = 1.6
	_ult_disc_mat_template.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ult_disc_mat_template.cull_mode = BaseMaterial3D.CULL_DISABLED

	_ult_ring_mat_template = StandardMaterial3D.new()
	_ult_ring_mat_template.albedo_color = Color(1.0, 0.35, 0.15, 0.85)
	_ult_ring_mat_template.emission_enabled = true
	_ult_ring_mat_template.emission = Color(1.0, 0.35, 0.15)
	_ult_ring_mat_template.emission_energy_multiplier = 3.0
	_ult_ring_mat_template.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ult_ring_mat_template.cull_mode = BaseMaterial3D.CULL_DISABLED

static func _ensure_ice_storm_static_cache() -> void:
	if _is_ground_mat != null:
		return
	
	_is_charging_ground_mat = StandardMaterial3D.new()
	_is_charging_ground_mat.albedo_color = Color(0.3, 0.7, 1.0, 0.15)
	_is_charging_ground_mat.emission_enabled = true
	_is_charging_ground_mat.emission = Color(0.2, 0.6, 1.0)
	_is_charging_ground_mat.emission_energy_multiplier = 0.8
	_is_charging_ground_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_is_charging_ground_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	_is_charging_ring_mat = StandardMaterial3D.new()
	_is_charging_ring_mat.albedo_color = Color(0.5, 0.85, 1.0, 0.8)
	_is_charging_ring_mat.emission_enabled = true
	_is_charging_ring_mat.emission = Color(0.3, 0.8, 1.0)
	_is_charging_ring_mat.emission_energy_multiplier = 2.5
	_is_charging_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_is_charging_ring_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	_is_ground_mat = StandardMaterial3D.new()
	_is_ground_mat.albedo_color = Color(0.4, 0.8, 1.0, 0.28)
	_is_ground_mat.emission_enabled = true
	_is_ground_mat.emission = Color(0.25, 0.7, 1.0)
	_is_ground_mat.emission_energy_multiplier = 1.0
	_is_ground_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_is_ground_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	_is_ring_outer_mat = StandardMaterial3D.new()
	_is_ring_outer_mat.albedo_color = Color(0.7, 0.95, 1.0, 0.85)
	_is_ring_outer_mat.emission_enabled = true
	_is_ring_outer_mat.emission = Color(0.4, 0.85, 1.0)
	_is_ring_outer_mat.emission_energy_multiplier = 3.0
	_is_ring_outer_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_is_ring_outer_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	_is_spike_mat = StandardMaterial3D.new()
	_is_spike_mat.albedo_color = Color(0.85, 0.95, 1.0, 0.95)
	_is_spike_mat.emission_enabled = true
	_is_spike_mat.emission = Color(0.4, 0.85, 1.0)
	_is_spike_mat.emission_energy_multiplier = 2.0
	_is_spike_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_is_spike_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	_is_spike_mesh = CylinderMesh.new()
	_is_spike_mesh.top_radius = 0.08
	_is_spike_mesh.bottom_radius = 0.0
	_is_spike_mesh.height = 0.65
	_is_spike_mesh.material = _is_spike_mat

	var grad = Gradient.new()
	grad.set_color(0, Color(0.7, 0.9, 1.0, 0.0))
	grad.add_point(0.1, Color(0.85, 0.95, 1.0, 1.0))
	grad.add_point(0.8, Color(0.9, 0.98, 1.0, 0.9))
	grad.set_color(grad.get_point_count() - 1, Color(1.0, 1.0, 1.0, 0.0))
	_is_spike_grad_tex = GradientTexture1D.new()
	_is_spike_grad_tex.gradient = grad

	_is_spike_ppm_template = ParticleProcessMaterial.new()
	_is_spike_ppm_template.direction = Vector3(0, -1, 0)
	_is_spike_ppm_template.spread = 2.0
	_is_spike_ppm_template.initial_velocity_min = 6.0
	_is_spike_ppm_template.initial_velocity_max = 9.5
	_is_spike_ppm_template.gravity = Vector3(0, -10.0, 0)
	_is_spike_ppm_template.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	_is_spike_ppm_template.scale_min = 0.7
	_is_spike_ppm_template.scale_max = 1.3
	_is_spike_ppm_template.color_ramp = _is_spike_grad_tex

	_is_fog_mat = StandardMaterial3D.new()
	_is_fog_mat.albedo_color = Color(0.6, 0.85, 1.0, 0.18)
	_is_fog_mat.emission_enabled = true
	_is_fog_mat.emission = Color(0.3, 0.7, 1.0)
	_is_fog_mat.emission_energy_multiplier = 0.5
	_is_fog_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_is_fog_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	_is_fog_mesh = SphereMesh.new()
	_is_fog_mesh.radius = 0.25
	_is_fog_mesh.height = 0.25
	_is_fog_mesh.material = _is_fog_mat

	_is_fog_ppm_template = ParticleProcessMaterial.new()
	_is_fog_ppm_template.direction = Vector3(0, 1, 0)
	_is_fog_ppm_template.spread = 45.0
	_is_fog_ppm_template.initial_velocity_min = 0.2
	_is_fog_ppm_template.initial_velocity_max = 0.6
	_is_fog_ppm_template.gravity = Vector3(0, 0.1, 0)
	_is_fog_ppm_template.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	_is_fog_ppm_template.scale_min = 0.8
	_is_fog_ppm_template.scale_max = 1.8

func _safe_free_node(target: Variant) -> void:
	if not is_instance_valid(target):
		return
	if target is Node3D:
		target.visible = false
	if target is Node:
		var p = target.get_parent()
		if is_instance_valid(p):
			p.remove_child(target)
		target.queue_free()
	elif target is Object and target.has_method("queue_free"):
		target.queue_free()

func _on_blast_area_cleanup(area_key: String, blast_node: Variant) -> void:
	active_areas.erase(area_key)
	if is_instance_valid(blast_node):
		blast_node.queue_free()

func _find_remote_player_by_id(target_id: String) -> Node2D:
	if target_id.is_empty(): return null
	if remote_players.has(target_id):
		return remote_players[target_id]
	for rp in remote_players.values():
		if is_instance_valid(rp):
			if str(rp.get("entity_id")) == target_id or str(rp.get("db_id")) == target_id or str(rp.get_meta("socket_id", "")) == target_id:
				return rp
	return null

# Explosión en 2 fases: 1) llamas se acumulan alrededor del centro/enemigo, 2) estallan hacia los costados hasta el rango
func _make_circle_fire_burst(r3d: float, has_terrain: bool) -> Node3D:
	var root = Node3D.new()
	root.name = "CircleBurstRoot"
	var y_base = 0.1 if not has_terrain else 0.06

	# --- FASE 1: acumulación alrededor del enemigo/centro (rápida, compacta) ---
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

	# --- FASE 2: estallido radial hasta el borde del rango (tras la acumulación) ---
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

	# --- Chispas/brasas desde el centro hacia el borde (más de lado que arriba) ---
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

	# Timeline: fase1 acumula cerca del enemigo → fase2 estalla hacia los costados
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

# Crea un GPUParticles3D equivalente a un sistema de CPUParticles3D de la explosión
# circular, con colisión de partículas activada (COLLISION_RIGID) para que rebote y
# resbale sobre el campo de fuerza del Domo de Supervivencia en vez de atravesarlo.
func _make_gpu_burst_particles(cfg: Dictionary) -> GPUParticles3D:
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
	# Colisión contra el domo (los GPUParticlesCollisionSphere3D se crean aparte)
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

# Explosión circular protegida por el campo de fuerza del Domo de Supervivencia.
# Réplica de _make_circle_fire_burst (mismas cantidades, velocidades, texturas,
# gradientes y timeline) pero en GPU con colisión → las brasas chocan contra el domo.
func _make_circle_fire_burst_shielded(r3d: float, has_terrain: bool) -> Node3D:
	var root = Node3D.new()
	root.name = "CircleBurstRoot"
	var y_base = 0.1 if not has_terrain else 0.06

	# Las colisiones solo ocurren dentro de visibility_aabb → cubrir todo el recorrido
	var travel = r3d * 2.6 + 4.0
	var vis = AABB(Vector3(-travel, -travel * 0.6, -travel), Vector3(travel * 2.0, travel * 1.6, travel * 2.0))

	# --- FASE 1: acumulación alrededor del centro/enemigo (rápida, compacta) ---
	var ga_curve = Curve.new()
	ga_curve.add_point(Vector2(0.0, 0.25))
	ga_curve.add_point(Vector2(0.2, 1.0))
	ga_curve.add_point(Vector2(0.75, 0.9))
	ga_curve.add_point(Vector2(1.0, 0.15))
	var ga_grad = Gradient.new()
	ga_grad.set_color(0, Color(1.7, 1.15, 0.4, 1.0))
	ga_grad.add_point(0.35, Color(1.4, 0.6, 0.1, 0.95))
	ga_grad.set_color(1, Color(0.8, 0.2, 0.02, 0.4))
	var gather = _make_gpu_burst_particles({
		"name": "CircleGather", "amount": 160, "lifetime": 0.55, "explosiveness": 0.08,
		"randomness": 0.7, "emission_radius": maxf(r3d * 0.1, 0.05),
		"direction": Vector3(0, 0.25, 0), "spread": 88.0, "gravity": Vector3(0, 0.4, 0),
		"vel_min": 0.3, "vel_max": 1.2, "scale_min": 0.8, "scale_max": 1.7,
		"curve": ga_curve, "gradient": ga_grad, "quad": Vector2(1.1, 1.4),
		"texture": CONE_FIRE_TEX, "y": y_base, "vis_aabb": vis
	})
	root.add_child(gather)

	# --- FASE 2: estallido radial hasta el borde del rango (tras la acumulación) ---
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
	var burst = _make_gpu_burst_particles({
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

	# --- Chispas/brasas desde el centro hacia el borde (más de lado que arriba) ---
	var s_grad = Gradient.new()
	s_grad.set_color(0, Color(2.5, 1.7, 0.6, 1.0))
	s_grad.add_point(0.45, Color(1.5, 0.6, 0.12, 0.9))
	s_grad.set_color(1, Color(0.5, 0.1, 0.0, 0.0))
	var sparks = _make_gpu_burst_particles({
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

	# Timeline: fase1 acumula cerca del enemigo → fase2 estalla hacia los costados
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

# Colisiones de partículas con la huella del Domo de Supervivencia.
# El domo se dibuja estirado en Z (correction_z) para verse circular en 2D, así que se
# usan 3 esferas encadenadas en Z: su unión cubre la elipse sin dejar pasar ninguna braza.
func _create_dome_particle_colliders(parent: Node, center_world: Vector3, r3d: float) -> Node3D:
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

func setup(world_ref):
	world = world_ref
	boss_action_handler = BossActionHandler.new()
	boss_action_handler.setup(self)
	boss_action_handler.active_meteors = active_meteors
	boss_action_handler.active_meteor_zones = active_meteor_zones
	boss_action_handler.death_marks = death_marks
	boss_action_handler.active_ascensions = active_ascensions
	add_child(boss_action_handler)
	basic_attack_vfx = BASIC_ATTACK_VFX_SCRIPT.new()
	basic_attack_vfx.setup(self)
	add_child(basic_attack_vfx)
	print("[EntityManager] Vinculado al controlador de mundo exitosamente.")
	
	# Suscripciones Centralizadas de Eventos de Red
	NetworkManager.enemy_cast_started.connect(_on_enemy_cast_started)
	NetworkManager.enemy_cast_ended.connect(_on_enemy_cast_ended)
	NetworkManager.enemy_cast_cancelled.connect(_on_enemy_cast_cancelled)
	NetworkManager.player_updated.connect(_on_player_updated)
	NetworkManager.player_stat_sync.connect(_on_remote_stat_sync)
	NetworkManager.player_disconnected.connect(_on_player_disconnected)
	NetworkManager.enemy_updated.connect(_on_enemy_updated)
	NetworkManager.remove_entity.connect(_on_remove_entity)
	NetworkManager.player_fired.connect(_on_player_fired)
	NetworkManager.enemy_fired.connect(_on_enemy_fired)
	NetworkManager.enemy_dead.connect(_on_enemy_dead)
	NetworkManager.aoi_entities_exited.connect(_on_aoi_entities_exited)
	NetworkManager.enemy_damaged.connect(_on_enemy_damaged) 
	NetworkManager.enemy_healed.connect(_on_enemy_healed)
	NetworkManager.enemy_action.connect(_on_enemy_action)
	NetworkManager.clear_zone_entities.connect(_on_clear_zone_entities)
	NetworkManager.clear_enemy_projectiles.connect(_on_clear_enemy_projectiles)
	NetworkManager.remote_skill_used.connect(_on_remote_skill_used)
	NetworkManager.spawn_area.connect(_on_spawn_area)
	NetworkManager.remove_area.connect(_on_remove_area)
	NetworkManager.beacon_pulse.connect(_on_beacon_pulse)
	NetworkManager.hook_pulled.connect(_on_hook_pulled)
	NetworkManager.wind_push.connect(_on_wind_push)
	NetworkManager.fireball_pull.connect(_on_fireball_pull)
	NetworkManager.taunt_event.connect(_on_taunt_event)
	NetworkManager.loot_spawned.connect(_on_loot_spawned)
	NetworkManager.loot_despawned.connect(_on_loot_despawned)
	NetworkManager.resource_nodes_received.connect(_on_resource_nodes_received)
	NetworkManager.resource_node_spawned.connect(_on_resource_node_spawned)
	NetworkManager.resource_node_updated.connect(_on_resource_node_updated)
	NetworkManager.resource_node_depleted.connect(_on_resource_node_depleted)
	NetworkManager.resource_collect_started.connect(_on_resource_collect_started)
	NetworkManager.resource_collect_cancelled.connect(_on_resource_collect_cancelled)
	NetworkManager.boss_colors_start.connect(_on_boss_colors_start)
	NetworkManager.boss_colors_end.connect(_on_boss_colors_end)


func _process(delta):
	_update_enemy_cast_visuals(delta)
	# Instanciar nodos de recursos que llegaron antes de que el mapa y su SubViewport estén listos
	var active_map := get_tree().get_first_node_in_group("map")
	var map_ready := is_instance_valid(active_map) and is_instance_valid(active_map.get("sub_viewport"))
	if _pending_resource_nodes.size() > 0 and map_ready and is_instance_valid(world) and is_instance_valid(world.entities_node):
		var pending = _pending_resource_nodes.duplicate()
		_pending_resource_nodes.clear()
		for pd in pending:
			_spawn_resource_node(pd["data"], int(pd.get("zone", -1)))
	# 0. Filtro Proactivo de Zonas para prevenir Entidades Huérfanas (v3.0) - Optimizado (v3.1)
	zone_cleanup_timer += delta
	if zone_cleanup_timer >= ZONE_CLEANUP_INTERVAL:
		zone_cleanup_timer = 0.0
		if is_instance_valid(world) and is_instance_valid(world.local_player):
			var my_zone = _parse_zone_to_int(world.local_player.current_zone)
			
			var lp_pos = world.local_player.global_position
			var max_dist_sq = 3500.0 * 3500.0
			
			# Limpiar Jugadores Remotos Huérfanos o fuera de distancia extrema (fallback red)
			for pid in remote_players.keys():
				var rp = remote_players[pid]
				if is_instance_valid(rp):
					var rp_zone = rp.get_meta("zone") if rp.has_meta("zone") else -1
					var dist_sq = lp_pos.distance_squared_to(rp.global_position)
					if rp_zone == -1 or rp_zone != my_zone or dist_sq > max_dist_sq:
						remote_players.erase(pid)
						if rp.has_method("_clear_wreckage_marker"):
							rp._clear_wreckage_marker()
						rp.queue_free()
						
			# Limpiar Enemigos Huérfanos o fuera de distancia extrema (fallback red)
			for eid in enemies.keys():
				var en = enemies[eid]
				if is_instance_valid(en):
					var en_zone = en.get_meta("zone") if en.has_meta("zone") else -1
					var dist_sq = lp_pos.distance_squared_to(en.global_position)
					if en_zone == -1 or en_zone != my_zone or dist_sq > max_dist_sq:
						en.deactivate_for_pooling()
						enemies.erase(eid)
						
			# Limpiar Botines Huérfanos
			for lid in loot_drops.keys():
				var drop = loot_drops[lid]
				if is_instance_valid(drop):
					var drop_zone = drop.get_meta("zone") if drop.has_meta("zone") else -1
					if drop_zone == -1 or drop_zone != my_zone:
						loot_drops.erase(lid)
						drop.queue_free()
						print("[EntityManager SINC] Botín huérfano purgado por cambio de zona: ", lid)

			# Limpiar Nodos de Recurso huérfanos
			for nid in resource_nodes.keys():
				var rn = resource_nodes[nid]
				if is_instance_valid(rn):
					var rn_zone = rn.get_meta("zone") if rn.has_meta("zone") else -1
					if rn_zone == -1 or rn_zone != my_zone:
						resource_nodes.erase(nid)
						rn.queue_free()
						print("[EntityManager SINC] Nodo de recurso huérfano purgado por cambio de zona: ", nid)


	# 1. Procesar físicas locales de succión de Vórtices y Lazos Curativos
	for id in active_areas.keys():
		var area = active_areas[id]
		if not is_instance_valid(area): continue

		# Sincronización visual 2.5D en perspectiva (proyectar posición lógica a pantalla cada frame)
		if area.has_meta("logical_position"):
			var log_pos = area.get_meta("logical_position")
			area.global_position = _get_projected_position(log_pos)

		if area.has_meta("type") and area.get_meta("type") == "VITAL_LINK":
			var owner_id = area.get_meta("ownerId")
			var target_id = area.get_meta("targetId")
			
			var owner_node = null
			var target_node = null
			
			if is_instance_valid(world) and is_instance_valid(world.local_player) and world.local_player.entity_id == owner_id:
				owner_node = world.local_player
			elif remote_players.has(owner_id):
				owner_node = remote_players[owner_id]
			elif enemies.has(owner_id):
				owner_node = enemies[owner_id]
				
			if is_instance_valid(world) and is_instance_valid(world.local_player) and world.local_player.entity_id == target_id:
				target_node = world.local_player
			elif remote_players.has(target_id):
				target_node = remote_players[target_id]
			elif enemies.has(target_id):
				target_node = enemies[target_id]
				
			if is_instance_valid(owner_node) and is_instance_valid(target_node):
				var owner_vis = _get_entity_visual_position(owner_node)
				var target_vis = _get_entity_visual_position(target_node)
				
				area.global_position = owner_vis
				
				var bolt_timer = area.get_meta("bolt_timer") + delta
				area.set_meta("bolt_timer", bolt_timer)
				if bolt_timer >= 0.08:
					area.set_meta("bolt_timer", 0.0)
					area.set_meta("bolt_seed", randi())
				
				var start_pos = owner_vis + Vector2(0, -20)
				var end_pos = target_vis + Vector2(0, -20)
				var bolt_seed = area.get_meta("bolt_seed")
				var pulse = area.get_meta("pulse_timer") + delta * 12.0
				area.set_meta("pulse_timer", pulse)
				var intensity = 0.5 + sin(pulse * 2.0) * 0.5
				
				var bolt_glow = area.get_node_or_null("BoltGlow")
				var bolt_main = area.get_node_or_null("BoltMain")
				var bolt_brn = area.get_node_or_null("BoltBranches")
				
				var main_pts = _generate_lightning(start_pos, end_pos, 10, bolt_seed, 60.0)
				if bolt_main:
					bolt_main.points = main_pts
					bolt_main.width = 3.5 + intensity * 1.5
				if bolt_glow:
					bolt_glow.points = main_pts
					bolt_glow.width = 10.0 + intensity * 4.0
				
				var branch_pts = _generate_lightning_branches(start_pos, end_pos, main_pts, bolt_seed + 999)
				if bolt_brn:
					bolt_brn.points = branch_pts
				
				var ring_node = area.get_node_or_null("LimitRing")
				if ring_node:
					ring_node.rotation += delta * 0.2
			else:
				for n in ["BoltGlow", "BoltMain", "BoltBranches"]:
					var bn = area.get_node_or_null(n)
					if bn: bn.points = []
			continue
		
		if area.has_meta("type") and area.get_meta("type") == "vortex":
			var time = area.get_meta("time") + delta
			area.set_meta("time", time)
			var pulse = 1.0 + (sin(time * 4.0) * 0.05)
			var visual = area.get_node_or_null("Visual")
			if visual: visual.scale = Vector2(pulse, pulse)
			area.rotation += delta * 0.5
			
			if is_instance_valid(world) and is_instance_valid(world.local_player):
				var player = world.local_player
				var area_pos = area.get_meta("logical_position") if area.has_meta("logical_position") else area.global_position
				var dist_vec = area_pos - player.global_position
				var dist = dist_vec.length()
				var radius = area.get_meta("radius")
				
				if dist < radius:
					var pull_strength = area.get_meta("pull_force")
					var proximity = 1.0 + (1.0 - dist / radius)
					var force = dist_vec.normalized() * (pull_strength * proximity) * delta
					player.global_position += force
					if player.has_method("apply_shake"): player.apply_shake(0.3)

		if id.begins_with("cone_") or id.begins_with("blast_") or id.begins_with("circle_"):
			var enemy_id = area.get_meta("enemy_id")
			if enemies.has(enemy_id):
				var en = enemies[enemy_id]
				if is_instance_valid(en):
					var en_vis = _get_entity_visual_position(en)
					if id.begins_with("circle_"):
						var duration = area.get_meta("duration")
						var lock_time = area.get_meta("lock_time")
						var timer = area.get_meta("charge_timer") + delta
						area.set_meta("charge_timer", timer)
						
						var is_locked = area.get_meta("is_locked")
						if not is_locked and (duration - timer) <= lock_time:
							area.set_meta("is_locked", true)
							area.set_meta("locked_pos", en_vis)
						
						if area.get_meta("is_locked"):
							area.global_position = area.get_meta("locked_pos")
						else:
							area.global_position = en_vis
							
						# Actualizar la escala del círculo interno de carga
						var fill_duration = max(0.05, duration - lock_time)
						var progress = clamp(timer / fill_duration, 0.0, 1.0)
						var circle_3d = area.get_meta("circle_3d") if area.has_meta("circle_3d") else null
						if is_instance_valid(circle_3d):
							var current_map_c = get_tree().get_first_node_in_group("map")
							var is_decal_c = area.get_meta("is_decal", false)
							if is_decal_c and is_instance_valid(current_map_c) and is_instance_valid(current_map_c.get("sub_viewport")):
								# Decal: sigue posición 3D proyectada sobre terreno
								var s_f = current_map_c.scale_factor if "scale_factor" in current_map_c else 0.02
								var cz = current_map_c.correction_z if "correction_z" in current_map_c else 1.41421356
								var h = _sample_terrain_height(en.global_position, current_map_c) if is_instance_valid(current_map_c.get("terrain_node")) else _attack_vfx_base_y()
								if area.get_meta("is_locked"):
									var lpos = area.get_meta("locked_pos")
									var h2 = _sample_terrain_height(lpos, current_map_c) if is_instance_valid(current_map_c.get("terrain_node")) else h
									circle_3d.global_position = Vector3(lpos.x * s_f, h2 + 10.0, lpos.y * s_f * cz)
								else:
									circle_3d.global_position = Vector3(en.global_position.x * s_f, h + 10.0, en.global_position.y * s_f * cz)
							elif is_instance_valid(current_map_c) and is_instance_valid(current_map_c.get("terrain_node")):
								# Conforming: container sigue altura terreno, mesh aporta eps
								var h_cur = _sample_terrain_height(en.global_position, current_map_c)
								if area.get_meta("is_locked"):
									var lpos = area.get_meta("locked_pos")
									if lpos is Vector2:
										var cur_logical = en.global_position
										h_cur = _sample_terrain_height(cur_logical, current_map_c)
									circle_3d.position.y = h_cur - _attack_vfx_base_y()
								else:
									circle_3d.position.y = h_cur - _attack_vfx_base_y()
						else:
							# Fallback original
							circle_3d.position.y = _attack_vfx_base_y() - en.world_root_3d.position.y + 0.05
						# Sin ChargeFire (partículas en línea de carga): solo disco + núcleo
						var fire_core = circle_3d.get_node_or_null("FireCore")
						if is_instance_valid(fire_core):
							var core_mat = fire_core.material_override
							if core_mat is StandardMaterial3D:
								core_mat.albedo_color.a = clamp(progress * 1.5, 0.0, 0.5)
								core_mat.emission_energy_multiplier = clamp(progress * 5.0, 0.0, 4.0)
							fire_core.position.y = 0.15 + progress * 0.3
					else:
						area.global_position = en_vis
						area.global_rotation = en.global_rotation - PI / 2
						
						# Sincronizar rotacion del cono 3D
						var cone_rot = area.get_meta("cone_rotator") if area.has_meta("cone_rotator") else null
						if is_instance_valid(cone_rot):
							var dir_2d = Vector2.RIGHT.rotated(en.global_rotation - PI / 2)
							var current_map = get_tree().get_first_node_in_group("map")
							if is_instance_valid(current_map):
								var s_factor = current_map.scale_factor if "scale_factor" in current_map else 0.02
								var correction_z = current_map.correction_z if "correction_z" in current_map else 1.41421356
								var diff_3d = Vector3(dir_2d.x * s_factor, 0.0, dir_2d.y * s_factor * correction_z)
								cone_rot.rotation.y = atan2(-diff_3d.x, -diff_3d.z)
						if area.has_meta("is_conforming") and area.get_meta("is_conforming", false):
							var cur_map_h = get_tree().get_first_node_in_group("map")
							var cone_3d_h = area.get_meta("cone_3d", false)
							if not (cone_3d_h is Node):
								cone_3d_h = null
							# Suavizar altura Y siempre (lerp) para que no pegue saltos en lomas, incluso sin regenerar
							if is_instance_valid(cone_3d_h) and is_instance_valid(cur_map_h) and is_instance_valid(cur_map_h.get("terrain_node")):
								var target_h = _sample_terrain_height(en.global_position, cur_map_h)
								var target_y = target_h - _attack_vfx_base_y()
								cone_3d_h.position.y = lerp(cone_3d_h.position.y, target_y, clamp(delta*10.0, 0.0, 1.0))
							# Regeneracion suave para homing: umbral bajo + interpolacion
							var last_rot = area.get_meta("last_rot", en.rotation)
							var last_pos = area.get_meta("last_pos", en.global_position)
							# Homing necesita actualizacion casi por frame para verse fluido: 0.015 rad (~0.9 grados) y 6px
							if abs(angle_difference(last_rot, en.rotation)) > 0.015 or last_pos.distance_to(en.global_position) > 6.0:
								var cur_map = get_tree().get_first_node_in_group("map")
								if is_instance_valid(cur_map) and is_instance_valid(cur_map.get("terrain_node")):
									var cone_3d = area.get_meta("cone_3d", false)
									if not (cone_3d is Node):
										cone_3d = null
									if is_instance_valid(cone_3d):
										var rng = float(area.get_meta("cone_range", 400.0))
										var ang = float(area.get_meta("cone_angle", 60.0))
										var new_mesh = _make_cone_mesh_conforming(en.global_position, rng, ang, en.rotation, cur_map)
										# Actualizar meshes sin resetear escala
										for ch in cone_3d.get_children():
											if ch is MeshInstance3D and ch.name != "ChargeGlow":
												ch.mesh = new_mesh
									area.set_meta("last_rot", en.rotation)
									area.set_meta("last_pos", en.global_position)
						# --- Sincronizar naranjita 1:1 con barra de casteo real ---
						var _c3d = area.get_meta("cone_3d", false)
						if not (_c3d is Node):
							_c3d = null
						if is_instance_valid(_c3d) and _c3d.get_child_count() > 1:
							var _fill = _c3d.get_child(1) as MeshInstance3D
							if is_instance_valid(_fill) and _fill.name != "ChargeGlow":
								var _mId = str(area.get_meta("mId", ""))
								var _prog = _get_cast_progress(enemy_id, _mId)
								if _prog < 0.0:
									var _dur = float(area.get_meta("charge_duration", 1.0))
									var _st = int(area.get_meta("charge_start", Time.get_ticks_msec()))
									_prog = clamp(float(Time.get_ticks_msec() - _st) / (_dur * 1000.0), 0.0, 1.0)
								var _sc = lerp(0.01, 1.0, _prog)
								_fill.scale = Vector3(_sc, _sc, _sc)
			else:
				active_areas.erase(id)
				area.queue_free()
			continue

	# 2. Procesar tracking de lásers: actualizar posición y rotación Y del indicador 3D siguiendo al objetivo
	for eid in active_laser_tracking.keys():
		var data = active_laser_tracking[eid]
		var indicator_3d = data.get("indicator_3d")
		var en = data.get("enemy_node")
		var t_id = data.get("targetId", "")
		
		if is_instance_valid(indicator_3d) and is_instance_valid(en):
			# Sincronizar posición 3D
			if is_instance_valid(en.get("world_root_3d")):
				indicator_3d.global_position = en.world_root_3d.global_position
				indicator_3d.global_position.y = _attack_vfx_base_y()
			
			# Sincronizar rotación Y con perspectiva 2.5D
			if not data.get("is_fixed", false) and t_id != "":
				var target_node = null
				if is_instance_valid(world) and is_instance_valid(world.local_player) and str(world.local_player.get("entity_id")) == t_id:
					target_node = world.local_player
				elif remote_players.has(t_id):
					target_node = remote_players[t_id]
				
				if target_node == null and is_instance_valid(world) and is_instance_valid(world.local_player):
					target_node = world.local_player
					
				if is_instance_valid(target_node):
					var target_angle = (target_node.global_position - en.global_position).angle()
					var dir_2d = Vector2.RIGHT.rotated(target_angle)
					var current_map = get_tree().get_first_node_in_group("map")
					var s_factor = current_map.scale_factor if is_instance_valid(current_map) and "scale_factor" in current_map else 0.02
					var correction_z = current_map.correction_z if is_instance_valid(current_map) and "correction_z" in current_map else 1.41421356
					var diff_3d = Vector3(dir_2d.x * s_factor, 0.0, dir_2d.y * s_factor * correction_z)
					var target_y_rot = atan2(-diff_3d.x, -diff_3d.z)
					indicator_3d.rotation.y = lerp_angle(indicator_3d.rotation.y, target_y_rot, 4.0 * delta)
			elif data.get("is_fixed", false):
				var fixed_shoot_angle = data.get("fixed_angle", 0.0)
				var dir_2d = Vector2.RIGHT.rotated(fixed_shoot_angle)
				var current_map = get_tree().get_first_node_in_group("map")
				var s_factor = current_map.scale_factor if is_instance_valid(current_map) and "scale_factor" in current_map else 0.02
				var correction_z = current_map.correction_z if is_instance_valid(current_map) and "correction_z" in current_map else 1.41421356
				var diff_3d = Vector3(dir_2d.x * s_factor, 0.0, dir_2d.y * s_factor * correction_z)
				indicator_3d.rotation.y = atan2(-diff_3d.x, -diff_3d.z)
		else:
			if is_instance_valid(indicator_3d):
				indicator_3d.queue_free()
			active_laser_tracking.erase(eid)

# v411.2: Altura 3D a la que deben verse los VFX de ataque enemigo.
# Los bosses tienen world_root_3d elevado (escala mayor, y=2.5); los VFX deben
# apuntar a la altura de jugadores/enemigos comunes (escala normal, y=1.0).
func _attack_vfx_base_y() -> float:
	var pl = get_tree().get_first_node_in_group("player")
	if is_instance_valid(pl) and is_instance_valid(pl.get("world_root_3d")):
		return pl.world_root_3d.position.y
	return 1.0

func _clean_mechanic_label_text(raw_text: String) -> String:
	var s = raw_text.strip_edges()
	# Eliminar cualquier aclaración entre paréntesis (ej: "Lluvia de Meteoros (Aviso 2s)" -> "Lluvia de Meteoros")
	var p_open = s.find("(")
	if p_open != -1:
		s = s.substr(0, p_open).strip_edges()
	var b_open = s.find("[")
	if b_open != -1:
		s = s.substr(0, b_open).strip_edges()
	return s

func _get_mechanic_display_name(mech_type: String, raw_data: Dictionary = {}) -> String:
	# 1. Nombre explícito desde el paquete si existe
	var explicit_name = ""
	if raw_data.has("displayName") and raw_data.displayName != null:
		explicit_name = str(raw_data.displayName).strip_edges()
	elif raw_data.has("name") and raw_data.name != null:
		var cand_name = str(raw_data.name).strip_edges()
		if cand_name.to_lower() != "null" and cand_name.to_lower() != "<null>":
			explicit_name = cand_name
	elif raw_data.has("mechanicName") and raw_data.mechanicName != null:
		var cand_mname = str(raw_data.mechanicName).strip_edges()
		if cand_mname.to_lower() != "null" and cand_mname.to_lower() != "<null>":
			explicit_name = cand_mname
	elif raw_data.has("label") and raw_data.label != null and typeof(raw_data.label) == TYPE_STRING:
		var cand_lbl = str(raw_data.label).strip_edges()
		if cand_lbl.to_lower() != "null" and cand_lbl.to_lower() != "<null>":
			explicit_name = cand_lbl

	if explicit_name != "" and explicit_name.to_lower() != "<null>" and explicit_name.to_lower() != "null":
		return _clean_mechanic_label_text(explicit_name)
		
	var t = mech_type.to_lower()
	
	# 2. Librería de mecánicas del cliente si contiene label
	if "MECHANICS_LIB" in GameConstants and typeof(GameConstants.MECHANICS_LIB) == TYPE_DICTIONARY:
		if GameConstants.MECHANICS_LIB.has(t):
			var m_entry = GameConstants.MECHANICS_LIB[t]
			if typeof(m_entry) == TYPE_DICTIONARY:
				var m_label = str(m_entry.get("label", m_entry.get("name", ""))).strip_edges()
				if m_label != "":
					return _clean_mechanic_label_text(m_label)

	# 3. Mapeo de traducciones estandarizadas sin paréntesis
	var name_map = {
		"whip_summon": "Invocación de Látigo",
		"enraizada": "Enraizada",
		"tank_judgment": "El Juicio del Coloso",
		"healer_totems": "El Juicio del Oráculo",
		"whip": "Invocación de Látigo",
		"mega_laser": "Mega Láser",
		"strange_dimension": "Dimensión Extraña",
		"cone_cast": "Ataque en Cono",
		"circle_cast": "Explosión Circular",
		"ice_storm": "Tormenta de Hielo",
		"survival_dome": "Domo de Supervivencia",
		"choque_devastador": "Choque Devastador",
		"fireball": "Bola de Fuego Dinámica",
		"laser": "Rayo Láser",
		"missile": "Misil Rastreador",
		"ice_missile": "Misil de Hielo",
		"mine": "Mina de Proximidad",
		"orbital_strike": "Ataque Orbital",
		"aura_damage": "Aura de Vacío",
		"hook": "Gancho Abisal",
		"bomb": "Lanzador de Bombas",
		"spin_ring": "Giro de Lillia",
		"worm_boomerang": "Gusanos Bumerán",
		"execution": "Ejecución Directa",
		"melee_slash": "Hachazo Melee",
		"polymorph": "Polimorfia",
		"life_steal": "Robo de Vida",
		"shield_steal": "Robo de Escudo",
		"wind_wall": "Muro de Viento",
		"burrow": "Emboscada Subterránea",
		"sleep": "Inducir Sueño",
		"ascension": "Ascensión Telúrica",
		"darkness": "Oscuridad",
		"meteor": "Lluvia de Meteoros",
		"taunt": "Provocación",
		"charge": "Carga",
		"electric_strike": "Impacto Eléctrico",
		"fire_strike": "Impacto Ígneo",
		"clone_summon": "Clonación",
		"reflect": "Escudo Reflectante",
		"invulnerability": "Invulnerabilidad",
		"invisibility": "Invisibilidad",
		"boss_pillars": "Pilares del Boss",
		"boss_colors": "Mecánica de Colores",
		"boss_water_orbs": "Orbes de Agua",
		"duplicado": "Duplicación Defensiva",
		"wall_dome": "Muro de Energía",
		"aura_heal": "Aura Curativa",
		"sobrecarga": "Sobrecarga",
		"boss_offensive": "Ataque Pesado",
		"boss_puzzle": "Mecánica Central",
		"boss_defensive": "Escudo Táctico"
	}
	
	if name_map.has(t):
		return _clean_mechanic_label_text(name_map[t])
	
	if t.is_empty():
		return "Casteando..."
		
	return _clean_mechanic_label_text(t.replace("_", " ").capitalize())

func _get_enemy_cast_color(mech_type: String, mId: String) -> Color:
	var t = mech_type.to_lower()
	var mid = mId.to_lower()
	
	# Sobrecarga -> Verde Curación (energía verde), antes del fallback azul de defensas
	if "sobrecarga" in t or "sobrecarga" in mid:
		return Color(0.15, 0.95, 0.4)
	# v903.0: El Juicio del Coloso -> Oro solemne
	if "tank_judgment" in t or "tank_judgment" in mid or "juicio" in t:
		return Color(1.0, 0.78, 0.22)
	if "healer_totems" in t or "healer_totems" in mid or "oraculo" in t or "oráculo" in t:
		return Color(0.6, 0.3, 1.0)
	# Mecánicas Defensivas / Místicas -> Azul Neón / Cian Elegante (AAA)
	if mid.begins_with("def_") or "defense" in t or "defensive" in t or "shield" in t or "wind_wall" in t or "barrier" in t or "escudo" in t or "defensa" in t or "burrow" in t or "shield_steal" in t or "strange_dimension" in t or "dimension" in t or "wall_dome" in t or "reflect" in t or "invulnerab" in t or "defensive" in mid or "shield" in mid or "barrier" in mid:
		return Color(0.12, 0.65, 1.0)
	# Curación / Vitalidad -> Verde Esmeralda
	elif "heal" in t or "life_steal" in t or "curacion" in t or "vamp" in t or "heal" in mid:
		return Color(0.15, 0.95, 0.4)
	# Utilidad / CC -> Amarillo Dorado
	elif "sleep" in t or "stun" in t or "slow" in t or "ascension" in t or "sueño" in t or "stun" in mid:
		return Color(1.0, 0.85, 0.15)
	# Mecánicas Ofensivas y Ataques -> Naranja Neón Intenso por defecto
	else:
		return Color(1.0, 0.48, 0.0)

func _clear_all_enemy_cast_visuals_for(eid: String):
	if enemy_cast_visuals.has(eid):
		var mDict = enemy_cast_visuals[eid]
		for mId in mDict.keys():
			var d = mDict[mId]
			var vis = d.get("visual")
			if is_instance_valid(vis): vis.queue_free()
			var vis2 = d.get("visual2D")
			if is_instance_valid(vis2): vis2.queue_free()
		enemy_cast_visuals.erase(eid)

func _is_enemy_boss(enemy: Node) -> bool:
	if not is_instance_valid(enemy): return false
	if "entity_type" in enemy and enemy.entity_type != null and int(enemy.entity_type) >= 101:
		return true
	if enemy.has_method("get") and enemy.get("entity_type") != null and int(enemy.get("entity_type")) >= 101:
		return true
	if enemy.has_meta("is_boss") and bool(enemy.get_meta("is_boss")) == true:
		return true
	if enemy.has_method("get") and enemy.get("is_boss") == true:
		return true
	if "username" in enemy and str(enemy.username).to_lower().contains("titan"):
		return true
	return false

func get_enemy_id_by_node(enemy_node: Node) -> String:
	if not is_instance_valid(enemy_node): return ""
	for eid in enemies.keys():
		if enemies[eid] == enemy_node:
			return str(eid)
	if "entity_id" in enemy_node:
		var eid_val = enemy_node.get("entity_id")
		if eid_val != null and str(eid_val) != "":
			return str(eid_val)
	if enemy_node.has_meta("entity_id"):
		var m_val = enemy_node.get_meta("entity_id")
		if m_val != null and str(m_val) != "":
			return str(m_val)
	return str(enemy_node.name)

func get_enemies_in_range(position: Vector2, max_dist: float) -> Array[Node]:
	var result: Array[Node] = []
	for eid in enemies.keys():
		var enemy = enemies[eid]
		if is_instance_valid(enemy):
			var dist = position.distance_to(enemy.global_position)
			if dist <= max_dist:
				result.append(enemy)
	return result

func get_enemy(enemy_id: int) -> Node:
	var eid_str = str(enemy_id)
	if enemies.has(eid_str):
		return enemies[eid_str]
	return null

func _create_enemy_cast_visual(enemy: Node, mId: String, castTimeMs: float, mech_type: String = "", raw_data: Dictionary = {}):
	if not is_instance_valid(enemy):
		return
	var wr3d = enemy.get("world_root_3d") if "world_root_3d" in enemy else null
	if not is_instance_valid(wr3d):
		wr3d = enemy.get_node_or_null("WorldRoot3D")
		
	var eid = get_enemy_id_by_node(enemy)
	if not enemy_cast_visuals.has(eid):
		enemy_cast_visuals[eid] = {}
		
	# Limpieza preventiva de casteo previo con la misma clave mId para evitar barras/etiquetas duplicadas colgadas
	if enemy_cast_visuals[eid].has(mId):
		var old_d = enemy_cast_visuals[eid][mId]
		var old_v = old_d.get("visual")
		if is_instance_valid(old_v): old_v.queue_free()
		var old_v2 = old_d.get("visual2D")
		if is_instance_valid(old_v2): old_v2.queue_free()
		enemy_cast_visuals[eid].erase(mId)
		
	var ui = enemy.get_node_or_null("HUD_Layer_Final")
	if not is_instance_valid(ui):
		ui = enemy.get("_ui_wrapper") if "_ui_wrapper" in enemy else null
		
	if is_instance_valid(ui):
		var old_c = ui.get_node_or_null("EnemyCastBar2D_" + mId)
		if is_instance_valid(old_c):
			old_c.queue_free()
			
	var count = enemy_cast_visuals[eid].size()
	var cast_color = _get_enemy_cast_color(mech_type, mId)
	var display_name = _get_mechanic_display_name(mech_type, raw_data)
	
	# Guardamos el estado inicial en el diccionario
	enemy_cast_visuals[eid][mId] = {
		"visual": null,
		"bg": null,
		"fg": null,
		"startTime": Time.get_ticks_msec(),
		"duration": max(1.0, castTimeMs),
		"enemy": enemy,
		"type": mech_type,
		"mechType": mech_type,
		"displayName": display_name,
		"cast_color": cast_color,
		"raw_data": raw_data
	}
	
	# Creación de la barra de casteo 2D en el HUD de la entidad
	if is_instance_valid(ui):
		var is_boss = _is_enemy_boss(enemy)
		var is_projected = enemy.get_meta("is_single_world", false) and is_instance_valid(wr3d)
		
		var base_y = -70.0
		if is_boss:
			base_y = -220.0
		if is_projected:
			base_y = 0.0
			
		var bar_w = 120.0 if is_boss else 88.0
		var bar_h = 14.0
		var gap = 3.0
		
		var container = Control.new()
		container.name = "EnemyCastBar2D_" + mId
		container.mouse_filter = Control.MOUSE_FILTER_IGNORE
		container.custom_minimum_size = Vector2(bar_w, bar_h)
		container.size = Vector2(bar_w, bar_h)
		# Centrada horizontalmente y apilada verticalmente según el índice activo
		container.position = Vector2(-bar_w / 2.0, base_y + 4.0 + count * (bar_h + gap))
		container.z_index = 10
		
		# 1. Fondo estético con marco negro
		var bg_panel = Panel.new()
		bg_panel.name = "BG_Panel"
		bg_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bg_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		
		var style_bg = StyleBoxFlat.new()
		style_bg.bg_color = Color(0.05, 0.05, 0.08, 0.85)
		style_bg.border_width_left = 1
		style_bg.border_width_top = 1
		style_bg.border_width_right = 1
		style_bg.border_width_bottom = 1
		style_bg.border_color = Color(0.0, 0.0, 0.0, 0.95)
		style_bg.corner_radius_top_left = 3
		style_bg.corner_radius_top_right = 3
		style_bg.corner_radius_bottom_left = 3
		style_bg.corner_radius_bottom_right = 3
		style_bg.shadow_color = Color(0, 0, 0, 0.5)
		style_bg.shadow_size = 2
		bg_panel.add_theme_stylebox_override("panel", style_bg)
		container.add_child(bg_panel)
		
		# 2. Contenedor de recorte para el relleno
		var fill_clip = Control.new()
		fill_clip.name = "FillClip"
		fill_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		fill_clip.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		fill_clip.clip_contents = true
		container.add_child(fill_clip)
		
		# 3. Relleno de color según tipo de mecánica (se va pintando conforme castea)
		var fg2 = ColorRect.new()
		fg2.name = "FG"
		fg2.mouse_filter = Control.MOUSE_FILTER_IGNORE
		fg2.color = cast_color
		fg2.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		fg2.anchor_right = 0
		fg2.offset_left = 1
		fg2.offset_top = 1
		fg2.offset_right = -1
		fg2.offset_bottom = -1
		fill_clip.add_child(fg2)
		
		# 4. Texto con el nombre limpio de la mecánica al medio (blanco con borde negro de 2px)
		var label = Label.new()
		label.name = "CastLabel"
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.text = display_name
		label.horizontal_alignment = HorizontalAlignment.HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VerticalAlignment.VERTICAL_ALIGNMENT_CENTER
		label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		label.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0, 1.0))
		label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 1.0))
		label.add_theme_constant_override("outline_size", 2)
		label.add_theme_font_size_override("font_size", 9 if not is_boss else 10)
		container.add_child(label)
		
		ui.add_child(container)
		enemy_cast_visuals[eid][mId]["visual2D"] = container

func _update_enemy_cast_visuals(delta: float):
	var now = Time.get_ticks_msec()
	var eids_to_remove = []
	
	for eid in enemy_cast_visuals.keys():
		var enemy = enemies.get(eid)
		# 1. Si el enemigo ya no existe, no está en árbol, está muerto o en pool, limpiar sus barras de casteo
		if not is_instance_valid(enemy) or not enemy.is_inside_tree() or enemy.get("is_dead") == true or enemy.get_meta("is_pooled", false):
			eids_to_remove.append(eid)
			continue
			
		var mDict = enemy_cast_visuals[eid]
		var mids_to_erase = []
		var active_entries = []
		
		# 2. Evaluar expiración y actualizar progreso de cada casteo activo
		for mId in mDict.keys():
			var data = mDict[mId]
			var dur = float(data.get("duration", 1000))
			var start = int(data.get("startTime", 0))
			var elapsed = now - start
			
			# Auto-limpieza si expiró la duración + 300ms de margen de red
			if elapsed > (dur + 300.0):
				mids_to_erase.append(mId)
				continue
				
			var prog = clamp(float(elapsed) / max(1.0, dur), 0.0, 1.0)
			var c2d = data.get("visual2D")
			if is_instance_valid(c2d):
				var fg2 = c2d.get_node_or_null("FillClip/FG")
				if not is_instance_valid(fg2):
					fg2 = c2d.get_node_or_null("FG")
				if is_instance_valid(fg2):
					fg2.anchor_right = prog
				active_entries.append({"mId": mId, "container": c2d, "startTime": start})
			else:
				mids_to_erase.append(mId)
		
		# Eliminar mecánicas expiradas o sin UI válida
		for mId in mids_to_erase:
			if mDict.has(mId):
				var d = mDict[mId]
				var vis = d.get("visual")
				if is_instance_valid(vis): vis.queue_free()
				var vis2 = d.get("visual2D")
				if is_instance_valid(vis2): vis2.queue_free()
				mDict.erase(mId)
				
		if mDict.is_empty():
			eids_to_remove.append(eid)
			continue
			
		# 3. Reorganización AAA y Stacking vertical suave (lerp)
		active_entries.sort_custom(func(a, b): return a["startTime"] < b["startTime"])
		
		var is_boss = _is_enemy_boss(enemy)
		var wr3d = enemy.get("world_root_3d") if "world_root_3d" in enemy else null
		var is_projected = enemy.get_meta("is_single_world", false) and is_instance_valid(wr3d)
		
		var base_y = -70.0
		if is_boss:
			base_y = -220.0
		if is_projected:
			base_y = 0.0
			
		var bar_w = 120.0 if is_boss else 88.0
		var bar_h = 14.0
		var gap = 3.0
		
		for idx in range(active_entries.size()):
			var item = active_entries[idx]
			var container: Control = item["container"]
			if is_instance_valid(container):
				var target_pos = Vector2(-bar_w / 2.0, base_y + 4.0 + idx * (bar_h + gap))
				container.position = container.position.lerp(target_pos, min(1.0, delta * 16.0))

	# Limpiar enemigos sin casteos activos o destruidos
	for eid in eids_to_remove:
		_clear_all_enemy_cast_visuals_for(eid)

func _on_enemy_cast_started(data: Dictionary):
	var eid = str(data.get("id", ""))
	var mId = str(data.get("mId", data.get("id", "")))
	var castMs = float(data.get("castTimeMs", data.get("castTime", 0)))
	if eid == "" or castMs <= 0:
		return
	var enemy = enemies.get(eid)
	if not is_instance_valid(enemy):
		return
	_create_enemy_cast_visual(enemy, mId, castMs, data.get("type", data.get("mechType", "")), data)
	# v2025: Setear is_casting meta para animación de ataque durante casteo
	enemy.set_meta("is_casting", true)
	var t = Timer.new()
	t.one_shot = true
	t.wait_time = castMs / 1000.0
	t.timeout.connect(_clear_enemy_casting_meta.bind(eid))
	if is_instance_valid(world):
		world.add_child(t)
	t.start()

func _on_enemy_cast_ended(data: Dictionary):
	var eid = str(data.get("id", ""))
	var mId = str(data.get("mId", ""))
	if eid == "": return
	_clear_enemy_casting_meta(eid)
	if not enemy_cast_visuals.has(eid): return
	var mDict = enemy_cast_visuals[eid]
	if mId != "" and mDict.has(mId):
		var d = mDict[mId]
		var vis = d.get("visual")
		if is_instance_valid(vis): vis.queue_free()
		var vis2 = d.get("visual2D")
		if is_instance_valid(vis2): vis2.queue_free()
		mDict.erase(mId)
		if mDict.is_empty():
			enemy_cast_visuals.erase(eid)
	else:
		# Si no viene mId o mId no coincide, limpiar todo el casteo del enemigo
		_clear_all_enemy_cast_visuals_for(eid)

func _on_enemy_cast_cancelled(data: Dictionary):
	_on_enemy_cast_ended(data)

func _parse_zone_to_int(zone_var) -> int:
	var val = zone_var
	if typeof(val) == TYPE_DICTIONARY:
		val = val.get("zoneId", 1)
	
	if typeof(val) == TYPE_STRING:
		if val.begins_with("dungeon"):
			return 99
		elif val.begins_with("extract_"):
			var parts = val.split("_")
			if parts.size() > 1:
				return int(parts[1])
			return 10
		else:
			return int(val)
	return int(val)

func _on_player_updated(data):
	if typeof(data) != TYPE_DICTIONARY or not data.has("id"): return
	var id = str(data.id)
	if id == "" or id == "null": return
	
	var remote_zone = _parse_zone_to_int(data.get("zone", -1))
	
	# Filtro de Zona Crítico
	if is_instance_valid(world) and is_instance_valid(world.local_player):
		var local_zone = _parse_zone_to_int(world.local_player.current_zone)
		
		if remote_zone != -1 and remote_zone != local_zone:
			if remote_players.has(id):
				var rp = remote_players[id]
				remote_players.erase(id)
				if is_instance_valid(rp): rp.queue_free()
			return
	
	if is_instance_valid(world) and is_instance_valid(world.local_player) and (id == world.local_player.entity_id and id != ""):
		if data.has("hp") and data.hp != null: world.local_player.current_hp = float(data.hp)
		if data.has("shield") and data.shield != null: world.local_player.current_shield = float(data.shield)
		elif data.has("sh") and data.sh != null: world.local_player.current_shield = float(data.sh)
		
		world.local_player.update_stats(data)
		
		if data.has("pvpEnabled") and is_instance_valid(world.ui_hud):
			world.ui_hud.set_pvp_status(data.pvpEnabled)
		return

	if enemies.has(id): return 

	var is_new = false
	if not remote_players.has(id):
		# Evitar instanciar naves fantasma por paquetes parciales sin coordenadas (ej. cambio de clanTag fuera de AOI)
		if not data.has("x") or not data.has("y"):
			return
		var rp = SHIP_SCENE.instantiate()
		rp.entity_id = id
		rp.set_meta("socket_id", id) # Guardar ID de socket de red real para comercio
		rp.db_id = str(data.get("id", ""))
		rp.add_to_group("remote_players")
		remote_players[id] = rp
		is_new = true
		if is_instance_valid(world) and is_instance_valid(world.entities_node):
			world.entities_node.add_child(rp)
	
	var p = remote_players[id]
	if is_instance_valid(p):
		var new_pos = Vector2(data.get("x", p.global_position.x), data.get("y", p.global_position.y))
		var new_rot = data.get("rotation", p.rotation)
		p.target_position = new_pos
		p.target_rotation = new_rot
		if is_new:
			p.global_position = new_pos
			p.rotation = new_rot
			if p.has_method("_update_3d_root_sync"):
				p._update_3d_root_sync()
		if remote_zone != -1:
			p.set_meta("zone", remote_zone)
		p.update_stats(data)
		if is_in_strange_dimension:
			p.visible = false
			if is_instance_valid(p.world_root_3d):
				p.world_root_3d.visible = false
			if is_instance_valid(p.get("_ui_wrapper")):
				p._ui_wrapper.visible = false
		elif p.in_strange_dimension or p.is_in_strange_dimension:
			if p.has_method("_update_strange_dimension_visuals"):
				p._update_strange_dimension_visuals(true)

func _get_enemy_from_pool() -> Node:
	for en in enemy_pool:
		if is_instance_valid(en) and en.get_meta("is_pooled", false):
			# v416.1: Si el nodo quedó referenciado bajo un id muerto, limpiar la
			# referencia para no reutilizar el mismo nodo con dos ids a la vez
			for eid in enemies.keys():
				if enemies[eid] == en:
					enemies.erase(eid)
					break
			en.activate_from_pool()
			return en
			
	var en = ENEMY_SCENE.instantiate()
	en.visible = false
	enemy_pool.append(en)
	if is_instance_valid(world) and is_instance_valid(world.entities_node):
		world.entities_node.add_child(en)
	if is_instance_valid(en.get("_ui_wrapper")):
		en._ui_wrapper.visible = false
	if is_instance_valid(en.get("name_tag")):
		en.name_tag.visible = false
	return en

func _on_laser_indicator_exited(enemy_id: String):
	active_laser_tracking.erase(enemy_id)

func _on_enemy_action(data: Dictionary):
	var action: String = str(data.get("action", ""))
	var enemy_id = str(data.get("id", ""))
	
	# Durante la Dimensión Extraña, ignoramos sonidos/VFX nuevos de afuera,
	# pero SIEMPRE procesamos acciones de finalización/detonación para evitar VFXs congelados.
	var is_ending_action: bool = action.ends_with("_end") or action.ends_with("_expire") or action.ends_with("_finish") or action.ends_with("_clear") or action.ends_with("_destroy") or action.ends_with("_stop") or action.ends_with("_explode") or action.ends_with("_fire") or action == "spin_ring_finish" or action == "circle_fire" or action == "circle_explosion_end"
	var is_dimension_action: bool = action.begins_with("strange_dimension")
	
	if is_in_strange_dimension and not is_ending_action and not is_dimension_action:
		return
	if action == "meteor_summon" or action == "meteor_impact":
		if AudioManager and AudioManager.has_method("play_sfx_path"):
			var m_pos: Vector2 = Vector2(float(data.get("x", 0.0)), float(data.get("y", 0.0)))
			var m_id: String = str(data.get("mId", ""))
			if action == "meteor_summon":
				AudioManager.play_sfx_path("res://Sonido/sfx/Mecanicas/meteor_fall.wav", m_pos, -6.5, 1350.0, "Mechanics", 1.0, 0.06, 45, "meteor_fall_" + m_id, 2)
			else:
				AudioManager.play_sfx_path("res://Sonido/sfx/Mecanicas/meteor_impact.wav", m_pos, -5.0, 1400.0, "Mechanics", 1.0, 0.06, 45, "meteor_imp_" + m_id, 3)
		_handle_meteor_action(data)
		return
	if action == "meteor_zone_start" or action == "meteor_zone_end":
		_handle_meteor_zone_action(data)
		return

	# v900.0: sonido de mecánica genérico (2D con atenuación)
	# v901.0: "silent" evita repetir el sonido en los updates de posición/estado (Bola de Fuego Dinámica)
	if AudioManager and AudioManager.has_method("play_mechanic_sound") and not str(action).is_empty() and not data.get("silent", false):
		var act_str: String = str(action)
		var candidate: String = act_str.split("_")[0]
		for known_key in [
			"tank_judgment", "healer_totems", "ice_storm", "ice_missile", "mega_laser",
			"cone_cast", "circle_cast", "melee_slash", "wind_wall", "whip_summon",
			"worm_boomerang", "orbital_strike", "aura_damage", "survival_dome",
			"choque_devastador", "strange_dimension"
		]:
			if act_str.begins_with(known_key):
				candidate = known_key
				break
		if candidate.is_empty():
			candidate = act_str
		if GameConstants.MECHANICS_LIB.has(candidate) or GameConstants.DEFENSE_LIB.has(candidate) or GameConstants.MOVEMENT_LIB.has(candidate):
			var epos: Vector2 = Vector2.INF
			if enemies.has(enemy_id) and is_instance_valid(enemies[enemy_id]):
				epos = enemies[enemy_id].global_position
			elif data.has("x") and data.has("y"):
				epos = Vector2(float(data.get("x", 0.0)), float(data.get("y", 0.0)))
			AudioManager.play_mechanic_sound(candidate, null, epos)

	# v410: Shield Steal se gestiona independiente del gate de enemies dict
	if action == "shield_steal_start" or action == "shield_steal_tick" or action == "shield_steal_end":
		_handle_shield_steal_action(data)
		return
	# v412: Life Steal (robo de vida) - igual que shield_steal pero con aros verdes
	if action == "life_steal_start" or action == "life_steal_tick" or action == "life_steal_end":
		_handle_life_steal_action(data)
		return
	# v901.0: Bola de Fuego Dinámica - la esfera solar vive en el mapa (no depende de que el
	# enemigo esté renderizado) y su posición/daño la manda el servidor.
	if action == "fireball_charge" or action == "fireball_spawn" or action == "fireball_move" or action == "fireball_expire":
		_handle_fireball_action(data)
		return
	# v413: Sueño Inducido - orbe 3D que vuela del enemigo al jugador al lanzar el sleep
	if action == "sleep_cast":
		_handle_sleep_action(data)
		return

	# v413: Ejecución Directa - marca de calavera sobre los targets objetivo (telegrafo)
	if action == "death_cast_start" or action == "death_cast_end":
		_handle_death_mark_action(data)
		return

	# v414: Ascensión Telúrica - el enemigo salta y aterriza sobre el área marcada
	if action == "ascension_cast" or action == "ascension_leap" or action == "ascension_impact":
		_handle_ascension_action(data)
		return

	# v415: Látigo Dominante - VFX del látigo que golpea N veces
	if action == "whip_summon_start" or action == "whip_summon_hit":
		boss_action_handler.handle_whip_summon_action(data)
		return

	# v902.0: Enraizada - raíces que enraizan a la(s) nave(s)
	if action == "enraizada_start" or action == "enraizada_end":
		boss_action_handler.handle_enraizada_action(data)
		return

	# v903.0: El Juicio del Coloso - ancla, haces y sentencia
	if action.begins_with("tank_judgment_"):
		boss_action_handler.handle_tank_judgment_action(data)
		return

	# v904.0: El Juicio del Oráculo - totems para healers
	if action.begins_with("healer_totems_"):
		boss_action_handler.handle_healer_totems_action(data)
		return

	# v900.0: Dimensión Extraña - «otra dimensión» del mismo mapa pero vacío
	# Oculta ABSOLUTAMENTE TODO excepto el jugador local y el terreno/mapa
	if action == "strange_dimension_start":
		var dur: float = float(data.get("duration", 5.0))
		var target_ids: Array = data.get("targetIds", [])

		# 1. Verificar si el jugador local fue capturado
		var local_socket := ""
		if NetworkManager:
			if "my_socket_id" in NetworkManager and not str(NetworkManager.my_socket_id).is_empty():
				local_socket = str(NetworkManager.my_socket_id)
			elif "socket_id" in NetworkManager and not str(NetworkManager.socket_id).is_empty():
				local_socket = str(NetworkManager.socket_id)

		var local_p = world.local_player if is_instance_valid(world) and "local_player" in world else null
		var local_captured := false
		if is_instance_valid(local_p):
			var p_eid = str(local_p.entity_id) if "entity_id" in local_p else ""
			var p_did = str(local_p.db_id) if "db_id" in local_p else ""
			if target_ids.is_empty():
				local_captured = true
			elif (!local_socket.is_empty() and target_ids.has(local_socket)) \
			  or (!p_eid.is_empty() and target_ids.has(p_eid)) \
			  or (!p_did.is_empty() and target_ids.has(p_did)):
				local_captured = true

		if local_captured and is_instance_valid(local_p):
			is_in_strange_dimension = true
			# 2. Activar estado interno de dimensión en el jugador
			if local_p.has_method("activate_strange_dimension"):
				local_p.activate_strange_dimension(dur)

			# 3. Lanzar VFX de oscuridad pantalla completa y atmósfera violeta
			var vfx_script = load("res://VFX/scripts/procedural/StrangeDimensionVFX.gd")
			if vfx_script:
				var old_vfx = get_tree().get_first_node_in_group("strange_dimension_vfx")
				if is_instance_valid(old_vfx):
					old_vfx.queue_free()
				var vfx = Node2D.new()
				vfx.set_script(vfx_script)
				vfx.name = "StrangeDimensionVFX_Active"
				get_tree().get_root().add_child(vfx)
				if vfx.has_method("init"):
					vfx.init(local_p, local_p.global_position, dur)

			# 4. OCULTAR ABSOLUTAMENTE TODO — como si el mapa se recreara vacío
			# 4a. Nodo Entities completo (contiene enemigos, jugadores remotos, botines, VFX dinámicos)
			if is_instance_valid(world) and is_instance_valid(world.entities_node):
				world.entities_node.set_meta("dim_was_visible", world.entities_node.visible)
				world.entities_node.visible = false
			# 4b. Enemigos (incluyendo modelos 3D y UI)
			for eid in enemies:
				var en2 = enemies[eid]
				if is_instance_valid(en2):
					en2.set_meta("dim_hidden", en2.visible)
					en2.visible = false
					if is_instance_valid(en2.world_root_3d):
						en2.world_root_3d.visible = false
					if is_instance_valid(en2.get("_ui_wrapper")):
						en2._ui_wrapper.visible = false
			# 4c. Jugadores remotos (incluyendo modelos 3D y UI)
			for pid in remote_players:
				var rp = remote_players[pid]
				if is_instance_valid(rp):
					rp.set_meta("dim_hidden", rp.visible)
					rp.visible = false
					if is_instance_valid(rp.world_root_3d):
						rp.world_root_3d.visible = false
					if is_instance_valid(rp.get("_ui_wrapper")):
						rp._ui_wrapper.visible = false
			# 4d. Bolas de fuego activas
			for fbkey in active_fireballs:
				var fb = active_fireballs[fbkey]
				if is_instance_valid(fb):
					fb.set_meta("dim_hidden", fb.visible)
					fb.visible = false
			# 4e. Áreas de efecto (vórtices, humo, hielo, zonas de curación, etc.)
			for aid in active_areas:
				var ar = active_areas[aid]
				if is_instance_valid(ar):
					ar.set_meta("dim_hidden", ar.visible)
					ar.visible = false
			# 4f. Meteoritos activos
			for mkey in active_meteors:
				var md = active_meteors[mkey]
				if md is Dictionary:
					for mk in ["warn_3d", "meteor_3d"]:
						var mn = md.get(mk)
						if is_instance_valid(mn):
							mn.set_meta("dim_hidden", mn.visible)
							mn.visible = false
			# 4g. Zonas de meteoritos
			for mzk in active_meteor_zones:
				var mzd = active_meteor_zones[mzk]
				if mzd is Dictionary:
					var mzn = mzd.get("zone_2d")
					if is_instance_valid(mzn):
						mzn.set_meta("dim_hidden", mzn.visible)
						mzn.visible = false
			# 4h. Death marks
			for dmk in death_marks:
				var dmd = death_marks[dmk]
				if dmd is Dictionary:
					var dmn = dmd.get("node")
					if is_instance_valid(dmn):
						dmn.set_meta("dim_hidden", dmn.visible)
						dmn.visible = false
			# 4i. Ascensiones
			for ask in active_ascensions:
				var asd = active_ascensions[ask]
				if asd is Dictionary:
					var asn = asd.get("node")
					if is_instance_valid(asn):
						asn.set_meta("dim_hidden", asn.visible)
						asn.visible = false
			# 4j. Loot drops
			for lk in loot_drops:
				var ld = loot_drops[lk]
				if is_instance_valid(ld):
					ld.set_meta("dim_hidden", ld.visible)
					ld.visible = false
			# 4k. Laser tracking
			for ltk in active_laser_tracking:
				var ltd = active_laser_tracking[ltk]
				if ltd is Dictionary:
					var ltn = ltd.get("indicator_3d")
					if is_instance_valid(ltn):
						ltn.set_meta("dim_hidden", ltn.visible)
						ltn.visible = false
			# 4l. Wind walls
			for wwk in active_wind_walls:
				var ww = active_wind_walls[wwk]
				if is_instance_valid(ww):
					ww.set_meta("dim_hidden", ww.visible)
					ww.visible = false
			# 4m. Limpieza de indicadores previos de Explosión Circular / Decals
			if is_instance_valid(world) and is_instance_valid(world.entities_node):
				for c in world.entities_node.get_children():
					if is_instance_valid(c) and (c.has_meta("is_circle_indicator") or c.name.begins_with("CircleIndicator_")):
						var c3d = c.get_meta("circle_3d", null)
						if is_instance_valid(c3d): _safe_free_node(c3d)
						_safe_free_node(c)
			for eid in enemies.keys():
				var en_obj = enemies[eid]
				if is_instance_valid(en_obj):
					for c in en_obj.get_children():
						if is_instance_valid(c) and (c.has_meta("is_circle_indicator") or c.name.begins_with("CircleIndicator_")):
							var c3d = c.get_meta("circle_3d", null)
							if is_instance_valid(c3d): _safe_free_node(c3d)
							_safe_free_node(c)
					if is_instance_valid(en_obj.get("world_root_3d")):
						for c3 in en_obj.world_root_3d.get_children():
							if is_instance_valid(c3) and (c3.name.begins_with("Circle3D_") or c3.name.begins_with("CircleBlast3D_")):
								_safe_free_node(c3)
			# 4n. Limpieza de indicadores previos y tormentas de Tormenta de Hielo (IceStormCharging_ / IceStorm_)
			var c_map_start = get_tree().get_first_node_in_group("map")
			if is_instance_valid(c_map_start) and "sub_viewport" in c_map_start and is_instance_valid(c_map_start.sub_viewport):
				for c in c_map_start.sub_viewport.get_children():
					if is_instance_valid(c) and (c.name.begins_with("IceStorm_") or c.name.begins_with("IceStormCharging_")):
						c.queue_free()

		# 5. Para los jugadores remotos que fueron capturados a la Dimensión Extraña (se ven como fantasma violeta sin UI):
		for tid in target_ids:
			var tid_str = str(tid)
			var is_me = false
			if is_instance_valid(local_p):
				var p_eid = str(local_p.entity_id) if "entity_id" in local_p else ""
				var p_did = str(local_p.db_id) if "db_id" in local_p else ""
				if tid_str == local_socket or tid_str == p_eid or tid_str == p_did:
					is_me = true
			if not is_me:
				var rp = _find_remote_player_by_id(tid_str)
				if is_instance_valid(rp):
					if rp.has_method("_update_strange_dimension_visuals"):
						rp._update_strange_dimension_visuals(true)
					else:
						rp.in_strange_dimension = true
						rp.is_in_strange_dimension = true
		return

	if action == "strange_dimension_expire":
		is_in_strange_dimension = false
		# Restaurar a cualquier jugador remoto que haya estado en la dimensión
		for pid in remote_players:
			var rp = remote_players[pid]
			if is_instance_valid(rp) and (rp.in_strange_dimension or rp.is_in_strange_dimension):
				if rp.has_method("_update_strange_dimension_visuals"):
					rp._update_strange_dimension_visuals(false)
				else:
					rp.in_strange_dimension = false
					rp.is_in_strange_dimension = false
		# RESTAURAR ABSOLUTAMENTE TODO lo que se ocultó
		# a. Entities node
		if is_instance_valid(world) and is_instance_valid(world.entities_node):
			if world.entities_node.has_meta("dim_was_visible"):
				world.entities_node.visible = bool(world.entities_node.get_meta("dim_was_visible", true))
				world.entities_node.remove_meta("dim_was_visible")
			else:
				world.entities_node.visible = true
		# b. Enemigos
		for eid in enemies:
			var en = enemies[eid]
			if is_instance_valid(en):
				if en.has_meta("dim_hidden"):
					en.visible = bool(en.get_meta("dim_hidden", true))
					en.remove_meta("dim_hidden")
				else:
					en.visible = true
				if is_instance_valid(en.world_root_3d) and not en.is_dead:
					en.world_root_3d.visible = true
				if is_instance_valid(en.get("_ui_wrapper")) and not en.is_dead:
					en._ui_wrapper.visible = true
		# c. Jugadores remotos
		for pid in remote_players:
			var rp = remote_players[pid]
			if is_instance_valid(rp):
				if rp.has_meta("dim_hidden"):
					rp.visible = bool(rp.get_meta("dim_hidden", true))
					rp.remove_meta("dim_hidden")
				else:
					rp.visible = true
				if is_instance_valid(rp.world_root_3d) and not rp.is_dead:
					rp.world_root_3d.visible = true
				if is_instance_valid(rp.get("_ui_wrapper")) and not rp.is_dead:
					rp._ui_wrapper.visible = true
		# d. Bolas de fuego
		for fbkey in active_fireballs:
			var fb = active_fireballs[fbkey]
			if is_instance_valid(fb) and fb.has_meta("dim_hidden"):
				fb.visible = bool(fb.get_meta("dim_hidden", true))
				fb.remove_meta("dim_hidden")
		# e. Áreas de efecto
		for aid in active_areas:
			var ar = active_areas[aid]
			if is_instance_valid(ar) and ar.has_meta("dim_hidden"):
				ar.visible = bool(ar.get_meta("dim_hidden", true))
				ar.remove_meta("dim_hidden")
		# f. Meteoritos
		for mkey in active_meteors:
			var md = active_meteors[mkey]
			if md is Dictionary:
				for mk in ["warn_3d", "meteor_3d"]:
					var mn = md.get(mk)
					if is_instance_valid(mn) and mn.has_meta("dim_hidden"):
						mn.visible = bool(mn.get_meta("dim_hidden", true))
						mn.remove_meta("dim_hidden")
		# g. Zonas de meteoritos
		for mzk in active_meteor_zones:
			var mzd = active_meteor_zones[mzk]
			if mzd is Dictionary:
				var mzn = mzd.get("zone_2d")
				if is_instance_valid(mzn) and mzn.has_meta("dim_hidden"):
					mzn.visible = bool(mzn.get_meta("dim_hidden", true))
					mzn.remove_meta("dim_hidden")
		# h. Death marks
		for dmk in death_marks:
			var dmd = death_marks[dmk]
			if dmd is Dictionary:
				var dmn = dmd.get("node")
				if is_instance_valid(dmn) and dmn.has_meta("dim_hidden"):
					dmn.visible = bool(dmn.get_meta("dim_hidden", true))
					dmn.remove_meta("dim_hidden")
		# i. Ascensiones
		for ask in active_ascensions:
			var asd = active_ascensions[ask]
			if asd is Dictionary:
				var asn = asd.get("node")
				if is_instance_valid(asn) and asn.has_meta("dim_hidden"):
					asn.visible = bool(asn.get_meta("dim_hidden", true))
					asn.remove_meta("dim_hidden")
		# j. Loot drops
		for lk in loot_drops:
			var ld = loot_drops[lk]
			if is_instance_valid(ld) and ld.has_meta("dim_hidden"):
				ld.visible = bool(ld.get_meta("dim_hidden", true))
				ld.remove_meta("dim_hidden")
		# k. Laser tracking
		for ltk in active_laser_tracking:
			var ltd = active_laser_tracking[ltk]
			if ltd is Dictionary:
				var ltn = ltd.get("indicator_3d")
				if is_instance_valid(ltn) and ltn.has_meta("dim_hidden"):
					ltn.visible = bool(ltn.get_meta("dim_hidden", true))
					ltn.remove_meta("dim_hidden")
		# l. Wind walls
		for wwk in active_wind_walls:
			var ww = active_wind_walls[wwk]
			if is_instance_valid(ww) and ww.has_meta("dim_hidden"):
				ww.visible = bool(ww.get_meta("dim_hidden", true))
				ww.remove_meta("dim_hidden")
		# Limpieza de indicadores y decals de círculos al salir
		if is_instance_valid(world) and is_instance_valid(world.entities_node):
			for c in world.entities_node.get_children():
				if is_instance_valid(c) and (c.has_meta("is_circle_indicator") or c.name.begins_with("CircleIndicator_")):
					var c3d = c.get_meta("circle_3d", null)
					if is_instance_valid(c3d): c3d.queue_free()
					c.queue_free()
		for eid in enemies.keys():
			var en_obj = enemies[eid]
			if is_instance_valid(en_obj):
				for c in en_obj.get_children():
					if is_instance_valid(c) and (c.has_meta("is_circle_indicator") or c.name.begins_with("CircleIndicator_")):
						var c3d = c.get_meta("circle_3d", null)
						if is_instance_valid(c3d): _safe_free_node(c3d)
						_safe_free_node(c)
				if is_instance_valid(en_obj.get("world_root_3d")):
					for c3 in en_obj.world_root_3d.get_children():
						if is_instance_valid(c3) and (c3.name.begins_with("Circle3D_") or c3.name.begins_with("CircleBlast3D_")):
							_safe_free_node(c3)
		# Limpieza de Tormentas de Hielo al salir (IceStorm_ / IceStormCharging_)
		var c_map_expire = get_tree().get_first_node_in_group("map")
		if is_instance_valid(c_map_expire) and "sub_viewport" in c_map_expire and is_instance_valid(c_map_expire.sub_viewport):
			for c in c_map_expire.sub_viewport.get_children():
				if is_instance_valid(c) and (c.name.begins_with("IceStorm_") or c.name.begins_with("IceStormCharging_")):
					c.queue_free()
		# Salir de la dimensión en el Player
		var local_p = world.local_player if is_instance_valid(world) and "local_player" in world else null
		if is_instance_valid(local_p) and local_p.has_method("_exit_strange_dimension"):
			local_p._exit_strange_dimension()
		# Destruir VFX
		var vfx_active = get_tree().get_first_node_in_group("strange_dimension_vfx")
		if not is_instance_valid(vfx_active):
			vfx_active = get_tree().get_root().get_node_or_null("StrangeDimensionVFX_Active")
		if is_instance_valid(vfx_active) and vfx_active.has_method("_fade_out"):
			vfx_active._fade_out()
		return

	if enemies.has(enemy_id):
		var en = enemies[enemy_id]
		var duration = float(data.get("duration", 2000.0)) / 1000.0
		var angle = float(data.get("angle", 0.0))
		var length = float(data.get("range", 1500.0))
		var t_id = str(data.get("targetId", ""))
		
		# Limpiar tracking anterior e indicadores viejos
		if active_laser_tracking.has(enemy_id):
			var old_data = active_laser_tracking[enemy_id]
			var old_3d = old_data.get("indicator_3d")
			if is_instance_valid(old_3d): old_3d.queue_free()
			active_laser_tracking.erase(enemy_id)
			
		for child in en.get_children():
			if child.has_meta("is_laser_indicator"):
				en.remove_child(child)
				child.queue_free()
		
		# Limpiar indicador 3D suelto en el viewport (de runs anteriores)
		var current_map = get_tree().get_first_node_in_group("map")
		var is_3d_active = is_instance_valid(current_map) and current_map.get("sub_viewport") != null and is_instance_valid(en.get("world_root_3d"))
		if is_3d_active:
			var old_vp_node = current_map.sub_viewport.get_node_or_null("LaserIndicator3D_" + enemy_id)
			if is_instance_valid(old_vp_node): old_vp_node.queue_free()
		
		if action == "charging":
			if is_3d_active:
				# Fase charging en 3D: indicador fino rojo translúcido
				# Fórmula de rotación Y idéntica a la del proyectil: -angle - PI/2.0
				var s_factor = current_map.scale_factor if "scale_factor" in current_map else 0.02
				var beam_len_3d = length * s_factor
				var half_len = beam_len_3d / 2.0
				
				var indicator_3d = Node3D.new()
				indicator_3d.name = "LaserIndicator3D_" + enemy_id
				# Posición inicial = posición 3D del enemigo
				if is_instance_valid(en.get("world_root_3d")):
					indicator_3d.position = en.world_root_3d.global_position
					indicator_3d.position.y = _attack_vfx_base_y()
				# Rotación Y corregida inicial con perspectiva 2.5D
				var dir_2d = Vector2.RIGHT.rotated(angle)
				var correction_z = current_map.correction_z if "correction_z" in current_map else 1.41421356
				var diff_3d = Vector3(dir_2d.x * s_factor, 0.0, dir_2d.y * s_factor * correction_z)
				indicator_3d.rotation.y = atan2(-diff_3d.x, -diff_3d.z)
				current_map.sub_viewport.add_child(indicator_3d)
				
				var mesh_inst = MeshInstance3D.new()
				var box = BoxMesh.new()
				box.size = Vector3(0.08, 0.08, beam_len_3d)
				mesh_inst.mesh = box
				var mat = StandardMaterial3D.new()
				mat.albedo_color = Color(1.0, 0.0, 0.0, 0.4)
				mat.emission_enabled = true
				mat.emission = Color(1.0, 0.0, 0.0)
				mat.emission_energy_multiplier = 2.0
				mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				mesh_inst.material_override = mat
				mesh_inst.position = Vector3(0, 0.2, -half_len)
				indicator_3d.add_child(mesh_inst)
				
				# Registrar en tracking para actualizar posición y rotación Y en _process
				active_laser_tracking[enemy_id] = {
					"indicator_3d": indicator_3d,
					"enemy_node": en,
					"targetId": t_id,
					"range": length,
					"is_fixed": false
				}
				
				indicator_3d.tree_exiting.connect(_on_laser_indicator_exited.bind(enemy_id))
				
				# Animación de carga
				var tw = create_tween()
				tw.tween_property(mat, "albedo_color:a", 0.8, duration)
				tw.parallel().tween_property(mat, "emission_energy_multiplier", 4.0, duration)
				tw.finished.connect(indicator_3d.queue_free)
			else:
				# Fallback 2D: Line2D hijo local de en con la rotación del ángulo del servidor
				var indicator = Line2D.new()
				indicator.set_meta("is_laser_indicator", true)
				indicator.width = 2.5
				indicator.default_color = Color(1, 0, 0, 0.4) 
				indicator.z_index = -1 
				indicator.top_level = false
				indicator.position = Vector2.ZERO
				indicator.rotation = angle  # ángulo del servidor directamente
				indicator.points = PackedVector2Array([Vector2.ZERO, Vector2.RIGHT * length])
				en.add_child(indicator) 
				var tw = create_tween()
				tw.tween_property(indicator, "default_color:a", 0.8, duration)
				tw.finished.connect(indicator.queue_free)
				
		elif action == "locked":
			if is_3d_active:
				# Fase locked en 3D: rayo más grueso con ángulo fijado del servidor
				var s_factor = current_map.scale_factor if "scale_factor" in current_map else 0.02
				var beam_len_3d = length * s_factor
				var half_len = beam_len_3d / 2.0
				
				var indicator_3d = Node3D.new()
				indicator_3d.name = "LaserIndicator3D_" + enemy_id
				if is_instance_valid(en.get("world_root_3d")):
					indicator_3d.position = en.world_root_3d.global_position
					indicator_3d.position.y = _attack_vfx_base_y()
				# Ángulo fijado corregido inicial con perspectiva 2.5D
				var dir_2d = Vector2.RIGHT.rotated(angle)
				var correction_z = current_map.correction_z if "correction_z" in current_map else 1.41421356
				var diff_3d = Vector3(dir_2d.x * s_factor, 0.0, dir_2d.y * s_factor * correction_z)
				indicator_3d.rotation.y = atan2(-diff_3d.x, -diff_3d.z)
				current_map.sub_viewport.add_child(indicator_3d)
				
				var mesh_inst = MeshInstance3D.new()
				var box = BoxMesh.new()
				box.size = Vector3(0.16, 0.16, beam_len_3d)
				mesh_inst.mesh = box
				var mat = StandardMaterial3D.new()
				mat.albedo_color = Color(1.0, 0.0, 0.0, 0.85)
				mat.emission_enabled = true
				mat.emission = Color(1.0, 0.0, 0.0)
				mat.emission_energy_multiplier = 4.0
				mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				mesh_inst.material_override = mat
				mesh_inst.position = Vector3(0, 0.2, -half_len)
				indicator_3d.add_child(mesh_inst)
				
				# En locked el ángulo está fijado
				active_laser_tracking[enemy_id] = {
					"indicator_3d": indicator_3d,
					"enemy_node": en,
					"range": length,
					"is_fixed": true,
					"fixed_angle": angle
				}
				
				indicator_3d.tree_exiting.connect(_on_laser_indicator_exited.bind(enemy_id))
				
				en.set_meta("is_locked", true)
				await get_tree().create_timer(duration).timeout
				if is_instance_valid(en): en.set_meta("is_locked", false)
				if is_instance_valid(indicator_3d): indicator_3d.queue_free()
			else:
				# Fallback 2D: Line2D hijo de en con el ángulo fijado del servidor
				var indicator = Line2D.new()
				indicator.set_meta("is_laser_indicator", true)
				indicator.width = 5.0
				indicator.default_color = Color(1, 0, 0, 0.85)
				indicator.z_index = -1
				indicator.top_level = false
				indicator.position = Vector2.ZERO
				indicator.rotation = angle  # ángulo fijado del servidor
				indicator.points = PackedVector2Array([Vector2.ZERO, Vector2.RIGHT * length])
				en.add_child(indicator) 
				
				en.set_meta("is_locked", true)
				await get_tree().create_timer(duration).timeout
				if is_instance_valid(en): en.set_meta("is_locked", false)
				if is_instance_valid(indicator): indicator.queue_free()
		
		elif action == "cone_charging":
			var range_val = float(data.get("range", 400.0))
			var cone_angle = float(data.get("coneAngle", 60.0))
			var lock_time_s = float(data.get("lockTimeMs", 0.0)) / 1000.0
			var charge_duration = max(0.05, duration - lock_time_s)
			
			# Contenedor del cono (2D Dummy/Controller)
			var cone_node = Node2D.new()
			cone_node.name = "ConeIndicator_" + enemy_id
			cone_node.set_meta("is_cone_indicator", true)
			cone_node.set_meta("enemy_id", enemy_id)
			cone_node.set_meta("charge_duration", charge_duration)
			cone_node.set_meta("charge_start", Time.get_ticks_msec())
			cone_node.set_meta("mId", str(data.get("mId", data.get("id", enemy_id))))
			cone_node.rotation = -PI / 2 # Alinear con el frente local de la nave
			cone_node.set_as_top_level(true)
			
			if is_instance_valid(world) and is_instance_valid(world.entities_node):
				world.entities_node.add_child(cone_node)
			else:
				en.add_child(cone_node)
			
			if is_3d_active:
				var s_factor = current_map.scale_factor if "scale_factor" in current_map else 0.02
				var correction_z = current_map.correction_z if "correction_z" in current_map else 1.41421356
				var has_terrain = is_instance_valid(current_map.get("terrain_node")) and current_map.get("terrain_node") != null
				# v501: Si el renderer soporta Decal (Forward+) usamos Decal que SIEMPRE respeta el relieve.
				# En gl_compatibility (tu proyecto actual) usamos MALLA CONFORMANTE muestreando altura por vértice.
				if _render_supports_decal() and has_terrain:
					# ---- Decal Path (Forward+/Mobile) - Proyección real sobre terreno ----
					var h_center = _sample_terrain_height(en.global_position, current_map)
					var pos3d = Vector3(en.global_position.x * s_factor, h_center + 12.0, en.global_position.y * s_factor * correction_z)
					var tex = _generate_decal_texture_cone(256, cone_angle)
					var decal_size = Vector3(range_val * s_factor * 2.2, 24.0, range_val * s_factor * 2.2)
					var decal = _create_decal_node(pos3d, decal_size, tex, Color(1,1,1,1), 1.0, 0.35)
					# Orientar Decal: forward = -Z local, decal proyecta en -Y => girar Y = enemy_rot
					decal.rotation.y = en.rotation
					current_map.sub_viewport.add_child(decal)
					cone_node.set_meta("cone_3d", decal)
					cone_node.set_meta("cone_rotator", null)
					# Animación: fade in via modulate.a
					decal.modulate.a = 0.0
					var tw_d = decal.create_tween()
					tw_d.tween_property(decal, "modulate:a", 1.0, charge_duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
				elif has_terrain:
					# ---- Malla Conformante (gl_compatibility) - Muestrea altura por vértice ----
					var cone_3d = Node3D.new()
					cone_3d.name = "Cone3D_" + enemy_id
					# BAKED: sin scale/rotator. world_root_3d.y = base_y (1.0), lo llevamos a h_center; mesh aporta eps=0.12
					var h_center = _sample_terrain_height(en.global_position, current_map)
					cone_3d.position = Vector3(0, h_center - _attack_vfx_base_y(), 0)
					en.world_root_3d.add_child(cone_3d)
					
					# Mesh conformante bakeado con rotación ya incluida y altura por vertice
					var cone_mesh = _make_cone_mesh_conforming(en.global_position, range_val, cone_angle, en.rotation, current_map)
					
					var mesh_bg = MeshInstance3D.new()
					mesh_bg.mesh = cone_mesh
					var mat_bg = StandardMaterial3D.new()
					mat_bg.albedo_color = Color(1.0, 0.0, 0.0, 0.14)
					mat_bg.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
					mat_bg.cull_mode = BaseMaterial3D.CULL_DISABLED
					mat_bg.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
					mat_bg.no_depth_test = true
					mat_bg.render_priority = 2
					mesh_bg.material_override = mat_bg
					cone_3d.add_child(mesh_bg)
					
					var mesh_fill = MeshInstance3D.new()
					mesh_fill.mesh = cone_mesh
					var mat_fill = StandardMaterial3D.new()
					mat_fill.albedo_color = Color(1.0, 0.55, 0.08, 0.42) # naranjita
					mat_fill.emission_enabled = true
					mat_fill.emission = Color(1.0, 0.45, 0.05)
					mat_fill.emission_energy_multiplier = 1.9
					mat_fill.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
					mat_fill.cull_mode = BaseMaterial3D.CULL_DISABLED
					mat_fill.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
					mat_fill.no_depth_test = true
					mat_fill.render_priority = 2
					mesh_fill.material_override = mat_fill
					cone_3d.add_child(mesh_fill)
					mesh_fill.scale = Vector3(0.01, 0.01, 0.01)

					cone_node.set_meta("cone_3d", cone_3d)
					cone_node.set_meta("cone_rotator", null)
					cone_node.set_meta("is_conforming", true)
					cone_node.set_meta("cone_range", range_val)
					cone_node.set_meta("cone_angle", cone_angle)
					cone_node.set_meta("last_rot", en.rotation)
					cone_node.set_meta("last_pos", en.global_position)
					# No tween: el naranjita se actualiza por frame según barra de casteo real para estar 1:1
					# Dejar escala inicial pequeña, el _process la llevará a 1.0 siguiendo _get_cast_progress
				else:
					# ---- Fallback plano original (mapas sin terreno) ----
					var cone_3d = Node3D.new()
					cone_3d.name = "Cone3D_" + enemy_id
					cone_3d.scale = Vector3(1.0, 1.0, correction_z)
					en.world_root_3d.add_child(cone_3d)
					cone_3d.position.y = _attack_vfx_base_y() - en.world_root_3d.position.y + 0.05
					var cone_rotator = Node3D.new()
					cone_3d.add_child(cone_rotator)
					var dir_2d = Vector2.RIGHT.rotated(en.rotation - PI / 2)
					var diff_3d = Vector3(dir_2d.x * s_factor, 0.0, dir_2d.y * s_factor * correction_z)
					cone_rotator.rotation.y = atan2(-diff_3d.x, -diff_3d.z)
					var range_3d = range_val * s_factor
					var cone_mesh = _make_cone_mesh_3d(range_3d, cone_angle)
					var mesh_bg = MeshInstance3D.new()
					mesh_bg.mesh = cone_mesh
					var mat_bg = StandardMaterial3D.new()
					mat_bg.albedo_color = Color(1.0, 0.0, 0.0, 0.12)
					mat_bg.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
					mat_bg.cull_mode = BaseMaterial3D.CULL_DISABLED
					mesh_bg.material_override = mat_bg
					cone_rotator.add_child(mesh_bg)
					var mesh_fill = MeshInstance3D.new()
					mesh_fill.mesh = cone_mesh
					var mat_fill = StandardMaterial3D.new()
					mat_fill.albedo_color = Color(1.0, 0.1, 0.1, 0.35)
					mat_fill.emission_enabled = true
					mat_fill.emission = Color(1.0, 0.1, 0.1)
					mat_fill.emission_energy_multiplier = 1.5
					mat_fill.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
					mat_fill.cull_mode = BaseMaterial3D.CULL_DISABLED
					mesh_fill.material_override = mat_fill
					cone_rotator.add_child(mesh_fill)
					mesh_fill.scale = Vector3(0.01, 0.01, 0.01)

					cone_node.set_meta("cone_3d", cone_3d)
					cone_node.set_meta("cone_rotator", cone_rotator)
					var tw_3d = cone_rotator.create_tween()
					tw_3d.tween_property(mesh_fill, "scale", Vector3.ONE, charge_duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
			else:
				# ---- Fallback 2D Cone Indicator ----
				var poly_bg = Polygon2D.new()
				poly_bg.polygon = _get_cone_points(range_val, cone_angle)
				poly_bg.color = Color(1.0, 0.0, 0.0, 0.15)
				cone_node.add_child(poly_bg)
				
				var poly_charge = Polygon2D.new()
				poly_charge.polygon = _get_cone_points(1.0, cone_angle)
				poly_charge.color = Color(1.0, 0.1, 0.1, 0.4)
				cone_node.add_child(poly_charge)
				
				var lambda = func(r: float):
					if is_instance_valid(poly_charge):
						poly_charge.polygon = _get_cone_points(r, cone_angle)
				var tw = cone_node.create_tween()
				tw.tween_method(lambda, 1.0, range_val, charge_duration)
			
			active_areas["cone_" + enemy_id] = cone_node
			
		elif action == "cone_fire":
			var _kill_indicator = func(node: Node):
				if not is_instance_valid(node):
					return
				var c3 = node.get_meta("cone_3d", false)
				if c3 is Node and is_instance_valid(c3):
					_safe_free_node(c3)
				_safe_free_node(node)

			_kill_indicator.call(en.get_node_or_null("ConeIndicator_" + enemy_id))
			if is_instance_valid(world) and is_instance_valid(world.entities_node):
				_kill_indicator.call(world.entities_node.get_node_or_null("ConeIndicator_" + enemy_id))

			var cone_key = "cone_" + enemy_id
			if active_areas.has(cone_key):
				var _ci = active_areas[cone_key]
				active_areas.erase(cone_key)
				if is_instance_valid(_ci):
					_safe_free_node(_ci)

			if is_instance_valid(en.get("world_root_3d")):
				var orphan = en.world_root_3d.get_node_or_null("Cone3D_" + enemy_id)
				if is_instance_valid(orphan):
					_safe_free_node(orphan)

			var range_val = float(data.get("range", 400.0))
			var cone_angle = float(data.get("coneAngle", 60.0))
			var face_angle = float(data.get("angle", en.rotation - PI / 2.0))

			var blast = Node2D.new()
			blast.name = "ConeBlast_" + enemy_id
			blast.set_meta("enemy_id", enemy_id)
			blast.rotation = -PI / 2
			blast.set_as_top_level(true)

			if is_instance_valid(world) and is_instance_valid(world.entities_node):
				world.entities_node.add_child(blast)
			else:
				en.add_child(blast)

			if is_3d_active:
				var has_terrain_b = is_instance_valid(current_map.get("terrain_node")) and current_map.get("terrain_node") != null
				var s_factor_b = current_map.scale_factor if "scale_factor" in current_map else 0.02
				var correction_z_b = current_map.correction_z if "correction_z" in current_map else 1.41421356
				var r3d_b = range_val * s_factor_b
				# Terrain: misma rot que la carga (en.rotation) para que pinches/mark coincidan con el cono naranja
				var mesh_rot_b = en.rotation if has_terrain_b else (face_angle + PI / 2.0)

				var blast_3d = Node3D.new()
				blast_3d.name = "ConeBlast3D_" + enemy_id
				if has_terrain_b:
					var h_c = _sample_terrain_height(en.global_position, current_map)
					blast_3d.position = Vector3(0, h_c - _attack_vfx_base_y(), 0)
				else:
					blast_3d.scale = Vector3(1.0, 1.0, correction_z_b)
					blast_3d.position.y = _attack_vfx_base_y() - en.world_root_3d.position.y + 0.05
				en.world_root_3d.add_child(blast_3d)

				var aim = Node3D.new()
				aim.name = "ConeAim"
				blast_3d.add_child(aim)
				if not has_terrain_b:
					var dir_2d = Vector2.RIGHT.rotated(face_angle)
					var diff_3d = Vector3(dir_2d.x * s_factor_b, 0.0, dir_2d.y * s_factor_b * correction_z_b)
					aim.rotation.y = atan2(-diff_3d.x, -diff_3d.z)

				var ground_mesh_i: ArrayMesh
				if has_terrain_b:
					ground_mesh_i = _make_cone_mesh_conforming(en.global_position, range_val, cone_angle, mesh_rot_b, current_map)
				else:
					ground_mesh_i = _make_cone_mesh_3d(r3d_b, cone_angle)
				var ground_mark = MeshInstance3D.new()
				ground_mark.name = "ConeGroundMark"
				ground_mark.mesh = ground_mesh_i
				var mark_mat = StandardMaterial3D.new()
				mark_mat.albedo_color = Color(0.5, 0.16, 0.03, 0.0)
				mark_mat.emission_enabled = true
				mark_mat.emission = Color(0.85, 0.28, 0.04)
				mark_mat.emission_energy_multiplier = 0.0
				mark_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				mark_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
				mark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				mark_mat.render_priority = 1
				ground_mark.material_override = mark_mat
				aim.add_child(ground_mark)
				var tw_mark = ground_mark.create_tween()
				tw_mark.tween_property(mark_mat, "albedo_color:a", 0.5, 0.12)
				tw_mark.parallel().tween_property(mark_mat, "emission_energy_multiplier", 1.4, 0.12)
				tw_mark.tween_interval(1.4)
				tw_mark.tween_property(mark_mat, "albedo_color:a", 0.0, 0.4)
				tw_mark.parallel().tween_property(mark_mat, "emission_energy_multiplier", 0.0, 0.4)
				tw_mark.finished.connect(func():
					if is_instance_valid(ground_mark):
						ground_mark.queue_free()
				)

				var spike_h_ship = 1.35
				var rng_sp = RandomNumberGenerator.new()
				rng_sp.seed = hash(enemy_id + "spikes")
				var h_c_sp = _sample_terrain_height(en.global_position, current_map) if has_terrain_b else 0.0
				var spikes_root = Node3D.new()
				spikes_root.name = "ConeSpikes"
				aim.add_child(spikes_root)

				# Pinches en anillos densos: cubren TODO el sector con la MISMA matemática que el mesh conformante
				var half_sp = deg_to_rad(cone_angle * 0.5) * 0.97
				var ring_t = [0.05, 0.14, 0.24, 0.34, 0.44, 0.54, 0.64, 0.74, 0.84, 0.93, 0.99]
				var ring_n = [3, 5, 7, 9, 11, 13, 15, 17, 19, 21, 23]
				var si = 0
				for ri in range(ring_t.size()):
					var n_r = ring_n[ri]
					for j in range(n_r):
						var ang01 = (float(j) + 0.5) / float(n_r)
						var a_sp = lerp(-half_sp, half_sp, ang01) + rng_sp.randf_range(-0.05, 0.05) * half_sp
						var t_r = clamp(ring_t[ri] + rng_sp.randf_range(-0.02, 0.02), 0.04, 1.0)
						# Igual que _make_cone_mesh_conforming: off lógico → rotar → escalar x/z
						var r_logical = range_val * t_r
						var off_l = Vector2(sin(a_sp) * r_logical, -cos(a_sp) * r_logical)
						var off_x: float
						var off_z: float
						var local_y = 0.0
						if has_terrain_b:
							off_l = off_l.rotated(mesh_rot_b)
							var w_sp = en.global_position + off_l
							var hh = _sample_terrain_height(w_sp, current_map)
							local_y = (hh - h_c_sp) + 0.35
							off_x = off_l.x * s_factor_b
							off_z = off_l.y * s_factor_b * correction_z_b
						else:
							# Flat: aim ya tiene rotation.y; blast_3d escala z por cz
							off_x = off_l.x * s_factor_b
							off_z = off_l.y * s_factor_b

						var spike = MeshInstance3D.new()
						spike.name = "Spike_%d" % si
						var base_w = rng_sp.randf_range(0.28, 0.55) * maxf(r3d_b * 0.18, 0.28)
						var h_full = spike_h_ship * rng_sp.randf_range(0.9, 1.3) * lerp(1.0, 0.8, t_r)
						spike.mesh = _make_spike_mesh(base_w, h_full, rng_sp)

						var spike_mat = StandardMaterial3D.new()
						# Roca parda/gris con variación — sin brillo de lava en el cuerpo
						var rock_base = Color(0.36, 0.30, 0.24)
						var rock_hot = Color(0.48, 0.28, 0.16)
						var rock_col = rock_base.lerp(rock_hot, rng_sp.randf() * 0.55)
						spike_mat.albedo_color = rock_col
						spike_mat.roughness = 0.96
						spike_mat.metallic = 0.0
						spike_mat.emission_enabled = true
						spike_mat.emission = Color(1.0, 0.42, 0.08)
						spike_mat.emission_energy_multiplier = 0.0
						spike_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
						spike_mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
						spike.material_override = spike_mat
						# Arranca un poco hundida y "sube" del piso
						spike.position = Vector3(off_x, local_y - 0.12, off_z)
						spike.rotation.y = rng_sp.randf_range(0.0, TAU)
						# Leve inclinación aleatoria — roca natural, sin romper el suelo
						spike.rotation.x = rng_sp.randf_range(-0.08, 0.08)
						spike.rotation.z = rng_sp.randf_range(-0.08, 0.08)
						spike.scale = Vector3(1.0, 0.0, 1.0)
						spikes_root.add_child(spike)

						var y_rest = local_y
						var y_bump = local_y + 0.05
						var delay = t_r * 0.12 + float(ri) * 0.018 + rng_sp.randf_range(0.0, 0.03)
						var rise_t = 0.18 + rng_sp.randf_range(0.0, 0.06)
						var hold_t = 1.00 + rng_sp.randf_range(0.0, 0.40)
						var sink_t = 0.50 + rng_sp.randf_range(0.0, 0.15)
						var tw_sp = spikes_root.create_tween()
						tw_sp.tween_interval(delay)
						tw_sp.tween_property(spike, "scale:y", 1.0, rise_t).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
						tw_sp.parallel().tween_property(spike, "position:y", y_bump, rise_t).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
						# Resplandor tenue solo al emerger, luego se apaga casi del todo
						tw_sp.parallel().tween_property(spike_mat, "emission_energy_multiplier", 1.6, rise_t * 0.55)
						tw_sp.parallel().tween_property(spike_mat, "emission_energy_multiplier", 0.15, 0.4)
						tw_sp.parallel().tween_property(spike, "position:y", y_rest, 0.25)
						tw_sp.tween_interval(hold_t)
						tw_sp.tween_property(spike, "scale:y", 0.0, sink_t).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
						tw_sp.parallel().tween_property(spike, "position:y", local_y - 0.15, sink_t)
						tw_sp.parallel().tween_property(spike_mat, "emission_energy_multiplier", 0.0, sink_t)
						si += 1

				var fire_pts = PackedVector3Array()
				if has_terrain_b:
					var h_fc = _sample_terrain_height(en.global_position, current_map)
					var pts_tmp = _cone_sample_points_3d(r3d_b, cone_angle, 40, mesh_rot_b)
					for p in pts_tmp:
						var world_off = Vector2(p.x / maxf(s_factor_b, 0.0001), p.z / maxf(s_factor_b * correction_z_b, 0.0001))
						var hh = _sample_terrain_height(en.global_position + world_off, current_map)
						fire_pts.append(Vector3(p.x, (hh - h_fc) + 0.08, p.z))
				else:
					fire_pts = _cone_sample_points_3d(r3d_b, cone_angle, 40, 0.0)
				var ground_fire = CPUParticles3D.new()
				ground_fire.name = "ConeGroundFire"
				ground_fire.position = Vector3(0, 0.1, 0)
				ground_fire.amount = 36
				ground_fire.lifetime = 0.55
				ground_fire.explosiveness = 0.5
				ground_fire.randomness = 0.7
				ground_fire.direction = Vector3(0, 1, 0)
				ground_fire.spread = 25.0
				ground_fire.gravity = Vector3(0, -1.5, 0)
				ground_fire.initial_velocity_min = 0.4
				ground_fire.initial_velocity_max = 1.4
				ground_fire.emission_shape = CPUParticles3D.EMISSION_SHAPE_POINTS
				ground_fire.emission_points = fire_pts
				ground_fire.scale_amount_min = 0.08
				ground_fire.scale_amount_max = 0.22
				var g_curve = Curve.new()
				g_curve.add_point(Vector2(0, 0.2))
				g_curve.add_point(Vector2(0.25, 1.0))
				g_curve.add_point(Vector2(1.0, 0.0))
				ground_fire.scale_amount_curve = g_curve
				var g_grad = Gradient.new()
				g_grad.set_color(0, Color(1.0, 0.7, 0.2, 0.55))
				g_grad.add_point(0.4, Color(1.0, 0.35, 0.05, 0.4))
				g_grad.set_color(1, Color(0.4, 0.08, 0.0, 0.0))
				ground_fire.color_ramp = g_grad
				var g_mesh = QuadMesh.new()
				g_mesh.size = Vector2(0.35, 0.35)
				ground_fire.mesh = g_mesh
				var g_mat = StandardMaterial3D.new()
				g_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				g_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
				g_mat.vertex_color_use_as_albedo = true
				g_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				g_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
				g_mat.albedo_texture = CONE_FIRE_TEX
				ground_fire.material_override = g_mat
				ground_fire.emitting = false
				aim.add_child(ground_fire)
				var tw_gf = aim.create_tween()
				tw_gf.tween_interval(0.05)
				tw_gf.tween_callback(func():
					if is_instance_valid(ground_fire):
						ground_fire.restart()
						ground_fire.emitting = true
				)
				tw_gf.tween_interval(1.1)
				tw_gf.finished.connect(_safe_free_node.bind(ground_fire))

				var tw_cleanup = blast_3d.create_tween()
				tw_cleanup.tween_interval(3.0)
				tw_cleanup.tween_callback(blast_3d.queue_free)

				var tw_dummy = blast.create_tween()
				tw_dummy.tween_interval(0.5)
				tw_dummy.finished.connect(_on_blast_area_cleanup.bind("blast_" + enemy_id, blast))
			else:
				var poly_fill = Polygon2D.new()
				poly_fill.polygon = _get_cone_points(range_val, cone_angle)
				poly_fill.color = Color(1.0, 0.3, 0.05, 0.45)
				blast.add_child(poly_fill)

				var poly_edge = Polygon2D.new()
				poly_edge.polygon = _get_cone_ring_points(range_val * 0.9, range_val, cone_angle)
				poly_edge.color = Color(1.0, 0.55, 0.1, 0.0)
				blast.add_child(poly_edge)

				var tw2 = blast.create_tween()
				tw2.tween_property(poly_fill, "color", Color(1.0, 0.18, 0.02, 0.55), 0.15)
				tw2.tween_callback(func():
					if is_instance_valid(poly_edge):
						poly_edge.color = Color(1.0, 0.6, 0.12, 0.9)
				)
				tw2.tween_interval(0.9)
				tw2.tween_property(poly_edge, "color:a", 0.0, 0.35)
				tw2.parallel().tween_property(poly_fill, "color:a", 0.0, 0.4)
				tw2.finished.connect(_on_blast_area_cleanup.bind("blast_" + enemy_id, blast))

			active_areas["blast_" + enemy_id] = blast

		elif action == "circle_charging":
			if is_in_strange_dimension:
				return
			var range_val = float(data.get("range", 300.0))
			var charge_dur = float(data.get("duration", 2000.0)) / 1000.0
			var lock_dur = float(data.get("lockTimeMs", 800.0)) / 1000.0
			
			var r_inner = 64.0
			if is_instance_valid(en) and "_collision_shape" in en and is_instance_valid(en._collision_shape) and en._collision_shape.shape is CircleShape2D:
				r_inner = en._collision_shape.shape.radius
				
			var circle_node = Node2D.new()
			circle_node.name = "CircleIndicator_" + enemy_id
			circle_node.z_index = -2 # Dibujar debajo de los assets para no pintarlos de rojo
			circle_node.set_meta("is_circle_indicator", true)
			circle_node.set_meta("enemy_id", enemy_id)
			circle_node.set_meta("range", range_val)
			circle_node.set_meta("inner_range", r_inner)
			circle_node.set_meta("duration", charge_dur)
			circle_node.set_meta("lock_time", lock_dur)
			circle_node.set_meta("charge_timer", 0.0)
			circle_node.set_meta("is_locked", false)
			circle_node.set_meta("locked_pos", Vector2(data.get("x", en.global_position.x), data.get("y", en.global_position.y)))
			circle_node.set_as_top_level(true)
			
			if is_instance_valid(world) and is_instance_valid(world.entities_node):
				world.entities_node.add_child(circle_node)
			else:
				en.add_child(circle_node)
				
			# ---- 3D Circle Charging Aura (Decal / Conforming) ----
			if is_3d_active:
				var has_terrain_c = is_instance_valid(current_map.get("terrain_node")) and current_map.get("terrain_node") != null
				var s_factor = current_map.scale_factor if "scale_factor" in current_map else 0.02
				var correction_z = current_map.correction_z if "correction_z" in current_map else 1.41421356
				var outer_r3d = range_val * s_factor
				var inner_r3d = r_inner * s_factor
				if _render_supports_decal() and has_terrain_c:
					# Decal path: círculo perfecto proyectado
					var h_c = _sample_terrain_height(en.global_position, current_map)
					var pos3d = Vector3(en.global_position.x * s_factor, h_c + 10.0, en.global_position.y * s_factor * correction_z)
					var tex = _generate_decal_texture_circle(256)
					var decal_size = Vector3(range_val * s_factor * 2.2, 20.0, range_val * s_factor * 2.2)
					var decal = _create_decal_node(pos3d, decal_size, tex, Color(1,1,1,1), 1.2, 0.3)
					current_map.sub_viewport.add_child(decal)
					# Guardamos decal como circle_3d para que _process y cleanup lo encuentren (duck typing)
					circle_node.set_meta("circle_3d", decal)
					circle_node.set_meta("is_decal", true)
					circle_node.tree_exiting.connect(_safe_free_node.bind(decal))
					# No creamos rings 3D: el decal ya tiene borde, pero mantenemos compatibilidad
					var dummy_3d = decal
					dummy_3d.set_meta("outer_r3d", outer_r3d)
					dummy_3d.set_meta("inner_r3d", inner_r3d)
				elif has_terrain_c:
					# Conforming disc: malla copia relieve, container a h_center
					var circle_3d = Node3D.new()
					circle_3d.name = "Circle3D_" + enemy_id
					var h_center = _sample_terrain_height(en.global_position, current_map)
					circle_3d.position = Vector3(0, h_center - _attack_vfx_base_y(), 0)
					en.world_root_3d.add_child(circle_3d)
					
					var disc_mesh = _make_circle_disc_conforming(en.global_position, range_val, current_map)
					var ground_disc = MeshInstance3D.new()
					ground_disc.mesh = disc_mesh
					var g_mat = StandardMaterial3D.new()
					g_mat.albedo_color = Color(1.0, 0.15, 0.0, 0.22)
					g_mat.emission_enabled = true
					g_mat.emission = Color(1.0, 0.15, 0.0)
					g_mat.emission_energy_multiplier = 0.7
					g_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
					g_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
					g_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
					g_mat.no_depth_test = true
					g_mat.render_priority = 2
					ground_disc.material_override = g_mat
					circle_3d.add_child(ground_disc)

					var core = MeshInstance3D.new()
					core.name = "FireCore"
					var core_s = SphereMesh.new()
					core_s.radius = inner_r3d * 0.3
					core_s.height = inner_r3d * 0.6
					core.mesh = core_s
					var core_mat = StandardMaterial3D.new()
					core_mat.albedo_color = Color(1.0, 0.5, 0.0, 0.0)
					core_mat.emission_enabled = true
					core_mat.emission = Color(1.0, 0.6, 0.1)
					core_mat.emission_energy_multiplier = 0.0
					core_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
					core_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
					core.material_override = core_mat
					core.position.y = 0.15
					circle_3d.add_child(core)
					circle_3d.set_meta("outer_r3d", outer_r3d)
					circle_3d.set_meta("inner_r3d", inner_r3d)
					circle_node.set_meta("circle_3d", circle_3d)
					circle_node.set_meta("is_decal", false)
					circle_node.set_meta("center_2d", en.global_position)
					circle_node.tree_exiting.connect(_safe_free_node.bind(circle_3d))
				else:
					# Fallback original plano
					var circle_3d = Node3D.new()
					circle_3d.name = "Circle3D_" + enemy_id
					circle_3d.scale = Vector3(1.0, 1.0, correction_z)
					en.world_root_3d.add_child(circle_3d)
					circle_3d.position.y = _attack_vfx_base_y() - en.world_root_3d.position.y
					var ground_disc = MeshInstance3D.new()
					var g_mesh = CylinderMesh.new()
					g_mesh.top_radius = outer_r3d
					g_mesh.bottom_radius = outer_r3d
					g_mesh.height = 0.01
					ground_disc.mesh = g_mesh
					var g_mat = StandardMaterial3D.new()
					g_mat.albedo_color = Color(1.0, 0.15, 0.0, 0.15)
					g_mat.emission_enabled = true
					g_mat.emission = Color(1.0, 0.15, 0.0)
					g_mat.emission_energy_multiplier = 0.5
					g_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
					g_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
					ground_disc.material_override = g_mat
					circle_3d.add_child(ground_disc)
					var core = MeshInstance3D.new()
					core.name = "FireCore"
					var core_s = SphereMesh.new()
					core_s.radius = inner_r3d * 0.3
					core_s.height = inner_r3d * 0.6
					core.mesh = core_s
					var core_mat = StandardMaterial3D.new()
					core_mat.albedo_color = Color(1.0, 0.5, 0.0, 0.0)
					core_mat.emission_enabled = true
					core_mat.emission = Color(1.0, 0.6, 0.1)
					core_mat.emission_energy_multiplier = 0.0
					core_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
					core_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
					core.material_override = core_mat
					core.position.y = 0.1
					circle_3d.add_child(core)
					circle_3d.set_meta("outer_r3d", outer_r3d)
					circle_3d.set_meta("inner_r3d", inner_r3d)
					circle_node.set_meta("circle_3d", circle_3d)
					circle_node.tree_exiting.connect(_safe_free_node.bind(circle_3d))

			active_areas["circle_" + enemy_id] = circle_node
			
		elif action == "circle_fire":
			var indicator = en.get_node_or_null("CircleIndicator_" + enemy_id)
			if is_instance_valid(indicator):
				var c3d = indicator.get_meta("circle_3d", null)
				if is_instance_valid(c3d): c3d.queue_free()
				indicator.queue_free()
				
			var root_indicator = world.entities_node.get_node_or_null("CircleIndicator_" + enemy_id) if is_instance_valid(world) and is_instance_valid(world.entities_node) else null
			if is_instance_valid(root_indicator):
				var c3d_root = root_indicator.get_meta("circle_3d", null)
				if is_instance_valid(c3d_root): c3d_root.queue_free()
				root_indicator.queue_free()
				
			if active_areas.has("circle_" + enemy_id):
				active_areas.erase("circle_" + enemy_id)
				
			# Si estamos dentro de la Dimensión Extraña, no generar la explosión visible de afuera
			if is_in_strange_dimension:
				return
				
			var range_val = float(data.get("range", 300.0))
			var locked_x = float(data.get("x", en.global_position.x))
			var locked_y = float(data.get("y", en.global_position.y))
			
			# Clean up 3D charging ring from world_root_3d
			if is_3d_active and is_instance_valid(en.get("world_root_3d")):
				var old_3d = en.world_root_3d.get_node_or_null("Circle3D_" + enemy_id)
				if is_instance_valid(old_3d):
					old_3d.queue_free()

			# ---- 3D Circle Explosion VFX (Conforming al terreno) ----
			if is_3d_active:
				var s_factor = current_map.scale_factor if "scale_factor" in current_map else 0.02
				var correction_z = current_map.correction_z if "correction_z" in current_map else 1.41421356
				var vp = current_map.sub_viewport
				var r3d = range_val * s_factor
				var has_terrain_exp = is_instance_valid(current_map.get("terrain_node")) and current_map.get("terrain_node") != null
				var h_lock = _sample_terrain_height(Vector2(locked_x, locked_y), current_map) if has_terrain_exp else 0.0

				var circle_blast_3d = Node3D.new()
				circle_blast_3d.name = "CircleBlast3D_" + enemy_id
				# Container a h_lock; disc conformante aporta eps 0.12 internamente
				circle_blast_3d.position = Vector3(locked_x * s_factor, h_lock + 0.02, locked_y * s_factor * correction_z)
				if not has_terrain_exp:
					circle_blast_3d.scale = Vector3(1.0, 1.0, correction_z)
				vp.add_child(circle_blast_3d)

				var damage_area = MeshInstance3D.new()
				if has_terrain_exp:
					var disc_conforming = _make_circle_disc_conforming(Vector2(locked_x, locked_y), range_val, current_map)
					damage_area.mesh = disc_conforming
					# disc ya bakeado con altura relativa; container en h_lock → local 0,0,0
					damage_area.position = Vector3(0, 0, 0)
				else:
					var area_mesh = CylinderMesh.new()
					area_mesh.top_radius = r3d
					area_mesh.bottom_radius = r3d
					area_mesh.height = 0.01
					damage_area.mesh = area_mesh
					damage_area.position = Vector3(0, 0.01, 0)
				var area_mat = StandardMaterial3D.new()
				area_mat.albedo_color = Color(1.0, 0.2, 0.0, 0.55)
				area_mat.emission_enabled = true
				area_mat.emission = Color(1.0, 0.3, 0.0)
				area_mat.emission_energy_multiplier = 3.0
				area_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				area_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
				area_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				area_mat.no_depth_test = true
				area_mat.render_priority = 2
				damage_area.material_override = area_mat
				circle_blast_3d.add_child(damage_area)
				var tw_a = damage_area.create_tween().set_parallel(true)
				tw_a.tween_property(area_mat, "albedo_color:a", 0.0, 0.5).set_ease(Tween.EASE_IN)
				tw_a.tween_property(area_mat, "emission_energy_multiplier", 0.0, 0.5).set_ease(Tween.EASE_IN)
				tw_a.finished.connect(damage_area.queue_free)

				# Sin flash-sphere ni toro vertical (el "arco de arriba")

				var exp_light = OmniLight3D.new()
				exp_light.light_color = Color(1.0, 0.4, 0.05)
				exp_light.light_energy = 12.0
				exp_light.omni_range = r3d * 2.0
				exp_light.position = Vector3(0, 1.2, 0)
				circle_blast_3d.add_child(exp_light)
				var tw_l = exp_light.create_tween()
				tw_l.tween_property(exp_light, "light_energy", 0.0, 0.5)

				# Partículas de fuego que cubren hasta el rango total (fireRange AdminDash)
				var burst = _make_circle_fire_burst(r3d, has_terrain_exp)
				circle_blast_3d.add_child(burst)

				# Fase1 acumula +0.22s, fase2 estalla ~1.05s → limpiar ~1.6s
				var tw_clean = circle_blast_3d.create_tween()
				tw_clean.tween_interval(1.6)
				tw_clean.tween_callback(circle_blast_3d.queue_free)

			active_areas.erase("blast_" + enemy_id)

		elif action == "ice_storm_charging":
			if is_in_strange_dimension:
				return
			var range_val = float(data.get("range", 300.0))
			var target_x = float(data.get("targetX", 0.0))
			var target_y = float(data.get("targetY", 0.0))
			var _charge_dur = float(data.get("duration", 1500.0)) / 1000.0

			if is_3d_active:
				_ensure_ice_storm_static_cache()
				var s_factor = current_map.scale_factor if "scale_factor" in current_map else 0.02
				var correction_z = current_map.correction_z if "correction_z" in current_map else 1.41421356
				var vp = current_map.sub_viewport
				var outer_r3d = range_val * s_factor

				var old_charge = vp.get_node_or_null("IceStormCharging_" + enemy_id)
				if is_instance_valid(old_charge):
					old_charge.queue_free()

				var circle_3d = Node3D.new()
				circle_3d.name = "IceStormCharging_" + enemy_id
				circle_3d.position = Vector3(target_x * s_factor, 0.0, target_y * s_factor * correction_z)
				circle_3d.scale = Vector3(1.0, 1.0, correction_z)
				vp.add_child(circle_3d)

				var ground_disc = MeshInstance3D.new()
				var g_mesh = CylinderMesh.new()
				g_mesh.top_radius = outer_r3d
				g_mesh.bottom_radius = outer_r3d
				g_mesh.height = 0.01
				ground_disc.mesh = g_mesh
				# Usar duplicado liviano para animar alfa del pulso sin recompilar shader
				var g_mat = _is_charging_ground_mat.duplicate()
				ground_disc.material_override = g_mat
				ground_disc.position.y = 0.01
				circle_3d.add_child(ground_disc)

				var ring = MeshInstance3D.new()
				var torus = TorusMesh.new()
				torus.inner_radius = max(0.01, outer_r3d - 0.12)
				torus.outer_radius = outer_r3d
				ring.mesh = torus
				ring.material_override = _is_charging_ring_mat
				ring.position.y = 0.02
				circle_3d.add_child(ring)

				# Pulso de advertencia durante el casteo
				var pulse_tw = create_tween().set_loops()
				pulse_tw.tween_property(g_mat, "albedo_color:a", 0.35, 0.25).set_trans(Tween.TRANS_SINE)
				pulse_tw.tween_property(g_mat, "albedo_color:a", 0.12, 0.25).set_trans(Tween.TRANS_SINE)

		elif action == "ice_storm_deploy":
			if is_in_strange_dimension:
				return
			var storm_x = float(data.get("x", en.global_position.x))
			var storm_y = float(data.get("y", en.global_position.y))
			var range_val = float(data.get("range", 300.0))
			var _storm_dur = float(data.get("duration", 5000.0)) / 1000.0

			if active_areas.has("icestorm_" + enemy_id): return

			if is_3d_active:
				_ensure_ice_storm_static_cache()
				var s_factor = current_map.scale_factor if "scale_factor" in current_map else 0.02
				var correction_z = current_map.correction_z if "correction_z" in current_map else 1.41421356
				var vp = current_map.sub_viewport

				# Limpiar el indicador de carga si aún existe
				var old_charge = vp.get_node_or_null("IceStormCharging_" + enemy_id)
				if is_instance_valid(old_charge):
					old_charge.queue_free()

				var r3d = range_val * s_factor

				var storm = Node3D.new()
				storm.name = "IceStorm_" + enemy_id
				storm.position = Vector3(storm_x * s_factor, 0.0, storm_y * s_factor * correction_z)
				storm.scale = Vector3(1.0, 1.0, correction_z)
				vp.add_child(storm)
				active_areas["icestorm_" + enemy_id] = storm

				# 1. Base gélida congelada en el piso
				var ground = MeshInstance3D.new()
				var g_mesh = CylinderMesh.new()
				g_mesh.top_radius = r3d
				g_mesh.bottom_radius = r3d
				g_mesh.height = 0.02
				ground.mesh = g_mesh
				ground.material_override = _is_ground_mat
				ground.position.y = 0.01
				storm.add_child(ground)

				# 2. Anillo de escarcha exterior
				var ring_outer = MeshInstance3D.new()
				var torus = TorusMesh.new()
				torus.inner_radius = max(0.01, r3d - 0.15)
				torus.outer_radius = r3d
				ring_outer.mesh = torus
				ring_outer.material_override = _is_ring_outer_mat
				ring_outer.position.y = 0.03
				storm.add_child(ring_outer)

				# 3. Puntas / Estalactitas de hielo cayendo dentro del área
				var spike_particles = GPUParticles3D.new()
				spike_particles.amount = 40
				spike_particles.lifetime = 0.7
				spike_particles.one_shot = false
				spike_particles.explosiveness = 0.1
				spike_particles.randomness = 0.6
				spike_particles.position.y = 3.5
				spike_particles.draw_pass_1 = _is_spike_mesh

				var pm = _is_spike_ppm_template.duplicate()
				pm.emission_box_extents = Vector3(r3d * 0.88, 0.1, r3d * 0.88)
				spike_particles.process_material = pm
				storm.add_child(spike_particles)
				spike_particles.emitting = true

				# 4. Niebla / vapor gélido flotando en el área
				var fog_particles = GPUParticles3D.new()
				fog_particles.amount = 25
				fog_particles.lifetime = 1.2
				fog_particles.position.y = 0.15
				fog_particles.draw_pass_1 = _is_fog_mesh

				var fog_pm = _is_fog_ppm_template.duplicate()
				fog_pm.emission_box_extents = Vector3(r3d * 0.85, 0.05, r3d * 0.85)
				fog_particles.process_material = fog_pm
				storm.add_child(fog_particles)
				fog_particles.emitting = true

				# Entrada animada con corrección isométrica Z
				storm.scale = Vector3.ZERO
				var entry_tw = create_tween().set_parallel(true)
				entry_tw.tween_property(storm, "scale", Vector3(1.0, 1.0, correction_z), 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

		elif action == "ice_storm_expire":
			if active_areas.has("icestorm_" + enemy_id):
				var storm = active_areas["icestorm_" + enemy_id]
				if is_instance_valid(storm):
					storm.queue_free()
				active_areas.erase("icestorm_" + enemy_id)
			var c_map_exp = get_tree().get_first_node_in_group("map")
			if is_instance_valid(c_map_exp) and "sub_viewport" in c_map_exp and is_instance_valid(c_map_exp.sub_viewport):
				var old_charge = c_map_exp.sub_viewport.get_node_or_null("IceStormCharging_" + enemy_id)
				if is_instance_valid(old_charge): old_charge.queue_free()
				var old_storm = c_map_exp.sub_viewport.get_node_or_null("IceStorm_" + enemy_id)
				if is_instance_valid(old_storm): old_storm.queue_free()

		elif action == "worm_volley":
			var worms = data.get("worms", [])
			if not worms is Array or worms.size() == 0:
				return
			var worm_script = load("res://VFX/scripts/visuals/WormVisual.gd")
			if not worm_script:
				return
			for w in worms:
				var worm_node = Node2D.new()
				worm_node.set_script(worm_script)
				worm_node.name = "Worm_" + enemy_id + "_" + str(w.get("id", randi()))
				worm_node.z_index = 6
				worm_node.set_as_top_level(true)
				if is_instance_valid(world) and is_instance_valid(world.entities_node):
					world.entities_node.add_child(worm_node)
				else:
					add_child(worm_node)
				if worm_node.has_method("setup"):
					worm_node.setup(w, current_map, en)

		elif action == "melee_charging" or action == "melee_slash":
			var melee_script = load("res://VFX/scripts/visuals/MeleeSlashVisual.gd")
			if melee_script:
				var melee_node := Node2D.new()
				melee_node.set_script(melee_script)
				melee_node.name = "MeleeSlash_" + enemy_id + "_" + str(data.get("mId","")) + "_" + action
				melee_node.z_index = 7
				melee_node.set_as_top_level(true)
				if is_instance_valid(world) and is_instance_valid(world.entities_node):
					world.entities_node.add_child(melee_node)
				else:
					add_child(melee_node)
				if melee_node.has_method("setup"):
					melee_node.setup(data, current_map, en)

		elif action == "wind_charging":
			var wall_id := str(data.get("wallId", enemy_id))
			if active_wind_walls.has(wall_id) and is_instance_valid(active_wind_walls[wall_id]):
				active_wind_walls[wall_id].queue_free()
				active_wind_walls.erase(wall_id)

			var wall_script = load("res://VFX/scripts/visuals/WindWallVisual.gd")
			if not wall_script:
				return
			var charge_data = data.duplicate()
			charge_data["mode"] = "charge"
			var wall_node := Node2D.new()
			wall_node.set_script(wall_script)
			wall_node.name = "WindWall_" + enemy_id + "_" + wall_id
			wall_node.z_index = 6
			wall_node.set_as_top_level(true)
			if is_instance_valid(world) and is_instance_valid(world.entities_node):
				world.entities_node.add_child(wall_node)
			else:
				add_child(wall_node)
			if wall_node.has_method("setup"):
				wall_node.setup(charge_data, current_map, en)
			active_wind_walls[wall_id] = wall_node

		elif action == "wind_fire":
			var wall_id := str(data.get("wallId", enemy_id))
			if active_wind_walls.has(wall_id) and is_instance_valid(active_wind_walls[wall_id]):
				active_wind_walls[wall_id].launch()
				active_wind_walls.erase(wall_id)
				return
			# Fallback: si no había pared en carga (evento perdido), se crea ya en movimiento
			var wall_script = load("res://VFX/scripts/visuals/WindWallVisual.gd")
			if not wall_script:
				return
			var wall_node := Node2D.new()
			wall_node.set_script(wall_script)
			wall_node.name = "WindWall_" + enemy_id + "_" + wall_id
			wall_node.z_index = 6
			wall_node.set_as_top_level(true)
			if is_instance_valid(world) and is_instance_valid(world.entities_node):
				world.entities_node.add_child(wall_node)
			else:
				add_child(wall_node)
			if wall_node.has_method("setup"):
				wall_node.setup(data, current_map, en)

		elif action == "mech_interrupt":
			# v400.600: El enemigo se hundió y canceló sus canalizaciones en curso.
			# Limpiar todos los indicadores/casts de carga de este enemigo de una vez.
			if is_instance_valid(en):
				en.set_meta("is_locked", false)
				for child in en.get_children():
					if child.has_meta("is_laser_indicator"):
						en.remove_child(child)
						child.queue_free()
				if is_instance_valid(en.get("world_root_3d")):
					for n in ["Cone3D_" + enemy_id, "Circle3D_" + enemy_id]:
						var tgt = en.world_root_3d.get_node_or_null(n)
						if is_instance_valid(tgt):
							_safe_free_node(tgt)

			var current_map_interrupt = get_tree().get_first_node_in_group("map")
			var interrupt_3d = is_instance_valid(current_map_interrupt) and current_map_interrupt.get("sub_viewport") != null and is_instance_valid(en.get("world_root_3d"))
			if interrupt_3d:
				for n in ["LaserIndicator3D_" + enemy_id, "IceStormCharging_" + enemy_id]:
					var old_vp_node = current_map_interrupt.sub_viewport.get_node_or_null(n)
					if is_instance_valid(old_vp_node):
						_safe_free_node(old_vp_node)

			if active_laser_tracking.has(enemy_id):
				var lt_data = active_laser_tracking[enemy_id]
				var lt_3d = lt_data.get("indicator_3d")
				if is_instance_valid(lt_3d): _safe_free_node(lt_3d)
				active_laser_tracking.erase(enemy_id)

			var containers := [en]
			if is_instance_valid(world) and is_instance_valid(world.entities_node):
				containers.append(world.entities_node)
			for ind_name in ["ConeIndicator_" + enemy_id, "CircleIndicator_" + enemy_id]:
				for container in containers:
					if not is_instance_valid(container):
						continue
					var ind = container.get_node_or_null(ind_name)
					if is_instance_valid(ind):
						ind.queue_free()
				active_areas.erase(ind_name)

			# Limpiar paredes de viento en fase de carga de este enemigo
			var wind_keys_to_free := []
			for wkey in active_wind_walls.keys():
				if str(wkey).begins_with(str(enemy_id)):
					wind_keys_to_free.append(wkey)
			for wkey in wind_keys_to_free:
				if is_instance_valid(active_wind_walls[wkey]):
					active_wind_walls[wkey].queue_free()
				active_wind_walls.erase(wkey)

		elif action == "burrow_dive":
			# v400.60: Zambullida Telúrica - el enemigo se hunde, empieza la grieta
			var burrow_id: String = "burrow_" + enemy_id
			if active_areas.has(burrow_id) and is_instance_valid(active_areas[burrow_id]):
				active_areas[burrow_id].queue_free()
				active_areas.erase(burrow_id)

			var dive_s := float(data.get("duration", 1000.0)) / 1000.0
			if en.has_method("play_burrow_dive"):
				en.play_burrow_dive(dive_s)

			var burrow_script = load("res://VFX/scripts/visuals/BurrowVisual.gd")
			if not burrow_script:
				return
			var dive_data = data.duplicate()
			var burrow_node := Node2D.new()
			burrow_node.set_script(burrow_script)
			burrow_node.name = "Burrow_" + enemy_id
			burrow_node.z_index = 6
			burrow_node.set_as_top_level(true)
			burrow_node.global_position = en.global_position
			if is_instance_valid(world) and is_instance_valid(world.entities_node):
				world.entities_node.add_child(burrow_node)
			else:
				add_child(burrow_node)
			if burrow_node.has_method("setup"):
				burrow_node.setup(dive_data, current_map, en)
			active_areas[burrow_id] = burrow_node

		elif action == "burrow_travel":
			# El enemigo ya viaja oculto; la grieta avanza hacia el target
			var burrow_id: String = "burrow_" + enemy_id
			if active_areas.has(burrow_id) and is_instance_valid(active_areas[burrow_id]):
				if active_areas[burrow_id].has_method("launch_travel"):
					active_areas[burrow_id].launch_travel(data)

		elif action == "burrow_warn":
			# Círculo de aviso en el piso: el enemigo sigue oculto bajo tierra
			var burrow_id: String = "burrow_" + enemy_id
			if active_areas.has(burrow_id) and is_instance_valid(active_areas[burrow_id]):
				if active_areas[burrow_id].has_method("warn_now"):
					active_areas[burrow_id].warn_now(data)
			else:
				# Fallback: crear el visual para mostrar el aviso aunque falte el dive
				var burrow_script = load("res://VFX/scripts/visuals/BurrowVisual.gd")
				if not burrow_script:
					return
				var burrow_node := Node2D.new()
				burrow_node.set_script(burrow_script)
				burrow_node.name = "Burrow_" + enemy_id
				burrow_node.z_index = 6
				burrow_node.set_as_top_level(true)
				burrow_node.global_position = en.global_position
				if is_instance_valid(world) and is_instance_valid(world.entities_node):
					world.entities_node.add_child(burrow_node)
				else:
					add_child(burrow_node)
				if burrow_node.has_method("setup"):
					burrow_node.setup(data, current_map, en)
				if burrow_node.has_method("warn_now"):
					burrow_node.warn_now(data)
				active_areas[burrow_id] = burrow_node

		elif action == "burrow_emerge":
			# Rompimiento del suelo + círculo de daño
			if en.has_method("play_burrow_emerge"):
				en.play_burrow_emerge()
			var burrow_id: String = "burrow_" + enemy_id
			if active_areas.has(burrow_id) and is_instance_valid(active_areas[burrow_id]):
				if active_areas[burrow_id].has_method("burst_now"):
					active_areas[burrow_id].burst_now(data)
			else:
				# Fallback: evento perdido, crear zona directamente
				var burrow_script = load("res://VFX/scripts/visuals/BurrowVisual.gd")
				if not burrow_script:
					return
				var burrow_node := Node2D.new()
				burrow_node.set_script(burrow_script)
				burrow_node.name = "Burrow_" + enemy_id
				burrow_node.z_index = 6
				burrow_node.set_as_top_level(true)
				burrow_node.global_position = en.global_position
				if is_instance_valid(world) and is_instance_valid(world.entities_node):
					world.entities_node.add_child(burrow_node)
				else:
					add_child(burrow_node)
				if burrow_node.has_method("setup"):
					burrow_node.setup(data, current_map, en)
				if burrow_node.has_method("burst_now"):
					burrow_node.burst_now(data)
				active_areas[burrow_id] = burrow_node

		elif action == "burrow_zone_end":
			var burrow_id: String = "burrow_" + enemy_id
			if active_areas.has(burrow_id) and is_instance_valid(active_areas[burrow_id]):
				active_areas[burrow_id].end_zone()
				active_areas[burrow_id].queue_free()
				active_areas.erase(burrow_id)

# ==============================================================================
# BOSS MECHANICS (Delegadas en BossActionHandler)
# ==============================================================================
func _handle_shield_steal_action(data: Dictionary):
	if boss_action_handler: boss_action_handler.handle_shield_steal_action(data)

func _handle_life_steal_action(data: Dictionary):
	if boss_action_handler: boss_action_handler.handle_life_steal_action(data)

func _handle_sleep_action(data: Dictionary):
	if boss_action_handler: boss_action_handler.handle_sleep_action(data)

func _handle_death_mark_action(data: Dictionary):
	if boss_action_handler: boss_action_handler.handle_death_mark_action(data)

func _get_attack_type(_enemy_id: String) -> String:
	return "dodgeable"

func _handle_ascension_action(data: Dictionary):
	if boss_action_handler: boss_action_handler.handle_ascension_action(data)

func _ascension_land_enemy(enemy_id: String, dest: Vector2):
	if boss_action_handler: boss_action_handler.ascension_land_enemy(enemy_id, dest)

func _ascension_clear_jump(enemy_id: String):
	if boss_action_handler: boss_action_handler.ascension_clear_jump(enemy_id)

func _ascension_reset_all_offsets():
	if boss_action_handler: boss_action_handler.ascension_reset_all_offsets()

func _handle_meteor_action(data: Dictionary):
	if boss_action_handler: boss_action_handler.handle_meteor_action(data)

func _handle_meteor_zone_action(data: Dictionary) -> void:
	if boss_action_handler: boss_action_handler.handle_meteor_zone_action(data)

func _handle_fireball_action(data: Dictionary) -> void:
	var action := str(data.get("action", ""))
	var enemy_id := str(data.get("id", ""))
	var m_id := str(data.get("mId", ""))
	var key := enemy_id + "_" + m_id
	var map_node = get_tree().get_first_node_in_group("map")
	var enemy_node = enemies.get(enemy_id) if enemies.has(enemy_id) else null
	if enemy_node != null and not is_instance_valid(enemy_node):
		enemy_node = null

	if action == "fireball_expire":
		if active_fireballs.has(key):
			var fb = active_fireballs[key]
			active_fireballs.erase(key)
			if is_instance_valid(fb) and fb.has_method("finish"):
				fb.finish()
		return

	if action == "fireball_charge":
		var charge_key := "charge_" + key
		if active_fireballs.has(charge_key):
			var old_charge = active_fireballs[charge_key]
			active_fireballs.erase(charge_key)
			if is_instance_valid(old_charge):
				old_charge.queue_free()
		var charge_node := _create_fireball_node("FireballCharge_" + key)
		if charge_node == null:
			return
		if charge_node.has_method("setup_charge"):
			charge_node.setup_charge(data, map_node, enemy_node)
		active_fireballs[charge_key] = charge_node
		return

	if action == "fireball_spawn":
		# Limpieza del telegrafiado y de una bola previa (evento perdido / re-spawn)
		var charge_key := "charge_" + key
		if active_fireballs.has(charge_key):
			var old_charge = active_fireballs[charge_key]
			active_fireballs.erase(charge_key)
			if is_instance_valid(old_charge):
				old_charge.queue_free()
		if active_fireballs.has(key):
			var old_fb = active_fireballs[key]
			active_fireballs.erase(key)
			if is_instance_valid(old_fb):
				old_fb.queue_free()
		var fb_node := _create_fireball_node("FireballSun_" + key)
		if fb_node == null:
			return
		if fb_node.has_method("setup"):
			fb_node.setup(data, map_node, enemy_node)
		active_fireballs[key] = fb_node
		return

	if action == "fireball_move":
		if active_fireballs.has(key):
			var fb = active_fireballs[key]
			if is_instance_valid(fb) and fb.has_method("set_target"):
				fb.set_target(Vector2(float(data.get("x", 0.0)), float(data.get("y", 0.0))))
		return

func _create_fireball_node(node_name: String) -> Node2D:
	var fb_script = load("res://VFX/scripts/visuals/FireballSunVisual.gd")
	if not fb_script:
		return null
	var node := Node2D.new()
	node.set_script(fb_script)
	node.name = node_name
	node.z_index = 6
	node.set_as_top_level(true)
	if is_instance_valid(world) and is_instance_valid(world.entities_node):
		world.entities_node.add_child(node)
	else:
		add_child(node)
	return node


# --- Spawn safety: evita que enemigos aparezcan dentro de colliders 2D (muro/estructura) ---
# No toca colliders: solo valida el punto y lo desplaza a un lugar libre cercano si está bloqueado.
func _is_spawn_blocked_physics(pos: Vector2) -> bool:
	var map_node = get_tree().get_first_node_in_group("map")
	if not is_instance_valid(map_node):
		return false
	# DirectSpaceState con máscara 2 = paredes/estructuras (BaseMap.gd collision_layer 2)
	var space = map_node.get_world_2d().direct_space_state
	if space == null:
		return false
	var params = PhysicsPointQueryParameters2D.new()
	params.position = pos
	params.collision_mask = 2
	params.collide_with_bodies = true
	params.collide_with_areas = false
	var res = space.intersect_point(params, 1)
	return res.size() > 0

func _is_spawn_blocked_terrain(pos: Vector2) -> bool:
	var map_node = get_tree().get_first_node_in_group("map")
	if not is_instance_valid(map_node) or not map_node.has_method("get_terrain_height_at_pos"):
		return false
	var th = 0.8
	if "terrain_collision_height_threshold" in map_node and map_node.terrain_collision_height_threshold > 0.0:
		th = float(map_node.terrain_collision_height_threshold)
	elif "max_ship_terrain_height" in map_node and map_node.max_ship_terrain_height > 0.0:
		th = float(map_node.max_ship_terrain_height)
	elif "terrain_height_threshold" in map_node and map_node.terrain_height_threshold > 0.0:
		th = float(map_node.terrain_height_threshold)
	if GameConstants and "GAME_CONFIG" in GameConstants and GameConstants.GAME_CONFIG is Dictionary:
		if GameConstants.GAME_CONFIG.has("terrainHeightThreshold"):
			th = float(GameConstants.GAME_CONFIG.terrainHeightThreshold)
		elif GameConstants.GAME_CONFIG.has("maxTerrainHeight"):
			th = float(GameConstants.GAME_CONFIG.maxTerrainHeight)
	return map_node.get_terrain_height_at_pos(pos) >= th

func _find_safe_spawn_near(blocked_pos: Vector2, search_radius: float = 260.0) -> Vector2:
	# Búsqueda en anillos + muestreo aleatorio alrededor de blocked_pos usando física real y altura de terreno.
	# Devuelve Vector2.INF si no se encuentra punto libre.
	var rings = [0.25, 0.5, 0.85, 1.0]
	for ring_frac in rings:
		var r = search_radius * ring_frac
		for i in range(16):
			var ang = (float(i) / 16.0) * TAU + ring_frac * 0.71
			var candidate = blocked_pos + Vector2(cos(ang), sin(ang)) * r
			if not _is_spawn_blocked_physics(candidate) and not _is_spawn_blocked_terrain(candidate):
				return candidate
	for i in range(24):
		var ang = randf() * TAU
		var rr = sqrt(randf()) * search_radius
		var candidate = blocked_pos + Vector2(cos(ang), sin(ang)) * rr
		if not _is_spawn_blocked_physics(candidate) and not _is_spawn_blocked_terrain(candidate):
			return candidate
	return Vector2.INF

func _on_enemy_updated(data):
	if typeof(data) != TYPE_DICTIONARY or not data.has("id"): return
	var id = str(data.id)
	
	if remote_players.has(id): return

	# El totem verdadero del Oráculo se registra como target curable, no como enemigo visual.
	if bool(data.get("isHealerTotem", false)):
		print("[HealerTotemTarget] creando target id=", id, " pos=", data.get("x", 0), data.get("y", 0))
		if not healer_totem_targets.has(id):
			var target_script = load("res://scripts/entities/HealerTotemTarget.gd")
			var t = target_script.new()
			t.entity_id = id
			healer_totem_targets[id] = t
			if is_instance_valid(world) and is_instance_valid(world.entities_node):
				world.entities_node.add_child(t)
			else:
				add_child(t)
		var tref = healer_totem_targets[id]
		if is_instance_valid(tref):
			tref.global_position = Vector2(float(data.get("x", tref.global_position.x)), float(data.get("y", tref.global_position.y)))
			tref.current_hp = float(data.get("hp", tref.current_hp))
			tref.max_hp = float(data.get("maxHp", tref.max_hp))
			tref.heal_radius = float(data.get("healRadius", tref.heal_radius))
			tref.zone = int(data.get("zone", tref.zone))
			tref.visible = true
		return
	
	if is_instance_valid(world) and is_instance_valid(world.local_player):
		var enemy_zone = _parse_zone_to_int(data.get("zone", -1))
		var my_zone = _parse_zone_to_int(world.local_player.current_zone)
		
		if enemy_zone != my_zone:
			if enemies.has(id):
				var old_en = enemies[id]
				if is_instance_valid(old_en): 
					old_en.deactivate_for_pooling()
				enemies.erase(id)
			return

	var is_new = false
	if not enemies.has(id):
		var en = _get_enemy_from_pool()
		en.entity_id = id
		if not en.is_in_group("enemies"): en.add_to_group("enemies")
		enemies[id] = en
		is_new = true
	var eref = enemies[id]
	if is_instance_valid(eref):
		var new_pos = Vector2(data.get("x", eref.global_position.x), data.get("y", eref.global_position.y) if data.has("y") else eref.global_position.y)
		var new_rot = data.get("rotation", eref.rotation)
		# Safety client-side: si es spawn nuevo y el punto cae DENTRO de un collider 2D o en montaña Terrain3D, recolocar visualmente
		# (el servidor ya hace rejection sampling; esto es red de seguridad para desfases de config o mapas custom sin cache)
		if is_new and (_is_spawn_blocked_physics(new_pos) or _is_spawn_blocked_terrain(new_pos)):
			var safe = _find_safe_spawn_near(new_pos, 280.0)
			if safe != Vector2.INF:
				new_pos = safe
				print("[EntityManager] Spawn bloqueado o en montaña corregido cliente: ", id, " -> ", safe)
			else:
				print("[EntityManager] Spawn bloqueado sin alternativa libre: ", id, " @ ", new_pos)
		eref.target_position = new_pos
		eref.target_rotation = new_rot
		if is_new:
			eref.global_position = new_pos
			eref.rotation = new_rot
			if eref.has_method("_update_3d_root_sync"):
				eref._update_3d_root_sync()
		var enemy_zone = _parse_zone_to_int(data.get("zone", -1))
		if enemy_zone != -1:
			eref.set_meta("zone", enemy_zone)
		if is_new and not data.has("name") and not data.has("username") and GameConstants and "ENEMY_MODELS" in GameConstants:
			var raw_t = str(data.get("type", eref.entity_type))
			var fallback_cfg = GameConstants.ENEMY_MODELS.get(raw_t, {})
			if fallback_cfg.has("name"):
				data["name"] = fallback_cfg["name"]
		var sync_d = data.duplicate()
		sync_d["_from_movement"] = true
		if is_new:
			sync_d["suppressDamagePopup"] = true
			sync_d["suppressHealPopup"] = true
			sync_d["suppressShieldPopup"] = true
		eref.update_stats(sync_d)
		if is_new and eref.has_method("_update_3d_root_sync"):
			eref._update_3d_root_sync()
		if is_in_strange_dimension:
			eref.visible = false
			if is_instance_valid(eref.world_root_3d):
				eref.world_root_3d.visible = false
			if is_instance_valid(eref.get("_ui_wrapper")):
				eref._ui_wrapper.visible = false
		elif not eref.is_burrowed and not eref.is_dead and eref.current_hp > 0:
			eref.visible = true; eref.show()
	else:
		enemies.erase(id)

func _on_player_disconnected(id):
	var sid = str(id)
	if remote_players.has(sid):
		# v301.6: Limpiar resto de naufragio del piloto desconectado
		if remote_players[sid].has_method("_clear_wreckage_marker"):
			remote_players[sid]._clear_wreckage_marker()
		remote_players[sid].queue_free()
		remote_players.erase(sid)

func _on_aoi_entities_exited(data: Dictionary):
	if typeof(data) != TYPE_DICTIONARY: return
	
	# 1. Purgar enemigos que salieron del AOI hacia el pool
	var exited_enemies = data.get("enemies", [])
	if typeof(exited_enemies) == TYPE_ARRAY:
		for eid in exited_enemies:
			var sid = str(eid)
			if enemies.has(sid):
				var en = enemies[sid]
				if is_instance_valid(en):
					var indicator = en.get_node_or_null("ConeIndicator_" + sid)
					if is_instance_valid(indicator): indicator.queue_free()
					en.deactivate_for_pooling()
				enemies.erase(sid)
				
	# 2. Purgar jugadores remotos que salieron del AOI
	var exited_players = data.get("players", [])
	if typeof(exited_players) == TYPE_ARRAY:
		for pid in exited_players:
			var sid = str(pid)
			if remote_players.has(sid):
				var rp = remote_players[sid]
				if is_instance_valid(rp):
					if rp.has_method("_clear_wreckage_marker"):
						rp._clear_wreckage_marker()
					rp.queue_free()
				remote_players.erase(sid)

func clear_remote_players():
	for id in remote_players:
		if is_instance_valid(remote_players[id]): remote_players[id].queue_free()
	remote_players.clear()
	for id in enemies:
		if is_instance_valid(enemies[id]): 
			enemies[id].deactivate_for_pooling()
	enemies.clear()

	for id in healer_totem_targets.keys():
		if is_instance_valid(healer_totem_targets[id]):
			healer_totem_targets[id].queue_free()
	healer_totem_targets.clear()
	for en in enemy_pool:
		if is_instance_valid(en):
			en.deactivate_for_pooling()
	for id in loot_drops.keys():
		var drop = loot_drops[id]
		if is_instance_valid(drop): drop.queue_free()
	loot_drops.clear()
	for id in resource_nodes.keys():
		var rn = resource_nodes[id]
		if is_instance_valid(rn): rn.queue_free()
	resource_nodes.clear()
	_pending_resource_nodes.clear()
	
	# v301.6: Limpiar todos los restos de naufragios del sector
	if is_instance_valid(world) and is_instance_valid(world.get("entities_node")):
		for child in world.entities_node.get_children():
			if child.name.begins_with("Wreckage_"):
				child.queue_free()
				
	print("[EntityManager] Universo y restos limpiados correctamente.")

func _on_remove_entity(id: String) -> void:
	var sid = str(id)
	if healer_totem_targets.has(sid):
		var t = healer_totem_targets[sid]
		if is_instance_valid(t):
			t.queue_free()
		healer_totem_targets.erase(sid)

func _on_enemy_dead(data: Dictionary):
	var id = str(data.get("id", ""))
	if id == "": return
	_clear_all_enemy_cast_visuals_for(id)
	var enemy = enemies.get(id)
	if is_instance_valid(enemy):
		var already_pooled: bool = enemy.get_meta("is_pooled", false)
		if not already_pooled:
			_recently_dead_enemy_pos[id] = {
				"pos": _get_entity_visual_position(enemy),
				"at": Time.get_ticks_msec()
			}
			if _recently_dead_enemy_pos.size() > 60:
				var now_d: int = Time.get_ticks_msec()
				for dk in _recently_dead_enemy_pos.keys():
					if (now_d - int(_recently_dead_enemy_pos[dk].get("at", 0))) > 2500:
						_recently_dead_enemy_pos.erase(dk)
		var indicator = enemy.get_node_or_null("ConeIndicator_" + id)
		if is_instance_valid(indicator):
			indicator.queue_free()
		if not already_pooled and not enemy.is_dead:
			enemy.die()
		if not enemy.get_meta("is_pooled", false):
			enemy.deactivate_for_pooling()
	if enemies.has(id): enemies.erase(id)

func _spawn_dead_enemy_damage_popup(world_pos: Vector2, data: Dictionary):
	if not is_instance_valid(world):
		return
	var dmg_val: int = roundi(float(data.get("damage", 0.0)))
	if dmg_val <= 0:
		return
	var host: Node = world.get("entities_node") if is_instance_valid(world.get("entities_node")) else world
	if not is_instance_valid(host):
		return
	var layer := host.get_node_or_null("WorldDamageTextLayer") as Node2D
	if not is_instance_valid(layer):
		layer = Node2D.new()
		layer.name = "WorldDamageTextLayer"
		layer.z_index = 250
		host.add_child(layer)
	var dt := _DAMAGE_TEXT_SCRIPT.acquire(_DAMAGE_TEXT_SCRIPT)
	dt.z_index = 100
	layer.add_child(dt)
	dt.position = layer.to_local(world_pos + Vector2(0.0, -14.0))
	var is_crit: bool = bool(data.get("isCrit", false))
	var txt: String = (str(dmg_val) + "!") if is_crit else str(dmg_val)
	var clr: Color = Color(1.0, 0.85, 0.25) if is_crit else Color.RED
	if dt.has_method("setup"):
		dt.setup(txt, clr, null, 0, false)
	if dt.has_method("configure_motion"):
		dt.configure_motion(Vector2(0.0, -105.0), 1.12 if is_crit else 1.0, 25 if is_crit else 22, 0.0, 0.94, 0.90, 1.28 if is_crit else 1.18)

func _on_enemy_damaged(data: Dictionary):
	var id = str(data.get("enemyId", data.get("id", "")))
	if id == "": return
	if not enemies.has(id):
		if _recently_dead_enemy_pos.has(id) and data.has("damage"):
			var entry: Dictionary = _recently_dead_enemy_pos[id]
			if (Time.get_ticks_msec() - int(entry.get("at", 0))) < 2500:
				_spawn_dead_enemy_damage_popup(entry.get("pos", Vector2.ZERO) as Vector2, data)
		return
	var en = enemies[id]
	if is_instance_valid(en):
		if en.has_method("update_stats"):
			en.update_stats(data)
		if en.has_method("reset_combat_timer"):
			en.reset_combat_timer()

func _on_enemy_healed(data: Dictionary):
	var id = str(data.get("id", ""))
	if id == "" or not enemies.has(id): return
	var en = enemies[id]
	if is_instance_valid(en):
		if en.has_method("update_stats"):
			en.update_stats(data)
		if float(data.get("amount", 0.0)) > 0.0 and en.has_method("_trigger_heal_flash"):
			en._trigger_heal_flash()

func _on_hook_pulled(data: Dictionary):
	var attacker_id = str(data.get("attackerId", ""))
	var victim_id = str(data.get("victimId", ""))
	
	var attacker_node = enemies.get(attacker_id)
	var victim_node = null
	
	if is_instance_valid(world) and is_instance_valid(world.local_player) and (str(world.local_player.entity_id) == victim_id or (NetworkManager and str(NetworkManager.my_socket_id) == victim_id)):
		victim_node = world.local_player
	elif remote_players.has(victim_id):
		victim_node = remote_players[victim_id]
	
	if is_instance_valid(attacker_node) and is_instance_valid(victim_node) and is_instance_valid(world) and is_instance_valid(world.entities_node):
		# Cancelar cualquier arrastre previo en la víctima si existiera
		if victim_node.has_meta("_active_pull_tween"):
			var old_tw = victim_node.get_meta("_active_pull_tween")
			if is_instance_valid(old_tw) and old_tw.is_valid():
				old_tw.kill()
			victim_node.remove_meta("_active_pull_tween")

		var chain = Line2D.new()
		chain.width = 4.0
		chain.default_color = Color(0.7, 0.7, 0.7, 0.8) 
		chain.z_index = 4
		world.entities_node.add_child(chain)
		
		var start_pos = _get_entity_visual_position(attacker_node)
		var end_pos = _get_entity_visual_position(victim_node)
		chain.points = PackedVector2Array([start_pos, end_pos])
		
		var tw = create_tween()
		tw.tween_property(chain, "modulate:a", 0.0, 0.5)
		tw.finished.connect(chain.queue_free)
		
		var target_pos: Vector2
		if data.has("targetX") and data.has("targetY"):
			target_pos = Vector2(float(data.targetX), float(data.targetY))
		else:
			var angle = (victim_node.global_position - attacker_node.global_position).angle()
			target_pos = attacker_node.global_position + Vector2.RIGHT.rotated(angle) * 110.0
		
		var pull_speed = float(data.get("pullSpeed", 1500.0))
		if pull_speed < 1200.0:
			pull_speed = 1500.0
		var dist = victim_node.global_position.distance_to(target_pos)
		var duration = clamp(dist / pull_speed, 0.05, 1.5)
		if data.has("duration"):
			duration = float(data.duration) / 1000.0
		
		# Si es el jugador local, cancelar navegación por click residual para evitar pelear con el arrastre
		if victim_node == world.local_player:
			victim_node.is_moving = false
			victim_node.autopilot_enabled = false
			victim_node.velocity = Vector2.ZERO
			victim_node.target_position = target_pos
		
		var tw_pull = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		victim_node.set_meta("_active_pull_tween", tw_pull)
		tw_pull.tween_property(victim_node, "global_position", target_pos, duration)
		tw_pull.finished.connect(func():
			if is_instance_valid(victim_node):
				if victim_node.has_meta("_active_pull_tween"):
					victim_node.remove_meta("_active_pull_tween")
				if victim_node == world.local_player:
					victim_node.global_position = target_pos
					victim_node.target_position = target_pos
					victim_node._force_move_sync()
		)

func _on_wind_push(data: Dictionary):
	var victim_id = str(data.get("victimId", ""))
	if victim_id == "": return
	
	var victim_node = null
	if is_instance_valid(world) and is_instance_valid(world.local_player) and world.local_player.entity_id == victim_id:
		victim_node = world.local_player
	elif remote_players.has(victim_id):
		victim_node = remote_players[victim_id]
	if not is_instance_valid(victim_node):
		return
	
	var dir := Vector2(float(data.get("dirX", 0.0)), float(data.get("dirY", 0.0)))
	if dir.length_squared() <= 0.0001:
		return
	dir = dir.normalized()
	var distance := float(data.get("distance", 250.0))
	var target_pos: Vector2 = victim_node.global_position + dir * distance
	
	var push_speed := 1600.0
	var duration: float = clamp(distance / push_speed, 0.15, 0.6)
	var tw = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(victim_node, "global_position", target_pos, duration)

# v901.2: Cálculo de fuerza de atracción gravitacional continua de Bolas de Fuego
func get_active_fireball_pull_vector(for_position: Vector2) -> Vector2:
	var total_pull := Vector2.ZERO
	for key in active_fireballs:
		var fb = active_fireballs[key]
		if not is_instance_valid(fb):
			continue
		# Acceso directo a propiedades del script (no usar get() — retorna null para props no exportadas)
		var fb_pull_enabled: bool = false
		var fb_pull_radius: float = 400.0
		var fb_pull_strength: float = 180.0
		var fb_ball_radius: float = 90.0
		if "pull_enabled" in fb:
			fb_pull_enabled = bool(fb.pull_enabled)
		if "pull_radius" in fb:
			fb_pull_radius = float(fb.pull_radius)
		if "pull_strength" in fb:
			fb_pull_strength = float(fb.pull_strength)
		if "_radius" in fb:
			fb_ball_radius = float(fb._radius)
		if not fb_pull_enabled or fb_pull_radius <= 0.0 or fb_pull_strength <= 0.0:
			continue
		var ball_pos: Vector2 = fb.global_position
		var diff := ball_pos - for_position
		var d := diff.length()
		# Solo atraer si está dentro del radio de atracción y fuera de la bola misma
		if d > (fb_ball_radius + 15.0) and d <= fb_pull_radius:
			# La fuerza es en px/seg (coherente con CharacterBody2D.velocity)
			# Intensidad aumenta cuanto más cerca está del centro (proximidad lineal)
			var proximity_factor: float = 1.0 - clamp((d - fb_ball_radius) / (fb_pull_radius - fb_ball_radius), 0.0, 1.0)
			total_pull += diff.normalized() * fb_pull_strength * (1.0 + proximity_factor)
	return total_pull

func _on_fireball_pull(_data: Dictionary) -> void:
	pass

func route_chat_bubble(data: Dictionary):
	var sid = str(data.get("senderId", ""))
	var txt = str(data.get("msg", data.get("text", "")))
	
	var target = null
	if is_instance_valid(world) and is_instance_valid(world.local_player) and (sid == world.local_player.entity_id or data.get("sender") == world.local_player.username):
		target = world.local_player
	else:
		for pid in remote_players:
			var p = remote_players[pid]
			if is_instance_valid(p) and (p.entity_id == sid or data.get("sender") == p.username):
				target = p; break
				
	if target: target.show_bubble(txt)

func _on_spawn_area(data: Dictionary):
	var type = data.get("type", "SMOKE")
	var id = data.get("id", "")
	if type == "SMOKE":
		_spawn_smoke_cloud(id, Vector2(data.x, data.y), data.radius, data)
	elif type == "ICE":
		_spawn_ice_trail(id, Vector2(data.x, data.y), data.radius, data)
	elif type == "VORTEX_HAZARD":
		_spawn_vortex_vfx(id, Vector2(data.x, data.y), data.radius, data)
	elif type == "HEAL_ZONE":
		if data.get("skillName", "") == "REGENERACIÓN ALFA":
			_spawn_alpha_regen_vfx(id, Vector2(data.x, data.y), data.radius, data)
		else:
			_spawn_heal_zone_vfx(id, Vector2(data.x, data.y), data.radius, data)
	elif type == "RESURRECCIÓN":
		_spawn_resurreccion_vfx(id, Vector2(data.x, data.y), data.radius, data)
	elif type == "VITAL_LINK":
		_spawn_vital_link_vfx(id, data)
	elif type == "WIND_BARRIER":
		_spawn_wind_barrier_vfx(id, Vector2(data.x, data.y), data.radius, data)
	elif type == "HEAL_BEACON":
		_spawn_heal_beacon_vfx(id, Vector2(data.x, data.y), data.radius, data)

func _spawn_heal_zone_vfx(id, pos, radius, data = {}):
	if active_areas.has(id): return
	
	var container = Node2D.new()
	container.name = id
	if is_instance_valid(world) and is_instance_valid(world.entities_node):
		world.entities_node.add_child(container)
	active_areas[id] = container
	var proj_pos = _get_projected_position(pos)
	container.global_position = proj_pos
	container.set_meta("logical_position", pos)
	container.set_meta("type", "heal_zone")
	
	var owner_id = str(data.get("ownerId", ""))
	var start_pos = proj_pos
	var emisor_node = null
	
	if is_instance_valid(world) and is_instance_valid(world.local_player) and world.local_player.entity_id == owner_id:
		emisor_node = world.local_player
	elif remote_players.has(owner_id):
		emisor_node = remote_players[owner_id]
		
	if is_instance_valid(emisor_node):
		start_pos = _get_entity_visual_position(emisor_node)

	# 1. Anillo/Círculo base verde translúcido
	var poly = Polygon2D.new()
	var pts = []
	for i in range(33):
		var ang = (i / 32.0) * TAU
		pts.append(Vector2(cos(ang), sin(ang)) * radius)
	
	poly.polygon = PackedVector2Array(pts)
	poly.color = Color(0.0, 0.4, 0.1, 0.12)
	poly.name = "RangeVisual"
	
	var line = Line2D.new()
	line.points = poly.polygon
	line.width = 2.0
	line.default_color = Color(0.0, 1.0, 0.3, 0.45)
	
	container.add_child(poly)
	container.add_child(line)

	# 2. Partículas hermosas de curación verdes
	var particles = CPUParticles2D.new()
	particles.emitting = false
	particles.amount = 15
	particles.lifetime = 1.8
	particles.one_shot = false
	particles.explosiveness = 0.0
	particles.z_index = 5
	
	particles.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	particles.emission_sphere_radius = float(radius) * 0.7
	
	particles.direction = Vector2(0, -1)
	particles.spread = 45.0
	particles.initial_velocity_min = 15.0
	particles.initial_velocity_max = 35.0
	particles.gravity = Vector2.ZERO
	particles.damping_min = 2.0
	particles.damping_max = 5.0
	
	particles.scale_amount_min = 3.0
	particles.scale_amount_max = 6.0
	
	var gradient = Gradient.new()
	gradient.set_color(0, Color(0.2, 1.0, 0.4, 0.9))
	gradient.add_point(0.5, Color(0.0, 0.8, 0.2, 0.6))
	gradient.set_color(1, Color(0.0, 0.5, 0.1, 0.0))
	particles.color_ramp = gradient
	
	particles.angle_min = 0.0
	particles.angle_max = 360.0
	particles.angular_velocity_min = -60.0
	particles.angular_velocity_max = 60.0
	
	container.add_child(particles)

	# 3. Icono / Esfera flotante y giratoria verde premium (3D Look)
	var item_sprite = Sprite2D.new()
	var item_tex = TEX_CURACION_TRANSP
	if not item_tex:
		item_tex = TEX_ESFERA_VERDE_1
	
	if item_tex:
		item_sprite.texture = item_tex
		var item_mat = CanvasItemMaterial.new()
		item_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		item_sprite.material = item_mat
		item_sprite.modulate = Color(0.2, 1.0, 0.4, 0.8)
		item_sprite.scale = Vector2(0.22, 0.22)
		item_sprite.z_index = 6
		container.add_child(item_sprite)

	# Si el emisor está lejos, simular el lanzamiento balístico (viaje del proyectil)
	if start_pos.distance_to(proj_pos) > 50.0:
		poly.visible = false
		line.visible = false
		item_sprite.visible = false
		particles.emitting = false
		
		# Crear el proyectil arrojable visual
		var proj = Sprite2D.new()
		proj.texture = item_tex
		var proj_mat = CanvasItemMaterial.new()
		proj_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		proj.material = proj_mat
		proj.modulate = Color(0.3, 1.0, 0.5, 0.95)
		proj.scale = Vector2(0.12, 0.12)
		proj.global_position = start_pos
		proj.z_index = 8
		if is_instance_valid(world) and is_instance_valid(world.entities_node):
			world.entities_node.add_child(proj)
			
		# Añadir estela al proyectil viajero
		var trail = CPUParticles2D.new()
		trail.amount = 10
		trail.lifetime = 0.3
		trail.gravity = Vector2.ZERO
		trail.scale_amount_min = 2.0
		trail.scale_amount_max = 4.0
		trail.color_ramp = gradient
		proj.add_child(trail)
		
		var travel_time = clamp(start_pos.distance_to(proj_pos) / 950.0, 0.2, 0.5)
		var tw = proj.create_tween().set_parallel(true)
		tw.tween_property(proj, "global_position", proj_pos, travel_time).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		
		# Simular arco alto 3D inflando la escala a la mitad del trayecto
		tw.tween_property(proj, "scale", Vector2(0.24, 0.24), travel_time / 2.0).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.chain().tween_property(proj, "scale", Vector2(0.12, 0.12), travel_time / 2.0).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		
		var container_ref: WeakRef = weakref(container)
		var poly_ref: WeakRef = weakref(poly)
		var line_ref: WeakRef = weakref(line)
		var sprite_ref: WeakRef = weakref(item_sprite)
		var particles_ref: WeakRef = weakref(particles)
		tw.finished.connect(func():
			if is_instance_valid(proj):
				proj.queue_free()
			var cont = container_ref.get_ref()
			if is_instance_valid(cont):
				var p_node = poly_ref.get_ref()
				if is_instance_valid(p_node): p_node.visible = true
				var l_node = line_ref.get_ref()
				if is_instance_valid(l_node): l_node.visible = true
				var s_node = sprite_ref.get_ref()
				if is_instance_valid(s_node): s_node.visible = true
				var pt_node = particles_ref.get_ref()
				if is_instance_valid(pt_node): pt_node.emitting = true
				
				# Destello de impacto verde brillante
				var flash = Sprite2D.new()
				flash.texture = item_tex
				var flash_mat = CanvasItemMaterial.new()
				flash_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
				flash.material = flash_mat
				flash.modulate = Color(0.4, 1.0, 0.6, 1.0)
				flash.scale = Vector2(0.05, 0.05)
				cont.add_child(flash)
				
				var tw_flash = flash.create_tween()
				tw_flash.tween_property(flash, "scale", Vector2(0.55, 0.55), 0.15).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
				tw_flash.parallel().tween_property(flash, "modulate:a", 0.0, 0.15)
				tw_flash.finished.connect(flash.queue_free)
				
				# Iniciar oscilación e rotación infinitas
				if is_instance_valid(s_node):
					var tw_float = cont.create_tween().set_loops()
					tw_float.tween_property(s_node, "position:y", -8.0, 0.8).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
					tw_float.tween_property(s_node, "position:y", 8.0, 0.8).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
					
					var tw_rot = cont.create_tween().set_loops()
					tw_rot.tween_property(s_node, "rotation_degrees", 360.0, 4.0)
		)
	else:
		particles.emitting = true
		var tw_float = container.create_tween().set_loops()
		tw_float.tween_property(item_sprite, "position:y", -8.0, 0.8).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		tw_float.tween_property(item_sprite, "position:y", 8.0, 0.8).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
		
		var tw_rot = container.create_tween().set_loops()
		tw_rot.tween_property(item_sprite, "rotation_degrees", 360.0, 4.0)

func _spawn_resurreccion_vfx(id, pos, radius, data = {}):
	if active_areas.has(id): return
	var current_map = get_tree().get_first_node_in_group("map")
	if not is_instance_valid(current_map) or not current_map.get("sub_viewport"):
		return
	var sub_vp = current_map.sub_viewport
	var s_factor = current_map.scale_factor if "scale_factor" in current_map else 0.02
	var correction_z = current_map.correction_z if "correction_z" in current_map else 1.41421356

	if _vfx_resurrection_beam_scene == null:
		_vfx_resurrection_beam_scene = load("res://VFX/scenes/VFX_Resurrection_Beam.tscn") as PackedScene
	var beam = VFXSystem.get_vfx_from_pool(_vfx_resurrection_beam_scene)
	if not is_instance_valid(beam):
		return

	var h_g: float = 0.0
	if is_instance_valid(current_map.get("terrain_node")):
		h_g = _sample_terrain_height(pos, current_map)

	beam.name = id
	beam.visible = true
	beam.scale = Vector3.ONE
	beam.position = Vector3(pos.x * s_factor, h_g + 0.05, pos.y * s_factor * correction_z)
	sub_vp.add_child(beam)
	active_areas[id] = beam

	var rad_px: float = maxf(float(data.get("radius", radius)), 60.0)
	if beam.has_method("set_radius_px"):
		beam.set_radius_px(rad_px, s_factor, correction_z)
	if beam.has_method("play_beam"):
		beam.play_beam()

	# Respaldo de limpieza automática por si no llegase removeArea del servidor
	var tw: Tween = beam.create_tween()
	tw.tween_interval(3.2)
	tw.tween_callback(func():
		if active_areas.has(id) and active_areas[id] == beam:
			active_areas.erase(id)
			if is_instance_valid(beam):
				if beam.has_meta("pool_scene_path"):
					VFXSystem.recycle_vfx_to_pool(beam)
				else:
					beam.queue_free()
	)

func _spawn_vortex_vfx(id, pos, radius, data):
	if active_areas.has(id): return
	
	var container = Node2D.new()
	container.name = id
	container.z_index = 5
	if is_instance_valid(world) and is_instance_valid(world.entities_node):
		world.entities_node.add_child(container)
	
	var proj_pos = _get_projected_position(pos)
	container.global_position = proj_pos
	active_areas[id] = container
	
	container.set_meta("radius", radius)
	container.set_meta("pull_force", data.get("pullForce", 8.0)) 
	container.set_meta("type", "vortex")
	container.set_meta("time", 0.0) 
	container.set_meta("logical_position", pos)
	
	var poly = Polygon2D.new()
	var pts = []
	for i in range(33):
		var ang = (i / 32.0) * TAU
		pts.append(Vector2(cos(ang), sin(ang)) * radius)
	
	poly.polygon = PackedVector2Array(pts)
	poly.color = Color(0.1, 0.0, 0.2, 0.6) 
	poly.name = "Visual"
	
	var line = Line2D.new()
	line.points = poly.polygon
	line.width = 3.0
	line.default_color = Color(0.8, 0.0, 1.0, 0.9)
	
	container.add_child(poly)
	container.add_child(line)

func _frost_speed_palette(speed: float) -> Dictionary:
	# El camino siempre es de hielo: la velocidad solo regula intensidad/propulsion.
	# A futuro se agrega un `scheme` (ej: "fire") y se tine desde aca sin tocar el VFX.
	var mist := Color(0.55, 0.82, 1.0)
	var core := Color(0.9, 0.97, 1.0)
	var ground := Color(0.5, 0.78, 1.0)
	var glint := Color(0.85, 0.96, 1.0)
	if speed > 450.0:
		return {
			"mist": mist,
			"core": core,
			"ground": ground,
			"glint": glint,
			"propulsion": true,
			"mist_vel": 55.0,
			"glint_amount": 16,
			"special": true
		}
	elif speed > 400.0:
		return {
			"mist": mist,
			"core": core,
			"ground": ground,
			"glint": glint,
			"propulsion": true,
			"mist_vel": 45.0,
			"glint_amount": 10,
			"special": false
		}
	elif speed > 350.0:
		return {
			"mist": mist,
			"core": core,
			"ground": ground,
			"glint": glint,
			"propulsion": true,
			"mist_vel": 35.0,
			"glint_amount": 8,
			"special": false
		}
	elif speed > 300.0:
		return {
			"mist": mist,
			"core": core,
			"ground": ground,
			"glint": glint,
			"propulsion": false,
			"mist_vel": 12.0,
			"glint_amount": 7,
			"special": false
		}
	else:
		return {
			"mist": mist,
			"core": core,
			"ground": ground,
			"glint": glint,
			"propulsion": false,
			"mist_vel": 10.0,
			"glint_amount": 6,
			"special": false
		}

func _ice_std_mat(albedo: Color, tex: Texture2D, additive: bool, unshaded: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if additive:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	else:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if tex != null:
		m.albedo_texture = tex
	m.albedo_color = albedo
	m.vertex_color_use_as_albedo = true
	return m

# Copo de nieve procedural (alfa real, forma circular de 6 puntas).
# Evita el cuadrado negro de la textura opaca en blend MIX y se genera solo 1 vez.
func _frost_flake_texture() -> Texture2D:
	if _frost_flake_tex != null:
		return _frost_flake_tex
	var n := 64
	var img := Image.create_empty(n, n, false, Image.FORMAT_RGBA8)
	var cc := float(n - 1) * 0.5
	var arm_step := TAU / 6.0
	var arm_w := arm_step * 0.24
	for py in range(n):
		for px in range(n):
			var dx := (float(px) - cc) / cc
			var dy := (float(py) - cc) / cc
			var rr := sqrt(dx * dx + dy * dy)
			var a := 0.0
			if rr < 1.0:
				var disc := pow(clampf(1.0 - rr * 1.7, 0.0, 1.0), 1.6)
				var arm := 0.0
				var arm_d := absf(fmod(atan2(dy, dx), arm_step))
				if arm_d < arm_w:
					arm = pow(1.0 - arm_d / arm_w, 2.0) * pow(clampf(1.0 - rr, 0.0, 1.0), 0.65)
				var hub := 0.0
				if rr < 0.22:
					hub = 1.0 - rr / 0.22
				a = maxf(maxf(disc, arm), hub * 0.95)
			img.set_pixel(px, py, Color(1.0, 1.0, 1.0, clampf(a, 0.0, 1.0)))
	img.generate_mipmaps()
	_frost_flake_tex = ImageTexture.create_from_image(img)
	return _frost_flake_tex

func _fade_ice_mats(node: Node, v: float) -> void:
	if not is_instance_valid(node):
		return
	if not node.has_meta("mats"):
		return
	for pair in node.get_meta("mats"):
		var m: StandardMaterial3D = pair[0]
		if is_instance_valid(m):
			var c := m.albedo_color
			c.a = float(pair[1]) * v
			m.albedo_color = c

func _spawn_ice_trail(id, pos, radius, data = {}):
	if active_areas.has(id):
		return
	var current_map = get_tree().get_first_node_in_group("map")
	if not is_instance_valid(current_map) or not current_map.get("sub_viewport"):
		return
	var sub_vp = current_map.sub_viewport
	var s_factor: float = current_map.scale_factor if "scale_factor" in current_map else 0.02
	var correction_z: float = current_map.correction_z if "correction_z" in current_map else 1.41421356

	var r := clampf(float(radius), 24.0, 180.0)
	var speed := float(data.get("speed", 0.0))
	var pal: Dictionary = _frost_speed_palette(speed)

	# Encadenar con el tramo anterior del mismo caster para un camino continuo
	var caster_id := str(data.get("ownerId", ""))
	var cur := Vector2(float(data.get("x", pos.x)), float(data.get("y", pos.y)))
	var has_prev := false
	var prev := cur
	var now_ms := Time.get_ticks_msec()
	if frost_last_pos.has(caster_id):
		var rec: Dictionary = frost_last_pos[caster_id]
		var age := now_ms - int(rec.get("t", 0))
		var old: Vector2 = rec.get("p", cur)
		var gap := old.distance_to(cur)
		if age < 1500 and gap > 2.0 and gap < r * 3.0:
			prev = old
			has_prev = true
	frost_last_pos[caster_id] = { "p": cur, "t": now_ms }
	_prune_frost_chains(now_ms)

	var mist_col: Color = pal["mist"]
	var core_col: Color = pal["core"]
	var ground_col: Color = pal["ground"]
	var glint_col: Color = pal["glint"]
	var propulsion := bool(pal["propulsion"])
	var mist_vel := float(pal["mist_vel"])
	var glint_amount := int(pal["glint_amount"])
	var special := bool(pal["special"])

	# Tramo en coordenadas de mundo, orientado segun el recorrido
	var a := prev if has_prev else cur
	var b := cur
	var mid2 := (a + b) * 0.5
	var dlog := b - a
	if dlog.length() < r * 0.3:
		var dx0 := float(data.get("dirX", 1.0))
		var dy0 := float(data.get("dirY", 0.0))
		var dd := Vector2(dx0, dy0)
		if dd.length_squared() < 0.01:
			dd = Vector2.RIGHT
		dd = dd.normalized()
		a = cur - dd * r * 0.3
		b = cur + dd * r * 0.3
		mid2 = cur
		dlog = b - a
	var half_w := r * s_factor * 0.55
	var wdir := Vector3(dlog.x * s_factor, 0.0, dlog.y * s_factor * correction_z)
	var wlen := maxf(wdir.length(), 0.2)
	wdir = wdir / wlen
	var half_len := wlen * 0.5 + half_w * 0.7

	var root := Node3D.new()
	root.name = id
	sub_vp.add_child(root)
	active_areas[id] = root
	root.position = Vector3(mid2.x * s_factor, 0.03, mid2.y * s_factor * correction_z)
	root.rotation.y = atan2(wdir.x, wdir.z)
	root.set_meta("type", "ice")
	var fade_mats: Array = []
	root.set_meta("mats", fade_mats)

	var rng := RandomNumberGenerator.new()
	rng.seed = hash(id)

	# Suelo de escarcha
	var disc := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.0
	cyl.bottom_radius = 1.0
	cyl.height = 0.03
	cyl.radial_segments = 24
	disc.mesh = cyl
	disc.scale = Vector3(half_w * 1.15, 1.0, half_len * 1.15)
	var disc_mat := _ice_std_mat(Color(ground_col.r, ground_col.g, ground_col.b, 0.5), SMOKE_TEXTURE, false, true)
	disc.material_override = disc_mat
	fade_mats.append([disc_mat, 0.5])
	root.add_child(disc)

	# Nucleo brillante al centro
	var core_disc := MeshInstance3D.new()
	var cyl2 := CylinderMesh.new()
	cyl2.top_radius = 1.0
	cyl2.bottom_radius = 1.0
	cyl2.height = 0.035
	cyl2.radial_segments = 24
	core_disc.mesh = cyl2
	core_disc.scale = Vector3(half_w * 0.55, 1.0, half_len * 0.55)
	core_disc.position.y = 0.006
	var core_a := 0.65 if special else 0.45
	var core_mat := _ice_std_mat(Color(core_col.r, core_col.g, core_col.b, core_a), SMOKE_TEXTURE, true, true)
	core_disc.material_override = core_mat
	fade_mats.append([core_mat, core_a])
	root.add_child(core_disc)

	# Banco de niebla fria: el volumen del camino
	var fog := GPUParticles3D.new()
	fog.amount = 10
	fog.lifetime = 2.4
	fog.preprocess = 1.6
	fog.randomness = 0.7
	fog.local_coords = true
	fog.position = Vector3(0, 0.55, 0)
	var fmesh := QuadMesh.new()
	fmesh.size = Vector2(2.0, 1.3)
	var fmat := _ice_std_mat(Color(1, 1, 1, 1), SMOKE_TEXTURE, false, false)
	fmat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	fmesh.material = fmat
	fog.draw_pass_1 = fmesh
	var fpm := ParticleProcessMaterial.new()
	fpm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	fpm.emission_box_extents = Vector3(half_w * 0.7, 0.3, half_len * 0.7)
	fpm.direction = Vector3(0, 1, 0)
	fpm.spread = 25.0
	fpm.initial_velocity_min = 0.15
	fpm.initial_velocity_max = 0.45
	fpm.gravity = Vector3.ZERO
	fpm.damping_min = 0.4
	fpm.damping_max = 0.9
	fpm.scale_min = 1.4
	fpm.scale_max = 2.4
	fpm.angle_min = -180.0
	fpm.angle_max = 180.0
	fpm.angular_velocity_min = -12.0
	fpm.angular_velocity_max = 12.0
	var fcurve := Curve.new()
	fcurve.add_point(Vector2(0.0, 0.6))
	fcurve.add_point(Vector2(0.3, 1.0))
	fcurve.add_point(Vector2(1.0, 1.3))
	var fctex := CurveTexture.new()
	fctex.curve = fcurve
	fpm.scale_curve = fctex
	var fgrad := Gradient.new()
	fgrad.set_color(0, Color(mist_col.r, mist_col.g, mist_col.b, 0.0))
	fgrad.add_point(0.25, Color(mist_col.r, mist_col.g, mist_col.b, 0.5))
	fgrad.add_point(0.7, Color(mist_col.r, mist_col.g, mist_col.b, 0.32))
	fgrad.set_color(1, Color(mist_col.r, mist_col.g, mist_col.b, 0.0))
	fpm.color_ramp = GradientTexture1D.new()
	fpm.color_ramp.gradient = fgrad
	fog.process_material = fpm
	root.add_child(fog)
	fog.emitting = true
	fade_mats.append([fmat, 1.0])

	# Nevada sobre el camino
	var snow := GPUParticles3D.new()
	snow.amount = 20
	snow.lifetime = 1.5
	snow.preprocess = 0.8
	snow.randomness = 0.8
	snow.local_coords = true
	snow.position = Vector3(0, 1.4, 0)
	var smesh := QuadMesh.new()
	smesh.size = Vector2(0.2, 0.2)
	var smat := _ice_std_mat(Color(1, 1, 1, 1), _frost_flake_texture(), false, true)
	smat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	smesh.material = smat
	snow.draw_pass_1 = smesh
	var spm := ParticleProcessMaterial.new()
	spm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	spm.emission_box_extents = Vector3(half_w, 0.4, half_len)
	spm.direction = Vector3(0, -1, 0)
	spm.spread = 14.0
	spm.initial_velocity_min = 0.8
	spm.initial_velocity_max = 1.5
	spm.gravity = Vector3(0, -0.6, 0)
	spm.damping_min = 0.2
	spm.damping_max = 0.6
	spm.scale_min = 0.7
	spm.scale_max = 1.4
	spm.angle_min = -180.0
	spm.angle_max = 180.0
	spm.angular_velocity_min = -70.0
	spm.angular_velocity_max = 70.0
	var sgrad := Gradient.new()
	sgrad.set_color(0, Color(core_col.r, core_col.g, core_col.b, 0.0))
	sgrad.add_point(0.2, Color(core_col.r, core_col.g, core_col.b, 0.95))
	sgrad.set_color(1, Color(mist_col.r, mist_col.g, mist_col.b, 0.0))
	spm.color_ramp = GradientTexture1D.new()
	spm.color_ramp.gradient = sgrad
	snow.process_material = spm
	root.add_child(snow)
	snow.emitting = true
	fade_mats.append([smat, 1.0])

	# Destellos frios
	var glint := GPUParticles3D.new()
	glint.amount = glint_amount
	glint.lifetime = 1.2
	glint.preprocess = 0.4
	glint.randomness = 0.9
	glint.local_coords = true
	glint.position = Vector3(0, 0.6, 0)
	var glmesh := QuadMesh.new()
	glmesh.size = Vector2(0.28, 0.28)
	var glmat := _ice_std_mat(Color(1, 1, 1, 1), FROST_GLOW_TEX, true, true)
	glmat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	glmesh.material = glmat
	glint.draw_pass_1 = glmesh
	var glpm := ParticleProcessMaterial.new()
	glpm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	glpm.emission_box_extents = Vector3(half_w * 0.8, 0.5, half_len * 0.8)
	glpm.direction = Vector3(0, 1, 0)
	glpm.spread = 180.0
	glpm.initial_velocity_min = 0.3
	glpm.initial_velocity_max = 0.9
	glpm.gravity = Vector3.ZERO
	glpm.damping_min = 0.5
	glpm.damping_max = 1.0
	glpm.scale_min = 0.6
	glpm.scale_max = 1.3
	var glgrad := Gradient.new()
	glgrad.set_color(0, Color(1.0, 1.0, 1.0, 0.0))
	glgrad.add_point(0.25, Color(glint_col.r, glint_col.g, glint_col.b, 0.9))
	glgrad.set_color(1, Color(glint_col.r, glint_col.g, glint_col.b, 0.0))
	glpm.color_ramp = GradientTexture1D.new()
	glpm.color_ramp.gradient = glgrad
	glint.process_material = glpm
	root.add_child(glint)
	glint.emitting = true
	fade_mats.append([glmat, 1.0])

	# Estelas de propulsion hacia atras (tiers naranja/rojo/dorado)
	if propulsion:
		var streak := GPUParticles3D.new()
		streak.amount = 14 if special else 10
		streak.lifetime = 0.7
		streak.randomness = 0.6
		streak.local_coords = true
		streak.position = Vector3(0, 0.5, -half_len * 0.8)
		var stmesh := QuadMesh.new()
		stmesh.size = Vector2(0.35, 0.35)
		var stmat := _ice_std_mat(Color(1, 1, 1, 1), FROST_STREAK_TEX, true, true)
		stmat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		stmesh.material = stmat
		streak.draw_pass_1 = stmesh
		var stpm := ParticleProcessMaterial.new()
		stpm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		stpm.emission_sphere_radius = 0.4
		stpm.direction = Vector3(0, 0.3, -1.0)
		stpm.spread = 16.0
		stpm.initial_velocity_min = mist_vel * s_factor
		stpm.initial_velocity_max = mist_vel * s_factor * 2.2
		stpm.gravity = Vector3.ZERO
		stpm.damping_min = 1.0
		stpm.damping_max = 2.0
		stpm.scale_min = 0.8
		stpm.scale_max = 1.6
		var stgrad := Gradient.new()
		stgrad.set_color(0, Color(core_col.r, core_col.g, core_col.b, 1.0))
		stgrad.add_point(0.5, Color(mist_col.r, mist_col.g, mist_col.b, 0.8))
		stgrad.set_color(1, Color(mist_col.r, mist_col.g, mist_col.b, 0.0))
		stpm.color_ramp = GradientTexture1D.new()
		stpm.color_ramp.gradient = stgrad
		streak.process_material = stpm
		root.add_child(streak)
		streak.emitting = true
		fade_mats.append([stmat, 1.0])

	# Estacas de hielo con volumen
	for ci in range(rng.randi_range(2, 3)):
		var spike := MeshInstance3D.new()
		var cone := CylinderMesh.new()
		cone.top_radius = 0.03
		cone.bottom_radius = 0.16
		cone.height = 1.0
		cone.radial_segments = 6
		spike.mesh = cone
		var sh := rng.randf_range(0.5, 1.1)
		spike.scale = Vector3.ZERO
		spike.position = Vector3(rng.randf_range(-half_w, half_w) * 0.7, 0.45 * sh, rng.randf_range(-half_len, half_len) * 0.7)
		spike.rotation = Vector3(rng.randf_range(-0.15, 0.15), rng.randf_range(0.0, TAU), rng.randf_range(-0.15, 0.15))
		var spike_mat := _ice_std_mat(Color(core_col.r, core_col.g, core_col.b, 0.92), null, false, true)
		spike.material_override = spike_mat
		fade_mats.append([spike_mat, 0.92])
		root.add_child(spike)
		var twc := root.create_tween()
		twc.tween_interval(0.05 + ci * 0.08)
		twc.tween_property(spike, "scale", Vector3(1.0, sh, 1.0), 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	# Pulso especial del tier dorado
	if special:
		var twg := root.create_tween().set_loops()
		twg.tween_property(root, "scale", Vector3.ONE * 1.05, 0.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		twg.tween_property(root, "scale", Vector3.ONE, 0.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

	# Entrada: la escarcha brota del piso
	root.scale = Vector3.ONE * 0.55
	var tw_in := root.create_tween()
	tw_in.tween_property(root, "scale", Vector3.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _prune_frost_chains(now_ms: int) -> void:
	var stale: Array = []
	for k in frost_last_pos.keys():
		var rec: Dictionary = frost_last_pos[k]
		if now_ms - int(rec.get("t", 0)) > 4000:
			stale.append(k)
	for k in stale:
		frost_last_pos.erase(k)

func _on_remove_area(data: Dictionary):
	var id = data.get("id", "")
	if active_areas.has(id):
		var area = active_areas[id]
		active_areas.erase(id)
		if is_instance_valid(area):
			if area is GPUParticles3D:
				area.emitting = false
				if area.has_meta("pool_scene_path"):
					var tw = area.create_tween()
					tw.tween_interval(area.lifetime)
					tw.tween_callback(func(): VFXSystem.recycle_vfx_to_pool(area))
				else:
					area.queue_free()
			elif area is Node3D and str(area.get_meta("type", "")) == "ice":
				for child in area.get_children():
					if child is GPUParticles3D:
						child.emitting = false
				var twm = area.create_tween()
				twm.tween_method(func(v: float): _fade_ice_mats(area, v), 1.0, 0.0, 1.0)
				twm.tween_callback(area.queue_free)
			elif area is Node3D and area.has_method("stop_and_fade"):
				area.stop_and_fade(1.0)
				var tw_sm: Tween = area.create_tween()
				tw_sm.tween_interval(1.35)
				if area.has_meta("pool_scene_path"):
					tw_sm.tween_callback(func():
						if is_instance_valid(area):
							VFXSystem.recycle_vfx_to_pool(area)
					)
				else:
					tw_sm.tween_callback(func():
						if is_instance_valid(area):
							area.queue_free()
					)
			elif area is Node3D:
				var particles = area.get_node_or_null("SmokeCloud") as GPUParticles3D
				if is_instance_valid(particles):
					particles.emitting = false
					var tw = area.create_tween().set_parallel(true)
					tw.tween_property(area, "scale", Vector3.ONE * 1.2, 1.8).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
					var timer = area.get_tree().create_timer(1.8)
					timer.timeout.connect(area.queue_free)
				else:
					var anim = area.get_node_or_null("AnimationPlayer")
					if anim and anim.has_animation("end_animation"):
						anim.play("end_animation")
						var tw = area.create_tween()
						tw.tween_interval(0.4)
						if area.has_meta("pool_scene_path"):
							tw.tween_callback(func():
								if is_instance_valid(area):
									VFXSystem.recycle_vfx_to_pool(area)
							)
						else:
							tw.tween_callback(func():
								if is_instance_valid(area):
									_recycle_children_recursive(area)
									area.queue_free()
							)
					else:
						var tw = area.create_tween().set_parallel(true)
						tw.tween_property(area, "scale", Vector3(0.001, 0.001, 0.001), 0.15).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
						tw.tween_property(area, "visible", false, 0.14)
						if area.has_meta("pool_scene_path"):
							tw.chain().tween_callback(func(): VFXSystem.recycle_vfx_to_pool(area))
						else:
							tw.chain().tween_callback(func():
								_recycle_children_recursive(area)
								area.queue_free()
							)
			else:
				if area is Node2D and str(area.get_meta("type", "")) == "ice":
					for child in area.get_children():
						if child is CPUParticles2D:
							child.emitting = false
					var tw_ice = area.create_tween().set_parallel(true)
					var melt_d := 0.5 + randf() * 0.35
					tw_ice.tween_property(area, "modulate:a", 0.0, melt_d).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
					tw_ice.tween_property(area, "scale", Vector2(0.94, 0.94), melt_d).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
					tw_ice.chain().tween_callback(area.queue_free)
				else:
					var tw = area.create_tween().set_parallel(true)
					tw.tween_property(area, "scale", Vector2(0.001, 0.001), 0.15).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
					tw.tween_property(area, "modulate:a", 0.0, 0.15)
					tw.chain().tween_callback(area.queue_free)

func _recycle_children_recursive(node: Node):
	for child in node.get_children():
		if child.has_meta("pool_scene_path"):
			VFXSystem.recycle_vfx_to_pool(child)
		else:
			_recycle_children_recursive(child)

func _spawn_alpha_regen_vfx(id, pos, _radius, _data):
	if active_areas.has(id): return
	var current_map = get_tree().get_first_node_in_group("map")
	if not is_instance_valid(current_map) or not current_map.get("sub_viewport"):
		return
	var sub_vp = current_map.sub_viewport
	var s_factor = current_map.scale_factor if "scale_factor" in current_map else 0.02
	var correction_z = current_map.correction_z if "correction_z" in current_map else 1.41421356
	
	var vfx = VFXSystem.get_vfx_from_pool(VFX_SHIELD_GREEN_SCENE)
	if not is_instance_valid(vfx): return
	vfx.name = id
	vfx.visible = true
	vfx.position = Vector3(pos.x * s_factor, 1.5, pos.y * s_factor * correction_z)
	
	# Mitad de tamaño (0.325 es la mitad de la escala 0.65 que se usa en el jugador)
	vfx.scale = Vector3(0.325, 0.325, 0.325)
	
	sub_vp.add_child(vfx)
	active_areas[id] = vfx
	
	var anim = vfx.get_node_or_null("AnimationPlayer")
	if anim and anim.has_animation("start_animation"):
		anim.stop()
		anim.play("start_animation")

func _spawn_heal_beacon_vfx(id, pos, _radius, _data = {}):
	if active_areas.has(id): return
	var current_map = get_tree().get_first_node_in_group("map")
	if not is_instance_valid(current_map) or not current_map.get("sub_viewport"):
		return
	var s_factor = current_map.scale_factor if "scale_factor" in current_map else 0.02
	var correction_z = current_map.correction_z if "correction_z" in current_map else 1.41421356
	var sub_vp = current_map.sub_viewport
	var h_b = 0.0
	if is_instance_valid(current_map.get("terrain_node")):
		h_b = _sample_terrain_height(pos, current_map)
	var beacon = BEACON_3D_SCRIPT.new()
	beacon.name = id
	beacon._scale_factor = s_factor
	beacon._z_correction = correction_z
	beacon._heal_radius_2d = float(_data.get("radius", 200.0))
	beacon.range_px = beacon._heal_radius_2d
	beacon.position = Vector3(pos.x * s_factor, h_b + 0.05, pos.y * s_factor * correction_z)
	sub_vp.add_child(beacon)
	active_areas[id] = beacon

func _on_beacon_pulse(data: Dictionary):
	var id = data.get("id", "")
	if active_areas.has(id):
		var beacon = active_areas[id]
		if is_instance_valid(beacon) and beacon.has_method("pulse"):
			var pulse_radius = float(data.get("radius", 200.0))
			beacon.pulse(pulse_radius)

func _spawn_smoke_cloud(id, pos, radius, _data = {}):
	if active_areas.has(id): return
	var current_map = get_tree().get_first_node_in_group("map")
	if not is_instance_valid(current_map) or not current_map.get("sub_viewport"):
		return
	var s_factor = current_map.scale_factor if "scale_factor" in current_map else 0.02
	var correction_z = current_map.correction_z if "correction_z" in current_map else 1.41421356
	var sub_vp = current_map.sub_viewport

	if _vfx_smoke_storm_scene == null:
		_vfx_smoke_storm_scene = load("res://VFX/scenes/VFX_Smoke_Storm.tscn") as PackedScene
	var smoke = VFXSystem.get_vfx_from_pool(_vfx_smoke_storm_scene)
	if not is_instance_valid(smoke):
		return
	var h_g: float = 0.0
	if is_instance_valid(current_map.get("terrain_node")):
		h_g = _sample_terrain_height(pos, current_map)
	smoke.name = id
	smoke.visible = true
	smoke.position = Vector3(pos.x * s_factor, h_g + 0.05, pos.y * s_factor * correction_z)
	sub_vp.add_child(smoke)
	active_areas[id] = smoke

	var rad_px: float = maxf(float(radius), 60.0)
	if smoke.has_method("set_radius_px"):
		smoke.set_radius_px(rad_px, s_factor, correction_z)

	smoke.scale = Vector3(0.08, 0.08, 0.08)
	var tw = create_tween().set_parallel(true)
	tw.tween_property(smoke, "scale", Vector3.ONE, 0.38).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _on_remote_stat_sync(data: Dictionary):
	if typeof(data) != TYPE_DICTIONARY: return
	var id = str(data.get("id", ""))
	
	if is_instance_valid(world) and is_instance_valid(world.local_player) and (id == world.local_player.entity_id or id == ""):
		world.local_player.update_stats(data)
		return
		
	if id != "" and remote_players.has(id):
		var p = remote_players[id]
		if is_instance_valid(p): p.update_stats(data)

func _on_local_shoot(d): 
	if is_instance_valid(world) and is_instance_valid(world.combat_system): 
		world.combat_system.handle_local_shoot(d)

func _on_player_fired(d): 
	if is_instance_valid(world) and is_instance_valid(world.combat_system): 
		world.combat_system.handle_remote_shoot(d)
	# v900.0: sonido de disparo remoto (ammo) con atenuación
	if AudioManager and AudioManager.has_method("play_sfx_path"):
		var pos = Vector2(float(d.get("x", 0)), float(d.get("y", 0)))
		var btype = str(d.get("bulletType", d.get("ammoType", "")))
		var tier = int(d.get("tier", d.get("ammoTier", 0)))
		if not btype.is_empty() and GameConstants.SHOP_ITEMS and GameConstants.SHOP_ITEMS.has("ammo"):
			var cfg = GameConstants.SHOP_ITEMS["ammo"].get(btype, [])
			if tier < cfg.size():
				var sp = str(cfg[tier].get("sound", ""))
				if not sp.is_empty():
					var ammo_pct = float(cfg[tier].get("soundVolumePercent", cfg[tier].get("soundVolume", 100.0)))
					AudioManager.play_sfx_path(sp, pos, linear_to_db(clamp(ammo_pct / 100.0, 0.0001, 1.0)) - 3.5, minf(float(cfg[tier].get("soundMaxDist", 1000.0)), 950.0), "Combat", 1.0, 0.06, 95, "ammo_remote_" + btype, 1, true)

func _on_enemy_fired(d): 
	if is_in_strange_dimension: return
	if is_instance_valid(world) and is_instance_valid(world.combat_system): 
		world.combat_system.handle_enemy_shoot(d)
	# v900.0: sonido de mecánica atacante (hybrid)
	if AudioManager and AudioManager.has_method("play_mechanic_sound"):
		var pos = Vector2(float(d.get("x", d.get("posX", 0))), float(d.get("y", d.get("posY", 0))))
		var mtype = str(d.get("mechType", d.get("mechanicType", d.get("bulletType", d.get("type", "")))))
		if not mtype.is_empty():
			var inst = d.get("mechanic", null)
			AudioManager.play_mechanic_sound(mtype, inst if inst is Dictionary else null, pos)
# v2025: Setear is_firing meta para animación de ataque
		var enemy_id = str(d.get("enemyId", d.get("id", "")))
		if enemy_id != "" and is_instance_valid(world) and world.enemies.has(enemy_id):
			var enemy = world.enemies[enemy_id]
			if is_instance_valid(enemy):
				enemy.set_meta("is_firing", true)
				# Limpiar tras 600ms (duración típica animación ataque)
				var t = Timer.new()
				t.one_shot = true
				t.wait_time = 0.6
				t.timeout.connect(_clear_enemy_firing_meta.bind(enemy_id))
				if is_instance_valid(world):
					world.add_child(t)
				t.start()

func _on_remote_skill_used(data):
	if typeof(data) != TYPE_DICTIONARY: return
	
	var sender_id = str(data.get("id", ""))
	var skill_name = data.get("skillName", "")
	# v900.0: sonido de habilidad remota/ultimate (2D)
	if AudioManager and AudioManager.has_method("play_skill_sound") and not skill_name.is_empty():
		var em_sound = null
		var is_local_caster: bool = false
		if is_instance_valid(world) and is_instance_valid(world.local_player) and world.local_player.entity_id == sender_id:
			em_sound = world.local_player
			is_local_caster = true
		elif remote_players.has(sender_id):
			em_sound = remote_players[sender_id]
		elif enemies.has(sender_id):
			em_sound = enemies[sender_id]
		var spos = em_sound.global_position if is_instance_valid(em_sound) else Vector2.INF
		AudioManager.play_skill_sound(skill_name, spos, not is_local_caster)
	
	if bool(data.get("isUltimate", false)):
		var ult_emisor = null
		if is_instance_valid(world) and is_instance_valid(world.local_player) and world.local_player.entity_id == sender_id:
			ult_emisor = world.local_player
		elif remote_players.has(sender_id):
			ult_emisor = remote_players[sender_id]
		if is_instance_valid(ult_emisor):
			_spawn_ultimate_shockwave_3d(ult_emisor, float(data.get("range", 260.0)), str(data.get("ultEffect", "overload_burst")))
		return

	if skill_name == "ESFERA DE TERROR":
		var emisor_node = null
		if is_instance_valid(world) and is_instance_valid(world.local_player) and world.local_player.entity_id == sender_id:
			emisor_node = world.local_player
		elif remote_players.has(sender_id):
			emisor_node = remote_players[sender_id]
		
		if is_instance_valid(emisor_node) and is_instance_valid(world) and is_instance_valid(world.combat_system):
			var s_data = GameConstants.SKILLS_DATA.get("ESFERA DE TERROR", {})
			var speed_val = float(s_data.get("speed", 800.0))
			var range_val = float(s_data.get("range", 600.0))
			var dur_val = float(s_data.get("duration", 3000.0))
			var power_val = float(data.get("powerValue", 500.0))
			
			var proj_data = {
				"id": sender_id,
				"senderId": sender_id,
				"x": emisor_node.global_position.x,
				"y": emisor_node.global_position.y,
				"angle": float(data.get("angle", emisor_node.rotation)),
				"bulletType": "fear",
				"type": "fear",
				"damage": power_val,
				"damageBoost": power_val,
				"speed": speed_val,
				"range": range_val,
				"duration": dur_val,
				"owner_type": "player" if sender_id == world.local_player.entity_id else "remote"
			}
			world.combat_system._spawn_projectile(proj_data, proj_data.owner_type)
		return

	if skill_name == "HOOKSHOT":
		var hook_emisor = null
		if is_instance_valid(world) and is_instance_valid(world.local_player) and world.local_player.entity_id == sender_id:
			hook_emisor = world.local_player
		elif remote_players.has(sender_id):
			hook_emisor = remote_players[sender_id]

		if is_instance_valid(hook_emisor) and is_instance_valid(world) and is_instance_valid(world.combat_system):
			var h_data = GameConstants.SKILLS_DATA.get("HOOKSHOT", {})
			var aim_angle = float(data.get("angle", hook_emisor.rotation))
			var hook_proj = {
				"id": sender_id,
				"senderId": sender_id,
				"x": hook_emisor.global_position.x,
				"y": hook_emisor.global_position.y,
				"angle": aim_angle,
				"bulletType": "hook",
				"type": "hook",
				"damage": 0,
				"speed": float(h_data.get("speed", 2000.0)),
				"range": float(h_data.get("range", 600.0)),
				"duration": float(h_data.get("duration", 2000.0)),
				"owner_type": "player" if (is_instance_valid(world) and is_instance_valid(world.local_player) and sender_id == world.local_player.entity_id) else "remote"
			}
			world.combat_system._spawn_projectile(hook_proj, hook_proj.owner_type)
		return
		
	var target_id = str(data.get("targetId", sender_id))
	
	var target_node = null
	
	if is_instance_valid(world) and is_instance_valid(world.local_player) and world.local_player.entity_id == target_id:
		if sender_id == target_id and skill_name != "REGENERACIÓN ALFA" and skill_name != "BALIZA DE CURACION": return
		target_node = world.local_player
	elif remote_players.has(target_id):
		target_node = remote_players[target_id]
	elif enemies.has(target_id):
		target_node = enemies[target_id]
	
	if is_instance_valid(target_node):
		if skill_name == "BLINK" and data.has("pos") and target_node.has_method("teleport_to"):
			var new_pos = Vector2(data.pos.x, data.pos.y)
			target_node.teleport_to(new_pos)
		elif target_node.has_method("play_skill_vfx"):
			var sp = data.get("skillParams", {})
			if typeof(sp) != TYPE_DICTIONARY:
				sp = {}
			target_node.play_skill_vfx(skill_name, float(data.get("powerValue", 0.0)), sp)

func _spawn_ultimate_shockwave_3d(emisor_node, range_px: float, ult_effect: String):
	if not is_instance_valid(emisor_node):
		return
	var current_map = get_tree().get_first_node_in_group("map")
	var sub_vp = current_map.get("sub_viewport") if is_instance_valid(current_map) else null
	var parent_3d: Node = sub_vp if is_instance_valid(sub_vp) else emisor_node.get("world_root_3d")
	if not is_instance_valid(parent_3d):
		return
	var s_factor: float = current_map.scale_factor if is_instance_valid(current_map) and "scale_factor" in current_map else 0.02
	var correction_z: float = current_map.correction_z if is_instance_valid(current_map) and "correction_z" in current_map else 1.41421356
	var target_r3d: float = maxf(range_px, 140.0) * s_factor
	var base_y: float = _attack_vfx_base_y() + 0.05
	var emisor_2d: Vector2 = emisor_node.global_position

	if ult_effect == "temporal_overclock":
		return

	if ult_effect == "phantom_surge":
		if range_px > 0.0:
			if _vfx_ult_phantom_scene == null:
				_vfx_ult_phantom_scene = load("res://VFX/scenes/VFX_Ult_PhantomSurge.tscn") as PackedScene
			var ph_aura = VFXSystem.get_vfx_from_pool(_vfx_ult_phantom_scene)
			if is_instance_valid(ph_aura):
				var ship_y_ph: float = base_y
				if is_instance_valid(emisor_node.get("world_root_3d")):
					ship_y_ph = emisor_node.world_root_3d.position.y
				parent_3d.add_child(ph_aura)
				ph_aura.scale = Vector3.ONE
				if parent_3d == sub_vp:
					ph_aura.position = Vector3(emisor_2d.x * s_factor, ship_y_ph, emisor_2d.y * s_factor * correction_z)
				else:
					ph_aura.position = Vector3.ZERO
				if ph_aura.has_method("start_area_burst"):
					ph_aura.start_area_burst(range_px, s_factor, correction_z)
				var tw_ph: Tween = ph_aura.create_tween()
				tw_ph.tween_interval(1.15)
				tw_ph.tween_callback(func():
					if is_instance_valid(ph_aura):
						VFXSystem.recycle_vfx_to_pool(ph_aura)
				)
		return

	if ult_effect == "vital_bloom" or ult_effect == "purify_sanctuary" or ult_effect == "disruptor_pulse" or ult_effect == "fortress_pulse":
		var aura_scene: PackedScene = null
		if ult_effect == "vital_bloom":
			if _vfx_ult_bloom_scene == null:
				_vfx_ult_bloom_scene = load("res://VFX/scenes/VFX_UltAura_VitalBloom.tscn") as PackedScene
			aura_scene = _vfx_ult_bloom_scene
		elif ult_effect == "purify_sanctuary":
			if _vfx_ult_sanctuary_scene == null:
				_vfx_ult_sanctuary_scene = load("res://VFX/scenes/VFX_UltAura_PurifySanctuary.tscn") as PackedScene
			aura_scene = _vfx_ult_sanctuary_scene
		elif ult_effect == "fortress_pulse":
			if _vfx_ult_fortress_scene == null:
				_vfx_ult_fortress_scene = load("res://VFX/scenes/VFX_UltAura_FortressPulse.tscn") as PackedScene
			aura_scene = _vfx_ult_fortress_scene
		else:
			if _vfx_ult_disruptor_scene == null:
				_vfx_ult_disruptor_scene = load("res://VFX/scenes/VFX_UltAura_DisruptorPulse.tscn") as PackedScene
			aura_scene = _vfx_ult_disruptor_scene
		var aura_vfx = VFXSystem.get_vfx_from_pool(aura_scene)
		if is_instance_valid(aura_vfx):
			var ship_y: float = base_y
			if is_instance_valid(emisor_node.get("world_root_3d")):
				ship_y = emisor_node.world_root_3d.position.y
			parent_3d.add_child(aura_vfx)
			if parent_3d == sub_vp:
				aura_vfx.position = Vector3(emisor_2d.x * s_factor, ship_y, emisor_2d.y * s_factor * correction_z)
			else:
				aura_vfx.position = Vector3.ZERO
			if aura_vfx.has_method("set_range_px"):
				aura_vfx.set_range_px(range_px, s_factor, correction_z)
			if aura_vfx.has_method("play_aura"):
				aura_vfx.play_aura()
			var tw_aura := aura_vfx.create_tween()
			tw_aura.tween_interval(1.25)
			tw_aura.tween_callback(func():
				if is_instance_valid(aura_vfx):
					VFXSystem.recycle_vfx_to_pool(aura_vfx)
			)
		return

	var col: Color = Color(1.0, 0.35, 0.15)
	if ult_effect == "execution_strike":
		col = Color(1.0, 0.12, 0.25)
	elif ult_effect == "fortress_pulse":
		col = Color(0.25, 0.75, 1.0)
	elif ult_effect == "disruptor_pulse":
		col = Color(0.2, 0.45, 1.0)
	elif ult_effect == "phantom_surge":
		col = Color(0.78, 0.45, 1.0)
	elif ult_effect == "temporal_overclock":
		col = Color(0.2, 0.95, 0.95)
	elif ult_effect == "vital_bloom":
		col = Color(0.3, 1.0, 0.5)
	elif ult_effect == "purify_sanctuary":
		col = Color(0.65, 1.0, 0.75)

	_ensure_ult_shockwave_static_cache()

	var wave_root: Node3D = Node3D.new()
	wave_root.name = "UltShockwave3D"
	wave_root.scale = Vector3(0.15, 1.0, 0.15 * correction_z)
	parent_3d.add_child(wave_root)
	if parent_3d == sub_vp:
		wave_root.position = Vector3(emisor_2d.x * s_factor, base_y, emisor_2d.y * s_factor * correction_z)
	else:
		wave_root.position.y = base_y - emisor_node.world_root_3d.position.y

	var ring: MeshInstance3D = MeshInstance3D.new()
	ring.mesh = _ult_ring_mesh
	ring.scale = Vector3(target_r3d, 1.0, target_r3d)
	var r_mat: StandardMaterial3D = _ult_ring_mat_template.duplicate() as StandardMaterial3D
	r_mat.albedo_color = Color(col.r, col.g, col.b, 0.9)
	r_mat.emission = col
	ring.material_override = r_mat
	wave_root.add_child(ring)

	var tw: Tween = wave_root.create_tween().set_parallel(true)
	tw.tween_property(wave_root, "scale", Vector3(1.0, 1.0, correction_z), 0.50).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(r_mat, "albedo_color:a", 0.0, 0.60)
	wave_root.create_tween().tween_callback(wave_root.queue_free).set_delay(0.65)

func clear_all_entities():
	for id in enemies:
		if is_instance_valid(enemies[id]): 
			enemies[id].deactivate_for_pooling()
	enemies.clear()

	for id in healer_totem_targets.keys():
		if is_instance_valid(healer_totem_targets[id]):
			healer_totem_targets[id].queue_free()
	healer_totem_targets.clear()
	
	for en in enemy_pool:
		if is_instance_valid(en):
			en.deactivate_for_pooling()
	
	for id in remote_players:
		if is_instance_valid(remote_players[id]): remote_players[id].queue_free()
	remote_players.clear()
	
	# v410.6: Limpiar mercancías/botines locales activos de la zona anterior
	for id in loot_drops.keys():
		var drop = loot_drops[id]
		if is_instance_valid(drop):
			drop.queue_free()
	loot_drops.clear()

	# Limpiar nodos de recursos recolectables de la zona anterior
	_pending_resource_nodes.clear()
	for id in resource_nodes.keys():
		var rn = resource_nodes[id]
		if is_instance_valid(rn):
			rn.queue_free()
	resource_nodes.clear()
	
	# v371.2: Limpiar restos de naufragios (wreckage markers) antiguos del sector al cambiar de zona
	if is_instance_valid(world) and is_instance_valid(world.get("entities_node")):
		for child in world.entities_node.get_children():
			if is_instance_valid(child) and child.name.begins_with("Wreckage_"):
				child.queue_free()
	
	# Gusano Bumerán: limpiar gusanos activos al cambiar de zona
	if is_instance_valid(world) and is_instance_valid(world.get("entities_node")):
		for child in world.entities_node.get_children():
			if is_instance_valid(child) and (child.name.begins_with("Worm_") or child.name.begins_with("WindWall_") or child.name.begins_with("Fireball")):
				child.queue_free()
	active_wind_walls.clear()
	active_fireballs.clear() # v901.0: Bola de Fuego Dinámica

	# v400.60: Limpiar visuales de zambullida (Burrow_) al cambiar de zona
	if is_instance_valid(world) and is_instance_valid(world.get("entities_node")):
		for child in world.entities_node.get_children():
			if is_instance_valid(child) and child.name.begins_with("Burrow_"):
				child.queue_free()
	for key in active_areas.keys():
		if str(key).begins_with("burrow_"):
			active_areas.erase(key)
	
	if is_instance_valid(world) and is_instance_valid(world.combat_system) and world.combat_system.has_method("clear_all_bullets"):
		world.combat_system.clear_all_bullets()

func _on_clear_zone_entities(payload):
	var _zoneId = payload
	var spawn_pos = null

	if typeof(payload) == TYPE_DICTIONARY:
		_zoneId = payload.get("zoneId", 1)
		if payload.has("x") and payload.has("y"):
			spawn_pos = Vector2(payload.x, payload.y)

	clear_all_entities()
		
	var is_dungeon = str(_zoneId).begins_with("dungeon")
	var is_extraction = str(_zoneId).begins_with("extract_") or str(_zoneId) == "10"
	
	# Determinar si es un mapa de Altar Defense (dinámico desde el config del servidor) - v770.8: 11 ya no es extraction, es altar
	var zone_int_check = int(_zoneId) if not is_dungeon else 0
	# Si es extraction (10) no buscar altar; si es 11 debe poder detectarse como altar aunque is_extraction=false ahora
	if is_extraction:
		zone_int_check = 0
	var is_altar_defense = false
	var full_cfg = GameConstants.get("FULL_CONFIG")
	if full_cfg and full_cfg.has("gameModes") and full_cfg.gameModes.has("altar_defense"):
		var ad_maps = full_cfg.gameModes.altar_defense.get("maps", [])
		for m in ad_maps:
			if int(m) == zone_int_check:
				is_altar_defense = true
				break
	
	var new_world_size = 10000.0
	if is_extraction or is_altar_defense:
		# Leer ancho del config si está definido
		if is_altar_defense and full_cfg and full_cfg.has("gameModes") and full_cfg.gameModes.has("altar_defense"):
			var ad_w = float(full_cfg.gameModes.altar_defense.get("width", 10000))
			new_world_size = ad_w if ad_w > 0 else 10000.0
		elif is_extraction and full_cfg and full_cfg.has("gameModes") and full_cfg.gameModes.has("extraction"):
			var ex_w = float(full_cfg.gameModes.extraction.get("width", 10000))
			new_world_size = ex_w if ex_w > 0 else 10000.0
		else:
			new_world_size = 10000.0
	elif is_dungeon or int(_zoneId) == 1:
		new_world_size = 2000.0
	else:
		new_world_size = 4000.0
		var z_id_str = str(_zoneId)
		if z_id_str in GameConstants.MAPS_CONFIG:
			var z_cfg = GameConstants.MAPS_CONFIG[z_id_str]
			if z_cfg.has("width") and float(z_cfg.width) > 0:
				new_world_size = float(z_cfg.width)
	
	var zone_int = _parse_zone_to_int(_zoneId)
	if is_instance_valid(world) and is_instance_valid(world.local_player):
		world.local_player.set("current_zone", zone_int)
		print("[EntityManager ZONE] Sincronía Preventiva: Zona actualizada a ", zone_int)

	if is_instance_valid(world) and is_instance_valid(world.local_player):
		var lp = world.local_player
		if spawn_pos != null:
			lp.global_position = spawn_pos
		else:
			lp.global_position = Vector2(new_world_size / 2, new_world_size / 2)
		lp.target_position = lp.global_position
		lp.is_moving = false
		
		# v306.9: Resucitar y restablecer procesos de física/movimiento al cambiar de zona si estaba muerto
		if lp.get("is_dead") == true or lp.current_hp <= 0:
			lp.is_dead = false
			lp.current_hp = lp.max_hp
			lp.current_shield = lp.max_shield
			lp.visible = true
			lp.modulate = Color(1, 1, 1, 1)
			lp.show()
			lp.set_physics_process(true)
			lp.set_process(true)
			if lp.has_method("_update_tags"): lp._update_tags()
			if lp.has_method("_clear_wreckage_marker"): lp._clear_wreckage_marker()
			print("[EntityManager ZONE] Piloto local resucitado automáticamente al ingresar a la zona.")
	
	var radar = world.ui_hud.get_node_or_null("MinimapUI") if is_instance_valid(world) and is_instance_valid(world.ui_hud) else null
	if radar and "world_size" in radar:
		radar.world_size = new_world_size
		
	if is_instance_valid(world):
		world._update_background(_zoneId)
		print("[EntityManager ZONE] Transición completa a zona: ", _zoneId, " | Nueva Posición: ", world.local_player.global_position if is_instance_valid(world.local_player) else "N/A")

func _on_clear_enemy_projectiles(data: Dictionary):
	var boss_id = str(data.get("bossId", ""))
	if boss_id != "" and is_instance_valid(world) and is_instance_valid(world.combat_system) and world.combat_system.has_method("clear_boss_bullets"):
		world.combat_system.clear_boss_bullets(boss_id)

func _generate_lightning(from: Vector2, to: Vector2, segments: int, seed_val: int, jitter: float) -> PackedVector2Array:
	var pts = PackedVector2Array()
	var dir = (to - from).normalized()
	var length = from.distance_to(to)
	var perp = Vector2(-dir.y, dir.x)
	var rng = RandomNumberGenerator.new()
	rng.seed = seed_val
	
	pts.append(from)
	var step_len = length / float(segments)
	for i in range(1, segments):
		var t = float(i) / float(segments)
		var base = from + dir * (step_len * i)
		var j = jitter * (1.0 - t * 0.7) * (rng.randf() * 2.0 - 1.0)
		pts.append(base + perp * j)
	pts.append(to)
	return pts

func _generate_lightning_branches(from: Vector2, to: Vector2, main_pts: PackedVector2Array, seed_val: int) -> PackedVector2Array:
	if main_pts.size() < 3: return PackedVector2Array()
	var pts = PackedVector2Array()
	var rng = RandomNumberGenerator.new()
	rng.seed = seed_val
	var dir = (to - from).normalized()
	var perp = Vector2(-dir.y, dir.x)
	var count = rng.randi_range(2, 4)
	for _b in range(count):
		var idx = rng.randi_range(1, main_pts.size() - 2)
		var origin = main_pts[idx]
		var next_idx = min(idx + rng.randi_range(1, 3), main_pts.size() - 1)
		var target_dir = (main_pts[next_idx] - origin).normalized()
		var branch_len = rng.randf_range(20.0, 50.0)
		var branch_angle = rng.randf_range(-0.8, 0.8)
		var end_pt = origin + target_dir.rotated(branch_angle) * branch_len
		var b_segments = rng.randi_range(2, 4)
		var b_step = 1.0 / float(b_segments)
		for i in range(b_segments + 1):
			var t = i * b_step
			var p = origin.lerp(end_pt, t)
			var j = (1.0 - t * 0.5) * 8.0 * (rng.randf() * 2.0 - 1.0)
			pts.append(p + perp * j)
	return pts

func _spawn_vital_link_vfx(id: String, data: Dictionary):
	if active_areas.has(id): return
	
	var container = Node2D.new()
	container.name = id
	if is_instance_valid(world) and is_instance_valid(world.entities_node):
		world.entities_node.add_child(container)
	active_areas[id] = container
	
	container.set_meta("type", "VITAL_LINK")
	container.set_meta("ownerId", str(data.get("ownerId", "")))
	container.set_meta("targetId", str(data.get("targetId", "")))
	container.set_meta("pulse_timer", 0.0)
	container.set_meta("bolt_timer", 0.0)
	container.set_meta("bolt_seed", randi())
	
	var break_range = float(data.get("radius", 500.0))
	container.set_meta("radius", break_range)
	
	# 1. Anillo/Límite celeste translúcido centrado en el emisor (Karma style)
	var limit_ring = Line2D.new()
	limit_ring.name = "LimitRing"
	limit_ring.width = 1.5
	limit_ring.default_color = Color(0.0, 0.7, 1.0, 0.28)
	limit_ring.z_index = -1
	
	var ring_pts = []
	var ring_segments = 64
	for i in range(ring_segments + 1):
		var ang = (i / float(ring_segments)) * TAU
		ring_pts.append(Vector2(cos(ang), sin(ang)) * break_range)
	limit_ring.points = ring_pts
	container.add_child(limit_ring)
	
	# 2. Rayo mágico tipo lightning (3 capas: glow + main + branches)
	for layer in ["Glow", "Main", "Branches"]:
		var bolt = Line2D.new()
		bolt.name = "Bolt" + layer
		bolt.z_index = 3
		bolt.set_as_top_level(true)
		container.add_child(bolt)
		match layer:
			"Glow":
				bolt.width = 12.0
				bolt.default_color = Color(0.1, 0.9, 0.25, 0.2)
			"Main":
				bolt.width = 4.0
				bolt.default_color = Color(0.2, 1.0, 0.3, 0.95)
			"Branches":
				bolt.width = 1.5
				bolt.default_color = Color(0.3, 1.0, 0.4, 0.5)

func _spawn_wind_barrier_vfx(id, pos, _radius, _data = {}):
	if active_areas.has(id): return
	var current_map = get_tree().get_first_node_in_group("map")
	if not is_instance_valid(current_map) or not current_map.get("sub_viewport"):
		return
	var s_factor = current_map.scale_factor if "scale_factor" in current_map else 0.02
	var correction_z = current_map.correction_z if "correction_z" in current_map else 1.41421356
	var sub_vp = current_map.sub_viewport

	var angle = float(_data.get("angle", 0.0))
	var width = float(_data.get("radius", _data.get("width", 150)))

	if _vfx_wind_barrier_scene == null:
		_vfx_wind_barrier_scene = load("res://VFX/scenes/VFX_Wind_Barrier.tscn") as PackedScene
	var barrier = VFXSystem.get_vfx_from_pool(_vfx_wind_barrier_scene)
	if not is_instance_valid(barrier):
		return

	var barrier_y: float = _attack_vfx_base_y() + 0.3
	if is_instance_valid(current_map.get("terrain_node")):
		barrier_y = maxf(_attack_vfx_base_y() + 0.3, _sample_terrain_height(pos, current_map) + 1.85)

	barrier.name = id
	barrier.visible = true
	barrier.scale = Vector3.ONE
	barrier.position = Vector3(pos.x * s_factor, barrier_y, pos.y * s_factor * correction_z)
	barrier.rotation = Vector3(0.0, -angle, 0.0)
	barrier.set_meta("barrier_angle", angle)
	barrier.set_meta("barrier_width", width)
	barrier.set_meta("barrier_pos", pos)
	barrier.set_meta("targetFilters", _data.get("targetFilters", {}))
	sub_vp.add_child(barrier)
	active_areas[id] = barrier

	if barrier.has_method("set_width_px"):
		barrier.set_width_px(width, s_factor)

func _get_projected_position(pos: Vector2) -> Vector2:
	var current_map = get_tree().get_first_node_in_group("map")
	if is_instance_valid(current_map):
		var use_perspective = not current_map.get("use_orthogonal")
		if use_perspective:
			var cam3d = current_map.get("camera_3d")
			var sub_vp = current_map.get("sub_viewport")
			if is_instance_valid(cam3d) and is_instance_valid(sub_vp) and sub_vp.size.x > 0 and sub_vp.size.y > 0:
				var s_factor = current_map.scale_factor if "scale_factor" in current_map else 0.02
				var correction_z = current_map.correction_z if "correction_z" in current_map else 1.41421356
				var pos_3d = Vector3(pos.x * s_factor, 0.0, pos.y * s_factor * correction_z)
				if not cam3d.is_position_behind(pos_3d):
					var sv_pixel = cam3d.unproject_position(pos_3d)
					var container = current_map.get("viewport_container")
					if is_instance_valid(container) and container.size.x > 0:
						sv_pixel *= Vector2(container.size) / Vector2(sub_vp.size)
						# v1001.0: unidades locales del contenedor -> unidades de contenido
						sv_pixel = container.global_position + sv_pixel * Vector2(container.scale)
					else:
						var main_size = Vector2(get_viewport().get_visible_rect().size)
						sv_pixel *= main_size / Vector2(sub_vp.size)
					return get_viewport().get_canvas_transform().affine_inverse() * sv_pixel
	return pos

func _get_entity_visual_position(entity: Node) -> Vector2:
	if is_instance_valid(entity):
		if entity.get_meta("is_single_world", false) and is_instance_valid(entity.get("world_root_3d")):
			var current_map = get_tree().get_first_node_in_group("map")
			if is_instance_valid(current_map) and is_instance_valid(current_map.camera_3d):
				var cam3d = current_map.camera_3d
				var sub_vp = current_map.sub_viewport
				var world_root_3d = entity.world_root_3d
				if is_instance_valid(world_root_3d) and world_root_3d.is_inside_tree() and cam3d.is_inside_tree() and not cam3d.is_position_behind(world_root_3d.global_position):
					var sv_pixel = cam3d.unproject_position(world_root_3d.global_position)
					if is_instance_valid(sub_vp) and sub_vp.size.x > 0 and sub_vp.size.y > 0:
						var main_size = Vector2(get_viewport().get_visible_rect().size)
						sv_pixel *= main_size / Vector2(sub_vp.size)
					var world_2d = get_viewport().get_canvas_transform().affine_inverse() * sv_pixel
					return world_2d
		return entity.global_position
	return Vector2.ZERO

func _on_loot_spawned(data: Dictionary):
	if typeof(data) != TYPE_DICTIONARY or not data.has("id"): return
	var id = str(data.id)
	
	if loot_drops.has(id): return
	
	# Filtro de Zona
	if is_instance_valid(world) and is_instance_valid(world.local_player):
		var loot_zone = _parse_zone_to_int(data.get("zone", -1))
		var my_zone = _parse_zone_to_int(world.local_player.current_zone)
		if loot_zone != -1 and loot_zone != my_zone:
			return
			
	var loot_script = LOOT_DROP_SCRIPT
	if loot_script:
		var drop = Area2D.new()
		drop.set_script(loot_script)
		drop.name = id
		drop.loot_id = id
		# Offset aleatorio para que el botín no quede encima del wreckage del enemigo
		var loot_angle = randf() * TAU
		var loot_offset = Vector2(cos(loot_angle), sin(loot_angle)) * randf_range(80.0, 130.0)
		drop.global_position = Vector2(data.x, data.y) + loot_offset
		drop.set_meta("zone", _parse_zone_to_int(data.get("zone", -1)))
		
		if is_instance_valid(world) and is_instance_valid(world.entities_node):
			world.entities_node.add_child(drop)
			loot_drops[id] = drop
			print("[EntityManager] Botín físico instanciado: ", id)

func _on_loot_despawned(data: Dictionary):
	if typeof(data) != TYPE_DICTIONARY or not data.has("id"): return
	var id = str(data.id)
	
	if loot_drops.has(id):
		var drop = loot_drops[id]
		loot_drops.erase(id)
		if is_instance_valid(drop):
			if drop.has_method("fade_out_and_free"):
				drop.fade_out_and_free()
			else:
				drop.queue_free()
			print("[EntityManager] Botín físico removido: ", id)

# --- Nodos de recursos recolectables (Cartografía → Recursos) ---
func _spawn_resource_node(data: Dictionary, zone: int = -1) -> void:
	if typeof(data) != TYPE_DICTIONARY or not data.has("id"):
		return
	var id = str(data["id"])
	if id == "" or resource_nodes.has(id):
		return
	var active_map := get_tree().get_first_node_in_group("map")
	var map_ready := is_instance_valid(active_map) and is_instance_valid(active_map.get("sub_viewport"))
	if not map_ready or not is_instance_valid(world) or not is_instance_valid(world.entities_node):
		for pd in _pending_resource_nodes:
			if str(pd["data"].get("id", "")) == id:
				return
		_pending_resource_nodes.append({ "data": data, "zone": zone })
		return

	var node = Area2D.new()
	node.set_script(RESOURCE_NODE_SCRIPT)
	node.name = id
	node.node_id = id
	node.data = data
	node.resource_id = str(data.get("resourceId", ""))
	var raw_asset = data.get("assetPath", "")
	if raw_asset != null and str(raw_asset) != "null":
		node.asset_path = str(raw_asset).strip_edges()
	else:
		node.asset_path = ""

	var raw_icon = data.get("icon", "")
	if raw_icon != null and str(raw_icon) != "null":
		node.icon_path = str(raw_icon).strip_edges()
	else:
		node.icon_path = ""

	node.amount = int(data.get("amount", 1))
	node.node_scale = float(data.get("scale", 1.0))
	node.rot_y = float(data.get("rotY", 0.0))
	node.y_offset = float(data.get("yOffset", 0.5))
	node.total_stacks = int(data.get("totalStacks", 1))
	node.remaining_stacks = int(data.get("remainingStacks", node.total_stacks))
	node.global_position = Vector2(float(data.get("x", 0.0)), float(data.get("y", 0.0)))
	node.set_meta("zone", zone)
	if not bool(data.get("active", true)):
		node.is_active = false

	world.entities_node.add_child(node)
	node.global_position = Vector2(float(data.get("x", 0.0)), float(data.get("y", 0.0)))
	resource_nodes[id] = node
	print("[EntityManager] Nodo de recurso instanciado: ", id, " (stacks: ", node.remaining_stacks, "/", node.total_stacks, ")")

func _on_resource_nodes_received(data: Dictionary):
	if typeof(data) != TYPE_DICTIONARY:
		return
	var zone = _parse_zone_to_int(data.get("zone", -1))
	var my_zone = zone
	if is_instance_valid(world) and is_instance_valid(world.local_player):
		my_zone = _parse_zone_to_int(world.local_player.current_zone)
	if zone != -1 and my_zone != -1 and zone != my_zone:
		_clear_resource_nodes()
		return

	var nodes = data.get("nodes", [])
	if typeof(nodes) != TYPE_ARRAY:
		return

	var seen = {}
	for nd in nodes:
		if typeof(nd) != TYPE_DICTIONARY or not nd.has("id"):
			continue
		var id = str(nd["id"])
		seen[id] = true
		if resource_nodes.has(id):
			var existing = resource_nodes[id]
			if is_instance_valid(existing):
				if existing.has_method("apply_data"):
					existing.apply_data(nd)
				else:
					existing.set_active_state(bool(nd.get("active", true)), int(nd.get("respawnAt", 0)))
				continue
			resource_nodes.erase(id)
		_spawn_resource_node(nd, zone)

	for id in resource_nodes.keys():
		if seen.has(id):
			continue
		var rn = resource_nodes[id]
		resource_nodes.erase(id)
		if is_instance_valid(rn):
			rn.queue_free()

func _on_resource_node_spawned(data: Dictionary):
	if typeof(data) != TYPE_DICTIONARY or not data.has("id"):
		return
	var id = str(data["id"])
	if resource_nodes.has(id):
		var node = resource_nodes[id]
		if is_instance_valid(node):
			node.respawn(data)
		else:
			resource_nodes.erase(id)
			_spawn_resource_node(data)
		return
	_spawn_resource_node(data)

func _on_resource_node_updated(data: Dictionary):
	if typeof(data) != TYPE_DICTIONARY or not data.has("id"):
		return
	var id = str(data["id"])
	if not resource_nodes.has(id):
		return
	var node = resource_nodes[id]
	if is_instance_valid(node):
		node.update_stacks(int(data.get("remainingStacks", 1)), int(data.get("totalStacks", 1)))

func _on_resource_node_depleted(data: Dictionary):
	if typeof(data) != TYPE_DICTIONARY or not data.has("id"):
		return
	var id = str(data["id"])
	if not resource_nodes.has(id):
		return
	var node = resource_nodes[id]
	if is_instance_valid(node):
		node.deplete(int(data.get("respawnAt", 0)))

func _on_resource_collect_started(data: Dictionary):
	if typeof(data) != TYPE_DICTIONARY or not data.has("nodeId"):
		return
	var id = str(data["nodeId"])
	if not resource_nodes.has(id):
		return
	var node = resource_nodes[id]
	if is_instance_valid(node):
		node.begin_channel(float(data.get("gatherTime", 3000.0)))

func _on_resource_collect_cancelled(data: Dictionary):
	if typeof(data) != TYPE_DICTIONARY or not data.has("nodeId"):
		return
	var id = str(data["nodeId"])
	if not resource_nodes.has(id):
		return
	var node = resource_nodes[id]
	if is_instance_valid(node):
		node.cancel_channel(str(data.get("reason", "")))

func _clear_resource_nodes():
	_pending_resource_nodes.clear()
	for id in resource_nodes.keys():
		var node = resource_nodes[id]
		if is_instance_valid(node):
			node.queue_free()
	resource_nodes.clear()

# --- v500.8+ Terrain-Conforming helpers (Decal híbrido) ---# Detecta si el renderer soporta Decal (Forward+ / Mobile). En gl_compatibility usamos malla conformante.
func _render_supports_decal() -> bool:
	var method = ProjectSettings.get_setting("renderer/rendering_method", "gl_compatibility")
	# En editor mobile setting puede diferir
	if method == "forward_plus" or method == "mobile":
		return true
	# fallback: leer renderer actual
	var cur = ProjectSettings.get_setting("rendering/renderer/rendering_method", "gl_compatibility")
	return cur == "forward_plus" or cur == "mobile"

var _sample_log_count: int = 0
func _sample_terrain_height(p2d: Vector2, map_node) -> float:
	if not is_instance_valid(map_node) or not map_node.has_method("get_terrain_height_at_pos"):
		return 0.0
	var tnode = map_node.get("terrain_node")
	var h: float = 0.0
	var used_data: bool = false
	if is_instance_valid(tnode):
		# Intentar vía data.get_height (API nueva) y vía get_height directo (compat)
		var s = map_node.scale_factor if "scale_factor" in map_node else 0.02
		var cz = map_node.correction_z if "correction_z" in map_node else 1.41421356
		var pos3 = Vector3(p2d.x * s, 0.0, p2d.y * s * cz)
		if tnode.has_method("get_height"):
			h = tnode.get_height(pos3)
			used_data = true
		elif "data" in tnode and is_instance_valid(tnode.data) and tnode.data.has_method("get_height"):
			h = tnode.data.get_height(pos3)
			used_data = true
		elif "data" in tnode and is_instance_valid(tnode.get("data")):
			var d = tnode.get("data")
			if d and d.has_method("get_height"):
				h = d.get_height(pos3)
				used_data = true
		if used_data and not is_nan(h) and not is_inf(h):
			if _sample_log_count < 6:
				print("[TERRAIN_SAMPLE] p2d=", p2d, " pos3=", pos3, " h=", h, " terrain=", tnode.name)
				_sample_log_count+=1
			return h
	# fallback al helper oficial (incluye throttle log)
	var hf = map_node.get_terrain_height_at_pos(p2d)
	if _sample_log_count < 6:
		print("[TERRAIN_SAMPLE_FALLBACK] p2d=", p2d, " h_fallback=", hf, " tnode_valid=", is_instance_valid(tnode))
		_sample_log_count+=1
	return hf

func _get_cast_progress(enemy_id: String, mId: String = "") -> float:
	if not enemy_cast_visuals.has(enemy_id):
		return -1.0
	var dict = enemy_cast_visuals[enemy_id]
	if mId != "" and dict.has(mId):
		var d = dict[mId]
		var dur = float(d.get("duration", 0))
		if dur <= 0.0:
			return -1.0
		var start = int(d.get("startTime", 0))
		var elapsed = Time.get_ticks_msec() - start
		return clamp(float(elapsed) / dur, 0.0, 1.0)
	# fallback: tomar el casteo más reciente de ese enemigo (suele haber uno solo activo)
	var best_prog := -1.0
	var best_start := -1
	for k in dict.keys():
		var d = dict[k]
		var dur = float(d.get("duration", 0))
		if dur <= 0.0:
			continue
		var start = int(d.get("startTime", 0))
		if start > best_start:
			best_start = start
			var elapsed = Time.get_ticks_msec() - start
			best_prog = clamp(float(elapsed) / dur, 0.0, 1.0)
	return best_prog

func _make_cone_mesh_3d(range_3d: float, angle_deg: float) -> ArrayMesh:
	var half_angle = deg_to_rad(angle_deg / 2.0)
	var total_angle = deg_to_rad(angle_deg)
	var segments = 24
	var st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(segments):
		var a1 = -half_angle + (float(i) / segments) * total_angle
		var a2 = -half_angle + (float(i + 1) / segments) * total_angle
		var p0 = Vector3(0, 0, 0)
		var p1 = Vector3(sin(a1) * range_3d, 0, -cos(a1) * range_3d)
		var p2 = Vector3(sin(a2) * range_3d, 0, -cos(a2) * range_3d)
		var normal = Vector3.UP
		st.set_normal(normal)
		st.add_vertex(p0)
		st.set_normal(normal)
		st.add_vertex(p1)
		st.set_normal(normal)
		st.add_vertex(p2)
	return st.commit()

# Franja vertical en el arco exterior del cono (muro ígneo al llegar al rango)
func _make_cone_edge_mesh(range_3d: float, angle_deg: float) -> ArrayMesh:
	var half_angle = deg_to_rad(angle_deg / 2.0)
	var total_angle = deg_to_rad(angle_deg)
	var segments = 20
	var h = maxf(range_3d * 0.12, 0.08)
	var thickness = maxf(range_3d * 0.03, 0.03)
	var st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(segments):
		var a1 = -half_angle + (float(i) / segments) * total_angle
		var a2 = -half_angle + (float(i + 1) / segments) * total_angle
		var b1 = Vector3(sin(a1) * range_3d, 0, -cos(a1) * range_3d)
		var b2 = Vector3(sin(a2) * range_3d, 0, -cos(a2) * range_3d)
		var t1 = Vector3(sin(a1) * (range_3d - thickness), h, -cos(a1) * (range_3d - thickness))
		var t2 = Vector3(sin(a2) * (range_3d - thickness), h, -cos(a2) * (range_3d - thickness))
		var n = (b2 - b1).cross(Vector3.UP).normalized()
		if n == Vector3.ZERO:
			n = Vector3.UP
		# pared vertical
		st.set_normal(n); st.add_vertex(b1)
		st.set_normal(n); st.add_vertex(t1)
		st.set_normal(n); st.add_vertex(t2)
		st.set_normal(n); st.add_vertex(b1)
		st.set_normal(n); st.add_vertex(t2)
		st.set_normal(n); st.add_vertex(b2)
		# tapa superior
		var i1 = Vector3(sin(a1) * range_3d, h, -cos(a1) * range_3d)
		var i2 = Vector3(sin(a2) * range_3d, h, -cos(a2) * range_3d)
		st.set_normal(Vector3.UP); st.add_vertex(i1)
		st.set_normal(Vector3.UP); st.add_vertex(t1)
		st.set_normal(Vector3.UP); st.add_vertex(t2)
		st.set_normal(Vector3.UP); st.add_vertex(i1)
		st.set_normal(Vector3.UP); st.add_vertex(t2)
		st.set_normal(Vector3.UP); st.add_vertex(i2)
	return st.commit()

# Mismo criterio que _make_cone_mesh_conforming: alturas por vértice, offsets relativos al centro
func _make_cone_edge_mesh_conforming(center_2d: Vector2, range_val_2d: float, angle_deg: float, enemy_rot: float, map_node) -> ArrayMesh:
	var half_angle = deg_to_rad(angle_deg / 2.0)
	var total_angle = deg_to_rad(angle_deg)
	var segs_ang = 20
	var s_factor = map_node.scale_factor if is_instance_valid(map_node) and "scale_factor" in map_node else 0.02
	var cz = map_node.correction_z if is_instance_valid(map_node) and "correction_z" in map_node else 1.41421356
	var h_center = _sample_terrain_height(center_2d, map_node)
	var eps = 0.5
	var h_wall = maxf(range_val_2d * s_factor * 0.1, 0.1)
	var r_in = range_val_2d * 0.97
	var st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ai in range(segs_ang):
		var a1 = -half_angle + (float(ai) / segs_ang) * total_angle
		var a2 = -half_angle + (float(ai + 1) / segs_ang) * total_angle
		var corners_a = [
			[Vector2(sin(a1), -cos(a1)) * range_val_2d, true],
			[Vector2(sin(a2), -cos(a2)) * range_val_2d, true],
			[Vector2(sin(a2), -cos(a2)) * r_in, false],
			[Vector2(sin(a1), -cos(a1)) * r_in, false]
		]
		var base: Array = []
		var top: Array = []
		for c in corners_a:
			var off: Vector2 = (c[0] as Vector2).rotated(enemy_rot)
			var w = center_2d + off
			var hh = _sample_terrain_height(w, map_node)
			base.append(Vector3(off.x * s_factor, (hh - h_center) + eps, off.y * s_factor * cz))
			top.append(Vector3(off.x * s_factor, (hh - h_center) + eps + h_wall, off.y * s_factor * cz))
		# tapa del anillo: solo top[0..3] (outer a1, outer a2, inner a2, inner a1)
		st.set_normal(Vector3.UP); st.add_vertex(top[0])
		st.set_normal(Vector3.UP); st.add_vertex(top[1])
		st.set_normal(Vector3.UP); st.add_vertex(top[2])
		st.set_normal(Vector3.UP); st.add_vertex(top[0])
		st.set_normal(Vector3.UP); st.add_vertex(top[2])
		st.set_normal(Vector3.UP); st.add_vertex(top[3])
		# pared exterior vertical (0-1)
		st.set_normal(Vector3.FORWARD); st.add_vertex(base[0])
		st.set_normal(Vector3.FORWARD); st.add_vertex(top[0])
		st.set_normal(Vector3.FORWARD); st.add_vertex(top[1])
		st.set_normal(Vector3.FORWARD); st.add_vertex(base[0])
		st.set_normal(Vector3.FORWARD); st.add_vertex(top[1])
		st.set_normal(Vector3.FORWARD); st.add_vertex(base[1])
		# pared interior (2-3, hacia el centro)
		st.set_normal(-Vector3.FORWARD); st.add_vertex(base[2])
		st.set_normal(-Vector3.FORWARD); st.add_vertex(top[2])
		st.set_normal(-Vector3.FORWARD); st.add_vertex(top[3])
		st.set_normal(-Vector3.FORWARD); st.add_vertex(base[2])
		st.set_normal(-Vector3.FORWARD); st.add_vertex(top[3])
		st.set_normal(-Vector3.FORWARD); st.add_vertex(base[3])
	return st.commit()

# Roca con varias puntas emergiendo del piso (base y=0, puntas hacia +y)
func _make_spike_mesh(base_w: float, height: float, rng: RandomNumberGenerator) -> ArrayMesh:
	var st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half = base_w * 0.5
	var jitter = base_w * 0.28
	var n_up = Vector3.UP
	# Base irregular (bajo y ancho) — parece bloque de piedra saliendo del suelo
	var base_pts: Array[Vector3] = []
	var base_n = 7
	for i in range(base_n):
		var a = TAU * float(i) / float(base_n) + rng.randf_range(-0.12, 0.12)
		var rr = half * rng.randf_range(0.78, 1.15)
		base_pts.append(Vector3(cos(a) * rr, rng.randf_range(-0.04, 0.06), sin(a) * rr))
	# Anillo medio (hombro de la roca)
	var mid_pts: Array[Vector3] = []
	var mid_y = height * rng.randf_range(0.28, 0.40)
	var mid_r = half * rng.randf_range(0.42, 0.62)
	for i in range(base_n):
		var a = TAU * float(i) / float(base_n)
		mid_pts.append(Vector3(
			cos(a) * mid_r + rng.randf_range(-jitter * 0.4, jitter * 0.4),
			mid_y + rng.randf_range(-height * 0.06, height * 0.08),
			sin(a) * mid_r + rng.randf_range(-jitter * 0.4, jitter * 0.4)
		))
	# Tapa del hombro (cerrar el cuerpo de la roca)
	var cap_c = Vector3(rng.randf_range(-jitter * 0.3, jitter * 0.3), mid_y + height * 0.06, rng.randf_range(-jitter * 0.3, jitter * 0.3))
	# Caras base→hombro
	for i in range(base_n):
		var j = (i + 1) % base_n
		var n = (base_pts[j] - base_pts[i]).cross(mid_pts[i] - base_pts[i]).normalized()
		if n == Vector3.ZERO:
			n = n_up
		st.set_normal(n); st.add_vertex(base_pts[i])
		st.set_normal(n); st.add_vertex(base_pts[j])
		st.set_normal(n); st.add_vertex(mid_pts[i])
		st.set_normal(n); st.add_vertex(base_pts[j])
		st.set_normal(n); st.add_vertex(mid_pts[j])
		st.set_normal(n); st.add_vertex(mid_pts[i])
	# Tapa hombro→centro
	for i in range(base_n):
		var j = (i + 1) % base_n
		var n = (mid_pts[j] - mid_pts[i]).cross(cap_c - mid_pts[i]).normalized()
		if n == Vector3.ZERO:
			n = n_up
		st.set_normal(n); st.add_vertex(mid_pts[i])
		st.set_normal(n); st.add_vertex(mid_pts[j])
		st.set_normal(n); st.add_vertex(cap_c)
	# Tapa inferior (hacia abajo, por si se ve desde ángulo bajo)
	st.set_normal(-n_up); st.add_vertex(base_pts[0])
	st.set_normal(-n_up); st.add_vertex(base_pts[3])
	st.set_normal(-n_up); st.add_vertex(base_pts[1])
	st.set_normal(-n_up); st.add_vertex(base_pts[0])
	st.set_normal(-n_up); st.add_vertex(base_pts[5])
	st.set_normal(-n_up); st.add_vertex(base_pts[3])
	# Varias puntas sobre la roca (pinchos de distinta altura)
	var tip_count = 3 + int(rng.randi() % 3) # 3–5 puntas
	for t in range(tip_count):
		var ta = TAU * float(t) / float(tip_count) + rng.randf_range(-0.35, 0.35)
		var tip_r = mid_r * rng.randf_range(0.15, 0.72)
		var tx = cos(ta) * tip_r + rng.randf_range(-jitter * 0.2, jitter * 0.2)
		var tz = sin(ta) * tip_r + rng.randf_range(-jitter * 0.2, jitter * 0.2)
		var th = height * rng.randf_range(0.55, 1.0)
		if t == 0:
			th = height # punta principal siempre completa
			tx = rng.randf_range(-base_w * 0.08, base_w * 0.08)
			tz = rng.randf_range(-base_w * 0.08, base_w * 0.08)
		var tip = Vector3(tx, th, tz)
		# Base de la punta en el hombro/cuerpo: anillo de 4 pts alrededor del pie
		var pr = base_w * rng.randf_range(0.14, 0.24)
		var ring: Array[Vector3] = []
		for k in range(4):
			var ka = TAU * float(k) / 4.0 + ta
			ring.append(Vector3(
				tx + cos(ka) * pr,
				mid_y * rng.randf_range(0.7, 1.0),
				tz + sin(ka) * pr
			))
		# Caras del anillo a la punta
		for k in range(4):
			var k2 = (k + 1) % 4
			var n2 = (ring[k2] - ring[k]).cross(tip - ring[k]).normalized()
			if n2 == Vector3.ZERO:
				n2 = n_up
			st.set_normal(n2); st.add_vertex(ring[k])
			st.set_normal(n2); st.add_vertex(ring[k2])
			st.set_normal(n2); st.add_vertex(tip)
		# Cerrar base de la punta (tapón)
		st.set_normal(-n_up); st.add_vertex(ring[0])
		st.set_normal(-n_up); st.add_vertex(ring[2])
		st.set_normal(-n_up); st.add_vertex(ring[1])
		st.set_normal(-n_up); st.add_vertex(ring[0])
		st.set_normal(-n_up); st.add_vertex(ring[3])
		st.set_normal(-n_up); st.add_vertex(ring[2])
	return st.commit()

# Puntos dentro del sector conico (para EMISSION_SHAPE_POINTS); mesh_rot aplica igual que la cuña
func _cone_sample_points_3d(range_3d: float, angle_deg: float, count: int, mesh_rot: float = 0.0) -> PackedVector3Array:
	var pts = PackedVector3Array()
	var half = deg_to_rad(angle_deg / 2.0)
	var rng = RandomNumberGenerator.new()
	rng.randomize()
	for i in count:
		# sqrt para distribución más uniforme en área
		var r = range_3d * sqrt(rng.randf()) * 0.98
		var a = rng.randf_range(-half, half)
		var local = Vector2(sin(a) * r, -cos(a) * r).rotated(mesh_rot)
		pts.append(Vector3(local.x, 0.0, local.y))
	return pts

# Puntos en el arco exterior del cono (borde de impacto)
func _cone_arc_points_3d(range_3d: float, angle_deg: float, count: int, mesh_rot: float = 0.0) -> PackedVector3Array:
	var pts = PackedVector3Array()
	var half = deg_to_rad(angle_deg / 2.0)
	for i in count:
		var t = float(i) / maxf(count - 1.0, 1.0)
		var a = -half + t * half * 2.0
		var local = Vector2(sin(a) * range_3d, -cos(a) * range_3d).rotated(mesh_rot)
		pts.append(Vector3(local.x, 0.05, local.y))
	return pts

# Anillo 2D del cono (borde exterior) para el fallback plano
func _get_cone_ring_points(inner_radius: float, outer_radius: float, angle_degrees: float) -> PackedVector2Array:
	var points = PackedVector2Array()
	var angle_rad = deg_to_rad(angle_degrees)
	var half_angle = angle_rad / 2.0
	var steps = 20
	for i in range(steps + 1):
		var ang = -half_angle + (float(i) / steps) * angle_rad
		points.append(Vector2(cos(ang), sin(ang)) * outer_radius)
	for i in range(steps, -1, -1):
		var ang = -half_angle + (float(i) / steps) * angle_rad
		points.append(Vector2(cos(ang), sin(ang)) * inner_radius)
	return points

# Malla de cono CONFORMANTE densa: subdivide radialmente para no atravesar lomas interiores
func _make_cone_mesh_conforming(center_2d: Vector2, range_val_2d: float, angle_deg: float, enemy_rot: float, map_node) -> ArrayMesh:
	var half_angle = deg_to_rad(angle_deg / 2.0)
	var total_angle = deg_to_rad(angle_deg)
	var segs_ang = 24
	var segs_rad = 5 # anillos radiales (0 = apex)
	var s_factor = map_node.scale_factor if is_instance_valid(map_node) and "scale_factor" in map_node else 0.02
	var cz = map_node.correction_z if is_instance_valid(map_node) and "correction_z" in map_node else 1.41421356
	var h_center = _sample_terrain_height(center_2d, map_node)
	var eps = 0.45 # levantar bastante para que no se entierre en picos intermedios no muestreados
	# Para lomas muy empinadas, añadir margen según variación máxima muestreada
	var max_abs_delta: float = 0.0
	var st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Pre-muestrear alturas en grilla para calcular variación y para reutilizar
	for ri in range(segs_rad):
		var r1 = range_val_2d * (float(ri) / segs_rad)
		var r2 = range_val_2d * (float(ri+1) / segs_rad)
		for ai in range(segs_ang):
			var a1 = -half_angle + (float(ai) / segs_ang) * total_angle
			var a2 = -half_angle + (float(ai+1) / segs_ang) * total_angle
			var off_a1_r1 = Vector2(sin(a1) * r1, -cos(a1) * r1).rotated(enemy_rot)
			var off_a2_r1 = Vector2(sin(a2) * r1, -cos(a2) * r1).rotated(enemy_rot)
			var off_a1_r2 = Vector2(sin(a1) * r2, -cos(a1) * r2).rotated(enemy_rot)
			var off_a2_r2 = Vector2(sin(a2) * r2, -cos(a2) * r2).rotated(enemy_rot)
			var w_a1_r1 = center_2d + off_a1_r1
			var w_a2_r1 = center_2d + off_a2_r1
			var w_a1_r2 = center_2d + off_a1_r2
			var w_a2_r2 = center_2d + off_a2_r2
			var h_a1_r1 = _sample_terrain_height(w_a1_r1, map_node)
			var h_a2_r1 = _sample_terrain_height(w_a2_r1, map_node)
			var h_a1_r2 = _sample_terrain_height(w_a1_r2, map_node)
			var h_a2_r2 = _sample_terrain_height(w_a2_r2, map_node)
			max_abs_delta = max(max_abs_delta, abs(h_a1_r1 - h_center))
			max_abs_delta = max(max_abs_delta, abs(h_a2_r1 - h_center))
			max_abs_delta = max(max_abs_delta, abs(h_a1_r2 - h_center))
			max_abs_delta = max(max_abs_delta, abs(h_a2_r2 - h_center))
			var p_a1_r1 = Vector3(off_a1_r1.x * s_factor, (h_a1_r1 - h_center) + eps, off_a1_r1.y * s_factor * cz)
			var p_a2_r1 = Vector3(off_a2_r1.x * s_factor, (h_a2_r1 - h_center) + eps, off_a2_r1.y * s_factor * cz)
			var p_a1_r2 = Vector3(off_a1_r2.x * s_factor, (h_a1_r2 - h_center) + eps, off_a1_r2.y * s_factor * cz)
			var p_a2_r2 = Vector3(off_a2_r2.x * s_factor, (h_a2_r2 - h_center) + eps, off_a2_r2.y * s_factor * cz)
			if ri == 0:
				# Fan desde apex (r1=0 => p_a1_r1 == p_a2_r1 == apex)
				st.set_normal(Vector3.UP)
				st.add_vertex(p_a1_r1) # apex
				st.set_normal(Vector3.UP)
				st.add_vertex(p_a1_r2)
				st.set_normal(Vector3.UP)
				st.add_vertex(p_a2_r2)
			else:
				# Quad en dos triángulos
				st.set_normal(Vector3.UP)
				st.add_vertex(p_a1_r1)
				st.set_normal(Vector3.UP)
				st.add_vertex(p_a2_r1)
				st.set_normal(Vector3.UP)
				st.add_vertex(p_a2_r2)
				st.set_normal(Vector3.UP)
				st.add_vertex(p_a1_r1)
				st.set_normal(Vector3.UP)
				st.add_vertex(p_a2_r2)
				st.set_normal(Vector3.UP)
				st.add_vertex(p_a1_r2)
	if max_abs_delta > 4.0 and _sample_log_count < 4:
		print("[CONE_CONFORM] center=", center_2d, " range=", range_val_2d, " maxDelta=", max_abs_delta, " h_center=", h_center)
	return st.commit()

func _make_circle_disc_conforming(center_2d: Vector2, radius_2d: float, map_node) -> ArrayMesh:
	var segs_ang = 32
	var segs_rad = 6
	var s_factor = map_node.scale_factor if is_instance_valid(map_node) and "scale_factor" in map_node else 0.02
	var cz = map_node.correction_z if is_instance_valid(map_node) and "correction_z" in map_node else 1.41421356
	var h_center = _sample_terrain_height(center_2d, map_node)
	var eps = 0.45
	var st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ri in range(segs_rad):
		var r1 = radius_2d * (float(ri) / segs_rad)
		var r2 = radius_2d * (float(ri+1) / segs_rad)
		for ai in range(segs_ang):
			var ang1 = (float(ai) / segs_ang) * TAU
			var ang2 = (float(ai+1) / segs_ang) * TAU
			var off_a1_r1 = Vector2(cos(ang1), sin(ang1)) * r1
			var off_a2_r1 = Vector2(cos(ang2), sin(ang2)) * r1
			var off_a1_r2 = Vector2(cos(ang1), sin(ang1)) * r2
			var off_a2_r2 = Vector2(cos(ang2), sin(ang2)) * r2
			var h_a1_r1 = _sample_terrain_height(center_2d + off_a1_r1, map_node)
			var h_a2_r1 = _sample_terrain_height(center_2d + off_a2_r1, map_node)
			var h_a1_r2 = _sample_terrain_height(center_2d + off_a1_r2, map_node)
			var h_a2_r2 = _sample_terrain_height(center_2d + off_a2_r2, map_node)
			var p_a1_r1 = Vector3(off_a1_r1.x * s_factor, (h_a1_r1 - h_center) + eps, off_a1_r1.y * s_factor * cz)
			var p_a2_r1 = Vector3(off_a2_r1.x * s_factor, (h_a2_r1 - h_center) + eps, off_a2_r1.y * s_factor * cz)
			var p_a1_r2 = Vector3(off_a1_r2.x * s_factor, (h_a1_r2 - h_center) + eps, off_a1_r2.y * s_factor * cz)
			var p_a2_r2 = Vector3(off_a2_r2.x * s_factor, (h_a2_r2 - h_center) + eps, off_a2_r2.y * s_factor * cz)
			if ri == 0:
				st.set_normal(Vector3.UP)
				st.add_vertex(p_a1_r1)
				st.set_normal(Vector3.UP)
				st.add_vertex(p_a1_r2)
				st.set_normal(Vector3.UP)
				st.add_vertex(p_a2_r2)
			else:
				st.set_normal(Vector3.UP)
				st.add_vertex(p_a1_r1)
				st.set_normal(Vector3.UP)
				st.add_vertex(p_a2_r1)
				st.set_normal(Vector3.UP)
				st.add_vertex(p_a2_r2)
				st.set_normal(Vector3.UP)
				st.add_vertex(p_a1_r1)
				st.set_normal(Vector3.UP)
				st.add_vertex(p_a2_r2)
				st.set_normal(Vector3.UP)
				st.add_vertex(p_a1_r2)
	return st.commit()

func _generate_decal_texture_circle(size: int = 256) -> ImageTexture:
	var img = Image.create(size, size, false, Image.FORMAT_RGBA8)
	var center = Vector2(float(size) / 2.0, float(size) / 2.0)
	var radius = size * 0.48
	for y in size:
		for x in size:
			var d = Vector2(x, y).distance_to(center)
			var a = 0.0
			if d <= radius:
				var rim = 1.0 - clamp((d - radius*0.88)/ (radius*0.12), 0.0, 1.0)
				a = 0.65 * rim * (1.0 - pow(clamp(d/radius,0,1), 2.5))
				# borde más marcado
				if d > radius*0.92:
					a = 0.85
			img.set_pixel(x, y, Color(1,1,1, a))
	var tex = ImageTexture.create_from_image(img)
	return tex

func _generate_decal_texture_cone(size: int = 256, angle_deg: float = 60.0) -> ImageTexture:
	var img = Image.create(size, size, false, Image.FORMAT_RGBA8)
	img.fill(Color(0,0,0,0))
	var center = Vector2(float(size) / 2.0, float(size - 1)) # apex abajo centro
	var half = deg_to_rad(angle_deg/2.0)
	var max_r = size * 0.95
	for y in size:
		for x in size:
			var p = Vector2(x,y) - center
			var dist = p.length()
			if dist < 1.0 or dist > max_r:
				continue
			var ang = atan2(p.x, -p.y) # 0 es arriba (-Y)
			if abs(ang) <= half + 0.02:
				var edge = abs(ang) - half
				var alpha = 0.55
				if edge > 0:
					alpha *= clamp(1.0 - edge/0.25, 0.0, 1.0)
				# fade por distancia cerca apex
				var d_alpha = clamp((dist - 8.0)/ max_r, 0.0, 1.0)
				alpha *= d_alpha
				# borde exterior más brillante
				if abs(ang) > half - 0.08 or dist > max_r*0.92:
					alpha = 0.9
				img.set_pixel(x, y, Color(1,1,1, alpha))
	var tex = ImageTexture.create_from_image(img)
	return tex

func _create_decal_node(pos_3d: Vector3, size_3d: Vector3, tex: Texture2D, col: Color, energy: float, fade: float = 0.3) -> Decal:
	var d = Decal.new()
	d.size = size_3d
	d.texture_albedo = tex
	d.texture_emission = tex
	d.modulate = col
	d.emission_energy = energy
	d.upper_fade = fade
	d.lower_fade = fade
	d.normal_fade = 0.2
	d.cull_mask = 1 # capa 0 / vis-layer
	d.position = pos_3d
	# Decal proyecta en -Y por defecto: no rotar (Y-up). Altura del AABB cubre relieve => Y grande
	return d

# Helper genérico: eleva Node3D al terreno y hace discos conformantes, anillos con no_depth_test
func _conform_ground_node(root: Node3D, center_2d: Vector2, radius_2d: float):
	var map_node = get_tree().get_first_node_in_group("map")
	if not is_instance_valid(map_node) or not is_instance_valid(map_node.get("terrain_node")):
		return
	if not is_instance_valid(root):
		return
	var h = _sample_terrain_height(center_2d, map_node)
	# Elevar root justo por encima del terreno (eps 0.05 base). Si root ya está en altura, ajustar.
	# Detectar si root es hijo de sub_viewport (world pos) o de world_root (local offset)
	var is_world = root.get_parent() and root.get_parent().name == "SubViewport" or root.get_parent() is SubViewport or (is_instance_valid(map_node.sub_viewport) and root.get_parent() == map_node.sub_viewport)
	if is_world:
		var s = map_node.scale_factor if "scale_factor" in map_node else 0.02
		var cz = map_node.correction_z if "correction_z" in map_node else 1.41421356
		root.position = Vector3(center_2d.x * s, h + 0.05, center_2d.y * s * cz)
		# Si es mundo, reemplazar cilindros internos
		for child in root.get_children():
			if child is MeshInstance3D and child.mesh is CylinderMesh:
				var cyl = child.mesh as CylinderMesh
				# Reemplazar por disco conformante del mismo radio (usar radius_2d si provisto, sino derivar de cyl)
				var rad = radius_2d if radius_2d > 0.01 else cyl.top_radius / (map_node.scale_factor if "scale_factor" in map_node else 0.02)
				var disc = _make_circle_disc_conforming(center_2d, rad, map_node)
				child.mesh = disc
				if child.material_override is StandardMaterial3D:
					child.material_override.no_depth_test = true
					child.material_override.render_priority = 2
					child.material_override.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			elif child is MeshInstance3D and child.material_override is StandardMaterial3D:
				child.material_override.no_depth_test = true
				child.material_override.render_priority = 2
				child.material_override.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	else:
		# Local a world_root (offset relativo)
		# root.position.y debe ser delta respecto base_y
		root.position.y = h - _attack_vfx_base_y() + 0.05
		for child in root.get_children():
			if child is MeshInstance3D and child.mesh is CylinderMesh:
				var cyl = child.mesh as CylinderMesh
				var rad = radius_2d if radius_2d > 0.01 else cyl.top_radius / (map_node.scale_factor if "scale_factor" in map_node else 0.02)
				var disc = _make_circle_disc_conforming(center_2d, rad, map_node)
				child.mesh = disc
				if child.material_override is StandardMaterial3D:
					child.material_override.no_depth_test = true
					child.material_override.render_priority = 2
					child.material_override.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			elif child is MeshInstance3D and child.material_override is StandardMaterial3D:
				child.material_override.no_depth_test = true
				child.material_override.render_priority = 2
				child.material_override.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			# Recursivo para rings dentro de rings
			for sub in child.get_children():
				if sub is MeshInstance3D and sub.material_override is StandardMaterial3D:
					sub.material_override.no_depth_test = true
					sub.material_override.render_priority = 2
					sub.material_override.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

func _get_cone_points(radius: float, angle_degrees: float) -> PackedVector2Array:
	var points = PackedVector2Array()
	points.append(Vector2.ZERO)
	var angle_rad = deg_to_rad(angle_degrees)
	var half_angle = angle_rad / 2.0
	var steps = 24
	for i in range(steps + 1):
		var ang = -half_angle + (float(i) / steps) * angle_rad
		points.append(Vector2(cos(ang), sin(ang)) * radius)
	points.append(Vector2.ZERO)
	return points

func _get_ring_points(inner_radius: float, outer_radius: float) -> PackedVector2Array:
	var points = PackedVector2Array()
	var steps = 32
	# Bucle exterior (horario)
	for i in range(steps + 1):
		var ang = (float(i) / steps) * TAU
		points.append(Vector2(cos(ang), sin(ang)) * outer_radius)
	# Bucle interior (antihorario)
	for i in range(steps + 1):
		var ang = (1.0 - float(i) / steps) * TAU
		points.append(Vector2(cos(ang), sin(ang)) * inner_radius)
	return points

func _get_circle_outline_points(radius: float) -> PackedVector2Array:
	var points = PackedVector2Array()
	var steps = 32
	for i in range(steps + 1):
		var ang = (float(i) / steps) * TAU
		points.append(Vector2(cos(ang), sin(ang)) * radius)
	return points

func _on_boss_colors_start(data: Dictionary):
	if typeof(data) != TYPE_DICTIONARY: return
	var boss_id = str(data.get("bossId", ""))
	var boss_color = str(data.get("bossColor", ""))
	var player_colors = data.get("playerColors", {})
	
	# Aplicar aura de color al boss
	var boss_node = enemies.get(boss_id)
	if is_instance_valid(boss_node):
		boss_node.set_meta("boss_color", boss_color)
		if boss_node.has_method("apply_color_aura"):
			boss_node.apply_color_aura(boss_color)
		
	# Aplicar aura de color a cada jugador correspondiente
	for socket_id in player_colors.keys():
		var p_color = player_colors[socket_id]
		# Buscar si es el jugador local
		if is_instance_valid(world) and is_instance_valid(world.local_player) and world.local_player.entity_id == socket_id:
			world.local_player.set_meta("my_color", p_color)
			if world.local_player.has_method("apply_color_aura"):
				world.local_player.apply_color_aura(p_color)
		# O si es un jugador remoto
		elif remote_players.has(socket_id):
			var rp = remote_players[socket_id]
			if is_instance_valid(rp):
				rp.set_meta("my_color", p_color)
				if rp.has_method("apply_color_aura"):
					rp.apply_color_aura(p_color)

func _on_boss_colors_end(data: Dictionary):
	if typeof(data) != TYPE_DICTIONARY: return
	var boss_id = str(data.get("bossId", ""))
	
	# Remover aura del boss
	var boss_node = enemies.get(boss_id)
	if is_instance_valid(boss_node):
		if boss_node.has_meta("boss_color"):
			boss_node.remove_meta("boss_color")
		if boss_node.has_method("remove_color_aura"):
			boss_node.remove_color_aura()
		
	# Remover aura del jugador local
	if is_instance_valid(world) and is_instance_valid(world.local_player):
		if world.local_player.has_meta("my_color"):
			world.local_player.remove_meta("my_color")
		if world.local_player.has_method("remove_color_aura"):
			world.local_player.remove_color_aura()
			
	# Remover aura de todos los jugadores remotos
	for rp in remote_players.values():
		if is_instance_valid(rp):
			if rp.has_meta("my_color"):
				rp.remove_meta("my_color")
			if rp.has_method("remove_color_aura"):
				rp.remove_color_aura()

func resolve_player_node_by_id(socket_id: String) -> Node2D:
	if socket_id == "":
		return null
	if is_instance_valid(world) and is_instance_valid(world.local_player):
		var local_id: String = str(NetworkManager.my_socket_id) if NetworkManager else ""
		var lp_eid: String = str(world.local_player.get("entity_id")) if world.local_player.get("entity_id") != null else ""
		if socket_id == local_id or (lp_eid != "" and socket_id == lp_eid):
			return world.local_player
	if remote_players.has(socket_id):
		var rp = remote_players[socket_id]
		if is_instance_valid(rp):
			return rp
	return null

func _on_taunt_event(data: Dictionary):
	if typeof(data) != TYPE_DICTIONARY: return
	var caster_id: String = str(data.get("casterId", ""))
	var epicenter: Vector2 = Vector2(data.get("x", 0.0), data.get("y", 0.0))
	var radius: float = float(data.get("radius", 220.0))
	var duration: float = float(data.get("duration", 4000.0))
	var affected_ids = data.get("affectedEnemies", [])

	# Activar de inmediato el vínculo 3D en cada enemigo confirmado por el servidor
	var dur_sec: float = maxf(0.2, duration / 1000.0)
	for eid in affected_ids:
		var en = enemies.get(str(eid))
		if is_instance_valid(en) and en.has_method("set_taunt_target"):
			en.set_taunt_target(caster_id, dur_sec)

	# VFX 3D volumétrico de Provocación en el SubViewport centrado a la altura de la nave (no en el piso)
	var map_node = get_tree().get_first_node_in_group("map")
	var sub_vp = map_node.sub_viewport if is_instance_valid(map_node) and map_node.get("sub_viewport") != null else null
	var prov_scene: PackedScene = load("res://VFX/scenes/VFX_Provocacion.tscn") as PackedScene
	if is_instance_valid(sub_vp) and prov_scene:
		var pvfx = VFXSystem.get_vfx_from_pool(prov_scene) if VFXSystem else prov_scene.instantiate()
		if is_instance_valid(pvfx):
			var sf: float = float(map_node.scale_factor) if "scale_factor" in map_node else 0.02
			var cz: float = float(map_node.correction_z) if "correction_z" in map_node else 1.41421356
			var caster_node: Node2D = resolve_player_node_by_id(caster_id)
			var ship_y: float = 1.15
			var spawn_pos_3d: Vector3 = Vector3(epicenter.x * sf, ship_y, epicenter.y * sf * cz)
			if is_instance_valid(caster_node):
				var caster_root = caster_node.get("world_root_3d")
				if caster_root is Node3D and is_instance_valid(caster_root):
					var c_pos3d: Vector3 = (caster_root as Node3D).global_position
					ship_y = c_pos3d.y
					if epicenter.distance_to(caster_node.global_position) < 40.0:
						spawn_pos_3d = c_pos3d
					else:
						spawn_pos_3d = Vector3(epicenter.x * sf, ship_y, epicenter.y * sf * cz)
			pvfx.position = spawn_pos_3d
			sub_vp.add_child(pvfx)
			if pvfx.has_method("set_range_px"):
				pvfx.set_range_px(radius, sf, cz)
			if pvfx.has_method("play_aura"):
				pvfx.play_aura()
			var tw_p = pvfx.create_tween()
			tw_p.tween_interval(1.35)
			tw_p.tween_callback(func():
				if is_instance_valid(pvfx):
					if VFXSystem:
						VFXSystem.recycle_vfx_to_pool(pvfx)
					else:
						pvfx.queue_free()
			)

func _clear_enemy_firing_meta(enemy_id: String):
	if is_instance_valid(world) and world.enemies.has(enemy_id):
		var enemy = world.enemies[enemy_id]
		if is_instance_valid(enemy) and enemy.has_meta("is_firing"):
			enemy.remove_meta("is_firing")

func _clear_enemy_casting_meta(enemy_id: String):
	var enemy = null
	if is_instance_valid(world) and world.enemies.has(enemy_id):
		enemy = world.enemies[enemy_id]
	elif enemies.has(enemy_id):
		enemy = enemies[enemy_id]
	if is_instance_valid(enemy) and enemy.has_meta("is_casting"):
		enemy.remove_meta("is_casting")

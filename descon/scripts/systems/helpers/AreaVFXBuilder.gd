class_name AreaVFXBuilder
extends RefCounted

# ============================================================
# Constructores de VFX de áreas activas y definitivas 3D/2D:
# Resurrección, Vórtice, Paleta/Copos de Hielo, Regen Alfa,
# Baliza Curativa, Nube de Humo, Shockwave de Definitivas,
# Vínculo Vital y Barrera de Viento.
# Extraído de EntityManager.gd.
# ============================================================

const _TerrainMesh = preload("res://scripts/systems/helpers/TerrainConformingMesh.gd")
const VFX_SHIELD_GREEN_SCENE = "res://VFX/scenes/shields/VFX_Shield_green.tscn"
const BEACON_3D_SCRIPT = preload("res://VFX/scripts/procedural/Beacon3D.gd")

static var _frost_flake_tex: Texture2D = null
static var _ult_disc_mesh: CylinderMesh = null
static var _ult_ring_mesh: TorusMesh = null
static var _ult_disc_mat_template: StandardMaterial3D = null
static var _ult_ring_mat_template: StandardMaterial3D = null


static func ensure_ult_shockwave_static_cache() -> void:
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


static func frost_speed_palette(speed: float) -> Dictionary:
	var mist := Color(0.55, 0.82, 1.0)
	var core := Color(0.9, 0.97, 1.0)
	var ground := Color(0.5, 0.78, 1.0)
	var glint := Color(0.85, 0.96, 1.0)
	if speed > 450.0:
		return {"mist": mist, "core": core, "ground": ground, "glint": glint, "propulsion": true, "mist_vel": 55.0, "glint_amount": 16, "special": true}
	elif speed > 400.0:
		return {"mist": mist, "core": core, "ground": ground, "glint": glint, "propulsion": true, "mist_vel": 45.0, "glint_amount": 10, "special": false}
	elif speed > 350.0:
		return {"mist": mist, "core": core, "ground": ground, "glint": glint, "propulsion": true, "mist_vel": 35.0, "glint_amount": 8, "special": false}
	elif speed > 300.0:
		return {"mist": mist, "core": core, "ground": ground, "glint": glint, "propulsion": false, "mist_vel": 12.0, "glint_amount": 7, "special": false}
	else:
		return {"mist": mist, "core": core, "ground": ground, "glint": glint, "propulsion": false, "mist_vel": 10.0, "glint_amount": 6, "special": false}


static func ice_std_mat(albedo: Color, tex: Texture2D, additive: bool, unshaded: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if additive else BaseMaterial3D.BLEND_MODE_MIX
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if tex != null:
		m.albedo_texture = tex
	m.albedo_color = albedo
	m.vertex_color_use_as_albedo = true
	return m


static func frost_flake_texture() -> Texture2D:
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


static func fade_ice_mats(node: Node, v: float) -> void:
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


static func spawn_resurreccion_vfx(em: Node, id, pos, radius, data = {}) -> void:
	if em.active_areas.has(id):
		return
	var current_map = em.get_tree().get_first_node_in_group("map")
	if not is_instance_valid(current_map) or not current_map.get("sub_viewport"):
		return
	var sub_vp = current_map.sub_viewport
	var s_factor = current_map.scale_factor if "scale_factor" in current_map else 0.02
	var correction_z = current_map.correction_z if "correction_z" in current_map else 1.41421356

	if em._vfx_resurrection_beam_scene == null:
		em._vfx_resurrection_beam_scene = load("res://VFX/scenes/VFX_Resurrection_Beam.tscn") as PackedScene
	var beam = VFXSystem.get_vfx_from_pool(em._vfx_resurrection_beam_scene)
	if not is_instance_valid(beam):
		return

	var h_g: float = 0.0
	if is_instance_valid(current_map.get("terrain_node")):
		h_g = _TerrainMesh.sample_terrain_height(pos, current_map)

	beam.name = id
	beam.visible = true
	beam.scale = Vector3.ONE
	beam.position = Vector3(pos.x * s_factor, h_g + 0.05, pos.y * s_factor * correction_z)
	sub_vp.add_child(beam)
	em.active_areas[id] = beam

	var rad_px: float = maxf(float(data.get("radius", radius)), 60.0)
	if beam.has_method("set_radius_px"):
		beam.set_radius_px(rad_px, s_factor, correction_z)
	if beam.has_method("play_beam"):
		beam.play_beam()

	var tw: Tween = beam.create_tween()
	tw.tween_interval(3.2)
	tw.tween_callback(func():
		if is_instance_valid(em) and em.active_areas.has(id) and em.active_areas[id] == beam:
			em.active_areas.erase(id)
			if is_instance_valid(beam):
				if beam.has_meta("pool_scene_path"):
					VFXSystem.recycle_vfx_to_pool(beam)
				else:
					beam.queue_free()
	)


static func spawn_vortex_vfx(em: Node, id, pos, radius, data) -> void:
	if em.active_areas.has(id):
		return

	var container = Node2D.new()
	container.name = id
	container.z_index = 5
	if is_instance_valid(em.world) and is_instance_valid(em.world.entities_node):
		em.world.entities_node.add_child(container)

	var proj_pos = em._get_projected_position(pos)
	container.global_position = proj_pos
	em.active_areas[id] = container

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


static func spawn_alpha_regen_vfx(em: Node, id, pos, _radius, _data) -> void:
	if em.active_areas.has(id):
		return
	var current_map = em.get_tree().get_first_node_in_group("map")
	if not is_instance_valid(current_map) or not current_map.get("sub_viewport"):
		return
	var sub_vp = current_map.sub_viewport
	var s_factor = current_map.scale_factor if "scale_factor" in current_map else 0.02
	var correction_z = current_map.correction_z if "correction_z" in current_map else 1.41421356

	var vfx = VFXSystem.get_vfx_from_pool(VFX_SHIELD_GREEN_SCENE)
	if not is_instance_valid(vfx):
		return
	vfx.name = id
	vfx.visible = true
	vfx.position = Vector3(pos.x * s_factor, 1.5, pos.y * s_factor * correction_z)
	vfx.scale = Vector3(0.325, 0.325, 0.325)

	sub_vp.add_child(vfx)
	em.active_areas[id] = vfx

	var anim = vfx.get_node_or_null("AnimationPlayer")
	if anim and anim.has_animation("start_animation"):
		anim.stop()
		anim.play("start_animation")


static func spawn_heal_beacon_vfx(em: Node, id, pos, _radius, _data = {}) -> void:
	if em.active_areas.has(id):
		return
	var current_map = em.get_tree().get_first_node_in_group("map")
	if not is_instance_valid(current_map) or not current_map.get("sub_viewport"):
		return
	var s_factor = current_map.scale_factor if "scale_factor" in current_map else 0.02
	var correction_z = current_map.correction_z if "correction_z" in current_map else 1.41421356
	var sub_vp = current_map.sub_viewport
	var h_b = 0.0
	if is_instance_valid(current_map.get("terrain_node")):
		h_b = _TerrainMesh.sample_terrain_height(pos, current_map)
	var beacon = BEACON_3D_SCRIPT.new()
	beacon.name = id
	beacon._scale_factor = s_factor
	beacon._z_correction = correction_z
	beacon._heal_radius_2d = float(_data.get("radius", 200.0))
	beacon.range_px = beacon._heal_radius_2d
	beacon.position = Vector3(pos.x * s_factor, h_b + 0.05, pos.y * s_factor * correction_z)
	sub_vp.add_child(beacon)
	em.active_areas[id] = beacon


static func spawn_smoke_cloud(em: Node, id, pos, radius, _data = {}) -> void:
	if em.active_areas.has(id):
		return
	var current_map = em.get_tree().get_first_node_in_group("map")
	if not is_instance_valid(current_map) or not current_map.get("sub_viewport"):
		return
	var s_factor = current_map.scale_factor if "scale_factor" in current_map else 0.02
	var correction_z = current_map.correction_z if "correction_z" in current_map else 1.41421356
	var sub_vp = current_map.sub_viewport

	if em._vfx_smoke_storm_scene == null:
		em._vfx_smoke_storm_scene = load("res://VFX/scenes/VFX_Smoke_Storm.tscn") as PackedScene
	var smoke = VFXSystem.get_vfx_from_pool(em._vfx_smoke_storm_scene)
	if not is_instance_valid(smoke):
		return
	var h_g: float = 0.0
	if is_instance_valid(current_map.get("terrain_node")):
		h_g = _TerrainMesh.sample_terrain_height(pos, current_map)
	smoke.name = id
	smoke.visible = true
	smoke.position = Vector3(pos.x * s_factor, h_g + 0.05, pos.y * s_factor * correction_z)
	sub_vp.add_child(smoke)
	em.active_areas[id] = smoke

	var rad_px: float = maxf(float(radius), 60.0)
	if smoke.has_method("set_radius_px"):
		smoke.set_radius_px(rad_px, s_factor, correction_z)

	smoke.scale = Vector3(0.08, 0.08, 0.08)
	var tw = smoke.create_tween().set_parallel(true)
	tw.tween_property(smoke, "scale", Vector3.ONE, 0.38).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


static func spawn_ultimate_shockwave_3d(em: Node, emisor_node, range_px: float, ult_effect: String, ult_data: Dictionary = {}) -> void:
	if not is_instance_valid(emisor_node):
		return
	var current_map = em.get_tree().get_first_node_in_group("map")
	var sub_vp = current_map.get("sub_viewport") if is_instance_valid(current_map) else null
	var parent_3d: Node = sub_vp if is_instance_valid(sub_vp) else emisor_node.get("world_root_3d")
	if not is_instance_valid(parent_3d):
		return
	var s_factor: float = current_map.scale_factor if is_instance_valid(current_map) and "scale_factor" in current_map else 0.02
	var correction_z: float = current_map.correction_z if is_instance_valid(current_map) and "correction_z" in current_map else 1.41421356
	var target_r3d: float = maxf(range_px, 140.0) * s_factor
	var base_y: float = em._attack_vfx_base_y() + 0.05
	var emisor_2d: Vector2 = emisor_node.global_position

	if ult_effect == "temporal_overclock":
		return

	if ult_effect == "phantom_surge":
		if range_px > 0.0:
			if em._vfx_ult_phantom_scene == null:
				em._vfx_ult_phantom_scene = load("res://VFX/scenes/VFX_Ult_PhantomSurge.tscn") as PackedScene
			var ph_aura = VFXSystem.get_vfx_from_pool(em._vfx_ult_phantom_scene)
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

	if ult_effect == "execution_strike":
		if em._vfx_ult_execution_scene == null:
			em._vfx_ult_execution_scene = load("res://VFX/scenes/VFX_Ult_ExecutionStrike.tscn") as PackedScene
		var exec_vfx = VFXSystem.get_vfx_from_pool(em._vfx_ult_execution_scene)
		if is_instance_valid(exec_vfx):
			var ship_y_ex: float = base_y
			if is_instance_valid(emisor_node.get("world_root_3d")):
				ship_y_ex = emisor_node.world_root_3d.position.y
			var tgt_x: float = float(ult_data.get("posX", emisor_2d.x))
			var tgt_y: float = float(ult_data.get("posY", emisor_2d.y))
			var target_world_pos: Vector3 = Vector3(tgt_x * s_factor, ship_y_ex, tgt_y * s_factor * correction_z)
			var caster_world_pos: Vector3 = Vector3(emisor_2d.x * s_factor, ship_y_ex, emisor_2d.y * s_factor * correction_z)
			var exec_missing: float = float(ult_data.get("execMissingPct", 0.5))
			parent_3d.add_child(exec_vfx)
			if parent_3d == sub_vp:
				exec_vfx.position = target_world_pos
			else:
				exec_vfx.position = Vector3((tgt_x - emisor_2d.x) * s_factor, ship_y_ex - emisor_node.world_root_3d.position.y, (tgt_y - emisor_2d.y) * s_factor * correction_z)
			var has_beam: bool = Vector2(tgt_x - emisor_2d.x, tgt_y - emisor_2d.y).length() > 12.0
			if exec_vfx.has_method("play_strike"):
				exec_vfx.play_strike(correction_z, has_beam, caster_world_pos, target_world_pos, exec_missing)
			elif exec_vfx.has_method("play_aura"):
				exec_vfx.play_aura()
			var tw_exec := exec_vfx.create_tween()
			tw_exec.tween_interval(1.1)
			tw_exec.tween_callback(func():
				if is_instance_valid(exec_vfx):
					VFXSystem.recycle_vfx_to_pool(exec_vfx)
			)
		return

	if ult_effect == "vital_bloom" or ult_effect == "purify_sanctuary" or ult_effect == "disruptor_pulse" or ult_effect == "fortress_pulse" or ult_effect == "overload_burst":
		var aura_scene: PackedScene = null
		if ult_effect == "vital_bloom":
			if em._vfx_ult_bloom_scene == null:
				em._vfx_ult_bloom_scene = load("res://VFX/scenes/VFX_UltAura_VitalBloom.tscn") as PackedScene
			aura_scene = em._vfx_ult_bloom_scene
		elif ult_effect == "purify_sanctuary":
			if em._vfx_ult_sanctuary_scene == null:
				em._vfx_ult_sanctuary_scene = load("res://VFX/scenes/VFX_UltAura_PurifySanctuary.tscn") as PackedScene
			aura_scene = em._vfx_ult_sanctuary_scene
		elif ult_effect == "fortress_pulse":
			if em._vfx_ult_fortress_scene == null:
				em._vfx_ult_fortress_scene = load("res://VFX/scenes/VFX_UltAura_FortressPulse.tscn") as PackedScene
			aura_scene = em._vfx_ult_fortress_scene
		elif ult_effect == "overload_burst":
			if em._vfx_ult_overload_scene == null:
				em._vfx_ult_overload_scene = load("res://VFX/scenes/VFX_UltAura_OverloadBurst.tscn") as PackedScene
			aura_scene = em._vfx_ult_overload_scene
		else:
			if em._vfx_ult_disruptor_scene == null:
				em._vfx_ult_disruptor_scene = load("res://VFX/scenes/VFX_UltAura_DisruptorPulse.tscn") as PackedScene
			aura_scene = em._vfx_ult_disruptor_scene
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

	ensure_ult_shockwave_static_cache()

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


static func spawn_vital_link_vfx(em: Node, id: String, data: Dictionary) -> void:
	if em.active_areas.has(id):
		return

	var container = Node2D.new()
	container.name = id
	if is_instance_valid(em.world) and is_instance_valid(em.world.entities_node):
		em.world.entities_node.add_child(container)
	em.active_areas[id] = container

	container.set_meta("type", "VITAL_LINK")
	container.set_meta("ownerId", str(data.get("ownerId", "")))
	container.set_meta("targetId", str(data.get("targetId", "")))
	container.set_meta("pulse_timer", 0.0)
	container.set_meta("bolt_timer", 0.0)
	container.set_meta("bolt_seed", randi())

	var break_range = float(data.get("radius", 500.0))
	container.set_meta("radius", break_range)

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


static func spawn_wind_barrier_vfx(em: Node, id, pos, _radius, _data = {}) -> void:
	if em.active_areas.has(id):
		return
	var current_map = em.get_tree().get_first_node_in_group("map")
	if not is_instance_valid(current_map) or not current_map.get("sub_viewport"):
		return
	var s_factor = current_map.scale_factor if "scale_factor" in current_map else 0.02
	var correction_z = current_map.correction_z if "correction_z" in current_map else 1.41421356
	var sub_vp = current_map.sub_viewport

	var angle = float(_data.get("angle", 0.0))
	var width = float(_data.get("radius", _data.get("width", 150)))

	if em._vfx_wind_barrier_scene == null:
		em._vfx_wind_barrier_scene = load("res://VFX/scenes/VFX_Wind_Barrier.tscn") as PackedScene
	var barrier = VFXSystem.get_vfx_from_pool(em._vfx_wind_barrier_scene)
	if not is_instance_valid(barrier):
		return

	var barrier_y: float = em._attack_vfx_base_y() + 0.3
	if is_instance_valid(current_map.get("terrain_node")):
		barrier_y = maxf(em._attack_vfx_base_y() + 0.3, _TerrainMesh.sample_terrain_height(pos, current_map) + 1.85)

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
	em.active_areas[id] = barrier

	if barrier.has_method("set_width_px"):
		barrier.set_width_px(width, s_factor)

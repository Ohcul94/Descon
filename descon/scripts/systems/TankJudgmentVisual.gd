extends Node2D
# TankJudgmentVisual.gd (v903.2 - El Juicio del Coloso - VFX Mejorados)
#
# VFX 3D + fallback 2D:
#   FASE 1 (tank_judgment_start):
#     - Ancla rúnica dorada en el suelo (disco conformante con resplandor radial,
#       anillo exterior pulsante, anillo rúnico rotatorio y aro de progreso).
#     - 8 pilares rúnicos con cristales flotantes + pilar central de doble capa.
#     - Partículas ambientales ascendentes (GPUParticles3D) y luz dinámica (OmniLight3D).
#     - Vínculo principal Ancla <-> Tanque (doble capa + pulsos direccionales de energía,
#       anclado a la posición 3D real de la nave del tanque).
#     - Vínculo secundario sutil Jefe -> Ancla (hilo arcano violeta tenue anclado al 3D
#       del jefe para mostrar qué enemigo canaliza el ancla sin confundirse con el tanque).
#     - Cambio reactivo a carmesí urgente si el tanque sale del ancla o entra un intruso.
#   FASE 2 (tank_judgment_success / tank_judgment_fail):
#     - FALLO: detonación apocalíptica con bola de fuego/plasma, triple onda de choque,
#       pilar de sentencia, estallido de fuego + chispas + humo (GPUParticles3D),
#       pilares rúnicos saliendo disparados, rayos celestiales dobles con explosión
#       individual sobre cada jugador castigado y sacudida de cámara.
#     - ÉXITO: pilar celestial dorado-blanco, doble onda expansiva, lluvia ascendente
#       de chispas doradas y descarga de ruptura sobre el jefe (vulnerabilidad).

const TEX_FIRE := preload("res://VFX/textures/T_VFX_FireBall_s1_alpha.jpg")
const TEX_SPARKS := preload("res://VFX/textures/T_VFX_sparks42.jpg")
const TEX_SPARKLES := preload("res://VFX/textures/T_VFX_SparklesF21.jpg")
const TEX_SMOKE := preload("res://VFX/textures/T_VFX_smoke_1.PNG")
const TEX_GLOW := preload("res://VFX/textures/T_VFX_Glo31.png")

var map_node: Node = null
var enemy_id := ""
var radius := 240.0
var cast_time := 5.0
var anchor_pos := Vector2.ZERO
var boss_pos := Vector2.ZERO
var tank_pos := Vector2.ZERO
var tank_id := ""
var tank_name := ""
var require_alone := true
var party_member_ids: Array[String] = []

var _is_3d := false
var _sf := 0.02
var _cz := 1.41421356

var _phase := "cast"          # cast -> result -> fade
var _warn_elapsed := 0.0
var _elapsed := 0.0
var _freed := false
var _contested := false
var _tank_outside := false
var _result_success := false
var _result_targets: Array[Vector2] = []

var _fx_root: Node3D = null
var _outer_ring: MeshInstance3D = null
var _inner_rune_ring: MeshInstance3D = null
var _fill: MeshInstance3D = null
var _progress_ring: MeshInstance3D = null
var _center_pillar_outer: MeshInstance3D = null
var _center_pillar_core: MeshInstance3D = null
var _anchor_light: OmniLight3D = null
var _ambient_particles: GPUParticles3D = null
var _ambient_ppm: ParticleProcessMaterial = null

# Vínculo Tanque (doble capa + 3 pulsos viajeros) y vínculo sutil Jefe
var _beam_tank_outer: MeshInstance3D = null
var _beam_tank_core: MeshInstance3D = null
var _beam_boss: MeshInstance3D = null
var _tank_pulses: Array[MeshInstance3D] = []

var _runes: Array[Node3D] = []
var _rune_base_y: float = 0.0
var _ally_seals: Dictionary = {} # key (id) -> { root, ring_outer, ring_inner, diamond, sky_beam }
var _label3d: Label3D = null
var _label2d: Label = null

const GOLD := Color(1.0, 0.78, 0.22)
const GOLD_LIGHT := Color(1.0, 0.96, 0.75)
const CRIMSON := Color(1.0, 0.14, 0.08)
const FIRE_ORANGE := Color(1.0, 0.48, 0.10)
const BOSS_TETHER := Color(0.68, 0.36, 1.0)
const VULN_CYAN := Color(0.45, 0.88, 1.0)

# ------------------------------------------------------------------------------
# SETUP
# ------------------------------------------------------------------------------
func setup(p_data: Dictionary, p_map: Node) -> void:
	map_node = p_map
	enemy_id = str(p_data.get("id", ""))
	radius = maxf(40.0, float(p_data.get("radius", 240.0)))
	cast_time = maxf(0.5, float(p_data.get("castTimeMs", 5000.0)) / 1000.0)
	anchor_pos = Vector2(
		float(p_data.get("anchorX", p_data.get("x", 0.0))),
		float(p_data.get("anchorY", p_data.get("y", 0.0)))
	)
	boss_pos = Vector2(float(p_data.get("x", 0.0)), float(p_data.get("y", 0.0)))
	tank_pos = Vector2(float(p_data.get("tankX", 0.0)), float(p_data.get("tankY", 0.0)))
	tank_id = str(p_data.get("tankId", ""))
	tank_name = str(p_data.get("tankName", "Tanque"))
	require_alone = bool(p_data.get("requireAlone", true))
	party_member_ids.clear()
	var raw_party: Array = p_data.get("partyMemberIds", [])
	for pid in raw_party:
		var s := str(pid)
		if s != "" and s != tank_id:
			party_member_ids.append(s)

	global_position = anchor_pos
	_check_3d()

	if _is_3d:
		_build_3d_cast()
	else:
		_build_2d_label()

	# Seguridad: si el servidor no manda resultado, el VFX se libera solo.
	var tw := create_tween()
	tw.tween_interval(cast_time + 4.5)
	tw.tween_callback(_force_free)

func _check_3d() -> void:
	var map: Node = map_node if is_instance_valid(map_node) else get_tree().get_first_node_in_group("map")
	map_node = map
	_is_3d = is_instance_valid(map) and map.get("sub_viewport") != null and is_instance_valid(map.sub_viewport)
	if _is_3d:
		_sf = map.scale_factor if "scale_factor" in map else 0.02
		_cz = map.correction_z if "correction_z" in map else 1.41421356

func _p2d_to_3d(p2d: Vector2, h: float) -> Vector3:
	return Vector3(p2d.x * _sf, h, p2d.y * _sf * _cz)

func _terrain_h(p2d: Vector2, off: float = 0.06) -> float:
	if not is_instance_valid(map_node):
		return off
	var mgr := _get_em()
	if mgr and mgr.has_method("_sample_terrain_height"):
		return mgr._sample_terrain_height(p2d, map_node) + off
	if map_node.has_method("get_terrain_height_at_pos"):
		return map_node.get_terrain_height_at_pos(p2d) + off
	return off

func _entity_3d_pos(node: Node2D, fallback_2d: Vector2, y_offset: float = 0.35) -> Vector3:
	if is_instance_valid(node):
		var wr = node.get("world_root_3d")
		if wr != null and is_instance_valid(wr) and wr is Node3D:
			return (wr as Node3D).global_position + Vector3(0.0, y_offset, 0.0)
		return _p2d_to_3d(node.global_position, _terrain_h(node.global_position) + maxf(0.85, y_offset))
	return _p2d_to_3d(fallback_2d, _terrain_h(fallback_2d) + maxf(0.85, y_offset))

func _get_em() -> Node:
	var wn := get_tree().get_first_node_in_group("world_node")
	if wn and wn.has_node("EntityManager"):
		return wn.get_node("EntityManager")
	return null

func _get_local_player() -> Node2D:
	var mgr := _get_em()
	if mgr:
		var world = mgr.get("world")
		if is_instance_valid(world) and is_instance_valid(world.get("local_player")):
			return world.local_player
	return null

func _trigger_camera_shake(amount: float) -> void:
	var lp := _get_local_player()
	if is_instance_valid(lp) and lp.has_method("apply_shake"):
		lp.apply_shake(amount)

func _local_socket_id() -> String:
	if NetworkManager:
		if "my_socket_id" in NetworkManager and str(NetworkManager.my_socket_id) != "":
			return str(NetworkManager.my_socket_id)
		if "socket_id" in NetworkManager and str(NetworkManager.socket_id) != "":
			return str(NetworkManager.socket_id)
	return ""

func _node_is_tank(n: Node) -> bool:
	if n == null or not is_instance_valid(n):
		return false
	var nid := _player_node_id(n)
	if nid != "" and nid == tank_id:
		return true
	if n.has_meta("socket_id") and str(n.get_meta("socket_id")) == tank_id:
		return true
	var lp := _get_local_player()
	if is_instance_valid(lp) and lp == n:
		var ls := _local_socket_id()
		if ls != "" and ls == tank_id:
			return true
	return false

func _is_node_dead(n: Node) -> bool:
	if n == null or not is_instance_valid(n):
		return true
	if n.get("is_dead") == true:
		return true
	if n.get("current_hp") != null and float(n.get("current_hp")) <= 0.0:
		return true
	return false

func _find_tank_node() -> Node2D:
	var mgr := _get_em()
	if mgr:
		var lp := _get_local_player()
		if is_instance_valid(lp) and _node_is_tank(lp):
			return lp
		if mgr.has_method("_find_remote_player_by_id"):
			var rp = mgr._find_remote_player_by_id(tank_id)
			if is_instance_valid(rp):
				return rp
		if mgr.get("remote_players") != null:
			for rp in mgr.remote_players.values():
				if is_instance_valid(rp) and _node_is_tank(rp):
					return rp
	return null

func _find_enemy_node() -> Node2D:
	var mgr := _get_em()
	if mgr and mgr.get("enemies") != null:
		var en = mgr.enemies.get(enemy_id)
		if is_instance_valid(en):
			return en
	return null

func _player_node_id(n: Node) -> String:
	if n == null or not is_instance_valid(n):
		return ""
	if "entity_id" in n and str(n.entity_id) != "":
		return str(n.entity_id)
	if "db_id" in n and str(n.db_id) != "":
		return str(n.db_id)
	return ""

# ------------------------------------------------------------------------------
# MATERIALES HELPERS
# ------------------------------------------------------------------------------
func _make_mat(color: Color, alpha: float = 1.0, emission: float = 3.0, additive: bool = false, tex: Texture2D = null) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(color.r, color.g, color.b, alpha)
	if tex != null:
		m.albedo_texture = tex
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = emission
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if additive:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.no_depth_test = true
	return m

# ------------------------------------------------------------------------------
# FASE 1: ANCLA
# ------------------------------------------------------------------------------
func _build_2d_label() -> void:
	_label2d = Label.new()
	_label2d.text = _cast_label_text()
	_label2d.position = Vector2(-170, -radius - 78)
	_label2d.size = Vector2(340, 68)
	_label2d.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label2d.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label2d.add_theme_font_size_override("font_size", 17)
	_label2d.add_theme_color_override("font_color", GOLD)
	_label2d.add_theme_color_override("font_outline_color", Color(0.05, 0.02, 0.0, 0.95))
	_label2d.add_theme_constant_override("outline_size", 6)
	add_child(_label2d)

func _remaining_time_str() -> String:
	var rem := maxf(0.0, cast_time - _warn_elapsed)
	return "%.1fs" % rem

func _cast_label_text() -> String:
	var t_str := _remaining_time_str()
	if _contested:
		return "⚠️ ¡ANCLA CONTESTADA! (%s)\nSOLO %s" % [t_str, tank_name.to_upper()]
	if _tank_outside:
		return "⚠️ ¡ENTRA AL ANCLA! (%s)\n%s" % [t_str, tank_name.to_upper()]
	var extra := "\nSOLO EL TANQUE" if require_alone else ""
	return "⚖️ JUICIO DEL COLOSO (%s)\nTANQUE: %s%s" % [t_str, tank_name.to_upper(), extra]

func _build_3d_cast() -> void:
	var vp = map_node.sub_viewport
	if not is_instance_valid(vp):
		return

	_fx_root = Node3D.new()
	_fx_root.name = "TankJudgmentFX_" + enemy_id
	vp.add_child(_fx_root)

	var h := _terrain_h(anchor_pos)
	var r3d := radius * _sf
	_rune_base_y = h + 0.34

	# 1. Relleno translúcido con resplandor radial suave (conformante si el mapa tiene terreno)
	_fill = MeshInstance3D.new()
	var fill_mesh: Mesh = null
	var mgr := _get_em()
	if is_instance_valid(map_node.get("terrain_node")) and mgr and mgr.has_method("_make_circle_disc_conforming"):
		fill_mesh = mgr._make_circle_disc_conforming(anchor_pos, radius, map_node)
		_fill.position = _p2d_to_3d(anchor_pos, h)
	else:
		var fm := CylinderMesh.new()
		fm.top_radius = r3d
		fm.bottom_radius = r3d
		fm.height = 0.01
		fill_mesh = fm
		_fill.position = _p2d_to_3d(anchor_pos, h + 0.03)
	_fill.mesh = fill_mesh
	var fill_mat := _make_mat(GOLD, 0.22, 1.5, true, TEX_GLOW)
	fill_mat.render_priority = 1
	_fill.material_override = fill_mat
	_fx_root.add_child(_fill)

	# 2. Aro exterior principal
	_outer_ring = MeshInstance3D.new()
	var om := TorusMesh.new()
	om.inner_radius = r3d * 0.93
	om.outer_radius = r3d * 1.01
	om.rings = 56
	om.ring_segments = 8
	_outer_ring.mesh = om
	var om_mat := _make_mat(GOLD, 0.92, 4.5, true)
	om_mat.render_priority = 3
	_outer_ring.material_override = om_mat
	_outer_ring.position = _p2d_to_3d(anchor_pos, h + 0.07)
	_fx_root.add_child(_outer_ring)

	# 3. Aro rúnico interior giratorio (decorativo para dar profundidad)
	_inner_rune_ring = MeshInstance3D.new()
	var irm := TorusMesh.new()
	irm.inner_radius = r3d * 0.72
	irm.outer_radius = r3d * 0.75
	irm.rings = 16
	irm.ring_segments = 4
	_inner_rune_ring.mesh = irm
	var irm_mat := _make_mat(GOLD_LIGHT, 0.45, 2.8, true)
	irm_mat.render_priority = 2
	_inner_rune_ring.material_override = irm_mat
	_inner_rune_ring.position = _p2d_to_3d(anchor_pos, h + 0.06)
	_fx_root.add_child(_inner_rune_ring)

	# 4. Aro de progreso del casteo (crece desde el centro hasta el borde)
	_progress_ring = MeshInstance3D.new()
	var pm := TorusMesh.new()
	pm.inner_radius = r3d * 0.94
	pm.outer_radius = r3d * 1.02
	pm.rings = 56
	pm.ring_segments = 8
	_progress_ring.mesh = pm
	var pm_mat := _make_mat(GOLD_LIGHT, 0.95, 6.5, true)
	pm_mat.render_priority = 4
	_progress_ring.material_override = pm_mat
	_progress_ring.position = _p2d_to_3d(anchor_pos, h + 0.09)
	_progress_ring.scale = Vector3(0.02, 1.0, 0.02)
	_fx_root.add_child(_progress_ring)

	# 5. 8 Pilares rúnicos con cristales flotantes alrededor del ancla
	for i in range(8):
		var a := (float(i) / 8.0) * TAU + TAU / 16.0
		var pivot := Node3D.new()
		pivot.position = _p2d_to_3d(
			anchor_pos + Vector2(cos(a), sin(a)) * radius * 0.91,
			_rune_base_y
		)

		var obelisk := MeshInstance3D.new()
		var rm := CylinderMesh.new()
		rm.top_radius = 0.02
		rm.bottom_radius = 0.065
		rm.height = 0.62
		rm.radial_segments = 6
		obelisk.mesh = rm
		obelisk.material_override = _make_mat(GOLD, 0.85, 3.5, true)
		pivot.add_child(obelisk)

		var crystal := MeshInstance3D.new()
		var cm_c := PrismMesh.new()
		cm_c.size = Vector3(0.11, 0.18, 0.11)
		crystal.mesh = cm_c
		crystal.position = Vector3(0.0, 0.44, 0.0)
		crystal.material_override = _make_mat(GOLD_LIGHT, 0.95, 5.5, true)
		pivot.add_child(crystal)

		_fx_root.add_child(pivot)
		_runes.append(pivot)

	# 6. Pilar central de energía (doble capa: aura + núcleo brillante)
	_center_pillar_outer = MeshInstance3D.new()
	var cm_out := CylinderMesh.new()
	cm_out.top_radius = r3d * 0.07
	cm_out.bottom_radius = r3d * 0.22
	cm_out.height = 4.5
	_center_pillar_outer.mesh = cm_out
	_center_pillar_outer.material_override = _make_mat(GOLD, 0.16, 2.4, true)
	_center_pillar_outer.position = _p2d_to_3d(anchor_pos, h + 2.25)
	_fx_root.add_child(_center_pillar_outer)

	_center_pillar_core = MeshInstance3D.new()
	var cm_core := CylinderMesh.new()
	cm_core.top_radius = r3d * 0.018
	cm_core.bottom_radius = r3d * 0.055
	cm_core.height = 4.6
	_center_pillar_core.mesh = cm_core
	_center_pillar_core.material_override = _make_mat(GOLD_LIGHT, 0.55, 6.0, true)
	_center_pillar_core.position = _p2d_to_3d(anchor_pos, h + 2.3)
	_fx_root.add_child(_center_pillar_core)

	# 7. Partículas ambientales ascendentes desde el anillo del ancla
	_build_ambient_particles(h, r3d)

	# 8. Luz dinámica sobre el ancla
	_anchor_light = OmniLight3D.new()
	_anchor_light.light_color = GOLD
	_anchor_light.light_energy = 2.8
	_anchor_light.omni_range = maxf(4.5, r3d * 2.6)
	_anchor_light.position = _p2d_to_3d(anchor_pos, h + 1.0)
	_fx_root.add_child(_anchor_light)

	# 9. Vínculos:
	#    - Jefe -> Ancla: hilo arcano sutil violeta (solo indica qué jefe canaliza el ancla)
	#    - Ancla <-> Tanque: doble haz claro + 3 pulsos viajeros de energía
	_beam_boss = _make_beam(0.016, BOSS_TETHER, 0.26, 2.2)
	_beam_tank_outer = _make_beam(0.052, GOLD, 0.42, 4.0)
	_beam_tank_core = _make_beam(0.018, GOLD_LIGHT, 0.92, 6.5)

	for i in range(3):
		var pulse_orb := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.095
		sm.height = 0.19
		sm.radial_segments = 10
		sm.rings = 6
		pulse_orb.mesh = sm
		pulse_orb.material_override = _make_mat(GOLD_LIGHT, 0.9, 6.5, true)
		pulse_orb.visible = false
		_fx_root.add_child(pulse_orb)
		_tank_pulses.append(pulse_orb)

	# 10. Etiqueta 3D
	_label3d = Label3D.new()
	_label3d.text = _cast_label_text()
	_label3d.font_size = 44
	_label3d.outline_size = 14
	_label3d.modulate = GOLD
	_label3d.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label3d.no_depth_test = true
	_label3d.position = _p2d_to_3d(anchor_pos, h + 2.55)
	_fx_root.add_child(_label3d)

	_update_beams()

func _build_ambient_particles(h: float, r3d: float) -> void:
	var gp := GPUParticles3D.new()
	gp.name = "AnchorParticles"
	gp.amount = 42
	gp.lifetime = 1.15
	gp.explosiveness = 0.05

	var ppm := ParticleProcessMaterial.new()
	ppm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	ppm.emission_ring_axis = Vector3(0, 1, 0)
	ppm.emission_ring_height = 0.15
	ppm.emission_ring_radius = r3d * 0.92
	ppm.emission_ring_inner_radius = r3d * 0.55
	ppm.direction = Vector3(0, 1, 0)
	ppm.spread = 16.0
	ppm.initial_velocity_min = 0.8
	ppm.initial_velocity_max = 2.0
	ppm.gravity = Vector3(0, 0.9, 0)
	ppm.scale_min = 0.16
	ppm.scale_max = 0.36
	ppm.color = Color(1.6, 1.25, 0.45, 0.95)

	var sc := Curve.new()
	sc.add_point(Vector2(0.0, 0.2))
	sc.add_point(Vector2(0.3, 1.0))
	sc.add_point(Vector2(1.0, 0.0))
	var sc_tex := CurveTexture.new()
	sc_tex.curve = sc
	ppm.scale_curve = sc_tex
	gp.process_material = ppm

	var q := QuadMesh.new()
	q.size = Vector2(0.32, 0.32)
	gp.draw_pass_1 = q

	var mat := StandardMaterial3D.new()
	mat.albedo_texture = TEX_SPARKLES
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.no_depth_test = true
	gp.material_override = mat

	gp.position = _p2d_to_3d(anchor_pos, h + 0.15)
	_fx_root.add_child(gp)
	_ambient_particles = gp
	_ambient_ppm = ppm

func _make_beam(thickness: float, color: Color, alpha: float, emission: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = thickness
	cm.bottom_radius = thickness
	cm.height = 1.0
	cm.radial_segments = 8
	mi.mesh = cm
	mi.material_override = _make_mat(color, alpha, emission, true)
	mi.visible = false
	_fx_root.add_child(mi)
	return mi

func _set_beam_3d(mi: MeshInstance3D, a3: Vector3, b3: Vector3) -> void:
	if not is_instance_valid(mi):
		return
	var dir := b3 - a3
	var length := dir.length()
	if length < 0.08:
		mi.visible = false
		return
	mi.visible = true
	mi.position = (a3 + b3) * 0.5
	mi.quaternion = Quaternion(Vector3.UP, dir.normalized())
	var cm := mi.mesh as CylinderMesh
	if cm:
		cm.height = length

func _update_beams() -> void:
	if not _is_3d:
		return
	var anchor_3d := _p2d_to_3d(anchor_pos, _terrain_h(anchor_pos) + 0.65)

	var tank_node := _find_tank_node()
	var tank_3d := _entity_3d_pos(tank_node, tank_pos, 0.25)

	var enemy_node := _find_enemy_node()
	var boss_3d := _entity_3d_pos(enemy_node, boss_pos, 0.85)

	_set_beam_3d(_beam_tank_outer, anchor_3d, tank_3d)
	_set_beam_3d(_beam_tank_core, anchor_3d, tank_3d)
	_set_beam_3d(_beam_boss, anchor_3d, boss_3d)

	# Pulsos viajeros a lo largo del vínculo del tanque:
	# Si el tanque está afuera, los pulsos viajan DEL TANQUE AL ANCLA (invitándolo a entrar).
	# Si está adentro, orbitan/fluyen suavemente entre el ancla y el tanque.
	var dist_3d := anchor_3d.distance_to(tank_3d)
	var show_pulses := dist_3d > 0.35
	var pulse_speed := 1.45 if _tank_outside else 0.75
	for i in range(_tank_pulses.size()):
		var orb := _tank_pulses[i]
		if not is_instance_valid(orb):
			continue
		orb.visible = show_pulses
		if show_pulses:
			var frac := fmod(_warn_elapsed * pulse_speed + float(i) / float(_tank_pulses.size()), 1.0)
			# De tanque -> ancla
			orb.position = tank_3d.lerp(anchor_3d, frac)
			var sc := 0.75 + 0.45 * sin(frac * PI)
			orb.scale = Vector3(sc, sc, sc)

# ------------------------------------------------------------------------------
# ESTADO VISUAL (contested / tanque fuera)
# ------------------------------------------------------------------------------
func _refresh_contested() -> void:
	_contested = false
	_tank_outside = false

	var tank_node := _find_tank_node()
	if is_instance_valid(tank_node):
		_tank_outside = tank_node.global_position.distance_to(anchor_pos) > radius

	var mgr := _get_em()
	if mgr:
		var lp := _get_local_player()
		if is_instance_valid(lp) and not _node_is_tank(lp) and not _is_node_dead(lp):
			if lp.global_position.distance_to(anchor_pos) <= radius:
				_contested = true
		if not _contested and mgr.get("remote_players") != null:
			for rp in mgr.remote_players.values():
				if is_instance_valid(rp) and not _node_is_tank(rp) and not _is_node_dead(rp):
					if rp.global_position.distance_to(anchor_pos) <= radius:
						_contested = true
						break

func _tint(mi: MeshInstance3D, color: Color, alpha: float, energy: float = -1.0) -> void:
	if not is_instance_valid(mi):
		return
	var m := mi.material_override as StandardMaterial3D
	if m:
		m.albedo_color = Color(color.r, color.g, color.b, alpha)
		m.emission = color
		if energy >= 0.0:
			m.emission_energy_multiplier = energy

func _update_label_color(color: Color) -> void:
	if is_instance_valid(_label3d):
		_label3d.modulate = color
	if is_instance_valid(_label2d):
		_label2d.add_theme_color_override("font_color", color)

# ------------------------------------------------------------------------------
# LOOP
# ------------------------------------------------------------------------------
func _process(delta: float) -> void:
	if _freed:
		return

	if _phase == "cast":
		_warn_elapsed += delta
		_refresh_contested()

		var danger := _contested or _tank_outside
		var col := CRIMSON if danger else GOLD
		var col_bright := Color(1.0, 0.55, 0.25) if danger else GOLD_LIGHT
		var prog := clampf(_warn_elapsed / maxf(cast_time, 0.001), 0.0, 1.0)
		var pulse_freq := 11.0 if danger else 6.5
		var pulse := 0.5 + 0.5 * sin(_warn_elapsed * pulse_freq)

		_tint(_outer_ring, col, 0.90, 4.0 + 2.5 * pulse)
		_tint(_fill, col, 0.20 + 0.10 * pulse, 1.4 + 1.0 * prog)
		_tint(_inner_rune_ring, col_bright, 0.40 + 0.20 * pulse, 2.5 + 1.5 * prog)
		_tint(_progress_ring, col_bright, 0.95, 5.5 + 3.0 * prog)
		_tint(_center_pillar_outer, col, 0.14 + 0.18 * prog, 2.2 + 2.5 * prog)
		_tint(_center_pillar_core, col_bright, 0.45 + 0.35 * prog, 5.0 + 4.0 * prog)

		# Color del vínculo del tanque según peligro
		_tint(_beam_tank_outer, col, 0.38 + 0.22 * pulse, 3.8 + 2.2 * pulse)
		_tint(_beam_tank_core, col_bright, 0.90, 6.0 + 2.5 * pulse)
		for orb in _tank_pulses:
			_tint(orb, col_bright, 0.92, 6.5)

		# Partículas ambientales y luz dinámica
		if _ambient_ppm != null:
			_ambient_ppm.color = Color(2.0, 0.35, 0.18, 0.95) if danger else Color(1.6, 1.25, 0.45, 0.95)
		if is_instance_valid(_anchor_light):
			_anchor_light.light_color = col
			_anchor_light.light_energy = (2.6 + 2.2 * prog) + 1.1 * pulse

		# Animación de anillos y pilares rúnicos
		if is_instance_valid(_outer_ring):
			var s := 1.0 + 0.025 * pulse
			_outer_ring.scale = Vector3(s, 1.0, s)
		if is_instance_valid(_inner_rune_ring):
			_inner_rune_ring.rotation.y += delta * (1.6 if danger else 0.75)
		if is_instance_valid(_progress_ring):
			var ps := maxf(0.02, prog)
			_progress_ring.scale = Vector3(ps, 1.0, ps)
		if is_instance_valid(_center_pillar_outer):
			var p_scale := 0.85 + 0.45 * prog + 0.08 * pulse
			_center_pillar_outer.scale = Vector3(p_scale, 1.0 + 0.25 * prog, p_scale)

		for i in range(_runes.size()):
			var pivot := _runes[i]
			if not is_instance_valid(pivot):
				continue
			pivot.position.y = _rune_base_y + 0.12 * sin(_warn_elapsed * 3.5 + float(i) * 0.8)
			pivot.rotation.y += delta * (2.4 if danger else 1.1)
			if pivot.get_child_count() >= 2:
				_tint(pivot.get_child(0) as MeshInstance3D, col, 0.85, 3.5 + 1.5 * prog)
				_tint(pivot.get_child(1) as MeshInstance3D, col_bright, 0.95, 5.5 + 2.0 * prog)

		_update_label_color(col)
		if is_instance_valid(_label3d):
			_label3d.text = _cast_label_text()
		if is_instance_valid(_label2d):
			_label2d.text = _cast_label_text()

		_update_beams()
		_update_ally_seals(delta, prog, danger, pulse)
		queue_redraw()

		# Si el servidor nunca resolvió, se apaga sin inventar un resultado.
		if _warn_elapsed >= cast_time + 2.0:
			_clear_ally_seals()
			_phase = "fade"
			_elapsed = 0.0
		return

	if _phase == "result":
		_elapsed += delta
		if _elapsed >= 2.5:
			_force_free()
		else:
			queue_redraw()
		return

	if _phase == "fade":
		_elapsed += delta
		if _elapsed >= 0.5:
			_force_free()
		return

# ------------------------------------------------------------------------------
# FASE 2: RESULTADO
# ------------------------------------------------------------------------------
func trigger_result(p_data: Dictionary) -> void:
	if _phase != "cast":
		return
	_phase = "result"
	_elapsed = 0.0
	_result_success = bool(p_data.get("success", false))
	_result_targets.clear()

	if not _result_success:
		var ft: Array = p_data.get("failedTargets", [])
		for t in ft:
			if bool(t.get("immune", false)):
				continue
			_result_targets.append(Vector2(float(t.get("x", anchor_pos.x)), float(t.get("y", anchor_pos.y))))

	# Ocultar elementos de casteo
	if is_instance_valid(_beam_tank_outer):
		_beam_tank_outer.visible = false
	if is_instance_valid(_beam_tank_core):
		_beam_tank_core.visible = false
	if is_instance_valid(_beam_boss):
		_beam_boss.visible = false
	for orb in _tank_pulses:
		if is_instance_valid(orb):
			orb.visible = false
	if is_instance_valid(_progress_ring):
		_progress_ring.visible = false
	if is_instance_valid(_center_pillar_outer):
		_center_pillar_outer.visible = false
	if is_instance_valid(_center_pillar_core):
		_center_pillar_core.visible = false
	if is_instance_valid(_ambient_particles):
		_ambient_particles.emitting = false

	_resolve_ally_seals(_result_success)

	var color := GOLD if _result_success else CRIMSON
	_update_label_color(color)
	if is_instance_valid(_label3d):
		_label3d.text = "⚖️ JUICIO SUPERADO" if _result_success else "💀 SENTENCIA EJECUTADA"
	if is_instance_valid(_label2d):
		_label2d.text = "⚖️ JUICIO SUPERADO" if _result_success else "💀 SENTENCIA EJECUTADA"

	# Shake de cámara para dar impacto físico al resultado
	_trigger_camera_shake(6.0 if _result_success else 18.0)

	_spawn_result_3d()

	# Rayos celestiales tipo "Karthus" sobre los implicados
	var karthus_targets: Array[Vector2] = []
	if _result_success:
		var tn := _find_tank_node()
		karthus_targets.append(tn.global_position if is_instance_valid(tn) else tank_pos)
	else:
		for t in _result_targets:
			karthus_targets.append(t)
	_spawn_karthus_rays(karthus_targets, color, not _result_success)

	queue_redraw()

func _spawn_result_3d() -> void:
	if not _is_3d or not is_instance_valid(_fx_root):
		return
	var h := _terrain_h(anchor_pos)
	var r3d := radius * _sf
	var anchor_3d := _p2d_to_3d(anchor_pos, h + 0.65)

	# Desvanecer anillos base del casteo
	for base_mesh in [_outer_ring, _inner_rune_ring, _fill]:
		if is_instance_valid(base_mesh) and base_mesh.material_override:
			var tw_b := create_tween()
			tw_b.tween_property(base_mesh.material_override, "albedo_color:a", 0.0, 0.45)

	# Flash intenso en la luz del ancla
	if is_instance_valid(_anchor_light):
		_anchor_light.light_color = Color(1.0, 0.92, 0.65) if _result_success else FIRE_ORANGE
		_anchor_light.light_energy = 8.0 if _result_success else 14.0
		_anchor_light.omni_range = maxf(9.0, r3d * 4.5)
		var tw_l := create_tween()
		tw_l.tween_property(_anchor_light, "light_energy", 0.0, 1.1).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

	if _result_success:
		# --- ÉXITO: Explosión dorada limpia y descarga de vulnerabilidad al jefe ---
		_spawn_wave(GOLD_LIGHT, h, 0.0, 2.4, 0.75)
		_spawn_wave(GOLD, h, 0.14, 3.0, 0.95)
		_spawn_result_pillar(GOLD, GOLD_LIGHT, h, 6.5, r3d * 0.22)
		_spawn_success_burst_particles(h, r3d)

		# Pilares rúnicos ascienden y se disipan en luz dorada
		for pivot in _runes:
			if is_instance_valid(pivot):
				var tw_r := create_tween()
				tw_r.set_parallel(true)
				tw_r.tween_property(pivot, "position:y", pivot.position.y + 1.8, 0.7).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
				tw_r.tween_property(pivot, "scale", Vector3(0.01, 0.01, 0.01), 0.7)

		# Haces de resolución hacia tanque y hacia el jefe (vulnerabilidad)
		var enemy_node := _find_enemy_node()
		var boss_3d := _entity_3d_pos(enemy_node, boss_pos, 0.85)
		var tank_node := _find_tank_node()
		var tank_3d := _entity_3d_pos(tank_node, tank_pos, 0.25)
		_spawn_result_beam(anchor_3d, tank_3d, GOLD, 0.048)
		_spawn_result_beam(anchor_3d, boss_3d, VULN_CYAN, 0.060)
		_spawn_boss_vuln_burst(boss_3d)
	else:
		# --- FALLO: Explosión apocalíptica en el ancla ---
		_spawn_explosion_core(anchor_pos, h, r3d * 1.15)
		_spawn_wave(FIRE_ORANGE, h, 0.0, 3.2, 0.70)
		_spawn_wave(CRIMSON, h, 0.10, 3.8, 0.95)
		_spawn_wave(Color(1.0, 0.3, 0.1), h, 0.22, 2.8, 0.85)
		_spawn_result_pillar(CRIMSON, FIRE_ORANGE, h, 8.5, r3d * 0.34)
		_spawn_fail_explosion_particles(anchor_pos, h, r3d, true)

		# Pilares rúnicos salen disparados hacia afuera girando por la onda expansiva
		for i in range(_runes.size()):
			var pivot := _runes[i]
			if not is_instance_valid(pivot):
				continue
			var out_dir := (pivot.position - _p2d_to_3d(anchor_pos, _rune_base_y))
			out_dir.y = 0.0
			if out_dir.length_squared() < 0.001:
				out_dir = Vector3(1, 0, 0)
			out_dir = out_dir.normalized()
			var dest := pivot.position + out_dir * randf_range(r3d * 1.1, r3d * 2.1) + Vector3(0, randf_range(1.2, 2.6), 0)
			var tw_r := create_tween()
			tw_r.set_parallel(true)
			tw_r.tween_property(pivot, "position", dest, 0.95).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			tw_r.tween_property(pivot, "rotation", Vector3(randf_range(-5, 5), randf_range(-5, 5), randf_range(-5, 5)), 0.95)
			tw_r.tween_property(pivot, "scale", Vector3(0.01, 0.01, 0.01), 0.95)

		# Haces carmesí hacia cada objetivo castigado
		for target in _result_targets:
			var t_3d := _p2d_to_3d(target, _terrain_h(target) + 0.95)
			_spawn_result_beam(anchor_3d, t_3d, CRIMSON, 0.065)

func _spawn_explosion_core(pos_2d: Vector2, h: float, max_r: float) -> void:
	# 1. Núcleo incandescente blanco-naranja (flash instantáneo)
	var core := MeshInstance3D.new()
	var sm_core := SphereMesh.new()
	sm_core.radius = max_r * 0.48
	sm_core.height = max_r * 0.96
	sm_core.radial_segments = 24
	sm_core.rings = 14
	core.mesh = sm_core
	var mat_core := _make_mat(Color(1.0, 0.92, 0.72), 0.95, 10.0, true)
	core.material_override = mat_core
	core.position = _p2d_to_3d(pos_2d, h + 0.45)
	core.scale = Vector3(0.15, 0.15, 0.15)
	_fx_root.add_child(core)

	var tw_c := create_tween()
	tw_c.set_parallel(true)
	tw_c.tween_property(core, "scale", Vector3(1.25, 1.15, 1.25), 0.22).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tw_c.tween_property(mat_core, "albedo_color:a", 0.0, 0.42).set_delay(0.08)
	tw_c.chain().tween_callback(core.queue_free)

	# 2. Esfera de fuego/plasma expansiva texturizada
	var shell := MeshInstance3D.new()
	var sm_shell := SphereMesh.new()
	sm_shell.radius = max_r * 0.78
	sm_shell.height = max_r * 1.56
	sm_shell.radial_segments = 28
	sm_shell.rings = 16
	shell.mesh = sm_shell
	var mat_shell := _make_mat(CRIMSON, 0.85, 6.5, true, TEX_FIRE)
	shell.material_override = mat_shell
	shell.position = _p2d_to_3d(pos_2d, h + 0.55)
	shell.scale = Vector3(0.2, 0.2, 0.2)
	_fx_root.add_child(shell)

	var tw_s := create_tween()
	tw_s.set_parallel(true)
	tw_s.tween_property(shell, "scale", Vector3(1.65, 1.35, 1.65), 0.58).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw_s.tween_property(shell, "rotation:y", TAU * 0.65, 0.65)
	tw_s.tween_property(mat_shell, "albedo_color:a", 0.0, 0.55).set_delay(0.10)
	tw_s.chain().tween_callback(shell.queue_free)

func _spawn_fail_explosion_particles(pos_2d: Vector2, h: float, r3d: float, is_main: bool) -> void:
	var origin := _p2d_to_3d(pos_2d, h + 0.35)

	# 1. Estallido de Llamas radiales (one-shot)
	var fire := GPUParticles3D.new()
	fire.one_shot = true
	fire.amount = 48 if is_main else 22
	fire.lifetime = 0.85 if is_main else 0.65
	fire.explosiveness = 0.92
	var f_ppm := ParticleProcessMaterial.new()
	f_ppm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	f_ppm.emission_sphere_radius = r3d * 0.35 if is_main else 0.35
	f_ppm.direction = Vector3(0, 0.7, 0)
	f_ppm.spread = 110.0
	f_ppm.initial_velocity_min = 2.8 if is_main else 1.8
	f_ppm.initial_velocity_max = 7.5 if is_main else 4.5
	f_ppm.damping_min = 2.5
	f_ppm.damping_max = 4.0
	f_ppm.gravity = Vector3(0, 1.8, 0)
	f_ppm.scale_min = 0.75 if is_main else 0.45
	f_ppm.scale_max = 1.65 if is_main else 1.0
	f_ppm.color = Color(1.8, 0.45, 0.12, 0.95)
	var f_sc := Curve.new()
	f_sc.add_point(Vector2(0.0, 0.35))
	f_sc.add_point(Vector2(0.25, 1.0))
	f_sc.add_point(Vector2(1.0, 0.0))
	var f_sc_tex := CurveTexture.new()
	f_sc_tex.curve = f_sc
	f_ppm.scale_curve = f_sc_tex
	fire.process_material = f_ppm
	var fq := QuadMesh.new()
	fq.size = Vector2(0.95, 0.95)
	fire.draw_pass_1 = fq
	var f_mat := StandardMaterial3D.new()
	f_mat.albedo_texture = TEX_FIRE
	f_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	f_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	f_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	f_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	f_mat.vertex_color_use_as_albedo = true
	f_mat.no_depth_test = true
	fire.material_override = f_mat
	fire.position = origin
	_fx_root.add_child(fire)
	fire.emitting = true

	# 2. Lluvia de Chispas incandescentes (one-shot)
	var sparks := GPUParticles3D.new()
	sparks.one_shot = true
	sparks.amount = 64 if is_main else 26
	sparks.lifetime = 1.25 if is_main else 0.95
	sparks.explosiveness = 0.95
	var s_ppm := ParticleProcessMaterial.new()
	s_ppm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	s_ppm.emission_sphere_radius = r3d * 0.25 if is_main else 0.25
	s_ppm.direction = Vector3(0, 1.0, 0)
	s_ppm.spread = 85.0
	s_ppm.initial_velocity_min = 4.0 if is_main else 2.5
	s_ppm.initial_velocity_max = 10.5 if is_main else 6.2
	s_ppm.gravity = Vector3(0, -9.5, 0)
	s_ppm.scale_min = 0.16
	s_ppm.scale_max = 0.42
	s_ppm.color = Color(2.2, 0.95, 0.30, 1.0)
	sparks.process_material = s_ppm
	var sq := QuadMesh.new()
	sq.size = Vector2(0.32, 0.32)
	sparks.draw_pass_1 = sq
	var s_mat := StandardMaterial3D.new()
	s_mat.albedo_texture = TEX_SPARKS
	s_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	s_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	s_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	s_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	s_mat.vertex_color_use_as_albedo = true
	s_mat.no_depth_test = true
	sparks.material_override = s_mat
	sparks.position = origin
	_fx_root.add_child(sparks)
	sparks.emitting = true

	# 3. Nube de Humo oscuro/rojizo (solo en la detonación principal para dar volumen)
	if is_main:
		var smoke := GPUParticles3D.new()
		smoke.one_shot = true
		smoke.amount = 24
		smoke.lifetime = 1.7
		smoke.explosiveness = 0.85
		var sm_ppm := ParticleProcessMaterial.new()
		sm_ppm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
		sm_ppm.emission_ring_axis = Vector3(0, 1, 0)
		sm_ppm.emission_ring_height = 0.2
		sm_ppm.emission_ring_radius = r3d * 0.75
		sm_ppm.emission_ring_inner_radius = 0.0
		sm_ppm.direction = Vector3(0, 1, 0)
		sm_ppm.spread = 55.0
		sm_ppm.initial_velocity_min = 1.2
		sm_ppm.initial_velocity_max = 3.2
		sm_ppm.damping_min = 1.2
		sm_ppm.damping_max = 2.0
		sm_ppm.gravity = Vector3(0, 0.6, 0)
		sm_ppm.scale_min = 1.0
		sm_ppm.scale_max = 2.1
		sm_ppm.color = Color(0.22, 0.07, 0.06, 0.55)
		var sm_sc := Curve.new()
		sm_sc.add_point(Vector2(0.0, 0.4))
		sm_sc.add_point(Vector2(0.45, 1.0))
		sm_sc.add_point(Vector2(1.0, 1.35))
		var sm_sc_tex := CurveTexture.new()
		sm_sc_tex.curve = sm_sc
		sm_ppm.scale_curve = sm_sc_tex
		smoke.process_material = sm_ppm
		var smq := QuadMesh.new()
		smq.size = Vector2(1.2, 1.2)
		smoke.draw_pass_1 = smq
		var sm_mat := StandardMaterial3D.new()
		sm_mat.albedo_texture = TEX_SMOKE
		sm_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		sm_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		sm_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		sm_mat.vertex_color_use_as_albedo = true
		smoke.material_override = sm_mat
		smoke.position = origin
		_fx_root.add_child(smoke)
		smoke.emitting = true

func _spawn_success_burst_particles(h: float, r3d: float) -> void:
	var gp := GPUParticles3D.new()
	gp.one_shot = true
	gp.amount = 56
	gp.lifetime = 1.35
	gp.explosiveness = 0.88
	var ppm := ParticleProcessMaterial.new()
	ppm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	ppm.emission_ring_axis = Vector3(0, 1, 0)
	ppm.emission_ring_height = 0.2
	ppm.emission_ring_radius = r3d * 0.9
	ppm.emission_ring_inner_radius = 0.0
	ppm.direction = Vector3(0, 1, 0)
	ppm.spread = 38.0
	ppm.initial_velocity_min = 2.5
	ppm.initial_velocity_max = 6.5
	ppm.gravity = Vector3(0, 1.2, 0)
	ppm.scale_min = 0.25
	ppm.scale_max = 0.55
	ppm.color = Color(2.0, 1.65, 0.65, 1.0)
	var sc := Curve.new()
	sc.add_point(Vector2(0.0, 0.2))
	sc.add_point(Vector2(0.3, 1.0))
	sc.add_point(Vector2(1.0, 0.0))
	var sc_tex := CurveTexture.new()
	sc_tex.curve = sc
	ppm.scale_curve = sc_tex
	gp.process_material = ppm
	var q := QuadMesh.new()
	q.size = Vector2(0.45, 0.45)
	gp.draw_pass_1 = q
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = TEX_SPARKLES
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.no_depth_test = true
	gp.material_override = mat
	gp.position = _p2d_to_3d(anchor_pos, h + 0.25)
	_fx_root.add_child(gp)
	gp.emitting = true

func _spawn_boss_vuln_burst(boss_3d: Vector3) -> void:
	# Anillo expansivo dorado-celeste sobre el jefe indicando que quedó vulnerable
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.55
	tm.outer_radius = 0.80
	tm.rings = 36
	tm.ring_segments = 8
	ring.mesh = tm
	var mat := _make_mat(VULN_CYAN, 0.95, 7.0, true)
	ring.material_override = mat
	ring.position = boss_3d
	ring.scale = Vector3(0.25, 1.0, 0.25)
	_fx_root.add_child(ring)

	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(ring, "scale", Vector3(3.4, 1.0, 3.4), 0.65).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.65)
	tw.chain().tween_callback(ring.queue_free)

func _spawn_wave(color: Color, h: float, delay: float, max_scale: float = 2.8, duration: float = 0.95) -> void:
	var mi := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = radius * _sf * 0.84
	tm.outer_radius = radius * _sf
	tm.rings = 48
	tm.ring_segments = 8
	mi.mesh = tm
	var mat := _make_mat(color, 0.90, 6.5, true)
	mi.material_override = mat
	mi.position = _p2d_to_3d(anchor_pos, h + 0.10)
	mi.scale = Vector3(0.18, 1.0, 0.18)
	_fx_root.add_child(mi)

	var tw := create_tween()
	if delay > 0.0:
		tw.tween_interval(delay)
	tw.tween_property(mi, "scale", Vector3(max_scale, 1.0, max_scale), duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(mat, "albedo_color:a", 0.0, duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(mi.queue_free)

func _spawn_result_pillar(outer_col: Color, core_col: Color, h: float, height: float, base_r: float) -> void:
	# Capa exterior
	var outer := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = base_r * 0.35
	cm.bottom_radius = base_r
	cm.height = height
	outer.mesh = cm
	var mat_o := _make_mat(outer_col, 0.45, 5.0, true)
	outer.material_override = mat_o
	outer.position = _p2d_to_3d(anchor_pos, h + height * 0.5)
	outer.scale = Vector3(1.0, 0.05, 1.0)
	_fx_root.add_child(outer)

	var tw := create_tween()
	tw.tween_property(outer, "scale", Vector3(1.15, 1.0, 1.15), 0.20).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(outer, "scale", Vector3(0.02, 1.1, 0.02), 0.80).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(mat_o, "albedo_color:a", 0.0, 0.80)
	tw.tween_callback(outer.queue_free)

	# Núcleo incandescente interior
	var core := MeshInstance3D.new()
	var cm2 := CylinderMesh.new()
	cm2.top_radius = base_r * 0.12
	cm2.bottom_radius = base_r * 0.38
	cm2.height = height * 1.05
	core.mesh = cm2
	var mat_c := _make_mat(core_col, 0.88, 9.0, true)
	core.material_override = mat_c
	core.position = _p2d_to_3d(anchor_pos, h + height * 0.52)
	core.scale = Vector3(0.05, 0.05, 0.05)
	_fx_root.add_child(core)

	var tw2 := create_tween()
	tw2.tween_property(core, "scale", Vector3(1.0, 1.0, 1.0), 0.16).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tw2.tween_property(core, "scale", Vector3(0.01, 1.05, 0.01), 0.60).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw2.parallel().tween_property(mat_c, "albedo_color:a", 0.0, 0.60)
	tw2.tween_callback(core.queue_free)

func _spawn_result_beam(a3: Vector3, b3: Vector3, color: Color, thickness: float) -> void:
	# Halo exterior
	var outer := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = thickness
	cm.bottom_radius = thickness * 1.5
	cm.height = 1.0
	outer.mesh = cm
	var mat_o := _make_mat(color, 0.82, 5.5, true)
	outer.material_override = mat_o
	_fx_root.add_child(outer)
	_set_beam_3d(outer, a3, b3)

	var tw := create_tween()
	tw.tween_interval(0.28)
	tw.tween_property(outer, "scale", Vector3(0.01, 1.0, 0.01), 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(mat_o, "albedo_color:a", 0.0, 0.55)
	tw.tween_callback(outer.queue_free)

	# Núcleo blanco brillante
	var core := MeshInstance3D.new()
	var cm_c := CylinderMesh.new()
	cm_c.top_radius = thickness * 0.35
	cm_c.bottom_radius = thickness * 0.45
	cm_c.height = 1.0
	core.mesh = cm_c
	var mat_c := _make_mat(Color(1.0, 0.96, 0.85), 0.95, 9.0, true)
	core.material_override = mat_c
	_fx_root.add_child(core)
	_set_beam_3d(core, a3, b3)

	var tw2 := create_tween()
	tw2.tween_interval(0.20)
	tw2.tween_property(core, "scale", Vector3(0.01, 1.0, 0.01), 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw2.parallel().tween_property(mat_c, "albedo_color:a", 0.0, 0.45)
	tw2.tween_callback(core.queue_free)

func _spawn_karthus_rays(targets: Array, color: Color, explode: bool) -> void:
	if not _is_3d or not is_instance_valid(_fx_root):
		return
	for target in targets:
		var t2d := Vector2(target.x, target.y)
		var h := _terrain_h(t2d)

		# 1. Rayo vertical descendente exterior
		var beam := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.34 if explode else 0.22
		cm.bottom_radius = 0.14 if explode else 0.08
		cm.height = 10.0
		beam.mesh = cm
		var mat_b := _make_mat(color, 0.82, 7.5, true)
		beam.material_override = mat_b
		beam.position = _p2d_to_3d(t2d, h + 5.0)
		beam.scale = Vector3(0.02, 0.02, 0.02)
		_fx_root.add_child(beam)

		var tw := create_tween()
		tw.tween_property(beam, "scale", Vector3(1.15, 1.0, 1.15), 0.18).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
		tw.tween_interval(0.28)
		tw.tween_property(beam, "scale", Vector3(0.01, 1.0, 0.01), 0.50).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.parallel().tween_property(mat_b, "albedo_color:a", 0.0, 0.50)
		tw.tween_callback(beam.queue_free)

		# 2. Núcleo blanco incandescente del rayo
		var core := MeshInstance3D.new()
		var cm2 := CylinderMesh.new()
		cm2.top_radius = 0.10 if explode else 0.07
		cm2.bottom_radius = 0.04
		cm2.height = 10.2
		core.mesh = cm2
		var mat_c := _make_mat(Color(1.0, 0.96, 0.88), 0.96, 11.0, true)
		core.material_override = mat_c
		core.position = _p2d_to_3d(t2d, h + 5.1)
		core.scale = Vector3(0.02, 0.02, 0.02)
		_fx_root.add_child(core)

		var tw_c := create_tween()
		tw_c.tween_property(core, "scale", Vector3(1.0, 1.0, 1.0), 0.14).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
		tw_c.tween_interval(0.22)
		tw_c.tween_property(core, "scale", Vector3(0.01, 1.0, 0.01), 0.38)
		tw_c.parallel().tween_property(mat_c, "albedo_color:a", 0.0, 0.38)
		tw_c.tween_callback(core.queue_free)

		# 3. Doble anillo de impacto en el suelo
		for w_idx in range(2):
			var impact := MeshInstance3D.new()
			var tm := TorusMesh.new()
			tm.inner_radius = 0.38
			tm.outer_radius = 0.62
			tm.rings = 36
			tm.ring_segments = 8
			impact.mesh = tm
			var wave_col := (FIRE_ORANGE if w_idx == 0 else CRIMSON) if explode else (GOLD_LIGHT if w_idx == 0 else GOLD)
			var mat_i := _make_mat(wave_col, 0.92, 7.5, true)
			impact.material_override = mat_i
			impact.position = _p2d_to_3d(t2d, h + 0.09)
			impact.scale = Vector3(0.18, 1.0, 0.18)
			_fx_root.add_child(impact)

			var tw2 := create_tween()
			if w_idx == 1:
				tw2.tween_interval(0.12)
			var final_scale := (3.8 if w_idx == 0 else 4.6) if explode else (1.8 if w_idx == 0 else 2.4)
			tw2.tween_property(impact, "scale", Vector3(final_scale, 1.0, final_scale), 0.62).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			tw2.parallel().tween_property(mat_i, "albedo_color:a", 0.0, 0.62)
			tw2.tween_callback(impact.queue_free)

		# 4. Si es fallo: mini-explosión de fuego + chispas + bola de impacto + flash de luz en el jugador
		if explode:
			_spawn_explosion_core(t2d, h, 1.65)
			_spawn_fail_explosion_particles(t2d, h, 1.45, false)
			var hit_light := OmniLight3D.new()
			hit_light.light_color = FIRE_ORANGE
			hit_light.light_energy = 10.5
			hit_light.omni_range = 7.5
			hit_light.position = _p2d_to_3d(t2d, h + 1.1)
			_fx_root.add_child(hit_light)
			var tw_hl := create_tween()
			tw_hl.tween_property(hit_light, "light_energy", 0.0, 0.75).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			tw_hl.tween_callback(hit_light.queue_free)

# ------------------------------------------------------------------------------
# SELLOS DE SENTENCIA SOBRE ALIADOS / INTRUSOS (estilo Karthus / Damocles)
# ------------------------------------------------------------------------------
func _find_player_node_by_id(pid: String) -> Node2D:
	if pid == "":
		return null
	var lp := _get_local_player()
	if is_instance_valid(lp):
		if _player_node_id(lp) == pid or str(lp.get_meta("socket_id", "")) == pid or _local_socket_id() == pid:
			return lp
	var mgr := _get_em()
	if mgr:
		if mgr.has_method("_find_remote_player_by_id"):
			var rp = mgr._find_remote_player_by_id(pid)
			if is_instance_valid(rp):
				return rp
		if mgr.get("remote_players") != null:
			for rp in mgr.remote_players.values():
				if not is_instance_valid(rp):
					continue
				if _player_node_id(rp) == pid or str(rp.get_meta("socket_id", "")) == pid:
					return rp
	return null

func _create_ally_seal() -> Dictionary:
	var root := Node3D.new()
	_fx_root.add_child(root)

	# Aro exterior rúnico giratorio
	var ring_outer := MeshInstance3D.new()
	var tm_o := TorusMesh.new()
	tm_o.inner_radius = 0.50
	tm_o.outer_radius = 0.58
	tm_o.rings = 32
	tm_o.ring_segments = 6
	ring_outer.mesh = tm_o
	ring_outer.material_override = _make_mat(GOLD, 0.45, 3.0, true)
	root.add_child(ring_outer)

	# Aro interior contrarrotatorio inclinado
	var ring_inner := MeshInstance3D.new()
	var tm_i := TorusMesh.new()
	tm_i.inner_radius = 0.28
	tm_i.outer_radius = 0.33
	tm_i.rings = 24
	tm_i.ring_segments = 6
	ring_inner.mesh = tm_i
	ring_inner.rotation.x = deg_to_rad(28.0)
	ring_inner.material_override = _make_mat(GOLD_LIGHT, 0.50, 3.8, true)
	root.add_child(ring_inner)

	# Cristal/Espada de sentencia apuntando hacia la nave
	var diamond := MeshInstance3D.new()
	var dm := CylinderMesh.new()
	dm.top_radius = 0.14
	dm.bottom_radius = 0.01
	dm.height = 0.42
	dm.radial_segments = 4
	diamond.mesh = dm
	diamond.position = Vector3(0.0, 0.34, 0.0)
	diamond.material_override = _make_mat(GOLD_LIGHT, 0.72, 4.8, true)
	root.add_child(diamond)

	# Hilo/rayo de puntería vertical bajando desde el cielo (sutil en salvo, fuerte en peligro)
	var sky_beam := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.055
	cm.bottom_radius = 0.025
	cm.height = 8.5
	cm.radial_segments = 8
	sky_beam.mesh = cm
	sky_beam.position = Vector3(0.0, 4.35, 0.0)
	sky_beam.material_override = _make_mat(GOLD, 0.08, 2.5, true)
	root.add_child(sky_beam)

	return {
		"root": root,
		"ring_outer": ring_outer,
		"ring_inner": ring_inner,
		"diamond": diamond,
		"sky_beam": sky_beam
	}

func _update_ally_seals(delta: float, prog: float, danger: bool, pulse: float) -> void:
	if not _is_3d or not is_instance_valid(_fx_root):
		return

	# Recolectar los objetivos activos: miembros de party (autoridad server) + intrusos en el ancla
	var active_targets: Dictionary = {} # key -> { node, is_intruder }
	for pid in party_member_ids:
		var p_node := _find_player_node_by_id(pid)
		if is_instance_valid(p_node) and not _is_node_dead(p_node) and not _node_is_tank(p_node):
			active_targets[pid] = { "node": p_node, "is_intruder": false }

	# Cualquier jugador no-tanque que pise el ancla (intruso) también recibe el sello en alerta
	var mgr := _get_em()
	if mgr:
		var candidates: Array = []
		var lp := _get_local_player()
		if is_instance_valid(lp):
			candidates.append(lp)
		if mgr.get("remote_players") != null:
			for rp in mgr.remote_players.values():
				if is_instance_valid(rp):
					candidates.append(rp)
		for cand in candidates:
			if _node_is_tank(cand) or _is_node_dead(cand):
				continue
			if cand.global_position.distance_to(anchor_pos) <= radius:
				var cid := _player_node_id(cand)
				if cid == "":
					cid = str(cand.get_instance_id())
				active_targets[cid] = { "node": cand, "is_intruder": true }

	# Eliminar sellos de quienes ya no aplican (ej. intruso salió o alguien murió)
	var to_remove: Array = []
	for k in _ally_seals.keys():
		if not active_targets.has(k):
			to_remove.append(k)
	for k in to_remove:
		var seal_old: Dictionary = _ally_seals[k]
		if is_instance_valid(seal_old.get("root")):
			seal_old["root"].queue_free()
		_ally_seals.erase(k)

	# Crear/actualizar cada sello activo
	for k in active_targets.keys():
		var info: Dictionary = active_targets[k]
		var p_node: Node2D = info["node"]
		var is_intruder: bool = info["is_intruder"]
		if not _ally_seals.has(k):
			_ally_seals[k] = _create_ally_seal()

		var seal: Dictionary = _ally_seals[k]
		var root: Node3D = seal["root"]
		if not is_instance_valid(root):
			continue

		var alert := danger or is_intruder
		var col := CRIMSON if alert else GOLD
		var col_bright := FIRE_ORANGE if alert else GOLD_LIGHT

		# Seguir la posición 3D real de la nave del aliado (encima de su fuselaje)
		root.position = _entity_3d_pos(p_node, p_node.global_position, 1.95)

		var ring_o: MeshInstance3D = seal["ring_outer"]
		var ring_i: MeshInstance3D = seal["ring_inner"]
		var diamond: MeshInstance3D = seal["diamond"]
		var sky_beam: MeshInstance3D = seal["sky_beam"]

		var rot_speed := 3.6 if alert else 0.85
		ring_o.rotation.y += delta * rot_speed
		ring_i.rotation.y -= delta * rot_speed * 1.4
		diamond.rotation.y += delta * (4.2 if alert else 1.2)
		diamond.position.y = (0.28 if alert else 0.40) + 0.08 * sin(_warn_elapsed * (9.0 if alert else 3.2))

		var ring_scale := (1.08 + 0.14 * pulse) if alert else (0.94 + 0.04 * pulse)
		ring_o.scale = Vector3(ring_scale, 1.0, ring_scale)
		ring_i.scale = Vector3(ring_scale, ring_scale, ring_scale)

		# En salvo: dorado suave y tranquilo. En peligro: carmesí urgente + rayo guía desde el cielo.
		_tint(ring_o, col, (0.90 if alert else 0.36), (5.5 + 2.5 * pulse) if alert else 2.2)
		_tint(ring_i, col_bright, (0.85 if alert else 0.32), (5.0 + 2.0 * pulse) if alert else 2.5)
		_tint(diamond, col_bright, (0.95 if alert else 0.55), (6.5 + 2.5 * pulse) if alert else 3.2)

		var beam_alpha := (0.22 + 0.48 * prog + 0.15 * pulse) if alert else (0.05 + 0.05 * prog)
		var beam_scale_xz := (1.25 - 0.55 * prog) if alert else 0.75
		sky_beam.scale = Vector3(beam_scale_xz, 1.0, beam_scale_xz)
		_tint(sky_beam, col, beam_alpha, (6.0 + 3.0 * prog) if alert else 1.8)

func _resolve_ally_seals(success: bool) -> void:
	if not _is_3d or not is_instance_valid(_fx_root):
		_ally_seals.clear()
		return

	if not success:
		# En fallo: liberar los sellos al instante porque detonan con los rayos y explosiones
		_clear_ally_seals()
		return

	# En éxito: disolver suavemente en luz dorada ascendente + chispas de alivio
	for k in _ally_seals.keys():
		var seal: Dictionary = _ally_seals[k]
		var root: Node3D = seal.get("root")
		if not is_instance_valid(root):
			continue
		var pos := root.position
		_spawn_ally_relief_sparkles(pos)

		var sky_beam: MeshInstance3D = seal.get("sky_beam")
		if is_instance_valid(sky_beam):
			sky_beam.visible = false

		for part_key in ["ring_outer", "ring_inner", "diamond"]:
			var part: MeshInstance3D = seal.get(part_key)
			if is_instance_valid(part):
				_tint(part, GOLD_LIGHT, 0.75, 5.0)
				var mat := part.material_override as StandardMaterial3D
				if mat:
					var tw_m := create_tween()
					tw_m.tween_property(mat, "albedo_color:a", 0.0, 0.55)

		var tw := create_tween()
		tw.tween_property(root, "position:y", pos.y + 1.15, 0.58).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.parallel().tween_property(root, "scale", Vector3(1.55, 1.55, 1.55), 0.58).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_callback(root.queue_free)

	_ally_seals.clear()

func _spawn_ally_relief_sparkles(origin_3d: Vector3) -> void:
	var gp := GPUParticles3D.new()
	gp.one_shot = true
	gp.amount = 18
	gp.lifetime = 0.85
	gp.explosiveness = 0.85
	var ppm := ParticleProcessMaterial.new()
	ppm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	ppm.emission_ring_axis = Vector3(0, 1, 0)
	ppm.emission_ring_height = 0.1
	ppm.emission_ring_radius = 0.55
	ppm.emission_ring_inner_radius = 0.1
	ppm.direction = Vector3(0, 1, 0)
	ppm.spread = 30.0
	ppm.initial_velocity_min = 1.2
	ppm.initial_velocity_max = 2.8
	ppm.gravity = Vector3(0, 0.8, 0)
	ppm.scale_min = 0.16
	ppm.scale_max = 0.34
	ppm.color = Color(2.0, 1.7, 0.7, 1.0)
	gp.process_material = ppm
	var q := QuadMesh.new()
	q.size = Vector2(0.32, 0.32)
	gp.draw_pass_1 = q
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = TEX_SPARKLES
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.no_depth_test = true
	gp.material_override = mat
	gp.position = origin_3d
	_fx_root.add_child(gp)
	gp.emitting = true

func _clear_ally_seals() -> void:
	for k in _ally_seals.keys():
		var seal: Dictionary = _ally_seals[k]
		if is_instance_valid(seal.get("root")):
			seal["root"].queue_free()
	_ally_seals.clear()

func cancel() -> void:
	if _phase == "result":
		return
	_phase = "fade"
	_elapsed = 0.0
	_clear_ally_seals()
	if is_instance_valid(_ambient_particles):
		_ambient_particles.emitting = false
	if is_instance_valid(_label3d):
		_label3d.text = "JUICIO INTERRUMPIDO"
		_label3d.modulate = Color(0.7, 0.7, 0.7)
	if is_instance_valid(_label2d):
		_label2d.text = "JUICIO INTERRUMPIDO"
		_label2d.add_theme_color_override("font_color", Color(0.7, 0.7, 0.7))

# ------------------------------------------------------------------------------
# DIBUJO 2D (fallback)
# ------------------------------------------------------------------------------
func _draw() -> void:
	if _is_3d:
		return

	if _phase == "cast":
		var danger := _contested or _tank_outside
		var col := CRIMSON if danger else GOLD
		var pulse := 0.5 + 0.5 * sin(_warn_elapsed * 7.0)
		draw_circle(Vector2.ZERO, radius, Color(col.r, col.g, col.b, 0.05 + 0.03 * pulse))
		draw_arc(Vector2.ZERO, radius, 0.0, TAU, 72, Color(col.r, col.g, col.b, 0.75), 4.0, true)
		draw_arc(Vector2.ZERO, radius * 0.76, 0.0, TAU, 64, Color(col.r, col.g, col.b, 0.35), 2.0, true)

		var prog := clampf(_warn_elapsed / maxf(cast_time, 0.001), 0.0, 1.0)
		draw_arc(Vector2.ZERO, radius, -PI * 0.5, -PI * 0.5 + TAU * prog, 72, Color(1.0, 0.95, 0.72, 0.95), 5.0, true)

		for i in range(12):
			var a := (float(i) / 12.0) * TAU + _warn_elapsed * 0.5
			var p0 := Vector2(cos(a), sin(a)) * radius * 0.86
			var p1 := Vector2(cos(a), sin(a)) * radius * 0.98
			draw_line(p0, p1, Color(col.r, col.g, col.b, 0.55), 2.0, true)

		# Haces 2D diferenciados
		var tank_node := _find_tank_node()
		var target_tank := tank_node.global_position if is_instance_valid(tank_node) else tank_pos
		var enemy_node := _find_enemy_node()
		var target_boss := enemy_node.global_position if is_instance_valid(enemy_node) else boss_pos
		draw_line(Vector2.ZERO, target_tank - anchor_pos, Color(col.r, col.g, col.b, 0.75), 3.5, true)
		draw_line(Vector2.ZERO, target_boss - anchor_pos, Color(BOSS_TETHER.r, BOSS_TETHER.g, BOSS_TETHER.b, 0.28), 1.5, true)
		return

	if _phase == "result":
		var col2 := GOLD if _result_success else CRIMSON
		var t := clampf(_elapsed / 0.9, 0.0, 1.0)
		var r := radius * (0.25 + 2.4 * t)
		draw_arc(Vector2.ZERO, r, 0.0, TAU, 80, Color(col2.r, col2.g, col2.b, 0.85 * (1.0 - t)), 6.0, true)
		if _elapsed > 0.12:
			var t2 := clampf((_elapsed - 0.12) / 0.9, 0.0, 1.0)
			var r2 := radius * (0.20 + 1.9 * t2)
			draw_arc(Vector2.ZERO, r2, 0.0, TAU, 72, Color(col2.r, col2.g, col2.b, 0.45 * (1.0 - t2)), 4.0, true)

		for target in _result_targets:
			draw_line(Vector2.ZERO, target - anchor_pos, Color(col2.r, col2.g, col2.b, 0.75), 4.0, true)

# ------------------------------------------------------------------------------
# LIMPIEZA
# ------------------------------------------------------------------------------
func _force_free() -> void:
	if _freed:
		return
	_freed = true
	if is_instance_valid(_fx_root):
		_fx_root.queue_free()
		_fx_root = null
	queue_free()

func _exit_tree() -> void:
	if is_instance_valid(_fx_root):
		_fx_root.queue_free()
		_fx_root = null

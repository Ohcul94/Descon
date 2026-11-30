extends Node2D
# TankJudgmentVisual.gd (v903.0 - El Juicio del Coloso)
#
# VFX 100% procedural (sin escenas ni assets externos):
#   FASE 1 (tank_judgment_start): ancla dorada en el piso, aro de progreso del
#           casteo, pilares rúnicos y haces de energía entre el ancla, el jefe y
#           el tanque. El ancla se tiñe de rojo si el tanque sale o entra un intruso.
#   FASE 2 (tank_judgment_success/fail): onda de choque, pilar de luz y haces
#           dirigidos a los implicados. Dorado = juicio superado; carmesí = sentencia.
#
# Soporta mapas 3D (SubViewport + mallas) y fallback 2D puro.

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
var _fill: MeshInstance3D = null
var _progress_ring: MeshInstance3D = null
var _beam_tank: MeshInstance3D = null
var _beam_boss: MeshInstance3D = null
var _runes: Array = []
var _label3d: Label3D = null
var _label2d: Label = null

const GOLD := Color(1.0, 0.78, 0.22)
const GOLD_LIGHT := Color(1.0, 0.95, 0.70)
const CRIMSON := Color(1.0, 0.13, 0.10)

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

	global_position = anchor_pos
	_check_3d()

	if _is_3d:
		_build_3d_cast()
	else:
		_build_2d_label()

	# Seguridad: si el servidor no manda resultado, el VFX se libera solo.
	var tw := create_tween()
	tw.tween_interval(cast_time + 3.0)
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
	var wn := get_tree().get_first_node_in_group("world_node")
	if wn and wn.has_node("EntityManager"):
		var mgr = wn.get_node("EntityManager")
		if mgr and mgr.has_method("_sample_terrain_height"):
			return mgr._sample_terrain_height(p2d, map_node) + off
	if map_node.has_method("get_terrain_height_at_pos"):
		return map_node.get_terrain_height_at_pos(p2d) + off
	return off

func _get_em() -> Node:
	var wn := get_tree().get_first_node_in_group("world_node")
	if wn and wn.has_node("EntityManager"):
		return wn.get_node("EntityManager")
	return null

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
	var mgr := _get_em()
	if mgr:
		var world = mgr.get("world")
		if is_instance_valid(world) and is_instance_valid(world.get("local_player")) and world.local_player == n:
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
		var world = mgr.get("world")
		if is_instance_valid(world) and is_instance_valid(world.get("local_player")):
			var lp = world.local_player
			if _node_is_tank(lp):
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
# FASE 1: ANCLA
# ------------------------------------------------------------------------------
func _build_2d_label() -> void:
	_label2d = Label.new()
	_label2d.text = _cast_label_text()
	_label2d.position = Vector2(-170, -radius - 78)
	_label2d.size = Vector2(340, 62)
	_label2d.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label2d.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label2d.add_theme_font_size_override("font_size", 17)
	_label2d.add_theme_color_override("font_color", GOLD)
	_label2d.add_theme_color_override("font_outline_color", Color(0.05, 0.02, 0.0, 0.95))
	_label2d.add_theme_constant_override("outline_size", 6)
	add_child(_label2d)

func _cast_label_text() -> String:
	var extra := "\nSOLO EL TANQUE" if require_alone else ""
	return "⚖️ JUICIO DEL COLOSO\nTANQUE: " + tank_name.to_upper() + extra

func _make_mat(color: Color, alpha: float = 1.0, emission: float = 3.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(color.r, color.g, color.b, alpha)
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = emission
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.no_depth_test = true
	return m

func _build_3d_cast() -> void:
	var vp = map_node.sub_viewport
	if not is_instance_valid(vp):
		return

	_fx_root = Node3D.new()
	_fx_root.name = "TankJudgmentFX_" + enemy_id
	vp.add_child(_fx_root)

	var h := _terrain_h(anchor_pos)
	var r3d := radius * _sf

	# Relleno translúcido del ancla
	_fill = MeshInstance3D.new()
	var fm := CylinderMesh.new()
	fm.top_radius = r3d
	fm.bottom_radius = r3d
	fm.height = 0.01
	_fill.mesh = fm
	_fill.material_override = _make_mat(GOLD, 0.10, 1.1)
	_fill.position = _p2d_to_3d(anchor_pos, h + 0.02)
	_fx_root.add_child(_fill)

	# Aro exterior
	_outer_ring = MeshInstance3D.new()
	var om := TorusMesh.new()
	om.inner_radius = r3d * 0.92
	om.outer_radius = r3d
	om.rings = 48
	om.ring_segments = 6
	_outer_ring.mesh = om
	_outer_ring.material_override = _make_mat(GOLD, 0.90, 4.0)
	_outer_ring.position = _p2d_to_3d(anchor_pos, h + 0.05)
	_fx_root.add_child(_outer_ring)

	# Aro de progreso del casteo (crece desde el centro)
	_progress_ring = MeshInstance3D.new()
	var pm := TorusMesh.new()
	pm.inner_radius = r3d * 0.94
	pm.outer_radius = r3d * 1.02
	pm.rings = 48
	pm.ring_segments = 6
	_progress_ring.mesh = pm
	_progress_ring.material_override = _make_mat(GOLD_LIGHT, 0.95, 6.0)
	_progress_ring.position = _p2d_to_3d(anchor_pos, h + 0.07)
	_progress_ring.scale = Vector3(0.02, 1.0, 0.02)
	_fx_root.add_child(_progress_ring)

	# Pilares rúnicos alrededor del ancla
	for i in range(8):
		var a := (float(i) / 8.0) * TAU + TAU / 16.0
		var rune := MeshInstance3D.new()
		var rm := CylinderMesh.new()
		rm.top_radius = 0.035
		rm.bottom_radius = 0.055
		rm.height = 0.55
		rune.mesh = rm
		rune.material_override = _make_mat(GOLD, 0.85, 3.5)
		rune.position = _p2d_to_3d(
			anchor_pos + Vector2(cos(a), sin(a)) * radius * 0.90,
			h + 0.28
		)
		_fx_root.add_child(rune)
		_runes.append(rune)

	# Pilar central de energía
	var pillar := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r3d * 0.04
	cm.bottom_radius = r3d * 0.16
	cm.height = 4.2
	pillar.mesh = cm
	pillar.material_override = _make_mat(GOLD, 0.12, 1.8)
	pillar.position = _p2d_to_3d(anchor_pos, h + 2.1)
	_fx_root.add_child(pillar)

	# Haces ancla -> jefe y ancla -> tanque
	_beam_boss = _make_beam(0.022)
	_beam_tank = _make_beam(0.032)

	# Etiqueta 3D
	_label3d = Label3D.new()
	_label3d.text = _cast_label_text()
	_label3d.font_size = 44
	_label3d.outline_size = 14
	_label3d.modulate = GOLD
	_label3d.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label3d.no_depth_test = true
	_label3d.position = _p2d_to_3d(anchor_pos, h + 2.4)
	_fx_root.add_child(_label3d)

	_update_beams()

func _make_beam(thickness: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = thickness
	cm.bottom_radius = thickness
	cm.height = 1.0
	mi.mesh = cm
	mi.material_override = _make_mat(GOLD, 0.65, 5.0)
	mi.visible = false
	_fx_root.add_child(mi)
	return mi

func _set_beam(mi: MeshInstance3D, a2d: Vector2, b2d: Vector2) -> void:
	if not is_instance_valid(mi):
		return
	var a3 := _p2d_to_3d(a2d, _terrain_h(a2d) + 0.55)
	var b3 := _p2d_to_3d(b2d, _terrain_h(b2d) + 0.55)
	var dir := b3 - a3
	var length := dir.length()
	if length < 0.05:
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
	var target_tank := tank_pos
	var tank_node := _find_tank_node()
	if is_instance_valid(tank_node):
		target_tank = tank_node.global_position
	var target_boss := boss_pos
	var enemy_node := _find_enemy_node()
	if is_instance_valid(enemy_node):
		target_boss = enemy_node.global_position
	_set_beam(_beam_tank, anchor_pos, target_tank)
	_set_beam(_beam_boss, anchor_pos, target_boss)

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
		var world = mgr.get("world")
		if is_instance_valid(world) and is_instance_valid(world.get("local_player")):
			var lp = world.local_player
			if not _node_is_tank(lp) and not _is_node_dead(lp):
				if lp.global_position.distance_to(anchor_pos) <= radius:
					_contested = true
		if not _contested and mgr.get("remote_players") != null:
			for rp in mgr.remote_players.values():
				if is_instance_valid(rp) and not _node_is_tank(rp) and not _is_node_dead(rp):
					if rp.global_position.distance_to(anchor_pos) <= radius:
						_contested = true
						break

func _tint(mi: MeshInstance3D, color: Color, alpha: float) -> void:
	if not is_instance_valid(mi):
		return
	var m := mi.material_override as StandardMaterial3D
	if m:
		m.albedo_color = Color(color.r, color.g, color.b, alpha)
		m.emission = color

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
		var pulse := 0.5 + 0.5 * sin(_warn_elapsed * 7.0)

		_tint(_outer_ring, col, 0.90)
		_tint(_fill, col, 0.10)
		_tint(_progress_ring, GOLD_LIGHT if not danger else Color(1.0, 0.45, 0.20), 0.95)
		_update_label_color(col)

		if is_instance_valid(_outer_ring):
			var s := 1.0 + 0.025 * pulse
			_outer_ring.scale = Vector3(s, 1.0, s)
		if is_instance_valid(_progress_ring):
			var prog := clampf(_warn_elapsed / maxf(cast_time, 0.001), 0.0, 1.0)
			var ps := maxf(0.02, prog)
			_progress_ring.scale = Vector3(ps, 1.0, ps)

		if is_instance_valid(_label3d):
			_label3d.text = _cast_label_text()
			if danger:
				_label3d.text = "⚠️ ANCLA CONTESTADA\n" + tank_name.to_upper()

		_update_beams()
		queue_redraw()

		# Si el servidor nunca resolvió, se apaga sin inventar un resultado.
		if _warn_elapsed >= cast_time + 2.0:
			_phase = "fade"
			_elapsed = 0.0
		return

	if _phase == "result":
		_elapsed += delta
		if _elapsed >= 2.0:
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

	if is_instance_valid(_beam_tank):
		_beam_tank.visible = false
	if is_instance_valid(_beam_boss):
		_beam_boss.visible = false
	if is_instance_valid(_progress_ring):
		_progress_ring.visible = false

	var color := GOLD if _result_success else CRIMSON
	_update_label_color(color)
	if is_instance_valid(_label3d):
		_label3d.text = "⚖️ JUICIO SUPERADO" if _result_success else "💀 SENTENCIA EJECUTADA"
	if is_instance_valid(_label2d):
		_label2d.text = "⚖️ JUICIO SUPERADO" if _result_success else "💀 SENTENCIA EJECUTADA"

	_spawn_result_3d(p_data, color)

	# v903.1: Rayos tipo "Karthus" sobre los implicados.
	var karthus_targets: Array[Vector2] = []
	if _result_success:
		var tn := _find_tank_node()
		karthus_targets.append(tn.global_position if is_instance_valid(tn) else tank_pos)
	else:
		for t in _result_targets:
			karthus_targets.append(t)
	_spawn_karthus_rays(karthus_targets, color, not _result_success)

	queue_redraw()

func _spawn_result_3d(p_data: Dictionary, color: Color) -> void:
	if not _is_3d or not is_instance_valid(_fx_root):
		return
	var h := _terrain_h(anchor_pos)

	# Dos ondas de choque expansivas
	_spawn_wave(color, h, 0.0)
	_spawn_wave(color, h, 0.16)

	# Pilar de luz vertical
	_spawn_result_pillar(color, h)

	# Haces hacia los implicados
	if _result_success:
		var enemy_node := _find_enemy_node()
		var target_boss := enemy_node.global_position if is_instance_valid(enemy_node) else boss_pos
		var tank_node := _find_tank_node()
		var target_tank := tank_node.global_position if is_instance_valid(tank_node) else tank_pos
		_spawn_result_beam(target_boss, color, 0.030)
		_spawn_result_beam(target_tank, color, 0.045)
	else:
		for target in _result_targets:
			_spawn_result_beam(target, color, 0.055)

	# Esquirlas de energía
	for i in range(14):
		_spawn_shard(color, h)

func _spawn_wave(color: Color, h: float, delay: float) -> void:
	var mi := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = radius * _sf * 0.88
	tm.outer_radius = radius * _sf
	tm.rings = 40
	tm.ring_segments = 6
	mi.mesh = tm
	mi.material_override = _make_mat(color, 0.85, 6.0)
	mi.position = _p2d_to_3d(anchor_pos, h + 0.08)
	mi.scale = Vector3(0.22, 1.0, 0.22)
	_fx_root.add_child(mi)

	var tw := create_tween()
	if delay > 0.0:
		tw.tween_interval(delay)
	tw.tween_property(mi, "scale", Vector3(2.8, 1.0, 2.8), 1.0).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_callback(mi.queue_free)

func _spawn_result_pillar(color: Color, h: float) -> void:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radius * _sf * 0.06
	cm.bottom_radius = radius * _sf * 0.24
	cm.height = 6.0
	mi.mesh = cm
	mi.material_override = _make_mat(color, 0.30, 3.5)
	mi.position = _p2d_to_3d(anchor_pos, h + 3.0)
	mi.scale = Vector3(1.0, 0.05, 1.0)
	_fx_root.add_child(mi)

	var tw := create_tween()
	tw.tween_property(mi, "scale", Vector3(1.0, 1.0, 1.0), 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(mi, "scale", Vector3(0.01, 1.0, 0.01), 0.75).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(mi.queue_free)

func _spawn_result_beam(target: Vector2, color: Color, thickness: float) -> void:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = thickness
	cm.bottom_radius = thickness * 1.5
	cm.height = 1.0
	mi.mesh = cm
	mi.material_override = _make_mat(color, 0.90, 5.5)
	_fx_root.add_child(mi)
	_set_beam(mi, anchor_pos, target)

	var tw := create_tween()
	tw.tween_interval(0.30)
	tw.tween_property(mi, "scale", Vector3(0.01, 1.0, 0.01), 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(mi.queue_free)

func _spawn_shard(color: Color, h: float) -> void:
	var mi := MeshInstance3D.new()
	var sm := BoxMesh.new()
	sm.size = Vector3(0.07, 0.07, 0.14)
	mi.mesh = sm
	mi.material_override = _make_mat(color, 0.90, 4.0)
	mi.position = _p2d_to_3d(anchor_pos, h + 0.15)
	mi.rotation = Vector3(randf() * TAU, randf() * TAU, randf() * TAU)
	_fx_root.add_child(mi)

	var ang := randf() * TAU
	var dist := radius * _sf * randf_range(0.9, 2.4)
	var dest := mi.position + Vector3(cos(ang) * dist, randf_range(0.6, 2.1), sin(ang) * dist)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(mi, "position", dest, 1.0).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(mi, "scale", Vector3(0.01, 0.01, 0.01), 1.0)
	tw.chain().tween_callback(mi.queue_free)

func cancel() -> void:
	if _phase == "result":
		return
	_phase = "fade"
	_elapsed = 0.0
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
		if _phase == "result" and _result_success:
			pass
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

		# Haces 2D
		var tank_node := _find_tank_node()
		var target_tank := tank_node.global_position if is_instance_valid(tank_node) else tank_pos
		var enemy_node := _find_enemy_node()
		var target_boss := enemy_node.global_position if is_instance_valid(enemy_node) else boss_pos
		draw_line(Vector2.ZERO, target_tank - anchor_pos, Color(GOLD.r, GOLD.g, GOLD.b, 0.55), 3.0, true)
		draw_line(Vector2.ZERO, target_boss - anchor_pos, Color(GOLD.r, GOLD.g, GOLD.b, 0.35), 2.0, true)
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

func _spawn_karthus_rays(targets: Array, color: Color, explode: bool) -> void:
	if not _is_3d or not is_instance_valid(_fx_root):
		return
	for target in targets:
		var t2d := Vector2(target.x, target.y)
		var h := _terrain_h(t2d)
		# Rayo vertical descendente
		var beam := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.18
		cm.bottom_radius = 0.06
		cm.height = 8.0
		beam.mesh = cm
		beam.material_override = _make_mat(color, 0.85, 8.0)
		beam.position = _p2d_to_3d(t2d, h + 4.0)
		beam.scale = Vector3(0.01, 0.01, 0.01)
		_fx_root.add_child(beam)

		var tw := create_tween()
		tw.tween_property(beam, "scale", Vector3(1.0, 1.0, 1.0), 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_interval(0.35)
		tw.tween_property(beam, "scale", Vector3(0.01, 1.0, 0.01), 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.tween_callback(beam.queue_free)

		# Impacto en el suelo
		var impact := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.4
		tm.outer_radius = 0.6
		tm.rings = 32
		tm.ring_segments = 6
		impact.mesh = tm
		impact.material_override = _make_mat(color, 0.9, 7.0)
		impact.position = _p2d_to_3d(t2d, h + 0.08)
		impact.scale = Vector3(0.2, 1.0, 0.2)
		_fx_root.add_child(impact)

		var tw2 := create_tween()
		var final_scale := 3.2 if explode else 1.6
		tw2.tween_property(impact, "scale", Vector3(final_scale, 1.0, final_scale), 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw2.parallel().tween_property(impact.material_override, "albedo_color:a", 0.0, 0.55)
		tw2.tween_callback(impact.queue_free)

		if explode:
			for i in range(8):
				_spawn_shard(color, h)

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

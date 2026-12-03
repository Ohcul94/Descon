extends Node2D
# HealerTotemsVisual.gd (v904.0 - El Juicio del Oráculo)
# VFX procedural: N totems (pilares de energía) alrededor del jefe.
# Uno es el "Verdadero" (sutilmente distinto: pulso más rápido y tono más claro).
# Todos muestran un contador de curación; curar uno falso solo llena su contador.
# En éxito: los totems se disuelven en partículas doradas.
# En fallo: los totems explotan y se dispersan fragmentos carmesí.

var map_node: Node = null
var enemy_id := ""
var totems: Array = []
var true_index := 0
var time_limit_ms := 10000.0
var heal_required_mode := "percent"
var heal_source_mode := "either"
var totem_heal_radius := 120.0

var _is_3d := false
var _sf := 0.02
var _cz := 1.41421356

var _phase := "active"   # active -> result -> fade
var _elapsed := 0.0
var _freed := false
var _result_success := false

var _fx_root: Node3D = null
var _totem_nodes: Array = []
var _label3d: Label3D = null

const VIOLET := Color(0.62, 0.30, 1.0)
const VIOLET_LIGHT := Color(0.85, 0.70, 1.0)
const GOLD := Color(1.0, 0.78, 0.22)
const GOLD_LIGHT := Color(1.0, 0.95, 0.70)
const CRIMSON := Color(1.0, 0.13, 0.10)
const HEAL_GREEN := Color(0.0, 1.0, 0.0)
# Mismos colores que EntityHUD.gd usa para las barras de players/enemigos.
const BAR_BG := Color(0.06, 0.08, 0.10, 0.90)
const BAR_OUTLINE := Color(0.0, 0.0, 0.0, 0.95)
const HP_TRACK := Color(0.04, 0.22, 0.08, 0.45)
const HP_TRACK_LOW := Color(0.28, 0.06, 0.06, 0.50)
const HP_FILL := Color(0.10, 0.85, 0.25)
const HP_LOW := Color(1.0, 0.16, 0.16)
const TOTEM_HUD_HEIGHT_3D := 4.10

func setup(p_data: Dictionary, p_map: Node) -> void:
	map_node = p_map
	enemy_id = str(p_data.get("id", ""))
	time_limit_ms = float(p_data.get("timeLimitMs", 10000.0))
	heal_required_mode = str(p_data.get("healRequiredMode", "percent"))
	heal_source_mode = str(p_data.get("healSourceMode", "either"))
	totem_heal_radius = float(p_data.get("totemHealRadius", 120.0))
	var tlist: Array = p_data.get("totems", [])
	true_index = int(p_data.get("trueTotemIndex", 0))
	totems.clear()
	for t in tlist:
		var idx := int(t.get("index", 0))
		var is_t := (idx == true_index)
		var max_h := maxf(1.0, float(t.get("maxHp", 500.0)))
		var raw_hp := float(t.get("hp", t.get("healed", 0.0)))
		# Si es un totem falso y no trae vida inicial del server, generamos un valor ficticio
		# aleatorio (ej. 35% - 75%) para despistar y que no sea obvio que solo uno tiene vida diferente
		if not is_t and raw_hp <= 0.0:
			raw_hp = roundf(max_h * randf_range(0.35, 0.75))
		totems.append({
			"index": idx,
			"x": float(t.get("x", 0.0)),
			"y": float(t.get("y", 0.0)),
			"hp": maxf(0.0, raw_hp),
			"maxHp": max_h,
			"required": maxf(0.0, float(t.get("required", 0.0))),
			"sources": t.get("sources", {"skill": 0, "ammo": 0})
		})

	var cx = float(p_data.get("x", 0.0))
	var cy = float(p_data.get("y", 0.0))
	global_position = Vector2(cx, cy)

	_check_3d()
	if _is_3d:
		_build_3d()
	_refresh_counters()

	# Seguridad: auto-liberar.
	var tw := create_tween()
	tw.tween_interval(time_limit_ms / 1000.0 + 4.0)
	tw.tween_callback(_force_free)

func _sources_of(t: Dictionary) -> Dictionary:
	var s: Variant = t.get("sources", {})
	if s is Dictionary:
		return s
	return {}

func _totem_data(p_index: int) -> Dictionary:
	for t in totems:
		if int(t.get("index", -1)) == p_index:
			return t
	return {}

func _counter_text(t: Dictionary) -> String:
	var hp := maxf(0.0, float(t.get("hp", t.get("healed", 0.0))))
	var max_hp := maxf(1.0, float(t.get("maxHp", 500.0)))
	var text := str(int(round(hp))) + " / " + str(int(round(max_hp)))
	if heal_source_mode == "both":
		var s := _sources_of(t)
		var ok_skill := float(s.get("skill", 0)) > 0.0
		var ok_ammo := float(s.get("ammo", 0)) > 0.0
		text += "\nS:" + ("✓" if ok_skill else "·") + "  M:" + ("✓" if ok_ammo else "·")
	return text

func update_progress(p_data: Dictionary) -> void:
	if _phase != "active": return
	var incoming: Array = p_data.get("totems", [])
	for inc in incoming:
		if not inc is Dictionary: continue
		var idx := int(inc.get("index", -1))
		for t in totems:
			if int(t.get("index", -1)) != idx: continue
			var old_hp := float(t.get("hp", 0.0))
			t["hp"] = maxf(0.0, float(inc.get("hp", inc.get("healed", old_hp))))
			t["maxHp"] = maxf(1.0, float(inc.get("maxHp", float(t.get("maxHp", 500.0)))))
			t["required"] = maxf(0.0, float(inc.get("required", float(t.get("required", 0.0)))))
			if inc.has("sources"):
				t["sources"] = inc.get("sources", {})
			break
	_refresh_counters()

func _refresh_counters() -> void:
	for entry in _totem_nodes:
		if not entry is Dictionary: continue
		var data := _totem_data(int(entry.get("index", -1)))
		var hp := maxf(0.0, float(data.get("hp", 0.0)))
		var max_hp := maxf(1.0, float(data.get("maxHp", 500.0)))
		var ratio := clampf(hp / max_hp, 0.0, 1.0)

		var progress: MeshInstance3D = entry.get("progress")
		if is_instance_valid(progress):
			var pr := maxf(0.01, ratio)
			progress.scale = Vector3(pr, 1.0, pr)
	queue_redraw()

func show_heal(p_data: Dictionary) -> void:
	if _phase != "active" or not is_instance_valid(_fx_root): return
	var amount := int(round(float(p_data.get("amount", 0))))
	if amount <= 0: return
	var p2d := Vector2(float(p_data.get("x", 0.0)), float(p_data.get("y", 0.0)))
	var h := _terrain_h(p2d)
	var start := _p2d_to_3d(p2d, h + 4.2)

	# Destello luminoso y partículas ascendentes en el tótem curado
	_spawn_heal_pulse(_p2d_to_3d(p2d, h))

	# Número verde igual que DamageText.gd: pop, subida y fade.
	var label := Label3D.new()
	label.text = "+" + str(amount)
	label.font_size = 24
	label.outline_size = 6
	label.modulate = HEAL_GREEN
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.position = start
	label.scale = Vector3(0.5, 0.5, 0.5)
	_fx_root.add_child(label)

	var tw_pop := create_tween()
	tw_pop.tween_property(label, "scale", Vector3(1.2, 1.2, 1.2), 0.15).set_trans(Tween.TRANS_BACK)

	var tw_move := create_tween()
	tw_move.set_parallel(true)
	tw_move.tween_property(label, "position", start + Vector3(0, 1.6, 0), 1.0).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw_move.tween_property(label, "modulate:a", 0.0, 0.6).set_delay(1.0)
	tw_move.chain().tween_callback(label.queue_free)

func _spawn_heal_pulse(pos_3d: Vector3) -> void:
	if not is_instance_valid(_fx_root): return
	# 1. Onda expansiva sutil en la base
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.55
	tm.outer_radius = 0.70
	tm.rings = 32
	tm.ring_segments = 6
	ring.mesh = tm
	var rmat := _make_mat(Color(0.25, 1.0, 0.55), 0.75, 4.5)
	ring.material_override = rmat
	ring.position = pos_3d + Vector3(0, 0.12, 0)
	_fx_root.add_child(ring)

	var tw_r := create_tween()
	tw_r.set_parallel(true)
	tw_r.tween_property(ring, "scale", Vector3(2.8, 1.0, 2.8), 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw_r.tween_property(rmat, "albedo_color:a", 0.0, 0.55)
	tw_r.chain().tween_callback(ring.queue_free)

	# 2. Partículas de luz brillantes ascendiendo alrededor de la baliza
	var p := _make_light_particles(Color(0.35, 1.0, 0.65), 18, 0.9, 1.6, 3.2, 0.5, 1.2, true)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.65
	p.direction = Vector3(0, 1, 0)
	p.spread = 22.0
	p.position = pos_3d + Vector3(0, 0.8, 0)
	_fx_root.add_child(p)
	get_tree().create_timer(1.2).timeout.connect(func(): if is_instance_valid(p): p.queue_free())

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
	if not is_instance_valid(map_node): return off
	var wn := get_tree().get_first_node_in_group("world_node")
	if wn and wn.has_node("EntityManager"):
		var mgr = wn.get_node("EntityManager")
		if mgr and mgr.has_method("_sample_terrain_height"):
			return mgr._sample_terrain_height(p2d, map_node) + off
	if map_node.has_method("get_terrain_height_at_pos"):
		return map_node.get_terrain_height_at_pos(p2d) + off
	return off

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

func _make_metal_mat(color: Color, emission_col: Color = Color.BLACK, emission_e: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = 0.88
	m.roughness = 0.24
	if emission_e > 0.0:
		m.emission_enabled = true
		m.emission = emission_col
		m.emission_energy_multiplier = emission_e
	return m

static var _glow_tex_ref: GradientTexture2D = null
static func _get_glow_tex() -> GradientTexture2D:
	if _glow_tex_ref == null:
		var grad := Gradient.new()
		grad.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.45), Color(1, 1, 1, 0.0)])
		grad.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
		var tex := GradientTexture2D.new()
		tex.gradient = grad
		tex.fill = GradientTexture2D.FILL_RADIAL
		tex.fill_from = Vector2(0.5, 0.5)
		tex.fill_to = Vector2(0.5, 0.0)
		tex.width = 64
		tex.height = 64
		_glow_tex_ref = tex
	return _glow_tex_ref

func _make_light_particles(color: Color, amount: int, lifetime: float, speed_min: float, speed_max: float, scale_min: float, scale_max: float, one_shot: bool = false) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.45, 0.45)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = _get_glow_tex()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 3.5
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.no_depth_test = true
	q.material = mat
	p.mesh = q
	p.amount = amount
	p.lifetime = lifetime
	p.one_shot = one_shot
	p.explosiveness = 0.85 if one_shot else 0.0
	p.gravity = Vector3.ZERO
	p.initial_velocity_min = speed_min
	p.initial_velocity_max = speed_max
	p.scale_amount_min = scale_min
	p.scale_amount_max = scale_max
	p.emitting = true
	return p

# Proyecta un punto 3D al lienzo 2D exactamente igual que Entity._project_3d_pos_to_2d
# y calcula el escalado adaptativo por distancia igual que Entity._update_hud_zoom_scale.
func _project_3d_to_2d(pos_3d: Vector3) -> Dictionary:
	if not is_instance_valid(map_node):
		return {"visible": false}
	var cam3d: Camera3D = map_node.get("camera_3d")
	var sub_vp: SubViewport = map_node.get("sub_viewport")
	if not is_instance_valid(cam3d) or not is_instance_valid(sub_vp):
		return {"visible": false}
	if sub_vp.size.x <= 0 or sub_vp.size.y <= 0:
		return {"visible": false}
	if cam3d.is_position_behind(pos_3d):
		return {"visible": false}

	var sv_pixel: Vector2 = cam3d.unproject_position(pos_3d)
	var container = map_node.get("viewport_container")
	if is_instance_valid(container):
		sv_pixel *= Vector2(container.size) / Vector2(sub_vp.size)
		sv_pixel = container.global_position + sv_pixel * Vector2(container.scale)
	else:
		var main_size := Vector2(get_viewport().get_visible_rect().size)
		sv_pixel *= main_size / Vector2(sub_vp.size)

	var world_2d: Vector2 = get_viewport().get_canvas_transform().affine_inverse() * sv_pixel
	var dist: float = cam3d.global_position.distance_to(pos_3d)
	const REF_DIST := 18.0
	var dist_ratio: float = REF_DIST / maxf(2.0, dist)
	var hud_scale: float = clampf(pow(dist_ratio, 0.45), 0.8, 1.35)
	return {
		"visible": true,
		"pos": world_2d,
		"scale": hud_scale
	}

func _build_3d() -> void:
	var vp = map_node.sub_viewport
	if not is_instance_valid(vp): return
	_fx_root = Node3D.new()
	_fx_root.name = "HealerTotemsFX"
	vp.add_child(_fx_root)

	for t in totems:
		var tdata: Dictionary = t
		var t2d := Vector2(float(tdata.get("x", 0.0)), float(tdata.get("y", 0.0)))
		var h := _terrain_h(t2d)
		var is_true := (int(tdata.get("index", -1)) == true_index)

		var root := Node3D.new()
		root.position = _p2d_to_3d(t2d, h)
		_fx_root.add_child(root)

		var col := VIOLET_LIGHT if is_true else VIOLET

		# Baliza del Oráculo Sci-Fi: pedestal metálico, cristal energético flotante,
		# doble aro giroscópico y partículas de luz ascendentes.
		var pillar := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.36
		cm.bottom_radius = 0.56
		cm.height = 0.55
		cm.radial_segments = 8
		pillar.mesh = cm
		pillar.material_override = _make_metal_mat(Color(0.14, 0.16, 0.22), col, 0.4)
		pillar.position = Vector3(0, 0.28, 0)
		root.add_child(pillar)

		var cap := MeshInstance3D.new()
		var cap_m := CylinderMesh.new()
		cap_m.top_radius = 0.22
		cap_m.bottom_radius = 0.34
		cap_m.height = 0.18
		cap_m.radial_segments = 8
		cap.mesh = cap_m
		cap.material_override = _make_metal_mat(Color(0.20, 0.24, 0.32), col, 0.9)
		cap.position = Vector3(0, 0.64, 0)
		root.add_child(cap)

		# Cristal / Núcleo de energía flotante (pulsa más rápido en el verdadero)
		var orb := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.34
		sm.height = 0.88
		sm.radial_segments = 4
		sm.rings = 2
		orb.mesh = sm
		orb.material_override = _make_mat(col, 0.92, 6.5 if is_true else 4.5)
		orb.position = Vector3(0, 2.05, 0)
		root.add_child(orb)

		# Aros giroscópicos alrededor del núcleo
		var gyro1 := MeshInstance3D.new()
		var gm1 := TorusMesh.new()
		gm1.inner_radius = 0.62
		gm1.outer_radius = 0.69
		gm1.rings = 32
		gm1.ring_segments = 8
		gyro1.mesh = gm1
		gyro1.material_override = _make_metal_mat(Color(0.25, 0.28, 0.36), col, 1.8)
		gyro1.position = Vector3(0, 2.05, 0)
		gyro1.rotation = Vector3(0.45, 0.0, 0.3)
		root.add_child(gyro1)

		var gyro2 := MeshInstance3D.new()
		var gm2 := TorusMesh.new()
		gm2.inner_radius = 0.78
		gm2.outer_radius = 0.84
		gm2.rings = 32
		gm2.ring_segments = 8
		gyro2.mesh = gm2
		gyro2.material_override = _make_metal_mat(Color(0.22, 0.25, 0.32), col, 1.4)
		gyro2.position = Vector3(0, 2.05, 0)
		gyro2.rotation = Vector3(-0.5, 0.8, -0.35)
		root.add_child(gyro2)

		# Partículas de luz ambientales subiendo desde la baliza
		var ambient_p := _make_light_particles(col, 10 if is_true else 6, 1.4, 0.5, 1.2, 0.35, 0.75, false)
		ambient_p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		ambient_p.emission_sphere_radius = 0.45
		ambient_p.direction = Vector3(0, 1, 0)
		ambient_p.spread = 18.0
		ambient_p.position = Vector3(0, 0.9, 0)
		root.add_child(ambient_p)

		# Aro base
		var ring := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.55
		tm.outer_radius = 0.72
		tm.rings = 32
		tm.ring_segments = 6
		ring.mesh = tm
		ring.material_override = _make_mat(col, 0.85, 5.0)
		ring.position = Vector3(0, 0.08, 0)
		root.add_child(ring)

		# Aura de progreso en el suelo (complemento de la barra de vida).
		var progress := MeshInstance3D.new()
		var pm := TorusMesh.new()
		pm.inner_radius = 0.80
		pm.outer_radius = 0.94
		pm.rings = 32
		pm.ring_segments = 6
		progress.mesh = pm
		progress.material_override = _make_mat(GOLD_LIGHT, 0.95, 6.0)
		progress.position = Vector3(0, 0.11, 0)
		progress.scale = Vector3(0.01, 1.0, 0.01)
		root.add_child(progress)

		# Área visible de curación del totem verdadero (configurable en AdminDash).
		if is_true:
			var heal_ring := MeshInstance3D.new()
			var hr := TorusMesh.new()
			hr.inner_radius = maxf(0.05, totem_heal_radius * _sf * 0.97)
			hr.outer_radius = totem_heal_radius * _sf * 1.03
			hr.rings = 64
			hr.ring_segments = 8
			heal_ring.mesh = hr
			var heal_mat := _make_mat(Color(0.15, 1.0, 0.35, 0.55), 0.55, 2.0)
			heal_mat.albedo_color = Color(0.15, 1.0, 0.35, 0.22)
			heal_ring.material_override = heal_mat
			heal_ring.position = Vector3(0, 0.05, 0)
			root.add_child(heal_ring)

		# La barra de vida se dibuja proyectada en 2D en _draw() (idéntica a EntityHUD.gd),
		# mirando siempre a la cámara y acompañando el desplazamiento/zoom del jugador.
		_totem_nodes.append({
			"index": int(tdata.get("index", -1)),
			"root": root, "pillar": pillar, "ring": ring, "orb": orb,
			"gyro1": gyro1, "gyro2": gyro2,
			"progress": progress,
			"is_true": is_true, "phase": 0.0
		})

	# Etiqueta
	_label3d = Label3D.new()
	_label3d.text = "🕯️ ESTABILIZA EL TOTEM VERDADERO"
	_label3d.font_size = 40
	_label3d.outline_size = 12
	_label3d.modulate = VIOLET_LIGHT
	_label3d.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label3d.no_depth_test = true
	var center := Vector2.ZERO
	if totems.size() > 0:
		for t in totems:
			center += Vector2(float(t.x), float(t.y))
		center /= totems.size()
	var ch := _terrain_h(center)
	_label3d.position = _p2d_to_3d(center, ch + 5.5)
	_fx_root.add_child(_label3d)

func trigger_result(p_data: Dictionary) -> void:
	if _phase != "active":
		return
	# El servidor envía los contadores finales en el resultado.
	if p_data.has("totems"):
		update_progress(p_data)
	_phase = "result"
	_elapsed = 0.0
	_result_success = bool(p_data.get("success", false))
	var color := GOLD if _result_success else CRIMSON

	if is_instance_valid(_label3d):
		_label3d.text = "✨ TOTEM ESTABILIZADO" if _result_success else "💀 TOTEMS EXPLOTAN"
		_label3d.modulate = color

	for entry in _totem_nodes:
		var root: Node3D = entry.get("root")
		var is_true: bool = bool(entry.get("is_true", false))
		if not is_instance_valid(root):
			continue
		if _result_success and is_true:
			# Disolver el verdadero en partículas doradas.
			_spawn_dissolve(root, GOLD)
		elif not _result_success:
			_spawn_explosion(root, CRIMSON)
		else:
			# Falsos en éxito: simplemente se apagan.
			var tw := create_tween()
			tw.tween_property(root, "scale", Vector3(0.01, 0.01, 0.01), 0.4)
			tw.tween_callback(root.queue_free)
	queue_redraw()

	# Fragmentos y castigo visual en caso de fallo
	if not _result_success:
		_spawn_oracle_punish_rays()
		if is_instance_valid(map_node) and map_node.has_method("trigger_camera_shake"):
			map_node.trigger_camera_shake(0.38, 0.45)
	for i in range(16):
		_spawn_shard(color)

func _spawn_oracle_punish_rays() -> void:
	if not is_instance_valid(_fx_root): return
	var targets: Array = []
	for p in get_tree().get_nodes_in_group("player"):
		if is_instance_valid(p) and p is Node2D:
			targets.append(p.global_position)
	for rp in get_tree().get_nodes_in_group("remote_players"):
		if is_instance_valid(rp) and rp is Node2D:
			targets.append(rp.global_position)
	for p2d in targets:
		var h := _terrain_h(p2d)
		var pos3d := _p2d_to_3d(p2d, h)
		# Estallido de partículas de luz carmesí/violeta cayendo sobre el jugador
		var p := _make_light_particles(CRIMSON, 26, 0.75, 2.5, 6.0, 0.6, 1.5, true)
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		p.emission_box_extents = Vector3(0.45, 3.5, 0.45)
		p.direction = Vector3(0, -1, 0)
		p.spread = 35.0
		p.position = pos3d + Vector3(0, 3.8, 0)
		_fx_root.add_child(p)
		get_tree().create_timer(1.0).timeout.connect(func(): if is_instance_valid(p): p.queue_free())

		# Onda de impacto en el suelo
		var ring := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.4
		tm.outer_radius = 0.65
		ring.mesh = tm
		var rmat := _make_mat(CRIMSON, 0.85, 5.5)
		ring.material_override = rmat
		ring.position = pos3d + Vector3(0, 0.12, 0)
		_fx_root.add_child(ring)
		var tw_r := create_tween()
		tw_r.set_parallel(true)
		tw_r.tween_property(ring, "scale", Vector3(3.2, 1.0, 3.2), 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw_r.tween_property(rmat, "albedo_color:a", 0.0, 0.45)
		tw_r.chain().tween_callback(ring.queue_free)

func _spawn_dissolve(root: Node3D, color: Color) -> void:
	var tw := create_tween()
	tw.tween_property(root, "scale", Vector3(1.4, 1.4, 1.4), 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(root, "scale", Vector3(0.01, 0.01, 0.01), 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(root.queue_free)
	for i in range(12):
		_spawn_shard(color, root.position)

func _spawn_explosion(root: Node3D, color: Color) -> void:
	var origin := root.position
	# Esfera de choque + anillo expansivo desde el tótem
	if is_instance_valid(_fx_root):
		var blast := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.6
		sm.height = 1.2
		blast.mesh = sm
		var bmat := _make_mat(color, 0.85, 6.5)
		blast.material_override = bmat
		blast.position = origin + Vector3(0, 1.2, 0)
		_fx_root.add_child(blast)
		var tw_b := create_tween()
		tw_b.set_parallel(true)
		tw_b.tween_property(blast, "scale", Vector3(4.2, 4.2, 4.2), 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw_b.tween_property(bmat, "albedo_color:a", 0.0, 0.45)
		tw_b.chain().tween_callback(blast.queue_free)

		var ring := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.5
		tm.outer_radius = 0.8
		ring.mesh = tm
		var rmat := _make_mat(VIOLET_LIGHT, 0.9, 5.0)
		ring.material_override = rmat
		ring.position = origin + Vector3(0, 0.12, 0)
		_fx_root.add_child(ring)
		var tw_r := create_tween()
		tw_r.set_parallel(true)
		tw_r.tween_property(ring, "scale", Vector3(5.0, 1.0, 5.0), 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw_r.tween_property(rmat, "albedo_color:a", 0.0, 0.5)
		tw_r.chain().tween_callback(ring.queue_free)

	var tw := create_tween()
	tw.tween_property(root, "scale", Vector3(2.0, 0.2, 2.0), 0.25).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(root, "scale", Vector3(0.01, 0.01, 0.01), 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(root.queue_free)
	for i in range(10):
		_spawn_shard(color, origin)

func _spawn_shard(color: Color, origin_3d: Vector3 = Vector3.INF) -> void:
	if not is_instance_valid(_fx_root): return
	var mi := MeshInstance3D.new()
	var sm := BoxMesh.new()
	sm.size = Vector3(0.08, 0.08, 0.16)
	mi.mesh = sm
	mi.material_override = _make_mat(color, 0.9, 4.0)
	if origin_3d == Vector3.INF:
		var center := Vector2.ZERO
		if totems.size() > 0:
			for t in totems:
				center += Vector2(float(t.x), float(t.y))
			center /= totems.size()
		mi.position = _p2d_to_3d(center, _terrain_h(center) + 1.0)
	else:
		mi.position = origin_3d + Vector3(0, 1.0, 0)
	mi.rotation = Vector3(randf() * TAU, randf() * TAU, randf() * TAU)
	_fx_root.add_child(mi)
	var ang := randf() * TAU
	var dist := 1.5 + randf() * 2.5
	var dest := mi.position + Vector3(cos(ang) * dist, randf_range(0.5, 2.0), sin(ang) * dist)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(mi, "position", dest, 0.9).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(mi, "scale", Vector3(0.01, 0.01, 0.01), 0.9)
	tw.chain().tween_callback(mi.queue_free)

func cancel() -> void:
	if _phase == "result": return
	_phase = "fade"
	_elapsed = 0.0
	if is_instance_valid(_label3d):
		_label3d.text = "ORÁCULO INTERRUMPIDO"
		_label3d.modulate = Color(0.7, 0.7, 0.7)
	queue_redraw()

func _process(delta: float) -> void:
	if _freed: return
	if _phase == "active":
		_elapsed += delta
		# Pulsar totems; el verdadero pulsa más rápido.
		for entry in _totem_nodes:
			if not (entry is Dictionary): continue
			entry.phase += delta
			var is_true: bool = bool(entry.get("is_true", false))
			var speed := 8.0 if is_true else 4.0
			var pulse := 0.5 + 0.5 * sin(float(entry.get("phase", 0.0)) * speed)
			var orb = entry.get("orb")
			var ring = entry.get("ring")
			var gyro1 = entry.get("gyro1")
			var gyro2 = entry.get("gyro2")
			if is_instance_valid(orb):
				var s := 0.92 + 0.22 * pulse
				(orb as MeshInstance3D).scale = Vector3(s, s, s)
				(orb as MeshInstance3D).rotation.y += delta * (2.6 if is_true else 1.2)
			if is_instance_valid(gyro1):
				(gyro1 as MeshInstance3D).rotation.y += delta * (2.2 if is_true else 1.0)
				(gyro1 as MeshInstance3D).rotation.x += delta * 0.7
			if is_instance_valid(gyro2):
				(gyro2 as MeshInstance3D).rotation.y -= delta * (1.8 if is_true else 0.9)
				(gyro2 as MeshInstance3D).rotation.z += delta * 0.6
			if is_instance_valid(ring):
				var sr := 1.0 + 0.06 * pulse
				(ring as MeshInstance3D).scale = Vector3(sr, 1.0, sr)
		queue_redraw()
		if _elapsed >= time_limit_ms / 1000.0 + 1.0:
			_phase = "fade"
			_elapsed = 0.0
			queue_redraw()
	elif _phase == "result":
		_elapsed += delta
		if _elapsed >= 2.0:
			_force_free()
		else:
			queue_redraw()
	elif _phase == "fade":
		_elapsed += delta
		if _elapsed >= 0.5:
			_force_free()

func _get_hud_font() -> Font:
	var font: Font = null
	if SettingsManager and SettingsManager.bold_enemy_stats and SettingsManager.has_method("get_bold_font"):
		font = SettingsManager.get_bold_font()
	if not font:
		font = ThemeDB.fallback_font
	return font

func _draw_totem_hud_bar(tdata: Dictionary, local_pos: Vector2, hud_scale: float) -> void:
	var hp := maxf(0.0, float(tdata.get("hp", tdata.get("healed", 0.0))))
	var max_hp := maxf(1.0, float(tdata.get("maxHp", 500.0)))
	var ratio := clampf(hp / max_hp, 0.0, 1.0)

	# Mismas medidas, proporciones y colores que EntityHUD.gd
	var bar_w := 78.0
	var bar_h := 11.0
	var gap_avatar := 5.0
	var x0 := -bar_w * 0.5
	var hp_y := -gap_avatar - bar_h

	draw_set_transform(local_pos, 0.0, Vector2(hud_scale, hud_scale))

	# Fondo oscuro + track residual
	draw_rect(Rect2(x0, hp_y, bar_w, bar_h), BAR_BG)
	var track_col := HP_TRACK_LOW if ratio <= 0.3 else HP_TRACK
	draw_rect(Rect2(x0, hp_y, bar_w, bar_h), track_col)

	# Relleno continuo
	var fill_w := bar_w * ratio
	if fill_w > 0.0:
		var fill_col := HP_LOW if ratio <= 0.3 else HP_FILL
		draw_rect(Rect2(x0, hp_y, fill_w, bar_h), fill_col)

	# Borde exterior negro nítido
	draw_rect(Rect2(x0 - 1.0, hp_y - 1.0, bar_w + 2.0, bar_h + 2.0), BAR_OUTLINE, false, 1.0)

	# Texto numérico "actual / máximo" centrado dentro de la barra (como EntityHUD.gd)
	var font := _get_hud_font()
	if font:
		var cfg_size := int(SettingsManager.font_size_enemy_stats) if SettingsManager else 9
		var font_size := clampi(cfg_size, 8, 10)
		var hp_str := str(roundi(hp)) + " / " + str(roundi(max_hp))
		var ascent := font.get_ascent(font_size)
		var descent := font.get_descent(font_size)
		var text_y := hp_y + (bar_h + ascent - descent) / 2.0
		var text_w := font.get_string_size(hp_str, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		var text_x := x0 + (bar_w - text_w) / 2.0
		var text_pos := Vector2(text_x, text_y)
		draw_string_outline(font, text_pos, hp_str, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 3, Color.BLACK)
		for off in [Vector2(-1, 0), Vector2(1, 0), Vector2(0, -1), Vector2(0, 1)]:
			draw_string(font, text_pos + off, hp_str, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color.BLACK)
		draw_string(font, text_pos, hp_str, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color.WHITE)

		# Si requiere ambos (skill + munición), mostrar indicador compacto arriba de la barra
		if heal_source_mode == "both":
			var s := _sources_of(tdata)
			var ok_skill := float(s.get("skill", 0)) > 0.0
			var ok_ammo := float(s.get("ammo", 0)) > 0.0
			var sub_txt := "S:" + ("✓" if ok_skill else "·") + "  M:" + ("✓" if ok_ammo else "·")
			var sub_w := font.get_string_size(sub_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x
			var sub_pos := Vector2(-sub_w * 0.5, hp_y - 4.0)
			draw_string_outline(font, sub_pos, sub_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, 3, Color.BLACK)
			draw_string(font, sub_pos, sub_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, GOLD_LIGHT)

func _draw_result_icon(symbol: String, col: Color, local_pos: Vector2, hud_scale: float) -> void:
	var font := _get_hud_font()
	if not font:
		return
	draw_set_transform(local_pos, 0.0, Vector2(hud_scale, hud_scale))
	var fsize := 16
	var w := font.get_string_size(symbol, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize).x
	var p := Vector2(-w * 0.5, -8.0)
	draw_string_outline(font, p, symbol, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, 4, Color.BLACK)
	draw_string(font, p, symbol, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, col)

func _draw() -> void:
	if _phase == "fade":
		return

	if _is_3d:
		# Proyectar cada barra desde el tope del espantapájaros 3D al lienzo 2D
		# exactamente igual que EntityHUD.gd hace con enemigos y jugadores.
		for entry in _totem_nodes:
			if not (entry is Dictionary): continue
			var root_raw = entry.get("root")
			if not is_instance_valid(root_raw) or not (root_raw as Node3D).is_inside_tree(): continue
			var root: Node3D = root_raw
			var is_true := bool(entry.get("is_true", false))
			var tdata := _totem_data(int(entry.get("index", -1)))

			if _phase == "active":
				var pos_3d := root.global_position + Vector3(0.0, TOTEM_HUD_HEIGHT_3D, 0.0)
				var proj := _project_3d_to_2d(pos_3d)
				if bool(proj.get("visible", false)):
					var proj_pos: Vector2 = proj["pos"]
					_draw_totem_hud_bar(tdata, to_local(proj_pos), float(proj["scale"]))
			elif _phase == "result":
				if root.scale.x <= 0.15: continue
				var pos_3d := root.global_position + Vector3(0.0, TOTEM_HUD_HEIGHT_3D * root.scale.y, 0.0)
				var proj := _project_3d_to_2d(pos_3d)
				if bool(proj.get("visible", false)):
					var proj_pos: Vector2 = proj["pos"]
					if not _result_success:
						_draw_result_icon("✝", CRIMSON, to_local(proj_pos), float(proj["scale"]))
					elif is_true:
						_draw_result_icon("✓", GOLD, to_local(proj_pos), float(proj["scale"]))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		return

	# Fallback 2D: espantapájaros simple + barra de vida estilo EntityHUD.
	for t in totems:
		var tdata: Dictionary = t
		var pos := Vector2(float(tdata.get("x", 0.0)), float(tdata.get("y", 0.0))) - global_position
		var is_true := int(tdata.get("index", -1)) == true_index
		var col := VIOLET_LIGHT if is_true else VIOLET
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		draw_line(pos + Vector2(0, -22), pos + Vector2(0, 18), Color(0.32, 0.20, 0.10), 5.0)
		draw_line(pos + Vector2(-16, -10), pos + Vector2(16, -10), Color(0.38, 0.24, 0.11), 4.0)
		draw_circle(pos + Vector2(0, -26), 7.0, Color(0.66, 0.52, 0.26))
		draw_arc(pos, 22.0, 0.0, TAU, 32, col, 3.0, true)
		if is_true:
			draw_arc(pos, totem_heal_radius, 0.0, TAU, 64, Color(0.15, 1.0, 0.35, 0.75), 2.0, true)
			draw_circle(pos, totem_heal_radius, Color(0.15, 1.0, 0.35, 0.08))
		if _phase == "active":
			_draw_totem_hud_bar(tdata, pos + Vector2(0.0, -34.0), 1.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func _force_free() -> void:
	if _freed: return
	_freed = true
	_totem_nodes.clear()
	if is_instance_valid(_fx_root):
		_fx_root.queue_free()
		_fx_root = null
	queue_free()

func _exit_tree() -> void:
	if is_instance_valid(_fx_root):
		_fx_root.queue_free()
		_fx_root = null

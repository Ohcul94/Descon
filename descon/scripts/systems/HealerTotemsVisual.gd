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

func setup(p_data: Dictionary, p_map: Node) -> void:
	map_node = p_map
	enemy_id = str(p_data.get("id", ""))
	time_limit_ms = float(p_data.get("timeLimitMs", 10000.0))
	heal_required_mode = str(p_data.get("healRequiredMode", "percent"))
	heal_source_mode = str(p_data.get("healSourceMode", "either"))
	totem_heal_radius = float(p_data.get("totemHealRadius", 120.0))
	var tlist: Array = p_data.get("totems", [])
	totems.clear()
	for t in tlist:
		totems.append({
			"index": int(t.get("index", 0)),
			"x": float(t.get("x", 0.0)),
			"y": float(t.get("y", 0.0)),
			"hp": maxf(0.0, float(t.get("hp", t.get("healed", 0.0)))),
			"maxHp": maxf(1.0, float(t.get("maxHp", 500.0))),
			"required": maxf(0.0, float(t.get("required", 0.0))),
			"sources": t.get("sources", {"skill": 0, "ammo": 0})
		})
	true_index = int(p_data.get("trueTotemIndex", 0))

	var cx = float(p_data.get("x", 0.0))
	var cy = float(p_data.get("y", 0.0))
	global_position = Vector2(cx, cy)

	_check_3d()
	if _is_3d:
		_build_3d()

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
	var text := str(int(round(hp))) + "/" + str(int(round(max_hp)))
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
		var required := maxf(0.0, float(data.get("required", 0.0)))
		var ratio := clampf(hp / max_hp, 0.0, 1.0)
		var bar_w := float(entry.get("bar_w", 78.0 * _sf))

		var counter: Label3D = entry.get("counter")
		if is_instance_valid(counter):
			counter.text = _counter_text(data)

		var progress: MeshInstance3D = entry.get("progress")
		if is_instance_valid(progress):
			var pr := maxf(0.01, ratio)
			progress.scale = Vector3(pr, 1.0, pr)

		var hp_fill: MeshInstance3D = entry.get("hp_fill")
		if is_instance_valid(hp_fill):
			hp_fill.scale.x = maxf(0.001, ratio)
			hp_fill.position.x = -bar_w * 0.5 + bar_w * ratio * 0.5
			var fill_mat := hp_fill.material_override as StandardMaterial3D
			if fill_mat:
				var c := HP_LOW if ratio <= 0.3 else HP_FILL
				fill_mat.albedo_color = c
				fill_mat.emission = c

		var hp_track: MeshInstance3D = entry.get("hp_track")
		if is_instance_valid(hp_track):
			var track_mat := hp_track.material_override as StandardMaterial3D
			if track_mat:
				var tc := HP_TRACK_LOW if ratio <= 0.3 else HP_TRACK
				track_mat.albedo_color = tc
				track_mat.emission = tc

		var hp_marker: MeshInstance3D = entry.get("hp_marker")
		if is_instance_valid(hp_marker):
			hp_marker.visible = required > 0.0 and required < max_hp
			if hp_marker.visible:
				hp_marker.position.x = -bar_w * 0.5 + bar_w * clampf(required / max_hp, 0.0, 1.0)

func show_heal(p_data: Dictionary) -> void:
	if _phase != "active" or not is_instance_valid(_fx_root): return
	var amount := int(round(float(p_data.get("amount", 0))))
	if amount <= 0: return
	var p2d := Vector2(float(p_data.get("x", 0.0)), float(p_data.get("y", 0.0)))
	var start := _p2d_to_3d(p2d, _terrain_h(p2d) + 4.2)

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

func _make_bar_mat(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = 1.2
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.no_depth_test = true
	return m

func _make_bar_quad(size: Vector2, color: Color) -> MeshInstance3D:
	var q := QuadMesh.new()
	q.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.material_override = _make_bar_mat(color)
	return mi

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

		# Espantapájaros: mástil, brazos en cruz, saco de paja y sombrero.
		var pillar := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.09
		cm.bottom_radius = 0.13
		cm.height = 3.4
		pillar.mesh = cm
		pillar.material_override = _make_mat(Color(0.32, 0.20, 0.10, 1.0), 1.0, 0.25)
		pillar.position = Vector3(0, 1.7, 0)
		root.add_child(pillar)

		var arms := MeshInstance3D.new()
		var am := CylinderMesh.new()
		am.top_radius = 0.07
		am.bottom_radius = 0.07
		am.height = 2.3
		arms.mesh = am
		arms.material_override = _make_mat(Color(0.38, 0.24, 0.11, 1.0), 1.0, 0.25)
		arms.rotation.z = PI * 0.5
		arms.position = Vector3(0, 2.35, 0)
		root.add_child(arms)

		var body := MeshInstance3D.new()
		var bm := CylinderMesh.new()
		bm.top_radius = 0.28
		bm.bottom_radius = 0.46
		bm.height = 1.25
		body.mesh = bm
		body.material_override = _make_mat(Color(0.55, 0.42, 0.20, 1.0), 1.0, 0.35)
		body.position = Vector3(0, 1.85, 0)
		root.add_child(body)

		var head := MeshInstance3D.new()
		var hm := SphereMesh.new()
		hm.radius = 0.34
		hm.height = 0.68
		head.mesh = hm
		head.material_override = _make_mat(Color(0.66, 0.52, 0.26, 1.0), 1.0, 0.35)
		head.position = Vector3(0, 3.15, 0)
		root.add_child(head)

		var brim := MeshInstance3D.new()
		var brim_m := CylinderMesh.new()
		brim_m.top_radius = 0.58
		brim_m.bottom_radius = 0.58
		brim_m.height = 0.06
		brim.mesh = brim_m
		brim.material_override = _make_mat(Color(0.20, 0.13, 0.07, 1.0), 1.0, 0.2)
		brim.position = Vector3(0, 3.45, 0)
		root.add_child(brim)

		var hat := MeshInstance3D.new()
		# Godot no expone ConeMesh como tipo separado: un CylinderMesh con el
		# radio superior casi cero genera el cono del sombrero.
		var hat_m := CylinderMesh.new()
		hat_m.top_radius = 0.01
		hat_m.bottom_radius = 0.48
		hat_m.height = 0.55
		hat.mesh = hat_m
		hat.material_override = _make_mat(Color(0.20, 0.13, 0.07, 1.0), 1.0, 0.2)
		hat.position = Vector3(0, 3.72, 0)
		root.add_child(hat)

		# Ojos brillantes: el verdadero tiene el mismo tono más claro.
		for ex in [-0.14, 0.14]:
			var eye := MeshInstance3D.new()
			var eye_m := SphereMesh.new()
			eye_m.radius = 0.06
			eye_m.height = 0.12
			eye.mesh = eye_m
			eye.material_override = _make_mat(col, 1.0, 8.0)
			eye.position = Vector3(ex, 3.20, 0.31)
			root.add_child(eye)

		# Núcleo de energía en el pecho: pulsa más rápido en el verdadero.
		var orb := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.18
		sm.height = 0.36
		orb.mesh = sm
		orb.material_override = _make_mat(col, 0.9, 7.0)
		orb.position = Vector3(0, 1.95, 0.42)
		root.add_child(orb)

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

		# Barra de vida sobre el espantapájaros: mismas medidas y colores que
		# EntityHUD usa para las barras de players/enemigos.
		var bar_w := 78.0 * _sf
		var bar_h := 11.0 * _sf
		var hp_bar := Node3D.new()
		hp_bar.position = Vector3(0, 4.35, 0)
		root.add_child(hp_bar)

		var bar_outline := _make_bar_quad(Vector2(bar_w + 2.0 * _sf, bar_h + 2.0 * _sf), BAR_OUTLINE)
		hp_bar.add_child(bar_outline)
		var hp_bg := _make_bar_quad(Vector2(bar_w, bar_h), BAR_BG)
		hp_bg.position.z = 0.01
		hp_bar.add_child(hp_bg)
		var hp_track := _make_bar_quad(Vector2(bar_w, bar_h), HP_TRACK)
		hp_track.position.z = 0.02
		hp_bar.add_child(hp_track)
		var hp_fill := _make_bar_quad(Vector2(bar_w, bar_h), HP_FILL)
		hp_fill.position = Vector3(-bar_w * 0.5, 0.0, 0.03)
		hp_fill.scale.x = 0.001
		hp_bar.add_child(hp_fill)
		var hp_marker := _make_bar_quad(Vector2(2.0 * _sf, bar_h + 4.0 * _sf), GOLD_LIGHT)
		hp_marker.position = Vector3(-bar_w * 0.5, 0.0, 0.04)
		hp_bar.add_child(hp_marker)

		# Vida numérica "actual / máxima", como en el HUD de los players.
		var counter := Label3D.new()
		counter.text = _counter_text(tdata)
		counter.font_size = 24
		counter.outline_size = 6
		counter.modulate = Color.WHITE
		counter.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		counter.no_depth_test = true
		counter.position = Vector3(0, 4.35 + bar_h + 0.30, 0)
		root.add_child(counter)

		_totem_nodes.append({
			"index": int(tdata.get("index", -1)),
			"root": root, "pillar": pillar, "ring": ring, "orb": orb,
			"progress": progress, "counter": counter,
			"hp_bar": hp_bar, "hp_track": hp_track, "hp_fill": hp_fill,
			"hp_marker": hp_marker, "bar_w": bar_w,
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
		var counter: Label3D = entry.get("counter")
		if is_instance_valid(counter):
			if not _result_success:
				counter.text = "✝"
			elif is_true:
				counter.text = "✓"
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

	# Fragmentos
	for i in range(16):
		_spawn_shard(color)

func _spawn_dissolve(root: Node3D, color: Color) -> void:
	var tw := create_tween()
	tw.tween_property(root, "scale", Vector3(1.4, 1.4, 1.4), 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(root, "scale", Vector3(0.01, 0.01, 0.01), 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(root.queue_free)
	for i in range(12):
		_spawn_shard(color)

func _spawn_explosion(root: Node3D, color: Color) -> void:
	var tw := create_tween()
	tw.tween_property(root, "scale", Vector3(2.0, 0.2, 2.0), 0.25).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(root, "scale", Vector3(0.01, 0.01, 0.01), 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(root.queue_free)
	for i in range(10):
		_spawn_shard(color)

func _spawn_shard(color: Color) -> void:
	if not is_instance_valid(_fx_root): return
	var mi := MeshInstance3D.new()
	var sm := BoxMesh.new()
	sm.size = Vector3(0.08, 0.08, 0.16)
	mi.mesh = sm
	mi.material_override = _make_mat(color, 0.9, 4.0)
	var center := Vector2.ZERO
	if totems.size() > 0:
		for t in totems:
			center += Vector2(float(t.x), float(t.y))
		center /= totems.size()
	mi.position = _p2d_to_3d(center, _terrain_h(center) + 1.0)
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
			if is_instance_valid(orb):
				var s := 0.9 + 0.25 * pulse
				(orb as MeshInstance3D).scale = Vector3(s, s, s)
			if is_instance_valid(ring):
				var sr := 1.0 + 0.06 * pulse
				(ring as MeshInstance3D).scale = Vector3(sr, 1.0, sr)
		queue_redraw()
		if _elapsed >= time_limit_ms / 1000.0 + 1.0:
			_phase = "fade"
			_elapsed = 0.0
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

func _draw() -> void:
	if _is_3d: return
	# Fallback 2D: espantapájaros simple + barra de vida estilo EntityHUD.
	for t in totems:
		var tdata: Dictionary = t
		var pos := Vector2(float(tdata.get("x", 0.0)), float(tdata.get("y", 0.0))) - global_position
		var is_true := int(tdata.get("index", -1)) == true_index
		var col := VIOLET_LIGHT if is_true else VIOLET
		draw_line(pos + Vector2(0, -22), pos + Vector2(0, 18), Color(0.32, 0.20, 0.10), 5.0)
		draw_line(pos + Vector2(-16, -10), pos + Vector2(16, -10), Color(0.38, 0.24, 0.11), 4.0)
		draw_circle(pos + Vector2(0, -26), 7.0, Color(0.66, 0.52, 0.26))
		draw_arc(pos, 22.0, 0.0, TAU, 32, col, 3.0, true)
		if is_true:
			draw_arc(pos, totem_heal_radius, 0.0, TAU, 64, Color(0.15, 1.0, 0.35, 0.75), 2.0, true)
			draw_circle(pos, totem_heal_radius, Color(0.15, 1.0, 0.35, 0.08))

		var hp := maxf(0.0, float(tdata.get("hp", tdata.get("healed", 0.0))))
		var max_hp := maxf(1.0, float(tdata.get("maxHp", 500.0)))
		var ratio := clampf(hp / max_hp, 0.0, 1.0)
		var bar_w := 78.0
		var bar_h := 11.0
		var x0 := -bar_w * 0.5
		var y0 := -58.0
		var track_col := HP_TRACK_LOW if ratio <= 0.3 else HP_TRACK
		var fill_col := HP_LOW if ratio <= 0.3 else HP_FILL
		draw_rect(Rect2(x0, y0, bar_w, bar_h), BAR_BG)
		draw_rect(Rect2(x0, y0, bar_w, bar_h), track_col)
		if ratio > 0.0:
			draw_rect(Rect2(x0, y0, bar_w * ratio, bar_h), fill_col)
		draw_rect(Rect2(x0 - 1.0, y0 - 1.0, bar_w + 2.0, bar_h + 2.0), BAR_OUTLINE, false, 1.0)
		var txt := _counter_text(tdata)
		var font := ThemeDB.fallback_font
		if font:
			draw_string(font, Vector2(x0 + 2.0, y0 - 3.0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color.WHITE)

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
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

func setup(p_data: Dictionary, p_map: Node) -> void:
	map_node = p_map
	enemy_id = str(p_data.get("id", ""))
	time_limit_ms = float(p_data.get("timeLimitMs", 10000.0))
	heal_required_mode = str(p_data.get("healRequiredMode", "percent"))
	heal_source_mode = str(p_data.get("healSourceMode", "either"))
	var tlist: Array = p_data.get("totems", [])
	totems.clear()
	for t in tlist:
		totems.append({
			"index": int(t.get("index", 0)),
			"x": float(t.get("x", 0.0)),
			"y": float(t.get("y", 0.0)),
			"healed": maxf(0.0, float(t.get("healed", 0.0))),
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
	var healed := maxf(0.0, float(t.get("healed", 0.0)))
	var required := maxf(0.0, float(t.get("required", 0.0)))
	var text := ""
	if heal_required_mode == "flat":
		text = str(int(round(healed))) + "/" + str(int(round(required)))
	elif required > 0.0:
		text = str(int(round(clampf(healed / required, 0.0, 1.0) * 100.0))) + "%"
	else:
		text = "0%"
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
			t["healed"] = maxf(0.0, float(inc.get("healed", float(t.get("healed", 0.0)))))
			t["required"] = maxf(0.0, float(inc.get("required", float(t.get("required", 0.0)))))
			if inc.has("sources"):
				t["sources"] = inc.get("sources", {})
			break
	_refresh_counters()

func _refresh_counters() -> void:
	for entry in _totem_nodes:
		if not entry is Dictionary: continue
		var data := _totem_data(int(entry.get("index", -1)))
		var counter: Label3D = entry.get("counter")
		if is_instance_valid(counter):
			counter.text = _counter_text(data)
		var progress: MeshInstance3D = entry.get("progress")
		if is_instance_valid(progress):
			var required := float(data.get("required", 0.0))
			var ratio := 0.01
			if required > 0.0:
				ratio = clampf(float(data.get("healed", 0.0)) / required, 0.01, 1.0)
			progress.scale = Vector3(ratio, 1.0, ratio)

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

		# Pilar
		var pillar := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.18
		cm.bottom_radius = 0.32
		cm.height = 3.0
		pillar.mesh = cm
		var col := VIOLET_LIGHT if is_true else VIOLET
		pillar.material_override = _make_mat(col, 0.35, 4.0)
		pillar.position = Vector3(0, 1.5, 0)
		root.add_child(pillar)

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

		# Orbe superior
		var orb := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.22
		sm.height = 0.44
		orb.mesh = sm
		orb.material_override = _make_mat(col, 0.9, 6.0)
		orb.position = Vector3(0, 3.2, 0)
		root.add_child(orb)

		# Aro de progreso del contador de curación.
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

		# Contador visible sobre cada totem (el falso también se llena).
		var counter := Label3D.new()
		counter.text = _counter_text(tdata)
		counter.font_size = 28
		counter.outline_size = 9
		counter.modulate = GOLD_LIGHT
		counter.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		counter.no_depth_test = true
		counter.position = Vector3(0, 3.95, 0)
		root.add_child(counter)

		_totem_nodes.append({
			"index": int(tdata.get("index", -1)),
			"root": root, "pillar": pillar, "ring": ring, "orb": orb,
			"progress": progress, "counter": counter,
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
	_label3d.position = _p2d_to_3d(center, ch + 4.5)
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
			entry.phase += delta
			var is_true: bool = entry.is_true
			var speed := 8.0 if is_true else 4.0
			var pulse := 0.5 + 0.5 * sin(entry.phase * speed)
			var orb: MeshInstance3D = entry.orb
			var ring: MeshInstance3D = entry.ring
			if is_instance_valid(orb):
				var s := 0.9 + 0.25 * pulse
				orb.scale = Vector3(s, s, s)
			if is_instance_valid(ring):
				var sr := 1.0 + 0.06 * pulse
				ring.scale = Vector3(sr, 1.0, sr)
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
	# Fallback 2D: círculos y aro de contador para cada totem.
	for t in totems:
		var tdata: Dictionary = t
		var pos := Vector2(float(tdata.get("x", 0.0)), float(tdata.get("y", 0.0))) - global_position
		var is_true := int(tdata.get("index", -1)) == true_index
		var col := VIOLET_LIGHT if is_true else VIOLET
		draw_circle(pos, 18.0, Color(col.r, col.g, col.b, 0.25))
		draw_arc(pos, 22.0, 0.0, TAU, 32, col, 3.0, true)
		var required := float(tdata.get("required", 0.0))
		if required > 0.0:
			var ratio := clampf(float(tdata.get("healed", 0.0)) / required, 0.0, 1.0)
			draw_arc(pos, 27.0, -PI * 0.5, -PI * 0.5 + TAU * ratio, 32, GOLD_LIGHT, 4.0, true)

func _force_free() -> void:
	if _freed: return
	_freed = true
	if is_instance_valid(_fx_root):
		_fx_root.queue_free()
		_fx_root = null
	queue_free()

func _exit_tree() -> void:
	if is_instance_valid(_fx_root):
		_fx_root.queue_free()
		_fx_root = null
extends Node
class_name BasicAttackVFX

## Renderizador 2.5D en el SubViewport único del mapa para los 4 arquetipos de Ataque Básico:
## Melee (Sable Orbital), Distancia (Cañón Cinético), Disco Bumerán (Chakram) y Arco Voltaico (Tesla).
## Todos los VFX nacen y viajan a la altura 3D real de la nave (world_root_3d.position.y).

var em: Node = null
var _active_projectiles: Array[Dictionary] = []
var _transient_fx: Array[Dictionary] = []
var _proj_heights: Dictionary = {}

static var _sphere_mesh: SphereMesh = null
static var _torus_mesh: TorusMesh = null
static var _inner_torus_mesh: TorusMesh = null
static var _box_mesh: BoxMesh = null
static var _ring_mesh: TorusMesh = null
static var _quad_mesh: QuadMesh = null
static var _glaive_blade_mesh: ArrayMesh = null

static var _tex_flare: Texture2D = null
static var _tex_glow: Texture2D = null
static var _tex_sparks: Texture2D = null
static var _assets_loaded: bool = false
static var _vfx_scene_cache: Dictionary = {}

func setup(p_em: Node) -> void:
	em = p_em
	set_process(true)
	if NetworkManager:
		if NetworkManager.has_signal("basic_attack_performed") and not NetworkManager.basic_attack_performed.is_connected(_on_basic_attack_performed):
			NetworkManager.basic_attack_performed.connect(_on_basic_attack_performed)
		if NetworkManager.has_signal("basic_attack_hit") and not NetworkManager.basic_attack_hit.is_connected(_on_basic_attack_hit):
			NetworkManager.basic_attack_hit.connect(_on_basic_attack_hit)

func _exit_tree() -> void:
	if NetworkManager:
		if NetworkManager.has_signal("basic_attack_performed") and NetworkManager.basic_attack_performed.is_connected(_on_basic_attack_performed):
			NetworkManager.basic_attack_performed.disconnect(_on_basic_attack_performed)
		if NetworkManager.has_signal("basic_attack_hit") and NetworkManager.basic_attack_hit.is_connected(_on_basic_attack_hit):
			NetworkManager.basic_attack_hit.disconnect(_on_basic_attack_hit)
	_clear_all_fx()

func _clear_all_fx() -> void:
	for p in _active_projectiles:
		var p_node: Node = p.get("node")
		if is_instance_valid(p_node):
			p_node.queue_free()
	_active_projectiles.clear()
	for fx in _transient_fx:
		var f_node: Node = fx.get("node")
		if is_instance_valid(f_node):
			f_node.queue_free()
	_transient_fx.clear()
	_proj_heights.clear()

static func _ensure_assets() -> void:
	if not _assets_loaded:
		_assets_loaded = true
		if ResourceLoader.exists("res://VFX/textures/T_VFX_Flare_15.PNG"):
			_tex_flare = load("res://VFX/textures/T_VFX_Flare_15.PNG") as Texture2D
		if ResourceLoader.exists("res://VFX/textures/T_VFX_Glo31.png"):
			_tex_glow = load("res://VFX/textures/T_VFX_Glo31.png") as Texture2D
		if ResourceLoader.exists("res://VFX/textures/T_VFX_sparks112.jpg"):
			_tex_sparks = load("res://VFX/textures/T_VFX_sparks112.jpg") as Texture2D

	if _sphere_mesh == null:
		_sphere_mesh = SphereMesh.new()
		_sphere_mesh.radius = 0.34
		_sphere_mesh.height = 0.68
	if _torus_mesh == null:
		_torus_mesh = TorusMesh.new()
		_torus_mesh.inner_radius = 0.48
		_torus_mesh.outer_radius = 0.72
		_torus_mesh.rings = 22
		_torus_mesh.ring_segments = 8
	if _inner_torus_mesh == null:
		_inner_torus_mesh = TorusMesh.new()
		_inner_torus_mesh.inner_radius = 0.20
		_inner_torus_mesh.outer_radius = 0.34
		_inner_torus_mesh.rings = 16
		_inner_torus_mesh.ring_segments = 6
	if _box_mesh == null:
		_box_mesh = BoxMesh.new()
		_box_mesh.size = Vector3(1.0, 1.0, 1.0)
	if _ring_mesh == null:
		_ring_mesh = TorusMesh.new()
		_ring_mesh.inner_radius = 0.84
		_ring_mesh.outer_radius = 1.0
		_ring_mesh.rings = 28
		_ring_mesh.ring_segments = 6
	if _quad_mesh == null:
		_quad_mesh = QuadMesh.new()
		_quad_mesh.size = Vector2(1.0, 1.0)
	if _glaive_blade_mesh == null:
		_glaive_blade_mesh = _build_glaive_blade_mesh()

static func _build_glaive_blade_mesh() -> ArrayMesh:
	# Hoja curva estilizada de guadaña/chakram que sobresale del aro
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs: int = 8
	for i in range(segs):
		var t0: float = float(i) / float(segs)
		var t1: float = float(i + 1) / float(segs)
		var a0: float = lerpf(-0.18, 0.92, t0)
		var a1: float = lerpf(-0.18, 0.92, t1)
		var r_in0: float = lerpf(0.55, 1.08, t0)
		var r_in1: float = lerpf(0.55, 1.08, t1)
		var w0: float = sin(clampf(t0, 0.0, 1.0) * PI * 0.85) * 0.32 + 0.04 * (1.0 - t0)
		var w1: float = sin(clampf(t1, 0.0, 1.0) * PI * 0.85) * 0.32 + 0.04 * (1.0 - t1)
		var r_out0: float = r_in0 + w0
		var r_out1: float = r_in1 + w1

		var i0 := Vector3(cos(a0) * r_in0, 0.0, sin(a0) * r_in0)
		var i1 := Vector3(cos(a1) * r_in1, 0.0, sin(a1) * r_in1)
		var o0 := Vector3(cos(a0) * r_out0, 0.03, sin(a0) * r_out0)
		var o1 := Vector3(cos(a1) * r_out1, 0.03, sin(a1) * r_out1)

		st.set_uv(Vector2(t0, 0.0)); st.set_normal(Vector3.UP); st.add_vertex(i0)
		st.set_uv(Vector2(t0, 1.0)); st.set_normal(Vector3.UP); st.add_vertex(o0)
		st.set_uv(Vector2(t1, 1.0)); st.set_normal(Vector3.UP); st.add_vertex(o1)

		st.set_uv(Vector2(t0, 0.0)); st.set_normal(Vector3.UP); st.add_vertex(i0)
		st.set_uv(Vector2(t1, 1.0)); st.set_normal(Vector3.UP); st.add_vertex(o1)
		st.set_uv(Vector2(t1, 0.0)); st.set_normal(Vector3.UP); st.add_vertex(i1)
	return st.commit()

func _make_add_mat(col: Color, energy: float = 4.5, alpha: float = 0.9, tex: Texture2D = null, billboard: bool = false) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.albedo_color = Color(col.r, col.g, col.b, alpha)
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = energy
	if tex != null:
		mat.albedo_texture = tex
		mat.emission_texture = tex
	if billboard:
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		mat.billboard_keep_scale = true
	return mat

func _make_mesh_inst(mesh_res: Mesh, mat_res: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh_res
	mi.material_override = mat_res
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

func _get_map_ctx() -> Dictionary:
	var map_node: Node = get_tree().get_first_node_in_group("map")
	if not is_instance_valid(map_node):
		return {}
	var sub_vp: Variant = map_node.get("sub_viewport")
	if not (sub_vp is SubViewport) or not is_instance_valid(sub_vp):
		return {}
	var raw_sf: Variant = map_node.get("scale_factor")
	var raw_cz: Variant = map_node.get("correction_z")
	var sf: float = float(raw_sf) if raw_sf != null else 0.02
	var cz: float = float(raw_cz) if raw_cz != null else 1.41421356
	return {"map": map_node, "sub_vp": sub_vp, "sf": sf, "cz": cz}

func _to_3d_y(pos2d: Vector2, ctx: Dictionary, y_3d: float) -> Vector3:
	var sf: float = float(ctx.get("sf", 0.02))
	var cz: float = float(ctx.get("cz", 1.41421356))
	return Vector3(pos2d.x * sf, y_3d, pos2d.y * sf * cz)

func _get_entity_3d_y(ent: Node, fallback_y: float = 1.0) -> float:
	if is_instance_valid(ent):
		var wr: Variant = ent.get("world_root_3d")
		if wr is Node3D and is_instance_valid(wr):
			var py: float = (wr as Node3D).position.y
			if not is_nan(py) and not is_inf(py):
				return py
	return fallback_y

func _find_player_node(sender_id: String) -> Node2D:
	if sender_id == "" or not is_instance_valid(em):
		return null
	var world_ref: Variant = em.get("world")
	if is_instance_valid(world_ref):
		var lp: Variant = world_ref.get("local_player")
		if lp is Node2D and is_instance_valid(lp) and str(lp.get("entity_id")) == sender_id:
			return lp as Node2D
		var remotes: Variant = world_ref.get("remote_players")
		if typeof(remotes) == TYPE_DICTIONARY:
			var r_dict: Dictionary = remotes as Dictionary
			if r_dict.has(sender_id):
				var rp: Variant = r_dict[sender_id]
				if rp is Node2D and is_instance_valid(rp):
					return rp as Node2D
	return null

func _find_any_entity(ent_id: String) -> Node2D:
	if ent_id == "":
		return null
	var p_hit: Node2D = _find_player_node(ent_id)
	if is_instance_valid(p_hit):
		return p_hit
	if is_instance_valid(em):
		var world_ref: Variant = em.get("world")
		if is_instance_valid(world_ref):
			var enemies: Variant = world_ref.get("enemies")
			if typeof(enemies) == TYPE_DICTIONARY:
				var e_dict: Dictionary = enemies as Dictionary
				if e_dict.has(ent_id):
					var en: Variant = e_dict[ent_id]
					if en is Node2D and is_instance_valid(en):
						return en as Node2D
	return null

func _parse_color(hex_str: String, fallback: Color) -> Color:
	if hex_str != "" and Color.html_is_valid(hex_str):
		return Color(hex_str)
	return fallback

func _on_basic_attack_performed(data: Variant) -> void:
	if typeof(data) != TYPE_DICTIONARY:
		return
	var ev: Dictionary = data as Dictionary
	var ctx: Dictionary = _get_map_ctx()
	if ctx.is_empty():
		return

	_ensure_assets()
	var category: String = str(ev.get("category", "ranged"))
	var sender_id: String = str(ev.get("id", ""))
	var origin2d := Vector2(float(ev.get("x", 0.0)), float(ev.get("y", 0.0)))
	var owner_node: Node2D = _find_player_node(sender_id)
	var origin_y: float = 1.0
	if is_instance_valid(owner_node):
		origin2d = owner_node.global_position
		origin_y = _get_entity_3d_y(owner_node, 1.0)
	else:
		var map_node: Node = ctx.get("map")
		if is_instance_valid(map_node) and map_node.has_method("get_terrain_height_at_pos"):
			origin_y = float(map_node.call("get_terrain_height_at_pos", origin2d)) + 1.0

	var proj_id: String = str(ev.get("projId", ""))
	if proj_id != "":
		_proj_heights[proj_id] = origin_y
		if _proj_heights.size() > 80:
			var old_keys: Array = _proj_heights.keys()
			_proj_heights.erase(old_keys[0])

	var angle: float = float(ev.get("angle", 0.0))
	var step: int = int(ev.get("step", 1))
	var is_finisher: bool = bool(ev.get("isFinisher", false))
	var base_col: Color = _parse_color(str(ev.get("color", "")), Color(0.0, 0.9, 1.0))
	if is_finisher:
		base_col = _parse_color(str(ev.get("finisherColor", "")), base_col.lerp(Color(1.0, 0.85, 0.25), 0.55))

	match category:
		"melee":
			_spawn_melee_slash(ctx, origin2d, origin_y, angle, step, is_finisher, base_col, ev)
		"tesla":
			_spawn_tesla_chain(ctx, origin2d, origin_y, angle, is_finisher, base_col, ev)
		"boomerang":
			_spawn_boomerang_proj(ctx, sender_id, origin2d, origin_y, angle, is_finisher, base_col, ev)
		_:
			_spawn_ranged_proj(ctx, origin2d, origin_y, angle, is_finisher, base_col, ev)

	# Sonido remoto si el atacante es otro jugador y el estilo tiene sonido configurado
	var lp_node: Node = get_tree().get_first_node_in_group("player")
	var is_local_basic: bool = is_instance_valid(lp_node) and str(lp_node.get("entity_id")) == sender_id
	if not is_local_basic and AudioManager:
		var style_id: String = str(ev.get("styleId", ""))
		var ba_cfg: Dictionary = GameConstants.BASIC_ATTACKS_CONFIG if GameConstants else {}
		var styles: Variant = ba_cfg.get("styles", {})
		if typeof(styles) == TYPE_DICTIONARY and (styles as Dictionary).has(style_id):
			var sc: Variant = (styles as Dictionary)[style_id]
			if typeof(sc) == TYPE_DICTIONARY:
				if AudioManager.has_method("play_basic_attack_sound"):
					AudioManager.play_basic_attack_sound(sc as Dictionary, origin2d, is_finisher, step, true)
				elif AudioManager.has_method("play_sfx_path"):
					var sp: String = str((sc as Dictionary).get("sound", ""))
					if not sp.is_empty():
						var pct: float = float((sc as Dictionary).get("soundVolumePercent", 75.0))
						AudioManager.play_sfx_path(sp, origin2d, linear_to_db(clampf(pct / 100.0, 0.0001, 1.0)), float((sc as Dictionary).get("soundMaxDist", 1000.0)))

func _on_basic_attack_hit(data: Variant) -> void:
	if typeof(data) != TYPE_DICTIONARY:
		return
	var ev: Dictionary = data as Dictionary
	if not ev.has("x") or not ev.has("y"):
		return
	var ctx: Dictionary = _get_map_ctx()
	if ctx.is_empty():
		return
	_ensure_assets()

	var pos2d := Vector2(float(ev.get("x", 0.0)), float(ev.get("y", 0.0)))
	var col: Color = _parse_color(str(ev.get("color", "")), Color(1.0, 0.85, 0.35))
	var is_crit: bool = bool(ev.get("isCrit", false))
	var proj_id: String = str(ev.get("projId", ""))
	var y_3d: float = float(_proj_heights.get(proj_id, 1.0)) if (proj_id != "" and _proj_heights.has(proj_id)) else _get_entity_3d_y(get_tree().get_first_node_in_group("player"), 1.0)

	# Si el impacto pertenece a un proyectil ranged que terminó, un bumerán atrapado o un bumerán rebotado en estructura
	var hit_cat: String = str(ev.get("category", ""))
	if proj_id != "" and hit_cat == "boomerang" and bool(ev.get("bounceWall", false)):
		for p_item in _active_projectiles:
			if str(p_item.get("proj_id", "")) == proj_id:
				p_item["phase"] = "return"
				p_item["pos2d"] = pos2d
				var p_b: Node3D = p_item.get("node") as Node3D
				if is_instance_valid(p_b):
					p_b.position = _to_3d_y(pos2d, ctx, y_3d)
				_spawn_shock_ring(ctx, pos2d, y_3d, 75.0, col, 0.18)
				_spawn_spark_burst(ctx, pos2d, y_3d, col, 1.05)
				break
		return
	if proj_id != "" and ((hit_cat == "ranged" and bool(ev.get("finished", true))) or (hit_cat == "boomerang" and bool(ev.get("caught", false)))):
		for idx in range(_active_projectiles.size() - 1, -1, -1):
			var p_item: Dictionary = _active_projectiles[idx]
			if str(p_item.get("proj_id", "")) == proj_id:
				var p_n: Node3D = p_item.get("node") as Node3D
				if is_instance_valid(p_n):
					p_n.queue_free()
				_active_projectiles.remove_at(idx)
				break

	# Al regresar y ser atrapado por el dueño, no debe generar explosión/aura ni sonido de impacto
	if bool(ev.get("caught", false)):
		return

	_spawn_spark_burst(ctx, pos2d, y_3d, col, 1.45 if is_crit else 1.0)

	var aoe_r: float = float(ev.get("aoeRadius", 0.0))
	if aoe_r > 0.0:
		var aoe_pos := Vector2(float(ev.get("aoeX", pos2d.x)), float(ev.get("aoeY", pos2d.y)))
		_spawn_shock_ring(ctx, aoe_pos, y_3d, aoe_r, col, 0.28)

	if AudioManager and AudioManager.has_method("play_impact_sound"):
		var lp_hit: Node = get_tree().get_first_node_in_group("player")
		var lp_id: String = str(lp_hit.get("entity_id")) if is_instance_valid(lp_hit) else ""
		var atk_id: String = str(ev.get("attackerId", ev.get("id", "")))
		var tgt_id: String = str(ev.get("targetId", ""))
		var is_remote_hit: bool = (lp_id != "" and atk_id != "" and atk_id != lp_id and tgt_id != lp_id)
		var imp_kind: String = "hull"
		if bool(ev.get("caught", false)):
			imp_kind = "catch"
		elif is_crit:
			imp_kind = "crit"
		elif bool(ev.get("isFinisher", false)):
			imp_kind = "finisher"
		elif tgt_id != "":
			var tgt_node: Node2D = _find_any_entity(tgt_id)
			if is_instance_valid(tgt_node):
				var sh_val: Variant = tgt_node.get("current_shield")
				if (sh_val is float or sh_val is int) and float(sh_val) > 0.0:
					imp_kind = "shield"
		var imp_extra_db: float = 2.0 if hit_cat == "melee" else 0.5
		AudioManager.play_impact_sound(imp_kind, pos2d, is_remote_hit, imp_extra_db, hit_cat)

func _build_slash_arc_mesh(radius_px: float, arc_deg: float, ctx: Dictionary, inner_ratio: float = 0.42) -> ArrayMesh:
	var sf: float = float(ctx.get("sf", 0.02))
	var cz: float = float(ctx.get("cz", 1.41421356))
	var r_outer: float = maxf(0.8, radius_px * sf)
	var r_inner: float = r_outer * inner_ratio
	var half_rad: float = deg_to_rad(clampf(arc_deg, 20.0, 360.0)) * 0.5
	var segs: int = 28
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	for i in range(segs):
		var t0: float = float(i) / float(segs)
		var t1: float = float(i + 1) / float(segs)
		var a0: float = lerpf(-half_rad, half_rad, t0)
		var a1: float = lerpf(-half_rad, half_rad, t1)
		var taper0: float = sin(t0 * PI)
		var taper1: float = sin(t1 * PI)
		var ri0: float = lerpf(r_outer * 0.94, r_inner, taper0)
		var ri1: float = lerpf(r_outer * 0.94, r_inner, taper1)

		var o0 := Vector3(cos(a0) * r_outer, 0.0, sin(a0) * r_outer * cz)
		var o1 := Vector3(cos(a1) * r_outer, 0.0, sin(a1) * r_outer * cz)
		var i0 := Vector3(cos(a0) * ri0, 0.0, sin(a0) * ri0 * cz)
		var i1 := Vector3(cos(a1) * ri1, 0.0, sin(a1) * ri1 * cz)

		st.set_uv(Vector2(t0, 0.0)); st.set_normal(Vector3.UP); st.add_vertex(i0)
		st.set_uv(Vector2(t0, 1.0)); st.set_normal(Vector3.UP); st.add_vertex(o0)
		st.set_uv(Vector2(t1, 1.0)); st.set_normal(Vector3.UP); st.add_vertex(o1)

		st.set_uv(Vector2(t0, 0.0)); st.set_normal(Vector3.UP); st.add_vertex(i0)
		st.set_uv(Vector2(t1, 1.0)); st.set_normal(Vector3.UP); st.add_vertex(o1)
		st.set_uv(Vector2(t1, 0.0)); st.set_normal(Vector3.UP); st.add_vertex(i1)

	return st.commit()

func _sanitize_vfx_subtree(n: Node) -> void:
	if n is AnimationPlayer:
		(n as AnimationPlayer).stop()
		n.queue_free()
		return
	if n is GeometryInstance3D:
		(n as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if n is GPUParticles3D:
		(n as GPUParticles3D).emitting = true
	elif n is CPUParticles3D:
		(n as CPUParticles3D).emitting = true
	for ch in n.get_children():
		_sanitize_vfx_subtree(ch)

func _vfx_forward_yaw(angle_rad: float, ctx: Dictionary) -> float:
	var sf: float = float(ctx.get("sf", 0.02))
	var cz: float = float(ctx.get("cz", 1.41421356))
	var dx: float = cos(angle_rad) * sf
	var dz: float = sin(angle_rad) * sf * cz
	return atan2(-dx, -dz)

func _attach_finisher_vfx_scene(parent: Node3D, scene_path: String, uniform_scale: float, angle_rad: float = 0.0, ctx: Dictionary = {}) -> Node3D:
	if scene_path == "" or not ResourceLoader.exists(scene_path):
		return null
	var packed: PackedScene = null
	if _vfx_scene_cache.has(scene_path):
		packed = _vfx_scene_cache[scene_path] as PackedScene
	else:
		packed = load(scene_path) as PackedScene
		if packed != null:
			_vfx_scene_cache[scene_path] = packed
	if packed == null:
		return null
	var inst_raw: Node = packed.instantiate()
	if not (inst_raw is Node3D):
		if is_instance_valid(inst_raw):
			inst_raw.queue_free()
		return null
	var inst := inst_raw as Node3D
	_sanitize_vfx_subtree(inst)
	inst.rotation.y = _vfx_forward_yaw(angle_rad, ctx)
	inst.scale = Vector3.ONE * uniform_scale
	parent.add_child(inst)
	return inst

func _spawn_melee_slash(ctx: Dictionary, origin2d: Vector2, origin_y: float, angle: float, step: int, is_finisher: bool, col: Color, data: Dictionary) -> void:
	var sub_vp: Node = ctx["sub_vp"]
	var range_px: float = float(data.get("range", 220.0))
	var arc_deg: float = float(data.get("arcDeg", 120.0))

	var root := Node3D.new()
	root.position = _to_3d_y(origin2d, ctx, origin_y)
	sub_vp.add_child(root)

	var outer_mat: StandardMaterial3D = _make_add_mat(col, 6.2 if is_finisher else 4.5, 0.94, _tex_glow)
	var outer_mi: MeshInstance3D = _make_mesh_inst(_build_slash_arc_mesh(range_px, arc_deg, ctx, 0.36), outer_mat)

	var core_mat: StandardMaterial3D = _make_add_mat(Color.WHITE, 9.5 if is_finisher else 7.2, 0.96)
	var core_mi: MeshInstance3D = _make_mesh_inst(_build_slash_arc_mesh(range_px * 0.98, arc_deg * 0.9, ctx, 0.80), core_mat)
	core_mi.position.y = 0.04

	var sweep_dir: float = -1.0 if (step % 2 == 0) else 1.0
	var start_rot: float = -angle + (0.52 * sweep_dir)
	var end_rot: float = -angle - (0.42 * sweep_dir)
	var pivot := Node3D.new()
	pivot.rotation.y = start_rot
	pivot.rotation.x = 0.10 * sweep_dir
	pivot.scale = Vector3(0.78, 1.0, 0.78)
	pivot.add_child(outer_mi)
	pivot.add_child(core_mi)
	root.add_child(pivot)

	var fin_pivot: Node3D = null
	var fin_mat: StandardMaterial3D = null
	if is_finisher:
		fin_mat = _make_add_mat(col, 8.0, 0.92, _tex_glow)
		var fin_mi: MeshInstance3D = _make_mesh_inst(_build_slash_arc_mesh(range_px * 1.08, arc_deg * 1.12, ctx, 0.50), fin_mat)
		fin_pivot = Node3D.new()
		fin_pivot.rotation.y = -angle - (0.58 * sweep_dir)
		fin_pivot.rotation.x = -0.16 * sweep_dir
		fin_pivot.add_child(fin_mi)
		root.add_child(fin_pivot)
		_spawn_shock_ring(ctx, origin2d, origin_y, range_px * 0.9, col, 0.28)
		var fin_scene: String = str(data.get("finisherVfxScene", ""))
		if fin_scene != "":
			var front2d: Vector2 = origin2d + Vector2(cos(angle), sin(angle)) * (range_px * 0.55)
			var burst_root := Node3D.new()
			burst_root.position = _to_3d_y(front2d, ctx, origin_y)
			sub_vp.add_child(burst_root)
			_attach_finisher_vfx_scene(burst_root, fin_scene, 0.9, angle, ctx)
			_transient_fx.append({"node": burst_root, "kind": "vfx_node", "elapsed": 0.0, "duration": 0.55})

	var hits: Variant = data.get("hitTargets", [])
	if typeof(hits) == TYPE_ARRAY:
		for h in hits as Array:
			if typeof(h) == TYPE_DICTIONARY:
				var h_dict: Dictionary = h as Dictionary
				var hit_ent: Node2D = _find_any_entity(str(h_dict.get("id", "")))
				var hit_y: float = _get_entity_3d_y(hit_ent, origin_y)
				_spawn_spark_burst(ctx, Vector2(float(h_dict.get("x", origin2d.x)), float(h_dict.get("y", origin2d.y))), hit_y, col, 1.35 if is_finisher else 0.95)

	_transient_fx.append({
		"node": root,
		"kind": "melee",
		"pivot": pivot,
		"fin_pivot": fin_pivot,
		"mat": outer_mat,
		"core_mat": core_mat,
		"fin_mat": fin_mat,
		"start_rot": start_rot,
		"end_rot": end_rot,
		"elapsed": 0.0,
		"duration": 0.21 if is_finisher else 0.15
	})

func _spawn_ranged_proj(ctx: Dictionary, origin2d: Vector2, origin_y: float, angle: float, is_finisher: bool, col: Color, data: Dictionary) -> void:
	var sub_vp: Node = ctx["sub_vp"]
	var range_px: float = maxf(120.0, float(data.get("range", 640.0)))
	var speed_px: float = maxf(300.0, float(data.get("bulletSpeed", 1400.0)))
	var launch2d: Vector2 = origin2d + Vector2(cos(angle), sin(angle)) * 22.0

	var root := Node3D.new()
	root.position = _to_3d_y(launch2d, ctx, origin_y)
	sub_vp.add_child(root)

	var fin_scene_r: String = str(data.get("finisherVfxScene", "")) if is_finisher else ""
	var attached_r: Node3D = _attach_finisher_vfx_scene(root, fin_scene_r, 0.95, angle, ctx) if is_finisher else null
	if attached_r == null:
		var s_len: float = 2.05 if is_finisher else 1.28
		var s_w: float = 0.28 if is_finisher else 0.16

		var core_mi: MeshInstance3D = _make_mesh_inst(_box_mesh, _make_add_mat(Color.WHITE, 10.0, 0.96))
		core_mi.scale = Vector3(s_len, 0.12, s_w * 0.72)
		core_mi.rotation.y = -angle
		root.add_child(core_mi)

		var aura_mi: MeshInstance3D = _make_mesh_inst(_box_mesh, _make_add_mat(col, 6.2 if is_finisher else 4.5, 0.75))
		aura_mi.scale = Vector3(s_len * 1.32, 0.18, s_w * 1.9)
		aura_mi.rotation.y = -angle
		root.add_child(aura_mi)

		var head_flare: MeshInstance3D = _make_mesh_inst(_quad_mesh, _make_add_mat(col, 6.8 if is_finisher else 4.8, 0.92, _tex_flare, true))
		var flare_sz: float = 1.65 if is_finisher else 1.05
		head_flare.scale = Vector3(flare_sz, flare_sz, flare_sz)
		head_flare.position = Vector3(cos(angle) * (s_len * 0.45), 0.0, sin(angle) * (s_len * 0.45))
		root.add_child(head_flare)
	else:
		var halo_fin: MeshInstance3D = _make_mesh_inst(_quad_mesh, _make_add_mat(col, 7.0, 0.85, _tex_flare, true))
		halo_fin.scale = Vector3(2.1, 2.1, 2.1)
		root.add_child(halo_fin)

	_spawn_spark_burst(ctx, launch2d, origin_y, col, 1.05 if is_finisher else 0.55)
	if is_finisher:
		_spawn_shock_ring(ctx, launch2d, origin_y, 75.0, col, 0.18)

	_active_projectiles.append({
		"kind": "ranged",
		"proj_id": str(data.get("projId", "")),
		"node": root,
		"pos2d": launch2d,
		"y3d": origin_y,
		"angle": angle,
		"speed": speed_px,
		"range": range_px,
		"traveled": 0.0,
		"trail_cd": 0.0,
		"col": col,
		"is_finisher": is_finisher,
		"ctx": ctx
	})

func _spawn_boomerang_proj(ctx: Dictionary, sender_id: String, origin2d: Vector2, origin_y: float, angle: float, is_finisher: bool, col: Color, data: Dictionary) -> void:
	var sub_vp: Node = ctx["sub_vp"]
	var range_px: float = maxf(120.0, float(data.get("range", 540.0)))
	var out_speed: float = maxf(200.0, float(data.get("bulletSpeed", 980.0)))
	var ret_speed: float = maxf(250.0, float(data.get("returnSpeed", 1180.0)))
	var launch2d: Vector2 = origin2d

	var root := Node3D.new()
	root.position = _to_3d_y(launch2d, ctx, origin_y)
	sub_vp.add_child(root)

	var disc_pivot := Node3D.new()
	disc_pivot.rotation.x = 0.16 # Leve inclinación hacia cámara para lectura limpia 2.5D
	var sc: float = 1.38 if is_finisher else 1.12
	disc_pivot.scale = Vector3(sc, sc, sc)
	root.add_child(disc_pivot)

	# Aro exterior plasma
	var outer_ring: MeshInstance3D = _make_mesh_inst(_torus_mesh, _make_add_mat(col, 6.5, 0.92))
	outer_ring.scale = Vector3(1.0, 0.32, 1.0)
	disc_pivot.add_child(outer_ring)

	# Turbina interior dorada/blanca
	var inner_ring: MeshInstance3D = _make_mesh_inst(_inner_torus_mesh, _make_add_mat(Color(1.0, 0.95, 0.72), 8.5, 0.95))
	inner_ring.scale = Vector3(1.0, 0.45, 1.0)
	disc_pivot.add_child(inner_ring)

	# 3 Hojas curvas de chakram principales
	var blade_col: Color = col.lerp(Color.WHITE, 0.48 if is_finisher else 0.35)
	var blade_mat: StandardMaterial3D = _make_add_mat(blade_col, 8.6 if is_finisher else 5.8, 0.95, _tex_glow)
	for b_idx in range(3):
		var b_pivot := Node3D.new()
		b_pivot.rotation.y = (TAU / 3.0) * float(b_idx)
		var blade_mi: MeshInstance3D = _make_mesh_inst(_glaive_blade_mesh, blade_mat)
		b_pivot.add_child(blade_mi)
		disc_pivot.add_child(b_pivot)

	# En Remate (Finisher): evolución visual propia del Chakram (sin escena de misil):
	# - Corona superior contrarrotante con 3 hojas solares más largas y afiladas
	# - Halo exterior de corte energético + doble turbina incandescente
	var counter_pivot: Node3D = null
	if is_finisher:
		counter_pivot = Node3D.new()
		counter_pivot.rotation.x = 0.16
		counter_pivot.position.y = 0.09
		counter_pivot.scale = Vector3(sc * 1.12, sc, sc * 1.12)
		root.add_child(counter_pivot)

		var crown_ring: MeshInstance3D = _make_mesh_inst(_ring_mesh, _make_add_mat(Color(1.0, 0.92, 0.55), 9.5, 0.92))
		crown_ring.scale = Vector3(1.18, 0.22, 1.18)
		counter_pivot.add_child(crown_ring)

		var cut_halo: MeshInstance3D = _make_mesh_inst(_ring_mesh, _make_add_mat(col, 6.8, 0.72))
		cut_halo.scale = Vector3(1.42, 0.18, 1.42)
		disc_pivot.add_child(cut_halo)

		var fin_blade_mat: StandardMaterial3D = _make_add_mat(Color(1.0, 0.96, 0.78), 10.5, 0.98, _tex_glow)
		for f_idx in range(3):
			var fb_pivot := Node3D.new()
			fb_pivot.rotation.y = (TAU / 3.0) * float(f_idx) + (PI / 3.0)
			fb_pivot.scale = Vector3(1.16, 1.0, 1.16)
			var fb_mi: MeshInstance3D = _make_mesh_inst(_glaive_blade_mesh, fin_blade_mat)
			fb_pivot.add_child(fb_mi)
			counter_pivot.add_child(fb_pivot)

		_spawn_shock_ring(ctx, launch2d, origin_y, 92.0, col, 0.22)

	# Núcleo brillante + Flare billboard
	var hub: MeshInstance3D = _make_mesh_inst(_sphere_mesh, _make_add_mat(Color.WHITE, 11.5 if is_finisher else 9.5, 0.98))
	hub.scale = Vector3(0.54, 0.28, 0.54) if is_finisher else Vector3(0.45, 0.25, 0.45)
	disc_pivot.add_child(hub)

	var flare_mi: MeshInstance3D = _make_mesh_inst(_quad_mesh, _make_add_mat(col, 7.5 if is_finisher else 6.0, 0.88, _tex_flare, true))
	flare_mi.scale = Vector3(2.45 * sc, 2.45 * sc, 2.45 * sc) if is_finisher else Vector3(2.2 * sc, 2.2 * sc, 2.2 * sc)
	root.add_child(flare_mi)

	_spawn_spark_burst(ctx, launch2d, origin_y, col, 1.15 if is_finisher else 0.85)

	_active_projectiles.append({
		"kind": "boomerang",
		"proj_id": str(data.get("projId", "")),
		"node": root,
		"spin_node": disc_pivot,
		"counter_node": counter_pivot,
		"sender_id": sender_id,
		"origin2d": origin2d,
		"pos2d": launch2d,
		"y3d": origin_y,
		"angle": angle,
		"out_speed": out_speed,
		"ret_speed": ret_speed,
		"range": range_px,
		"traveled": 0.0,
		"phase": "out",
		"life": 0.0,
		"trail_cd": 0.0,
		"spark_cd": 0.0,
		"col": col,
		"is_finisher": is_finisher,
		"ctx": ctx
	})

func _spawn_trail_slice(ctx: Dictionary, pos2d: Vector2, y_3d: float, dir_ang: float, col: Color, length_3d: float, width_3d: float, dur: float) -> void:
	var sub_vp: Node = ctx["sub_vp"]
	var root := Node3D.new()
	root.position = _to_3d_y(pos2d, ctx, y_3d)
	sub_vp.add_child(root)

	var mat: StandardMaterial3D = _make_add_mat(col, 4.6, 0.68)
	var mi: MeshInstance3D = _make_mesh_inst(_box_mesh, mat)
	mi.rotation.y = -dir_ang
	mi.scale = Vector3(length_3d, 0.07, width_3d)
	root.add_child(mi)

	_transient_fx.append({
		"node": root,
		"kind": "trail",
		"mesh": mi,
		"mat": mat,
		"start_scale": mi.scale,
		"elapsed": 0.0,
		"duration": dur
	})

func _spawn_tesla_chain(ctx: Dictionary, origin2d: Vector2, origin_y: float, angle: float, is_finisher: bool, col: Color, data: Dictionary) -> void:
	var sub_vp: Node = ctx["sub_vp"]
	var chain: Variant = data.get("chainTargets", [])
	var points2d: Array[Vector2] = [origin2d]
	var points_y: Array[float] = [origin_y]
	var has_hit: bool = typeof(chain) == TYPE_ARRAY and not (chain as Array).is_empty()

	var wall_hit: bool = (not has_hit) and bool(data.get("wallHit", false))
	if has_hit:
		for hop in chain as Array:
			if typeof(hop) == TYPE_DICTIONARY:
				var h_dict: Dictionary = hop as Dictionary
				var h_pos := Vector2(float(h_dict.get("x", origin2d.x)), float(h_dict.get("y", origin2d.y)))
				var h_ent: Node2D = _find_any_entity(str(h_dict.get("id", "")))
				var h_y: float = _get_entity_3d_y(h_ent, origin_y)
				points2d.append(h_pos)
				points_y.append(h_y)
	elif wall_hit:
		points2d.append(Vector2(float(data.get("wallX", origin2d.x)), float(data.get("wallY", origin2d.y))))
		points_y.append(origin_y)
	else:
		# Si no impactó en ningún enemigo ni pared, dispara igual el rayo visual progresivo hasta el rango configurado
		var full_r: float = maxf(60.0, float(data.get("range", 460.0)))
		points2d.append(origin2d + Vector2(cos(angle), sin(angle)) * full_r)
		points_y.append(origin_y)

	var root := Node3D.new()
	sub_vp.add_child(root)
	var mat_outer: StandardMaterial3D = _make_add_mat(col, 8.6 if is_finisher else 6.4, 0.96)
	var mat_core: StandardMaterial3D = _make_add_mat(Color.WHITE, 12.5, 0.98)

	_spawn_electric_burst_3d(ctx, origin2d, origin_y, col, 0.72 if is_finisher else 0.55)

	# Calcular longitudes acumuladas para que el rayo se dibuje de forma uniforme desde la nave hacia cada blanco
	var hop_count: int = points2d.size() - 1
	var seg_pts3: Array[Vector3] = []
	var cum_dists: Array[float] = [0.0]
	var total_dist: float = 0.0
	for i in range(hop_count + 1):
		var p3: Vector3 = _to_3d_y(points2d[i], ctx, points_y[i])
		seg_pts3.append(p3)
		if i > 0:
			total_dist += maxf(0.2, seg_pts3[i - 1].distance_to(p3))
			cum_dists.append(total_dist)
	if total_dist < 0.01:
		total_dist = 1.0

	var draw_nodes: Array[Dictionary] = []
	var hop_impacts: Array[Dictionary] = []
	for i in range(hop_count):
		var a3: Vector3 = seg_pts3[i]
		var b3: Vector3 = seg_pts3[i + 1]
		var t_start: float = cum_dists[i] / total_dist
		var t_end: float = cum_dists[i + 1] / total_dist
		_build_jagged_bolt_segment(root, a3, b3, mat_outer, mat_core, is_finisher, true, t_start, t_end, draw_nodes)
		# En remate o salto primario añadimos una onda secundaria entrelazada más fina
		if is_finisher or i == 0:
			_build_jagged_bolt_segment(root, a3, b3, mat_outer, mat_core, is_finisher, false, t_start, t_end, draw_nodes, true)
		if has_hit or wall_hit:
			hop_impacts.append({
				"th": t_end,
				"pos2d": points2d[i + 1],
				"y3d": points_y[i + 1],
				"is_primary": (i == 0),
				"triggered": false
			})

	var draw_dur: float = clampf(0.065 + float(maxi(0, hop_count - 1)) * 0.032, 0.065, 0.145)
	_transient_fx.append({
		"node": root,
		"kind": "tesla",
		"mat": mat_outer,
		"core_mat": mat_core,
		"segs": draw_nodes,
		"impacts": hop_impacts,
		"ctx": ctx,
		"col": col,
		"is_finisher": is_finisher,
		"draw_dur": draw_dur,
		"elapsed": 0.0,
		"duration": draw_dur + 0.165
	})

func _orient_segment_3d(mi: MeshInstance3D, p_from: Vector3, p_to: Vector3) -> void:
	var vec: Vector3 = p_to - p_from
	var dist: float = vec.length()
	if dist < 0.01:
		return
	mi.position = (p_from + p_to) * 0.5
	var dir: Vector3 = vec / dist
	var up_v: Vector3 = Vector3.FORWARD if absf(dir.dot(Vector3.UP)) > 0.98 else Vector3.UP
	mi.transform.basis = Basis.looking_at(dir, up_v)

func _add_tesla_segment_mesh(parent: Node3D, p_a: Vector3, p_b: Vector3, mat: StandardMaterial3D, thick: float, th: float, draw_nodes: Array[Dictionary]) -> void:
	var seg_len: float = p_a.distance_to(p_b)
	if seg_len <= 0.01:
		return
	var mi: MeshInstance3D = _make_mesh_inst(_box_mesh, mat)
	_orient_segment_3d(mi, p_a, p_b)
	var sc := Vector3(thick, thick, seg_len * 1.12)
	mi.scale = sc
	mi.visible = th <= 0.02
	parent.add_child(mi)
	draw_nodes.append({
		"node": mi,
		"th": th,
		"scale": sc
	})

func _build_jagged_bolt_segment(parent: Node3D, p_from: Vector3, p_to: Vector3, mat: StandardMaterial3D, core_mat: StandardMaterial3D, is_finisher: bool, with_branch: bool, t_start: float = 0.0, t_end: float = 1.0, draw_nodes: Array[Dictionary] = [], is_secondary_arc: bool = false) -> void:
	var diff: Vector3 = p_to - p_from
	var total_len: float = diff.length()
	if total_len < 0.05:
		return
	var segs: int = clampi(int(round(total_len * (3.2 if is_secondary_arc else 4.0))), 10, 26)
	var forward: Vector3 = diff / total_len
	var side: Vector3 = forward.cross(Vector3.UP).normalized()
	if side.length_squared() < 0.01:
		side = Vector3.RIGHT
	var amp: float = clampf(total_len * 0.19, 0.55, 1.48) * (1.22 if is_finisher else 1.0) * (0.78 if is_secondary_arc else 1.0)

	var prev: Vector3 = p_from
	var walk_lat: float = 0.0
	var branch_budget: int = 3 if (with_branch and is_finisher) else (2 if with_branch else 0)
	for i in range(1, segs + 1):
		var t: float = float(i) / float(segs)
		var pt: Vector3 = p_from.lerp(p_to, t)
		if i < segs:
			var env: float = sin(t * PI)
			walk_lat = clampf(walk_lat * 0.52 + randf_range(-0.68, 0.68), -1.15, 1.15)
			var lateral_off: float = (walk_lat + randf_range(-0.45, 0.45)) * amp * env
			var vert_off: float = randf_range(-0.26, 0.26) * amp * env
			pt += side * lateral_off + Vector3(0.0, vert_off, 0.0)

		var seg_th: float = lerpf(t_start, t_end, t)
		var base_thick: float = (0.14 if is_finisher else 0.10) if is_secondary_arc else (0.23 if is_finisher else 0.15)
		var thick: float = base_thick * randf_range(0.75, 1.18)

		_add_tesla_segment_mesh(parent, prev, pt, mat, thick, seg_th, draw_nodes)
		if not is_secondary_arc:
			_add_tesla_segment_mesh(parent, prev, pt, core_mat, thick * 0.42, seg_th, draw_nodes)

		# Ramificaciones quebradas en 2 sub-tramos que salen del rayo principal
		if branch_budget > 0 and i >= 2 and i <= segs - 2 and randf() < 0.34:
			branch_budget -= 1
			var b_dir_sign: float = -1.0 if randf() < 0.5 else 1.0
			var fork_mid: Vector3 = pt + side * (b_dir_sign * randf_range(0.32, 0.72)) + forward * randf_range(0.25, 0.58) + Vector3(0.0, randf_range(-0.18, 0.18), 0.0)
			var fork_end: Vector3 = fork_mid + side * (b_dir_sign * randf_range(0.25, 0.65) + randf_range(-0.2, 0.2)) + forward * randf_range(0.22, 0.55) + Vector3(0.0, randf_range(-0.18, 0.18), 0.0)
			_add_tesla_segment_mesh(parent, pt, fork_mid, mat, thick * 0.56, seg_th, draw_nodes)
			_add_tesla_segment_mesh(parent, fork_mid, fork_end, mat, thick * 0.34, minf(1.0, seg_th + 0.04), draw_nodes)
		prev = pt

func _spawn_electric_burst_3d(ctx: Dictionary, pos2d: Vector2, y_3d: float, col: Color, size_mult: float) -> void:
	var sub_vp: Node = ctx["sub_vp"]
	var root := Node3D.new()
	root.position = _to_3d_y(pos2d, ctx, y_3d)
	sub_vp.add_child(root)

	var core_mat: StandardMaterial3D = _make_add_mat(Color.WHITE, 10.5, 0.95)
	var arc_mat: StandardMaterial3D = _make_add_mat(col, 7.8, 0.92)
	var core_mi: MeshInstance3D = _make_mesh_inst(_sphere_mesh, core_mat)
	core_mi.scale = Vector3.ONE * (0.42 * size_mult)
	root.add_child(core_mi)

	# 4 mini-arcos radiales 3D sin sprites planos
	for k in range(4):
		var a: float = (TAU / 4.0) * float(k) + randf_range(-0.45, 0.45)
		var r: float = randf_range(0.55, 0.95) * size_mult
		var p_mid := Vector3(cos(a) * r * 0.5, randf_range(-0.18, 0.18), sin(a) * r * 0.5)
		var p_tip := Vector3(cos(a + randf_range(-0.35, 0.35)) * r, randf_range(-0.22, 0.22), sin(a + randf_range(-0.35, 0.35)) * r)
		var seg1: MeshInstance3D = _make_mesh_inst(_box_mesh, arc_mat)
		_orient_segment_3d(seg1, Vector3.ZERO, p_mid)
		seg1.scale = Vector3(0.08 * size_mult, 0.08 * size_mult, p_mid.length())
		root.add_child(seg1)
		var seg2: MeshInstance3D = _make_mesh_inst(_box_mesh, arc_mat)
		_orient_segment_3d(seg2, p_mid, p_tip)
		seg2.scale = Vector3(0.055 * size_mult, 0.055 * size_mult, p_mid.distance_to(p_tip))
		root.add_child(seg2)

	_transient_fx.append({
		"node": root,
		"kind": "spark",
		"mesh": null,
		"core_mesh": core_mi,
		"mat": arc_mat,
		"core_mat": core_mat,
		"base_scale": size_mult,
		"elapsed": 0.0,
		"duration": 0.18
	})

func _spawn_spark_burst(ctx: Dictionary, pos2d: Vector2, y_3d: float, col: Color, size_mult: float) -> void:
	var sub_vp: Node = ctx["sub_vp"]
	var root := Node3D.new()
	root.position = _to_3d_y(pos2d, ctx, y_3d)
	sub_vp.add_child(root)

	var flare_mat: StandardMaterial3D = _make_add_mat(col, 7.2, 0.95, _tex_flare, true)
	var flare_mi: MeshInstance3D = _make_mesh_inst(_quad_mesh, flare_mat)
	flare_mi.scale = Vector3.ONE * (1.25 * size_mult)
	root.add_child(flare_mi)

	var core_mat: StandardMaterial3D = _make_add_mat(Color.WHITE, 9.0, 0.9)
	var core_mi: MeshInstance3D = _make_mesh_inst(_sphere_mesh, core_mat)
	core_mi.scale = Vector3.ONE * (0.45 * size_mult)
	root.add_child(core_mi)

	_transient_fx.append({
		"node": root,
		"kind": "spark",
		"mesh": flare_mi,
		"core_mesh": core_mi,
		"mat": flare_mat,
		"core_mat": core_mat,
		"base_scale": size_mult,
		"elapsed": 0.0,
		"duration": 0.20
	})

func _spawn_shock_ring(ctx: Dictionary, pos2d: Vector2, y_3d: float, radius_px: float, col: Color, dur: float) -> void:
	var sub_vp: Node = ctx["sub_vp"]
	var sf: float = float(ctx.get("sf", 0.02))
	var cz: float = float(ctx.get("cz", 1.41421356))
	var target_r: float = maxf(0.9, radius_px * sf)

	var root := Node3D.new()
	root.position = _to_3d_y(pos2d, ctx, y_3d)
	sub_vp.add_child(root)

	var ring_mat: StandardMaterial3D = _make_add_mat(col, 5.2, 0.88)
	var ring_mi: MeshInstance3D = _make_mesh_inst(_ring_mesh, ring_mat)
	ring_mi.scale = Vector3(0.25, 0.45, 0.25 * cz)
	root.add_child(ring_mi)

	_transient_fx.append({
		"node": root,
		"kind": "ring",
		"mesh": ring_mi,
		"mat": ring_mat,
		"target_r": target_r,
		"cz": cz,
		"elapsed": 0.0,
		"duration": dur
	})

func _process(delta: float) -> void:
	# Actualizar proyectiles 3D activos (ranged / boomerang)
	for i in range(_active_projectiles.size() - 1, -1, -1):
		var p: Dictionary = _active_projectiles[i]
		var p_node: Node3D = p.get("node") as Node3D
		if not is_instance_valid(p_node):
			_active_projectiles.remove_at(i)
			continue
		var ctx: Dictionary = p.get("ctx", {}) as Dictionary
		var kind: String = str(p.get("kind", "ranged"))

		if kind == "ranged":
			var step: float = float(p.get("speed", 1200.0)) * delta
			var ang: float = float(p.get("angle", 0.0))
			var next_pos: Vector2 = (p.get("pos2d", Vector2.ZERO) as Vector2) + Vector2(cos(ang), sin(ang)) * step
			var y_r: float = float(p.get("y3d", 1.0))
			p["pos2d"] = next_pos
			p["traveled"] = float(p.get("traveled", 0.0)) + step
			p_node.position = _to_3d_y(next_pos, ctx, y_r)

			var tcd_r: float = float(p.get("trail_cd", 0.0)) - delta
			if tcd_r <= 0.0:
				var fin_r: bool = bool(p.get("is_finisher", false))
				p["trail_cd"] = 0.016
				_spawn_trail_slice(ctx, next_pos, y_r, ang, p.get("col", Color.CYAN) as Color, 1.25 if fin_r else 0.75, 0.32 if fin_r else 0.16, 0.16 if fin_r else 0.12)
			else:
				p["trail_cd"] = tcd_r

			if float(p["traveled"]) >= float(p.get("range", 600.0)):
				p_node.queue_free()
				_active_projectiles.remove_at(i)

		elif kind == "boomerang":
			p["life"] = float(p.get("life", 0.0)) + delta
			var spin_node: Node3D = p.get("spin_node") as Node3D
			var counter_node: Node3D = p.get("counter_node") as Node3D
			var phase: String = str(p.get("phase", "out"))
			if is_instance_valid(spin_node):
				spin_node.rotate_y(delta * (24.0 if phase == "out" else -30.0))
			if is_instance_valid(counter_node):
				counter_node.rotate_y(delta * (-34.0 if phase == "out" else 40.0))

			var b_pos: Vector2 = p.get("pos2d", Vector2.ZERO) as Vector2
			var b_y: float = float(p.get("y3d", 1.0))
			var b_col: Color = p.get("col", Color("#ffd166")) as Color
			var is_fin_b: bool = bool(p.get("is_finisher", false))

			if is_fin_b:
				var scd: float = float(p.get("spark_cd", 0.0)) - delta
				if scd <= 0.0:
					p["spark_cd"] = 0.075
					var off := Vector2(randf_range(-24.0, 24.0), randf_range(-24.0, 24.0))
					_spawn_spark_burst(ctx, b_pos + off, b_y, b_col.lerp(Color.WHITE, 0.3), 0.55)
				else:
					p["spark_cd"] = scd

			if phase == "out":
				var step_out: float = float(p.get("out_speed", 980.0)) * delta
				var ang_out: float = float(p.get("angle", 0.0))
				b_pos += Vector2(cos(ang_out), sin(ang_out)) * step_out
				p["pos2d"] = b_pos
				p["traveled"] = float(p.get("traveled", 0.0)) + step_out
				p_node.position = _to_3d_y(b_pos, ctx, b_y)

				var tcd_o: float = float(p.get("trail_cd", 0.0)) - delta
				if tcd_o <= 0.0:
					var fin_b: bool = bool(p.get("is_finisher", false))
					p["trail_cd"] = 0.02
					_spawn_trail_slice(ctx, b_pos, b_y, ang_out, b_col, 1.35 if fin_b else 0.9, 0.68 if fin_b else 0.42, 0.22 if fin_b else 0.18)
				else:
					p["trail_cd"] = tcd_o

				if float(p["traveled"]) >= float(p.get("range", 540.0)):
					p["phase"] = "return"
					_spawn_shock_ring(ctx, b_pos, b_y, 75.0, b_col, 0.18)
			else:
				var owner_node: Node2D = _find_player_node(str(p.get("sender_id", "")))
				var target2d: Vector2 = owner_node.global_position if is_instance_valid(owner_node) else (p.get("origin2d", b_pos) as Vector2)
				var target_y: float = _get_entity_3d_y(owner_node, b_y)
				b_y = lerpf(b_y, target_y, clampf(delta * 10.0, 0.0, 1.0))
				p["y3d"] = b_y

				var to_owner: Vector2 = target2d - b_pos
				var dist: float = to_owner.length()
				var step_ret: float = float(p.get("ret_speed", 1180.0)) * delta
				if dist <= maxf(55.0, step_ret + 18.0) or float(p["life"]) >= 5.0:
					p_node.queue_free()
					_active_projectiles.remove_at(i)
					continue

				# Regreso en línea directa hacia la nave para coincidir 100% con el hitbox del servidor
				var move_dir: Vector2 = to_owner / dist
				var ret_ang: float = move_dir.angle()
				b_pos += move_dir * step_ret
				p["pos2d"] = b_pos
				p_node.position = _to_3d_y(b_pos, ctx, b_y)

				var tcd_ret: float = float(p.get("trail_cd", 0.0)) - delta
				if tcd_ret <= 0.0:
					var fin_ret: bool = bool(p.get("is_finisher", false))
					p["trail_cd"] = 0.018
					_spawn_trail_slice(ctx, b_pos, b_y, ret_ang, b_col.lerp(Color.WHITE, 0.25), 1.35 if fin_ret else 0.95, 0.68 if fin_ret else 0.46, 0.22 if fin_ret else 0.20)
				else:
					p["trail_cd"] = tcd_ret

	# Actualizar efectos transitorios (slash / chispas / estelas / rayos / anillos)
	for j in range(_transient_fx.size() - 1, -1, -1):
		var fx: Dictionary = _transient_fx[j]
		var fnode: Node3D = fx.get("node") as Node3D
		if not is_instance_valid(fnode):
			_transient_fx.remove_at(j)
			continue
		var elapsed: float = float(fx.get("elapsed", 0.0)) + delta
		var dur: float = maxf(0.05, float(fx.get("duration", 0.18)))
		fx["elapsed"] = elapsed
		var t: float = clampf(elapsed / dur, 0.0, 1.0)
		var fkind: String = str(fx.get("kind", ""))

		if fkind == "melee":
			var pivot_n: Node3D = fx.get("pivot") as Node3D
			var fin_p: Node3D = fx.get("fin_pivot") as Node3D
			var m_outer: StandardMaterial3D = fx.get("mat") as StandardMaterial3D
			var m_core: StandardMaterial3D = fx.get("core_mat") as StandardMaterial3D
			var m_fin: StandardMaterial3D = fx.get("fin_mat") as StandardMaterial3D
			if is_instance_valid(pivot_n):
				pivot_n.rotation.y = lerpf(float(fx.get("start_rot", 0.0)), float(fx.get("end_rot", 0.0)), t)
				var m_sc: float = lerpf(0.78, 1.10, sin(t * PI * 0.5))
				pivot_n.scale = Vector3(m_sc, 1.0, m_sc)
			if is_instance_valid(fin_p):
				fin_p.rotation.y = lerpf(float(fx.get("end_rot", 0.0)), float(fx.get("start_rot", 0.0)), t)
				var f_sc: float = lerpf(0.85, 1.15, sin(t * PI * 0.5))
				fin_p.scale = Vector3(f_sc, 1.0, f_sc)
			if is_instance_valid(m_outer): m_outer.albedo_color.a = (1.0 - t) * 0.94
			if is_instance_valid(m_core): m_core.albedo_color.a = (1.0 - t) * 0.96
			if is_instance_valid(m_fin): m_fin.albedo_color.a = (1.0 - t) * 0.90

		elif fkind == "spark":
			var sp_mi: MeshInstance3D = fx.get("mesh") as MeshInstance3D
			var sp_core: MeshInstance3D = fx.get("core_mesh") as MeshInstance3D
			var sp_mat: StandardMaterial3D = fx.get("mat") as StandardMaterial3D
			var sp_cmat: StandardMaterial3D = fx.get("core_mat") as StandardMaterial3D
			var bs: float = float(fx.get("base_scale", 1.0))
			if is_instance_valid(sp_mi):
				sp_mi.scale = Vector3.ONE * lerpf(0.85 * bs, 2.2 * bs, t)
			if is_instance_valid(sp_core):
				sp_core.scale = Vector3.ONE * lerpf(0.45 * bs, 1.15 * bs, t)
			if is_instance_valid(sp_mat): sp_mat.albedo_color.a = (1.0 - t) * 0.95
			if is_instance_valid(sp_cmat): sp_cmat.albedo_color.a = (1.0 - t) * 0.9

		elif fkind == "trail":
			var tr_mi: MeshInstance3D = fx.get("mesh") as MeshInstance3D
			var tr_mat: StandardMaterial3D = fx.get("mat") as StandardMaterial3D
			var s_base: Vector3 = fx.get("start_scale", Vector3.ONE) as Vector3
			if is_instance_valid(tr_mi):
				tr_mi.scale = Vector3(s_base.x, s_base.y, s_base.z * (1.0 - t * 0.75))
			if is_instance_valid(tr_mat):
				tr_mat.albedo_color.a = (1.0 - t) * 0.65

		elif fkind == "ring":
			var r_mi: MeshInstance3D = fx.get("mesh") as MeshInstance3D
			var r_mat: StandardMaterial3D = fx.get("mat") as StandardMaterial3D
			var target_rad: float = float(fx.get("target_r", 2.0))
			var cz_val: float = float(fx.get("cz", 1.41421356))
			if is_instance_valid(r_mi):
				var r_now: float = lerpf(0.25, target_rad, t)
				r_mi.scale = Vector3(r_now, 0.45, r_now * cz_val)
			if is_instance_valid(r_mat):
				r_mat.albedo_color.a = (1.0 - t) * 0.85

		elif fkind == "tesla":
			var draw_dur: float = maxf(0.03, float(fx.get("draw_dur", 0.08)))
			var draw_p: float = clampf(elapsed / draw_dur, 0.0, 1.0)
			var segs_arr: Variant = fx.get("segs", [])
			if typeof(segs_arr) == TYPE_ARRAY:
				for s_entry in segs_arr as Array:
					if typeof(s_entry) != TYPE_DICTIONARY:
						continue
					var sd: Dictionary = s_entry as Dictionary
					var sn: MeshInstance3D = sd.get("node") as MeshInstance3D
					if is_instance_valid(sn):
						var th: float = float(sd.get("th", 0.0))
						var vis_now: bool = draw_p >= th
						sn.visible = vis_now
						if vis_now:
							var b_sc: Vector3 = sd.get("scale", Vector3.ONE) as Vector3
							var pulse: float = 0.84 + 0.32 * absf(sin(elapsed * 95.0 + th * 18.0))
							sn.scale = Vector3(b_sc.x * pulse, b_sc.y * pulse, b_sc.z)
			var imp_arr: Variant = fx.get("impacts", [])
			if typeof(imp_arr) == TYPE_ARRAY:
				var fx_ctx: Dictionary = fx.get("ctx", {}) as Dictionary
				var fx_col: Color = fx.get("col", Color.CYAN) as Color
				var fx_fin: bool = bool(fx.get("is_finisher", false))
				for imp_v in imp_arr as Array:
					if typeof(imp_v) != TYPE_DICTIONARY:
						continue
					var imp: Dictionary = imp_v as Dictionary
					if not bool(imp.get("triggered", false)) and draw_p >= float(imp.get("th", 1.0)):
						imp["triggered"] = true
						var ipos: Vector2 = imp.get("pos2d", Vector2.ZERO) as Vector2
						var iy: float = float(imp.get("y3d", 1.0))
						_spawn_electric_burst_3d(fx_ctx, ipos, iy, fx_col, 1.45 if fx_fin else 1.0)
						_spawn_shock_ring(fx_ctx, ipos, iy, 68.0 if fx_fin else 44.0, fx_col, 0.16)
			var t_m1: StandardMaterial3D = fx.get("mat") as StandardMaterial3D
			var t_m2: StandardMaterial3D = fx.get("core_mat") as StandardMaterial3D
			var flicker: float = 0.72 + 0.28 * sin(elapsed * 95.0)
			var fade_t: float = clampf((elapsed - draw_dur * 0.65) / maxf(0.05, dur - draw_dur * 0.65), 0.0, 1.0)
			if is_instance_valid(t_m1): t_m1.albedo_color.a = (1.0 - fade_t) * 0.96 * flicker
			if is_instance_valid(t_m2): t_m2.albedo_color.a = (1.0 - fade_t) * 0.98

		if t >= 1.0:
			fnode.queue_free()
			_transient_fx.remove_at(j)

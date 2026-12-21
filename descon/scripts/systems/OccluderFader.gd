extends Node
class_name OccluderFader
# OccluderFader.gd (v950.0) - Oclusión compatible basada en 90ca0a6
# Integra duplicación segura de materiales base y dither shader en overlay.
# Incorpora lectura de materiales embebidos nativos del GLB y fallback de transparencia nativa.

const DITHER_SHADER := preload("res://Mapas/shaders/occluder_dither.gdshader")
const OCCLUDER_TYPES := ["wall", "decor", "tower", "pillar", "altar", "vault", "chest", "custom"]

# Config
@export var faded_alpha: float = 0.20 # transparencia del albedo del material base (0.20)
@export var dither_fade_target: float = 0.20 # target de dither overlay (0.20)
@export var fade_duration: float = 0.22
@export var check_interval: float = 0.045
@export var occlusion_extra_radius: float = 0.35 # v531.1: Más fino (era 0.9) — solo desvanece cuando la cámara realmente lo tapa
@export var min_proj_dist: float = 1.2 # v531.1: Un poco más de margen cerca de cámara para evitar pop temprano
@export var use_dither: bool = false # Desactivado: dither en overlay produce artefactos oscuros y pases redundantes
@export var debug_log: bool = false
@export var occlusion_end_margin: float = 0.15 # v531.1: Margen fino antes del target (era 0.5) — más preciso

var _occluders: Array[Node3D] = []
var _cache: Dictionary = {} # Node3D -> { meshes: Array[MeshInstance3D], mats: Array[Material], orig_alphas: Array[float], dither_mats: Array[ShaderMaterial], tween: Tween }
var _faded_state: Dictionary = {} # Node3D -> bool
var _time_accum: float = 0.0
var _map_ref: Node = null

func _ready() -> void:
	_map_ref = get_parent()
	if _map_ref == null:
		_map_ref = get_tree().get_first_node_in_group("map")

func is_occluder_type(t: String) -> bool:
	return t.to_lower() in OCCLUDER_TYPES

# REGISTRO
func register_occluder(node: Node3D, force: bool = false) -> void:
	if not is_instance_valid(node):
		return
	if node in _occluders and not force:
		return
	if node.is_class("Terrain3D") or "Terrain3D" in node.name:
		return
	if node is Camera3D or node is Light3D:
		return
	if node.get_class() == "WorldEnvironment":
		return
		

	var meshes := _collect_meshes(node)
	if meshes.is_empty():
		return
		
	_occluders.append(node)
	_faded_state[node] = false
	_setup_materials_for(node, meshes)
	if debug_log:
		print("[OccluderFader] Registrado: ", node.name, " meshes=", meshes.size())

func unregister_occluder(node: Node3D) -> void:
	_cleanup_materials(node)
	if node in _occluders:
		_occluders.erase(node)
	if node in _faded_state:
		_faded_state.erase(node)

func update_occlusion(camera_pos: Vector3, target_pos: Vector3, delta: float) -> void:
	if _occluders.is_empty():
		return
	_time_accum += delta
	if _time_accum < check_interval:
		return
	_time_accum = 0.0
	
	if camera_pos.distance_squared_to(target_pos) < 0.01:
		return
	var dir := (target_pos - camera_pos).normalized()
	var max_dist := camera_pos.distance_to(target_pos)
	if max_dist < 0.1:
		return

	var right_vec := dir.cross(Vector3.UP)
	if right_vec.length_squared() < 0.001:
		right_vec = Vector3.RIGHT
	else:
		right_vec = right_vec.normalized()
	var seg_dist := maxf(0.1, max_dist - 0.25)
	var end_center := camera_pos + dir * seg_dist
	var end_left := end_center - right_vec * 0.75
	var end_right := end_center + right_vec * 0.75

	var to_fade: Dictionary = {}
	for occ in _occluders:
		if not is_instance_valid(occ):
			continue
		var occ_data: Dictionary = _cache.get(occ, {})
		var occ_aabb: AABB = occ_data.get("aabb", AABB())
		if occ_aabb.size.length_squared() > 0.01:
			# Broadphase rápida en mundo; para use_aabb_occlusion mantenemos tope de distancia 60m
			if occ.has_meta("use_aabb_occlusion") and occ.global_position.distance_squared_to(camera_pos) > 3600.0:
				continue
			var tight_aabb := occ_aabb.grow(0.30)
			if not (tight_aabb.has_point(camera_pos) or tight_aabb.intersects_segment(camera_pos, end_center) or tight_aabb.intersects_segment(camera_pos, end_left) or tight_aabb.intersects_segment(camera_pos, end_right)):
				continue
			if occ.has_meta("use_aabb_occlusion"):
				to_fade[occ] = true
				continue
			var mesh_boxes: Array = occ_data.get("mesh_boxes", [])
			if not mesh_boxes.is_empty():
				var hit_obb := false
				for mb in mesh_boxes:
					var mi: MeshInstance3D = mb["mi"]
					if not is_instance_valid(mi) or not mi.is_inside_tree():
						continue
					var inv: Transform3D = mi.global_transform.affine_inverse()
					var gs: Vector3 = mi.global_transform.basis.get_scale()
					var margin := Vector3(
						0.22 / maxf(0.01, absf(gs.x)),
						0.15 / maxf(0.01, absf(gs.y)),
						0.22 / maxf(0.01, absf(gs.z))
					)
					var box: AABB = (mb["local_aabb"] as AABB)
					box = AABB(box.position - margin, box.size + margin * 2.0)
					var l_cam: Vector3 = inv * camera_pos
					if box.has_point(l_cam) or box.intersects_segment(l_cam, inv * end_center) or box.intersects_segment(l_cam, inv * end_left) or box.intersects_segment(l_cam, inv * end_right):
						hit_obb = true
						break
				if hit_obb:
					to_fade[occ] = true
				continue
			to_fade[occ] = true
			continue

		# Fallback por esfera solo si el nodo no tenía mesh AABB válido
		var to_occ: Vector3 = occ.global_position - camera_pos
		var proj: float = to_occ.dot(dir)
		if proj < min_proj_dist or proj > max_dist - occlusion_end_margin:
			continue
		var closest: Vector3 = camera_pos + dir * proj
		var radius: float = occ_data.get("radius", 1.5) + occlusion_extra_radius
		if occ.global_position.distance_to(closest) > radius:
			continue
		var ray_y_at_proj: float = lerpf(camera_pos.y, target_pos.y, proj / max_dist)
		var occ_top_y: float = occ_data.get("top_y", occ.global_position.y + 1.0)
		if occ_top_y < ray_y_at_proj - 0.6:
			continue
		to_fade[occ] = true

	for occ in _occluders:
		if not is_instance_valid(occ):
			continue
		var should_fade: bool = to_fade.has(occ)
		var is_faded: bool = _faded_state.get(occ, false)
		if should_fade != is_faded:
			_set_faded(occ, should_fade)

# ---- INTERNOS ----

func _setup_materials_for(node: Node3D, meshes: Array[MeshInstance3D]) -> void:
	var mats: Array = []
	var mat_owners: Array = []
	var orig_alphas: Array[float] = []
	var dither_mats: Array[ShaderMaterial] = []
	
	for mi in meshes:
		if mi.has_meta("_occluder_prepared") and mi.has_meta("_prep_mats"):
			var prev_mats: Array = mi.get_meta("_prep_mats")
			var prev_alphas: Array = mi.get_meta("_prep_alphas")
			var dm = mi.get_meta("_dither_mat") if mi.has_meta("_dither_mat") else null
			for idx_m in range(prev_mats.size()):
				mats.append(prev_mats[idx_m])
				mat_owners.append(mi)
				orig_alphas.append(float(prev_alphas[idx_m]) if idx_m < prev_alphas.size() else 1.0)
				dither_mats.append(dm if idx_m == 0 else null)
			continue

		var surf_count: int = mi.mesh.get_surface_count() if mi.mesh != null else 1
		if surf_count <= 0:
			surf_count = 1
		var use_global_override: bool = (mi.material_override != null)
		var mi_prep_mats: Array = []
		var mi_prep_alphas: Array = []

		for s in range(surf_count):
			var cur_mat: Material = mi.material_override if use_global_override else mi.get_active_material(s)
			if cur_mat == null and mi.mesh != null and s < mi.mesh.get_surface_count():
				cur_mat = mi.mesh.surface_get_material(s)

			var work_mat: Material = null
			var orig_a: float = 1.0
			if cur_mat is BaseMaterial3D:
				var bm: BaseMaterial3D = cur_mat.duplicate() as BaseMaterial3D
				orig_a = bm.albedo_color.a
				bm.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
				bm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_OPAQUE_ONLY
				bm.albedo_color.a = orig_a
				if use_global_override:
					mi.material_override = bm
				else:
					mi.set_surface_override_material(s, bm)
				work_mat = bm
			elif cur_mat is ShaderMaterial:
				var shm: ShaderMaterial = (cur_mat as ShaderMaterial).duplicate() as ShaderMaterial
				if use_global_override:
					mi.material_override = shm
				else:
					mi.set_surface_override_material(s, shm)
				work_mat = shm
				orig_a = 1.0
			elif cur_mat != null:
				work_mat = cur_mat

			mats.append(work_mat)
			mat_owners.append(mi)
			orig_alphas.append(orig_a)
			mi_prep_mats.append(work_mat)
			mi_prep_alphas.append(orig_a)
			dither_mats.append(null)
			if use_global_override:
				break

		mi.set_meta("_occluder_prepared", true)
		mi.set_meta("_prep_mats", mi_prep_mats)
		mi.set_meta("_prep_alphas", mi_prep_alphas)
		if use_dither:
			var dmat: ShaderMaterial = ShaderMaterial.new()
			dmat.shader = DITHER_SHADER
			dmat.set_shader_parameter("dither_fade", 1.0)
			mi.material_overlay = dmat
			mi.set_meta("_dither_mat", dmat)
			if dither_mats.size() > 0:
				dither_mats[dither_mats.size() - mi_prep_mats.size()] = dmat
		else:
			mi.set_meta("_dither_mat", null)

	var est_aabb := _calculate_aabb(node)
	var est_rad = _estimate_radius(node)
	var est_top = _estimate_top_y(node)
	var mesh_boxes: Array = []
	for mi in meshes:
		if is_instance_valid(mi):
			var la: AABB = mi.get_aabb()
			if la.size.length_squared() > 0.0001:
				mesh_boxes.append({"mi": mi, "local_aabb": la})
	_cache[node] = { "meshes": meshes, "mesh_boxes": mesh_boxes, "mat_owners": mat_owners, "mats": mats, "orig_alphas": orig_alphas, "dither_mats": dither_mats, "tween": null, "radius": est_rad, "top_y": est_top, "aabb": est_aabb }

func _cleanup_materials(node: Node3D) -> void:
	var data = _cache.get(node, null)
	if data == null:
		return
	var active_tw: Tween = data.get("tween", null)
	if is_instance_valid(active_tw) and active_tw.is_running():
		active_tw.kill()
	var meshes: Array = data.get("meshes", [])
	for mi in meshes:
		if is_instance_valid(mi):
			if mi.material_overlay is ShaderMaterial and (mi.material_overlay as ShaderMaterial).shader == DITHER_SHADER:
				mi.material_overlay = null
			if mi.has_meta("_occluder_prepared"):
				mi.remove_meta("_occluder_prepared")
			if mi.has_meta("_orig_alpha"):
				mi.remove_meta("_orig_alpha")
			if mi.has_meta("_dither_mat"):
				mi.remove_meta("_dither_mat")
			if mi.has_meta("_prep_mats"):
				mi.remove_meta("_prep_mats")
			if mi.has_meta("_prep_alphas"):
				mi.remove_meta("_prep_alphas")
			mi.transparency = 0.0
			mi.material_override = null
			if mi.mesh != null:
				for s in range(mi.mesh.get_surface_count()):
					mi.set_surface_override_material(s, null)
	_cache.erase(node)

func _set_faded(node: Node3D, faded: bool) -> void:
	if not is_instance_valid(node):
		return
	_faded_state[node] = faded
	var data = _cache.get(node, null)
	if data == null:
		var meshes2 := _collect_meshes(node)
		if meshes2.is_empty():
			return
		_setup_materials_for(node, meshes2)
		data = _cache[node]
		
	var meshes: Array = data.get("meshes", [])
	var mat_owners: Array = data.get("mat_owners", meshes)
	var mats: Array = data.get("mats", [])
	var orig_alphas: Array = data.get("orig_alphas", [])
	var dither_mats: Array = data.get("dither_mats", [])
	
	# Matar tween anterior en curso para evitar conflictos
	var active_tw: Tween = data.get("tween", null)
	if is_instance_valid(active_tw) and active_tw.is_running():
		active_tw.kill()

	var effective_fade_alpha: float = float(node.get_meta("custom_faded_alpha")) if node.has_meta("custom_faded_alpha") else faded_alpha
	var effective_dither: float = dither_fade_target

	var target_a: float = effective_fade_alpha if faded else 1.0
	var target_dither: float = effective_dither if faded else 1.0
	
	# Si pasa a estado desvanecido, usar transparencia alfa sin escribir en el depth buffer
	# para no ocultar materiales transparentes detrás del oclusor (esferas/escudos/VFX/partículas).
	if faded:
		for m in mats:
			if is_instance_valid(m) and m is BaseMaterial3D:
				m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED

	var tw := create_tween()
	tw.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	data["tween"] = tw
	var has_tweeners: bool = false

	for i in range(mats.size()):
		var mi = mat_owners[i] if i < mat_owners.size() else null
		if not is_instance_valid(mi):
			continue
		var m = mats[i]
		var orig_a: float = orig_alphas[i] if i < orig_alphas.size() else 1.0
		var final_a := orig_a * target_a
		
		var param_found: bool = false
		if is_instance_valid(m) and m is BaseMaterial3D:
			tw.parallel().tween_property(m, "albedo_color:a", final_a, fade_duration)
			has_tweeners = true
			param_found = true
		elif is_instance_valid(m) and m is ShaderMaterial:
			var sm := m as ShaderMaterial
			for param in ["alpha", "fade", "opacity", "albedo_alpha", "transparency"]:
				if sm.get_shader_parameter(param) != null:
					tw.parallel().tween_property(sm, "shader_parameter/" + param, final_a, fade_duration)
					has_tweeners = true
					param_found = true
					break
		if not param_found:
			# Fallback: Usar la transparencia nativa del MeshInstance3D si no pudimos duplicar el material o no tiene shader param
			tw.parallel().tween_property(mi, "transparency", (1.0 - target_a), fade_duration)
			has_tweeners = true

		if i < dither_mats.size():
			var dm = dither_mats[i]
			if is_instance_valid(dm):
				tw.parallel().tween_property(dm, "shader_parameter/dither_fade", target_dither, fade_duration)
				has_tweeners = true

	if not has_tweeners:
		tw.kill()
		data["tween"] = null
		return

	# Al retornar al estado opaco (no ocluido), restaurar completamente a opaco al finalizar el tween
	if not faded:
		var self_ref: WeakRef = weakref(self)
		var node_ref: WeakRef = weakref(node)
		tw.finished.connect(func():
			var me = self_ref.get_ref()
			var nd = node_ref.get_ref()
			if not is_instance_valid(me) or not is_instance_valid(nd):
				return
			if not me._faded_state.get(nd, false):
				for idx in range(mats.size()):
					var m_done = mats[idx]
					var orig_a_val: float = orig_alphas[idx] if idx < orig_alphas.size() else 1.0
					if is_instance_valid(m_done) and m_done is BaseMaterial3D:
						m_done.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
						m_done.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_OPAQUE_ONLY
						m_done.albedo_color.a = orig_a_val
				for mesh_inst in meshes:
					if is_instance_valid(mesh_inst):
						mesh_inst.transparency = 0.0
		)

func _collect_meshes(root: Node3D) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	var stack: Array[Node] = [root]
	while stack.size() > 0:
		var n = stack.pop_back()
		if n is MeshInstance3D:
			if n.visible:
				out.append(n as MeshInstance3D)
		for c in n.get_children():
			if c is Node3D:
				stack.append(c)
	return out

func _estimate_radius(node: Node3D) -> float:
	var aabb := _calculate_aabb(node)
	if aabb.size.length_squared() > 0.01:
		# v531.1: Radio más fino (era 0.55) — solo desvanece cuando la cámara realmente lo tapa
		var rad = max(aabb.size.x, aabb.size.z) * 0.38 + aabb.size.y * 0.12
		return clampf(rad, 0.8, 10.0)
	return 1.0

func _estimate_top_y(node: Node3D) -> float:
	var aabb := _calculate_aabb(node)
	if aabb.size.length_squared() > 0.01:
		return aabb.position.y + aabb.size.y
	return node.global_position.y + 1.0

func _calculate_aabb(node: Node3D) -> AABB:
	var total := AABB()
	var first := true
	var meshes := _collect_meshes(node)
	if meshes.is_empty():
		return total
	for mi in meshes:
		if not is_instance_valid(mi) or not mi.is_inside_tree():
			continue
		var local_aabb: AABB = mi.get_aabb()
		var world_aabb := mi.global_transform * local_aabb
		if first:
			total = world_aabb
			first = false
		else:
			total = total.merge(world_aabb)
	return total

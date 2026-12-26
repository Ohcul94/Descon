class_name EntityMeshUtils
extends RefCounted

# ============================================================
# Utilidades puras de limpieza, materiales, normales, centrado
# AABB y búsqueda de anclas/animaciones sobre modelos 3D GLB.
# Extraído de Entity.gd.
# ============================================================

static func clean_internal_lights(node: Node) -> void:
	if not is_instance_valid(node):
		return
	if node is Light3D or node is CollisionObject3D or node is CollisionShape3D or node is AudioStreamPlayer3D or node is Camera3D:
		node.queue_free()
		return
	for child in node.get_children():
		clean_internal_lights(child)


static func make_materials_unshaded(node: Node, is_shield_check: Callable) -> void:
	if not is_instance_valid(node):
		return
	if node is GeometryInstance3D:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	if node is MeshInstance3D:
		var is_shield: bool = (node.name == "EnergyShield") or (is_shield_check.is_valid() and bool(is_shield_check.call(node)))
		if not is_shield:
			if node.material_override:
				if node.material_override is BaseMaterial3D:
					if node.material_override.shading_mode != BaseMaterial3D.SHADING_MODE_UNSHADED:
						node.material_override = node.material_override.duplicate()
						node.material_override.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
						node.material_override.cull_mode = BaseMaterial3D.CULL_BACK
			elif node.mesh:
				for i in range(node.mesh.get_surface_count()):
					var mat = node.mesh.surface_get_material(i)
					if mat and mat is BaseMaterial3D:
						if mat.shading_mode != BaseMaterial3D.SHADING_MODE_UNSHADED:
							mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
							mat.cull_mode = BaseMaterial3D.CULL_BACK
					elif mat == null:
						var def_mat = StandardMaterial3D.new()
						def_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
						def_mat.cull_mode = BaseMaterial3D.CULL_BACK
						node.mesh.surface_set_material(i, def_mat)
	for child in node.get_children():
		make_materials_unshaded(child, is_shield_check)


static func ensure_mesh_normals(node: Node) -> void:
	if not is_instance_valid(node):
		return
	if node is GeometryInstance3D:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	if node is MeshInstance3D:
		var mesh = node.mesh
		if mesh and mesh is ArrayMesh:
			var needs_regen = false
			for s in range(mesh.get_surface_count()):
				var fmt = mesh.surface_get_format(s)
				if (fmt & Mesh.ARRAY_FORMAT_NORMAL) == 0:
					needs_regen = true
					break
			if needs_regen:
				var new_mesh = ArrayMesh.new()
				for s in range(mesh.get_surface_count()):
					var st = SurfaceTool.new()
					st.create_from(mesh, s)
					st.generate_normals()
					st.commit(new_mesh)
					var mat = node.get_active_material(s)
					if mat == null:
						mat = StandardMaterial3D.new()
						mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
					new_mesh.surface_set_material(s, mat)
				node.mesh = new_mesh
	for child in node.get_children():
		ensure_mesh_normals(child)


static func setup_sphere_materials_recursive(node: Node, color_name: String) -> void:
	if not is_instance_valid(node):
		return
	if node is GeometryInstance3D:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	if node is MeshInstance3D:
		var mat = node.material_override
		if not mat:
			mat = node.get_active_material(0)
		if mat and mat is BaseMaterial3D:
			mat = mat.duplicate()
		else:
			mat = StandardMaterial3D.new()
		node.material_override = mat

		var emit_color = Color.WHITE
		match color_name.to_lower():
			"roja": emit_color = Color(1.0, 0.2, 0.2)
			"azul": emit_color = Color(0.2, 0.5, 1.0)
			"verde": emit_color = Color(0.2, 1.0, 0.2)
			"amarilla": emit_color = Color(1.0, 0.9, 0.2)

		mat.albedo_color = emit_color
		mat.metallic = 0.8
		mat.roughness = 0.2
		mat.emission_enabled = false
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	for child in node.get_children():
		setup_sphere_materials_recursive(child, color_name)


static func apply_vertical_ground_correction(entity: Node, control_node: Node3D, model: Node3D) -> void:
	if not is_instance_valid(control_node) or not is_instance_valid(model):
		return

	model.position = Vector3.ZERO

	var enemy_cfg = GameConstants.ENEMY_MODELS.get(entity.raw_entity_type, GameConstants.ENEMY_MODELS.get(str(entity.entity_type), {}))
	var can_float = bool(enemy_cfg.get("canFloat", true)) if entity.is_in_group("enemies") else true

	var total_aabb = AABB()
	var has_mesh = false

	for mesh in model.find_children("*", "MeshInstance3D", true):
		if not is_instance_valid(mesh) or not mesh.visible:
			continue
		var raw_aabb = mesh.get_aabb()
		if raw_aabb.size.length_squared() < 0.0001:
			continue
		var rel_xform = Transform3D.IDENTITY
		var curr = mesh
		while is_instance_valid(curr) and curr != control_node:
			rel_xform = curr.transform * rel_xform
			curr = curr.get_parent()
		var mesh_in_ctrl = rel_xform * raw_aabb
		if not has_mesh:
			total_aabb = mesh_in_ctrl
			has_mesh = true
		else:
			total_aabb = total_aabb.merge(mesh_in_ctrl)

	if not has_mesh:
		print("[CENTER-WARN] Tipo ", entity.entity_type, " | No se encontraron mallas válidas para centrar.")
		return

	control_node.set_meta("model_aabb_size", total_aabb.size)
	var center = total_aabb.get_center()

	model.position.x = -center.x
	model.position.z = -center.z

	if not can_float:
		model.position.y = -total_aabb.position.y
		print("[CENTER-3D] Tipo ", entity.entity_type, " | center=(", snapped(center.x, 0.01), ",", snapped(center.y, 0.01), ",", snapped(center.z, 0.01), ") | AABB.size=(", snapped(total_aabb.size.x, 0.01), ",", snapped(total_aabb.size.y, 0.01), ",", snapped(total_aabb.size.z, 0.01), ") | model.pos=", snapped(model.position.x, 0.01), ",", snapped(model.position.y, 0.01), ",", snapped(model.position.z, 0.01))
	else:
		model.position.y = -center.y


static func find_anim_deep(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node
	for child in node.get_children():
		var result = find_anim_deep(child)
		if result:
			return result
	return null


static func find_thruster_anchors(root: Node) -> Array:
	var out: Array = []
	collect_thrusters(root, out)
	return out


static func collect_thrusters(n: Node, out: Array) -> void:
	if n is Node3D:
		var nm := String(n.name)
		if (nm == "Thruster" or nm.begins_with("Thruster")) and not "Particles" in nm and not "Sparks" in nm:
			out.append(n)
	for c in n.get_children():
		collect_thrusters(c, out)


static func print_node_tree(node: Node, depth: int = 0) -> void:
	var indent = "  ".repeat(depth)
	print(indent, "- [", node.get_class(), "] ", node.name)
	for child in node.get_children():
		print_node_tree(child, depth + 1)

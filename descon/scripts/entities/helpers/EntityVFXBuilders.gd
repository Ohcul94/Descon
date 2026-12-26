class_name EntityVFXBuilders
extends RefCounted

# ============================================================
# Constructores de VFX 3D/2D pesados de entidad:
# Reflect 3D, Blink (Destello), Marcador de Naufragio y Portal
# de Dimensión Extraña. Extraído de Entity.gd.
# ============================================================

const _WreckageDrawingScript = preload("res://scripts/ui/WreckageDrawing.gd")
const _WreckageLabelTrackerScript = preload("res://scripts/ui/WreckageLabelTracker.gd")
const _IconCache = preload("res://scripts/entities/helpers/EntityIconAndRampCache.gd")
const _VFXHitDemonScene = preload("res://VFX/scenes/hits/VFX_Hit_sphere_demon.tscn")
const _VFXLaserProjectileScene = preload("res://VFX/scenes/projectiles/VFX_Laser_projectile.tscn")
const _VFXLaserHitScene = preload("res://VFX/scenes/hits/VFX_Laser_Hit.tscn")


static func blink_glow_texture() -> GradientTexture2D:
	var grad := Gradient.new()
	grad.set_color(0, Color(1.0, 1.0, 1.0, 1.0))
	grad.add_point(0.4, Color(1.0, 0.75, 0.3, 0.6))
	grad.set_color(grad.get_point_count() - 1, Color(0.8, 0.2, 0.0, 0.0))
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.width = 64
	tex.height = 64
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	return tex


static func blink_vfx_layer(entity: Node2D) -> Node2D:
	var host: Node = null
	var world = entity.get_tree().get_first_node_in_group("world_node") if entity.get_tree() else null
	if is_instance_valid(world) and "entities_node" in world:
		var en = world.get("entities_node")
		if is_instance_valid(en):
			host = en
	if host == null:
		host = entity.get_parent()
	if not is_instance_valid(host):
		return null
	var layer = host.get_node_or_null(^"BlinkVFXLayer")
	if not is_instance_valid(layer):
		layer = Node2D.new()
		layer.name = "BlinkVFXLayer"
		layer.z_index = 5
		host.add_child(layer)
	return layer as Node2D


static func trigger_reflect_visual(entity: Node2D, p_dest: Vector2) -> void:
	var now_ms = Time.get_ticks_msec()
	if now_ms - entity._last_reflect_vfx_ms < 65:
		return
	entity._last_reflect_vfx_ms = now_ms

	var current_map = entity._get_map_node()
	var is_single = entity.get_meta("is_single_world", false)
	var has_3d = is_single and is_instance_valid(current_map) and is_instance_valid(current_map.get("sub_viewport"))

	var dir_to_target = (p_dest - entity.global_position).normalized()
	if dir_to_target.length_squared() < 0.001:
		dir_to_target = Vector2.UP

	if has_3d:
		var sub_vp: SubViewport = current_map.get("sub_viewport")
		var sf: float = current_map.scale_factor if "scale_factor" in current_map else 0.02
		var cz: float = current_map.correction_z if "correction_z" in current_map else 1.41421356

		var y_pos: float = 0.5
		if is_instance_valid(entity.world_root_3d):
			y_pos = maxf(entity.world_root_3d.position.y, 0.3)
		elif is_instance_valid(entity._3d_model):
			y_pos = maxf(entity._3d_model.global_position.y, 0.3)

		var my_pos_3d = Vector3(entity.global_position.x * sf, y_pos, entity.global_position.y * sf * cz)
		var target_pos_3d = Vector3(p_dest.x * sf, y_pos, p_dest.y * sf * cz)

		var to_target = target_pos_3d - my_pos_3d
		to_target.y = 0.0
		var dist = to_target.length()
		var dir3d = to_target.normalized() if dist > 0.05 else Vector3(dir_to_target.x, 0.0, dir_to_target.y * cz).normalized()

		var shield_r = 0.75
		if is_instance_valid(entity._active_shield_vfx):
			shield_r = maxf(absf(entity._active_shield_vfx.global_transform.basis.get_scale().x), 0.5)

		var impact_pos = my_pos_3d + dir3d * shield_r

		if is_instance_valid(entity._active_shield_vfx) and "sphere_size" in entity._active_shield_vfx:
			var tw_shield = entity._active_shield_vfx.create_tween()
			tw_shield.tween_property(entity._active_shield_vfx, "sphere_size", 0.16, 0.06).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
			tw_shield.tween_property(entity._active_shield_vfx, "sphere_size", 0.0, 0.18).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)

		if _VFXHitDemonScene:
			var hit_shield = VFXSystem.get_vfx_from_pool(_VFXHitDemonScene)
			if is_instance_valid(hit_shield):
				sub_vp.add_child(hit_shield)
				hit_shield.position = impact_pos
				hit_shield.scale = Vector3(0.55, 0.55, 0.55)
				if hit_shield is GPUParticles3D:
					hit_shield.emitting = true
				var tw_hs = hit_shield.create_tween()
				tw_hs.tween_interval(0.5)
				tw_hs.tween_callback(func():
					if is_instance_valid(hit_shield):
						VFXSystem.recycle_vfx_to_pool(hit_shield)
				)

		var defl_light = OmniLight3D.new()
		defl_light.light_color = Color(1.0, 0.25, 0.08)
		defl_light.light_energy = 3.8
		defl_light.omni_range = 4.5
		sub_vp.add_child(defl_light)
		defl_light.position = impact_pos
		var tw_dl = defl_light.create_tween()
		tw_dl.tween_property(defl_light, "light_energy", 0.0, 0.12)
		tw_dl.tween_callback(defl_light.queue_free)

		entity._ensure_entity_vfx_static_cache()
		var sparks = CPUParticles3D.new()
		sparks.amount = 14
		sparks.lifetime = 0.25
		sparks.one_shot = true
		sparks.explosiveness = 0.95
		sparks.direction = (dir3d + Vector3(0, 0.2, 0)).normalized()
		sparks.spread = 45.0
		sparks.gravity = Vector3(0, -5.0, 0)
		sparks.initial_velocity_min = 2.0
		sparks.initial_velocity_max = 4.5
		sparks.mesh = entity._reflect_spark_mesh
		sub_vp.add_child(sparks)
		sparks.position = impact_pos
		sparks.emitting = true
		var tw_sp = sparks.create_tween()
		tw_sp.tween_interval(0.3)
		tw_sp.tween_callback(sparks.queue_free)

		if _VFXLaserProjectileScene:
			var reflect_proj = VFXSystem.get_vfx_from_pool(_VFXLaserProjectileScene)
			if is_instance_valid(reflect_proj):
				sub_vp.add_child(reflect_proj)
				reflect_proj.position = impact_pos
				reflect_proj.scale = Vector3(0.65, 0.65, 0.65)

				if impact_pos.distance_squared_to(target_pos_3d) > 0.001:
					reflect_proj.look_at(target_pos_3d, Vector3.UP)

				var p_light = OmniLight3D.new()
				p_light.light_color = Color(1.0, 0.28, 0.08)
				p_light.light_energy = 2.8
				p_light.omni_range = 4.0
				reflect_proj.add_child(p_light)

				var travel_time = clampf(dist / 38.0, 0.10, 0.28)
				var tw_proj = reflect_proj.create_tween()
				tw_proj.tween_property(reflect_proj, "position", target_pos_3d, travel_time).set_trans(Tween.TRANS_LINEAR)

				var on_proj_reach = func():
					if is_instance_valid(sub_vp):
						var hit_scene = _VFXLaserHitScene if _VFXLaserHitScene else _VFXHitDemonScene
						if hit_scene:
							var target_hit = VFXSystem.get_vfx_from_pool(hit_scene)
							if is_instance_valid(target_hit):
								sub_vp.add_child(target_hit)
								target_hit.position = target_pos_3d
								target_hit.scale = Vector3(0.75, 0.75, 0.75)
								if target_hit is GPUParticles3D:
									target_hit.emitting = true
								var tw_th = target_hit.create_tween()
								tw_th.tween_interval(0.55)
								tw_th.tween_callback(func():
									if is_instance_valid(target_hit):
										VFXSystem.recycle_vfx_to_pool(target_hit)
								)

						var targ_light = OmniLight3D.new()
						targ_light.light_color = Color(1.0, 0.35, 0.1)
						targ_light.light_energy = 3.5
						targ_light.omni_range = 5.0
						sub_vp.add_child(targ_light)
						targ_light.position = target_pos_3d
						var tw_tl = targ_light.create_tween()
						tw_tl.tween_property(targ_light, "light_energy", 0.0, 0.14)
						tw_tl.tween_callback(targ_light.queue_free)

					if is_instance_valid(reflect_proj):
						if is_instance_valid(p_light):
							p_light.queue_free()
						VFXSystem.recycle_vfx_to_pool(reflect_proj)

				tw_proj.tween_callback(on_proj_reach)
	else:
		var layer := blink_vfx_layer(entity)
		if layer != null:
			var beam := Line2D.new()
			beam.width = 4.0
			beam.default_color = Color(3.0, 0.5, 0.1, 1.0)
			beam.add_point(entity.global_position)
			beam.add_point(entity.global_position + dir_to_target * 120.0)
			layer.add_child(beam)
			var tw_b = beam.create_tween()
			tw_b.tween_property(beam, "modulate:a", 0.0, 0.15)
			tw_b.tween_callback(beam.queue_free)


static func spawn_blink_vfx(entity: Node2D, at_pos: Vector2, mode: String) -> void:
	var current_map = entity._get_map_node()
	var is_single = entity.get_meta("is_single_world", false)
	var has_3d = is_single and is_instance_valid(current_map) and is_instance_valid(current_map.get("sub_viewport"))
	var is_out := (mode == "out")

	if has_3d:
		var sub_vp = current_map.get("sub_viewport")
		var s_factor: float = current_map.scale_factor if "scale_factor" in current_map else 0.02
		var correction_z: float = current_map.correction_z if "correction_z" in current_map else 1.41421356

		var y_pos: float = 0.5
		if is_instance_valid(entity.world_root_3d):
			y_pos = maxf(entity.world_root_3d.position.y, 0.3)

		var pos_3d = Vector3(at_pos.x * s_factor, y_pos, at_pos.y * s_factor * correction_z)

		var burst_3d = Node3D.new()
		burst_3d.name = "BlinkBurst3D_" + mode
		burst_3d.position = pos_3d
		sub_vp.add_child(burst_3d)

		if is_out:
			var light = OmniLight3D.new()
			light.omni_range = 8.0
			light.light_energy = 3.6
			light.light_color = Color(1.0, 0.72, 0.28)
			burst_3d.add_child(light)
			var tw_l = burst_3d.create_tween()
			tw_l.tween_property(light, "light_energy", 0.0, 0.15)

			var core_sphere = MeshInstance3D.new()
			var sphere_m = SphereMesh.new()
			sphere_m.radius = 0.16
			sphere_m.height = 0.32
			sphere_m.radial_segments = 10
			sphere_m.rings = 5
			core_sphere.mesh = sphere_m
			var c_mat = StandardMaterial3D.new()
			c_mat.shading_mode = StandardMaterial3D.SHADING_MODE_UNSHADED
			c_mat.blend_mode = StandardMaterial3D.BLEND_MODE_ADD
			c_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			c_mat.albedo_color = Color(3.2, 2.5, 1.4, 0.95)
			core_sphere.material_override = c_mat
			burst_3d.add_child(core_sphere)

			var tw_c = burst_3d.create_tween()
			tw_c.tween_property(core_sphere, "scale", Vector3(2.2, 2.2, 2.2), 0.1).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			tw_c.parallel().tween_property(c_mat, "albedo_color:a", 0.0, 0.12)

			var sparks = CPUParticles3D.new()
			sparks.amount = 52
			sparks.lifetime = 0.5
			sparks.one_shot = true
			sparks.explosiveness = 0.97
			sparks.direction = Vector3(0, 1, 0)
			sparks.spread = 180.0
			sparks.gravity = Vector3(0, -9.8, 0)
			sparks.initial_velocity_min = 4.5
			sparks.initial_velocity_max = 10.2
			sparks.damping_min = 3.0
			sparks.damping_max = 5.5

			var spark_mesh = SphereMesh.new()
			spark_mesh.radius = 0.038
			spark_mesh.height = 0.076
			spark_mesh.radial_segments = 6
			spark_mesh.rings = 3
			var s_mat = StandardMaterial3D.new()
			s_mat.shading_mode = StandardMaterial3D.SHADING_MODE_UNSHADED
			s_mat.blend_mode = StandardMaterial3D.BLEND_MODE_ADD
			s_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			s_mat.vertex_color_use_as_albedo = true
			spark_mesh.material = s_mat
			sparks.mesh = spark_mesh

			var spark_ramp = Gradient.new()
			spark_ramp.set_color(0, Color(3.2, 2.8, 1.8, 1.0))
			spark_ramp.add_point(0.2, Color(2.6, 1.6, 0.3, 1.0))
			spark_ramp.add_point(0.55, Color(2.0, 0.7, 0.08, 0.85))
			spark_ramp.add_point(0.85, Color(1.0, 0.2, 0.02, 0.35))
			spark_ramp.set_color(spark_ramp.get_point_count() - 1, Color(0.2, 0.0, 0.0, 0.0))
			sparks.color_ramp = spark_ramp

			burst_3d.add_child(sparks)
			sparks.emitting = true

			var rock_chips = CPUParticles3D.new()
			rock_chips.amount = 18
			rock_chips.lifetime = 0.55
			rock_chips.one_shot = true
			rock_chips.explosiveness = 0.98
			rock_chips.direction = Vector3(0, 1, 0)
			rock_chips.spread = 160.0
			rock_chips.gravity = Vector3(0, -11.5, 0)
			rock_chips.initial_velocity_min = 2.8
			rock_chips.initial_velocity_max = 6.8
			rock_chips.damping_min = 2.0
			rock_chips.damping_max = 4.0
			rock_chips.angular_velocity_min = -18.0
			rock_chips.angular_velocity_max = 18.0

			var chip_mesh = BoxMesh.new()
			chip_mesh.size = Vector3(0.065, 0.065, 0.065)
			var chip_mat = StandardMaterial3D.new()
			chip_mat.shading_mode = StandardMaterial3D.SHADING_MODE_PER_PIXEL
			chip_mat.albedo_color = Color(0.7, 0.42, 0.25, 1.0)
			chip_mat.emission_enabled = true
			chip_mat.emission = Color(1.8, 1.0, 0.3)
			chip_mat.emission_energy_multiplier = 1.0
			chip_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			chip_mat.vertex_color_use_as_albedo = true
			chip_mesh.material = chip_mat
			rock_chips.mesh = chip_mesh

			var chip_ramp = Gradient.new()
			chip_ramp.set_color(0, Color(1.0, 1.0, 1.0, 1.0))
			chip_ramp.add_point(0.6, Color(0.8, 0.5, 0.3, 0.9))
			chip_ramp.set_color(chip_ramp.get_point_count() - 1, Color(0.25, 0.15, 0.1, 0.0))
			rock_chips.color_ramp = chip_ramp

			burst_3d.add_child(rock_chips)
			rock_chips.emitting = true

			var tw_clean = burst_3d.create_tween()
			tw_clean.tween_interval(0.6)
			tw_clean.tween_callback(burst_3d.queue_free)
		else:
			var light = OmniLight3D.new()
			light.omni_range = 5.5
			light.light_energy = 1.6
			light.light_color = Color(1.0, 0.82, 0.45)
			burst_3d.add_child(light)
			var tw_l = burst_3d.create_tween()
			tw_l.tween_property(light, "light_energy", 0.0, 0.22)

			var land_sphere = MeshInstance3D.new()
			var land_mesh = SphereMesh.new()
			land_mesh.radius = 0.12
			land_mesh.height = 0.16
			land_mesh.radial_segments = 10
			land_mesh.rings = 5
			land_sphere.mesh = land_mesh
			land_sphere.position.y = -0.15
			var lm_mat = StandardMaterial3D.new()
			lm_mat.shading_mode = StandardMaterial3D.SHADING_MODE_UNSHADED
			lm_mat.blend_mode = StandardMaterial3D.BLEND_MODE_ADD
			lm_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			lm_mat.albedo_color = Color(2.0, 1.5, 0.8, 0.75)
			land_sphere.material_override = lm_mat
			burst_3d.add_child(land_sphere)

			var tw_ls = burst_3d.create_tween()
			tw_ls.tween_property(land_sphere, "scale", Vector3(1.8, 0.4, 1.8), 0.15).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			tw_ls.parallel().tween_property(lm_mat, "albedo_color:a", 0.0, 0.18)

			var dust = CPUParticles3D.new()
			dust.amount = 18
			dust.lifetime = 0.42
			dust.one_shot = true
			dust.explosiveness = 0.92
			dust.direction = Vector3(1, 0.1, 1)
			dust.spread = 180.0
			dust.gravity = Vector3(0, -1.2, 0)
			dust.initial_velocity_min = 1.2
			dust.initial_velocity_max = 2.4
			dust.damping_min = 4.0
			dust.damping_max = 6.0

			var dust_m = SphereMesh.new()
			dust_m.radius = 0.045
			dust_m.height = 0.09
			dust_m.radial_segments = 6
			dust_m.rings = 3
			var d_mat = StandardMaterial3D.new()
			d_mat.shading_mode = StandardMaterial3D.SHADING_MODE_PER_PIXEL
			d_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			d_mat.vertex_color_use_as_albedo = true
			dust_m.material = d_mat
			dust.mesh = dust_m

			var dust_ramp = Gradient.new()
			dust_ramp.set_color(0, Color(0.85, 0.75, 0.6, 0.5))
			dust_ramp.add_point(0.4, Color(0.75, 0.65, 0.5, 0.35))
			dust_ramp.set_color(dust_ramp.get_point_count() - 1, Color(0.5, 0.4, 0.3, 0.0))
			dust.color_ramp = dust_ramp

			burst_3d.add_child(dust)
			dust.emitting = true

			var settle_sparks = CPUParticles3D.new()
			settle_sparks.amount = 14
			settle_sparks.lifetime = 0.35
			settle_sparks.one_shot = true
			settle_sparks.explosiveness = 0.90
			settle_sparks.direction = Vector3(0, 1, 0)
			settle_sparks.spread = 120.0
			settle_sparks.gravity = Vector3(0, -7.0, 0)
			settle_sparks.initial_velocity_min = 1.4
			settle_sparks.initial_velocity_max = 3.2
			settle_sparks.damping_min = 2.5
			settle_sparks.damping_max = 4.5

			var s_spark_m = SphereMesh.new()
			s_spark_m.radius = 0.025
			s_spark_m.height = 0.05
			s_spark_m.radial_segments = 6
			s_spark_m.rings = 3
			var ss_mat = StandardMaterial3D.new()
			ss_mat.shading_mode = StandardMaterial3D.SHADING_MODE_UNSHADED
			ss_mat.blend_mode = StandardMaterial3D.BLEND_MODE_ADD
			ss_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			ss_mat.vertex_color_use_as_albedo = true
			s_spark_m.material = ss_mat
			settle_sparks.mesh = s_spark_m

			var ss_ramp = Gradient.new()
			ss_ramp.set_color(0, Color(2.4, 1.8, 0.8, 0.9))
			ss_ramp.add_point(0.4, Color(1.8, 1.0, 0.2, 0.7))
			ss_ramp.set_color(ss_ramp.get_point_count() - 1, Color(0.8, 0.2, 0.0, 0.0))
			settle_sparks.color_ramp = ss_ramp

			burst_3d.add_child(settle_sparks)
			settle_sparks.emitting = true

			var tw_clean = burst_3d.create_tween()
			tw_clean.tween_interval(0.55)
			tw_clean.tween_callback(burst_3d.queue_free)
	else:
		var layer := blink_vfx_layer(entity)
		if layer != null:
			var burst_2d := Node2D.new()
			burst_2d.name = "BlinkBurst2D"
			layer.add_child(burst_2d)
			burst_2d.global_position = at_pos

			var core := Sprite2D.new()
			core.texture = blink_glow_texture()
			core.modulate = Color(2.5, 1.6, 0.4, 1.0) if is_out else Color(1.8, 1.4, 0.6, 0.8)
			core.scale = Vector2(0.8, 0.8) if is_out else Vector2(0.5, 0.5)
			burst_2d.add_child(core)

			var tw_2d = burst_2d.create_tween()
			var target_scale = Vector2(1.8, 1.8) if is_out else Vector2(1.2, 1.2)
			tw_2d.tween_property(core, "scale", target_scale, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			tw_2d.parallel().tween_property(core, "modulate:a", 0.0, 0.18)
			tw_2d.tween_callback(burst_2d.queue_free)


static func spawn_wreckage_marker(entity: Node2D) -> void:
	entity._clear_wreckage_marker()
	var world = entity.get_tree().get_first_node_in_group("world_node")
	if not is_instance_valid(world) or not is_instance_valid(world.entities_node):
		return

	var marker = Node2D.new()
	marker.name = "Wreckage_" + str(entity.entity_id)
	marker.global_position = entity.global_position
	world.entities_node.add_child(marker)

	var is_single = entity.get_meta("is_single_world", false)
	var drawing = null
	if not is_single:
		drawing = Node2D.new()
		drawing.name = "Visual"
		drawing.set_script(_WreckageDrawingScript)
		marker.add_child(drawing)

	var text_val = ""
	if entity.clan_tag.strip_edges() != "":
		text_val = "[" + entity.clan_tag.strip_edges() + "] " + entity.username
	else:
		text_val = entity.username
	if text_val.strip_edges() == "":
		text_val = "Naufrago"

	var label = Label.new()
	label.name = "WreckageLabel"
	label.text = text_val
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	label.grow_vertical = Control.GROW_DIRECTION_BOTH
	label.position = Vector2(-150, -55)
	label.custom_minimum_size = Vector2(300, 20)
	label.z_index = 10

	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 4)
	label.add_theme_font_size_override("font_size", 13)
	label.modulate = Color(0.9, 0.9, 0.9, 0.85)

	var current_map = entity.get_tree().get_first_node_in_group("map")
	if entity.get_meta("is_single_world", false) and is_instance_valid(current_map) and is_instance_valid(current_map.get("sub_viewport")):
		var s_factor = current_map.scale_factor if "scale_factor" in current_map else 0.02
		var c_z = current_map.correction_z if "correction_z" in current_map else 1.41421356

		var current_y = entity.world_root_3d.position.y if is_instance_valid(entity.world_root_3d) else 1.0
		var wreckage_3d = Node3D.new()
		wreckage_3d.name = "Wreckage3D_" + str(entity.entity_id)
		wreckage_3d.position.x = entity.global_position.x * s_factor
		wreckage_3d.position.z = entity.global_position.y * s_factor * c_z
		wreckage_3d.position.y = current_y
		current_map.sub_viewport.add_child(wreckage_3d)

		var cam3d_ref = current_map.camera_3d if "camera_3d" in current_map else null
		var sub_vp_ref = current_map.sub_viewport
		var tracker = Node2D.new()
		tracker.name = "LabelTracker"
		tracker.set_script(_WreckageLabelTrackerScript)
		tracker.set_meta("t", wreckage_3d)
		tracker.set_meta("cam", cam3d_ref)
		tracker.set_meta("sub_vp", sub_vp_ref)
		tracker.set_meta("map", current_map)

		marker.add_child(tracker)
		if tracker.has_method("_update_position"):
			tracker._update_position()
		tracker.add_child(label)
		label.position = Vector2(-150, -55)

		if is_instance_valid(drawing):
			drawing.visible = false

		var ring = MeshInstance3D.new()
		var torus = TorusMesh.new()
		torus.inner_radius = 0.3
		torus.outer_radius = 0.5
		torus.rings = 12
		torus.ring_segments = 6
		ring.mesh = torus
		ring.rotation_degrees = Vector3(-90, 0, 0)
		ring.material_override = _IconCache.get_wreckage_ring_mat()
		wreckage_3d.add_child(ring)

		for cross_i in range(2):
			var bar = MeshInstance3D.new()
			var box = BoxMesh.new()
			box.size = Vector3(0.8, 0.03, 0.06)
			bar.mesh = box
			bar.rotation_degrees = Vector3(-90, 0, 45.0 if cross_i == 0 else -45.0)
			bar.material_override = _IconCache.get_wreckage_bar_mat()
			wreckage_3d.add_child(bar)

		var light = OmniLight3D.new()
		light.position = Vector3(0, 0.3, 0)
		light.light_color = Color(1.0, 0.45, 0.1)
		light.light_energy = 0.5
		light.omni_range = 2.0
		wreckage_3d.add_child(light)

		marker.set_meta("wreckage_3d", wreckage_3d)
	else:
		marker.add_child(label)

	if entity.is_in_group("enemies"):
		var tw = marker.create_tween()
		tw.tween_property(marker, "modulate:a", 0.0, 0.2).set_delay(9.8)
		var self_ref: WeakRef = weakref(entity)
		tw.finished.connect(func():
			if marker.has_meta("wreckage_3d"):
				var w3d = marker.get_meta("wreckage_3d")
				if is_instance_valid(w3d):
					_IconCache.safe_free_3d_node(w3d)
			marker.queue_free()
			var ent = self_ref.get_ref()
			if is_instance_valid(ent) and ent.is_in_group("enemies") and ent.get_meta("is_pooled", false):
				ent._safe_free_world_root_3d()
				ent._3d_model = null
				ent._3d_propulsion = null
				ent._3d_propulsion_extra = []
				ent._3d_propulsion_jets = []
				ent._prop_mesh_mat = null
				ent._prop_proc_mat = null
				ent._prop_sparks = null
				ent._prop_sparks_extra = []
				ent._prop_spark_mat = null
				ent._prop_color_tier = -1
				ent._prop_ignition = 0.0
				ent.accessory_pivot_3d = null
		)


static func spawn_strange_dimension_vfx(entity: Node2D) -> void:
	if not is_instance_valid(entity._3d_model) and not is_instance_valid(entity.world_root_3d):
		return

	var map_node = entity._get_map_node()
	if not is_instance_valid(map_node):
		return

	var s_factor = map_node.scale_factor if "scale_factor" in map_node else 0.02
	var correction_z = map_node.correction_z if "correction_z" in map_node else 1.41421356
	var pos_3d = Vector3(entity.global_position.x * s_factor, 0.5, entity.global_position.y * s_factor * correction_z)

	if is_instance_valid(map_node.get("sub_viewport")):
		var vp = map_node.sub_viewport
		var portal_3d = Node3D.new()
		portal_3d.name = "StrangeDimensionPortal"
		portal_3d.position = pos_3d
		vp.add_child(portal_3d)

		entity._ensure_entity_vfx_static_cache()
		var core = MeshInstance3D.new()
		core.name = "PortalCore"
		core.mesh = entity._sd_core_mesh
		core.material_override = entity._sd_core_mat
		portal_3d.add_child(core)

		var ring = MeshInstance3D.new()
		ring.name = "PortalRing"
		ring.mesh = entity._sd_ring_mesh
		ring.material_override = entity._sd_ring_mat
		portal_3d.add_child(ring)

		var light = OmniLight3D.new()
		light.light_color = Color(0.6, 0.1, 0.9)
		light.light_energy = 8.0
		light.omni_range = 10.0
		portal_3d.add_child(light)

		var duration = entity.get_meta("strange_dimension_duration", 5.0)
		var tw_portal := portal_3d.create_tween()
		tw_portal.tween_interval(duration + 1.0)
		tw_portal.tween_callback(portal_3d.queue_free)

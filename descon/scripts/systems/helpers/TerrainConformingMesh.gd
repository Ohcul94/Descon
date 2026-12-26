class_name TerrainConformingMesh
extends RefCounted

# ============================================================
# Generación de geometría 2.5D/3D conformante al terreno,
# decals proyectados y geometría 2D de conos/anillos/rayos.
# Extraído de EntityManager.gd.
# ============================================================

static var _sample_log_count: int = 0


static func render_supports_decal() -> bool:
	var method = ProjectSettings.get_setting("renderer/rendering_method", "gl_compatibility")
	if method == "forward_plus" or method == "mobile":
		return true
	var cur = ProjectSettings.get_setting("rendering/renderer/rendering_method", "gl_compatibility")
	return cur == "forward_plus" or cur == "mobile"


static func sample_terrain_height(p2d: Vector2, map_node) -> float:
	if not is_instance_valid(map_node) or not map_node.has_method("get_terrain_height_at_pos"):
		return 0.0
	var tnode = map_node.get("terrain_node")
	var h: float = 0.0
	var used_data: bool = false
	if is_instance_valid(tnode):
		var s = map_node.scale_factor if "scale_factor" in map_node else 0.02
		var cz = map_node.correction_z if "correction_z" in map_node else 1.41421356
		var pos3 = Vector3(p2d.x * s, 0.0, p2d.y * s * cz)
		if tnode.has_method("get_height"):
			h = tnode.get_height(pos3)
			used_data = true
		elif "data" in tnode and is_instance_valid(tnode.data) and tnode.data.has_method("get_height"):
			h = tnode.data.get_height(pos3)
			used_data = true
		elif "data" in tnode and is_instance_valid(tnode.get("data")):
			var d = tnode.get("data")
			if d and d.has_method("get_height"):
				h = d.get_height(pos3)
				used_data = true
		if used_data and not is_nan(h) and not is_inf(h):
			if _sample_log_count < 6:
				print("[TERRAIN_SAMPLE] p2d=", p2d, " pos3=", pos3, " h=", h, " terrain=", tnode.name)
				_sample_log_count += 1
			return h
	var hf = map_node.get_terrain_height_at_pos(p2d)
	if _sample_log_count < 6:
		print("[TERRAIN_SAMPLE_FALLBACK] p2d=", p2d, " h_fallback=", hf, " tnode_valid=", is_instance_valid(tnode))
		_sample_log_count += 1
	return hf


static func make_cone_mesh_3d(range_3d: float, angle_deg: float) -> ArrayMesh:
	var half_angle = deg_to_rad(angle_deg / 2.0)
	var total_angle = deg_to_rad(angle_deg)
	var segments = 24
	var st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(segments):
		var a1 = -half_angle + (float(i) / segments) * total_angle
		var a2 = -half_angle + (float(i + 1) / segments) * total_angle
		var p0 = Vector3(0, 0, 0)
		var p1 = Vector3(sin(a1) * range_3d, 0, -cos(a1) * range_3d)
		var p2 = Vector3(sin(a2) * range_3d, 0, -cos(a2) * range_3d)
		var normal = Vector3.UP
		st.set_normal(normal)
		st.add_vertex(p0)
		st.set_normal(normal)
		st.add_vertex(p1)
		st.set_normal(normal)
		st.add_vertex(p2)
	return st.commit()


static func make_cone_edge_mesh(range_3d: float, angle_deg: float) -> ArrayMesh:
	var half_angle = deg_to_rad(angle_deg / 2.0)
	var total_angle = deg_to_rad(angle_deg)
	var segments = 20
	var h = maxf(range_3d * 0.12, 0.08)
	var thickness = maxf(range_3d * 0.03, 0.03)
	var st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(segments):
		var a1 = -half_angle + (float(i) / segments) * total_angle
		var a2 = -half_angle + (float(i + 1) / segments) * total_angle
		var b1 = Vector3(sin(a1) * range_3d, 0, -cos(a1) * range_3d)
		var b2 = Vector3(sin(a2) * range_3d, 0, -cos(a2) * range_3d)
		var t1 = Vector3(sin(a1) * (range_3d - thickness), h, -cos(a1) * (range_3d - thickness))
		var t2 = Vector3(sin(a2) * (range_3d - thickness), h, -cos(a2) * (range_3d - thickness))
		var n = (b2 - b1).cross(Vector3.UP).normalized()
		if n == Vector3.ZERO:
			n = Vector3.UP
		st.set_normal(n); st.add_vertex(b1)
		st.set_normal(n); st.add_vertex(t1)
		st.set_normal(n); st.add_vertex(t2)
		st.set_normal(n); st.add_vertex(b1)
		st.set_normal(n); st.add_vertex(t2)
		st.set_normal(n); st.add_vertex(b2)
		var i1 = Vector3(sin(a1) * range_3d, h, -cos(a1) * range_3d)
		var i2 = Vector3(sin(a2) * range_3d, h, -cos(a2) * range_3d)
		st.set_normal(Vector3.UP); st.add_vertex(i1)
		st.set_normal(Vector3.UP); st.add_vertex(t1)
		st.set_normal(Vector3.UP); st.add_vertex(t2)
		st.set_normal(Vector3.UP); st.add_vertex(i1)
		st.set_normal(Vector3.UP); st.add_vertex(t2)
		st.set_normal(Vector3.UP); st.add_vertex(i2)
	return st.commit()


static func make_cone_edge_mesh_conforming(center_2d: Vector2, range_val_2d: float, angle_deg: float, enemy_rot: float, map_node) -> ArrayMesh:
	var half_angle = deg_to_rad(angle_deg / 2.0)
	var total_angle = deg_to_rad(angle_deg)
	var segs_ang = 20
	var s_factor = map_node.scale_factor if is_instance_valid(map_node) and "scale_factor" in map_node else 0.02
	var cz = map_node.correction_z if is_instance_valid(map_node) and "correction_z" in map_node else 1.41421356
	var h_center = sample_terrain_height(center_2d, map_node)
	var eps = 0.5
	var h_wall = maxf(range_val_2d * s_factor * 0.1, 0.1)
	var r_in = range_val_2d * 0.97
	var st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ai in range(segs_ang):
		var a1 = -half_angle + (float(ai) / segs_ang) * total_angle
		var a2 = -half_angle + (float(ai + 1) / segs_ang) * total_angle
		var corners_a = [
			[Vector2(sin(a1), -cos(a1)) * range_val_2d, true],
			[Vector2(sin(a2), -cos(a2)) * range_val_2d, true],
			[Vector2(sin(a2), -cos(a2)) * r_in, false],
			[Vector2(sin(a1), -cos(a1)) * r_in, false]
		]
		var base: Array = []
		var top: Array = []
		for c in corners_a:
			var off: Vector2 = (c[0] as Vector2).rotated(enemy_rot)
			var w = center_2d + off
			var hh = sample_terrain_height(w, map_node)
			base.append(Vector3(off.x * s_factor, (hh - h_center) + eps, off.y * s_factor * cz))
			top.append(Vector3(off.x * s_factor, (hh - h_center) + eps + h_wall, off.y * s_factor * cz))
		st.set_normal(Vector3.UP); st.add_vertex(top[0])
		st.set_normal(Vector3.UP); st.add_vertex(top[1])
		st.set_normal(Vector3.UP); st.add_vertex(top[2])
		st.set_normal(Vector3.UP); st.add_vertex(top[0])
		st.set_normal(Vector3.UP); st.add_vertex(top[2])
		st.set_normal(Vector3.UP); st.add_vertex(top[3])
		st.set_normal(Vector3.FORWARD); st.add_vertex(base[0])
		st.set_normal(Vector3.FORWARD); st.add_vertex(top[0])
		st.set_normal(Vector3.FORWARD); st.add_vertex(top[1])
		st.set_normal(Vector3.FORWARD); st.add_vertex(base[0])
		st.set_normal(Vector3.FORWARD); st.add_vertex(top[1])
		st.set_normal(Vector3.FORWARD); st.add_vertex(base[1])
		st.set_normal(-Vector3.FORWARD); st.add_vertex(base[2])
		st.set_normal(-Vector3.FORWARD); st.add_vertex(top[2])
		st.set_normal(-Vector3.FORWARD); st.add_vertex(top[3])
		st.set_normal(-Vector3.FORWARD); st.add_vertex(base[2])
		st.set_normal(-Vector3.FORWARD); st.add_vertex(top[3])
		st.set_normal(-Vector3.FORWARD); st.add_vertex(base[3])
	return st.commit()


static func make_spike_mesh(base_w: float, height: float, rng: RandomNumberGenerator) -> ArrayMesh:
	var st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half = base_w * 0.5
	var jitter = base_w * 0.28
	var n_up = Vector3.UP
	var base_pts: Array[Vector3] = []
	var base_n = 7
	for i in range(base_n):
		var a = TAU * float(i) / float(base_n) + rng.randf_range(-0.12, 0.12)
		var rr = half * rng.randf_range(0.78, 1.15)
		base_pts.append(Vector3(cos(a) * rr, rng.randf_range(-0.04, 0.06), sin(a) * rr))
	var mid_pts: Array[Vector3] = []
	var mid_y = height * rng.randf_range(0.28, 0.40)
	var mid_r = half * rng.randf_range(0.42, 0.62)
	for i in range(base_n):
		var a = TAU * float(i) / float(base_n)
		mid_pts.append(Vector3(
			cos(a) * mid_r + rng.randf_range(-jitter * 0.4, jitter * 0.4),
			mid_y + rng.randf_range(-height * 0.06, height * 0.08),
			sin(a) * mid_r + rng.randf_range(-jitter * 0.4, jitter * 0.4)
		))
	var cap_c = Vector3(rng.randf_range(-jitter * 0.3, jitter * 0.3), mid_y + height * 0.06, rng.randf_range(-jitter * 0.3, jitter * 0.3))
	for i in range(base_n):
		var j = (i + 1) % base_n
		var n = (base_pts[j] - base_pts[i]).cross(mid_pts[i] - base_pts[i]).normalized()
		if n == Vector3.ZERO:
			n = n_up
		st.set_normal(n); st.add_vertex(base_pts[i])
		st.set_normal(n); st.add_vertex(base_pts[j])
		st.set_normal(n); st.add_vertex(mid_pts[i])
		st.set_normal(n); st.add_vertex(base_pts[j])
		st.set_normal(n); st.add_vertex(mid_pts[j])
		st.set_normal(n); st.add_vertex(mid_pts[i])
	for i in range(base_n):
		var j = (i + 1) % base_n
		var n = (mid_pts[j] - mid_pts[i]).cross(cap_c - mid_pts[i]).normalized()
		if n == Vector3.ZERO:
			n = n_up
		st.set_normal(n); st.add_vertex(mid_pts[i])
		st.set_normal(n); st.add_vertex(mid_pts[j])
		st.set_normal(n); st.add_vertex(cap_c)
	st.set_normal(-n_up); st.add_vertex(base_pts[0])
	st.set_normal(-n_up); st.add_vertex(base_pts[3])
	st.set_normal(-n_up); st.add_vertex(base_pts[1])
	st.set_normal(-n_up); st.add_vertex(base_pts[0])
	st.set_normal(-n_up); st.add_vertex(base_pts[5])
	st.set_normal(-n_up); st.add_vertex(base_pts[3])
	var tip_count = 3 + int(rng.randi() % 3)
	for t in range(tip_count):
		var ta = TAU * float(t) / float(tip_count) + rng.randf_range(-0.35, 0.35)
		var tip_r = mid_r * rng.randf_range(0.15, 0.72)
		var tx = cos(ta) * tip_r + rng.randf_range(-jitter * 0.2, jitter * 0.2)
		var tz = sin(ta) * tip_r + rng.randf_range(-jitter * 0.2, jitter * 0.2)
		var th = height * rng.randf_range(0.55, 1.0)
		if t == 0:
			th = height
			tx = rng.randf_range(-base_w * 0.08, base_w * 0.08)
			tz = rng.randf_range(-base_w * 0.08, base_w * 0.08)
		var tip = Vector3(tx, th, tz)
		var pr = base_w * rng.randf_range(0.14, 0.24)
		var ring: Array[Vector3] = []
		for k in range(4):
			var ka = TAU * float(k) / 4.0 + ta
			ring.append(Vector3(
				tx + cos(ka) * pr,
				mid_y * rng.randf_range(0.7, 1.0),
				tz + sin(ka) * pr
			))
		for k in range(4):
			var k2 = (k + 1) % 4
			var n2 = (ring[k2] - ring[k]).cross(tip - ring[k]).normalized()
			if n2 == Vector3.ZERO:
				n2 = n_up
			st.set_normal(n2); st.add_vertex(ring[k])
			st.set_normal(n2); st.add_vertex(ring[k2])
			st.set_normal(n2); st.add_vertex(tip)
		st.set_normal(-n_up); st.add_vertex(ring[0])
		st.set_normal(-n_up); st.add_vertex(ring[2])
		st.set_normal(-n_up); st.add_vertex(ring[1])
		st.set_normal(-n_up); st.add_vertex(ring[0])
		st.set_normal(-n_up); st.add_vertex(ring[3])
		st.set_normal(-n_up); st.add_vertex(ring[2])
	return st.commit()


static func cone_sample_points_3d(range_3d: float, angle_deg: float, count: int, mesh_rot: float = 0.0) -> PackedVector3Array:
	var pts = PackedVector3Array()
	var half = deg_to_rad(angle_deg / 2.0)
	var rng = RandomNumberGenerator.new()
	rng.randomize()
	for i in count:
		var r = range_3d * sqrt(rng.randf()) * 0.98
		var a = rng.randf_range(-half, half)
		var local = Vector2(sin(a) * r, -cos(a) * r).rotated(mesh_rot)
		pts.append(Vector3(local.x, 0.0, local.y))
	return pts


static func cone_arc_points_3d(range_3d: float, angle_deg: float, count: int, mesh_rot: float = 0.0) -> PackedVector3Array:
	var pts = PackedVector3Array()
	var half = deg_to_rad(angle_deg / 2.0)
	for i in count:
		var t = float(i) / maxf(count - 1.0, 1.0)
		var a = -half + t * half * 2.0
		var local = Vector2(sin(a) * range_3d, -cos(a) * range_3d).rotated(mesh_rot)
		pts.append(Vector3(local.x, 0.05, local.y))
	return pts


static func get_cone_ring_points(inner_radius: float, outer_radius: float, angle_degrees: float) -> PackedVector2Array:
	var points = PackedVector2Array()
	var angle_rad = deg_to_rad(angle_degrees)
	var half_angle = angle_rad / 2.0
	var steps = 20
	for i in range(steps + 1):
		var ang = -half_angle + (float(i) / steps) * angle_rad
		points.append(Vector2(cos(ang), sin(ang)) * outer_radius)
	for i in range(steps, -1, -1):
		var ang = -half_angle + (float(i) / steps) * angle_rad
		points.append(Vector2(cos(ang), sin(ang)) * inner_radius)
	return points


static func make_cone_mesh_conforming(center_2d: Vector2, range_val_2d: float, angle_deg: float, enemy_rot: float, map_node) -> ArrayMesh:
	var half_angle = deg_to_rad(angle_deg / 2.0)
	var total_angle = deg_to_rad(angle_deg)
	var segs_ang = 24
	var segs_rad = 5
	var s_factor = map_node.scale_factor if is_instance_valid(map_node) and "scale_factor" in map_node else 0.02
	var cz = map_node.correction_z if is_instance_valid(map_node) and "correction_z" in map_node else 1.41421356
	var h_center = sample_terrain_height(center_2d, map_node)
	var eps = 0.45
	var max_abs_delta: float = 0.0
	var st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ri in range(segs_rad):
		var r1 = range_val_2d * (float(ri) / segs_rad)
		var r2 = range_val_2d * (float(ri + 1) / segs_rad)
		for ai in range(segs_ang):
			var a1 = -half_angle + (float(ai) / segs_ang) * total_angle
			var a2 = -half_angle + (float(ai + 1) / segs_ang) * total_angle
			var off_a1_r1 = Vector2(sin(a1) * r1, -cos(a1) * r1).rotated(enemy_rot)
			var off_a2_r1 = Vector2(sin(a2) * r1, -cos(a2) * r1).rotated(enemy_rot)
			var off_a1_r2 = Vector2(sin(a1) * r2, -cos(a1) * r2).rotated(enemy_rot)
			var off_a2_r2 = Vector2(sin(a2) * r2, -cos(a2) * r2).rotated(enemy_rot)
			var h_a1_r1 = sample_terrain_height(center_2d + off_a1_r1, map_node)
			var h_a2_r1 = sample_terrain_height(center_2d + off_a2_r1, map_node)
			var h_a1_r2 = sample_terrain_height(center_2d + off_a1_r2, map_node)
			var h_a2_r2 = sample_terrain_height(center_2d + off_a2_r2, map_node)
			max_abs_delta = max(max_abs_delta, abs(h_a1_r1 - h_center))
			max_abs_delta = max(max_abs_delta, abs(h_a2_r1 - h_center))
			max_abs_delta = max(max_abs_delta, abs(h_a1_r2 - h_center))
			max_abs_delta = max(max_abs_delta, abs(h_a2_r2 - h_center))
			var p_a1_r1 = Vector3(off_a1_r1.x * s_factor, (h_a1_r1 - h_center) + eps, off_a1_r1.y * s_factor * cz)
			var p_a2_r1 = Vector3(off_a2_r1.x * s_factor, (h_a2_r1 - h_center) + eps, off_a2_r1.y * s_factor * cz)
			var p_a1_r2 = Vector3(off_a1_r2.x * s_factor, (h_a1_r2 - h_center) + eps, off_a1_r2.y * s_factor * cz)
			var p_a2_r2 = Vector3(off_a2_r2.x * s_factor, (h_a2_r2 - h_center) + eps, off_a2_r2.y * s_factor * cz)
			if ri == 0:
				st.set_normal(Vector3.UP)
				st.add_vertex(p_a1_r1)
				st.set_normal(Vector3.UP)
				st.add_vertex(p_a1_r2)
				st.set_normal(Vector3.UP)
				st.add_vertex(p_a2_r2)
			else:
				st.set_normal(Vector3.UP)
				st.add_vertex(p_a1_r1)
				st.set_normal(Vector3.UP)
				st.add_vertex(p_a2_r1)
				st.set_normal(Vector3.UP)
				st.add_vertex(p_a2_r2)
				st.set_normal(Vector3.UP)
				st.add_vertex(p_a1_r1)
				st.set_normal(Vector3.UP)
				st.add_vertex(p_a2_r2)
				st.set_normal(Vector3.UP)
				st.add_vertex(p_a1_r2)
	if max_abs_delta > 4.0 and _sample_log_count < 4:
		print("[CONE_CONFORM] center=", center_2d, " range=", range_val_2d, " maxDelta=", max_abs_delta, " h_center=", h_center)
	return st.commit()


static func make_circle_disc_conforming(center_2d: Vector2, radius_2d: float, map_node) -> ArrayMesh:
	var segs_ang = 32
	var segs_rad = 6
	var s_factor = map_node.scale_factor if is_instance_valid(map_node) and "scale_factor" in map_node else 0.02
	var cz = map_node.correction_z if is_instance_valid(map_node) and "correction_z" in map_node else 1.41421356
	var h_center = sample_terrain_height(center_2d, map_node)
	var eps = 0.45
	var st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ri in range(segs_rad):
		var r1 = radius_2d * (float(ri) / segs_rad)
		var r2 = radius_2d * (float(ri + 1) / segs_rad)
		for ai in range(segs_ang):
			var ang1 = (float(ai) / segs_ang) * TAU
			var ang2 = (float(ai + 1) / segs_ang) * TAU
			var off_a1_r1 = Vector2(cos(ang1), sin(ang1)) * r1
			var off_a2_r1 = Vector2(cos(ang2), sin(ang2)) * r1
			var off_a1_r2 = Vector2(cos(ang1), sin(ang1)) * r2
			var off_a2_r2 = Vector2(cos(ang2), sin(ang2)) * r2
			var h_a1_r1 = sample_terrain_height(center_2d + off_a1_r1, map_node)
			var h_a2_r1 = sample_terrain_height(center_2d + off_a2_r1, map_node)
			var h_a1_r2 = sample_terrain_height(center_2d + off_a1_r2, map_node)
			var h_a2_r2 = sample_terrain_height(center_2d + off_a2_r2, map_node)
			var p_a1_r1 = Vector3(off_a1_r1.x * s_factor, (h_a1_r1 - h_center) + eps, off_a1_r1.y * s_factor * cz)
			var p_a2_r1 = Vector3(off_a2_r1.x * s_factor, (h_a2_r1 - h_center) + eps, off_a2_r1.y * s_factor * cz)
			var p_a1_r2 = Vector3(off_a1_r2.x * s_factor, (h_a1_r2 - h_center) + eps, off_a1_r2.y * s_factor * cz)
			var p_a2_r2 = Vector3(off_a2_r2.x * s_factor, (h_a2_r2 - h_center) + eps, off_a2_r2.y * s_factor * cz)
			if ri == 0:
				st.set_normal(Vector3.UP)
				st.add_vertex(p_a1_r1)
				st.set_normal(Vector3.UP)
				st.add_vertex(p_a1_r2)
				st.set_normal(Vector3.UP)
				st.add_vertex(p_a2_r2)
			else:
				st.set_normal(Vector3.UP)
				st.add_vertex(p_a1_r1)
				st.set_normal(Vector3.UP)
				st.add_vertex(p_a2_r1)
				st.set_normal(Vector3.UP)
				st.add_vertex(p_a2_r2)
				st.set_normal(Vector3.UP)
				st.add_vertex(p_a1_r1)
				st.set_normal(Vector3.UP)
				st.add_vertex(p_a2_r2)
				st.set_normal(Vector3.UP)
				st.add_vertex(p_a1_r2)
	return st.commit()


static func generate_decal_texture_circle(size: int = 256) -> ImageTexture:
	var img = Image.create(size, size, false, Image.FORMAT_RGBA8)
	var center = Vector2(float(size) / 2.0, float(size) / 2.0)
	var radius = size * 0.48
	for y in size:
		for x in size:
			var d = Vector2(x, y).distance_to(center)
			var a = 0.0
			if d <= radius:
				var rim = 1.0 - clamp((d - radius * 0.88) / (radius * 0.12), 0.0, 1.0)
				a = 0.65 * rim * (1.0 - pow(clamp(d / radius, 0, 1), 2.5))
				if d > radius * 0.92:
					a = 0.85
			img.set_pixel(x, y, Color(1, 1, 1, a))
	return ImageTexture.create_from_image(img)


static func generate_decal_texture_cone(size: int = 256, angle_deg: float = 60.0) -> ImageTexture:
	var img = Image.create(size, size, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var center = Vector2(float(size) / 2.0, float(size - 1))
	var half = deg_to_rad(angle_deg / 2.0)
	var max_r = size * 0.95
	for y in size:
		for x in size:
			var p = Vector2(x, y) - center
			var dist = p.length()
			if dist < 1.0 or dist > max_r:
				continue
			var ang = atan2(p.x, -p.y)
			if abs(ang) <= half + 0.02:
				var edge = abs(ang) - half
				var alpha = 0.55
				if edge > 0:
					alpha *= clamp(1.0 - edge / 0.25, 0.0, 1.0)
				var d_alpha = clamp((dist - 8.0) / max_r, 0.0, 1.0)
				alpha *= d_alpha
				if abs(ang) > half - 0.08 or dist > max_r * 0.92:
					alpha = 0.9
				img.set_pixel(x, y, Color(1, 1, 1, alpha))
	return ImageTexture.create_from_image(img)


static func create_decal_node(pos_3d: Vector3, size_3d: Vector3, tex: Texture2D, col: Color, energy: float, fade: float = 0.3) -> Decal:
	var d = Decal.new()
	d.size = size_3d
	d.texture_albedo = tex
	d.texture_emission = tex
	d.modulate = col
	d.emission_energy = energy
	d.upper_fade = fade
	d.lower_fade = fade
	d.normal_fade = 0.2
	d.cull_mask = 1
	d.position = pos_3d
	return d


static func conform_ground_node(em: Node, root: Node3D, center_2d: Vector2, radius_2d: float) -> void:
	var map_node = em.get_tree().get_first_node_in_group("map")
	if not is_instance_valid(map_node) or not is_instance_valid(map_node.get("terrain_node")):
		return
	if not is_instance_valid(root):
		return
	var h = sample_terrain_height(center_2d, map_node)
	var is_world = root.get_parent() and root.get_parent().name == "SubViewport" or root.get_parent() is SubViewport or (is_instance_valid(map_node.sub_viewport) and root.get_parent() == map_node.sub_viewport)
	if is_world:
		var s = map_node.scale_factor if "scale_factor" in map_node else 0.02
		var cz = map_node.correction_z if "correction_z" in map_node else 1.41421356
		root.position = Vector3(center_2d.x * s, h + 0.05, center_2d.y * s * cz)
		for child in root.get_children():
			if child is MeshInstance3D and child.mesh is CylinderMesh:
				var cyl = child.mesh as CylinderMesh
				var rad = radius_2d if radius_2d > 0.01 else cyl.top_radius / (map_node.scale_factor if "scale_factor" in map_node else 0.02)
				child.mesh = make_circle_disc_conforming(center_2d, rad, map_node)
				if child.material_override is StandardMaterial3D:
					child.material_override.no_depth_test = true
					child.material_override.render_priority = 2
					child.material_override.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			elif child is MeshInstance3D and child.material_override is StandardMaterial3D:
				child.material_override.no_depth_test = true
				child.material_override.render_priority = 2
				child.material_override.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	else:
		root.position.y = h - em._attack_vfx_base_y() + 0.05
		for child in root.get_children():
			if child is MeshInstance3D and child.mesh is CylinderMesh:
				var cyl = child.mesh as CylinderMesh
				var rad = radius_2d if radius_2d > 0.01 else cyl.top_radius / (map_node.scale_factor if "scale_factor" in map_node else 0.02)
				child.mesh = make_circle_disc_conforming(center_2d, rad, map_node)
				if child.material_override is StandardMaterial3D:
					child.material_override.no_depth_test = true
					child.material_override.render_priority = 2
					child.material_override.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			elif child is MeshInstance3D and child.material_override is StandardMaterial3D:
				child.material_override.no_depth_test = true
				child.material_override.render_priority = 2
				child.material_override.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			for sub in child.get_children():
				if sub is MeshInstance3D and sub.material_override is StandardMaterial3D:
					sub.material_override.no_depth_test = true
					sub.material_override.render_priority = 2
					sub.material_override.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED


static func get_cone_points(radius: float, angle_degrees: float) -> PackedVector2Array:
	var points = PackedVector2Array()
	points.append(Vector2.ZERO)
	var angle_rad = deg_to_rad(angle_degrees)
	var half_angle = angle_rad / 2.0
	var steps = 24
	for i in range(steps + 1):
		var ang = -half_angle + (float(i) / steps) * angle_rad
		points.append(Vector2(cos(ang), sin(ang)) * radius)
	points.append(Vector2.ZERO)
	return points


static func get_ring_points(inner_radius: float, outer_radius: float) -> PackedVector2Array:
	var points = PackedVector2Array()
	var steps = 32
	for i in range(steps + 1):
		var ang = (float(i) / steps) * TAU
		points.append(Vector2(cos(ang), sin(ang)) * outer_radius)
	for i in range(steps, -1, -1):
		var ang = (float(i) / steps) * TAU
		points.append(Vector2(cos(ang), sin(ang)) * inner_radius)
	return points


static func get_circle_outline_points(radius: float) -> PackedVector2Array:
	var points = PackedVector2Array()
	var steps = 32
	for i in range(steps + 1):
		var ang = (float(i) / steps) * TAU
		points.append(Vector2(cos(ang), sin(ang)) * radius)
	return points


static func generate_lightning(from: Vector2, to: Vector2, segments: int, seed_val: int, jitter: float) -> PackedVector2Array:
	var pts = PackedVector2Array()
	var dir = (to - from).normalized()
	var length = from.distance_to(to)
	var perp = Vector2(-dir.y, dir.x)
	var rng = RandomNumberGenerator.new()
	rng.seed = seed_val

	pts.append(from)
	var step_len = length / float(segments)
	for i in range(1, segments):
		var t = float(i) / float(segments)
		var base = from + dir * (step_len * i)
		var j = jitter * (1.0 - t * 0.7) * (rng.randf() * 2.0 - 1.0)
		pts.append(base + perp * j)
	pts.append(to)
	return pts


static func generate_lightning_branches(from: Vector2, to: Vector2, main_pts: PackedVector2Array, seed_val: int) -> PackedVector2Array:
	if main_pts.size() < 3:
		return PackedVector2Array()
	var pts = PackedVector2Array()
	var rng = RandomNumberGenerator.new()
	rng.seed = seed_val
	var dir = (to - from).normalized()
	var perp = Vector2(-dir.y, dir.x)
	var count = rng.randi_range(2, 4)
	for _b in range(count):
		var idx = rng.randi_range(1, main_pts.size() - 2)
		var origin = main_pts[idx]
		var next_idx = min(idx + rng.randi_range(1, 3), main_pts.size() - 1)
		var target_dir = (main_pts[next_idx] - origin).normalized()
		var branch_len = rng.randf_range(20.0, 50.0)
		var branch_angle = rng.randf_range(-0.8, 0.8)
		var end_pt = origin + target_dir.rotated(branch_angle) * branch_len
		var b_segments = rng.randi_range(2, 4)
		var b_step = 1.0 / float(b_segments)
		for i in range(b_segments + 1):
			var t = i * b_step
			var p = origin.lerp(end_pt, t)
			var j = (1.0 - t * 0.5) * 8.0 * (rng.randf() * 2.0 - 1.0)
			pts.append(p + perp * j)
	return pts

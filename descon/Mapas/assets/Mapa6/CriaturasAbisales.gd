extends Node3D
## CriaturasAbisales.gd
## Genera siluetas oscuras decorativas de pulpos/krakens y víboras marinas gigantes
## debajo del agua verde radioactiva del Mapa 6.
## Puramente visual: no genera colisiones 2D ni bloquea la navegación.

enum State { HIDDEN, EMERGING, ACTIVE, SUBMERGING }

const HIDDEN_Y := -5.4
const OCTOPUS_SURFACE_Y := -0.62
const SERPENT_SURFACE_Y := -0.52

var _octopuses: Array[Dictionary] = []
var _serpents: Array[Dictionary] = []
var _rng := RandomNumberGenerator.new()

# Mallas compartidas reutilizables (bajo impacto de memoria y draw calls)
var _mantle_mesh: SphereMesh
var _head_mesh: SphereMesh
var _eye_mesh: SphereMesh
var _tentacle_seg_mesh: CapsuleMesh
var _serpent_seg_mesh: SphereMesh
var _fin_mesh: BoxMesh

func _ready() -> void:
	_rng.seed = 6062026
	_build_shared_meshes()
	_spawn_octopuses()
	_spawn_serpents()

func _build_shared_meshes() -> void:
	_mantle_mesh = SphereMesh.new()
	_mantle_mesh.radius = 1.65
	_mantle_mesh.height = 4.2
	_mantle_mesh.radial_segments = 16
	_mantle_mesh.rings = 8

	_head_mesh = SphereMesh.new()
	_head_mesh.radius = 1.45
	_head_mesh.height = 2.6
	_head_mesh.radial_segments = 14
	_head_mesh.rings = 8

	_eye_mesh = SphereMesh.new()
	_eye_mesh.radius = 0.22
	_eye_mesh.height = 0.44
	_eye_mesh.radial_segments = 8
	_eye_mesh.rings = 6

	_tentacle_seg_mesh = CapsuleMesh.new()
	_tentacle_seg_mesh.radius = 0.42
	_tentacle_seg_mesh.height = 2.2
	_tentacle_seg_mesh.radial_segments = 10
	_tentacle_seg_mesh.rings = 4

	_serpent_seg_mesh = SphereMesh.new()
	_serpent_seg_mesh.radius = 0.85
	_serpent_seg_mesh.height = 2.1
	_serpent_seg_mesh.radial_segments = 12
	_serpent_seg_mesh.rings = 6

	_fin_mesh = BoxMesh.new()
	_fin_mesh.size = Vector3(0.16, 0.9, 1.35)

func _make_silhouette_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.01, 0.025, 0.014, 0.0)
	mat.render_priority = -6
	return mat

func _make_eye_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.22, 0.85, 0.42, 0.0)
	mat.render_priority = -5
	return mat

func _spawn_octopuses() -> void:
	# Posiciones en cuencas de agua abierta (lejos de islas flotantes)
	var spots := [
		{"pos": Vector3(58.0, HIDDEN_Y, 64.0), "scale": 1.35, "initial_delay": 2.5},
		{"pos": Vector3(146.0, HIDDEN_Y, 96.0), "scale": 1.55, "initial_delay": 9.0},
		{"pos": Vector3(54.0, HIDDEN_Y, 128.0), "scale": 1.40, "initial_delay": 15.0},
		{"pos": Vector3(68.0, HIDDEN_Y, 222.0), "scale": 1.60, "initial_delay": 6.0},
	]

	for i in range(spots.size()):
		var cfg: Dictionary = spots[i]
		var root := Node3D.new()
		root.name = "PulpoAbisal_%d" % i
		root.position = cfg["pos"]
		root.scale = Vector3.ONE * float(cfg["scale"])
		root.visible = false
		add_child(root)

		var body_mat := _make_silhouette_material()
		var eye_mat := _make_eye_material()

		# Cabeza y manto inclinado para que silueta sea reconocible desde arriba/diagonal
		var head := MeshInstance3D.new()
		head.mesh = _head_mesh
		head.material_override = body_mat
		head.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		head.scale = Vector3(1.1, 0.65, 1.25)
		root.add_child(head)

		var mantle := MeshInstance3D.new()
		mantle.mesh = _mantle_mesh
		mantle.material_override = body_mat
		mantle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mantle.position = Vector3(0.0, 0.15, -1.6)
		mantle.rotation_degrees = Vector3(76.0, 0.0, 0.0)
		mantle.scale = Vector3(1.15, 1.15, 0.72)
		root.add_child(mantle)

		for side in [-1.0, 1.0]:
			var eye := MeshInstance3D.new()
			eye.mesh = _eye_mesh
			eye.material_override = eye_mat
			eye.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			eye.position = Vector3(side * 0.92, 0.45, 0.72)
			root.add_child(eye)

		# 8 tentaculos articulados (cada uno de 6 segmentos afusados)
		var tentacles: Array[Array] = []
		for t_idx in range(8):
			var base_angle := (float(t_idx) / 8.0) * TAU + _rng.randf_range(-0.12, 0.12)
			var t_pivots: Array[Node3D] = []
			var parent_node: Node3D = root
			for seg in range(6):
				var pivot := Node3D.new()
				if seg == 0:
					pivot.position = Vector3(cos(base_angle) * 1.15, -0.05, sin(base_angle) * 1.15)
					pivot.rotation.y = -base_angle
				else:
					pivot.position = Vector3(1.35, 0.0, 0.0)
				parent_node.add_child(pivot)

				var seg_mesh := MeshInstance3D.new()
				seg_mesh.mesh = _tentacle_seg_mesh
				seg_mesh.material_override = body_mat
				seg_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				var taper := lerpf(1.0, 0.24, float(seg) / 5.0)
				seg_mesh.rotation_degrees = Vector3(0.0, 0.0, 90.0)
				seg_mesh.position = Vector3(0.68, 0.0, 0.0)
				seg_mesh.scale = Vector3(taper, 0.75, taper * 0.85)
				pivot.add_child(seg_mesh)

				t_pivots.append(pivot)
				parent_node = pivot
			tentacles.append(t_pivots)

		_octopuses.append({
			"node": root,
			"base_pos": cfg["pos"],
			"body_mat": body_mat,
			"eye_mat": eye_mat,
			"tentacles": tentacles,
			"state": State.HIDDEN,
			"timer": float(cfg["initial_delay"]),
			"duration": float(cfg["initial_delay"]),
			"phase": _rng.randf_range(0.0, TAU),
			"rot_speed": _rng.randf_range(0.14, 0.28) * (1.0 if (i % 2 == 0) else -1.0),
		})

func _spawn_serpents() -> void:
	var lanes := [
		{"center": Vector3(68.0, HIDDEN_Y, 52.0), "rx": 14.0, "rz": 7.5, "scale": 1.25, "delay": 4.0},
		{"center": Vector3(106.0, HIDDEN_Y, 145.0), "rx": 15.0, "rz": 11.0, "scale": 1.45, "delay": 11.5},
		{"center": Vector3(128.0, HIDDEN_Y, 212.0), "rx": 16.0, "rz": 10.5, "scale": 1.40, "delay": 1.5},
		{"center": Vector3(36.0, HIDDEN_Y, 198.0), "rx": 11.5, "rz": 15.0, "scale": 1.30, "delay": 16.0},
	]

	for i in range(lanes.size()):
		var cfg: Dictionary = lanes[i]
		var root := Node3D.new()
		root.name = "ViboraAbisal_%d" % i
		root.position = cfg["center"]
		root.visible = false
		add_child(root)

		var body_mat := _make_silhouette_material()
		var eye_mat := _make_eye_material()

		var segments: Array[Node3D] = []
		var num_segs := 16
		var base_scale: float = float(cfg["scale"])
		for s in range(num_segs):
			var seg_node := Node3D.new()
			var mesh_inst := MeshInstance3D.new()
			mesh_inst.mesh = _serpent_seg_mesh
			mesh_inst.material_override = body_mat
			mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mesh_inst.rotation_degrees = Vector3(90.0, 0.0, 0.0)

			var frac := float(s) / float(num_segs - 1)
			var radius_t := sin(clampf(frac * 0.85 + 0.15, 0.0, 1.0) * PI)
			if s == 0:
				# Cabeza mas ancha y amenazante
				mesh_inst.scale = Vector3(1.25, 1.35, 0.68) * base_scale
				for side in [-1.0, 1.0]:
					var eye := MeshInstance3D.new()
					eye.mesh = _eye_mesh
					eye.material_override = eye_mat
					eye.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					eye.position = Vector3(side * 0.62 * base_scale, 0.35 * base_scale, 0.68 * base_scale)
					eye.scale = Vector3.ONE * base_scale * 0.85
					seg_node.add_child(eye)
			else:
				var thick := lerpf(1.05, 0.20, frac) * lerpf(0.75, 1.15, radius_t) * base_scale
				mesh_inst.scale = Vector3(thick, thick * 1.25, thick * 0.65)
				if s % 3 == 1 and s < num_segs - 2:
					var fin := MeshInstance3D.new()
					fin.mesh = _fin_mesh
					fin.material_override = body_mat
					fin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					fin.position = Vector3(0.0, thick * 0.55, 0.0)
					fin.scale = Vector3.ONE * thick * 0.9
					seg_node.add_child(fin)

			seg_node.add_child(mesh_inst)
			root.add_child(seg_node)
			segments.append(seg_node)

		_serpents.append({
			"node": root,
			"center": cfg["center"],
			"rx": float(cfg["rx"]),
			"rz": float(cfg["rz"]),
			"base_scale": base_scale,
			"body_mat": body_mat,
			"eye_mat": eye_mat,
			"segments": segments,
			"state": State.HIDDEN,
			"timer": float(cfg["delay"]),
			"duration": float(cfg["delay"]),
			"swim_t": _rng.randf_range(0.0, TAU),
			"swim_speed": _rng.randf_range(0.42, 0.60),
		})

func _process(delta: float) -> void:
	for octo in _octopuses:
		_update_octopus(octo, delta)
	for serp in _serpents:
		_update_serpent(serp, delta)

func _advance_state(entry: Dictionary, delta: float, active_min: float, active_max: float, hide_min: float, hide_max: float) -> float:
	entry["timer"] -= delta
	if entry["timer"] <= 0.0:
		match entry["state"]:
			State.HIDDEN:
				entry["state"] = State.EMERGING
				var dur := _rng.randf_range(3.2, 4.4)
				entry["duration"] = dur
				entry["timer"] = dur
				entry["node"].visible = true
			State.EMERGING:
				entry["state"] = State.ACTIVE
				var dur := _rng.randf_range(active_min, active_max)
				entry["duration"] = dur
				entry["timer"] = dur
			State.ACTIVE:
				entry["state"] = State.SUBMERGING
				var dur := _rng.randf_range(3.2, 4.4)
				entry["duration"] = dur
				entry["timer"] = dur
			State.SUBMERGING:
				entry["state"] = State.HIDDEN
				var dur := _rng.randf_range(hide_min, hide_max)
				entry["duration"] = dur
				entry["timer"] = dur
				entry["node"].visible = false

	var dur_safe := maxf(0.01, float(entry["duration"]))
	var progress := clampf(1.0 - float(entry["timer"]) / dur_safe, 0.0, 1.0)
	match entry["state"]:
		State.HIDDEN:
			return 0.0
		State.EMERGING:
			return progress * progress * (3.0 - 2.0 * progress)
		State.ACTIVE:
			return 1.0
		State.SUBMERGING:
			var inv := 1.0 - progress
			return inv * inv * (3.0 - 2.0 * inv)
	return 0.0

func _apply_visibility_alpha(entry: Dictionary, visibility: float) -> void:
	var body_mat: StandardMaterial3D = entry["body_mat"]
	var eye_mat: StandardMaterial3D = entry["eye_mat"]
	body_mat.albedo_color.a = visibility * 0.88
	eye_mat.albedo_color.a = visibility * 0.55

func _update_octopus(octo: Dictionary, delta: float) -> void:
	var vis := _advance_state(octo, delta, 7.5, 12.0, 10.0, 18.0)
	if octo["state"] == State.HIDDEN:
		return

	octo["phase"] += delta
	var ph: float = octo["phase"]
	var node: Node3D = octo["node"]
	var base_pos: Vector3 = octo["base_pos"]

	# Elevacion desde la profundidad y suave deriva lateral
	var bob := sin(ph * 1.4) * 0.16 * vis
	var target_y := lerpf(HIDDEN_Y, OCTOPUS_SURFACE_Y, vis) + bob
	var drift := Vector3(sin(ph * 0.35) * 2.2, 0.0, cos(ph * 0.28) * 1.8)
	node.position = Vector3(base_pos.x + drift.x, target_y, base_pos.z + drift.z)
	node.rotation.y += float(octo["rot_speed"]) * delta

	_apply_visibility_alpha(octo, vis)

	# Movimiento serpenteante en los 8 tentaculos
	var tentacles: Array = octo["tentacles"]
	for t_i in range(tentacles.size()):
		var pivots: Array = tentacles[t_i]
		var wave_offset := float(t_i) * 0.785
		for seg in range(pivots.size()):
			var piv: Node3D = pivots[seg]
			var s_phase := ph * 2.3 - float(seg) * 0.65 + wave_offset
			piv.rotation.y = (-((float(t_i) / 8.0) * TAU) if seg == 0 else 0.0) + sin(s_phase) * (0.24 + float(seg) * 0.045)
			piv.rotation.z = cos(s_phase * 0.85) * 0.12 - (0.04 if seg > 2 else 0.0)

func _serpent_curve_pos(serp: Dictionary, t: float) -> Vector3:
	var center: Vector3 = serp["center"]
	var rx: float = serp["rx"]
	var rz: float = serp["rz"]
	# Trayectoria en ocho suave en la cuenca de agua
	return Vector3(
		center.x + sin(t) * rx,
		0.0,
		center.z + sin(t * 2.0) * rz * 0.62
	)

func _update_serpent(serp: Dictionary, delta: float) -> void:
	var vis := _advance_state(serp, delta, 8.5, 13.5, 9.0, 16.0)
	if serp["state"] == State.HIDDEN:
		return

	serp["swim_t"] += delta * float(serp["swim_speed"])
	var t_head: float = serp["swim_t"]
	var center: Vector3 = serp["center"]
	var base_scale: float = float(serp["base_scale"])
	var node: Node3D = serp["node"]
	node.position = Vector3(center.x, 0.0, center.z)

	_apply_visibility_alpha(serp, vis)

	var segments: Array = serp["segments"]
	var prev_world := Vector3.ZERO
	for s in range(segments.size()):
		var seg_node: Node3D = segments[s]
		var lag := float(s) * 0.095
		var p_curve := _serpent_curve_pos(serp, t_head - lag) - Vector3(center.x, 0.0, center.z)
		# Ondulacion lateral + arqueo vertical tipo lomo bajo el agua
		var undul_y := sin(t_head * 5.2 - float(s) * 0.52) * 0.22 * vis
		var y_pos := lerpf(HIDDEN_Y, SERPENT_SURFACE_Y, vis) + undul_y
		var seg_pos := Vector3(p_curve.x, y_pos, p_curve.z)
		seg_node.position = seg_pos

		if s == 0:
			var p_ahead := _serpent_curve_pos(serp, t_head + 0.08) - Vector3(center.x, 0.0, center.z)
			var dir := (p_ahead - p_curve)
			dir.y = 0.0
			if dir.length_squared() > 0.001 and absf(dir.normalized().dot(Vector3.UP)) < 0.99:
				seg_node.look_at(node.to_global(seg_pos + dir.normalized() * (2.0 * base_scale)), Vector3.UP)
				seg_node.rotate_y(PI)
		else:
			var dir := prev_world - seg_pos
			if dir.length_squared() > 0.001 and absf(dir.normalized().dot(Vector3.UP)) < 0.99:
				seg_node.look_at(node.to_global(prev_world), Vector3.UP)
				seg_node.rotate_y(PI)
		prev_world = seg_pos

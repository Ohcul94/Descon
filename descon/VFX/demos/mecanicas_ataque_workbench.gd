@tool
extends Node3D

# Workbench para las 32 Mecánicas de Ataque de Enemigos (mechanicsLib)
# Permite previsualizar fielmente los VFX actuales (escenas .tscn + procedurales)
# e ir reemplazándolos/modificándolos de a 1.
# Si más adelante instanciás una nueva escena .tscn dentro de un slot y le ponés
# el nombre que empieza con "VFX_" (o agregás meta "custom_vfx"), el builder
# procedural se omite automáticamente para ese slot.

const SHADER_VOID_AURA := preload("res://VFX/shaders/custom/void_aura.gdshader")
const SHADER_DOME_FIELD := preload("res://VFX/shaders/custom/dome_force_field.gdshader")
const SHADER_AURA_PULSE := preload("res://VFX/shaders/custom/aura_pulse_ring.gdshader")

const TEX_FIRE := preload("res://VFX/textures/T_VFX_FireBall_s1_alpha.jpg")
const TEX_SPARKS := preload("res://VFX/textures/T_VFX_sparks42.jpg")
const TEX_SPARKLES := preload("res://VFX/textures/T_VFX_SparklesF21.jpg")
const TEX_SMOKE := preload("res://VFX/textures/T_VFX_Smoke_4_alpha.PNG")
const TEX_FLARE := preload("res://VFX/textures/T_VFX_Flare_15.PNG")
const TEX_GLOW := preload("res://VFX/textures/T_VFX_Glo31.png")
const TEX_THUNDER := preload("res://VFX/textures/T_VFX_thunder_texture.png")
const TEX_SPARK_HIT := preload("res://VFX/textures/T_VFX_Spark41.jpg")

const ROW_Z: Array[float] = [-24.0, -8.0, 8.0, 24.0]
const COLS_PER_ROW := 8

@export_group("Preview Controls")
@export var trigger_all: bool = false:
	set(value):
		if value:
			play_all()
		trigger_all = false

@export_range(-1, 31, 1) var selected_slot_index: int = -1:
	set(value):
		selected_slot_index = clampi(value, -1, 31)
		if is_inside_tree():
			_update_camera_target()
			_update_hud()

@export var trigger_selected: bool = false:
	set(value):
		if value:
			if selected_slot_index < 0:
				play_all()
			else:
				play_slot(selected_slot_index)
		trigger_selected = false

@export var loop_preview: bool = true
@export_range(0.5, 10.0, 0.1) var loop_interval: float = 2.6

@export_group("Camera Controls")
@export var focus_camera_on_selected: bool = true:
	set(value):
		focus_camera_on_selected = value
		if is_inside_tree():
			_update_camera_target()
@export_range(0.45, 2.2, 0.05) var camera_zoom: float = 1.0:
	set(value):
		camera_zoom = clampf(value, 0.45, 2.2)
		if is_inside_tree():
			_update_camera_target()

var _loop_timer: float = 0.0
var _t: float = 0.0
var _cam_target_pos: Vector3 = Vector3(0.0, 48.0, 62.0)
var _cam_look_at: Vector3 = Vector3(0.0, 0.0, 2.0)
var _focused_row: int = -1
var _scroll_shader: Shader = null

# Referencias a elementos animados continuamente
var _refs: Dictionary = {}
var _one_shot_timers: Dictionary = {}


func _ready() -> void:
	_ensure_scroll_shader()
	_build_all_procedural_slots()
	_apply_ice_missile_tint()
	_update_camera_target()
	if Engine.is_editor_hint():
		return
	_update_hud()
	play_all()


func _ensure_scroll_shader() -> void:
	if _scroll_shader != null:
		return
	_scroll_shader = Shader.new()
	_scroll_shader.code = """shader_type spatial;
render_mode blend_add, depth_draw_opaque, cull_disabled, unshaded;

uniform sampler2D albedo_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 albedo_color : source_color = vec4(1.0);
uniform vec2 scroll_speed = vec2(0.0, -0.5);
uniform vec2 uv_scale = vec2(1.0, 1.0);
uniform float fade_exponent = 2.0;

void fragment() {
	vec2 uv = UV * uv_scale + scroll_speed * TIME;
	vec4 tex = texture(albedo_texture, uv);
	float vertical_fade = sin(UV.y * 3.14159265);
	vertical_fade = pow(vertical_fade, fade_exponent);
	ALBEDO = albedo_color.rgb * tex.rgb;
	ALPHA = albedo_color.a * tex.a * vertical_fade;
}"""


func _process(delta: float) -> void:
	_t += delta
	_animate_continuous(delta)

	if not Engine.is_editor_hint():
		var cam := get_node_or_null("Camera3D") as Camera3D
		if cam:
			cam.position = cam.position.lerp(_cam_target_pos, clampf(delta * 6.5, 0.0, 1.0))
			cam.look_at(_cam_look_at, Vector3.UP)

		if loop_preview:
			_loop_timer += delta
			if _loop_timer >= loop_interval:
				_loop_timer = 0.0
				if selected_slot_index < 0:
					play_all()
				else:
					play_slot(selected_slot_index)
		else:
			_loop_timer = 0.0


func _unhandled_input(event: InputEvent) -> void:
	if Engine.is_editor_hint():
		return
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			camera_zoom = clampf(camera_zoom - 0.1, 0.45, 2.2)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			camera_zoom = clampf(camera_zoom + 0.1, 0.45, 2.2)
		return

	if event is InputEventKey and event.pressed and not event.echo:
		var count := _get_slot_count()
		if event.keycode == KEY_SPACE or event.keycode == KEY_ENTER:
			if selected_slot_index < 0:
				play_all()
			else:
				play_slot(selected_slot_index)
		elif event.keycode == KEY_L:
			loop_preview = not loop_preview
			_update_hud()
		elif event.keycode == KEY_0:
			_focused_row = -1
			selected_slot_index = -1
			play_all()
		elif event.keycode >= KEY_1 and event.keycode <= KEY_4:
			_focused_row = event.keycode - KEY_1
			selected_slot_index = -1
			_update_camera_target()
			_play_row(_focused_row)
			_update_hud()
		elif event.keycode == KEY_RIGHT or event.keycode == KEY_D:
			_focused_row = -1
			if selected_slot_index < 0:
				selected_slot_index = 0
			else:
				selected_slot_index = (selected_slot_index + 1) % maxi(count, 1)
			play_slot(selected_slot_index)
		elif event.keycode == KEY_LEFT or event.keycode == KEY_A:
			_focused_row = -1
			if selected_slot_index < 0:
				selected_slot_index = maxi(count - 1, 0)
			else:
				selected_slot_index = (selected_slot_index - 1 + count) % maxi(count, 1)
			play_slot(selected_slot_index)
		elif event.keycode == KEY_DOWN or event.keycode == KEY_S:
			_focused_row = -1
			if selected_slot_index < 0:
				selected_slot_index = 0
			else:
				selected_slot_index = (selected_slot_index + COLS_PER_ROW) % maxi(count, 1)
			play_slot(selected_slot_index)
		elif event.keycode == KEY_UP or event.keycode == KEY_W:
			_focused_row = -1
			if selected_slot_index < 0:
				selected_slot_index = 0
			else:
				selected_slot_index = (selected_slot_index - COLS_PER_ROW + count) % maxi(count, 1)
			play_slot(selected_slot_index)
		elif event.keycode == KEY_C or event.keycode == KEY_F:
			focus_camera_on_selected = not focus_camera_on_selected
			_update_hud()


func _get_slot_count() -> int:
	var container := get_node_or_null("VFX_Slots")
	return container.get_child_count() if container else 0


func _update_camera_target() -> void:
	if _focused_row >= 0 and _focused_row < ROW_Z.size():
		var rz: float = ROW_Z[_focused_row]
		_cam_look_at = Vector3(0.0, 1.0, rz)
		_cam_target_pos = Vector3(0.0, 22.0 * camera_zoom, rz + 28.0 * camera_zoom)
		return

	if selected_slot_index >= 0 and focus_camera_on_selected:
		var container := get_node_or_null("VFX_Slots")
		if container and selected_slot_index < container.get_child_count():
			var slot := container.get_child(selected_slot_index) as Node3D
			if slot:
				var p := slot.position
				_cam_look_at = Vector3(p.x, 1.2, p.z)
				_cam_target_pos = Vector3(p.x, 7.6 * camera_zoom, p.z + 10.6 * camera_zoom)
				return

	_cam_look_at = Vector3(0.0, 0.0, 2.0)
	_cam_target_pos = Vector3(0.0, 48.0 * camera_zoom, 62.0 * camera_zoom)


func _update_hud() -> void:
	var label := get_node_or_null("HUD/InfoLabel") as Label
	if not label:
		return
	var slot_txt := "Todos (32)"
	if _focused_row >= 0:
		slot_txt = "Fila %d" % (_focused_row + 1)
	elif selected_slot_index >= 0:
		var container := get_node_or_null("VFX_Slots")
		var sname := "Slot %d" % (selected_slot_index + 1)
		if container and selected_slot_index < container.get_child_count():
			sname = "%d/32 %s" % [selected_slot_index + 1, container.get_child(selected_slot_index).name]
		slot_txt = sname
	var loop_txt := "ON" if loop_preview else "OFF"
	var cam_txt := "Slot" if focus_camera_on_selected else "Libre/General"
	label.text = "MECÁNICAS ATAQUE ENEMIGOS (%s)  |  [←→↑↓ / WASD] Cambiar  |  [1-4] Fila  |  [0] Todos  |  [Espacio] Disparar  |  [L] Loop: %s  |  [C] Cam: %s  |  [Rueda] Zoom" % [slot_txt, loop_txt, cam_txt]


func _play_row(row_idx: int) -> void:
	var start_i := row_idx * COLS_PER_ROW
	var end_i := mini(start_i + COLS_PER_ROW, _get_slot_count())
	for i in range(start_i, end_i):
		play_slot(i)


func play_all() -> void:
	var container := get_node_or_null("VFX_Slots")
	if not container:
		return
	for i in range(container.get_child_count()):
		play_slot(i)


func play_slot(index: int) -> void:
	var container := get_node_or_null("VFX_Slots")
	if not container:
		return
	if index < 0 or index >= container.get_child_count():
		return
	var slot := container.get_child(index) as Node3D
	if not slot:
		return
	_trigger_node_recursive(slot)
	_trigger_procedural_slot(slot.name)


func _trigger_node_recursive(node: Node) -> void:
	if node.has_method("play_aura"):
		node.play_aura()
		return
	if node.has_method("play_beam"):
		node.play_beam()
		return
	if node is AnimationPlayer:
		var anim_name := _pick_animation(node)
		if anim_name != "":
			node.stop()
			node.play(anim_name)
	elif node is GPUParticles3D or node is CPUParticles3D:
		if node.one_shot:
			node.restart()
			node.emitting = true
		elif not node.emitting:
			node.emitting = true

	for child in node.get_children():
		_trigger_node_recursive(child)


func _pick_animation(anim_player: AnimationPlayer) -> String:
	if anim_player.has_animation("Init"):
		return "Init"
	if anim_player.has_animation("start_animation"):
		return "start_animation"
	for anim_name in anim_player.get_animation_list():
		if anim_name != "RESET":
			return anim_name
	return ""


# ==============================================================================
# TINTE AZUL PARA MISIL DE HIELO (igual que Projectile.gd)
# ==============================================================================
func _apply_ice_missile_tint() -> void:
	var ice_proj := get_node_or_null("VFX_Slots/03_MisilHielo/Proyectil")
	if not ice_proj:
		return
	_tint_meshes_ice_recursive(ice_proj)


func _tint_meshes_ice_recursive(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.material_override is StandardMaterial3D:
			var dup := (mi.material_override as StandardMaterial3D).duplicate() as StandardMaterial3D
			dup.albedo_color = Color(0.4, 0.78, 2.0, dup.albedo_color.a)
			if dup.emission_enabled:
				dup.emission = Color(0.35, 0.75, 1.0)
			mi.material_override = dup
	for c in node.get_children():
		_tint_meshes_ice_recursive(c)


# ==============================================================================
# CONSTRUCCIÓN PROCEDURAL FIEL AL ESTADO ACTUAL DEL JUEGO
# ==============================================================================
func _slot_has_custom_scene(slot: Node3D) -> bool:
	return slot.has_meta("custom_vfx") and bool(slot.get_meta("custom_vfx"))


func _get_or_rebuild_proc_root(slot_name: String) -> Node3D:
	var slot := get_node_or_null("VFX_Slots/" + slot_name) as Node3D
	if not slot or _slot_has_custom_scene(slot):
		return null
	var existing := slot.get_node_or_null("ProceduralVFX")
	if existing:
		existing.queue_free()
		slot.remove_child(existing)
	var root := Node3D.new()
	root.name = "ProceduralVFX"
	slot.add_child(root)
	return root


func _build_all_procedural_slots() -> void:
	_refs.clear()
	_one_shot_timers.clear()
	_build_04_mine()
	_build_05_orbital_strike()
	_build_06_mega_laser()
	_build_07_hook()
	_build_08_bomb()
	_build_09_aura_damage()
	_build_10_cone_cast()
	_build_11_circle_cast()
	_build_12_ice_storm()
	_build_13_survival_dome()
	_build_14_meteor()
	_build_15_melee_slash()
	_build_16_choque_devastador()
	_build_17_sleep()
	_build_18_spin_ring()
	_build_19_worm_boomerang()
	_build_20_wind_wall()
	_build_21_burrow()
	_build_22_polymorph()
	_build_23_execution()
	_build_24_ascension()
	_build_25_fireball()
	_build_26_whip_summon()
	_build_27_enraizada()
	_build_28_tank_judgment()
	_build_29_healer_totems()
	_build_30_strange_dimension()
	_build_32_summoning()


# --- Helpers de materiales y geometría ---
func _mat_emissive(col: Color, alpha: float = 1.0, energy: float = 3.0, additive: bool = false, unshaded: bool = false, tex: Texture2D = null) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(col.r, col.g, col.b, alpha)
	if tex:
		m.albedo_texture = tex
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = energy
	if alpha < 0.999 or additive or tex != null:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if additive:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


func _mat_metal(col: Color, em_col: Color = Color.BLACK, em_energy: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.metallic = 0.85
	m.roughness = 0.22
	if em_energy > 0.0:
		m.emission_enabled = true
		m.emission = em_col
		m.emission_energy_multiplier = em_energy
	return m


func _make_sector_mesh(r: float, angle_deg: float, segs: int = 24) -> ArrayMesh:
	var half := deg_to_rad(angle_deg * 0.5)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(segs):
		var a1 := lerpf(-half, half, float(i) / float(segs))
		var a2 := lerpf(-half, half, float(i + 1) / float(segs))
		st.set_normal(Vector3.UP); st.add_vertex(Vector3.ZERO)
		st.set_normal(Vector3.UP); st.add_vertex(Vector3(sin(a1) * r, 0.0, cos(a1) * r))
		st.set_normal(Vector3.UP); st.add_vertex(Vector3(sin(a2) * r, 0.0, cos(a2) * r))
	return st.commit()


func _make_spike_mesh(base_w: float, h: float, rng: RandomNumberGenerator) -> ArrayMesh:
	var sides := 5
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ring_pts: Array[Vector3] = []
	for i in range(sides):
		var a := (float(i) / float(sides)) * TAU + rng.randf_range(-0.18, 0.18)
		var rad := base_w * rng.randf_range(0.75, 1.15)
		ring_pts.append(Vector3(cos(a) * rad, 0.0, sin(a) * rad))
	var tip := Vector3(rng.randf_range(-0.08, 0.08), h, rng.randf_range(-0.08, 0.08))
	for i in range(sides):
		var p1 := ring_pts[i]
		var p2 := ring_pts[(i + 1) % sides]
		var n := (p2 - p1).cross(tip - p1).normalized()
		st.set_normal(n); st.add_vertex(p1)
		st.set_normal(n); st.add_vertex(p2)
		st.set_normal(n); st.add_vertex(tip)
	return st.commit()


func _make_radial_grad(c0: Color, c1: Color, c2: Color) -> GradientTexture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	g.colors = PackedColorArray([c0, c1, c2])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.width = 128
	t.height = 128
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(0.5, 0.0)
	return t


func _make_billboard_particles(col: Color, tex: Texture2D, amount: int, lifetime: float, quad_size: float, one_shot: bool) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = amount
	p.lifetime = lifetime
	p.one_shot = one_shot
	p.explosiveness = 0.92 if one_shot else 0.0
	p.gravity = Vector3.ZERO
	var q := QuadMesh.new()
	q.size = Vector2(quad_size, quad_size)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if tex:
		m.albedo_texture = tex
	m.albedo_color = col
	p.material_override = m
	p.mesh = q
	return p


# --- 04. Mina de Proximidad (Projectile.gd) ---
func _build_04_mine() -> void:
	var root := _get_or_rebuild_proc_root("04_Mina")
	if not root:
		return
	var mine := Node3D.new()
	mine.name = "Mine3D"
	root.add_child(mine)

	var core := MeshInstance3D.new()
	var sm := SphereMesh.new(); sm.radius = 0.5; sm.height = 1.0
	core.mesh = sm
	core.material_override = _mat_emissive(Color(1.0, 0.15, 0.05), 1.0, 5.0)
	mine.add_child(core)

	var ring := MeshInstance3D.new()
	var cm := CylinderMesh.new(); cm.top_radius = 0.72; cm.bottom_radius = 0.72; cm.height = 0.06
	ring.mesh = cm
	ring.material_override = _mat_emissive(Color(1.0, 0.3, 0.1), 1.0, 3.0)
	mine.add_child(ring)

	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.15, 0.05)
	light.light_energy = 3.0
	light.omni_range = 5.0
	mine.add_child(light)
	_refs["04_mine"] = mine


# --- 05. Ataque Orbital (Projectile.gd: orbital_mine) ---
func _build_05_orbital_strike() -> void:
	var root := _get_or_rebuild_proc_root("05_AtaqueOrbital")
	if not root:
		return
	var orbit_pivot := Node3D.new()
	orbit_pivot.name = "OrbitPivot"
	root.add_child(orbit_pivot)

	var orb_r := 2.2
	for i in range(4):
		var ang := (float(i) / 4.0) * TAU
		var m_node := Node3D.new()
		m_node.position = Vector3(cos(ang) * orb_r, 0.0, sin(ang) * orb_r)
		orbit_pivot.add_child(m_node)

		var core := MeshInstance3D.new()
		var sm := SphereMesh.new(); sm.radius = 0.35; sm.height = 0.7
		core.mesh = sm
		core.material_override = _mat_emissive(Color(0.15, 0.6, 1.0), 1.0, 4.0)
		m_node.add_child(core)

		var ring := MeshInstance3D.new()
		var tm := TorusMesh.new(); tm.inner_radius = 0.5; tm.outer_radius = 0.65
		ring.mesh = tm
		ring.rotation.x = PI * 0.5
		ring.material_override = _mat_emissive(Color(0.3, 0.8, 1.0), 1.0, 2.5)
		m_node.add_child(ring)

	var light := OmniLight3D.new()
	light.light_color = Color(0.15, 0.6, 1.0)
	light.light_energy = 2.5
	light.omni_range = 5.5
	orbit_pivot.add_child(light)
	_refs["05_orbit"] = orbit_pivot


# --- 06. Mega Láser (EntityManager indicator + Projectile.gd triple beam) ---
func _build_06_mega_laser() -> void:
	var root := _get_or_rebuild_proc_root("06_MegaLaser")
	if not root:
		return

	# Indicador rojo de precarga al lado
	var ind := MeshInstance3D.new()
	var ind_box := BoxMesh.new(); ind_box.size = Vector3(0.14, 0.14, 5.2)
	ind.mesh = ind_box
	ind.position = Vector3(-0.9, -0.25, 0.0)
	ind.material_override = _mat_emissive(Color(1.0, 0.05, 0.05), 0.55, 3.0, false, true)
	root.add_child(ind)

	var beam_root := Node3D.new()
	beam_root.name = "MegaLaserBeam"
	root.add_child(beam_root)

	var beam_len := 5.2
	var glow := MeshInstance3D.new()
	var cg := CylinderMesh.new(); cg.top_radius = 0.42; cg.bottom_radius = 0.42; cg.height = beam_len
	glow.mesh = cg
	glow.rotation.x = PI * 0.5
	glow.material_override = _mat_emissive(Color(1.0, 0.22, 0.02), 0.26, 3.0, true, true)
	beam_root.add_child(glow)

	var beam := MeshInstance3D.new()
	var cb := CylinderMesh.new(); cb.top_radius = 0.24; cb.bottom_radius = 0.24; cb.height = beam_len
	beam.mesh = cb
	beam.rotation.x = PI * 0.5
	beam.material_override = _mat_emissive(Color(1.0, 0.35, 0.06), 0.85, 6.5, true, true)
	beam_root.add_child(beam)

	var core := MeshInstance3D.new()
	var cc := CylinderMesh.new(); cc.top_radius = 0.10; cc.bottom_radius = 0.10; cc.height = beam_len
	core.mesh = cc
	core.rotation.x = PI * 0.5
	core.material_override = _mat_emissive(Color(1.0, 0.98, 0.9), 1.0, 11.0, true, true)
	beam_root.add_child(core)

	# Muzzle flare en el origen (caster en z = -2.6)
	var flare := MeshInstance3D.new()
	var fq := QuadMesh.new(); fq.size = Vector2(1.4, 1.4)
	flare.mesh = fq
	flare.position = Vector3(0.0, 0.0, -2.2)
	var fmat := _mat_emissive(Color(1.0, 0.55, 0.15), 0.95, 4.0, true, true, TEX_FLARE)
	fmat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	flare.material_override = fmat
	beam_root.add_child(flare)

	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.35, 0.08)
	light.light_energy = 5.0
	light.omni_range = 6.0
	beam_root.add_child(light)

	_refs["06_beam"] = beam
	_refs["06_core"] = core
	_refs["06_flare"] = flare


# --- 07. Gancho Abisal (Projectile.gd hook) ---
func _build_07_hook() -> void:
	var root := _get_or_rebuild_proc_root("07_GanchoAbisal")
	if not root:
		return

	var chain := MeshInstance3D.new()
	var chm := CylinderMesh.new(); chm.top_radius = 0.025; chm.bottom_radius = 0.025; chm.height = 3.5
	chain.mesh = chm
	chain.rotation.x = PI * 0.5
	chain.position = Vector3(0.0, 0.0, -0.8)
	chain.material_override = _mat_emissive(Color(0.0, 0.9, 0.9), 0.5, 2.5)
	root.add_child(chain)

	var hook := Node3D.new()
	hook.position = Vector3(0.0, 0.0, 1.0)
	root.add_child(hook)

	var shaft := MeshInstance3D.new()
	var shm := CylinderMesh.new(); shm.top_radius = 0.05; shm.bottom_radius = 0.05; shm.height = 1.4
	shaft.mesh = shm
	shaft.rotation.x = PI * 0.5
	shaft.position.z = 0.35
	shaft.material_override = _mat_metal(Color(0.0, 0.7, 0.7))
	hook.add_child(shaft)

	var tip := MeshInstance3D.new()
	var tpm := CylinderMesh.new(); tpm.top_radius = 0.0; tpm.bottom_radius = 0.09; tpm.height = 0.35
	tip.mesh = tpm
	tip.rotation.x = PI * 0.5
	tip.position.z = 1.15
	tip.material_override = _mat_emissive(Color(0.0, 0.9, 0.9), 1.0, 3.5)
	hook.add_child(tip)

	for i in range(3):
		var ring := MeshInstance3D.new()
		var rm := CylinderMesh.new(); rm.top_radius = 0.12; rm.bottom_radius = 0.05; rm.height = 0.05
		ring.mesh = rm
		ring.rotation.x = PI * 0.5
		ring.position.z = 0.15 + float(i) * 0.3
		ring.material_override = _mat_metal(Color(0.0, 0.65, 0.65))
		hook.add_child(ring)

	var orb := MeshInstance3D.new()
	var om := SphereMesh.new(); om.radius = 0.11; om.height = 0.22
	orb.mesh = om
	orb.position.z = -0.35
	orb.material_override = _mat_emissive(Color(0.2, 1.0, 1.0), 1.0, 6.0)
	hook.add_child(orb)

	var light := OmniLight3D.new()
	light.light_color = Color(0.0, 0.85, 1.0)
	light.light_energy = 4.0
	light.omni_range = 4.5
	hook.add_child(light)
	_refs["07_hook"] = hook
	_refs["07_chain"] = chain


# --- 08. Lanzador de Bombas (Projectile.gd bomb + EntityMechanicsVFX bomb_explode) ---
func _build_08_bomb() -> void:
	var root := _get_or_rebuild_proc_root("08_LanzadorBombas")
	if not root:
		return

	# Marcador rojo circular en el piso (y = -1.16 porque el slot está en y = 1.2)
	var marker := Node3D.new()
	marker.position = Vector3(0.0, -1.16, 1.4)
	root.add_child(marker)

	var r3d := 2.2
	var m_ring := MeshInstance3D.new()
	var tm := TorusMesh.new(); tm.inner_radius = r3d * 0.92; tm.outer_radius = r3d
	m_ring.mesh = tm
	m_ring.material_override = _mat_emissive(Color(1.0, 0.15, 0.05), 0.75, 2.2, false, true)
	marker.add_child(m_ring)

	var m_fill := MeshInstance3D.new()
	var cm := CylinderMesh.new(); cm.top_radius = r3d * 0.88; cm.bottom_radius = r3d * 0.88; cm.height = 0.02
	m_fill.mesh = cm
	m_fill.material_override = _mat_emissive(Color(1.0, 0.15, 0.05), 0.15, 0.6, false, true)
	marker.add_child(m_fill)

	# Bomba 3D volando hacia el marcador
	var bomb := Node3D.new()
	bomb.position = Vector3(0.0, 0.6, 0.2)
	root.add_child(bomb)

	var body := MeshInstance3D.new()
	var bsm := SphereMesh.new(); bsm.radius = 0.4; bsm.height = 0.8
	body.mesh = bsm
	body.material_override = _mat_metal(Color(0.22, 0.22, 0.25))
	bomb.add_child(body)

	var glow := MeshInstance3D.new()
	var gsm := SphereMesh.new(); gsm.radius = 0.5; gsm.height = 1.0
	glow.mesh = gsm
	glow.material_override = _mat_emissive(Color(1.0, 0.4, 0.0), 0.25, 1.5)
	bomb.add_child(glow)

	var fuse := MeshInstance3D.new()
	var fm := CylinderMesh.new(); fm.top_radius = 0.03; fm.bottom_radius = 0.05; fm.height = 0.28
	fuse.mesh = fm
	fuse.position.y = 0.48
	fuse.material_override = _mat_metal(Color(0.4, 0.3, 0.2))
	bomb.add_child(fuse)

	var spark := MeshInstance3D.new()
	var spm := SphereMesh.new(); spm.radius = 0.07; spm.height = 0.14
	spark.mesh = spm
	spark.position.y = 0.65
	spark.material_override = _mat_emissive(Color(1.0, 0.72, 0.05), 1.0, 8.0)
	bomb.add_child(spark)

	# Onda de explosión one-shot
	var sw := MeshInstance3D.new()
	var swm := TorusMesh.new(); swm.inner_radius = 0.9; swm.outer_radius = 1.05
	sw.mesh = swm
	sw.position = Vector3(0.0, -1.0, 1.4)
	sw.material_override = _mat_emissive(Color(1.0, 0.4, 0.05), 0.0, 3.5, true, true)
	root.add_child(sw)

	_refs["08_bomb"] = bomb
	_refs["08_sw"] = sw


# --- 09. Aura de Vacío (EntityMechanicsVFX._build_void_aura) ---
func _build_09_aura_damage() -> void:
	var root := _get_or_rebuild_proc_root("09_AuraDeVacio")
	if not root:
		return
	var r3d := 2.6
	var ground := Node3D.new()
	ground.position.y = -1.16
	root.add_child(ground)

	# Disco void_aura.gdshader
	var disc := MeshInstance3D.new()
	var pm := PlaneMesh.new(); pm.size = Vector2(r3d * 2.1, r3d * 2.1)
	disc.mesh = pm
	var dmat := ShaderMaterial.new()
	dmat.shader = SHADER_VOID_AURA
	dmat.set_shader_parameter("core_color", Color(0.04, 0.015, 0.07, 1.0))
	dmat.set_shader_parameter("mid_color", Color(0.48, 0.12, 0.64, 1.0))
	dmat.set_shader_parameter("rim_color", Color(0.88, 0.25, 1.0, 1.0))
	dmat.set_shader_parameter("swirl_speed", 1.35)
	dmat.set_shader_parameter("intensity", 1.0)
	disc.material_override = dmat
	ground.add_child(disc)

	# Columna de humo oscuro violeta con scroll shader
	var col := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r3d * 0.7; cm.bottom_radius = r3d * 1.05; cm.height = 3.2
	cm.cap_top = false; cm.cap_bottom = false
	col.mesh = cm
	var cmat := ShaderMaterial.new()
	cmat.shader = _scroll_shader
	cmat.set_shader_parameter("albedo_texture", TEX_SMOKE)
	cmat.set_shader_parameter("scroll_speed", Vector2(0.0, -0.35))
	cmat.set_shader_parameter("uv_scale", Vector2(2.5, 1.6))
	cmat.set_shader_parameter("fade_exponent", 2.1)
	cmat.set_shader_parameter("albedo_color", Color(0.55, 0.1, 0.75, 0.5))
	col.material_override = cmat
	col.position.y = 1.6
	ground.add_child(col)

	# Partículas ascendentes violetas
	var pts := _make_billboard_particles(Color(0.65, 0.18, 0.95, 0.8), TEX_FLARE, 32, 1.7, 0.42, false)
	pts.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	pts.emission_ring_axis = Vector3.UP
	pts.emission_ring_radius = r3d * 0.9
	pts.emission_ring_inner_radius = r3d * 0.5
	pts.direction = Vector3.UP
	pts.spread = 14.0
	pts.initial_velocity_min = 0.7
	pts.initial_velocity_max = 1.5
	pts.position.y = 0.1
	pts.emitting = true
	ground.add_child(pts)

	# Pulso periódicos aura_pulse_ring
	var pulse_ring := MeshInstance3D.new()
	var prm := PlaneMesh.new(); prm.size = Vector2(r3d * 2.3, r3d * 2.3)
	pulse_ring.mesh = prm
	pulse_ring.position.y = 0.05
	var prmat := ShaderMaterial.new()
	prmat.shader = SHADER_AURA_PULSE
	prmat.set_shader_parameter("ring_color", Color(0.75, 0.2, 1.0, 1.0))
	prmat.set_shader_parameter("progress", 0.35)
	prmat.set_shader_parameter("intensity", 1.5)
	prmat.set_shader_parameter("thickness", 0.1)
	pulse_ring.material_override = prmat
	ground.add_child(pulse_ring)

	_refs["09_disc_mat"] = dmat
	_refs["09_pulse_mat"] = prmat


# --- 10. Ataque en Cono Casteable (EntityManager cone_charging + cone_fire spikes) ---
func _build_10_cone_cast() -> void:
	var root := _get_or_rebuild_proc_root("10_AtaqueEnCono")
	if not root:
		return
	var origin := Node3D.new()
	origin.position = Vector3(0.0, -1.14, -2.4)
	root.add_child(origin)

	var r3d := 5.0
	var ang := 60.0
	var cone_mesh := _make_sector_mesh(r3d, ang)

	var bg := MeshInstance3D.new()
	bg.mesh = cone_mesh
	bg.material_override = _mat_emissive(Color(1.0, 0.08, 0.02), 0.16, 0.5, false, true)
	origin.add_child(bg)

	var fill := MeshInstance3D.new()
	fill.mesh = cone_mesh
	fill.position.y = 0.02
	fill.material_override = _mat_emissive(Color(1.0, 0.45, 0.06), 0.38, 1.8, false, true)
	origin.add_child(fill)

	# Pinches de roca emergentes en anillos dentro del cono
	var spikes_root := Node3D.new()
	origin.add_child(spikes_root)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var half := deg_to_rad(ang * 0.5) * 0.92
	var rings: Array[float] = [0.22, 0.42, 0.62, 0.80, 0.95]
	var counts: Array[int] = [3, 5, 6, 8, 9]
	for ri in range(rings.size()):
		for j in range(counts[ri]):
			var f: float = (float(j) + 0.5) / float(counts[ri])
			var a: float = lerpf(-half, half, f)
			var d: float = r3d * rings[ri]
			var sp := MeshInstance3D.new()
			sp.mesh = _make_spike_mesh(rng.randf_range(0.18, 0.32), rng.randf_range(0.9, 1.45), rng)
			var smat := StandardMaterial3D.new()
			smat.albedo_color = Color(0.38, 0.30, 0.22).lerp(Color(0.52, 0.28, 0.14), rng.randf() * 0.6)
			smat.roughness = 0.95
			smat.emission_enabled = true
			smat.emission = Color(1.0, 0.42, 0.08)
			smat.emission_energy_multiplier = 0.45
			sp.material_override = smat
			sp.position = Vector3(sin(a) * d, 0.0, cos(a) * d)
			sp.rotation.y = rng.randf_range(0.0, TAU)
			spikes_root.add_child(sp)

	var fire := _make_billboard_particles(Color(1.0, 0.55, 0.12, 0.7), TEX_FIRE, 24, 0.65, 0.55, true)
	fire.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	fire.emission_box_extents = Vector3(1.5, 0.1, 2.0)
	fire.position = Vector3(0.0, 0.2, 2.6)
	fire.direction = Vector3.UP
	fire.spread = 25.0
	fire.initial_velocity_min = 0.6
	fire.initial_velocity_max = 1.6
	origin.add_child(fire)

	_refs["10_fill"] = fill
	_refs["10_spikes"] = spikes_root
	_refs["10_fire"] = fire


# --- 11. Explosión Circular (EntityManager circle_charging + FireBurstBuilder) ---
func _build_11_circle_cast() -> void:
	var root := _get_or_rebuild_proc_root("11_ExplosionCircular")
	if not root:
		return
	var r3d := 2.8
	var ground := Node3D.new()
	ground.position.y = -1.14
	root.add_child(ground)

	var disc := MeshInstance3D.new()
	var cm := CylinderMesh.new(); cm.top_radius = r3d; cm.bottom_radius = r3d; cm.height = 0.02
	disc.mesh = cm
	disc.material_override = _mat_emissive(Color(1.0, 0.16, 0.02), 0.22, 1.1, false, true)
	ground.add_child(disc)

	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new(); tm.inner_radius = r3d * 0.94; tm.outer_radius = r3d
	ring.mesh = tm
	ring.position.y = 0.02
	ring.material_override = _mat_emissive(Color(1.0, 0.35, 0.05), 0.85, 2.8, true, true)
	ground.add_child(ring)

	var core := MeshInstance3D.new()
	var sm := SphereMesh.new(); sm.radius = 0.45; sm.height = 0.9
	core.mesh = sm
	core.position.y = 0.6
	core.material_override = _mat_emissive(Color(1.0, 0.55, 0.1), 0.75, 4.0, true, true)
	ground.add_child(core)

	var burst := _make_billboard_particles(Color(1.0, 0.48, 0.08, 0.92), TEX_FIRE, 64, 0.95, 1.15, true)
	burst.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	burst.emission_sphere_radius = 0.3
	burst.direction = Vector3(0.0, 0.18, 0.0)
	burst.spread = 88.0
	burst.initial_velocity_min = 2.6
	burst.initial_velocity_max = 4.6
	burst.position.y = 0.15
	ground.add_child(burst)

	var sparks := _make_billboard_particles(Color(1.0, 0.78, 0.25, 0.95), TEX_SPARKS, 42, 0.95, 0.38, true)
	sparks.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	sparks.emission_sphere_radius = 0.25
	sparks.direction = Vector3(0.0, 0.2, 0.0)
	sparks.spread = 88.0
	sparks.initial_velocity_min = 3.2
	sparks.initial_velocity_max = 5.4
	sparks.position.y = 0.18
	ground.add_child(sparks)

	_refs["11_core"] = core
	_refs["11_burst"] = burst
	_refs["11_sparks"] = sparks


# --- 12. Tormenta de Hielo (EntityManager ice_storm_deploy) ---
func _build_12_ice_storm() -> void:
	var root := _get_or_rebuild_proc_root("12_TormentaDeHielo")
	if not root:
		return
	var r3d := 2.7
	var ground := Node3D.new()
	ground.position.y = -1.14
	root.add_child(ground)

	var disc := MeshInstance3D.new()
	var cm := CylinderMesh.new(); cm.top_radius = r3d; cm.bottom_radius = r3d; cm.height = 0.03
	disc.mesh = cm
	disc.material_override = _mat_emissive(Color(0.4, 0.8, 1.0), 0.3, 1.1)
	ground.add_child(disc)

	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new(); tm.inner_radius = r3d - 0.14; tm.outer_radius = r3d
	ring.mesh = tm
	ring.position.y = 0.03
	ring.material_override = _mat_emissive(Color(0.7, 0.95, 1.0), 0.85, 3.0)
	ground.add_child(ring)

	# Estalactitas cayendo (CPUParticles3D con CylinderMesh cónico)
	var spikes := CPUParticles3D.new()
	spikes.amount = 36
	spikes.lifetime = 0.7
	spikes.randomness = 0.5
	spikes.position.y = 3.6
	spikes.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	spikes.emission_box_extents = Vector3(r3d * 0.75, 0.1, r3d * 0.75)
	spikes.direction = Vector3(0.0, -1.0, 0.0)
	spikes.spread = 3.0
	spikes.initial_velocity_min = 5.5
	spikes.initial_velocity_max = 8.5
	spikes.gravity = Vector3(0.0, -8.0, 0.0)
	var spm := CylinderMesh.new(); spm.top_radius = 0.08; spm.bottom_radius = 0.0; spm.height = 0.65
	spm.material = _mat_emissive(Color(0.85, 0.95, 1.0), 0.92, 2.2, false, true)
	spikes.mesh = spm
	spikes.emitting = true
	ground.add_child(spikes)

	# Niebla gélida
	var fog := CPUParticles3D.new()
	fog.amount = 20
	fog.lifetime = 1.3
	fog.position.y = 0.25
	fog.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	fog.emission_box_extents = Vector3(r3d * 0.75, 0.08, r3d * 0.75)
	fog.direction = Vector3.UP
	fog.spread = 45.0
	fog.initial_velocity_min = 0.2
	fog.initial_velocity_max = 0.55
	fog.gravity = Vector3(0.0, 0.1, 0.0)
	var fsm := SphereMesh.new(); fsm.radius = 0.28; fsm.height = 0.28
	fsm.material = _mat_emissive(Color(0.6, 0.85, 1.0), 0.2, 0.6, false, true)
	fog.mesh = fsm
	fog.emitting = true
	ground.add_child(fog)


# --- 13. Domo de Supervivencia (EntityMechanicsVFX survival_dome) ---
func _build_13_survival_dome() -> void:
	var root := _get_or_rebuild_proc_root("13_DomoSupervivencia")
	if not root:
		return
	var ground := Node3D.new()
	ground.position.y = -1.16
	root.add_child(ground)

	# Disco rojo de peligro exterior
	var danger := MeshInstance3D.new()
	var dm := CylinderMesh.new(); dm.top_radius = 3.6; dm.bottom_radius = 3.6; dm.height = 0.015
	danger.mesh = dm
	danger.material_override = _mat_emissive(Color(1.0, 0.12, 0.02), 0.22, 1.4, false, true)
	ground.add_child(danger)

	# Domo seguro dorado desplazado un poco hacia adelante
	var safe := Node3D.new()
	safe.position = Vector3(0.0, 0.02, 0.6)
	ground.add_child(safe)

	var safe_r := 1.75
	var outer := MeshInstance3D.new()
	var hm := SphereMesh.new(); hm.radius = safe_r; hm.height = safe_r * 1.6; hm.is_hemisphere = true
	outer.mesh = hm
	outer.position.y = -hm.get_aabb().position.y
	var hmat := ShaderMaterial.new()
	hmat.shader = SHADER_DOME_FIELD
	hmat.set_shader_parameter("deep_color", Color(0.5, 0.22, 0.02, 1.0))
	hmat.set_shader_parameter("base_color", Color(1.0, 0.68, 0.14, 1.0))
	hmat.set_shader_parameter("rim_color", Color(1.0, 0.95, 0.7, 1.0))
	hmat.set_shader_parameter("alpha_scale", 1.0)
	hmat.set_shader_parameter("noise_scale", 7.0)
	hmat.set_shader_parameter("base_alpha", 0.22)
	hmat.set_shader_parameter("intensity", 1.0)
	outer.material_override = hmat
	safe.add_child(outer)

	var disc := MeshInstance3D.new()
	var dpm := PlaneMesh.new(); dpm.size = Vector2(safe_r * 2.05, safe_r * 2.05)
	disc.mesh = dpm
	disc.position.y = 0.03
	var gmat := ShaderMaterial.new()
	gmat.shader = SHADER_VOID_AURA
	gmat.set_shader_parameter("core_color", Color(1.0, 0.9, 0.55, 1.0))
	gmat.set_shader_parameter("mid_color", Color(1.0, 0.6, 0.1, 1.0))
	gmat.set_shader_parameter("rim_color", Color(1.0, 0.85, 0.35, 1.0))
	gmat.set_shader_parameter("swirl_speed", 1.1)
	gmat.set_shader_parameter("intensity", 0.85)
	disc.material_override = gmat
	safe.add_child(disc)

	var embers := _make_billboard_particles(Color(1.0, 0.78, 0.25, 0.75), TEX_FLARE, 24, 1.8, 0.3, false)
	embers.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	embers.emission_ring_axis = Vector3.UP
	embers.emission_ring_radius = safe_r * 0.85
	embers.emission_ring_inner_radius = safe_r * 0.35
	embers.direction = Vector3.UP
	embers.spread = 16.0
	embers.initial_velocity_min = 0.45
	embers.initial_velocity_max = 1.0
	embers.emitting = true
	safe.add_child(embers)

	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.78, 0.3)
	light.light_energy = 3.5
	light.omni_range = 4.5
	light.position.y = 1.0
	safe.add_child(light)

	_refs["13_dome_mat"] = hmat


# --- 14. Lluvia de Meteoritos (BossActionHandler meteor + MeteorZoneVisual) ---
func _build_14_meteor() -> void:
	var root := _get_or_rebuild_proc_root("14_LluviaMeteoritos")
	if not root:
		return
	var ground := Node3D.new()
	ground.position.y = -1.14
	root.add_child(ground)

	var r3d := 2.3
	# Anillo + disco de aviso y zona ardiente
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new(); tm.inner_radius = r3d * 0.9; tm.outer_radius = r3d
	ring.mesh = tm
	ring.material_override = _mat_emissive(Color(1.0, 0.4, 0.05), 0.8, 2.6, false, true)
	ground.add_child(ring)

	var fill := MeshInstance3D.new()
	var cm := CylinderMesh.new(); cm.top_radius = r3d * 0.88; cm.bottom_radius = r3d * 0.88; cm.height = 0.02
	fill.mesh = cm
	fill.material_override = _mat_emissive(Color(0.95, 0.32, 0.06), 0.25, 1.0, false, true)
	ground.add_child(fill)

	# Meteorito 3D cayendo
	var meteor := Node3D.new()
	meteor.position = Vector3(0.0, 3.2, 0.0)
	ground.add_child(meteor)

	var rock := MeshInstance3D.new()
	var sm := SphereMesh.new(); sm.radius = 0.65; sm.height = 1.25
	rock.mesh = sm
	var rmat := StandardMaterial3D.new()
	rmat.albedo_color = Color(0.18, 0.13, 0.1)
	rmat.roughness = 0.95
	rmat.emission_enabled = true
	rmat.emission = Color(1.0, 0.4, 0.05)
	rmat.emission_energy_multiplier = 0.8
	rock.material_override = rmat
	rock.scale = Vector3(1.15, 0.9, 1.0)
	meteor.add_child(rock)

	var fire := _make_billboard_particles(Color(1.0, 0.45, 0.08, 0.95), TEX_FIRE, 36, 0.55, 0.72, false)
	fire.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	fire.emission_sphere_radius = 0.5
	fire.direction = Vector3.UP
	fire.spread = 22.0
	fire.initial_velocity_min = 1.2
	fire.initial_velocity_max = 2.8
	fire.emitting = true
	meteor.add_child(fire)

	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.45, 0.1)
	light.light_energy = 4.0
	light.omni_range = 5.5
	meteor.add_child(light)

	var impact_burst := _make_billboard_particles(Color(1.0, 0.52, 0.1, 0.95), TEX_SPARKS, 42, 0.7, 0.42, true)
	impact_burst.direction = Vector3.UP
	impact_burst.spread = 160.0
	impact_burst.gravity = Vector3(0.0, -4.0, 0.0)
	impact_burst.initial_velocity_min = 1.5
	impact_burst.initial_velocity_max = 4.8
	impact_burst.position.y = 0.15
	ground.add_child(impact_burst)

	_refs["14_meteor"] = meteor
	_refs["14_ring"] = ring
	_refs["14_burst"] = impact_burst


# --- 15. Hachazo Melee (MeleeSlashVisual.gd) ---
func _build_15_melee_slash() -> void:
	var root := _get_or_rebuild_proc_root("15_HachazoMelee")
	if not root:
		return
	var origin := Node3D.new()
	origin.position = Vector3(0.0, -1.05, -1.6)
	root.add_child(origin)

	var arc := MeshInstance3D.new()
	arc.mesh = _make_sector_mesh(3.2, 120.0, 24)
	arc.material_override = _mat_emissive(Color(1.0, 0.25, 0.05), 0.32, 1.8, false, true)
	origin.add_child(arc)

	var slash_flash := MeshInstance3D.new()
	slash_flash.mesh = _make_sector_mesh(3.35, 120.0, 24)
	slash_flash.position.y = 0.04
	slash_flash.material_override = _mat_emissive(Color(1.0, 0.85, 0.2), 0.0, 4.5, true, true)
	origin.add_child(slash_flash)

	var burst := _make_billboard_particles(Color(1.0, 0.75, 0.2, 0.9), TEX_SPARKS, 22, 0.38, 0.32, true)
	burst.direction = Vector3(0.0, 0.1, 1.0)
	burst.spread = 60.0
	burst.initial_velocity_min = 3.0
	burst.initial_velocity_max = 6.5
	burst.position = Vector3(0.0, 0.3, 0.5)
	origin.add_child(burst)

	_refs["15_flash_mat"] = slash_flash.material_override
	_refs["15_burst"] = burst


# --- 16. Choque Devastador (EntityMechanicsVFX choque_devastador) ---
func _build_16_choque_devastador() -> void:
	var root := _get_or_rebuild_proc_root("16_ChoqueDevastador")
	if not root:
		return
	var marker := Node3D.new()
	marker.position = Vector3(0.0, -1.14, 0.0)
	root.add_child(marker)

	var w := 2.4
	var l := 5.2
	var box := MeshInstance3D.new()
	var bm := BoxMesh.new(); bm.size = Vector3(w, 0.02, l)
	box.mesh = bm
	box.material_override = _mat_emissive(Color(1.0, 0.15, 0.05), 0.26, 2.0, false, true)
	marker.add_child(box)

	var bmat := _mat_emissive(Color(1.0, 0.32, 0.1), 0.75, 3.0, false, true)
	for side in [-1.0, 1.0]:
		var edge := MeshInstance3D.new()
		var em := BoxMesh.new(); em.size = Vector3(0.06, 0.03, l)
		edge.mesh = em; edge.material_override = bmat
		edge.position = Vector3(side * w * 0.5, 0.02, 0.0)
		marker.add_child(edge)
	for end_z in [-1.0, 1.0]:
		var cap := MeshInstance3D.new()
		var cm := BoxMesh.new(); cm.size = Vector3(w, 0.03, 0.06)
		cap.mesh = cm; cap.material_override = bmat
		cap.position = Vector3(0.0, 0.02, end_z * l * 0.5)
		marker.add_child(cap)

	# Flecha direccional en +Z
	for side in [-1.0, 1.0]:
		var wing := MeshInstance3D.new()
		var wm := BoxMesh.new(); wm.size = Vector3(1.1, 0.03, 0.16)
		wing.mesh = wm; wing.material_override = bmat
		wing.position = Vector3(side * 0.45, 0.03, l * 0.5 + 0.35)
		wing.rotation.y = side * 0.58
		marker.add_child(wing)

	# Estela naranja detrás del caster
	var trail := _make_billboard_particles(Color(1.0, 0.45, 0.1, 0.8), TEX_FIRE, 24, 0.55, 0.48, false)
	trail.position = Vector3(0.0, 0.0, -2.0)
	trail.direction = Vector3(0.0, 0.1, -1.0)
	trail.spread = 20.0
	trail.initial_velocity_min = 0.8
	trail.initial_velocity_max = 2.0
	trail.emitting = true
	root.add_child(trail)

	var sw := MeshInstance3D.new()
	var swm := TorusMesh.new(); swm.inner_radius = 0.45; swm.outer_radius = 0.58
	sw.mesh = swm
	sw.position = Vector3(0.0, -0.5, 2.4)
	sw.material_override = _mat_emissive(Color(1.0, 0.45, 0.1), 0.0, 4.0, true, true)
	root.add_child(sw)

	_refs["16_box_mat"] = box.material_override
	_refs["16_sw"] = sw


# --- 17. Sueño Inducido (BossActionHandler sleep_cast + SleepAuraVisual) ---
func _build_17_sleep() -> void:
	var root := _get_or_rebuild_proc_root("17_SuenoInducido")
	if not root:
		return

	var orb := Node3D.new()
	orb.position = Vector3(0.0, 0.0, 0.0)
	root.add_child(orb)

	var core := MeshInstance3D.new()
	var sm := SphereMesh.new(); sm.radius = 0.32; sm.height = 0.64
	core.mesh = sm
	core.material_override = _mat_emissive(Color(0.85, 0.45, 1.0), 0.92, 4.0, false, true)
	orb.add_child(core)

	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new(); tm.inner_radius = 0.42; tm.outer_radius = 0.52
	ring.mesh = tm
	ring.rotation_degrees.x = 90.0
	ring.material_override = _mat_emissive(Color(1.0, 0.65, 1.0), 0.9, 3.2, false, true)
	orb.add_child(ring)

	var light := OmniLight3D.new()
	light.light_color = Color(0.75, 0.4, 1.0)
	light.light_energy = 2.0
	light.omni_range = 4.0
	orb.add_child(light)

	# Aura violeta alrededor del DummyTarget (z = +2.6)
	var aura := MeshInstance3D.new()
	var atm := TorusMesh.new(); atm.inner_radius = 1.0; atm.outer_radius = 1.15
	aura.mesh = atm
	aura.position = Vector3(0.0, -0.3, 2.6)
	aura.material_override = _mat_emissive(Color(0.8, 0.45, 1.0), 0.6, 2.5, true, true)
	root.add_child(aura)

	_refs["17_orb"] = orb
	_refs["17_ring"] = ring
	_refs["17_aura"] = aura


# --- 18. Giro de Lillia (Projectile.gd spin_ring: esfera violeta giratoria) ---
func _build_18_spin_ring() -> void:
	var root := _get_or_rebuild_proc_root("18_GiroDeLillia")
	if not root:
		return
	var pivot := Node3D.new()
	root.add_child(pivot)

	var orb := MeshInstance3D.new()
	var sm := SphereMesh.new(); sm.radius = 0.48; sm.height = 0.96
	orb.mesh = sm
	orb.position = Vector3(2.1, 0.0, 0.0)
	orb.material_override = _mat_emissive(Color(0.9, 0.2, 1.0), 1.0, 3.2)
	pivot.add_child(orb)

	# Guía tenue del radio orbital
	var guide := MeshInstance3D.new()
	var gtm := TorusMesh.new(); gtm.inner_radius = 2.06; gtm.outer_radius = 2.12
	guide.mesh = gtm
	guide.position.y = -0.35
	guide.material_override = _mat_emissive(Color(0.9, 0.2, 1.0), 0.25, 1.4, true, true)
	root.add_child(guide)

	_refs["18_pivot"] = pivot


# --- 19. Gusanos Bumerán (WormVisual.gd: 3 gusanos de 9 esferas verdes ondulando) ---
func _build_19_worm_boomerang() -> void:
	var root := _get_or_rebuild_proc_root("19_GusanosBumeran")
	if not root:
		return
	var mat := _mat_emissive(Color(0.2, 1.0, 0.35), 1.0, 3.0)
	var sm := SphereMesh.new(); sm.radius = 0.14; sm.height = 0.28
	var worms: Array = []
	var angles: Array[float] = [-0.42, 0.0, 0.42]
	for wi in range(3):
		var w_root := Node3D.new()
		w_root.position = Vector3(0.0, 0.0, -2.0)
		w_root.rotation.y = angles[wi]
		root.add_child(w_root)
		var segs: Array[MeshInstance3D] = []
		for si in range(9):
			var seg := MeshInstance3D.new()
			seg.mesh = sm
			seg.material_override = mat
			seg.position = Vector3(0.0, 0.0, 2.2 - float(si) * 0.26)
			w_root.add_child(seg)
			segs.append(seg)
		worms.append({"root": w_root, "segs": segs, "idx": wi})
	_refs["19_worms"] = worms


# --- 20. Aluvión de Viento (WindWallVisual.gd: pared celeste BoxMesh) ---
func _build_20_wind_wall() -> void:
	var root := _get_or_rebuild_proc_root("20_AluvionDeViento")
	if not root:
		return
	var sheet := MeshInstance3D.new()
	var bm := BoxMesh.new(); bm.size = Vector3(3.4, 2.2, 0.18)
	sheet.mesh = bm
	sheet.material_override = _mat_emissive(Color(0.82, 0.97, 1.0), 0.55, 1.8)
	root.add_child(sheet)
	_refs["20_sheet"] = sheet


# --- 21. Zambullida Telúrica (BurrowVisual.gd: disco + anillo marrón/naranja) ---
func _build_21_burrow() -> void:
	var root := _get_or_rebuild_proc_root("21_ZambullidaTelurica")
	if not root:
		return
	var ground := Node3D.new()
	ground.position.y = -1.14
	root.add_child(ground)

	var r3d := 2.4
	var disc := MeshInstance3D.new()
	var cm := CylinderMesh.new(); cm.top_radius = r3d; cm.bottom_radius = r3d; cm.height = 0.02
	disc.mesh = cm
	disc.material_override = _mat_emissive(Color(0.65, 0.34, 0.12), 0.34, 1.1, false, true)
	ground.add_child(disc)

	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new(); tm.inner_radius = r3d * 0.94; tm.outer_radius = r3d
	ring.mesh = tm
	ring.position.y = 0.04
	ring.material_override = _mat_emissive(Color(0.9, 0.48, 0.12), 0.8, 2.2, false, true)
	ground.add_child(ring)

	# Grietas radiales 3D simples en el suelo
	var cmat := _mat_emissive(Color(0.32, 0.18, 0.08), 0.9, 0.4)
	for i in range(7):
		var a := (float(i) / 7.0) * TAU + 0.2
		var cr := MeshInstance3D.new()
		var cbm := BoxMesh.new(); cbm.size = Vector3(0.08, 0.04, r3d * 0.9)
		cr.mesh = cbm; cr.material_override = cmat
		cr.position = Vector3(sin(a) * r3d * 0.45, 0.03, cos(a) * r3d * 0.45)
		cr.rotation.y = a
		ground.add_child(cr)

	var dirt := CPUParticles3D.new()
	dirt.amount = 20
	dirt.lifetime = 0.65
	dirt.one_shot = true
	dirt.explosiveness = 0.9
	dirt.direction = Vector3.UP
	dirt.spread = 65.0
	dirt.gravity = Vector3(0.0, -7.5, 0.0)
	dirt.initial_velocity_min = 2.2
	dirt.initial_velocity_max = 4.5
	var dbox := BoxMesh.new(); dbox.size = Vector3(0.16, 0.16, 0.16)
	dbox.material = _mat_metal(Color(0.45, 0.28, 0.14))
	dirt.mesh = dbox
	dirt.position.y = 0.1
	ground.add_child(dirt)

	_refs["21_ring"] = ring
	_refs["21_dirt"] = dirt


# --- 22. Polimorfia (Projectile.gd polymorph: cubo celeste giratorio) ---
func _build_22_polymorph() -> void:
	var root := _get_or_rebuild_proc_root("22_Polimorfia")
	if not root:
		return
	var cube := MeshInstance3D.new()
	var bm := BoxMesh.new(); bm.size = Vector3(0.65, 0.65, 0.65)
	cube.mesh = bm
	cube.material_override = _mat_emissive(Color(0.2, 0.8, 1.0), 0.9, 3.0)
	root.add_child(cube)

	var light := OmniLight3D.new()
	light.light_color = Color(0.2, 0.8, 1.0)
	light.light_energy = 2.4
	light.omni_range = 4.5
	cube.add_child(light)
	_refs["22_cube"] = cube


# --- 23. Ejecución Directa (BossActionHandler death_mark + Projectile.gd execution skull) ---
func _build_23_execution() -> void:
	var root := _get_or_rebuild_proc_root("23_EjecucionDirecta")
	if not root:
		return

	# Calavera ejecutora viajando hacia el target
	var skull := Node3D.new()
	skull.scale = Vector3(1.1, 1.1, 1.1)
	root.add_child(skull)

	var bone_mat := _mat_emissive(Color(0.76, 0.72, 0.66), 0.95, 1.8, false, true)
	bone_mat.emission = Color(0.75, 0.55, 0.9)
	var cranium := MeshInstance3D.new()
	var csm := SphereMesh.new(); csm.radius = 0.34; csm.height = 0.7
	cranium.mesh = csm; cranium.material_override = bone_mat
	skull.add_child(cranium)

	var eye_mat := StandardMaterial3D.new()
	eye_mat.albedo_color = Color(0.0, 0.0, 0.0, 0.95)
	eye_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for side in [-1.0, 1.0]:
		var eye := MeshInstance3D.new()
		var esm := SphereMesh.new(); esm.radius = 0.1; esm.height = 0.2
		eye.mesh = esm; eye.material_override = eye_mat
		eye.position = Vector3(0.11 * side, 0.03, 0.24)
		cranium.add_child(eye)

	var jaw := MeshInstance3D.new()
	var jbm := BoxMesh.new(); jbm.size = Vector3(0.52, 0.14, 0.3)
	jaw.mesh = jbm; jaw.material_override = bone_mat
	jaw.position = Vector3(0.0, -0.3, 0.0)
	skull.add_child(jaw)

	var light := OmniLight3D.new()
	light.light_color = Color(0.65, 0.45, 0.95)
	light.light_energy = 2.5
	light.omni_range = 4.5
	skull.add_child(light)

	# Marca de muerte sobre el DummyTarget (z = +2.6)
	var mark := Node3D.new()
	mark.position = Vector3(0.0, 1.0, 2.6)
	root.add_child(mark)

	var m_ring := MeshInstance3D.new()
	var mtm := TorusMesh.new(); mtm.inner_radius = 0.42; mtm.outer_radius = 0.52
	m_ring.mesh = mtm
	m_ring.rotation_degrees.x = 90.0
	m_ring.material_override = _mat_emissive(Color(1.0, 0.2, 0.12), 0.85, 3.2, false, true)
	mark.add_child(m_ring)

	_refs["23_skull"] = skull
	_refs["23_mark_ring"] = m_ring


# --- 24. Ascensión Telúrica (BossActionHandler ascension_leap + impact) ---
func _build_24_ascension() -> void:
	var root := _get_or_rebuild_proc_root("24_AscensionTelurica")
	if not root:
		return
	var ground := Node3D.new()
	ground.position.y = -1.14
	root.add_child(ground)

	var r3d := 2.4
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new(); tm.inner_radius = r3d * 0.92; tm.outer_radius = r3d
	ring.mesh = tm
	ring.material_override = _mat_emissive(Color(0.3, 0.75, 1.0), 0.9, 3.0, false, true)
	ground.add_child(ring)

	var fill := MeshInstance3D.new()
	var cm := CylinderMesh.new(); cm.top_radius = r3d * 0.9; cm.bottom_radius = r3d * 0.9; cm.height = 0.02
	fill.mesh = cm
	fill.material_override = _mat_emissive(Color(0.3, 0.7, 1.0), 0.18, 1.2, false, true)
	ground.add_child(fill)

	var sw := MeshInstance3D.new()
	var swm := TorusMesh.new(); swm.inner_radius = r3d * 0.82; swm.outer_radius = r3d
	sw.mesh = swm
	sw.position.y = 0.05
	sw.material_override = _mat_emissive(Color(0.5, 0.85, 1.0), 0.0, 3.5, true, true)
	ground.add_child(sw)

	_refs["24_ring"] = ring
	_refs["24_sw"] = sw


# --- 25. Bola de Fuego Dinámica (FireballSunVisual.gd: disco radial + rayos zigzag + chispas) ---
func _build_25_fireball() -> void:
	var root := _get_or_rebuild_proc_root("25_BolaDeFuego")
	if not root:
		return
	var r3d := 1.1
	var sun := Node3D.new()
	sun.position.y = 0.4
	root.add_child(sun)

	# Rayos zigzag de fuego
	var rays := Node3D.new()
	sun.add_child(rays)
	var ray_mat := StandardMaterial3D.new()
	ray_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ray_mat.vertex_color_use_as_albedo = true
	ray_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ray_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	ray_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	var rng := RandomNumberGenerator.new()
	rng.seed = 9010
	for i in range(24):
		var az := (float(i) / 24.0) * TAU + rng.randf_range(-0.25, 0.25)
		var el := asin(rng.randf_range(-0.9, 0.9))
		var dir := Vector3(cos(az) * cos(el), sin(el), sin(az) * cos(el)).normalized()
		var wrap := Node3D.new()
		wrap.quaternion = Quaternion(Vector3.UP, dir)
		rays.add_child(wrap)
		var mi := MeshInstance3D.new()
		mi.mesh = _make_sun_bolt_mesh(r3d * rng.randf_range(1.1, 1.8), r3d * 0.16, rng)
		mi.material_override = ray_mat
		wrap.add_child(mi)

	# Disco solar billboard
	var disc := MeshInstance3D.new()
	var dq := QuadMesh.new(); dq.size = Vector2(r3d * 2.6, r3d * 2.6)
	disc.mesh = dq
	var dmat := _mat_emissive(Color(1.0, 0.8, 0.32), 0.95, 2.0, true, true)
	dmat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	dmat.albedo_texture = _make_radial_grad(Color(1.0, 0.98, 0.86, 1.0), Color(1.0, 0.65, 0.12, 0.75), Color(1.0, 0.18, 0.0, 0.0))
	disc.material_override = dmat
	sun.add_child(disc)

	# Halo aditivo
	var halo := MeshInstance3D.new()
	var hq := QuadMesh.new(); hq.size = Vector2(r3d * 5.2, r3d * 5.2)
	halo.mesh = hq
	var hmat := _mat_emissive(Color(1.0, 0.5, 0.1), 0.55, 1.5, true, true)
	hmat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	hmat.albedo_texture = _make_radial_grad(Color(1.0, 0.8, 0.35, 0.85), Color(1.0, 0.4, 0.05, 0.35), Color(1.0, 0.1, 0.0, 0.0))
	halo.material_override = hmat
	sun.add_child(halo)

	var flares := _make_billboard_particles(Color(1.0, 0.72, 0.25, 0.9), TEX_SPARKS, 28, 1.0, 0.35, false)
	flares.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	flares.emission_sphere_radius = r3d * 0.65
	flares.direction = Vector3.UP
	flares.spread = 180.0
	flares.initial_velocity_min = 0.8
	flares.initial_velocity_max = 2.0
	flares.emitting = true
	sun.add_child(flares)

	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.58, 0.18)
	light.light_energy = 4.2
	light.omni_range = 6.5
	sun.add_child(light)

	_refs["25_rays"] = rays
	_refs["25_disc"] = disc


func _make_sun_bolt_mesh(length: float, half_w: float, rng: RandomNumberGenerator) -> ArrayMesh:
	var steps := 6
	var lat: Array[float] = []
	var j := 0.0
	for i in range(steps + 1):
		j = j * 0.35 + rng.randf_range(-1.0, 1.0) * 0.75
		lat.append(j)
	var mesh := ArrayMesh.new()
	for axis in range(2):
		var verts := PackedVector3Array()
		var cols := PackedColorArray()
		for i in range(steps + 1):
			var f := float(i) / float(steps)
			var w := half_w * pow(1.0 - f, 0.75) + 0.004
			var x := lat[i] * maxf(half_w * 2.2, length * 0.05)
			var y := length * f
			var col := Color(1.0, 0.95, 0.65, 1.0).lerp(Color(1.0, 0.2, 0.0, 0.0), f)
			if axis == 0:
				verts.append(Vector3(x - w, y, 0.0)); verts.append(Vector3(x + w, y, 0.0))
			else:
				verts.append(Vector3(0.0, y, x - w)); verts.append(Vector3(0.0, y, x + w))
			cols.append(col); cols.append(col)
		var idx := PackedInt32Array()
		for i in range(steps):
			var v0 := i * 2
			idx.append_array([v0, v0 + 1, v0 + 3, v0, v0 + 3, v0 + 2])
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = verts
		arr[Mesh.ARRAY_COLOR] = cols
		arr[Mesh.ARRAY_INDEX] = idx
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return mesh


# --- 26. Látigo Dominante (WhipSummonVisual.gd: cinta Bezier + impacto spark/torus) ---
func _build_26_whip_summon() -> void:
	var root := _get_or_rebuild_proc_root("26_LatigoDominante")
	if not root:
		return

	var ribbon := MeshInstance3D.new()
	ribbon.material_override = _mat_emissive(Color(1.0, 0.82, 0.28), 0.95, 5.5, true, true, TEX_THUNDER)
	ribbon.mesh = _build_whip_ribbon_mesh(0.65)
	root.add_child(ribbon)

	var flash := MeshInstance3D.new()
	var fq := QuadMesh.new(); fq.size = Vector2(1.8, 1.8)
	flash.mesh = fq
	flash.position = Vector3(0.0, 0.0, 2.6)
	var fmat := _mat_emissive(Color(1.0, 0.92, 0.45), 0.85, 5.0, true, true, TEX_SPARK_HIT)
	fmat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	flash.material_override = fmat
	root.add_child(flash)

	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new(); tm.inner_radius = 0.45; tm.outer_radius = 0.6
	ring.mesh = tm
	ring.position = Vector3(0.0, 0.0, 2.6)
	ring.material_override = _mat_emissive(Color(1.0, 0.7, 0.2), 0.7, 4.5, true, true)
	root.add_child(ring)

	_refs["26_ribbon"] = ribbon
	_refs["26_flash"] = flash
	_refs["26_ring"] = ring


func _build_whip_ribbon_mesh(phase_t: float) -> ArrayMesh:
	var p0 := Vector3(0.0, 0.2, -2.6)
	var p_tgt := Vector3(0.0, 0.0, 2.6)
	var c1 := Vector3(1.4, 2.2, -1.0)
	var c2 := Vector3(0.9, 1.8, 1.0)
	var segs := 24
	var pts: Array[Vector3] = []
	for i in range(segs + 1):
		var u := float(i) / float(segs)
		var pt := pow(1.0 - u, 3.0) * p0 + 3.0 * pow(1.0 - u, 2.0) * u * c1 + 3.0 * (1.0 - u) * u * u * c2 + u * u * u * p_tgt
		if i > 0 and i < segs:
			pt.x += sin(u * PI * 2.5 - phase_t * 10.0) * 0.28 * (1.0 - u)
		pts.append(pt)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cam_dir := Vector3(0.0, 0.8, 0.6).normalized()
	for i in range(segs):
		var u1 := float(i) / float(segs)
		var u2 := float(i + 1) / float(segs)
		var tang := (pts[i + 1] - pts[i]).normalized()
		var side := tang.cross(cam_dir).normalized()
		if side.length_squared() < 0.001:
			side = Vector3.RIGHT
		var w1 := lerpf(0.32, 0.12, u1)
		var w2 := lerpf(0.32, 0.12, u2)
		var a1 := pts[i] + side * w1; var b1 := pts[i] - side * w1
		var a2 := pts[i + 1] + side * w2; var b2 := pts[i + 1] - side * w2
		st.set_uv(Vector2(u1, 0.0)); st.add_vertex(a1)
		st.set_uv(Vector2(u2, 0.0)); st.add_vertex(a2)
		st.set_uv(Vector2(u1, 1.0)); st.add_vertex(b1)
		st.set_uv(Vector2(u1, 1.0)); st.add_vertex(b1)
		st.set_uv(Vector2(u2, 0.0)); st.add_vertex(a2)
		st.set_uv(Vector2(u2, 1.0)); st.add_vertex(b2)
	return st.commit()


# --- 27. Enraizada (EnraizadaVisual.gd: disco tierra + aro verde + 5 raíces curvas 3D) ---
func _build_27_enraizada() -> void:
	var root := _get_or_rebuild_proc_root("27_Enraizada")
	if not root:
		return
	var ground := Node3D.new()
	ground.position.y = -1.14
	root.add_child(ground)

	var r3d := 2.1
	var disc := MeshInstance3D.new()
	var cm := CylinderMesh.new(); cm.top_radius = r3d; cm.bottom_radius = r3d; cm.height = 0.02
	disc.mesh = cm
	disc.material_override = _mat_emissive(Color(0.24, 0.15, 0.06), 0.45, 0.6, false, true)
	ground.add_child(disc)

	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new(); tm.inner_radius = r3d * 0.92; tm.outer_radius = r3d
	ring.mesh = tm
	ring.position.y = 0.03
	ring.material_override = _mat_emissive(Color(0.5, 0.88, 0.22), 0.85, 2.8, false, true)
	ground.add_child(ring)

	var roots_node := Node3D.new()
	ground.add_child(roots_node)
	var rmat := _mat_emissive(Color(0.30, 0.62, 0.16), 0.98, 1.5, false, true)
	for i in range(6):
		var ang := (float(i) / 6.0) * TAU
		var mi := MeshInstance3D.new()
		mi.mesh = _build_root_ribbon_mesh(ang, r3d * 0.72, 2.2)
		mi.material_override = rmat
		roots_node.add_child(mi)

	_refs["27_roots"] = roots_node
	_refs["27_ring"] = ring


func _build_root_ribbon_mesh(ang: float, spread_r: float, height: float) -> ArrayMesh:
	var segs := 10
	var pts: Array[Vector3] = []
	var base := Vector3(cos(ang) * spread_r, 0.0, sin(ang) * spread_r)
	var tip := Vector3(cos(ang + 0.6) * 0.38, height, sin(ang + 0.6) * 0.38)
	for i in range(segs + 1):
		var u := float(i) / float(segs)
		var p := base.lerp(tip, u)
		p.y = height * sin(u * PI * 0.52)
		p.x += sin(u * 5.0 + ang) * 0.14
		pts.append(p)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cam_dir := Vector3(0.0, 0.6, 0.8).normalized()
	for i in range(segs):
		var u1 := float(i) / float(segs)
		var u2 := float(i + 1) / float(segs)
		var tang := (pts[i + 1] - pts[i]).normalized()
		var side := tang.cross(cam_dir).normalized()
		if side.length_squared() < 0.001:
			side = Vector3.RIGHT
		var w1 := lerpf(0.18, 0.025, u1)
		var w2 := lerpf(0.18, 0.025, u2)
		st.add_vertex(pts[i] + side * w1); st.add_vertex(pts[i + 1] + side * w2); st.add_vertex(pts[i] - side * w1)
		st.add_vertex(pts[i] - side * w1); st.add_vertex(pts[i + 1] + side * w2); st.add_vertex(pts[i + 1] - side * w2)
	return st.commit()


# --- 28. El Juicio del Coloso (TankJudgmentVisual.gd) ---
func _build_28_tank_judgment() -> void:
	var root := _get_or_rebuild_proc_root("28_JuicioDelColoso")
	if not root:
		return
	var ground := Node3D.new()
	ground.position.y = -1.14
	root.add_child(ground)

	var gold := Color(1.0, 0.78, 0.22)
	var gold_l := Color(1.0, 0.96, 0.75)
	var r3d := 2.4

	var fill := MeshInstance3D.new()
	var fm := CylinderMesh.new(); fm.top_radius = r3d; fm.bottom_radius = r3d; fm.height = 0.02
	fill.mesh = fm
	fill.material_override = _mat_emissive(gold, 0.22, 1.5, true, true, TEX_GLOW)
	ground.add_child(fill)

	var outer := MeshInstance3D.new()
	var om := TorusMesh.new(); om.inner_radius = r3d * 0.93; om.outer_radius = r3d
	outer.mesh = om; outer.position.y = 0.05
	outer.material_override = _mat_emissive(gold, 0.92, 4.0, true, true)
	ground.add_child(outer)

	var inner := MeshInstance3D.new()
	var irm := TorusMesh.new(); irm.inner_radius = r3d * 0.70; irm.outer_radius = r3d * 0.74; irm.rings = 16
	inner.mesh = irm; inner.position.y = 0.04
	inner.material_override = _mat_emissive(gold_l, 0.5, 2.8, true, true)
	ground.add_child(inner)

	# 8 Pilares rúnicos con cristales flotantes
	var runes := Node3D.new()
	ground.add_child(runes)
	for i in range(8):
		var a := (float(i) / 8.0) * TAU
		var p := Node3D.new()
		p.position = Vector3(cos(a) * r3d * 0.9, 0.35, sin(a) * r3d * 0.9)
		var ob := MeshInstance3D.new()
		var obm := CylinderMesh.new(); obm.top_radius = 0.03; obm.bottom_radius = 0.08; obm.height = 0.7; obm.radial_segments = 6
		ob.mesh = obm; ob.material_override = _mat_emissive(gold, 0.88, 3.2, true, true)
		p.add_child(ob)
		var cr := MeshInstance3D.new()
		var crm := PrismMesh.new(); crm.size = Vector3(0.14, 0.22, 0.14)
		cr.mesh = crm; cr.position.y = 0.48
		cr.material_override = _mat_emissive(gold_l, 0.95, 5.0, true, true)
		p.add_child(cr)
		runes.add_child(p)

	# Pilar central de energía
	var pil := MeshInstance3D.new()
	var pm := CylinderMesh.new(); pm.top_radius = 0.14; pm.bottom_radius = 0.42; pm.height = 3.8
	pil.mesh = pm; pil.position.y = 1.9
	pil.material_override = _mat_emissive(gold, 0.18, 2.6, true, true)
	ground.add_child(pil)

	var pil_core := MeshInstance3D.new()
	var pcm := CylinderMesh.new(); pcm.top_radius = 0.04; pcm.bottom_radius = 0.11; pcm.height = 3.9
	pil_core.mesh = pcm; pil_core.position.y = 1.95
	pil_core.material_override = _mat_emissive(gold_l, 0.58, 5.5, true, true)
	ground.add_child(pil_core)

	# Haz dorado hacia el tanque (z = +2.6) e hilo violeta al jefe (z = -2.6)
	var b_tank := MeshInstance3D.new()
	var btm := CylinderMesh.new(); btm.top_radius = 0.05; btm.bottom_radius = 0.05; btm.height = 2.6
	b_tank.mesh = btm; b_tank.rotation.x = PI * 0.5; b_tank.position = Vector3(0.0, 1.15, 1.3)
	b_tank.material_override = _mat_emissive(gold_l, 0.78, 5.0, true, true)
	ground.add_child(b_tank)

	var b_boss := MeshInstance3D.new()
	var bbm := CylinderMesh.new(); bbm.top_radius = 0.025; bbm.bottom_radius = 0.025; bbm.height = 2.6
	b_boss.mesh = bbm; b_boss.rotation.x = PI * 0.5; b_boss.position = Vector3(0.0, 1.15, -1.3)
	b_boss.material_override = _mat_emissive(Color(0.68, 0.36, 1.0), 0.4, 2.5, true, true)
	ground.add_child(b_boss)

	var pts := _make_billboard_particles(Color(1.0, 0.85, 0.35, 0.9), TEX_SPARKLES, 26, 1.2, 0.3, false)
	pts.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	pts.emission_ring_axis = Vector3.UP
	pts.emission_ring_radius = r3d * 0.9
	pts.emission_ring_inner_radius = r3d * 0.55
	pts.direction = Vector3.UP
	pts.spread = 16.0
	pts.initial_velocity_min = 0.7
	pts.initial_velocity_max = 1.6
	pts.emitting = true
	ground.add_child(pts)

	_refs["28_inner"] = inner
	_refs["28_runes"] = runes


# --- 29. El Juicio del Oráculo (HealerTotemsVisual.gd: 3 balizas Sci-Fi) ---
func _build_29_healer_totems() -> void:
	var root := _get_or_rebuild_proc_root("29_JuicioDelOraculo")
	if not root:
		return
	var ground := Node3D.new()
	ground.position.y = -1.14
	root.add_child(ground)

	var positions: Array[Vector3] = [Vector3(-2.1, 0.0, 0.9), Vector3(0.0, 0.0, -1.4), Vector3(2.1, 0.0, 0.9)]
	var gyros: Array = []
	for i in range(3):
		var is_true := (i == 1)
		var col := Color(0.85, 0.70, 1.0) if is_true else Color(0.62, 0.30, 1.0)
		var t_root := Node3D.new()
		t_root.position = positions[i]
		ground.add_child(t_root)

		var ped := MeshInstance3D.new()
		var cm := CylinderMesh.new(); cm.top_radius = 0.34; cm.bottom_radius = 0.52; cm.height = 0.55; cm.radial_segments = 8
		ped.mesh = cm; ped.position.y = 0.28
		ped.material_override = _mat_metal(Color(0.14, 0.16, 0.22), col, 0.45)
		t_root.add_child(ped)

		var orb := MeshInstance3D.new()
		var sm := SphereMesh.new(); sm.radius = 0.32; sm.height = 0.84; sm.radial_segments = 4; sm.rings = 2
		orb.mesh = sm; orb.position.y = 1.9
		orb.material_override = _mat_emissive(col, 0.92, 6.0 if is_true else 4.2, false, true)
		t_root.add_child(orb)

		var g1 := MeshInstance3D.new()
		var tm1 := TorusMesh.new(); tm1.inner_radius = 0.58; tm1.outer_radius = 0.65
		g1.mesh = tm1; g1.position.y = 1.9; g1.rotation = Vector3(0.45, 0.0, 0.3)
		g1.material_override = _mat_metal(Color(0.25, 0.28, 0.36), col, 1.8)
		t_root.add_child(g1)

		var g2 := MeshInstance3D.new()
		var tm2 := TorusMesh.new(); tm2.inner_radius = 0.72; tm2.outer_radius = 0.78
		g2.mesh = tm2; g2.position.y = 1.9; g2.rotation = Vector3(-0.5, 0.8, -0.35)
		g2.material_override = _mat_metal(Color(0.22, 0.25, 0.32), col, 1.4)
		t_root.add_child(g2)
		gyros.append({"g1": g1, "g2": g2, "orb": orb, "is_true": is_true})

		var base_ring := MeshInstance3D.new()
		var btm := TorusMesh.new(); btm.inner_radius = 0.55; btm.outer_radius = 0.70
		base_ring.mesh = btm; base_ring.position.y = 0.08
		base_ring.material_override = _mat_emissive(col, 0.85, 4.5, false, true)
		t_root.add_child(base_ring)

		if is_true:
			var heal_ring := MeshInstance3D.new()
			var htm := TorusMesh.new(); htm.inner_radius = 1.45; htm.outer_radius = 1.56
			heal_ring.mesh = htm; heal_ring.position.y = 0.05
			heal_ring.material_override = _mat_emissive(Color(0.15, 1.0, 0.35), 0.55, 2.5, true, true)
			t_root.add_child(heal_ring)

	_refs["29_gyros"] = gyros


# --- 30. Dimensión Extraña (StrangeDimensionVFX.gd: domo violeta + 8 runas giratorias) ---
func _build_30_strange_dimension() -> void:
	var root := _get_or_rebuild_proc_root("30_DimensionExtrana")
	if not root:
		return
	var ground := Node3D.new()
	ground.position.y = -1.14
	root.add_child(ground)

	var r3d := 2.4
	var violet := Color(0.65, 0.15, 0.95)
	var disc := MeshInstance3D.new()
	var cm := CylinderMesh.new(); cm.top_radius = r3d; cm.bottom_radius = r3d; cm.height = 0.02
	disc.mesh = cm
	disc.material_override = _mat_emissive(Color(0.2, 0.05, 0.35), 0.35, 0.8, false, true)
	ground.add_child(disc)

	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new(); tm.inner_radius = r3d * 0.94; tm.outer_radius = r3d
	ring.mesh = tm; ring.position.y = 0.04
	ring.material_override = _mat_emissive(violet, 0.88, 3.5, true, true)
	ground.add_child(ring)

	var inner := MeshInstance3D.new()
	var itm := TorusMesh.new(); itm.inner_radius = r3d * 0.72; itm.outer_radius = r3d * 0.75
	inner.mesh = itm; inner.position.y = 0.04
	inner.material_override = _mat_emissive(Color(0.9, 0.7, 1.0), 0.45, 2.2, true, true)
	ground.add_child(inner)

	# 8 marcas cardinales giratorias
	var runes := Node3D.new()
	runes.position.y = 0.05
	ground.add_child(runes)
	var rmat := _mat_emissive(Color(0.9, 0.7, 1.0), 0.85, 3.0, true, true)
	for i in range(8):
		var a := (float(i) / 8.0) * TAU
		var bar := MeshInstance3D.new()
		var bm := BoxMesh.new(); bm.size = Vector3(0.08, 0.04, 0.55)
		bar.mesh = bm; bar.material_override = rmat
		bar.position = Vector3(sin(a) * r3d, 0.0, cos(a) * r3d)
		bar.rotation.y = a
		runes.add_child(bar)

	# Semiesfera tenue de tinieblas violeta
	var dome := MeshInstance3D.new()
	var dm := SphereMesh.new(); dm.radius = r3d; dm.height = r3d * 1.4; dm.is_hemisphere = true
	dome.mesh = dm
	dome.position.y = -dm.get_aabb().position.y
	dome.material_override = _mat_emissive(Color(0.32, 0.06, 0.55), 0.16, 1.2, true, true)
	ground.add_child(dome)

	_refs["30_runes"] = runes


# --- 32. Invocación (sin VFX dedicado hoy — muestra 3 esbirros dummy en círculo) ---
func _build_32_summoning() -> void:
	var root := _get_or_rebuild_proc_root("32_Invocacion")
	if not root:
		return
	var r3d := 2.2
	var ground := Node3D.new()
	ground.position.y = -1.14
	root.add_child(ground)

	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new(); tm.inner_radius = r3d * 0.96; tm.outer_radius = r3d
	ring.mesh = tm; ring.position.y = 0.02
	ring.material_override = _mat_emissive(Color(0.55, 0.9, 0.45), 0.35, 1.2, true, true)
	ground.add_child(ring)

	var sm := SphereMesh.new(); sm.radius = 0.36; sm.height = 0.72
	var mat := _mat_metal(Color(0.28, 0.36, 0.24), Color(0.3, 0.8, 0.25), 0.4)
	for i in range(3):
		var a := (float(i) / 3.0) * TAU + PI * 0.16
		var minion := MeshInstance3D.new()
		minion.mesh = sm; minion.material_override = mat
		minion.position = Vector3(cos(a) * r3d, 1.0, sin(a) * r3d)
		ground.add_child(minion)


# ==============================================================================
# ANIMACIÓN CONTINUA + DISPARO ONE-SHOT POR SLOT
# ==============================================================================
func _animate_continuous(delta: float) -> void:
	var orbit := _refs.get("05_orbit") as Node3D
	if is_instance_valid(orbit):
		orbit.rotation.y += delta * 2.0

	var ml_beam := _refs.get("06_beam") as Node3D
	var ml_core := _refs.get("06_core") as Node3D
	var ml_flare := _refs.get("06_flare") as Node3D
	if is_instance_valid(ml_beam):
		var sp := 1.0 + sin(_t * 40.0) * 0.14
		ml_beam.scale = Vector3(sp, 1.0, sp)
	if is_instance_valid(ml_core):
		var sc := 1.0 + cos(_t * 60.0) * 0.18
		ml_core.scale = Vector3(sc, 1.0, sc)
	if is_instance_valid(ml_flare):
		var sf := 1.0 + sin(_t * 48.0) * 0.18
		ml_flare.scale = Vector3(sf, sf, sf)

	var pulse_mat := _refs.get("09_pulse_mat") as ShaderMaterial
	if is_instance_valid(pulse_mat):
		pulse_mat.set_shader_parameter("progress", fmod(_t * 0.65, 1.0))

	var meteor := _refs.get("14_meteor") as Node3D
	if is_instance_valid(meteor):
		var cycle := fmod(_t, 2.2) / 2.2
		meteor.position.y = lerpf(4.4, 0.45, cycle * cycle)
		meteor.rotation_degrees = Vector3(_t * 140.0, _t * 95.0, _t * 65.0)

	var sleep_ring := _refs.get("17_ring") as Node3D
	if is_instance_valid(sleep_ring):
		sleep_ring.rotation.z += delta * 4.5
	var sleep_orb := _refs.get("17_orb") as Node3D
	if is_instance_valid(sleep_orb):
		sleep_orb.position.z = lerpf(-1.6, 1.8, 0.5 + 0.5 * sin(_t * 2.2))

	var lillia := _refs.get("18_pivot") as Node3D
	if is_instance_valid(lillia):
		lillia.rotation.y += delta * 3.2

	var worms = _refs.get("19_worms", [])
	for w in worms:
		var segs: Array = w["segs"]
		var idx: int = w["idx"]
		for si in range(segs.size()):
			var seg := segs[si] as Node3D
			if is_instance_valid(seg):
				seg.position.x = sin(_t * 9.0 + float(si) * 0.85 + float(idx)) * 0.22

	var wind_sheet := _refs.get("20_sheet") as Node3D
	if is_instance_valid(wind_sheet):
		wind_sheet.position.z = lerpf(-1.5, 2.0, fmod(_t * 0.6, 1.0))

	var poly_cube := _refs.get("22_cube") as Node3D
	if is_instance_valid(poly_cube):
		poly_cube.rotation.y += delta * 3.0
		poly_cube.rotation.x += delta * 1.4

	var exec_skull := _refs.get("23_skull") as Node3D
	if is_instance_valid(exec_skull):
		exec_skull.position.y = sin(_t * 3.6) * 0.16
	var mark_ring := _refs.get("23_mark_ring") as Node3D
	if is_instance_valid(mark_ring):
		mark_ring.rotation.z += delta * 4.8

	var sun_rays := _refs.get("25_rays") as Node3D
	if is_instance_valid(sun_rays):
		sun_rays.rotation.y += delta * 0.55
		sun_rays.rotation.z += delta * 0.16

	var whip_rib := _refs.get("26_ribbon") as MeshInstance3D
	if is_instance_valid(whip_rib) and not Engine.is_editor_hint():
		whip_rib.mesh = _build_whip_ribbon_mesh(_t)

	var tj_inner := _refs.get("28_inner") as Node3D
	if is_instance_valid(tj_inner):
		tj_inner.rotation.y += delta * 0.9

	var gyros = _refs.get("29_gyros", [])
	for g in gyros:
		var g1 := g["g1"] as Node3D
		var g2 := g["g2"] as Node3D
		var orb := g["orb"] as Node3D
		var spd := 2.4 if g["is_true"] else 1.2
		if is_instance_valid(g1): g1.rotation.y += delta * spd
		if is_instance_valid(g2): g2.rotation.x -= delta * (spd * 0.85)
		if is_instance_valid(orb):
			var sc := 1.0 + sin(_t * (5.5 if g["is_true"] else 2.5)) * 0.1
			orb.scale = Vector3(sc, sc, sc)

	var sd_runes := _refs.get("30_runes") as Node3D
	if is_instance_valid(sd_runes):
		sd_runes.rotation.y += delta * 0.45

	var choque_mat := _refs.get("16_box_mat") as StandardMaterial3D
	if is_instance_valid(choque_mat):
		choque_mat.albedo_color.a = 0.18 + 0.16 * (0.5 + 0.5 * sin(_t * 7.0))


func _trigger_procedural_slot(slot_name: String) -> void:
	if Engine.is_editor_hint():
		return
	match slot_name:
		"08_LanzadorBombas":
			var sw := _refs.get("08_sw") as MeshInstance3D
			if is_instance_valid(sw):
				var mat := sw.material_override as StandardMaterial3D
				sw.scale = Vector3(0.3, 1.0, 0.3)
				if mat: mat.albedo_color.a = 0.9
				var tw := create_tween().set_parallel(true)
				tw.tween_property(sw, "scale", Vector3(2.4, 1.0, 2.4), 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
				if mat: tw.tween_property(mat, "albedo_color:a", 0.0, 0.5)
		"10_AtaqueEnCono":
			var fill := _refs.get("10_fill") as Node3D
			var spikes := _refs.get("10_spikes") as Node3D
			var fire := _refs.get("10_fire") as CPUParticles3D
			if is_instance_valid(fill):
				fill.scale = Vector3(0.05, 1.0, 0.05)
				create_tween().tween_property(fill, "scale", Vector3.ONE, 0.65).set_trans(Tween.TRANS_SINE)
			if is_instance_valid(spikes):
				spikes.scale = Vector3(1.0, 0.01, 1.0)
				var tw := create_tween()
				tw.tween_interval(0.55)
				tw.tween_property(spikes, "scale:y", 1.0, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			if is_instance_valid(fire):
				fire.restart(); fire.emitting = true
		"11_ExplosionCircular":
			var core := _refs.get("11_core") as Node3D
			var burst := _refs.get("11_burst") as CPUParticles3D
			var sparks := _refs.get("11_sparks") as CPUParticles3D
			if is_instance_valid(core):
				core.scale = Vector3(0.2, 0.2, 0.2)
				create_tween().tween_property(core, "scale", Vector3(1.8, 1.8, 1.8), 0.45).set_trans(Tween.TRANS_QUAD)
			if is_instance_valid(burst): burst.restart(); burst.emitting = true
			if is_instance_valid(sparks): sparks.restart(); sparks.emitting = true
		"14_LluviaMeteoritos":
			var b := _refs.get("14_burst") as CPUParticles3D
			if is_instance_valid(b): b.restart(); b.emitting = true
		"15_HachazoMelee":
			var fmat := _refs.get("15_flash_mat") as StandardMaterial3D
			var b := _refs.get("15_burst") as CPUParticles3D
			if is_instance_valid(fmat):
				fmat.albedo_color.a = 0.72
				create_tween().tween_property(fmat, "albedo_color:a", 0.0, 0.35)
			if is_instance_valid(b): b.restart(); b.emitting = true
		"16_ChoqueDevastador":
			var sw := _refs.get("16_sw") as MeshInstance3D
			if is_instance_valid(sw):
				var mat := sw.material_override as StandardMaterial3D
				sw.scale = Vector3(0.4, 1.0, 0.4)
				if mat: mat.albedo_color.a = 0.9
				var tw := create_tween().set_parallel(true)
				tw.tween_property(sw, "scale", Vector3(3.0, 1.0, 3.0), 0.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
				if mat: tw.tween_property(mat, "albedo_color:a", 0.0, 0.45)
		"21_ZambullidaTelurica":
			var dirt := _refs.get("21_dirt") as CPUParticles3D
			if is_instance_valid(dirt): dirt.restart(); dirt.emitting = true
		"24_AscensionTelurica":
			var sw := _refs.get("24_sw") as MeshInstance3D
			if is_instance_valid(sw):
				var mat := sw.material_override as StandardMaterial3D
				sw.scale = Vector3(0.35, 1.0, 0.35)
				if mat: mat.albedo_color.a = 0.9
				var tw := create_tween().set_parallel(true)
				tw.tween_property(sw, "scale", Vector3(2.0, 1.0, 2.0), 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
				if mat: tw.tween_property(mat, "albedo_color:a", 0.0, 0.55)
		"26_LatigoDominante":
			var ring := _refs.get("26_ring") as MeshInstance3D
			if is_instance_valid(ring):
				var mat := ring.material_override as StandardMaterial3D
				ring.scale = Vector3(0.4, 1.0, 0.4)
				if mat: mat.albedo_color.a = 0.9
				var tw := create_tween().set_parallel(true)
				tw.tween_property(ring, "scale", Vector3(3.2, 0.6, 3.2), 0.35).set_trans(Tween.TRANS_QUAD)
				if mat: tw.tween_property(mat, "albedo_color:a", 0.0, 0.4)
		"27_Enraizada":
			var roots := _refs.get("27_roots") as Node3D
			if is_instance_valid(roots):
				roots.scale = Vector3(1.0, 0.02, 1.0)
				create_tween().tween_property(roots, "scale:y", 1.0, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

extends Node
class_name FogOfWarManager

# v900.0 NIEBLA DE GUERRA OPTIMIZADA
# Grid 64x64 = 4096 celdas por mapa. Persistencia por zona via Server (DB: exploredMaps).
# Optimizaciones: viewports UPDATE_ONCE + dirty flag por movimiento + tex 256px + early discard en shader.

var parent_map: BaseMap = null
var map_size: Vector2 = Vector2(4000.0, 4000.0)
var map_offset: Vector2 = Vector2(0.0, 0.0)

# Grid config compartido con servidor (Server/systems/fogHandlers.js GRID_RES)
const GRID_RES: int = 64
const GRID_TEX_SIZE: int = 256
const CELL_PX: float = float(GRID_TEX_SIZE) / float(GRID_RES) # 4.0

# Viewports off-screen de renderizado de niebla
var vision_viewport: SubViewport
var history_viewport: SubViewport

# Drawers
var vision_drawer: VisionDrawer
var history_drawer: HistoryDrawer

# Recursos 3D
var radial_gradient_tex: GradientTexture2D
var post_process_quad: MeshInstance3D
var shader_mat: ShaderMaterial

# Persistencia
var current_zone_id: String = "1"
var explored_by_zone: Dictionary = {} # zone_id -> { cell_idx: true }
var _pending_sync_cells: Array[int] = []
var _sync_timer: float = 0.0
const SYNC_INTERVAL: float = 2.0
const MAX_CELLS_PER_SYNC: int = 120
var _has_requested: bool = false
var _restoration_pending: bool = false
var _restoration_cells: Array = []
var _history_cleared: bool = false
var _server_grid_res: int = 64
var _draw_timer: float = 0.0
const DRAW_INTERVAL: float = 0.05 # 20 FPS

# Dirty flag: evita redibujar cuando el jugador no se movio
var _vision_dirty: bool = true
var _initial_draw_frames: int = 20 # v925.0: Garantiza inicialización FBO en móviles
var _last_player_pos: Vector2 = Vector2(-9999.0, -9999.0)
const MOVE_THRESHOLD: float = 12.0 # unidades 2D minimas para marcar dirty

const FOG_SHADER = preload("res://resources/shaders/fog_of_war.gdshader")
const FOG_LITE_SHADER = preload("res://resources/shaders/fog_of_war_lite.gdshader")
const TEXTURE_NOISE_21D = preload("res://VFX/textures/T_VFX_Noise21d_tiled.png")

var _is_lite_mode: bool = false

class VisionDrawer extends Node2D:
	var parent_fow: FogOfWarManager = null
	func _draw():
		if is_instance_valid(parent_fow):
			parent_fow._draw_vision(self)

class HistoryDrawer extends Node2D:
	var parent_fow: FogOfWarManager = null
	func _draw():
		if is_instance_valid(parent_fow):
			parent_fow._draw_history(self)

func setup(map: BaseMap):
	parent_map = map
	map_size = Vector2(map.world_size, map.map_height)
	map_offset = Vector2(map.map_min_x, map.map_min_y) if "map_min_x" in map else Vector2.ZERO
	current_zone_id = str(map.zone_id) if "zone_id" in map else "1"
	
	_init_gradient_texture()
	_create_viewports()
	_setup_post_process_quad()
	_connect_fog_signals()
	
	# Pedir niebla persistida al servidor
	request_fog_data()

func _connect_fog_signals():
	if NetworkManager:
		if not NetworkManager.socket_event_received.is_connected(_on_socket_event):
			NetworkManager.socket_event_received.connect(_on_socket_event)
		# Si NetworkManager tiene señal específica fog_data, conectar también
		if NetworkManager.has_signal("fog_data") and not NetworkManager.fog_data.is_connected(_on_fog_data):
			NetworkManager.fog_data.connect(_on_fog_data)

func _on_socket_event(event_name: String, data: Variant):
	if event_name == "fogData":
		_on_fog_data(data)

func _on_fog_data(data: Variant):
	if typeof(data) != TYPE_DICTIONARY:
		return
	var zid = str(data.get("zone", current_zone_id))
	# Ignorar datos de otra zona (puede llegar tarde tras cambio)
	if zid != current_zone_id:
		# Guardar igualmente para cache pero no restaurar ahora
		if not explored_by_zone.has(zid):
			explored_by_zone[zid] = {}
		var cells_arr = data.get("cells", [])
		if typeof(cells_arr) == TYPE_ARRAY:
			for c in cells_arr:
				explored_by_zone[zid][int(c)] = true
		return
	
	var grid_res = int(data.get("gridRes", GRID_RES))
	_server_grid_res = grid_res
	var cells = data.get("cells", [])
	if typeof(cells) != TYPE_ARRAY:
		cells = []
	
	if not explored_by_zone.has(zid):
		explored_by_zone[zid] = {}
	else:
		explored_by_zone[zid].clear()
	
	for c in cells:
		var ci = int(c)
		if ci >= 0 and ci < grid_res * grid_res:
			# Si el server usa 64 y nosotros 64, directo
			# Si difiere, re-escalar (no debería pasar)
			if grid_res != GRID_RES:
				var x = ci % grid_res
				var y = int(float(ci) / float(grid_res))
				var nx = int(float(x) / float(grid_res) * float(GRID_RES))
				var ny = int(float(y) / float(grid_res) * float(GRID_RES))
				ci = ny * GRID_RES + nx
			explored_by_zone[zid][ci] = true
	
	_restoration_cells = cells.duplicate()
	_restoration_pending = true
	_has_requested = true
	# Forzar redibujado de historial para pintar celdas guardadas
	if is_instance_valid(history_drawer):
		history_drawer.queue_redraw()
	if is_instance_valid(history_viewport):
		history_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	print("[FogOfWar] Niebla restaurada zona ", zid, ": ", cells.size(), " celdas (grid ", GRID_RES, ")")

func request_fog_data():
	if _has_requested:
		return
	_has_requested = true
	if NetworkManager and NetworkManager.has_method("send_event"):
		NetworkManager.send_event("requestFog", {"zone": current_zone_id})
		print("[FogOfWar] Solicitando niebla persistida zona ", current_zone_id)

func _init_gradient_texture():
	var grad = Gradient.new()
	# El gradiente es 100% visible hasta el 80% de su tamaño, y se desvanece suavemente hacia el 100%.
	# Al instanciarlo un 25% más grande, el 80% encaja exactamente con el límite real de visión,
	# haciendo que el desvanecimiento ocurra estrictamente "desde donde no veo, para afuera".
	grad.offsets = PackedFloat32Array([0.0, 0.80, 1.0])
	grad.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	radial_gradient_tex = GradientTexture2D.new()
	radial_gradient_tex.gradient = grad
	radial_gradient_tex.fill = GradientTexture2D.FILL_RADIAL
	radial_gradient_tex.fill_from = Vector2(0.5, 0.5)
	radial_gradient_tex.fill_to = Vector2(1.0, 0.5)
	radial_gradient_tex.width = 256
	radial_gradient_tex.height = 256

func _create_viewports():
	vision_viewport = SubViewport.new()
	vision_viewport.name = "VisionViewport"
	vision_viewport.size = Vector2i(GRID_TEX_SIZE, GRID_TEX_SIZE)
	vision_viewport.own_world_3d = false
	vision_viewport.transparent_bg = false
	vision_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	vision_viewport.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
	add_child(vision_viewport)
	
	vision_drawer = VisionDrawer.new()
	vision_drawer.name = "VisionDrawer"
	vision_drawer.parent_fow = self
	vision_viewport.add_child(vision_drawer)
	
	history_viewport = SubViewport.new()
	history_viewport.name = "HistoryViewport"
	history_viewport.size = Vector2i(GRID_TEX_SIZE, GRID_TEX_SIZE)
	history_viewport.own_world_3d = false
	history_viewport.transparent_bg = false
	history_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	history_viewport.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
	add_child(history_viewport)
	
	history_drawer = HistoryDrawer.new()
	history_drawer.name = "HistoryDrawer"
	history_drawer.parent_fow = self
	history_viewport.add_child(history_drawer)

func _should_use_lite_mode() -> bool:
	var sm = get_node_or_null("/root/SettingsManager")
	if sm:
		if sm.has_method("is_mobile_platform") and sm.is_mobile_platform():
			return true
		if sm.has_method("get_graphics_quality") and sm.get_graphics_quality() == 0:
			return true
	return OS.has_feature("mobile") or OS.has_feature("android") or OS.has_feature("ios")

func refresh_quality_mode():
	if _should_use_lite_mode() != _is_lite_mode:
		_setup_post_process_quad()

func _setup_post_process_quad():
	if not is_instance_valid(parent_map) or not is_instance_valid(parent_map.camera_3d):
		return
	
	var camera = parent_map.camera_3d
	
	# Limpiar quad/plane anterior si existe
	if is_instance_valid(post_process_quad):
		post_process_quad.queue_free()
		post_process_quad = null
	
	var old_cam_quad = camera.get_node_or_null("FogOfWarQuad")
	if is_instance_valid(old_cam_quad):
		old_cam_quad.queue_free()
	
	if is_instance_valid(parent_map.sub_viewport):
		var old_vol = parent_map.sub_viewport.get_node_or_null("FogOfWarVolume3D")
		if is_instance_valid(old_vol):
			old_vol.queue_free()
		var old_plane = parent_map.sub_viewport.get_node_or_null("FogOfWarPlane")
		if is_instance_valid(old_plane):
			old_plane.queue_free()

	var map_size_3d = Vector2(
		parent_map.world_size * parent_map.scale_factor,
		parent_map.map_height * parent_map.scale_factor * parent_map.correction_z
	)
	var map_offset_3d = Vector2(
		(parent_map.map_min_x if "map_min_x" in parent_map else 0.0) * parent_map.scale_factor,
		(parent_map.map_min_y if "map_min_y" in parent_map else 0.0) * parent_map.scale_factor * parent_map.correction_z
	)

	_is_lite_mode = _should_use_lite_mode() and is_instance_valid(parent_map.sub_viewport)
	if _is_lite_mode:
		post_process_quad = MeshInstance3D.new()
		post_process_quad.name = "FogOfWarPlane"
		post_process_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		post_process_quad.gi_mode = GeometryInstance3D.GI_MODE_DISABLED

		var plane_mesh = PlaneMesh.new()
		plane_mesh.size = map_size_3d
		plane_mesh.subdivide_width = 1
		plane_mesh.subdivide_depth = 1
		post_process_quad.mesh = plane_mesh
		post_process_quad.position = Vector3(
			map_offset_3d.x + map_size_3d.x * 0.5,
			0.5,
			map_offset_3d.y + map_size_3d.y * 0.5
		)
		post_process_quad.extra_cull_margin = 16384.0

		shader_mat = ShaderMaterial.new()
		shader_mat.shader = FOG_LITE_SHADER
		shader_mat.render_priority = 40
		shader_mat.set_shader_parameter("map_offset_3d", map_offset_3d)
		shader_mat.set_shader_parameter("map_size_3d", map_size_3d)
		shader_mat.set_shader_parameter("vision_texture", vision_viewport.get_texture())
		shader_mat.set_shader_parameter("history_texture", history_viewport.get_texture())
		shader_mat.set_shader_parameter("noise_texture", TEXTURE_NOISE_21D)
		shader_mat.set_shader_parameter("flip_y", false)
		shader_mat.set_shader_parameter("fog_opacity", 0.96)
		shader_mat.set_shader_parameter("shroud_opacity", 0.44)
		shader_mat.set_shader_parameter("fog_color_dark", Vector3(0.09, 0.10, 0.12))
		shader_mat.set_shader_parameter("fog_color_mid", Vector3(0.13, 0.145, 0.17))
		shader_mat.set_shader_parameter("cloud_scale1", 0.0075)
		shader_mat.set_shader_parameter("cloud_speed1", 0.012)
		shader_mat.set_shader_parameter("elevation_speed", 0.006)
		post_process_quad.material_override = shader_mat
		parent_map.sub_viewport.add_child(post_process_quad)
		return
	
	post_process_quad = MeshInstance3D.new()
	post_process_quad.name = "FogOfWarQuad"
	post_process_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	post_process_quad.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	
	var quad_mesh = QuadMesh.new()
	quad_mesh.size = Vector2(2.0, 2.0)
	post_process_quad.mesh = quad_mesh
	
	shader_mat = ShaderMaterial.new()
	shader_mat.shader = FOG_SHADER
	shader_mat.render_priority = -128

	shader_mat.set_shader_parameter("map_offset_3d", map_offset_3d)
	shader_mat.set_shader_parameter("map_size_3d", map_size_3d)
	shader_mat.set_shader_parameter("vision_texture", vision_viewport.get_texture())
	shader_mat.set_shader_parameter("history_texture", history_viewport.get_texture())
	shader_mat.set_shader_parameter("noise_texture", TEXTURE_NOISE_21D)
	shader_mat.set_shader_parameter("flip_y", false)
	
	shader_mat.set_shader_parameter("fog_opacity", 0.96)
	shader_mat.set_shader_parameter("shroud_opacity", 0.44)
	shader_mat.set_shader_parameter("fog_color_dark", Vector3(0.09, 0.10, 0.12))
	shader_mat.set_shader_parameter("fog_color_mid", Vector3(0.13, 0.145, 0.17))
	shader_mat.set_shader_parameter("fog_color_light", Vector3(0.17, 0.19, 0.22))
	shader_mat.set_shader_parameter("swamp_tint", Vector3(0.13, 0.145, 0.17))
	shader_mat.set_shader_parameter("swamp_mix", 0.0)
	shader_mat.set_shader_parameter("fog_desaturate", 0.35)
	shader_mat.set_shader_parameter("cloud_scale1", 0.0075)
	shader_mat.set_shader_parameter("cloud_scale2", 0.016)
	shader_mat.set_shader_parameter("cloud_speed1", 0.012)
	shader_mat.set_shader_parameter("cloud_speed2", -0.010)
	shader_mat.set_shader_parameter("elevation_speed", 0.006)
	shader_mat.set_shader_parameter("cloud_contrast", 1.25)
	shader_mat.set_shader_parameter("noise_scale", 0.010)
	shader_mat.set_shader_parameter("noise_speed", 0.016)
	shader_mat.set_shader_parameter("fog_height", 25.0)
	shader_mat.set_shader_parameter("fog_density", 1.25)
	shader_mat.set_shader_parameter("fog_vertical_fade", 1.2)
	
	post_process_quad.material_override = shader_mat
	post_process_quad.extra_cull_margin = 16384.0
	camera.add_child(post_process_quad)

func _exit_tree():
	if is_instance_valid(post_process_quad):
		post_process_quad.queue_free()
		post_process_quad = null

var _cached_providers: Array = []
var _provider_update_timer: float = 0.0

func _update_providers_cache():
	var list = []
	var player = get_tree().get_first_node_in_group("player")
	if is_instance_valid(player) and player.get("is_dead") != true:
		list.append(player)
	var entities = get_tree().get_nodes_in_group("entities")
	for entity in entities:
		if is_instance_valid(entity) and entity.get("is_dead") != true:
			if entity.get("_is_ally") == true:
				list.append(entity)
	_cached_providers = list

func get_vision_providers() -> Array:
	var valid_list = []
	for p in _cached_providers:
		if is_instance_valid(p) and ("is_dead" not in p or not p.is_dead):
			valid_list.append(p)
	_cached_providers = valid_list
	return _cached_providers

# === GRID HELPERS ===
func _world_to_cell_idx(pos: Vector2) -> int:
	var mx = map_size.x if map_size.x > 0.0 else 4000.0
	var my = map_size.y if map_size.y > 0.0 else 4000.0
	var ox = map_offset.x
	var oy = map_offset.y
	var cx = clampi(int(((pos.x - ox) / mx) * float(GRID_RES)), 0, GRID_RES - 1)
	var cy = clampi(int(((pos.y - oy) / my) * float(GRID_RES)), 0, GRID_RES - 1)
	return cy * GRID_RES + cx

func _get_cells_in_circle(center: Vector2, radius: float) -> Array[int]:
	var cells: Array[int] = []
	var mx = map_size.x if map_size.x > 0.0 else 4000.0
	var my = map_size.y if map_size.y > 0.0 else 4000.0
	var ox = map_offset.x
	var oy = map_offset.y
	var cell_w = mx / float(GRID_RES)
	var cell_h = my / float(GRID_RES)
	# Radio en celdas
	var r_cells_x = int(ceil(radius / cell_w)) + 1
	var r_cells_y = int(ceil(radius / cell_h)) + 1
	var center_cx = clampi(int(((center.x - ox) / mx) * float(GRID_RES)), 0, GRID_RES - 1)
	var center_cy = clampi(int(((center.y - oy) / my) * float(GRID_RES)), 0, GRID_RES - 1)
	var r_sq = radius * radius
	for dy in range(-r_cells_y, r_cells_y + 1):
		for dx in range(-r_cells_x, r_cells_x + 1):
			var cx = center_cx + dx
			var cy = center_cy + dy
			if cx < 0 or cx >= GRID_RES or cy < 0 or cy >= GRID_RES:
				continue
			# Centro de la celda en mundo
			var cell_center_x = ox + (float(cx) + 0.5) * cell_w
			var cell_center_y = oy + (float(cy) + 0.5) * cell_h
			var ddx = cell_center_x - center.x
			var ddy = cell_center_y - center.y
			if ddx * ddx + ddy * ddy <= r_sq:
				var idx = cy * GRID_RES + cx
				cells.append(idx)
	return cells

func _collect_new_explored_cells() -> Array[int]:
	var new_cells: Array[int] = []
	if not explored_by_zone.has(current_zone_id):
		explored_by_zone[current_zone_id] = {}
	var zone_set = explored_by_zone[current_zone_id]
	var providers = get_vision_providers()
	for prov in providers:
		if not is_instance_valid(prov) or ("is_dead" in prov and prov.is_dead):
			continue
		var pos_2d = prov.global_position
		var vr = prov.get("vision_range") if "vision_range" in prov else 1300.0
		var circle_cells = _get_cells_in_circle(pos_2d, vr)
		for ci in circle_cells:
			if not zone_set.has(ci):
				zone_set[ci] = true
				new_cells.append(ci)
	return new_cells

func _draw_vision(drawer: Node2D):
	drawer.draw_rect(Rect2(0, 0, GRID_TEX_SIZE, GRID_TEX_SIZE), Color.BLACK)
	_draw_all_vision_circles(drawer)

func _draw_history(drawer: Node2D):
	drawer.draw_rect(Rect2(0, 0, GRID_TEX_SIZE, GRID_TEX_SIZE), Color.BLACK)
	if explored_by_zone.has(current_zone_id):
		var zset = explored_by_zone[current_zone_id]
		var overlap = 1.0
		for ci in zset.keys():
			var ci_int = int(ci)
			var cx = ci_int % GRID_RES
			var cy = int(float(ci_int) / float(GRID_RES))
			var x = float(cx) * CELL_PX
			var y = float(cy) * CELL_PX
			drawer.draw_rect(Rect2(x - overlap * 0.5, y - overlap * 0.5, CELL_PX + overlap, CELL_PX + overlap), Color.WHITE)
	_draw_all_vision_circles(drawer)

func _draw_all_vision_circles(drawer: Node2D):
	var providers = get_vision_providers()
	var should_log = Engine.get_frames_drawn() % 600 == 0
	if should_log and providers.size() > 0:
		print("[FogOfWar] Vision providers: ", providers.size(), " Zone: ", current_zone_id, " MapSize: ", map_size)
	for provider in providers:
		if not is_instance_valid(provider) or ("is_dead" in provider and provider.is_dead):
			continue
		var pos_2d = provider.global_position
		var vr = provider.get("vision_range") if "vision_range" in provider else 1300.0
		
		# Aumentamos el tamaño visual un 25%. Dado que el gradiente ahora es 100% blanco 
		# hasta el 80% (1.0 / 1.25 = 0.8), el radio 2D de visión perfecto (vr) queda 100% blanco.
		# El sobrante (el degradado) cae HASTA AFUERA, garantizando que el degrade empieza
		# "desde donde no ves, para afuera".
		var visual_vr = vr * 1.25
		
		var mx = map_size.x if map_size.x > 0.0 else 4000.0
		var my = map_size.y if map_size.y > 0.0 else 4000.0
		var ox = map_offset.x
		var oy = map_offset.y
		var x = ((pos_2d.x - ox) / mx) * float(GRID_TEX_SIZE)
		var y = ((pos_2d.y - oy) / my) * float(GRID_TEX_SIZE)
		var rx = (visual_vr / mx) * float(GRID_TEX_SIZE)
		var ry = (visual_vr / my) * float(GRID_TEX_SIZE)
		var rect = Rect2(x - rx, y - ry, rx * 2.0, ry * 2.0)
		drawer.draw_texture_rect(radial_gradient_tex, rect, false)
		if should_log:
			print(" - [FOW] ", provider.name, " Pos2D: ", pos_2d, " VpPos: ", Vector2(x,y), " Rad: ", Vector2(rx,ry))
func _process(_delta):
	if is_instance_valid(parent_map):
		var nz = str(parent_map.zone_id)
		if nz != current_zone_id:
			current_zone_id = nz
			_has_requested = false
			_history_cleared = false
			_restoration_pending = false
			_vision_dirty = true
			_initial_draw_frames = 20
			request_fog_data()
		var new_map_size = Vector2(parent_map.world_size, parent_map.map_height)
		var new_map_offset = Vector2(parent_map.map_min_x, parent_map.map_min_y) if "map_min_x" in parent_map else Vector2.ZERO
		if new_map_size != map_size or new_map_offset != map_offset:
			map_size = new_map_size
			map_offset = new_map_offset
			var map_size_3d = Vector2(
				parent_map.world_size * parent_map.scale_factor,
				parent_map.map_height * parent_map.scale_factor * parent_map.correction_z
			)
			var map_offset_3d = Vector2(
				(parent_map.map_min_x if "map_min_x" in parent_map else 0.0) * parent_map.scale_factor,
				(parent_map.map_min_y if "map_min_y" in parent_map else 0.0) * parent_map.scale_factor * parent_map.correction_z
			)
			if is_instance_valid(shader_mat):
				shader_mat.set_shader_parameter("map_offset_3d", map_offset_3d)
				shader_mat.set_shader_parameter("map_size_3d", map_size_3d)
			if _is_lite_mode and is_instance_valid(post_process_quad) and post_process_quad.mesh is PlaneMesh:
				post_process_quad.mesh.size = map_size_3d
				post_process_quad.position = Vector3(
					map_offset_3d.x + map_size_3d.x * 0.5,
					0.5,
					map_offset_3d.y + map_size_3d.y * 0.5
				)
		
		var expected_parent: Node = parent_map.sub_viewport
		if not _is_lite_mode:
			expected_parent = parent_map.camera_3d
		if is_instance_valid(expected_parent) and (not is_instance_valid(post_process_quad) or post_process_quad.get_parent() != expected_parent):
			_setup_post_process_quad()
	
	if _initial_draw_frames > 0:
		_initial_draw_frames -= 1
		_vision_dirty = true

	# --- DIRTY FLAG: detectar movimiento del jugador ---
	var player = get_tree().get_first_node_in_group("player")
	if is_instance_valid(player):
		var ppos = Vector2(player.global_position.x, player.global_position.y)
		var dist_moved = _last_player_pos.distance_to(ppos)
		if dist_moved > MOVE_THRESHOLD:
			_vision_dirty = true
			_last_player_pos = ppos

	# Recolectar celdas exploradas inmediatamente con el movimiento para exploración fluida en tiempo real
	if _vision_dirty:
		var new_cells = _collect_new_explored_cells()
		if new_cells.size() > 0:
			for c in new_cells:
				_pending_sync_cells.append(c)
			if is_instance_valid(history_drawer):
				history_drawer.queue_redraw()
			if is_instance_valid(history_viewport):
				history_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	
	# Sincronizacion periodica de exploracion al servidor (batch cada 2s para red)
	_sync_timer += _delta
	if _sync_timer >= SYNC_INTERVAL:
		_sync_timer = 0.0
		_flush_pending_sync()
			
	_provider_update_timer -= _delta
	if _provider_update_timer <= 0.0:
		_provider_update_timer = 0.5
		_update_providers_cache()
	
	# Solo redibujar vision si el jugador se movio (_vision_dirty) o hay restauración
	_draw_timer -= _delta
	if _draw_timer <= 0.0:
		_draw_timer = DRAW_INTERVAL
		if _vision_dirty or _restoration_pending:
			if is_instance_valid(vision_drawer):
				vision_drawer.queue_redraw()
			if is_instance_valid(vision_viewport):
				vision_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
			if is_instance_valid(history_drawer) and _restoration_pending:
				history_drawer.queue_redraw()
			if is_instance_valid(history_viewport) and _restoration_pending:
				history_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
			_vision_dirty = false
			_restoration_pending = false

func _flush_pending_sync():
	if _pending_sync_cells.is_empty():
		return
	# Enviar en lotes de MAX_CELLS_PER_SYNC para respetar límite anticheat servidor
	var to_send: Array[int] = []
	var count = mini(_pending_sync_cells.size(), MAX_CELLS_PER_SYNC)
	for i in range(count):
		to_send.append(_pending_sync_cells[i])
	# Remover enviados
	_pending_sync_cells = _pending_sync_cells.slice(count, _pending_sync_cells.size())
	if to_send.size() > 0 and NetworkManager and NetworkManager.has_method("send_event"):
		NetworkManager.send_event("updateFog", {"zone": current_zone_id, "cells": to_send})
		if to_send.size() >= 10:
			print("[FogOfWar] Sync niebla zona ", current_zone_id, " +", to_send.size(), " celdas (pendientes ", _pending_sync_cells.size(), ")")


# API publica para debug / reset
func get_explored_count(zid: String = "") -> int:

	var z = zid if zid != "" else current_zone_id
	if explored_by_zone.has(z):
		return explored_by_zone[z].size()
	return 0

func get_explored_percent(zid: String = "") -> float:
	var c = get_explored_count(zid)
	return float(c) / float(GRID_RES * GRID_RES) * 100.0

func debug_reset_zone():
	if NetworkManager and NetworkManager.has_method("send_event"):
		NetworkManager.send_event("resetFog", {"zone": current_zone_id})
		if explored_by_zone.has(current_zone_id):
			explored_by_zone[current_zone_id].clear()
		_history_cleared = false
		print("[FogOfWar] Reset solicitado zona ", current_zone_id)

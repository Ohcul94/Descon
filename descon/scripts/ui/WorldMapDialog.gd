extends CanvasLayer
class_name WorldMapDialog

# WorldMapDialog.gd
# Vista completa panorámica e interactiva de cada mapa/sector (World Map Sci-Fi)
# Permite ver el mapa completo de punta a punta, zonas, portales, altares y jugador.
# Layer 130: se renderiza con máxima prioridad por encima del Menú de Mapas (Inventory z_index=100).

var target_zone_id: String = "1"
var _redraw_accum: float = 0.0
var root_control: Control = null
var main_panel: PanelContainer = null
var map_container: PanelContainer = null
var map_canvas: Control = null
var title_lbl: Label = null
var coord_lbl: Label = null
var is_dialog_open: bool = false

# Zoom y Paneo interactivo en el Mapa Completo
var zoom_factor: float = 1.0
var pan_offset: Vector2 = Vector2.ZERO
var _is_panning: bool = false
var _pan_start_pos: Vector2 = Vector2.ZERO
var _pan_start_offset: Vector2 = Vector2.ZERO

func _init():
	name = "WorldMapDialog"
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 130 # Máxima prioridad visual por encima de menús
	visible = false

func _ready():
	# v906.0: NO limpiar terrain_cache_by_zone aquí. La textura de la zona activa ya la
	# genera el Minimap al entrar al mundo; vaciarla al instanciar el diálogo (primera
	# pulsación de TAB) obligaba a regenerar 65k muestras de terreno + recargar escenas
	# MapEditor3D: ese era el tildón de la primera apertura. Las entradas se validan con
	# is_instance_valid en get_or_create_terrain_texture().
	_build_ui()

func _build_ui():
	var forged = preload("res://scripts/ui/ForgedUIStyle.gd")

	# 1. Overlay semi-transparente oscuro cálido de fondo
	var overlay = ColorRect.new()
	overlay.name = "Backdrop"
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.color = Color(0.015, 0.012, 0.010, 0.78)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(overlay)
	
	# Al hacer clic en el backdrop fuera de la ventana, también se puede cerrar
	overlay.gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			close()
	)

	# 2. Panel principal de la ventana (Estética forjada hierro pavonado + bronce envejecido)
	main_panel = PanelContainer.new()
	main_panel.name = "MainPanel"
	main_panel.theme = forged.get_theme()
	main_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	forged.apply_forged_chrome(main_panel, true, false)
	add_child(main_panel)

	var v_box = VBoxContainer.new()
	v_box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v_box.add_theme_constant_override("separation", 0)
	main_panel.add_child(v_box)

	# 3. Cabecera unificada forjada: [Ícono] + [MAPA CARTOGRÁFICO] + [COORDENADAS] + [X]
	var header_panel = PanelContainer.new()
	header_panel.name = "HeaderBar"
	header_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	forged.bind_forged_header_feedback(header_panel)
	v_box.add_child(header_panel)

	var header_bar = HBoxContainer.new()
	header_bar.custom_minimum_size.y = 30
	header_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header_bar.add_theme_constant_override("separation", 10)
	header_panel.add_child(header_bar)

	var hdr_ico = forged.make_header_icon("Map", 20.0)
	header_bar.add_child(hdr_ico)

	title_lbl = Label.new()
	title_lbl.text = "MAPA CARTOGRÁFICO COMPLETO"
	title_lbl.theme_type_variation = &"ForgedTitle"
	title_lbl.add_theme_font_size_override("font_size", 13)
	title_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header_bar.add_child(title_lbl)

	coord_lbl = Label.new()
	coord_lbl.text = "COORDENADAS"
	coord_lbl.add_theme_font_size_override("font_size", 13)
	coord_lbl.add_theme_color_override("font_color", forged.TEXT_SECONDARY)
	coord_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	coord_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header_bar.add_child(coord_lbl)

	var btn_close = forged.make_close_button(close, 24.0, "Cerrar mapa (TAB / ESC)")
	btn_close.name = "BtnClose"
	header_bar.add_child(btn_close)

	# Cuerpo con márgenes interiores
	var body_margin = MarginContainer.new()
	body_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_margin.add_theme_constant_override("margin_left", 10)
	body_margin.add_theme_constant_override("margin_right", 10)
	body_margin.add_theme_constant_override("margin_top", 8)
	body_margin.add_theme_constant_override("margin_bottom", 8)
	v_box.add_child(body_margin)

	var body_vbox = VBoxContainer.new()
	body_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_vbox.add_theme_constant_override("separation", 6)
	body_margin.add_child(body_vbox)

	# 4. Contenedor del mapa con RECORTE ESTRICTO (El zoom nunca se sale del marco)
	map_container = PanelContainer.new()
	map_container.name = "MapContainer"
	map_container.clip_contents = true # <<--- RECORTE TOTAL: Confinamiento estricto
	map_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map_container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	
	var mc_sb = StyleBoxFlat.new()
	mc_sb.bg_color = Color(0.025, 0.023, 0.020, 1.0)
	mc_sb.border_width_left = 1
	mc_sb.border_width_top = 1
	mc_sb.border_width_right = 1
	mc_sb.border_width_bottom = 1
	mc_sb.border_color = Color(0.54, 0.44, 0.27, 0.65)
	mc_sb.set_corner_radius_all(3)
	map_container.add_theme_stylebox_override("panel", mc_sb)
	body_vbox.add_child(map_container)

	map_canvas = Control.new()
	map_canvas.name = "MapCanvas"
	map_canvas.clip_contents = true # <<--- DOBLE RECORTE
	map_canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map_canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	map_canvas.mouse_filter = Control.MOUSE_FILTER_STOP
	map_container.add_child(map_canvas)
	
	map_canvas.draw.connect(_on_canvas_draw)
	map_canvas.gui_input.connect(_on_canvas_gui_input)

	# 5. Barra inferior con leyenda limpia y colores semánticos
	var footer_bar = HBoxContainer.new()
	footer_bar.custom_minimum_size.y = 24
	footer_bar.alignment = BoxContainer.ALIGNMENT_CENTER
	footer_bar.add_theme_constant_override("separation", 16)
	body_vbox.add_child(footer_bar)

	_add_legend_item(footer_bar, "● Tu Nave", Color(0.95, 0.93, 0.88))
	_add_legend_item(footer_bar, "● Clan / Escuadrón", Color(0.20, 0.83, 0.60))
	_add_legend_item(footer_bar, "◆ [P] Portales", Color(0.22, 0.74, 0.97))
	_add_legend_item(footer_bar, "◆ [A] Altares", Color(0.34, 0.88, 0.56))
	_add_legend_item(footer_bar, "● [B] Baúles", Color(0.92, 0.74, 0.30))
	_add_legend_item(footer_bar, "● [N] Nexos / Pilares", Color(0.94, 0.36, 0.34))
	_add_legend_item(footer_bar, "Zoom: Rueda  |  Mover: Arrastre  |  Rumbo: Clic Der", forged.TEXT_SECONDARY)

	get_viewport().size_changed.connect(_update_dialog_layout)
	_update_dialog_layout.call_deferred()

func _update_dialog_layout() -> void:
	if not is_instance_valid(main_panel): return
	var vp = get_viewport()
	if not is_instance_valid(vp): return
	var vp_size = vp.get_visible_rect().size
	if vp_size.x <= 0 or vp_size.y <= 0: return

	# 1. Proporción responsiva: 92% del ancho y 90% del alto
	var target_w = vp_size.x * 0.92
	var target_h = vp_size.y * 0.90

	# 2. En monitores ultra-wide (21:9 o 32:9), limitar ancho para mantener una estética agradable
	var max_aspect_w = target_h * 1.70
	if target_w > max_aspect_w:
		target_w = max_aspect_w

	# 3. Límites mínimos y márgenes de pantalla
	target_w = clampf(target_w, minf(420.0, vp_size.x - 20.0), vp_size.x - 20.0)
	target_h = clampf(target_h, minf(320.0, vp_size.y - 20.0), vp_size.y - 20.0)

	main_panel.custom_minimum_size = Vector2(target_w, target_h)
	main_panel.size = Vector2(target_w, target_h)

	# Centrado exacto en pantalla
	var pos_x = (vp_size.x - target_w) * 0.5
	var pos_y = (vp_size.y - target_h) * 0.5
	main_panel.position = Vector2(round(pos_x), round(pos_y))

	if is_instance_valid(map_canvas):
		_clamp_pan_offset()
		map_canvas.queue_redraw()

func _add_legend_item(parent: Container, label_text: String, col: Color):
	var lbl = Label.new()
	lbl.text = label_text
	lbl.add_theme_font_size_override("font_size", 13)
	lbl.add_theme_color_override("font_color", col)
	parent.add_child(lbl)

func open(zone_id_to_show: String = ""):
	var player = get_tree().get_first_node_in_group("player")
	if zone_id_to_show != "":
		target_zone_id = zone_id_to_show
	elif is_instance_valid(player) and "current_zone" in player:
		target_zone_id = str(player.current_zone)
	else:
		target_zone_id = "1"

	zoom_factor = 1.0
	pan_offset = Vector2.ZERO
	_is_panning = false

	visible = true
	is_dialog_open = true
	_update_dialog_layout()
	_update_header()
	if is_instance_valid(map_canvas):
		map_canvas.queue_redraw()
	UIWindowManager.register_open(self, close, Callable(), main_panel)

func close():
	visible = false
	is_dialog_open = false
	UIWindowManager.register_close(self)

func toggle(zone_id_to_show: String = ""):
	if is_dialog_open:
		close()
	else:
		open(zone_id_to_show)

func _input(event):
	if not visible: return
	if event.is_action_pressed("ui_map"):
		close()
		get_viewport().set_input_as_handled()

func _process(delta):
	if not visible: return
	_redraw_accum += delta
	if _redraw_accum >= 0.05: # 20 FPS de refresco para el mapa completo es ideal y ultra fluido
		_redraw_accum = 0.0
		_update_header()
		if is_instance_valid(map_canvas):
			map_canvas.queue_redraw()

func _update_header():
	if not is_instance_valid(title_lbl): return
	var z_name = "SECTOR DESCONOCIDO"
	if target_zone_id in GameConstants.MAPS_CONFIG:
		z_name = GameConstants.MAPS_CONFIG[target_zone_id].name
	elif int(target_zone_id) >= 500:
		z_name = "INSTANCIA PRIVADA"
	else:
		z_name = "SECTOR " + str(target_zone_id).pad_zeros(2)

	title_lbl.text = "MAPA CARTOGRÁFICO COMPLETO — %s" % z_name.to_upper()
	
	var player = get_tree().get_first_node_in_group("player")
	if is_instance_valid(player):
		var p_zone = str(player.current_zone) if "current_zone" in player else "1"
		if p_zone == target_zone_id:
			coord_lbl.text = "POSICIÓN ACTUAL: X: %d, Y: %d" % [int(player.global_position.x), int(player.global_position.y)]
		else:
			coord_lbl.text = "VISTA REMOTA (Estás en Sector %s)" % p_zone
	else:
		coord_lbl.text = ""

func get_zone_dimensions(zone_id: String) -> Vector2:
	return get_zone_rect(zone_id, get_tree()).size

func _change_zoom(factor: float, focus_pos: Vector2) -> void:
	if not is_instance_valid(map_canvas): return
	var old_zoom = zoom_factor
	zoom_factor = clampf(zoom_factor * factor, 1.0, 5.0)
	if zoom_factor <= 1.02:
		zoom_factor = 1.0
		pan_offset = Vector2.ZERO
	else:
		var center = map_canvas.size / 2.0
		var focus_rel = focus_pos - center - pan_offset
		pan_offset -= focus_rel * ((zoom_factor / old_zoom) - 1.0)
		_clamp_pan_offset()
	map_canvas.queue_redraw()

func _clamp_pan_offset() -> void:
	if not is_instance_valid(map_canvas): return
	var world_rect = get_zone_rect(target_zone_id, get_tree())
	if world_rect.size.x <= 0 or world_rect.size.y <= 0: return
	var canvas_size = map_canvas.size
	if canvas_size.x <= 0 or canvas_size.y <= 0: return
	var base_scale = min(canvas_size.x / world_rect.size.x, canvas_size.y / world_rect.size.y)
	var scale_val = base_scale * zoom_factor
	var map_draw_size = Vector2(world_rect.size.x * scale_val, world_rect.size.y * scale_val)
	var max_pan_x = maxf(0.0, (map_draw_size.x - canvas_size.x) * 0.5 + 30.0)
	var max_pan_y = maxf(0.0, (map_draw_size.y - canvas_size.y) * 0.5 + 30.0)
	pan_offset.x = clampf(pan_offset.x, -max_pan_x, max_pan_x)
	pan_offset.y = clampf(pan_offset.y, -max_pan_y, max_pan_y)

func _on_canvas_gui_input(event: InputEvent):
	# 1. Zoom con la rueda del ratón
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_change_zoom(1.20, event.position)
			get_viewport().set_input_as_handled()
			return
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_change_zoom(1.0 / 1.20, event.position)
			get_viewport().set_input_as_handled()
			return
		elif event.button_index == MOUSE_BUTTON_LEFT:
			_is_panning = true
			_pan_start_pos = event.position
			_pan_start_offset = pan_offset

	if event is InputEventMouseButton and not event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_is_panning = false

	# 2. Paneo con arrastre de ratón al tener zoom
	if event is InputEventMouseMotion and _is_panning and zoom_factor > 1.01:
		var delta = event.position - _pan_start_pos
		pan_offset = _pan_start_offset + delta
		_clamp_pan_offset()
		if is_instance_valid(map_canvas):
			map_canvas.queue_redraw()
		get_viewport().set_input_as_handled()
		return

	# 3. PC: clic derecho. Móvil: toque nativo -> Fijar Rumbo
	var is_nav = false
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		is_nav = true
	elif event is InputEventScreenTouch and event.pressed:
		is_nav = true

	if not is_nav:
		return

	var player = get_tree().get_first_node_in_group("player")
	if not is_instance_valid(player): return
	var p_zone = str(player.current_zone) if "current_zone" in player else "1"
	if p_zone != target_zone_id: return
	
	var world_rect = get_zone_rect(target_zone_id, get_tree())
	var worldW = world_rect.size.x
	var worldH = world_rect.size.y
	var canvas_size = map_canvas.size
	var base_scale = min(canvas_size.x / worldW, canvas_size.y / worldH)
	var scale_val = base_scale * zoom_factor
	var map_draw_size = Vector2(worldW * scale_val, worldH * scale_val)
	var map_draw_offset = ((canvas_size - map_draw_size) / 2.0) + pan_offset
	
	var m_pos = event.position - map_draw_offset
	if m_pos.x >= 0 and m_pos.x <= map_draw_size.x and m_pos.y >= 0 and m_pos.y <= map_draw_size.y:
		var target_world_pos = world_rect.position + Vector2(m_pos.x / scale_val, m_pos.y / scale_val)
		target_world_pos.x = clamp(target_world_pos.x, world_rect.position.x, world_rect.end.x)
		target_world_pos.y = clamp(target_world_pos.y, world_rect.position.y, world_rect.end.y)
		if player.has_method("set_autopilot"):
			player.set_autopilot(target_world_pos)
			print("[WorldMap] Rumbo fijado desde mapa completo a: ", target_world_pos)
			get_viewport().set_input_as_handled()

static var terrain_cache_by_zone: Dictionary = {}
static var terrain_image_by_zone: Dictionary = {}
static var terrain_bounds_by_zone: Dictionary = {}

static func purge_zone_cache(keep_zone_id: String = "") -> void:
	var keys_to_remove = []
	for z in terrain_cache_by_zone.keys():
		if str(z) != keep_zone_id:
			keys_to_remove.append(z)
	for z in keys_to_remove:
		terrain_cache_by_zone.erase(z)
		terrain_image_by_zone.erase(z)
		terrain_bounds_by_zone.erase(z)
	if keys_to_remove.size() > 0:
		print("[WorldMap] 🧹 Caché de mapas purgada (%d zonas liberadas). Zona activa: %s" % [keys_to_remove.size(), keep_zone_id])

static func precache_zone_texture(zone_id: Variant, tree: SceneTree) -> void:
	var z_key = str(zone_id)
	purge_zone_cache(z_key)
	var wr = get_zone_rect(z_key, tree)
	get_or_create_terrain_texture(z_key, wr, tree)

static func export_terrain_texture_to_png(zone_id: Variant, tree: SceneTree, file_path: String) -> bool:
	var z_key = str(zone_id)
	var img: Image = null
	if terrain_image_by_zone.has(z_key):
		img = terrain_image_by_zone[z_key]
	else:
		get_or_create_terrain_texture(zone_id, tree)
		if terrain_image_by_zone.has(z_key):
			img = terrain_image_by_zone[z_key]
	if img:
		var dir_path = file_path.get_base_dir()
		if not DirAccess.dir_exists_absolute(dir_path):
			DirAccess.make_dir_recursive_absolute(dir_path)
		var err = img.save_png(file_path)
		if err == OK:
			print("[WorldMap] 💾 Textura PNG exportada exitosamente a: ", file_path)
			return true
		else:
			print("[WorldMap] ❌ Error guardando PNG: ", err)
	return false

static func _find_terrain_node_recursive(node: Node) -> Node:
	if not is_instance_valid(node):
		return null
	if node.is_class("Terrain3D") or "Terrain3D" in node.name:
		return node
	for child in node.get_children():
		var found = _find_terrain_node_recursive(child)
		if found:
			return found
	return null

static func _get_scene_candidates(z_key: String) -> Array[String]:
	var candidates: Array[String] = []
	if z_key == "1":
		candidates = [
			"res://Mapas/editor_3d/MapEditor3D_1_Loby.tscn",
			"res://Mapas/editor_3d/MapEditor3D_1_Lobby.tscn",
			"res://Mapas/editor_3d/MapEditor3D_1_Mapa_1.tscn"
		]
	else:
		candidates = [
			"res://Mapas/editor_3d/MapEditor3D_" + z_key + "_Mapa_" + z_key + ".tscn",
			"res://Mapas/editor_3d/MapEditor3D_" + z_key + "_Loby.tscn",
			"res://Mapas/editor_3d/MapEditor3D_" + z_key + "_Lobby.tscn"
		]
		var full_cfg = GameConstants.get("FULL_CONFIG")
		if full_cfg and full_cfg.has("gameModes"):
			if full_cfg.gameModes.has("altar_defense"):
				var ad_maps = full_cfg.gameModes.altar_defense.get("maps", [])
				for m in ad_maps:
					if str(m) == z_key:
						candidates.push_front("res://Mapas/editor_3d/MapEditor3D_Evento_2_Defensa_Altar.tscn")
						break
			if full_cfg.gameModes.has("extraction"):
				var ext_maps = full_cfg.gameModes.extraction.get("maps", [])
				if typeof(ext_maps) == TYPE_ARRAY:
					for m in ext_maps:
						if str(m) == z_key:
							candidates.push_front("res://Mapas/editor_3d/MapEditor3D_Evento_1_Extraccion.tscn")
							break
			if full_cfg.gameModes.has("arenas"):
				var am = full_cfg.gameModes.arenas.get("maps", [])
				for m in am:
					if str(m) == z_key:
						candidates.push_front("res://Mapas/editor_3d/MapEditor3D_Evento_3_PVP.tscn")
						break
		if z_key == "13" and not "res://Mapas/editor_3d/MapEditor3D_13_Dungeon_2.tscn" in candidates:
			candidates.push_front("res://Mapas/editor_3d/MapEditor3D_13_Dungeon_2.tscn")
		if z_key == "12" and not "res://Mapas/editor_3d/MapEditor3D_12_Dungeon_1.tscn" in candidates:
			candidates.push_front("res://Mapas/editor_3d/MapEditor3D_12_Dungeon_1.tscn")
		if z_key == "11" and not "res://Mapas/editor_3d/MapEditor3D_Evento_2_Defensa_Altar.tscn" in candidates:
			candidates.push_front("res://Mapas/editor_3d/MapEditor3D_Evento_2_Defensa_Altar.tscn")
		if z_key == "10" and not "res://Mapas/editor_3d/MapEditor3D_Evento_1_Extraccion.tscn" in candidates:
			candidates.push_front("res://Mapas/editor_3d/MapEditor3D_Evento_1_Extraccion.tscn")
		if z_key == "9" and not "res://Mapas/editor_3d/MapEditor3D_Evento_3_PVP.tscn" in candidates:
			candidates.push_front("res://Mapas/editor_3d/MapEditor3D_Evento_3_PVP.tscn")
	return candidates



static func get_zone_rect(zone_id: Variant = "", tree: SceneTree = null) -> Rect2:
	var z_key = str(zone_id)
	if terrain_bounds_by_zone.has(z_key):
		return terrain_bounds_by_zone[z_key]

	# 1. Máxima Prioridad: GameConstants.MAPS_CONFIG (Autoridad del servidor y AdminDash)
	if GameConstants.get("MAPS_CONFIG") and z_key in GameConstants.MAPS_CONFIG:
		var mc = GameConstants.MAPS_CONFIG[z_key]
		if mc.has("width") and float(mc.width) > 0 and mc.has("height") and float(mc.height) > 0:
			var min_x = float(mc.get("minX", 0.0))
			var min_y = float(mc.get("minY", 0.0))
			var w = float(mc.width)
			var h = float(mc.height)
			var r = Rect2(min_x, min_y, w, h)
			terrain_bounds_by_zone[z_key] = r
			return r

	# 2. Si no está en memoria, intentar leer de Server/config.json
	var cfg_path = "res://../Server/config.json"
	if FileAccess.file_exists(cfg_path):
		var f = FileAccess.open(cfg_path, FileAccess.READ)
		if f:
			var p = JSON.new()
			if p.parse(f.get_as_text()) == OK:
				var cdata = p.get_data()
				if cdata is Dictionary and cdata.has("mapsConfig") and cdata.mapsConfig.has(z_key):
					var zcfg = cdata.mapsConfig[z_key]
					var min_x = float(zcfg.get("minX", 0.0))
					var min_y = float(zcfg.get("minY", 0.0))
					var w = float(zcfg.get("width", 10000.0))
					var h = float(zcfg.get("height", 10000.0))
					if w > 0.0 and h > 0.0:
						var r = Rect2(min_x, min_y, w, h)
						terrain_bounds_by_zone[z_key] = r
						return r

	var terrain_node: Node = null
	var scale_factor: float = 0.02
	var correction_z: float = 1.41421356
	var temp_scene_to_free: Node = null

	if tree:
		var map_node = tree.get_first_node_in_group("map")
		var player = tree.get_first_node_in_group("player")
		var cur_zone = str(player.current_zone) if is_instance_valid(player) and "current_zone" in player else ""

		# Intentar obtener el nodo de terreno del mapa activo en el juego
		if is_instance_valid(map_node) and (cur_zone == z_key or z_key == ""):
			terrain_node = map_node.get("terrain_node")
			if not is_instance_valid(terrain_node):
				if is_instance_valid(map_node.get("custom_scene_instance")):
					terrain_node = _find_terrain_node_recursive(map_node.custom_scene_instance)
				elif is_instance_valid(map_node.get("sub_viewport")):
					terrain_node = map_node.sub_viewport.find_child("Terrain3D", true, false)
			if not is_instance_valid(terrain_node):
				terrain_node = map_node.find_child("Terrain3D", true, false)
			if "scale_factor" in map_node: scale_factor = float(map_node.scale_factor)
			if "correction_z" in map_node: correction_z = float(map_node.correction_z)

		# Si es una zona remota o no se encontró en el mapa activo, cargar la escena pre-diseñada
		if not is_instance_valid(terrain_node):
			var candidates = _get_scene_candidates(z_key)
			for p in candidates:
				if ResourceLoader.exists(p):
					var sc_res = load(p)
					if sc_res:
						temp_scene_to_free = sc_res.instantiate()
						_disable_free_editor_textures_recursive(temp_scene_to_free)
						terrain_node = temp_scene_to_free.find_child("Terrain3D", true, false)
						if not is_instance_valid(terrain_node):
							terrain_node = _find_terrain_node_recursive(temp_scene_to_free)
						if is_instance_valid(terrain_node):
							if "scale_factor" in temp_scene_to_free: scale_factor = float(temp_scene_to_free.scale_factor)
							if "correction_z" in temp_scene_to_free: correction_z = float(temp_scene_to_free.correction_z)
							break
						else:
							temp_scene_to_free.queue_free()
							temp_scene_to_free = null

	if is_instance_valid(terrain_node):
		var data = terrain_node.get("data")
		if not is_instance_valid(data) and terrain_node.has_method("get_data"):
			data = terrain_node.get_data()

		if is_instance_valid(data) and data.has_method("get_region_locations"):
			var locs = data.get_region_locations()
			if locs.size() > 0:
				var r_size = float(terrain_node.region_size) if "region_size" in terrain_node else 64.0
				if terrain_node.has_method("get_region_size"):
					r_size = float(terrain_node.get_region_size())
				var v_spacing = float(terrain_node.vertex_spacing) if "vertex_spacing" in terrain_node else 1.0
				if terrain_node.has_method("get_vertex_spacing"):
					v_spacing = float(terrain_node.get_vertex_spacing())
				r_size *= v_spacing

				var min_rx = 999999
				var max_rx = -999999
				var min_rz = 999999
				var max_rz = -999999
				for loc in locs:
					if loc.x < min_rx: min_rx = loc.x
					if loc.x > max_rx: max_rx = loc.x
					if loc.y < min_rz: min_rz = loc.y
					if loc.y > max_rz: max_rz = loc.y

				var t_pos = terrain_node.global_position if terrain_node.is_inside_tree() else terrain_node.position
				var min_x_3d = float(min_rx) * r_size + t_pos.x
				var max_x_3d = float(max_rx + 1) * r_size + t_pos.x
				var min_z_3d = float(min_rz) * r_size + t_pos.z
				var max_z_3d = float(max_rz + 1) * r_size + t_pos.z

				var min_x_2d = min_x_3d / scale_factor
				var max_x_2d = max_x_3d / scale_factor
				var min_y_2d = min_z_3d / (scale_factor * correction_z)
				var max_y_2d = max_z_3d / (scale_factor * correction_z)

				var calculated_rect = Rect2(min_x_2d, min_y_2d, max_x_2d - min_x_2d, max_y_2d - min_y_2d)

				if is_instance_valid(temp_scene_to_free):
					temp_scene_to_free.queue_free()
					temp_scene_to_free = null

				terrain_bounds_by_zone[z_key] = calculated_rect
				return calculated_rect

	if is_instance_valid(temp_scene_to_free):
		temp_scene_to_free.queue_free()
		temp_scene_to_free = null

	# Fallback final si nada funcionó
	var fallback_rect = Rect2(0.0, 0.0, 10000.0, 10000.0)
	terrain_bounds_by_zone[z_key] = fallback_rect
	return fallback_rect

static func get_or_create_terrain_texture(zone_id: Variant, rect_or_width: Variant = null, height_or_tree: Variant = null, tree_arg: SceneTree = null) -> Texture2D:
	var z_key = str(zone_id)
	if terrain_cache_by_zone.has(z_key) and is_instance_valid(terrain_cache_by_zone[z_key]):
		return terrain_cache_by_zone[z_key]

	# 1. Prioridad: cargar la textura satelital fidedigna 1:1 generada para la zona
	var sat_path = "res://Mapas/terrains_2d/terrain_zone_" + z_key + ".png"
	if ResourceLoader.exists(sat_path):
		var res_tex = load(sat_path)
		if res_tex is Texture2D:
			terrain_cache_by_zone[z_key] = res_tex
			return res_tex
	elif FileAccess.file_exists(sat_path):
		var disk_img = Image.load_from_file(sat_path)
		if disk_img and not disk_img.is_empty():
			var sat_tex = ImageTexture.create_from_image(disk_img)
			if is_instance_valid(sat_tex):
				terrain_cache_by_zone[z_key] = sat_tex
				terrain_image_by_zone[z_key] = disk_img
				return sat_tex

	var tree: SceneTree = null
	var world_rect: Rect2 = Rect2(0.0, 0.0, 0.0, 0.0)
	if rect_or_width is SceneTree:
		tree = rect_or_width
	elif rect_or_width is Rect2:
		world_rect = rect_or_width
		if height_or_tree is SceneTree:
			tree = height_or_tree
		elif tree_arg is SceneTree:
			tree = tree_arg
	elif rect_or_width != null and typeof(rect_or_width) in [TYPE_FLOAT, TYPE_INT]:
		var w = float(rect_or_width)
		var h = float(height_or_tree) if height_or_tree != null and typeof(height_or_tree) in [TYPE_FLOAT, TYPE_INT] else w
		world_rect = Rect2(0.0, 0.0, w, h)
		if tree_arg is SceneTree:
			tree = tree_arg
	elif height_or_tree is SceneTree:
		tree = height_or_tree
	elif tree_arg is SceneTree:
		tree = tree_arg

	if world_rect.size.x <= 0.0 or world_rect.size.y <= 0.0:
		world_rect = get_zone_rect(z_key, tree)

	var res = 256  # Resolución óptima para mapas topográficos AAA
	var img = Image.create(res, res, false, Image.FORMAT_RGBA8)
	var heights = []
	heights.resize(res * res)
	for i in range(res * res):
		heights[i] = 0.0
		
	var min_h = 99999.0
	var max_h = -99999.0
	
	var terrain_node = null
	var scale_factor = 0.02
	var correction_z = 1.41421356
	var temp_scene_to_free = null
	
	if tree:
		var map_node = tree.get_first_node_in_group("map")
		var player = tree.get_first_node_in_group("player")
		var cur_zone = str(player.current_zone) if is_instance_valid(player) and "current_zone" in player else ""
		
		# 1. Intentar obtener el nodo de terreno del mapa activo en el juego
		if is_instance_valid(map_node) and (cur_zone == z_key or z_key == ""):
			terrain_node = map_node.get("terrain_node")
			if not is_instance_valid(terrain_node):
				if map_node.has_method("_find_terrain_node_recursive") and is_instance_valid(map_node.get("custom_scene_instance")):
					terrain_node = map_node._find_terrain_node_recursive(map_node.custom_scene_instance)
				elif is_instance_valid(map_node.get("sub_viewport")):
					terrain_node = map_node.sub_viewport.find_child("Terrain3D", true, false)
			if not is_instance_valid(terrain_node):
				terrain_node = map_node.find_child("Terrain3D", true, false)
			if "scale_factor" in map_node: scale_factor = float(map_node.scale_factor)
			if "correction_z" in map_node: correction_z = float(map_node.correction_z)
			
		# 2. Si es una zona remota o no se encontró en el mapa activo, cargar la escena pre-diseñada
		if not is_instance_valid(terrain_node):
			var candidates = _get_scene_candidates(z_key)
			for p in candidates:
				if ResourceLoader.exists(p):
					var sc_res = load(p)
					if sc_res:
						temp_scene_to_free = sc_res.instantiate()
						_disable_free_editor_textures_recursive(temp_scene_to_free)
						terrain_node = temp_scene_to_free.find_child("Terrain3D", true, false)
						if not is_instance_valid(terrain_node):
							terrain_node = _find_terrain_node_recursive(temp_scene_to_free)
						if is_instance_valid(terrain_node):
							if "scale_factor" in temp_scene_to_free: scale_factor = float(temp_scene_to_free.scale_factor)
							if "correction_z" in temp_scene_to_free: correction_z = float(temp_scene_to_free.correction_z)
							break
						else:
							temp_scene_to_free.queue_free()
							temp_scene_to_free = null

	var has_real_terrain = is_instance_valid(terrain_node)
	var step_x = world_rect.size.x / float(res)
	var step_y = world_rect.size.y / float(res)

	if has_real_terrain:
		for y in range(res):
			var wy = world_rect.position.y + (float(y) + 0.5) * step_y
			for x in range(res):
				var wx = world_rect.position.x + (float(x) + 0.5) * step_x
				var pos_3d = Vector3(wx * scale_factor, 0.0, wy * scale_factor * correction_z)
				var h = TerrainCollisionBaker2D.get_height_at_3d_pos(terrain_node, pos_3d)
				if is_nan(h) or is_inf(h): h = 0.0
				heights[y * res + x] = h
				if h < min_h: min_h = h
				if h > max_h: max_h = h

	# Incorporar elevaciones de muros estáticos definidos en MAPS_CONFIG (CSGBox3D, rocas, etc.)
	if GameConstants.get("MAPS_CONFIG") and z_key in GameConstants.MAPS_CONFIG:
		var z_objs = GameConstants.MAPS_CONFIG[z_key].get("objects", [])
		for obj in z_objs:
			if str(obj.get("type", "")) == "wall":
				var ox = float(obj.get("x", 0.0))
				var oy = float(obj.get("y", 0.0))
				var cw = float(obj.get("colWidth", 300.0))
				var ch = float(obj.get("colHeight", 300.0))
				var wall_h = 10.0
				var min_gx = clampi(int(((ox - cw * 0.5) - world_rect.position.x) / step_x), 0, res - 1)
				var max_gx = clampi(int(((ox + cw * 0.5) - world_rect.position.x) / step_x), 0, res - 1)
				var min_gy = clampi(int(((oy - ch * 0.5) - world_rect.position.y) / step_y), 0, res - 1)
				var max_gy = clampi(int(((oy + ch * 0.5) - world_rect.position.y) / step_y), 0, res - 1)
				for gy in range(min_gy, max_gy + 1):
					for gx in range(min_gx, max_gx + 1):
						var idx = gy * res + gx
						heights[idx] = max(heights[idx], wall_h)
						if heights[idx] > max_h: max_h = heights[idx]

	# Liberar escena temporal usada para muestreo
	if is_instance_valid(temp_scene_to_free):
		if temp_scene_to_free.get_parent():
			temp_scene_to_free.get_parent().remove_child(temp_scene_to_free)
		temp_scene_to_free.queue_free()
		temp_scene_to_free = null

	var has_elevation = (max_h - min_h) >= 0.5

	# Si no se detectaron elevaciones (mapa plano o sin datos 3D cargados), usar ruido topográfico armónico SOLO si no hay terreno real
	if not has_elevation and not has_real_terrain:
		var fn = FastNoiseLite.new()
		fn.noise_type = FastNoiseLite.TYPE_SIMPLEX
		fn.seed = int(z_key.to_int()) * 31337 + 1013
		fn.frequency = 0.02
		fn.fractal_type = FastNoiseLite.FRACTAL_RIDGED
		fn.fractal_octaves = 4
		fn.fractal_lacunarity = 2.0
		fn.fractal_gain = 0.5
		
		min_h = 0.0
		max_h = 25.0
		for y in range(res):
			for x in range(res):
				var n = fn.get_noise_2d(float(x), float(y))
				var h = max(0.0, (n + 0.2) * 20.0)
				heights[y * res + x] = h
				if h > max_h: max_h = h
		has_elevation = true

	var h_range = max(max_h - min_h, 0.001)
	var light_dir = Vector2(-0.707, -0.707).normalized()  # Luz procedente del Noroeste (hillshading estándar)
	
	for y in range(res):
		for x in range(res):
			var idx = y * res + x
			var h = heights[idx]
			var norm_h = clamp((h - min_h) / h_range, 0.0, 1.0)
			
			# Suelo base navegable plano: fondo translúcido oscuro perfectamente integrado con el radar (¡SIN CAPA CELESTE!)
			if norm_h < 0.03:
				img.set_pixel(x, y, Color(0.012, 0.03, 0.055, 0.20))
				continue
				
			var x_prev = max(x - 1, 0)
			var x_next = min(x + 1, res - 1)
			var y_prev = max(y - 1, 0)
			var y_next = min(y + 1, res - 1)
			
			var dx = (heights[y * res + x_next] - heights[y * res + x_prev]) / (2.0 * step_x)
			var dy = (heights[y_next * res + x] - heights[y_prev * res + x]) / (2.0 * step_y)
			var slope = Vector2(dx, dy)
			
			# Hillshading: luz y sombra 3D sobre las pendientes
			var hill = slope.dot(light_dir) * 4.5
			var shade = clamp(0.55 + hill, 0.15, 1.40)
			
			# Paleta topográfica AAA (Base oscura mineral -> laderas esmeralda/teal profundo -> crestas cian neón)
			var col_base   = Color(0.02, 0.06, 0.09, 0.85)  # Inicio elevación
			var col_slope  = Color(0.04, 0.16, 0.22, 0.95)  # Ladera
			var col_ridge  = Color(0.08, 0.35, 0.42, 1.00)  # Cresta
			var col_peak   = Color(0.18, 0.65, 0.72, 1.00)  # Cima
			var col_summit = Color(0.60, 0.95, 1.00, 1.00)  # Pico más alto brillante
			
			var c: Color
			if norm_h < 0.25:
				c = col_base.lerp(col_slope, norm_h / 0.25)
			elif norm_h < 0.55:
				c = col_slope.lerp(col_ridge, (norm_h - 0.25) / 0.30)
			elif norm_h < 0.85:
				c = col_ridge.lerp(col_peak, (norm_h - 0.55) / 0.30)
			else:
				c = col_peak.lerp(col_summit, (norm_h - 0.85) / 0.15)
				
			# Aplicar volumen 3D con luz y sombra
			c.r = clamp(c.r * shade, 0.0, 1.0)
			c.g = clamp(c.g * shade, 0.0, 1.0)
			c.b = clamp(c.b * shade, 0.0, 1.0)
			
			# Curvas de nivel topográficas sutiles
			var contour = fmod(norm_h * 12.0, 1.0)
			if contour < 0.09 and norm_h > 0.08:
				c = c.lerp(Color(0.2, 0.9, 1.0, 1.0), 0.45)
			
			# Suavizado de bordes del mapa (evitar costuras duras en los límites del mundo)
			var edge_dist = min(min(x, res - 1 - x), min(y, res - 1 - y))
			if edge_dist < 4:
				c.a *= float(edge_dist) / 4.0
				
			img.set_pixel(x, y, c)
		
	terrain_image_by_zone[z_key] = img
	var tex = ImageTexture.create_from_image(img)
	terrain_cache_by_zone[z_key] = tex
	print("[WorldMap] ✅ Textura relieve AAA generada para Zona ", z_key, " Rect: ", world_rect)
	return tex

func _draw_local_player(c: Control, pos: Vector2, heading_angle: float):
	c.draw_circle(pos, 8.5, Color(0.0, 0.92, 1.0, 0.22))
	var cone_len = 18.0
	var cone_spread = 0.32
	var cone_arc_pts = PackedVector2Array([pos])
	for i in range(8):
		var frac = float(i) / 7.0
		var a = (heading_angle - cone_spread) + frac * (cone_spread * 2.0)
		cone_arc_pts.append(pos + Vector2.RIGHT.rotated(a) * cone_len)
	c.draw_colored_polygon(cone_arc_pts, Color(0.0, 0.95, 1.0, 0.28))
	c.draw_polyline(cone_arc_pts, Color(0.0, 0.95, 1.0, 0.55), 1.0)
	var fwd = Vector2.RIGHT.rotated(heading_angle)
	var right = Vector2.DOWN.rotated(heading_angle)
	var nose = pos + fwd * 8.5
	var left_wing = pos - fwd * 5.0 - right * 6.5
	var right_wing = pos - fwd * 5.0 + right * 6.5
	var engine_indent = pos - fwd * 2.5
	var ship_poly = PackedVector2Array([nose, right_wing, engine_indent, left_wing])
	c.draw_colored_polygon(ship_poly, Color(0.0, 0.92, 1.0, 0.95))
	c.draw_polyline(ship_poly, Color.WHITE, 1.2, true)
	c.draw_circle(engine_indent, 2.0, Color(1.0, 0.5, 0.1))
	c.draw_circle(engine_indent, 1.0, Color.WHITE)


func _on_canvas_draw():
	if not is_instance_valid(map_canvas): return
	var canvas = map_canvas
	var world_rect = get_zone_rect(target_zone_id, get_tree())
	var worldW = world_rect.size.x
	var worldH = world_rect.size.y
	if worldW <= 0 or worldH <= 0: return

	var canvas_size = canvas.size
	var base_scale = min(canvas_size.x / worldW, canvas_size.y / worldH)
	var scale_val = base_scale * zoom_factor
	var map_draw_size = Vector2(worldW * scale_val, worldH * scale_val)
	var map_draw_offset = ((canvas_size - map_draw_size) / 2.0) + pan_offset

	var player = get_tree().get_first_node_in_group("player")
	var is_player_in_zone = false
	if is_instance_valid(player):
		var p_zone = str(player.current_zone) if "current_zone" in player else "1"
		is_player_in_zone = (p_zone == target_zone_id)

	# 1. Fondo del lienzo
	canvas.draw_rect(Rect2(Vector2.ZERO, canvas_size), Color(0.01, 0.025, 0.04, 1.0), true)

	# Transformación al área del mapa con soporte para zoom y paneo interactivo
	canvas.draw_set_transform(map_draw_offset)

	var map_rect = Rect2(Vector2.ZERO, map_draw_size)

	# 2. Textura de relieve de terreno AAA con curvas de nivel y sombreado topográfico
	var terrain_tex = get_or_create_terrain_texture(target_zone_id, world_rect, get_tree())
	if is_instance_valid(terrain_tex):
		canvas.draw_texture_rect(terrain_tex, map_rect, false)
	else:
		# Fondo holográfico de sector
		canvas.draw_rect(map_rect, Color(0.02, 0.06, 0.09, 0.9), true)

	# 3. Borde del sector (sin cuadrícula intrusiva)
	canvas.draw_rect(map_rect, Color(0.0, 0.85, 1.0, 0.6), false, 1.5)

	var font = canvas.get_theme_font("font")

	# 4. Dibujar Objetos y estructuras del mapa desde GameConstants.MAPS_CONFIG (Íconos clásicos y limpios con letras)
	if target_zone_id in GameConstants.MAPS_CONFIG:
		var zone_cfg = GameConstants.MAPS_CONFIG[target_zone_id]
		if zone_cfg.has("objects") and zone_cfg.objects is Array:
			for obj in zone_cfg.objects:
				if not (obj is Dictionary and obj.has("x") and obj.has("y")): continue
				var obj_pos = Vector2(
					(float(obj.x) - world_rect.position.x) * scale_val,
					(float(obj.y) - world_rect.position.y) * scale_val
				)
				var obj_type = str(obj.get("type", "chest"))
				var show_explicit = obj.get("show_on_minimap", false) == true or obj.get("showOnMinimap", false) == true
				var obj_label = str(obj.get("label", "")).to_lower()
				var asset_path = str(obj.get("assetPath", "")).to_lower()
				if obj_type == "wall" and (obj_label.contains("altar") or asset_path.contains("altar")):
					obj_type = "altar"

				match obj_type:
					"altar":
						canvas.draw_circle(obj_pos, 7.0, Color(0.0, 1.0, 0.5, 0.95))
						canvas.draw_circle(obj_pos, 10.0, Color(0.0, 1.0, 0.5, 0.3), false, 1.5)
						canvas.draw_string(font, obj_pos + Vector2(-3.5, 3.5), "A", HORIZONTAL_ALIGNMENT_CENTER, -1, 9, Color.WHITE)
					"chest", "vault":
						canvas.draw_circle(obj_pos, 6.0, Color(1.0, 0.85, 0.0, 0.95))
						canvas.draw_circle(obj_pos, 8.5, Color(1.0, 0.85, 0.0, 0.25), false, 1.5)
						canvas.draw_string(font, obj_pos + Vector2(-3.0, 3.0), "B", HORIZONTAL_ALIGNMENT_CENTER, -1, 8, Color.WHITE)
					"door", "portal":
						var target_zone = str(obj.get("targetZoneId", obj.get("targetZone", "")))
						if GameConstants.get("MAPS_CONFIG") and GameConstants.MAPS_CONFIG.has(target_zone):
							var t_cfg = GameConstants.MAPS_CONFIG[target_zone]
							if t_cfg.has("visible") and t_cfg.get("visible") == false:
								continue
						canvas.draw_circle(obj_pos, 7.0, Color(0.0, 0.9, 1.0, 0.9))
						canvas.draw_circle(obj_pos, 10.0, Color(0.0, 0.9, 1.0, 0.3), false, 1.5)
						canvas.draw_string(font, obj_pos + Vector2(-3.0, 3.5), "P", HORIZONTAL_ALIGNMENT_CENTER, -1, 9, Color.WHITE)
						
						# Label con el nombre del destino del portal
						var p_dest_name = ""
						if GameConstants.MAPS_CONFIG.has(target_zone):
							p_dest_name = GameConstants.MAPS_CONFIG[target_zone].get("name", "Sector " + target_zone)
						else:
							p_dest_name = "Sector " + target_zone
						canvas.draw_string(font, obj_pos + Vector2(14, 4), p_dest_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.0, 0.9, 1.0, 0.85))
					"nexus":
						var team = str(obj.get("team", "red")).to_lower()
						var base_color = Color(1.0, 0.15, 0.15) if team == "red" else Color(0.15, 0.5, 1.0)
						canvas.draw_circle(obj_pos, 7.0, base_color)
						canvas.draw_circle(obj_pos, 11.0, Color(base_color.r, base_color.g, base_color.b, 0.3), false, 1.5)
						canvas.draw_string(font, obj_pos + Vector2(-3.5, 3.5), "N", HORIZONTAL_ALIGNMENT_CENTER, -1, 9, Color.WHITE)
					"pillar":
						var team = str(obj.get("team", "neutral")).to_lower()
						var base_color = Color(0.85, 0.85, 0.85)
						if team == "red": base_color = Color(0.9, 0.2, 0.2)
						elif team == "blue": base_color = Color(0.2, 0.4, 0.9)
						canvas.draw_circle(obj_pos, 5.5, base_color)
						canvas.draw_circle(obj_pos, 8.0, Color(base_color.r, base_color.g, base_color.b, 0.3), false, 1.5)
						canvas.draw_string(font, obj_pos + Vector2(-3.0, 3.0), "C", HORIZONTAL_ALIGNMENT_CENTER, -1, 8, Color.WHITE)
					"tower":
						canvas.draw_circle(obj_pos, 6.0, Color(1.0, 0.55, 0.0, 0.9))
						canvas.draw_circle(obj_pos, 8.5, Color(1.0, 0.55, 0.0, 0.25), false, 1.5)
						canvas.draw_string(font, obj_pos + Vector2(-3.0, 3.0), "T", HORIZONTAL_ALIGNMENT_CENTER, -1, 8, Color.WHITE)
					"market":
						canvas.draw_circle(obj_pos, 6.0, Color(1.0, 0.8, 0.2, 0.95))
						canvas.draw_circle(obj_pos, 8.5, Color(1.0, 0.8, 0.2, 0.25), false, 1.5)
						canvas.draw_string(font, obj_pos + Vector2(-2.5, 3.0), "$", HORIZONTAL_ALIGNMENT_CENTER, -1, 8, Color.WHITE)
					_:
						if show_explicit:
							canvas.draw_circle(obj_pos, 5.0, Color(0.0, 0.9, 1.0, 0.85))
							var ml = obj.get("minimap_letter", obj.get("letter", "*"))
							canvas.draw_string(font, obj_pos + Vector2(-2.5, 3.0), str(ml), HORIZONTAL_ALIGNMENT_CENTER, -1, 8, Color.WHITE)

	# 5. Dibujar Jugadores Remotos si estamos en este sector
	if is_player_in_zone:
		var pm = get_node_or_null("/root/PartyManager")
		for ent in get_tree().get_nodes_in_group("remote_players"):
			if is_instance_valid(ent) and not ent.get("is_dead") and ent.visible:
				var rpos = Vector2(
					(ent.global_position.x - world_rect.position.x) * scale_val,
					(ent.global_position.y - world_rect.position.y) * scale_val
				)
				var ent_name = str(ent.get("username")).to_upper()
				var is_party = false
				var is_clan = false
				if pm and pm.current_party and pm.current_party.get("names", []) is Array:
					for n in pm.current_party.names:
						if str(n).to_upper() == ent_name:
							is_party = true; break
				if not is_party and is_instance_valid(player):
					var my_clan = player.get("clanId")
					var remote_clan = ent.get("clanId")
					if my_clan != null and str(my_clan) != "" and str(my_clan) != "0" and str(my_clan) == str(remote_clan):
						is_clan = true

				var dot_col = Color(1, 1, 0)
				if is_clan: dot_col = Color(0, 1, 0)
				elif is_party: dot_col = Color(0, 1, 1)
				canvas.draw_circle(rpos, 3.5, dot_col)

		# 6. Jugador Local en el mapa completo
		if is_instance_valid(player):
			var p_pos = Vector2(
				(player.global_position.x - world_rect.position.x) * scale_val,
				(player.global_position.y - world_rect.position.y) * scale_val
			)
			_draw_local_player(canvas, p_pos, player.rotation)

			# Trayectoria de autopiloto si está activo
			if player.get("is_autopilot_active") and player.get("target_position"):
				var tgt_pos = Vector2(
					(player.target_position.x - world_rect.position.x) * scale_val,
					(player.target_position.y - world_rect.position.y) * scale_val
				)
				canvas.draw_line(p_pos, tgt_pos, Color(0.0, 1.0, 0.5, 0.6), 1.5)
				canvas.draw_circle(tgt_pos, 4.0, Color(0.0, 1.0, 0.5, 0.9))

	# 7. Indicadores cardinales (N, S, E, O)
	var margin_px = 14.0
	var cardinals = [
		{"label": "N", "pos": Vector2(map_draw_size.x / 2.0, margin_px)},
		{"label": "S", "pos": Vector2(map_draw_size.x / 2.0, map_draw_size.y - margin_px)},
		{"label": "E", "pos": Vector2(map_draw_size.x - margin_px, map_draw_size.y / 2.0)},
		{"label": "O", "pos": Vector2(margin_px, map_draw_size.y / 2.0)}
	]
	for c in cardinals:
		canvas.draw_string(font, c.pos - Vector2(4, -4), c.label, HORIZONTAL_ALIGNMENT_CENTER, -1, 10, Color(0.0, 1.0, 1.0, 0.75))

	canvas.draw_set_transform(Vector2.ZERO)

static func _disable_free_editor_textures_recursive(node: Node) -> void:
	if not is_instance_valid(node):
		return
	if "free_editor_textures" in node:
		node.set("free_editor_textures", false)
	for child in node.get_children():
		_disable_free_editor_textures_recursive(child)

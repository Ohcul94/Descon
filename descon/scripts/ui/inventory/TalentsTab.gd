extends Control

# TalentsTab.gd - ÁRBOL DE TALENTOS VISUAL (v3.0)
# - Left-click: agregar punto pendiente
# - Right-click: quitar punto pendiente (solo los no guardados)
# - Zoom hacia mouse con rueda
# - Guardar/Cancelar puntos pendientes
# - Reset para devolver puntos ya guardados

const StatColors = preload("res://scripts/ui/StatColors.gd")

var inv_main = null
var talent_system = null

# Config del servidor
var talents_config: Dictionary = {}
var talents_list: Array = []
var nodes_data: Dictionary = {}
var connections_data: Array = []
var locked_config: Array = []

# Estado del jugador (guardado en servidor)
var player_skill_tree: Dictionary = {}
var skill_points: int = 0

# Puntos pendientes (no guardados aún): { "talent_id": cantidad_pendiente }
var pending_points: Dictionary = {}
var total_pending_cost: int = 0

# Canvas state
var zoom_level: float = 0.85
var _target_zoom: float = 0.85
var _zoom_anchor_screen: Vector2 = Vector2.ZERO
var _is_smooth_zooming: bool = false
var pan_offset: Vector2 = Vector2.ZERO
var _pan_velocity: Vector2 = Vector2.ZERO
var is_panning: bool = false
var pan_start: Vector2 = Vector2.ZERO
var _press_node_id: String = ""
var _drag_moved: bool = false
var _camera_ready: bool = false
var hovered_node_id: String = ""

# Soporte táctil / Android (multi-touch pinch-to-zoom + drag)
var _active_touches: Dictionary = {} # finger_index -> local Vector2
var _touch_primary_idx: int = -1
var _touch_press_pos: Vector2 = Vector2.ZERO
var _touch_drag_moved: bool = false
var _touch_press_node_id: String = ""
var _pinch_active: bool = false
var _pinch_prev_dist: float = 0.0
var _pinch_prev_center: Vector2 = Vector2.ZERO
var _last_drag_msec: int = 0
var _last_drag_delta: Vector2 = Vector2.ZERO

# Cachés O(1) para rendimiento fluido (60+ FPS en PC y Android)
var _talent_by_id: Dictionary = {}
var _cat_idx_by_id: Dictionary = {}
var _locked_ids: Dictionary = {}
var _incoming_by_id: Dictionary = {}
var _node_pos_world: Dictionary = {}
var _conn_curves: Array = []
var _bounds_cached: Rect2 = Rect2(Vector2(-200, -200), Vector2(400, 400))
var _cat_nebulas: Array = [] # { "center": Vector2, "radius": float, "color": Color }
var _unit_hex_pts: PackedVector2Array = PackedVector2Array()
var _unit_oct_pts: PackedVector2Array = PackedVector2Array()
var _unit_diamond_pts: PackedVector2Array = PackedVector2Array()

# UI references
var tree_canvas: Control
var points_label: Label
var pending_label: Label
var save_btn: Button
var cancel_btn: Button
var reset_btn: Button
var summary_btn: Button
var summary_panel: PanelContainer
var summary_rtl: RichTextLabel
var summary_header_label: Label
var tooltip_rtl: RichTextLabel
var tooltip_panel: PanelContainer
var tooltip_style_box: StyleBoxFlat
var tooltip_icon_rect: TextureRect
var tooltip_frame_rect: TextureRect
var tooltip_title_lbl: Label
var tooltip_sub_lbl: Label
var tooltip_lvl_lbl: Label

# Categorías dinámicas
var categories_list: Array = []

# Caché local de texturas de iconos (además de InventoryCache)
var _icon_tex_cache: Dictionary = {}
var _circ_icon_cache: Dictionary = {}
var _circ_icon_gray_cache: Dictionary = {}
var _frame_tex_cache: Dictionary = {}
var _frame_tex_gray_cache: Dictionary = {}
const FRAME_PATHS: Dictionary = {
	"small": "res://assets/Talentos/Marcos/MarcoPequeno.png",
	"notable": "res://assets/Talentos/Marcos/MarcoNotable.png",
	"keystone": "res://assets/Talentos/Marcos/MarcoKeystone.png"
}

# Colores (dinámicos desde config)
var cat_colors: Dictionary = {}
var cat_colors_dark: Dictionary = {}

# Tamaños de nodo
var node_types: Dictionary = {
	"small": {"radius": 24.0, "border": 2.0, "glow": 0.3},
	"notable": {"radius": 33.0, "border": 3.0, "glow": 0.6},
	"keystone": {"radius": 44.0, "border": 4.0, "glow": 1.0}
}

func setup(p_inv_main):
	inv_main = p_inv_main
	mouse_filter = Control.MOUSE_FILTER_PASS
	_init_unit_shapes()
	# set_script() en runtime puede no habilitar _input/_process solo; forzarlo
	set_process_input(true)
	set_process(true)

func _init_unit_shapes():
	_unit_hex_pts.clear()
	for i in range(6):
		var a = PI / 3.0 * i - PI / 6.0
		_unit_hex_pts.append(Vector2(cos(a), sin(a)))
	_unit_oct_pts.clear()
	for i in range(8):
		var ao = PI / 4.0 * i - PI / 8.0
		var ai = ao + PI / 8.0
		_unit_oct_pts.append(Vector2(cos(ao), sin(ao)))
		_unit_oct_pts.append(Vector2(cos(ai), sin(ai)) * 0.84)
	_unit_diamond_pts = PackedVector2Array([
		Vector2(0, -1), Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0)
	])

func _process(delta: float):
	if not tree_canvas or not is_visible_in_tree():
		return
	var needs_redraw = false

	# Smooth zoom (rueda de mouse / botones + y -)
	if _is_smooth_zooming:
		var old_zoom = zoom_level
		var t = clampf(delta * 16.0, 0.0, 1.0)
		zoom_level = lerp(zoom_level, _target_zoom, t)
		if abs(zoom_level - _target_zoom) < 0.002:
			zoom_level = _target_zoom
			_is_smooth_zooming = false
		if not is_equal_approx(old_zoom, zoom_level):
			var world_under = (_zoom_anchor_screen - pan_offset) / old_zoom
			pan_offset = _zoom_anchor_screen - world_under * zoom_level
			_clamp_pan()
			needs_redraw = true

	# Inercia suave de arrastre (solo cuando no se está arrastrando ni haciendo pinch)
	if not is_panning and not _pinch_active and _active_touches.is_empty():
		if _pan_velocity.length_squared() > 4.0:
			pan_offset += _pan_velocity * delta
			_pan_velocity *= exp(-8.5 * delta)
			_clamp_pan()
			needs_redraw = true
		elif _pan_velocity.length_squared() > 0.0:
			_pan_velocity = Vector2.ZERO

	if needs_redraw:
		tree_canvas.queue_redraw()

func update_ui():
	if not inv_main:
		return

	talent_system = get_tree().get_first_node_in_group("talent_system")
	if not is_instance_valid(talent_system):
		var p = get_tree().get_first_node_in_group("player")
		if p:
			talent_system = p.get_node_or_null("TalentSystem")

	# Limpiar
	for n in get_children():
		remove_child(n)
		n.queue_free()

	# Reset pending
	pending_points.clear()
	total_pending_cost = 0

	# Reconstrucción → nueva cámara (centrar una vez en el próximo resize)
	_camera_ready = false
	is_panning = false
	_is_smooth_zooming = false
	_pan_velocity = Vector2.ZERO
	_active_touches.clear()
	_pinch_active = false
	_touch_primary_idx = -1
	_press_node_id = ""
	_drag_moved = false
	hovered_node_id = ""
	tree_canvas = null

	# Cargar config
	_load_talents_config()

	if not is_instance_valid(talent_system):
		var err = Label.new()
		err.text = "ERROR: SISTEMA DE TALENTOS NO INICIALIZADO"
		err.horizontal_alignment = 1
		err.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
		add_child(err)
		return

	_build_ui()

func _load_talents_config():
	if NetworkManager and NetworkManager.server_config:
		var tc = NetworkManager.server_config.get("talentsConfig", {})
		talents_config = tc
		talents_list = tc.get("talents", [])
		nodes_data = tc.get("nodes", {})
		connections_data = tc.get("connections", [])
		locked_config = NetworkManager.server_config.get("talentsLockedConfig", [])
		# Cargar categorías dinámicas
		_load_categories_from_config(tc)

	if is_instance_valid(talent_system):
		player_skill_tree = talent_system.skill_tree.duplicate(true)
		skill_points = talent_system.skill_points

	_rebuild_caches()

func _rebuild_caches():
	_talent_by_id.clear()
	_cat_idx_by_id.clear()
	_locked_ids.clear()
	_incoming_by_id.clear()
	_node_pos_world.clear()
	_conn_curves.clear()
	_cat_nebulas.clear()

	# 1. Mapa O(1) de talentos e índices por categoría
	var cat_counters: Dictionary = {}
	for t in talents_list:
		var tid = str(t.get("id", ""))
		if tid == "":
			continue
		_talent_by_id[tid] = t
		var cat = str(t.get("category", ""))
		var idx = int(cat_counters.get(cat, 0))
		_cat_idx_by_id[tid] = idx
		cat_counters[cat] = idx + 1

	# 2. Caché de bloqueos
	var unlocks: Array = []
	if talent_system and talent_system.has_method("get_unlocks"):
		unlocks = talent_system.get_unlocks()
	var locked_lookup: Dictionary = {}
	for locked in locked_config:
		var lcat = str(locked.get("category", ""))
		var lidx = int(locked.get("index", -1))
		locked_lookup[lcat + ":" + str(lidx)] = true
	for tid in _talent_by_id:
		var t = _talent_by_id[tid]
		var cat = str(t.get("category", ""))
		var idx = int(_cat_idx_by_id.get(tid, -1))
		var key = cat + ":" + str(idx)
		if locked_lookup.has(key):
			if not (("talent:" + key) in unlocks):
				_locked_ids[tid] = true

	# 3. Posiciones mundo + bounds + nebulosas por categoría
	var min_p = Vector2(INF, INF)
	var max_p = Vector2(-INF, -INF)
	var cat_sums: Dictionary = {}
	var cat_counts: Dictionary = {}
	for nid in nodes_data:
		var nd = nodes_data[nid]
		var p = Vector2(float(nd.get("x", 0)), float(nd.get("y", 0)))
		_node_pos_world[nid] = p
		min_p.x = min(min_p.x, p.x)
		min_p.y = min(min_p.y, p.y)
		max_p.x = max(max_p.x, p.x)
		max_p.y = max(max_p.y, p.y)
		var t = _talent_by_id.get(nid, {})
		var cat = str(t.get("category", ""))
		if cat != "":
			cat_sums[cat] = cat_sums.get(cat, Vector2.ZERO) + p
			cat_counts[cat] = int(cat_counts.get(cat, 0)) + 1

	if min_p.x == INF:
		_bounds_cached = Rect2(Vector2(-250, -250), Vector2(500, 500))
	else:
		var pad = 220.0
		_bounds_cached = Rect2(min_p - Vector2(pad, pad), (max_p - min_p) + Vector2(pad * 2.0, pad * 2.0))

	for cat in cat_sums:
		var cnt = int(cat_counts.get(cat, 1))
		var center = cat_sums[cat] / float(max(cnt, 1))
		var max_d = 260.0
		for nid in _node_pos_world:
			var t = _talent_by_id.get(nid, {})
			if str(t.get("category", "")) == cat:
				max_d = max(max_d, center.distance_to(_node_pos_world[nid]) + 90.0)
		_cat_nebulas.append({
			"center": center,
			"radius": min(max_d, 780.0),
			"color": cat_colors.get(cat, Color.CYAN)
		})

	# 4. Conexiones entrantes y curvas Bézier orgánicas precalculadas (espacio mundo)
	var SEGMENTS = 10
	for conn in connections_data:
		var from_id = str(conn.get("from", ""))
		var to_id = str(conn.get("to", ""))
		if not _node_pos_world.has(from_id) or not _node_pos_world.has(to_id):
			continue
		if not _incoming_by_id.has(to_id):
			_incoming_by_id[to_id] = []
		_incoming_by_id[to_id].append(from_id)

		var p0: Vector2 = _node_pos_world[from_id]
		var p1: Vector2 = _node_pos_world[to_id]
		var mid = (p0 + p1) * 0.5
		var d = p1 - p0
		var dist = d.length()
		var ctrl = mid
		if dist > 1.0:
			var perp = Vector2(-d.y, d.x) / dist
			# Orientar la curvatura de forma orgánica respecto al origen (efecto constelación / PoE)
			var cross = mid.x * d.y - mid.y * d.x
			var sign_dir = 1.0 if cross >= 0.0 else -1.0
			# Curva más pronunciada en arcos largos/puentes, sutil en enlaces cortos
			var bend = clampf(dist * 0.14, 6.0, 58.0) * sign_dir
			# Si está cerca del origen (anillo de puentes), curvar ligeramente hacia afuera
			if mid.length() < 460.0:
				var out_dir = mid.normalized() if mid.length() > 1.0 else perp
				if out_dir.dot(perp * sign_dir) < 0.0:
					bend = -bend
			ctrl = mid + perp * bend

		var pts = PackedVector2Array()
		pts.resize(SEGMENTS + 1)
		var cmin = p0
		var cmax = p0
		for i in range(SEGMENTS + 1):
			var u = float(i) / float(SEGMENTS)
			var inv = 1.0 - u
			var pt = (inv * inv) * p0 + (2.0 * inv * u) * ctrl + (u * u) * p1
			pts[i] = pt
			cmin.x = min(cmin.x, pt.x)
			cmin.y = min(cmin.y, pt.y)
			cmax.x = max(cmax.x, pt.x)
			cmax.y = max(cmax.y, pt.y)

		var from_t = _talent_by_id.get(from_id, {})
		var cat_col = cat_colors.get(str(from_t.get("category", "")), Color.CYAN)
		_conn_curves.append({
			"from": from_id,
			"to": to_id,
			"pts": pts,
			"rect": Rect2(cmin, cmax - cmin),
			"color": cat_col
		})

func _load_categories_from_config(tc: Dictionary):
	cat_colors.clear()
	cat_colors_dark.clear()
	var categories = tc.get("categories", [])
	# Si no hay categorías en config, usar las defaults
	if categories.size() == 0:
		categories = [
			{"id": "engineering", "name": "Ingeniería", "color": "#00d2ff", "emoji": "🛠️"},
			{"id": "combat", "name": "Combate", "color": "#ff3131", "emoji": "⚔️"},
			{"id": "science", "name": "Ciencia", "color": "#be31ff", "emoji": "🔬"}
		]
	categories_list = categories.duplicate(true)
	for cat in categories_list:
		var id = cat.get("id", "")
		var hex = cat.get("color", "#888888")
		if id != "":
			cat_colors[id] = Color.html(hex)
			var c = Color.html(hex)
			cat_colors_dark[id] = Color(c.r * 0.3, c.g * 0.3, c.b * 0.3)

func _build_ui():
	# Evitar que cualquier elemento de la pestaña desborde hacia los lados
	clip_contents = true

	var master_v = VBoxContainer.new()
	master_v.name = "TalentsMasterVBox"
	master_v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	master_v.mouse_filter = Control.MOUSE_FILTER_PASS
	master_v.clip_contents = true
	add_child(master_v)

	# ═══ Header ═══
	const _ForgedT = preload("res://scripts/ui/ForgedUIStyle.gd")
	var header_margin = MarginContainer.new()
	header_margin.name = "TalentsHeaderMargin"
	header_margin.add_theme_constant_override("margin_left", 14)
	header_margin.add_theme_constant_override("margin_right", 14)
	header_margin.add_theme_constant_override("margin_top", 4)
	header_margin.add_theme_constant_override("margin_bottom", 4)
	master_v.add_child(header_margin)

	var header = HBoxContainer.new()
	header.name = "TalentsHeader"
	header.mouse_filter = Control.MOUSE_FILTER_PASS
	header.add_theme_constant_override("separation", 8)
	header_margin.add_child(header)

	points_label = Label.new()
	points_label.add_theme_font_size_override("font_size", 13)
	points_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header.add_child(points_label)

	var sep1 = VSeparator.new()
	sep1.custom_minimum_size.x = 2
	header.add_child(sep1)

	pending_label = Label.new()
	pending_label.add_theme_font_size_override("font_size", 12)
	pending_label.visible = false
	header.add_child(pending_label)

	var spacer = Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(spacer)

	# Estilo unificado para botones de la cabecera (RESUMEN y RESET idénticos)
	var hdr_btn_n = StyleBoxFlat.new()
	hdr_btn_n.bg_color = Color(0.088, 0.080, 0.070, 0.96)
	hdr_btn_n.border_color = Color(0.56, 0.45, 0.28, 0.90)
	hdr_btn_n.set_border_width_all(1)
	hdr_btn_n.border_width_bottom = 2
	hdr_btn_n.set_corner_radius_all(3)
	hdr_btn_n.content_margin_left = 10
	hdr_btn_n.content_margin_right = 12
	hdr_btn_n.content_margin_top = 4
	hdr_btn_n.content_margin_bottom = 4

	var hdr_btn_h = hdr_btn_n.duplicate()
	hdr_btn_h.bg_color = Color(0.145, 0.125, 0.098, 0.98)
	hdr_btn_h.border_color = _ForgedT.GOLD_BRIGHT

	var hdr_btn_p = hdr_btn_n.duplicate()
	hdr_btn_p.bg_color = Color(0.045, 0.040, 0.034, 0.98)
	hdr_btn_p.border_color = _ForgedT.GOLD_BRIGHT

	var apply_hdr_btn_style := func(b: Button, tex: Texture2D):
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(0, 30)
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		b.add_theme_font_size_override("font_size", 11)
		b.add_theme_color_override("font_color", _ForgedT.TEXT_TITLE)
		b.add_theme_color_override("font_hover_color", _ForgedT.GOLD_BRIGHT)
		b.add_theme_color_override("font_pressed_color", _ForgedT.GOLD_BRIGHT)
		b.add_theme_stylebox_override("normal", hdr_btn_n)
		b.add_theme_stylebox_override("hover", hdr_btn_h)
		b.add_theme_stylebox_override("pressed", hdr_btn_p)
		if tex != null:
			b.icon = tex
			b.add_theme_constant_override("icon_max_width", 16)
			b.add_theme_constant_override("h_separation", 6)

	# Botón de resumen de beneficios
	summary_btn = Button.new()
	summary_btn.text = "RESUMEN"
	apply_hdr_btn_style.call(summary_btn, _ForgedT.get_texture("res://assets/UI/MiniIcons/icon_Stats.png"))
	summary_btn.tooltip_text = "Ver desglose detallado de bonificaciones activas del árbol"
	summary_btn.pressed.connect(_toggle_summary_panel)
	header.add_child(summary_btn)

	# Botones de acción
	save_btn = Button.new()
	save_btn.text = "GUARDAR"
	save_btn.focus_mode = Control.FOCUS_NONE
	save_btn.visible = false
	save_btn.pressed.connect(_on_save_pressed)
	header.add_child(save_btn)

	cancel_btn = Button.new()
	cancel_btn.text = "CANCELAR"
	cancel_btn.focus_mode = Control.FOCUS_NONE
	cancel_btn.visible = false
	cancel_btn.pressed.connect(_on_cancel_pressed)
	header.add_child(cancel_btn)

	reset_btn = Button.new()
	reset_btn.text = "RESET"
	apply_hdr_btn_style.call(reset_btn, _ForgedT.get_texture(_ForgedT.TEX_RESET_BTN))
	reset_btn.tooltip_text = "Restablecer todos los talentos"
	reset_btn.pressed.connect(_on_reset_pressed)
	header.add_child(reset_btn)

	# ═══ Contenedor Horizontal para Canvas + Panel Lateral (evita overflow fuera de ventana) ═══
	var body_h = HBoxContainer.new()
	body_h.name = "BodyHBox"
	body_h.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_h.mouse_filter = Control.MOUSE_FILTER_PASS
	body_h.add_theme_constant_override("separation", 6)
	body_h.clip_contents = true
	master_v.add_child(body_h)

	# ═══ Canvas ═══
	tree_canvas = Control.new()
	tree_canvas.name = "TreeCanvas"
	tree_canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tree_canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tree_canvas.mouse_filter = Control.MOUSE_FILTER_STOP
	tree_canvas.clip_contents = true
	body_h.add_child(tree_canvas)

	tree_canvas.draw.connect(_on_tree_draw)
	tree_canvas.gui_input.connect(_on_tree_input)
	tree_canvas.mouse_exited.connect(_on_tree_mouse_exit)

	# Centrar una sola vez tras el primer resize (no recentrar en cada layout:
	# eso reseteaba la cámara y "parpadeaba" el árbol al arrastrar / abrir paneles)
	tree_canvas.resized.connect(_on_tree_canvas_resized)
	call_deferred("_on_tree_canvas_resized")

	# ═══ Controles flotantes de Zoom / Centrado (ideales para Android y PC) ═══
	var zoom_bar = VBoxContainer.new()
	zoom_bar.name = "FloatingZoomControls"
	zoom_bar.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	zoom_bar.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	zoom_bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	zoom_bar.offset_right = -14
	zoom_bar.offset_bottom = -14
	zoom_bar.add_theme_constant_override("separation", 6)
	zoom_bar.mouse_filter = Control.MOUSE_FILTER_PASS
	zoom_bar.z_index = 20
	tree_canvas.add_child(zoom_bar)

	var forged = preload("res://scripts/ui/ForgedUIStyle.gd")
	var make_zbtn = func(icon_id: String, fallback_txt: String, tip: String, cb: Callable) -> Control:
		var tex: Texture2D = forged.get_texture("res://assets/UI/MiniIcons/icon_%s.png" % icon_id)
		if tex != null:
			var tb = TextureButton.new()
			tb.tooltip_text = tip
			tb.texture_normal = tex
			tb.ignore_texture_size = true
			tb.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
			tb.custom_minimum_size = Vector2(36, 36)
			tb.focus_mode = Control.FOCUS_NONE
			tb.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			tb.mouse_entered.connect(func(): tb.modulate = Color(1.22, 1.15, 1.0, 1.0))
			tb.mouse_exited.connect(func(): tb.modulate = Color.WHITE)
			tb.button_down.connect(func(): tb.modulate = Color(0.85, 0.78, 0.68, 1.0))
			tb.button_up.connect(func(): tb.modulate = Color(1.22, 1.15, 1.0, 1.0))
			tb.pressed.connect(cb)
			return tb
		var b = Button.new()
		b.tooltip_text = tip
		b.text = fallback_txt
		b.custom_minimum_size = Vector2(36, 36)
		b.focus_mode = Control.FOCUS_NONE
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		b.add_theme_font_size_override("font_size", 15)
		b.add_theme_color_override("font_color", forged.TEXT_TITLE)
		b.add_theme_color_override("font_hover_color", forged.GOLD_BRIGHT)
		var sbn = StyleBoxFlat.new()
		sbn.bg_color = Color(0.060, 0.054, 0.047, 0.94)
		sbn.border_width_left = 1; sbn.border_width_top = 1
		sbn.border_width_right = 1; sbn.border_width_bottom = 2
		sbn.border_color = Color(0.56, 0.45, 0.28, 0.85)
		sbn.set_corner_radius_all(3)
		b.add_theme_stylebox_override("normal", sbn)
		var sbh = sbn.duplicate()
		sbh.bg_color = Color(0.135, 0.118, 0.092, 0.98)
		sbh.border_color = forged.GOLD_BRIGHT
		b.add_theme_stylebox_override("hover", sbh)
		b.pressed.connect(cb)
		return b

	zoom_bar.add_child(make_zbtn.call("ZoomIn", "+", "Acercar (Zoom In)", func(): _zoom_center_step(1.25)))
	zoom_bar.add_child(make_zbtn.call("ZoomOut", "−", "Alejar (Zoom Out)", func(): _zoom_center_step(1.0 / 1.25)))
	zoom_bar.add_child(make_zbtn.call("ZoomFit", "⌖", "Ajustar y centrar todo el árbol", func(): _fit_tree_to_view()))

	# ═══ Tooltip forjado estilo ARPG (hijo de tree_canvas) ═══
	tooltip_panel = PanelContainer.new()
	tooltip_panel.name = "TooltipPanel"
	tooltip_panel.visible = false
	tooltip_panel.z_index = 99
	tooltip_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tooltip_style_box = StyleBoxFlat.new()
	tooltip_style_box.bg_color = Color(0.042, 0.038, 0.034, 0.97)
	tooltip_style_box.border_width_left = 1
	tooltip_style_box.border_width_right = 1
	tooltip_style_box.border_width_top = 1
	tooltip_style_box.border_width_bottom = 2
	tooltip_style_box.border_color = Color(0.56, 0.45, 0.28, 0.88)
	tooltip_style_box.set_corner_radius_all(4)
	tooltip_style_box.content_margin_left = 14
	tooltip_style_box.content_margin_right = 14
	tooltip_style_box.content_margin_top = 12
	tooltip_style_box.content_margin_bottom = 12
	tooltip_style_box.shadow_color = Color(0, 0, 0, 0.78)
	tooltip_style_box.shadow_size = 14
	tooltip_style_box.shadow_offset = Vector2(0, 5)
	tooltip_panel.add_theme_stylebox_override("panel", tooltip_style_box)
	tree_canvas.add_child(tooltip_panel)

	var tip_vbox = VBoxContainer.new()
	tip_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tip_vbox.add_theme_constant_override("separation", 8)
	tooltip_panel.add_child(tip_vbox)

	var tip_head = HBoxContainer.new()
	tip_head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tip_head.add_theme_constant_override("separation", 10)
	tip_vbox.add_child(tip_head)

	var tip_badge = Control.new()
	tip_badge.custom_minimum_size = Vector2(48, 48)
	tip_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tip_head.add_child(tip_badge)

	tooltip_icon_rect = TextureRect.new()
	tooltip_icon_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tooltip_icon_rect.offset_left = 4
	tooltip_icon_rect.offset_top = 4
	tooltip_icon_rect.offset_right = -4
	tooltip_icon_rect.offset_bottom = -4
	tooltip_icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tooltip_icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tooltip_icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tip_badge.add_child(tooltip_icon_rect)

	tooltip_frame_rect = TextureRect.new()
	tooltip_frame_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tooltip_frame_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tooltip_frame_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tooltip_frame_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tip_badge.add_child(tooltip_frame_rect)

	var tip_head_v = VBoxContainer.new()
	tip_head_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tip_head_v.alignment = BoxContainer.ALIGNMENT_CENTER
	tip_head_v.add_theme_constant_override("separation", 2)
	tip_head_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tip_head.add_child(tip_head_v)

	tooltip_title_lbl = Label.new()
	tooltip_title_lbl.add_theme_font_size_override("font_size", 14)
	tooltip_title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tooltip_title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tip_head_v.add_child(tooltip_title_lbl)

	tooltip_sub_lbl = Label.new()
	tooltip_sub_lbl.add_theme_font_size_override("font_size", 10)
	tooltip_sub_lbl.add_theme_color_override("font_color", Color(0.55, 0.65, 0.78))
	tooltip_sub_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tip_head_v.add_child(tooltip_sub_lbl)

	tooltip_lvl_lbl = Label.new()
	tooltip_lvl_lbl.add_theme_font_size_override("font_size", 11)
	tooltip_lvl_lbl.add_theme_color_override("font_color", Color(0.82, 0.88, 0.96))
	tooltip_lvl_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tip_head_v.add_child(tooltip_lvl_lbl)

	tooltip_rtl = RichTextLabel.new()
	tooltip_rtl.name = "Tooltip"
	tooltip_rtl.bbcode_enabled = true
	tooltip_rtl.fit_content = true
	tooltip_rtl.scroll_active = false
	tooltip_rtl.visible = false
	tooltip_rtl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tooltip_rtl.z_index = 100
	tooltip_rtl.custom_minimum_size = Vector2(280, 0)
	tooltip_rtl.add_theme_font_size_override("normal_font_size", 12)
	tooltip_rtl.add_theme_color_override("default_color", Color(0.85, 0.88, 0.94))
	tip_vbox.add_child(tooltip_rtl)

	# ═══ Panel Lateral de Resumen de Beneficios (contenido 100% dentro de la ventana) ═══
	summary_panel = PanelContainer.new()
	summary_panel.name = "SummaryPanel"
	summary_panel.visible = false
	summary_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	summary_panel.custom_minimum_size = Vector2(280, 0)
	summary_panel.mouse_filter = Control.MOUSE_FILTER_STOP

	var sum_style = StyleBoxFlat.new()
	sum_style.bg_color = Color(0.03, 0.05, 0.09, 0.96)
	sum_style.border_width_left = 2
	sum_style.border_width_top = 1
	sum_style.border_width_right = 1
	sum_style.border_width_bottom = 1
	sum_style.border_color = Color(0, 0.82, 1, 0.4)
	sum_style.corner_radius_top_left = 6
	sum_style.corner_radius_bottom_left = 6
	sum_style.corner_radius_top_right = 6
	sum_style.corner_radius_bottom_right = 6
	sum_style.content_margin_left = 12
	sum_style.content_margin_right = 12
	sum_style.content_margin_top = 10
	sum_style.content_margin_bottom = 10
	sum_style.shadow_color = Color(0, 0, 0, 0.5)
	sum_style.shadow_size = 10
	summary_panel.add_theme_stylebox_override("panel", sum_style)
	body_h.add_child(summary_panel)

	var sum_vbox = VBoxContainer.new()
	sum_vbox.mouse_filter = Control.MOUSE_FILTER_PASS
	sum_vbox.add_theme_constant_override("separation", 8)
	summary_panel.add_child(sum_vbox)

	var sum_top = HBoxContainer.new()
	sum_top.mouse_filter = Control.MOUSE_FILTER_PASS
	sum_vbox.add_child(sum_top)

	var sum_title = Label.new()
	sum_title.text = "📊 BENEFICIOS DEL ÁRBOL"
	sum_title.add_theme_font_size_override("font_size", 14)
	sum_title.modulate = Color(0, 0.82, 1)
	sum_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sum_top.add_child(sum_title)

	var sum_close_btn = preload("res://scripts/ui/ForgedUIStyle.gd").make_close_button(func(): _set_summary_panel_visible(false), 24.0, "Cerrar resumen")
	sum_top.add_child(sum_close_btn)

	summary_header_label = Label.new()
	summary_header_label.add_theme_font_size_override("font_size", 11)
	summary_header_label.modulate = Color(0.7, 0.75, 0.85)
	sum_vbox.add_child(summary_header_label)

	var sum_sep = HSeparator.new()
	sum_sep.modulate = Color(0, 0.82, 1, 0.3)
	sum_vbox.add_child(sum_sep)

	var sum_scroll = ScrollContainer.new()
	sum_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sum_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sum_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sum_scroll.mouse_filter = Control.MOUSE_FILTER_PASS
	sum_vbox.add_child(sum_scroll)

	summary_rtl = RichTextLabel.new()
	summary_rtl.name = "SummaryRTL"
	summary_rtl.bbcode_enabled = true
	summary_rtl.fit_content = true
	summary_rtl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	summary_rtl.mouse_filter = Control.MOUSE_FILTER_PASS
	summary_rtl.add_theme_font_size_override("normal_font_size", 12)
	sum_scroll.add_child(summary_rtl)

	_update_header_display()
	tree_canvas.queue_redraw()

# ═══════════════════════════════════════════════════════
# HEADER DISPLAY
# ═══════════════════════════════════════════════════════

func _update_header_display():
	if not points_label:
		return

	var forged_pts = preload("res://scripts/ui/ForgedUIStyle.gd")
	var available = skill_points - total_pending_cost
	points_label.text = "PUNTOS: " + str(skill_points) + (" (disp: " + str(available) + ")" if available < skill_points else "")
	points_label.modulate = Color.WHITE
	points_label.add_theme_color_override("font_color", forged_pts.GOLD_BRIGHT if skill_points > 0 else forged_pts.TEXT_SECONDARY)

	if total_pending_cost > 0:
		pending_label.text = "Pend: " + str(total_pending_cost) + " pts"
		pending_label.modulate = Color("ffd700")
		pending_label.visible = true
		save_btn.visible = true
		cancel_btn.visible = true
	else:
		pending_label.visible = false
		save_btn.visible = false
		cancel_btn.visible = false

	if summary_panel and summary_panel.visible:
		_update_summary_display()

# ═══════════════════════════════════════════════════════
# RESUMEN DETALLADO DE BENEFICIOS DEL ÁRBOL
# ═══════════════════════════════════════════════════════

func _toggle_summary_panel():
	if not summary_panel:
		return
	_set_summary_panel_visible(not summary_panel.visible)

func _set_summary_panel_visible(v: bool):
	if not summary_panel:
		return
	summary_panel.visible = v
	if summary_btn:
		const _ForgedT2 = preload("res://scripts/ui/ForgedUIStyle.gd")
		if v:
			summary_btn.text = "CERRAR"
			summary_btn.add_theme_color_override("font_color", _ForgedT2.GOLD_BRIGHT)
		else:
			summary_btn.text = "RESUMEN"
			summary_btn.add_theme_color_override("font_color", _ForgedT2.TEXT_TITLE)
	if v:
		_update_summary_display()
	call_deferred("_clamp_pan")
	if tree_canvas:
		tree_canvas.queue_redraw()

# ═══════════════════════════════════════════════════════
# FORMATEO NUMÉRICO LIMPIO (sin .0 innecesario)
# ═══════════════════════════════════════════════════════

func _format_clean_number(val: float, max_decimals: int = 2) -> String:
	var factor = pow(10.0, max_decimals)
	var rounded = round(val * factor) / factor
	# Si es entero exacto (ej. 10.0 -> "10")
	if is_equal_approx(rounded, round(rounded)):
		return str(int(round(rounded)))
	# Si tiene decimales significativos (ej. 10.1, 10.25)
	var s = ("%." + str(max_decimals) + "f") % rounded
	if "." in s:
		while s.ends_with("0"):
			s = s.substr(0, s.length() - 1)
		if s.ends_with("."):
			s = s.substr(0, s.length() - 1)
	return s

func _format_stat_value(val: float, is_flat: bool = false, show_plus: bool = true, unit_override: String = "") -> String:
	var prefix = ("+" if val > 0.0001 and show_plus else ("-" if val < -0.0001 else ""))
	var abs_val = abs(val)
	if unit_override != "":
		return prefix + _format_clean_number(abs_val, 2) + unit_override
	if is_flat:
		return prefix + _format_clean_number(abs_val, 2) + "s"
	else:
		return prefix + _format_clean_number(abs_val * 100.0, 2) + "%"

func _is_integer_stat_key(key: String) -> bool:
	return key in ["bonus_slot_w", "bonus_slot_s", "bonus_slot_e"] or key.ends_with(":bounces")

func _format_effect_by_key(key: String, val: float, is_flat: bool = false, show_plus: bool = true) -> String:
	if _is_integer_stat_key(key):
		var prefix = ("+" if val > 0.0001 and show_plus else ("-" if val < -0.0001 else ""))
		return prefix + _format_clean_number(abs(val), 0)
	if key == "heal_pct_flat":
		return _format_stat_value(val, true, show_plus, "")
	return _format_stat_value(val, is_flat, show_plus)

func _effect_value_color(key: String, val: float) -> String:
	# Para cooldown/casteo negativo en dinámicos (ej. skill:*:cd = -0.04) es positivo para el jugador
	var lower_is_better = key.ends_with(":cd") or key.ends_with(":cooldown") or key.ends_with(":castTimeMs")
	return StatColors.hex(StatColors.color_for_mod(key, val, lower_is_better))

func _get_effect_meta_dict() -> Dictionary:
	return {
		"hp_pct": {"name": "Vida Máxima", "icon": "❤️", "unit": "%"},
		"sh_pct": {"name": "Escudo Máximo", "icon": "🛡️", "unit": "%"},
		"hp_regen": {"name": "Regen. de Vida", "icon": "🔧", "unit": "%"},
		"shield_regen": {"name": "Regen. de Escudo", "icon": "🔋", "unit": "%"},
		"dmg_pct": {"name": "Daño Total", "icon": "💥", "unit": "%"},
		"laser_dmg_pct": {"name": "Daño Láser", "icon": "🔫", "unit": "%"},
		"fire_rate_pct": {"name": "Cadencia de Disparo", "icon": "⚔️", "unit": "%"},
		"speed_pct": {"name": "Velocidad de Movimiento", "icon": "🚀", "unit": "%"},
		"cooldown_reduction": {"name": "Reducción Enfriamiento", "icon": "❄️", "unit": "%"},
		"cooldown_reduction_flat": {"name": "Reducción Enfriamiento (Fijo)", "icon": "⏱️", "unit": "s"},
		"cast_time_reduction": {"name": "Reducción Tiempo Cast", "icon": "⚡", "unit": "%"},
		"cast_time_reduction_flat": {"name": "Reducción Tiempo Cast (Fijo)", "icon": "⏱️", "unit": "s"},
		"heal_pct": {"name": "Curación Total", "icon": "💚", "unit": "%"},
		"heal_pct_flat": {"name": "Curación (Fijo)", "icon": "💚", "unit": ""},
		"sphere_stats_pct": {"name": "Efectividad de Esferas", "icon": "🔮", "unit": "%"},
		"shield_equip_pct": {"name": "Efectividad de Escudos", "icon": "🛡️", "unit": "%"},
		"engine_equip_pct": {"name": "Efectividad de Motores", "icon": "🚀", "unit": "%"},
		"weapon_equip_pct": {"name": "Efectividad de Armas", "icon": "🔫", "unit": "%"},
		"ult_passive_pct": {"name": "Potencia Pasiva Definitiva", "icon": "👑", "unit": "%"},
		"basic_dmg_pct": {"name": "Daño Ataques Básicos", "icon": "⚡", "unit": "%"},
		"basic_finisher_dmg_pct": {"name": "Daño Remate Básico", "icon": "🎯", "unit": "%"},
		"basic_passive_power_pct": {"name": "Potencia Pasiva Básica", "icon": "✨", "unit": "%"},
		"combo_duration_pct": {"name": "Duración de Combos", "icon": "🔗", "unit": "%"},
		"bonus_slot_w": {"name": "Slot de Arma Extra (W)", "icon": "🔫", "unit": ""},
		"bonus_slot_s": {"name": "Slot de Escudo Extra (S)", "icon": "🛡️", "unit": ""},
		"bonus_slot_e": {"name": "Slot de Motor Extra (E)", "icon": "🚀", "unit": ""},
		"keystone_battery_pct": {"name": "Conversión Vida → Escudo", "icon": "⚡", "unit": "%"}
	}

func _format_dynamic_id(de_type: String, de_id: String) -> String:
	match de_type:
		"basic":
			match de_id:
				"melee_sable": return "Sable Orbital"
				"ranged_kinetic": return "Cañón Cinético"
				"special_boomerang": return "Disco Bumerán"
				"special_tesla": return "Arco Voltaico"
				_: return de_id.capitalize()
		"ammo":
			match de_id:
				"laser": return "Láser"
				"missile": return "Misil"
				"mine": return "Mina"
				"melee": return "Melee"
				"heal": return "Curación"
				"siphon": return "Siphon"
				"emp": return "EMP"
				"electron": return "Electrón"
				_: return de_id.capitalize()
		"weapon":
			match de_id:
				"las1": return "Láser 1"
				"las2": return "Láser 2"
				_: return de_id.capitalize()
		"skill":
			if NetworkManager and NetworkManager.server_config:
				var sdata = NetworkManager.server_config.get("skillsData", {})
				if typeof(sdata) == TYPE_DICTIONARY:
					for sk_key in sdata:
						var sitem = sdata[sk_key]
						if typeof(sitem) == TYPE_DICTIONARY and str(sitem.get("id", "")) == de_id:
							return str(sitem.get("name", sitem.get("label", str(sk_key)))).capitalize()
			var skill_names = {
				"SK-ATK-01": "Reflejo Omega", "SK-ATK-02": "Esfera de Terror", "SK-ATK-03": "Gancho Abisal",
				"SK-DEF-01": "Escudo Celular", "SK-DEF-03": "Bomba de Humo", "SK-DEF-04": "Camino de Hielo",
				"SK-DEF-05": "Barrera de Viento", "SK-DEF-06": "Provocación",
				"SK-HEAL-01": "Auto-Reparación", "SK-HEAL-02": "Nano-Regeneración", "SK-HEAL-03": "Regeneración Alfa",
				"SK-HEAL-04": "Vínculo Vital", "SK-HEAL-05": "Baliza de Curación",
				"SK-UTIL-01": "Turbo-Impulso", "SK-UTIL-02": "Hiper-Impulso", "SK-UTIL-03": "Invulnerabilidad",
				"SK-UTIL-04": "Destello", "SK-UTIL-05": "Invisibilidad", "SK-UTIL-06": "Resurrección"
			}
			return skill_names.get(de_id, de_id)
	return de_id.capitalize()

func _format_dynamic_attr(de_attr: String) -> String:
	match de_attr:
		"damage": return "Daño"
		"range": return "Alcance"
		"cd", "cooldown": return "Enfriamiento"
		"castTimeMs": return "Tiempo de Cast"
		"bulletSpeed": return "Vel. Proyectil"
		"fireRate": return "Cadencia"
		"bounces": return "Rebotes Extra"
		"base": return "Daño Base"
		"amount": return "Efectividad"
		"heal_amount": return "Curación"
		"duration": return "Duración"
		"taunt_duration": return "Duración Provocación"
		"radius": return "Radio"
		"speed": return "Velocidad"
		_: return de_attr.capitalize()

func _update_summary_display():
	if not summary_rtl or not is_instance_valid(summary_rtl):
		return

	# Metadatos unificados para presentación clara y limpia de cada efecto
	var effect_meta = _get_effect_meta_dict()

	var saved_effects: Dictionary = {}
	var pend_effects: Dictionary = {}
	var active_unlocks: Array = []
	var active_dynamic_effects: Array = []
	var active_by_cat: Dictionary = {}
	var total_points_spent: int = 0
	var total_active_talents: int = 0

	for t in talents_list:
		var tid = t.get("id", "")
		var saved = _get_saved_level(tid)
		var pend = pending_points.get(tid, 0)
		var total = saved + pend
		if total <= 0:
			continue

		total_points_spent += total
		total_active_talents += 1

		var cat = t.get("category", "general")
		if not active_by_cat.has(cat):
			active_by_cat[cat] = []
		active_by_cat[cat].append({
			"talent": t,
			"saved": int(saved),
			"pend": int(pend),
			"total": int(total),
			"max": int(t.get("maxLevel", 5))
		})

		var effects = t.get("effects", {})
		var effects_meta = t.get("effectsMeta", {})
		for key in effects:
			# Efectos de desbloqueo: recopilar por separado
			if key.begins_with("unlock:"):
				if saved > 0:
					var unlock_id = key.substr(7)
					if not active_unlocks.has(unlock_id):
						active_unlocks.append(unlock_id)
				continue
			# Efectos dinámicos: skill, weapon, ammo, basic
			if key.begins_with("skill:") or key.begins_with("weapon:") or key.begins_with("ammo:") or key.begins_with("basic:"):
				if total > 0:
					var found_de = null
					for de in active_dynamic_effects:
						if de["key"] == key:
							found_de = de
							break
					if found_de != null:
						found_de["total_val"] += float(effects[key]) * total
					else:
						active_dynamic_effects.append({
							"key": key,
							"total_val": float(effects[key]) * total,
							"flat": (effects_meta.get(key, {}).get("flat", false))
						})
				continue
			var base_val = float(effects[key])
			var meta = effects_meta.get(key, {})
			var is_flat = meta.get("flat", false)
			var display_key = key
			if is_flat:
				display_key = key + "_flat"
			if saved > 0:
				saved_effects[display_key] = saved_effects.get(display_key, 0.0) + (base_val * saved)
			if pend > 0:
				pend_effects[display_key] = pend_effects.get(display_key, 0.0) + (base_val * pend)

	# Actualizar cabecera del panel
	if summary_header_label:
		var pend_info = " (+" + str(total_pending_cost) + " pend.)" if total_pending_cost > 0 else ""
		summary_header_label.text = "Invertidos: " + str(total_points_spent) + " pts" + pend_info + " | " + str(total_active_talents) + " talentos"

	summary_rtl.clear()
	var bb = ""

	# ═══ 0. DESBLOQUEOS ACTIVOS ═══
	if active_unlocks.size() > 0:
		bb += "[center][color=#a855f7][font_size=13][b]🔓 DESBLOQUEOS ACTIVOS[/b][/font_size][/color][/center]\n\n"
		for uid in active_unlocks:
			var parts = uid.split(":")
			var type_label = ""
			var icon = "🔓"
			if parts.size() >= 2:
				var itype = parts[0]
				var iid = parts[1] if parts.size() > 1 else ""
				if itype == "weapon":
					type_label = "Arma: " + iid.to_upper()
					icon = "🔫"
				elif itype == "shield":
					type_label = "Escudo: " + iid.to_upper()
					icon = "🛡️"
				elif itype == "engine":
					type_label = "Motor: " + iid.to_upper()
					icon = "🚀"
				elif itype == "ship":
					type_label = "Nave: " + iid.to_upper()
					icon = "🛸"
				elif itype == "skill":
					type_label = "Habilidad: " + iid
					icon = "🌀"
				else:
					type_label = itype + ": " + iid
			else:
				type_label = uid
			bb += icon + " [color=#c084fc][b]" + type_label + "[/b][/color]\n"
		bb += "\n[center][color=#1e2d3d]──────────────────────[/color][/center]\n\n"

	# ═══ 1.5. EFECTOS DINÁMICOS (Skills, Armas, Munición, Básicos) ═══
	if active_dynamic_effects.size() > 0:
		bb += "[center][color=#f97316][font_size=13][b]⚡ MEJORAS DE HABILIDADES, MUNICIÓN Y BÁSICOS[/b][/font_size][/color][/center]\n\n"
		for de in active_dynamic_effects:
			var de_parts = de["key"].split(":")
			var de_type = de_parts[0]
			var de_id = de_parts[1] if de_parts.size() > 1 else ""
			var de_attr = de_parts[2] if de_parts.size() > 2 else ""
			var de_icon = "🌀" if de_type == "skill" else ("🔫" if de_type == "weapon" else ("⚡" if de_type == "basic" else "💥"))
			var de_type_label = "Habilidad" if de_type == "skill" else ("Arma" if de_type == "weapon" else ("Básico" if de_type == "basic" else "Munición"))
			var de_target_label = _format_dynamic_id(de_type, de_id)
			var de_attr_label = _format_dynamic_attr(de_attr)
			var de_flat = de["flat"]
			var de_val = float(de["total_val"])
			var de_str = _format_effect_by_key(de["key"], de_val, de_flat, true)
			var de_col = _effect_value_color(de["key"], de_val)
			bb += de_icon + " [b]" + de_type_label + " " + de_target_label + " · " + de_attr_label + "[/b]: [color=" + de_col + "][b]" + de_str + "[/b][/color]\n"
		bb += "\n[center][color=#1e2d3d]──────────────────────[/color][/center]\n\n"

	# ═══ 2. BONIFICADORES TOTALES ACUMULADOS ═══
	bb += "[center][color=#00d2ff][font_size=13][b]⚡ BONIFICADORES TOTALES ACUMULADOS[/b][/font_size][/color][/center]\n\n"

	var all_stat_keys = []
	for k in saved_effects.keys():
		if not all_stat_keys.has(k): all_stat_keys.append(k)
	for k in pend_effects.keys():
		if not all_stat_keys.has(k): all_stat_keys.append(k)

	if all_stat_keys.is_empty() and active_unlocks.is_empty():
		bb += "[center][color=#778899][i]Aún no tienes talentos activos.\nAsigna puntos en los nodos del árbol para obtener bonificaciones permanentes para tu nave.[/i][/color][/center]\n\n"
	else:
		for key in all_stat_keys:
			var s_val = saved_effects.get(key, 0.0)
			var p_val = pend_effects.get(key, 0.0)
			if abs(s_val) < 0.0001 and abs(p_val) < 0.0001:
				continue

			var is_flat = key.ends_with("_flat")
			var base_key = key.trim_suffix("_flat") if is_flat else key
			var meta = effect_meta.get(base_key, {"name": base_key, "icon": "✨", "unit": "%"})
			var icon = meta.get("icon", "✨")
			var stat_name = meta.get("name", base_key)
			if is_flat:
				stat_name += " (Fijo)"

			var s_str = _format_effect_by_key(key, s_val, is_flat, true)
			var s_col = _effect_value_color(key, s_val)
			bb += icon + " [b]" + stat_name + ":[/b] [color=" + s_col + "][b]" + s_str + "[/b][/color]"
			if abs(p_val) > 0.0001:
				var p_str = _format_effect_by_key(key, p_val, is_flat, true)
				bb += " [color=#ffd700](" + p_str + " pend.)[/color]"
			bb += "\n"

	# ═══ 2. DESGLOSE DETALLADO POR RAMAS ═══
	if not active_by_cat.is_empty():
		bb += "\n[center][color=#1e2d3d]──────────────────────[/color][/center]\n\n"
		bb += "[center][color=#00d2ff][font_size=13][b]📁 DESGLOSE POR RAMAS[/b][/font_size][/color][/center]\n"

		for cat_id in active_by_cat.keys():
			var cat_obj = {}
			for c in categories_list:
				if c.get("id", "") == cat_id:
					cat_obj = c
					break

			var cat_name = cat_obj.get("name", cat_id.capitalize())
			var cat_emoji = cat_obj.get("emoji", "📁")
			var cat_color_hex = cat_obj.get("color", "#00d2ff")

			var items = active_by_cat[cat_id]
			var cat_pts = 0
			for it in items:
				cat_pts += int(it["total"])

			bb += "\n[color=" + cat_color_hex + "][b]" + cat_emoji + " " + cat_name.to_upper() + "[/b][/color] [color=#778899](" + str(cat_pts) + " pts)[/color]\n"

			for it in items:
				var t = it["talent"]
				var s = int(it["saved"])
				var p = int(it["pend"])
				var m = int(it["max"])
				var icon = t.get("icon", "🌳")
				var tname = t.get("name", "Talento")

				var lvl_str = "Nvl " + str(s)
				if p > 0:
					lvl_str += " [color=#ffd700](+" + str(p) + ")[/color]"
				lvl_str += "/" + str(m)

				var icon_bb = "◆"
				var icon_str = str(icon)
				if icon_str.begins_with("res://") and ResourceLoader.exists(icon_str):
					icon_bb = "[img=16x16]" + icon_str + "[/img]"
				elif not icon_str.begins_with("res://") and icon_str != "":
					icon_bb = icon_str

				bb += "  [color=#667788]•[/color] " + icon_bb + " [b]" + tname + "[/b] — [color=#aaccff]" + lvl_str + "[/color]\n"

				# Efectos individuales de este talento multiplicados por su nivel
				var effs = t.get("effects", {})
				var effs_meta = t.get("effectsMeta", {})
				for ek in effs:
					# Desbloqueos
					if ek.begins_with("unlock:"):
						if it["total"] > 0:
							bb += "    [color=#556677]↳[/color] [color=#c084fc]🔓 Desbloquea:[/color] [color=#a855f7]" + ek.substr(7) + "[/color]\n"
						continue
					# Efectos dinámicos
					if ek.begins_with("skill:") or ek.begins_with("weapon:") or ek.begins_with("ammo:") or ek.begins_with("basic:"):
						if it["total"] > 0:
							var dparts = ek.split(":")
							var dtype = dparts[0]
							var did = dparts[1] if dparts.size() > 1 else ""
							var dattr = dparts[2] if dparts.size() > 2 else ""
							var dicon = "🌀" if dtype == "skill" else ("🔫" if dtype == "weapon" else ("⚡" if dtype == "basic" else "💥"))
							var dtype_label = "Habilidad" if dtype == "skill" else ("Arma" if dtype == "weapon" else ("Básico" if dtype == "basic" else "Munición"))
							var dtarget_label = _format_dynamic_id(dtype, did)
							var dattr_label = _format_dynamic_attr(dattr)
							var dyn_base_eff = float(effs[ek])
							var dyn_cur_eff = dyn_base_eff * it["total"]
							var dyn_emeta = effs_meta.get(ek, {})
							var dyn_is_flat_eff = dyn_emeta.get("flat", false)
							var dyn_eff_str = _format_effect_by_key(ek, dyn_cur_eff, dyn_is_flat_eff, true)
							var dyn_col = _effect_value_color(ek, dyn_cur_eff)
							bb += "    [color=#556677]↳[/color] " + dicon + " " + dtype_label + " " + dtarget_label + " · " + dattr_label + ": [color=" + dyn_col + "]" + dyn_eff_str + "[/color]\n"
						continue
					var base_eff = float(effs[ek])
					var cur_eff = base_eff * it["total"]
					var emeta = effs_meta.get(ek, {})
					var is_flat_eff = emeta.get("flat", false)
					var em = effect_meta.get(ek, {"name": ek, "unit": "%"})
					var eff_str = _format_effect_by_key(ek, cur_eff, is_flat_eff, true)
					var eff_col = _effect_value_color(ek, cur_eff)
					var flat_label = " (Fijo)" if is_flat_eff else ""
					bb += "    [color=#556677]↳[/color] [color=#8899aa]" + em.get("name", ek) + flat_label + ":[/color] [color=" + eff_col + "]" + eff_str + "[/color]\n"

	summary_rtl.append_text(bb)

# ═══════════════════════════════════════════════════════
# DIBUJADO (Optimizado O(N) con culling, LOD y estética PoE)
# ═══════════════════════════════════════════════════════

func _on_tree_draw():
	if not tree_canvas:
		return
	var sz = tree_canvas.size
	if sz.x <= 0 or sz.y <= 0:
		return

	# 1. Fondo abisal limpio
	tree_canvas.draw_rect(Rect2(Vector2.ZERO, sz), Color(0.014, 0.024, 0.05))

	# 2. Nebulosas suaves por categoría + anillos orbitales tipo astrolabio/PoE
	_draw_cosmic_backdrop(sz)

	# 3. Conexiones curvas Bézier con culling de viewport
	_draw_connections(sz)

	# 4. Nodos con culling de viewport y LOD de texto
	_draw_nodes(sz)

func _draw_cosmic_backdrop(sz: Vector2):
	var vp_rect = Rect2(Vector2(-120, -120), sz + Vector2(240, 240))

	# Halos suaves de constelación detrás de cada gran rama
	for neb in _cat_nebulas:
		var c_scr = _world_to_screen(neb["center"])
		var r_scr = neb["radius"] * zoom_level
		if c_scr.x + r_scr < 0 or c_scr.x - r_scr > sz.x or c_scr.y + r_scr < 0 or c_scr.y - r_scr > sz.y:
			continue
		var col: Color = neb["color"]
		tree_canvas.draw_circle(c_scr, r_scr, Color(col.r, col.g, col.b, 0.028))
		tree_canvas.draw_circle(c_scr, r_scr * 0.65, Color(col.r, col.g, col.b, 0.032))
		tree_canvas.draw_circle(c_scr, r_scr * 0.34, Color(col.r, col.g, col.b, 0.038))

	# Anillos orbitales concéntricos centrados en (0,0) — reemplazan la grilla cuadrada
	var origin_scr = _world_to_screen(Vector2.ZERO)
	var ring_radii = [250.0, 415.0, 585.0, 815.0, 1065.0, 1300.0]
	for rr in ring_radii:
		var r_scr = rr * zoom_level
		if r_scr < 18.0:
			continue
		tree_canvas.draw_arc(origin_scr, r_scr, 0.0, TAU, 72, Color(0.25, 0.72, 1.0, 0.055), 1.0, false)

	# Ejes cardinales y diagonales muy sutiles (guía espacial tipo constelación)
	var axis_len = 1480.0 * zoom_level
	for i in range(4):
		var a = float(i) * PI * 0.25
		var d = Vector2(cos(a), sin(a)) * axis_len
		var p_a = origin_scr - d
		var p_b = origin_scr + d
		if vp_rect.has_point(origin_scr) or vp_rect.intersects(Rect2(p_a, p_b - p_a).abs()):
			tree_canvas.draw_line(p_a, p_b, Color(0.25, 0.72, 1.0, 0.035), 1.0)

	# Núcleo ornamental central en (0,0)
	var core_r = 26.0 * zoom_level
	if core_r > 4.0 and vp_rect.has_point(origin_scr):
		_draw_unit_polygon(origin_scr, core_r * 1.45, _unit_diamond_pts, Color(0.0, 0.85, 1.0, 0.05), Color(0.0, 0.85, 1.0, 0.18), 1.0)
		_draw_unit_polygon(origin_scr, core_r * 0.65, _unit_diamond_pts, Color(0.0, 0.9, 1.0, 0.12), Color(0.6, 0.95, 1.0, 0.35), 1.2)

func _draw_connections(sz: Vector2):
	var margin = 40.0
	var min_x = -margin
	var min_y = -margin
	var max_x = sz.x + margin
	var max_y = sz.y + margin

	var screen_pts = PackedVector2Array()
	for cv in _conn_curves:
		var r: Rect2 = cv["rect"]
		var tl = r.position * zoom_level + pan_offset
		var br = (r.position + r.size) * zoom_level + pan_offset
		# Frustum culling rápido
		if br.x < min_x or tl.x > max_x or br.y < min_y or tl.y > max_y:
			continue

		var from_id: String = cv["from"]
		var to_id: String = cv["to"]
		var from_saved = _get_saved_level(from_id)
		var from_pend = int(pending_points.get(from_id, 0))
		var to_saved = _get_saved_level(to_id)
		var to_pend = int(pending_points.get(to_id, 0))
		var from_tot = from_saved + from_pend
		var to_tot = to_saved + to_pend

		var wpts: PackedVector2Array = cv["pts"]
		var cnt = wpts.size()
		if screen_pts.size() != cnt:
			screen_pts.resize(cnt)
		for i in range(cnt):
			screen_pts[i] = wpts[i] * zoom_level + pan_offset

		var cat_col: Color = cv["color"]
		var is_hovered_edge = (hovered_node_id != "" and (from_id == hovered_node_id or to_id == hovered_node_id))

		if from_tot > 0 and to_tot > 0:
			if from_pend > 0 or to_pend > 0:
				# Ruta con puntos pendientes: dorado luminoso
				tree_canvas.draw_polyline(screen_pts, Color(1.0, 0.84, 0.15, 0.24), max(5.5 * zoom_level, 3.0), true)
				tree_canvas.draw_polyline(screen_pts, Color(1.0, 0.88, 0.28, 0.92), max(2.6 * zoom_level, 1.8), true)
			else:
				# Ruta activa guardada: glow del color de la categoría + núcleo brillante
				tree_canvas.draw_polyline(screen_pts, Color(cat_col.r, cat_col.g, cat_col.b, 0.26), max(6.0 * zoom_level, 3.2), true)
				var core = cat_col.lerp(Color.WHITE, 0.45)
				tree_canvas.draw_polyline(screen_pts, Color(core.r, core.g, core.b, 0.92), max(2.6 * zoom_level, 1.6), true)
		elif is_hovered_edge:
			var hi = cat_col.lerp(Color.WHITE, 0.4)
			tree_canvas.draw_polyline(screen_pts, Color(hi.r, hi.g, hi.b, 0.65), max(2.8 * zoom_level, 1.6), true)
		elif from_tot > 0 and to_tot == 0:
			# Camino disponible para desbloquear
			tree_canvas.draw_polyline(screen_pts, Color(cat_col.r, cat_col.g, cat_col.b, 0.36), max(2.0 * zoom_level, 1.3), true)
		else:
			# Camino inactivo: limpio y sutil
			tree_canvas.draw_polyline(screen_pts, Color(cat_col.r * 0.5 + 0.18, cat_col.g * 0.5 + 0.24, cat_col.b * 0.5 + 0.32, 0.18), max(1.4 * zoom_level, 1.0), true)

func _draw_dashed_line(from: Vector2, to: Vector2, color: Color, width: float, dash: float, gap: float):
	var dir = (to - from).normalized()
	var total = from.distance_to(to)
	var t = 0.0
	var drawing = true
	while t < total:
		var seg = dash if drawing else gap
		var end = from + dir * min(t + seg, total)
		if drawing:
			tree_canvas.draw_line(from + dir * t, end, color, width)
		t += seg
		drawing = not drawing

func _draw_unit_polygon(center: Vector2, radius: float, unit_pts: PackedVector2Array, fill: Color, border: Color, bw: float):
	var cnt = unit_pts.size()
	var pts = PackedVector2Array()
	pts.resize(cnt)
	for i in range(cnt):
		pts[i] = center + unit_pts[i] * radius
	if fill.a > 0.001:
		tree_canvas.draw_colored_polygon(pts, fill)
	if border.a > 0.001 and bw > 0.0:
		var closed = PackedVector2Array()
		closed.resize(cnt + 1)
		for i in range(cnt):
			closed[i] = pts[i]
		closed[cnt] = pts[0]
		tree_canvas.draw_polyline(closed, border, bw, true)

func _draw_unit_outline(center: Vector2, radius: float, unit_pts: PackedVector2Array, border: Color, bw: float):
	var cnt = unit_pts.size()
	var closed = PackedVector2Array()
	closed.resize(cnt + 1)
	for i in range(cnt):
		closed[i] = center + unit_pts[i] * radius
	closed[cnt] = closed[0]
	tree_canvas.draw_polyline(closed, border, bw, true)

func _draw_nodes(sz: Vector2):
	var default_font = ThemeDB.fallback_font
	var draw_bars_lod = zoom_level >= 0.34
	var draw_icons_lod = zoom_level >= 0.20
	var draw_names_small = zoom_level >= 0.56
	var draw_names_notable = zoom_level >= 0.38
	var draw_names_keystone = zoom_level >= 0.24

	for node_id in _node_pos_world:
		var scr = _node_pos_world[node_id] * zoom_level + pan_offset
		var nd = nodes_data[node_id]
		var ntype = nd.get("nodeType", "small")
		var ti = node_types.get(ntype, node_types["small"])
		var base_radius = max(ti["radius"] * zoom_level, ti["radius"] * 0.28)

		# Frustum culling rápido (incluye margen para texto y barritas)
		var cull_m = base_radius * 1.35 + 68.0 * zoom_level
		if scr.x < -cull_m or scr.x > sz.x + cull_m or scr.y < -cull_m or scr.y > sz.y + cull_m:
			continue

		var talent = _talent_by_id.get(node_id, {})
		if talent.is_empty():
			continue

		var cat = str(talent.get("category", "attack"))
		var cc: Color = cat_colors.get(cat, Color.CYAN)
		var ccd: Color = cat_colors_dark.get(cat, Color.DARK_BLUE)
		var saved_lvl = _get_saved_level(node_id)
		var pend = int(pending_points.get(node_id, 0))
		var is_active = (saved_lvl + pend) > 0
		var max_lvl = int(talent.get("maxLevel", 5))
		var is_locked = _locked_ids.has(node_id)
		var is_hovered = (hovered_node_id == node_id)
		var alpha = 0.42 if is_locked else 1.0
		var radius = base_radius * (1.09 if is_hovered else 1.0)

		# ═══ Aura / Halo radial: solo colorida si el nodo tiene ≥ 1 punto; gris suave en hover si tiene 0 ═══
		if is_active:
			var glow_c = Color(1.0, 0.84, 0.15) if (pend > 0 and not is_hovered) else (cc.lerp(Color.WHITE, 0.25) if is_hovered else cc)
			var glow_a = 0.28 if is_hovered else 0.19
			var glow_r = radius * (1.64 if is_hovered else 1.44)
			tree_canvas.draw_circle(scr, glow_r, Color(glow_c.r, glow_c.g, glow_c.b, glow_a * alpha))
			tree_canvas.draw_circle(scr, radius * 1.18, Color(glow_c.r, glow_c.g, glow_c.b, (0.30 if is_hovered else 0.18) * alpha))
		elif is_hovered:
			tree_canvas.draw_circle(scr, radius * 1.42, Color(0.68, 0.74, 0.82, 0.16 * alpha))

		# ═══ Fondo abisal + Ícono circular + Marco metálico PNG estilo Habilidades ═══
		var frame_tex = _get_frame_texture(ntype) if is_active else _get_frame_texture_gray(ntype)
		var icon_val = talent.get("icon", "")
		var icon_is_asset = typeof(icon_val) == TYPE_STRING and (icon_val.begins_with("res://") or icon_val.contains("/assets/") or icon_val.ends_with(".png") or icon_val.ends_with(".webp") or icon_val.ends_with(".jpg"))

		if frame_tex != null:
			var inner_r = radius * 0.88
			var frame_r = radius * 1.16

			# 1. Disco base abisal detrás del ícono
			var bg_c = Color(0.035, 0.04, 0.052, 0.96 * alpha)
			if is_active:
				bg_c = Color(0.02, 0.03, 0.055, 0.96 * alpha).lerp(ccd, 0.45)
			tree_canvas.draw_circle(scr, inner_r, bg_c)

			# 2. Ícono circular centrado: color pleno si tiene puntos, grisáceo uniforme si tiene 0
			var icon_mod: Color
			if is_active:
				icon_mod = Color(1.12, 1.12, 1.12, alpha) if is_hovered else Color(1.0, 1.0, 1.0, alpha)
			else:
				icon_mod = Color(0.95, 0.98, 1.0, 0.96 * alpha) if is_hovered else Color(0.76, 0.80, 0.86, 0.92 * alpha)

			var icon_drawn := false
			if (draw_icons_lod or is_hovered or ntype == "keystone") and icon_is_asset:
				var ctex = _get_circular_talent_icon(str(icon_val)) if is_active else _get_circular_talent_icon_gray(str(icon_val))
				if ctex:
					var isz = inner_r * 2.02
					tree_canvas.draw_texture_rect(ctex, Rect2(scr - Vector2(isz, isz) * 0.5, Vector2(isz, isz)), false, icon_mod)
					icon_drawn = true
			if not icon_drawn and default_font and (draw_icons_lod or is_hovered or ntype == "keystone"):
				var fallback_txt = str(icon_val) if not icon_is_asset and str(icon_val) != "" else "◆"
				var icon_fs = max(int((22 if ntype == "keystone" else (16 if ntype == "notable" else 13)) * zoom_level), 8)
				var icon_sz = default_font.get_string_size(fallback_txt, HORIZONTAL_ALIGNMENT_CENTER, -1, icon_fs)
				tree_canvas.draw_string(default_font, Vector2(scr.x - icon_sz.x * 0.45, scr.y + icon_sz.y * 0.34), fallback_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, icon_fs, icon_mod)

			# 3. Aro interior: color luminoso si está activo, gris neutro uniforme si tiene 0 puntos
			var rim_c: Color
			if is_active:
				rim_c = Color(1.0, 0.86, 0.22, 0.92 * alpha) if (pend > 0 and not is_hovered) else Color(cc.r, cc.g, cc.b, (0.95 if is_hovered else 0.82) * alpha)
			else:
				rim_c = Color(0.68, 0.74, 0.82, 0.55 * alpha) if is_hovered else Color(0.36, 0.40, 0.46, 0.38 * alpha)
			tree_canvas.draw_arc(scr, inner_r * 0.98, 0.0, TAU, 36, rim_c, max(1.8 * zoom_level, 1.1), true)

			# 4. Marco metálico/dorado PNG encima (gris acero uniforme si tiene 0 puntos)
			var frame_mod: Color
			if is_active:
				if pend > 0 and not is_hovered:
					frame_mod = Color(1.08, 0.96, 0.62, alpha)
				elif is_hovered:
					frame_mod = Color(1.18, 1.18, 1.22, alpha)
				else:
					frame_mod = Color(1.02, 1.04, 1.08, alpha)
			else:
				frame_mod = Color(0.96, 0.98, 1.0, 0.96 * alpha) if is_hovered else Color(0.76, 0.80, 0.86, 0.92 * alpha)

			var fsz = frame_r * 2.0
			tree_canvas.draw_texture_rect(frame_tex, Rect2(scr - Vector2(fsz, fsz) * 0.5, Vector2(fsz, fsz)), false, frame_mod)

			# 5. Anillo exterior dorado si tiene puntos pendientes
			if pend > 0:
				tree_canvas.draw_arc(scr, frame_r + 3.0 * zoom_level, 0.0, TAU, 40, Color(1.0, 0.86, 0.18, 0.92 * alpha), max(2.2 * zoom_level, 1.4), true)
		else:
			# Fallback geométrico si aún no existen los PNG de marcos
			var hover_rim = cc.lerp(Color.WHITE, 0.72) if is_active else Color(0.75, 0.8, 0.86, alpha)
			var fill_col = Color(ccd.r * 1.55, ccd.g * 1.55, ccd.b * 1.55, 0.94 * alpha) if is_active else Color(0.14, 0.16, 0.20, 0.92 * alpha)
			var border_col = hover_rim if is_hovered else (cc.lerp(Color.WHITE, 0.28) if is_active else Color(0.42, 0.46, 0.52, 0.72 * alpha))
			if pend > 0 and not is_hovered:
				border_col = Color(1.0, 0.86, 0.2, 0.95 * alpha)
			_draw_unit_polygon(scr, radius, _unit_oct_pts if ntype == "keystone" else _unit_hex_pts, fill_col, border_col, 2.2)

		# ═══ Barritas de nivel (LOD) ═══
		var bar_h = 3.4 * zoom_level
		var bar_gap = (12.0 if ntype == "keystone" else (9.0 if ntype == "notable" else 7.0)) * zoom_level
		var bar_y = scr.y + radius * 1.12 + bar_gap
		if draw_bars_lod or is_hovered or pend > 0:
			_draw_level_bars(scr.x, bar_y, saved_lvl, pend, max_lvl, cc, alpha)

		# ═══ Nombre y Candado (LOD) ═══
		if default_font:
			var show_name = is_hovered or pend > 0 or (ntype == "keystone" and draw_names_keystone) or (ntype == "notable" and draw_names_notable) or (ntype == "small" and draw_names_small)
			if show_name:
				var nm = talent.get("name", "")
				var nm_fs = max(int((11 if ntype == "keystone" else (10 if ntype == "notable" else 9)) * zoom_level), 8)
				var nm_sz = default_font.get_string_size(nm, HORIZONTAL_ALIGNMENT_CENTER, -1, nm_fs)
				var name_y = bar_y + bar_h + 6.0 * zoom_level + nm_sz.y * 0.72
				var nm_col = Color(0.96, 0.98, 1.0, alpha) if is_active else (Color(0.84, 0.88, 0.92, 0.92 * alpha) if is_hovered else Color(0.62, 0.66, 0.72, 0.72 * alpha))
				tree_canvas.draw_string(default_font, Vector2(scr.x - nm_sz.x * 0.5 + 1, name_y + 1), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, nm_fs, Color(0, 0, 0, 0.85 * alpha))
				tree_canvas.draw_string(default_font, Vector2(scr.x - nm_sz.x * 0.5, name_y), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, nm_fs, nm_col)

			if is_locked and (draw_icons_lod or is_hovered):
				var lk = "🔒"
				var lk_fs = max(int(14 * zoom_level), 8)
				var lk_sz = default_font.get_string_size(lk, HORIZONTAL_ALIGNMENT_CENTER, -1, lk_fs)
				tree_canvas.draw_string(default_font, scr - lk_sz * 0.5, lk, HORIZONTAL_ALIGNMENT_LEFT, -1, lk_fs, Color(1, 0.84, 0, 0.9))

func _get_frame_texture(ntype: String) -> Texture2D:
	var key = ntype if FRAME_PATHS.has(ntype) else "small"
	if _frame_tex_cache.has(key):
		return _frame_tex_cache[key]
	var p = FRAME_PATHS[key]
	var tex: Texture2D = null
	if ResourceLoader.exists(p):
		var res = load(p)
		if res is Texture2D:
			tex = res
	_frame_tex_cache[key] = tex
	return tex

func _get_frame_texture_gray(ntype: String) -> Texture2D:
	var key = ntype if FRAME_PATHS.has(ntype) else "small"
	if _frame_tex_gray_cache.has(key):
		return _frame_tex_gray_cache[key]
	var base_tex = _get_frame_texture(key)
	var gray_tex = _make_grayscale_texture(base_tex, 0.06, 0.62)
	_frame_tex_gray_cache[key] = gray_tex
	return gray_tex

func _get_circular_talent_icon_gray(icon: String) -> Texture2D:
	if icon == "":
		return null
	if _circ_icon_gray_cache.has(icon):
		return _circ_icon_gray_cache[icon]
	var circ_tex = _get_circular_talent_icon(icon)
	var gray_tex = _make_grayscale_texture(circ_tex, 0.08, 0.58)
	_circ_icon_gray_cache[icon] = gray_tex
	return gray_tex

func _make_grayscale_texture(src_tex: Texture2D, sat_keep: float = 0.08, brightness: float = 0.60) -> Texture2D:
	if src_tex == null:
		return null
	var src_img = src_tex.get_image()
	if src_img == null or src_img.is_empty():
		return src_tex
	var img = src_img.duplicate()
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGBA8)
	var iw = img.get_width()
	var ih = img.get_height()
	for y in range(ih):
		for x in range(iw):
			var c = img.get_pixel(x, y)
			if c.a <= 0.004:
				continue
			var lum = (c.r * 0.299 + c.g * 0.587 + c.b * 0.114) * brightness
			# Leve tinte acero frío para que luzca sci-fi y uniforme en todo el árbol
			var gr = lum * 0.96
			var gg = lum * 1.00
			var gb = lum * 1.06
			c.r = lerpf(gr, c.r * brightness, sat_keep)
			c.g = lerpf(gg, c.g * brightness, sat_keep)
			c.b = lerpf(gb, c.b * brightness, sat_keep)
			img.set_pixel(x, y, c)
	return ImageTexture.create_from_image(img)

func _get_talent_icon_texture(icon: String) -> Texture2D:
	if icon == "":
		return null
	if _icon_tex_cache.has(icon):
		return _icon_tex_cache[icon]
	var tex: Texture2D = null
	if ResourceLoader.exists(icon):
		tex = load(icon)
		if not (tex is Texture2D):
			tex = null
	if tex == null and InventoryCache:
		tex = InventoryCache.get_texture(icon)
	_icon_tex_cache[icon] = tex
	return tex

func _get_circular_talent_icon(icon: String) -> Texture2D:
	if icon == "":
		return null
	if _circ_icon_cache.has(icon):
		return _circ_icon_cache[icon]
	var base_tex = _get_talent_icon_texture(icon)
	if base_tex == null:
		_circ_icon_cache[icon] = null
		return null
	var src_img = base_tex.get_image()
	if src_img == null or src_img.is_empty():
		_circ_icon_cache[icon] = base_tex
		return base_tex

	# Si proviene de Skills o Municiones (que traen borde cuadrado para el HUD), recortar 11% del margen
	var img = src_img.duplicate()
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGBA8)
	var iw = img.get_width()
	var ih = img.get_height()
	if icon.contains("/Skills/Iconos/") or icon.contains("/Municiones/Iconos/"):
		var inset_x = int(iw * 0.105)
		var inset_y = int(ih * 0.105)
		if iw - inset_x * 2 > 16 and ih - inset_y * 2 > 16:
			img = img.get_region(Rect2i(inset_x, inset_y, iw - inset_x * 2, ih - inset_y * 2))

	const OUT_SZ = 128
	img.resize(OUT_SZ, OUT_SZ, Image.INTERPOLATE_LANCZOS)

	# Máscara circular suave anti-aliased para encajar impecable dentro del aro metálico
	var half = OUT_SZ * 0.5
	var r_outer = half - 1.0
	var r_inner = r_outer - 2.0
	for y in range(OUT_SZ):
		var dy = (float(y) + 0.5) - half
		for x in range(OUT_SZ):
			var dx = (float(x) + 0.5) - half
			var dist = sqrt(dx * dx + dy * dy)
			if dist >= r_outer:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
			elif dist > r_inner:
				var c = img.get_pixel(x, y)
				var fade = clampf((r_outer - dist) / (r_outer - r_inner), 0.0, 1.0)
				c.a *= fade
				img.set_pixel(x, y, c)

	var circ_tex = ImageTexture.create_from_image(img)
	_circ_icon_cache[icon] = circ_tex
	return circ_tex

func _draw_hexagon_border(center: Vector2, radius: float, color: Color, width: float):
	var pts = PackedVector2Array()
	for i in range(6):
		var a = PI / 3.0 * i - PI / 6.0
		pts.append(center + Vector2(cos(a), sin(a)) * radius)
	for i in range(6):
		tree_canvas.draw_line(pts[i], pts[(i + 1) % 6], color, width)

func _draw_hexagon(center: Vector2, radius: float, fill: Color, border: Color, bw: float):
	var pts = PackedVector2Array()
	for i in range(6):
		var a = PI / 3.0 * i - PI / 6.0
		pts.append(center + Vector2(cos(a), sin(a)) * radius)
	tree_canvas.draw_colored_polygon(pts, fill)
	for i in range(6):
		tree_canvas.draw_line(pts[i], pts[(i + 1) % 6], border, bw)

func _draw_hexagon_dashed(center: Vector2, radius: float, color: Color, width: float):
	var pts = PackedVector2Array()
	for i in range(6):
		var a = PI / 3.0 * i - PI / 6.0
		pts.append(center + Vector2(cos(a), sin(a)) * radius)
	for i in range(6):
		_draw_dashed_line(pts[i], pts[(i + 1) % 6], color, width, 4.0 * zoom_level, 3.0 * zoom_level)

func _draw_octagon_shield(center: Vector2, radius: float, fill_color: Color, border_color: Color, width: float = 2.4):
	var outer_r = radius
	var inner_r = radius * 0.82
	var pts = PackedVector2Array()
	for i in range(8):
		var ao = PI / 4.0 * i - PI / 8.0
		var ai = ao + PI / 8.0
		pts.append(center + Vector2(cos(ao), sin(ao)) * outer_r)
		pts.append(center + Vector2(cos(ai), sin(ai)) * inner_r)
	tree_canvas.draw_colored_polygon(pts, fill_color)
	for i in range(pts.size()):
		var ni = (i + 1) % pts.size()
		tree_canvas.draw_line(pts[i], pts[ni], border_color, width)

func _draw_octagon_outline(center: Vector2, radius: float, color: Color, width: float):
	var outer_r = radius
	var inner_r = radius * 0.82
	var pts = PackedVector2Array()
	for i in range(8):
		var ao = PI / 4.0 * i - PI / 8.0
		var ai = ao + PI / 8.0
		pts.append(center + Vector2(cos(ao), sin(ao)) * outer_r)
		pts.append(center + Vector2(cos(ai), sin(ai)) * inner_r)
	for i in range(pts.size()):
		tree_canvas.draw_line(pts[i], pts[(i + 1) % pts.size()], color, width)

func _draw_octagon_outline_dashed(center: Vector2, radius: float, color: Color, width: float):
	var outer_r = radius
	var inner_r = radius * 0.82
	var pts = PackedVector2Array()
	for i in range(8):
		var ao = PI / 4.0 * i - PI / 8.0
		var ai = ao + PI / 8.0
		pts.append(center + Vector2(cos(ao), sin(ao)) * outer_r)
		pts.append(center + Vector2(cos(ai), sin(ai)) * inner_r)
	for i in range(pts.size()):
		_draw_dashed_line(pts[i], pts[(i + 1) % pts.size()], color, width, 4.0 * zoom_level, 3.0 * zoom_level)

func _draw_level_bars(cx: float, y: float, saved: int, pending: int, max_val: int, cat_color: Color, alpha: float):
	if max_val <= 0:
		return
	var bw = 10.0 * zoom_level
	var bh = 3.5 * zoom_level
	var sep = 2.0 * zoom_level
	var total_w = max_val * bw + (max_val - 1) * sep
	var start_x = cx - total_w / 2.0

	# Fondo oscuro estilizado para contraste limpio
	var bg_pad = 2.0 * zoom_level
	tree_canvas.draw_rect(Rect2(start_x - bg_pad, y - bg_pad, total_w + bg_pad * 2, bh + bg_pad * 2), Color(0.02, 0.03, 0.06, 0.85 * alpha))
	tree_canvas.draw_rect(Rect2(start_x - bg_pad, y - bg_pad, total_w + bg_pad * 2, bh + bg_pad * 2), Color(0.12, 0.18, 0.28, 0.5 * alpha), false, 1.0)

	for i in range(max_val):
		var bx = start_x + i * (bw + sep)
		var col: Color
		if i < saved:
			# Nivel guardado: color sólido de categoría
			col = Color(cat_color.r, cat_color.g, cat_color.b, alpha)
		elif i < saved + pending:
			# Nivel pendiente: dorado
			col = Color(1, 0.84, 0, 0.9 * alpha)
		else:
			# Vacío
			col = Color(1, 1, 1, 0.15 * alpha)
		tree_canvas.draw_rect(Rect2(bx, y, bw, bh), col)

	# Borde punteado para barras pendientes
	if pending > 0:
		var pend_start = start_x + saved * (bw + sep)
		var pend_width = pending * bw + (pending - 1) * sep
		_draw_rect_dashed_border(Rect2(pend_start - 1, y - 1, pend_width + 2, bh + 2), Color(1, 0.84, 0, 0.8 * alpha), 1.0)

func _draw_rect_dashed_border(rect: Rect2, color: Color, width: float):
	var p0 = rect.position
	var p1 = rect.position + Vector2(rect.size.x, 0)
	var p2 = rect.position + rect.size
	var p3 = rect.position + Vector2(0, rect.size.y)
	_draw_dashed_line(p0, p1, color, width, 4, 3)
	_draw_dashed_line(p1, p2, color, width, 4, 3)
	_draw_dashed_line(p2, p3, color, width, 4, 3)
	_draw_dashed_line(p3, p0, color, width, 4, 3)

# ═══════════════════════════════════════════════════════
# INPUT (Mouse + Android Multi-touch Pinch-to-Zoom + Gestos)
# ═══════════════════════════════════════════════════════

func _on_tree_input(event: InputEvent):
	if not tree_canvas or not is_visible_in_tree():
		return

	# ═══ Táctil / Android: Multi-touch Pan + Pinch-to-Zoom ═══
	if event is InputEventScreenTouch:
		accept_event()
		if event.pressed:
			_active_touches[event.index] = event.position
			_pan_velocity = Vector2.ZERO
			_is_smooth_zooming = false
			if _active_touches.size() == 1:
				_touch_primary_idx = event.index
				_touch_press_pos = event.position
				_touch_drag_moved = false
				_touch_press_node_id = _get_node_at_position(event.position)
				_pinch_active = false
				_last_drag_delta = Vector2.ZERO
				_last_drag_msec = Time.get_ticks_msec()
			elif _active_touches.size() >= 2:
				_pinch_active = true
				_touch_drag_moved = true
				var pts = _get_two_touch_points()
				_pinch_prev_dist = pts[0].distance_to(pts[1])
				_pinch_prev_center = (pts[0] + pts[1]) * 0.5
				hovered_node_id = ""
				_hide_tooltip()
		else:
			var was_pinching = _pinch_active
			_active_touches.erase(event.index)
			if _active_touches.size() < 2:
				_pinch_active = false
			if event.index == _touch_primary_idx and _active_touches.is_empty():
				if not was_pinching and not _touch_drag_moved and _touch_press_node_id != "":
					var nid = _touch_press_node_id
					hovered_node_id = nid
					_try_add_pending(nid)
					_update_tooltip(event.position)
					tree_canvas.queue_redraw()
				elif _touch_drag_moved and (Time.get_ticks_msec() - _last_drag_msec) < 90:
					_pan_velocity = _last_drag_delta * 26.0
				_touch_primary_idx = -1
				_touch_press_node_id = ""
				_touch_drag_moved = false
			elif _active_touches.size() == 1:
				var rem_idx = _active_touches.keys()[0]
				_touch_primary_idx = rem_idx
				_touch_drag_moved = true
				_touch_press_node_id = ""
		return

	if event is InputEventScreenDrag:
		accept_event()
		if not _active_touches.has(event.index):
			_active_touches[event.index] = event.position
		else:
			_active_touches[event.index] = event.position

		if _active_touches.size() >= 2:
			_pinch_active = true
			_touch_drag_moved = true
			var pts = _get_two_touch_points()
			var curr_dist = pts[0].distance_to(pts[1])
			var curr_center = (pts[0] + pts[1]) * 0.5
			if _pinch_prev_dist > 10.0 and curr_dist > 10.0:
				var factor = curr_dist / _pinch_prev_dist
				# Pan + zoom simultáneo anclado al centro de los dedos
				pan_offset += (curr_center - _pinch_prev_center)
				_zoom_at_immediate(curr_center, factor)
			_pinch_prev_dist = curr_dist
			_pinch_prev_center = curr_center
			return

		if event.index == _touch_primary_idx:
			if not _touch_drag_moved and event.position.distance_to(_touch_press_pos) >= 10.0:
				_touch_drag_moved = true
				hovered_node_id = ""
				_hide_tooltip()
			if _touch_drag_moved:
				pan_offset += event.relative
				_last_drag_delta = event.relative
				_last_drag_msec = Time.get_ticks_msec()
				_clamp_pan()
				tree_canvas.queue_redraw()
		return

	# ═══ Gestos de Zoom/Pan (Trackpad / Android emulado) ═══
	if event is InputEventMagnifyGesture:
		accept_event()
		_is_smooth_zooming = false
		_zoom_at_immediate(event.position, event.factor)
		return

	if event is InputEventPanGesture:
		accept_event()
		pan_offset -= event.delta * 18.0
		_clamp_pan()
		tree_canvas.queue_redraw()
		return

	# ═══ Mouse (PC) ═══
	if event is InputEventMouseButton:
		# Ignorar mouse emulado cuando ya hay un toque físico activo en Android
		if not _active_touches.is_empty():
			return

		# Zoom (rueda suave)
		if event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
			accept_event()
			_zoom_at(event.position, 1.0)
			return
		if event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			accept_event()
			_zoom_at(event.position, -1.0)
			return

		# Left: iniciar pan / click en nodo
		if event.button_index == MOUSE_BUTTON_LEFT:
			accept_event()
			if event.pressed:
				_pan_velocity = Vector2.ZERO
				pan_start = event.global_position
				_press_node_id = _get_node_at_position(event.position)
				_drag_moved = false
				is_panning = true
				_last_drag_delta = Vector2.ZERO
				_last_drag_msec = Time.get_ticks_msec()
			else:
				_end_pan(event.global_position, true)
			return

		# Right: quitar punto pendiente
		if event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			accept_event()
			var nid = _get_node_at_position(event.position)
			if nid != "":
				_try_remove_pending(nid)
			return

		# Middle: ajustar y centrar todo el árbol
		if event.button_index == MOUSE_BUTTON_MIDDLE and event.pressed:
			accept_event()
			_fit_tree_to_view()
			return

	# ═══ Motion: pan mientras se arrastra (PC) ═══
	if event is InputEventMouseMotion:
		if not _active_touches.is_empty():
			return
		if is_panning:
			accept_event()
			_apply_pan(event.global_position)
			return
		# Hover solo cuando no arrastramos
		var new_h = _get_node_at_position(event.position)
		if new_h != hovered_node_id:
			hovered_node_id = new_h
			tree_canvas.queue_redraw()
			if new_h != "":
				_update_tooltip(event.position)
			else:
				_hide_tooltip()

func _get_two_touch_points() -> Array:
	var keys = _active_touches.keys()
	return [_active_touches[keys[0]], _active_touches[keys[1]]]

func _on_tree_mouse_exit():
	if is_panning or not _active_touches.is_empty():
		return
	hovered_node_id = ""
	tree_canvas.queue_redraw()
	_hide_tooltip()

func _apply_pan(global_pos: Vector2):
	var delta = global_pos - pan_start
	if not _drag_moved and delta.length() >= 5.0:
		_drag_moved = true
	if not _drag_moved:
		return
	pan_offset += delta
	pan_start = global_pos
	_last_drag_delta = delta
	_last_drag_msec = Time.get_ticks_msec()
	if hovered_node_id != "" or (tooltip_panel and tooltip_panel.visible):
		hovered_node_id = ""
		_hide_tooltip()
	_clamp_pan()
	tree_canvas.queue_redraw()

func _end_pan(global_pos: Vector2, on_canvas: bool):
	if not is_panning:
		return
	var add_id = ""
	if on_canvas and not _drag_moved:
		if _press_node_id != "" and tree_canvas:
			if tree_canvas.get_global_rect().has_point(global_pos):
				add_id = _press_node_id
	elif _drag_moved and (Time.get_ticks_msec() - _last_drag_msec) < 85:
		_pan_velocity = _last_drag_delta * 26.0
	_press_node_id = ""
	_drag_moved = false
	is_panning = false
	if add_id != "":
		_try_add_pending(add_id)

func _input(event):
	if not tree_canvas:
		return

	# ESC cierra el resumen (sin depender del foco del canvas)
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		if is_visible_in_tree() and summary_panel and summary_panel.visible:
			_set_summary_panel_visible(false)
			get_viewport().set_input_as_handled()
			return

	if not is_panning:
		return
	if not is_visible_in_tree():
		is_panning = false
		_press_node_id = ""
		_drag_moved = false
		return

	# Backup: pan/release cuando el mouse sale del canvas
	# (si está encima, gui_input ya lo maneja — no duplicar)
	var over := false
	if event is InputEventMouse:
		over = tree_canvas.get_global_rect().has_point(event.global_position)

	if event is InputEventMouseMotion:
		if not over:
			_apply_pan(event.global_position)
			get_viewport().set_input_as_handled()
		return

	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		_end_pan(event.global_position, over)
		get_viewport().set_input_as_handled()

func _notification(what: int):
	if what == NOTIFICATION_VISIBILITY_CHANGED:
		if not is_visible_in_tree():
			is_panning = false
			_is_smooth_zooming = false
			_pan_velocity = Vector2.ZERO
			_active_touches.clear()
			_pinch_active = false
			_touch_primary_idx = -1
			_press_node_id = ""
			_drag_moved = false
			hovered_node_id = ""
			_hide_tooltip()

func _zoom_at(mouse_pos: Vector2, dir: float):
	var base = _target_zoom if _is_smooth_zooming else zoom_level
	var next_z = clampf(base * (1.16 if dir > 0 else 1.0 / 1.16), 0.16, 3.6)
	if is_equal_approx(next_z, base):
		return
	_target_zoom = next_z
	_zoom_anchor_screen = mouse_pos
	_is_smooth_zooming = true

func _zoom_at_immediate(anchor_pos: Vector2, factor: float):
	var old_zoom = zoom_level
	var next_z = clampf(zoom_level * factor, 0.16, 3.6)
	if is_equal_approx(old_zoom, next_z):
		return
	zoom_level = next_z
	_target_zoom = next_z
	var world_under = (anchor_pos - pan_offset) / old_zoom
	pan_offset = anchor_pos - world_under * zoom_level
	_clamp_pan()
	tree_canvas.queue_redraw()

func _zoom_center_step(factor: float):
	if not tree_canvas:
		return
	var base = _target_zoom if _is_smooth_zooming else zoom_level
	_target_zoom = clampf(base * factor, 0.16, 3.6)
	_zoom_anchor_screen = tree_canvas.size * 0.5
	_is_smooth_zooming = true

# ═══════════════════════════════════════════════════════
# PUNTOS PENDIENTES
# ═══════════════════════════════════════════════════════

func _try_add_pending(node_id: String):
	var talent = _get_talent_by_id(node_id)
	if talent.is_empty():
		return

	if _is_node_locked(node_id):
		if NetworkManager and NetworkManager.has_signal("game_notification"):
			NetworkManager.game_notification.emit({ "msg": "Bloqueado: Este talento requiere una misión para desbloquearse.", "type": "warning" })
		elif inv_main and inv_main.has_method("_show_result_modal"):
			inv_main._show_result_modal("BLOQUEADO", "Este talento requiere una misión para desbloquearse.")
		return

	var saved = _get_saved_level(node_id)
	var pend = pending_points.get(node_id, 0)
	var current = saved + pend
	var max_lvl = int(talent.get("maxLevel", 5))

	if current >= max_lvl:
		if NetworkManager and NetworkManager.has_signal("game_notification"):
			NetworkManager.game_notification.emit({ "msg": "Nivel máximo alcanzado para este talento.", "type": "info" })
		return

	if skill_points - total_pending_cost <= 0:
		if NetworkManager and NetworkManager.has_signal("game_notification"):
			NetworkManager.game_notification.emit({ "msg": "No tienes puntos de talento disponibles.", "type": "warning" })
		return

	# Verificar requisitos de conexión
	if not _check_connection_reqs(node_id, pend):
		if NetworkManager and NetworkManager.has_signal("game_notification"):
			NetworkManager.game_notification.emit({ "msg": "Requisito: Necesitas invertir en un nodo conectado primero.", "type": "warning" })
		elif inv_main and inv_main.has_method("_show_result_modal"):
			inv_main._show_result_modal("REQUISITO", "Necesitas invertir en un nodo conectado primero.")
		return

	pending_points[node_id] = pend + 1
	total_pending_cost += 1
	_update_header_display()
	tree_canvas.queue_redraw()
	if hovered_node_id == node_id and tree_canvas:
		_update_tooltip(tree_canvas.get_local_mouse_position())

func _try_remove_pending(node_id: String):
	var pend = pending_points.get(node_id, 0)
	if pend <= 0:
		return

	pending_points[node_id] = pend - 1
	if pending_points[node_id] <= 0:
		pending_points.erase(node_id)
	total_pending_cost -= 1
	_update_header_display()
	tree_canvas.queue_redraw()
	if hovered_node_id == node_id and tree_canvas:
		_update_tooltip(tree_canvas.get_local_mouse_position())

func _check_connection_reqs(node_id: String, _extra_pend: int) -> bool:
	var parents: Array = _incoming_by_id.get(node_id, [])
	if parents.is_empty():
		return true
	for from_id in parents:
		if _get_saved_level(from_id) + int(pending_points.get(from_id, 0)) > 0:
			return true
	return false

# ═══════════════════════════════════════════════════════
# ACCIONES: GUARDAR / CANCELAR / RESETEAR
# ═══════════════════════════════════════════════════════

func _on_save_pressed():
	if total_pending_cost <= 0:
		return

	if not inv_main:
		return

	var n_pend = pending_points.size()
	var msg = "¿Guardar " + str(total_pending_cost) + " punto(s) en " + str(n_pend) + " talento(s)?\n\n"
	msg += "[color=yellow]Esta acción es permanente.[/color]\n"
	msg += "Para revertir, usa el botón de RESETEAR."
	inv_main._show_modal("GUARDAR TALENTOS", msg, _do_save)

func _do_save():
	if not is_instance_valid(talent_system):
		return

	var investments: Array = []
	for node_id in pending_points:
		var amount = pending_points[node_id]
		if amount <= 0:
			continue
		var talent = _get_talent_by_id(node_id)
		if talent.is_empty():
			continue

		var cat = talent.get("category", "")
		var idx = _get_talent_index_in_category(node_id)
		investments.append({
			"category": cat,
			"index": idx,
			"amount": amount
		})

	if not investments.is_empty():
		if talent_system.has_method("invest_points_batch"):
			talent_system.invest_points_batch(investments)
		else:
			for inv in investments:
				for i in range(inv["amount"]):
					talent_system.invest_point(inv["category"], inv["index"])

	# Limpiar pendientes
	pending_points.clear()
	total_pending_cost = 0

	# Actualizar estado local desde el talent system
	if is_instance_valid(talent_system):
		skill_points = talent_system.skill_points
		player_skill_tree = talent_system.skill_tree.duplicate(true)

	_update_header_display()
	tree_canvas.queue_redraw()

	if inv_main:
		inv_main._show_result_modal("GUARDADO", "Tus puntos de talento han sido guardados correctamente.")

func _on_cancel_pressed():
	if total_pending_cost <= 0:
		return

	pending_points.clear()
	total_pending_cost = 0
	_update_header_display()
	tree_canvas.queue_redraw()

func _on_reset_pressed():
	if not inv_main:
		return
	var msg = "¿Resetear todos tus talentos guardados?\nCosto: [color=" + StatColors.hex(StatColors.OHCU) + "]5.000 OHCU[/color]\n[i](Se devolverán todos los puntos gastados)[/i]"
	inv_main._show_modal("RESETEAR PROGRESIÓN", msg, func():
		var current_ohcu = _get_player_ohcu()
		if current_ohcu < 5000:
			if NetworkManager and NetworkManager.has_signal("game_notification"):
				NetworkManager.game_notification.emit({ "msg": "Fondos insuficientes: Necesitas 5.000 OHCU para resetear.", "type": "warning" })
			elif inv_main.has_method("_show_result_modal"):
				inv_main._show_result_modal("FONDOS INSUFICIENTES", "Necesitas 5.000 OHCU.")
			return
		if is_instance_valid(talent_system):
			talent_system.reset_talents()
		# También limpiar pendientes
		pending_points.clear()
		total_pending_cost = 0
	)

func _get_player_ohcu() -> int:
	if inv_main and "ohcu" in inv_main:
		return int(inv_main.ohcu)
	var p = get_tree().get_first_node_in_group("player")
	if is_instance_valid(p) and "ohculianos" in p:
		return int(p.ohculianos)
	return 0

# ═══════════════════════════════════════════════════════
# TOOLTIP
# ═══════════════════════════════════════════════════════

func _update_tooltip(screen_pos: Vector2):
	if not tooltip_rtl or not tooltip_panel:
		return
	if hovered_node_id == "":
		tooltip_rtl.visible = false
		tooltip_panel.visible = false
		return

	var talent = _get_talent_by_id(hovered_node_id)
	if talent.is_empty():
		tooltip_rtl.visible = false
		tooltip_panel.visible = false
		return

	var nd = nodes_data.get(hovered_node_id, {})
	var ntype = nd.get("nodeType", "small")
	var type_label = "Pequeño" if ntype == "small" else ("Notable" if ntype == "notable" else "Clave")
	var cat = talent.get("category", "")
	var cat_label = cat  # fallback
	var categories = talents_config.get("categories", [])
	for c in categories:
		if c.get("id", "") == cat:
			cat_label = c.get("name", cat)
			break
	var cc = cat_colors.get(cat, Color.CYAN)
	var saved = _get_saved_level(hovered_node_id)
	var pend = pending_points.get(hovered_node_id, 0)
	var max_lvl = talent.get("maxLevel", 5)
	var is_locked = _is_node_locked(hovered_node_id)

	var forged = preload("res://scripts/ui/ForgedUIStyle.gd")
	var effect_meta_tip = _get_effect_meta_dict()
	# Efectos aplicados actualmente (colores solo para valores de stats; resto neutro plano)
	var current_effects_text = ""
	if (saved + pend) > 0:
		var talent_effects_meta = talent.get("effectsMeta", {})
		for key in talent.get("effects", {}):
			var val = float(talent["effects"][key])
			# Desbloqueos
			if key.begins_with("unlock:"):
				if current_effects_text != "":
					current_effects_text += "\n"
				current_effects_text += "  · Desbloquea: [b]" + key.substr(7) + "[/b]"
				continue
			# Efectos dinámicos: skill, weapon, ammo, basic
			if key.begins_with("skill:") or key.begins_with("weapon:") or key.begins_with("ammo:") or key.begins_with("basic:"):
				if current_effects_text != "":
					current_effects_text += "\n"
				var parts = key.split(":")
				var fx_type = parts[0]
				var fx_id = parts[1] if parts.size() > 1 else ""
				var fx_attr = parts[2] if parts.size() > 2 else ""
				var fx_type_label = "Habilidad" if fx_type == "skill" else ("Arma" if fx_type == "weapon" else ("Básico" if fx_type == "basic" else "Munición"))
				var fx_target_label = _format_dynamic_id(fx_type, fx_id)
				var fx_attr_label = _format_dynamic_attr(fx_attr)
				var dyn_emeta = talent_effects_meta.get(key, {})
				var dyn_is_flat = dyn_emeta.get("flat", false)
				var dyn_applied_val = val * saved
				var dyn_pend_val = val * pend
				var dyn_applied_str = _format_effect_by_key(key, dyn_applied_val, dyn_is_flat, true)
				var dyn_col = _effect_value_color(key, val)
				current_effects_text += "  · " + fx_type_label + " " + fx_target_label + " · " + fx_attr_label + ": [color=" + dyn_col + "][b]" + dyn_applied_str + "[/b][/color]"
				if pend > 0:
					var dyn_p_str = _format_effect_by_key(key, dyn_pend_val, dyn_is_flat, true)
					current_effects_text += " (" + dyn_p_str + " pend.)"
				current_effects_text += "\n"
				continue
			var meta_entry = effect_meta_tip.get(key, {"name": key})
			var label = meta_entry.get("name", key)
			var emeta = talent_effects_meta.get(key, {})
			var is_flat = emeta.get("flat", false)
			var applied_val = val * saved
			var pend_val = val * pend
			var applied_str = _format_effect_by_key(key, applied_val, is_flat, true)
			var val_col = _effect_value_color(key, val)
			var flat_tag = " (fijo)" if is_flat else ""
			current_effects_text += "  · " + label + flat_tag + ": [color=" + val_col + "][b]" + applied_str + "[/b][/color]"
			if pend > 0:
				var p_str = _format_effect_by_key(key, pend_val, is_flat, true)
				current_effects_text += " (" + p_str + " pend.)"
			current_effects_text += "\n"

	var lock_text = "\n[color=#ef4444]BLOQUEADO[/color]" if is_locked else ""
	var pend_text = ""
	if pend > 0 and saved == 0:
		pend_text = "\n[color=#d6b87a]Pendiente: +" + str(pend) + " punto(s)[/color]"

	# Cabecera visual forjada (borde bronce, título marfil/oro, sin arcoíris)
	if tooltip_style_box:
		tooltip_style_box.border_color = Color(0.88, 0.74, 0.46, 0.95) if ntype == "keystone" else Color(0.56, 0.45, 0.28, 0.88)
	if tooltip_icon_rect:
		var ic_path = str(talent.get("icon", ""))
		tooltip_icon_rect.texture = _get_circular_talent_icon(ic_path) if ic_path.begins_with("res://") else null
	if tooltip_frame_rect:
		tooltip_frame_rect.texture = _get_frame_texture(ntype)
	if tooltip_title_lbl:
		tooltip_title_lbl.text = str(talent.get("name", ""))
		tooltip_title_lbl.add_theme_color_override("font_color", forged.GOLD_BRIGHT if ntype == "keystone" else forged.TEXT_TITLE)
	if tooltip_sub_lbl:
		tooltip_sub_lbl.text = cat_label.to_upper() + "  ·  " + type_label.to_upper()
		tooltip_sub_lbl.add_theme_color_override("font_color", forged.TEXT_SECONDARY)
	if tooltip_lvl_lbl:
		var lvl_txt = "Nivel " + str(int(saved)) + " / " + str(int(max_lvl))
		if pend > 0:
			lvl_txt += "  (+" + str(int(pend)) + " pendiente)"
		tooltip_lvl_lbl.text = lvl_txt
		tooltip_lvl_lbl.add_theme_color_override("font_color", forged.GOLD_BRIGHT if pend > 0 else forged.TEXT_PRIMARY)

	tooltip_rtl.clear()
	tooltip_rtl.append_text("[color=#5c4a30]──────────────────────────[/color]")

	# Descripción en color neutro plano; solo los stats llevan su color semántico
	var raw_desc = talent.get("desc", "Sin descripción").replace("[/i]", "").replace("[i]", "")
	tooltip_rtl.append_text("\n[color=#ded7c9]" + StatColors.highlight_description(raw_desc) + "[/color]")

	if current_effects_text != "":
		tooltip_rtl.append_text("\n[color=#5c4a30]──────────────────────────[/color]")
		tooltip_rtl.append_text("\n[color=#c2ad87][font_size=11][b]EFECTO APLICADO ACTUALMENTE[/b][/font_size][/color]")
		tooltip_rtl.append_text("\n[color=#ded7c9]" + current_effects_text + "[/color]")
	tooltip_rtl.append_text(lock_text)
	tooltip_rtl.append_text(pend_text)

	tooltip_panel.custom_minimum_size = Vector2(310, 0)
	tooltip_panel.reset_size()
	tooltip_panel.size = Vector2.ZERO
	tooltip_panel.visible = true
	tooltip_rtl.visible = true
	# Esperar recálculo de RichTextLabel (fit_content) y posicionar sin recortarse
	await get_tree().process_frame
	if not is_instance_valid(tooltip_panel) or not tooltip_panel.visible:
		return
	tooltip_panel.reset_size()
	await get_tree().process_frame
	if not is_instance_valid(tooltip_panel) or not tooltip_panel.visible:
		return
	var min_sz: Vector2 = tooltip_panel.get_combined_minimum_size()
	var p_sz := Vector2(maxf(tooltip_panel.size.x, min_sz.x), maxf(tooltip_panel.size.y, min_sz.y))
	tooltip_panel.size = p_sz
	var tip_pos := screen_pos + Vector2(22, -14)
	if tree_canvas:
		var c_sz: Vector2 = tree_canvas.size
		if tip_pos.x + p_sz.x > c_sz.x - 10.0:
			tip_pos.x = maxf(10.0, screen_pos.x - p_sz.x - 22.0)
		tip_pos.x = clampf(tip_pos.x, 10.0, maxf(10.0, c_sz.x - p_sz.x - 10.0))
		if tip_pos.y + p_sz.y > c_sz.y - 10.0:
			tip_pos.y = screen_pos.y - p_sz.y - 16.0
		tip_pos.y = clampf(tip_pos.y, 10.0, maxf(10.0, c_sz.y - p_sz.y - 10.0))
	tooltip_panel.position = tip_pos

func _hide_tooltip():
	if tooltip_rtl:
		tooltip_rtl.visible = false
	if tooltip_panel:
		tooltip_panel.visible = false

# ═══════════════════════════════════════════════════════
# UTILIDADES
# ═══════════════════════════════════════════════════════

func _on_tree_canvas_resized():
	if not tree_canvas or tree_canvas.size.x <= 0:
		return
	if _camera_ready:
		_clamp_pan()
		tree_canvas.queue_redraw()
		return
	_camera_ready = true
	# Al abrir, encuadrar con vista cómoda tipo PoE (anillo central + keystones visibles)
	_fit_initial_view()

func _fit_initial_view():
	if not tree_canvas or tree_canvas.size.x <= 0 or tree_canvas.size.y <= 0:
		return
	var sz = tree_canvas.size
	var bounds = _get_node_bounds()
	var fit_x = sz.x / max(bounds.size.x, 1.0)
	var fit_y = sz.y / max(bounds.size.y, 1.0)
	var fit_z = clampf(min(fit_x, fit_y) * 0.96, 0.24, 0.95)
	# Vista inicial ligeramente más cercana que todo el árbol completo para leer bien los nodos
	zoom_level = clampf(max(fit_z * 1.15, 0.42), 0.28, 0.95)
	_target_zoom = zoom_level
	_is_smooth_zooming = false
	_pan_velocity = Vector2.ZERO
	pan_offset = sz * 0.5
	_clamp_pan()
	tree_canvas.queue_redraw()

func _fit_tree_to_view():
	if not tree_canvas or tree_canvas.size.x <= 0 or tree_canvas.size.y <= 0:
		return
	var sz = tree_canvas.size
	var bounds = _get_node_bounds()
	var fit_x = sz.x / max(bounds.size.x, 1.0)
	var fit_y = sz.y / max(bounds.size.y, 1.0)
	zoom_level = clampf(min(fit_x, fit_y) * 0.96, 0.2, 1.5)
	_target_zoom = zoom_level
	_is_smooth_zooming = false
	_pan_velocity = Vector2.ZERO
	var center = bounds.position + bounds.size * 0.5
	pan_offset = sz * 0.5 - center * zoom_level
	_clamp_pan()
	tree_canvas.queue_redraw()

func _center_camera_on_origin():
	if not tree_canvas or tree_canvas.size.x <= 0:
		return
	_is_smooth_zooming = false
	_pan_velocity = Vector2.ZERO
	pan_offset = tree_canvas.size * 0.5
	tree_canvas.queue_redraw()

func _center_camera_on_bounds():
	if not tree_canvas or tree_canvas.size.x <= 0:
		return
	var bounds = _get_node_bounds()
	var center = bounds.position + bounds.size * 0.5
	pan_offset = tree_canvas.size * 0.5 - center * zoom_level
	tree_canvas.queue_redraw()

func _world_to_screen(world_pos: Vector2) -> Vector2:
	return world_pos * zoom_level + pan_offset

func _get_node_bounds() -> Rect2:
	return _bounds_cached

func _get_tree_center() -> Vector2:
	var bounds = _get_node_bounds()
	return bounds.position + bounds.size * 0.5

func _clamp_pan():
	if not tree_canvas or tree_canvas.size.x <= 0:
		return
	var sz = tree_canvas.size
	if _node_pos_world.is_empty():
		return

	var bounds = _get_node_bounds()
	var tl = _world_to_screen(bounds.position)
	var br = _world_to_screen(bounds.position + bounds.size)
	var min_visible = min(100.0, sz.x * 0.14, sz.y * 0.14)

	if tl.x > sz.x - min_visible:
		pan_offset.x -= tl.x - (sz.x - min_visible)
	if tl.y > sz.y - min_visible:
		pan_offset.y -= tl.y - (sz.y - min_visible)
	if br.x < min_visible:
		pan_offset.x += min_visible - br.x
	if br.y < min_visible:
		pan_offset.y += min_visible - br.y

func _get_node_at_position(screen_pos: Vector2) -> String:
	var closest_id = ""
	var closest_dist_sq = INF
	var touch_bonus = 12.0 if not _active_touches.is_empty() else 8.0
	for node_id in _node_pos_world:
		var scr = _node_pos_world[node_id] * zoom_level + pan_offset
		var nd = nodes_data[node_id]
		var ntype = nd.get("nodeType", "small")
		var ti = node_types.get(ntype, node_types["small"])
		var radius = max(ti["radius"] * zoom_level, ti["radius"] * 0.35) + touch_bonus
		var dist_sq = scr.distance_squared_to(screen_pos)
		if dist_sq <= radius * radius and dist_sq < closest_dist_sq:
			closest_dist_sq = dist_sq
			closest_id = node_id
	return closest_id

func _get_talent_by_id(talent_id: String) -> Dictionary:
	return _talent_by_id.get(talent_id, {})

func _get_talent_index_in_category(talent_id: String) -> int:
	return int(_cat_idx_by_id.get(talent_id, -1))

func _get_saved_level(node_id: String) -> int:
	var talent = _talent_by_id.get(node_id, {})
	if talent.is_empty():
		return 0
	var cat = str(talent.get("category", ""))
	var branch = player_skill_tree.get(cat, [])
	var idx = int(_cat_idx_by_id.get(node_id, -1))
	if idx == -1 or idx >= branch.size():
		return 0
	return int(branch[idx])

func _get_total_level(node_id: String) -> int:
	return _get_saved_level(node_id) + int(pending_points.get(node_id, 0))

func _is_node_locked(talent_id: String) -> bool:
	return _locked_ids.has(talent_id)

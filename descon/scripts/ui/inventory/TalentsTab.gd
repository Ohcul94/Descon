extends Control

# TalentsTab.gd - ÁRBOL DE TALENTOS VISUAL (v3.0)
# - Left-click: agregar punto pendiente
# - Right-click: quitar punto pendiente (solo los no guardados)
# - Zoom hacia mouse con rueda
# - Guardar/Cancelar puntos pendientes
# - Reset para devolver puntos ya guardados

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
var zoom_level: float = 1.0
var pan_offset: Vector2 = Vector2.ZERO
var is_panning: bool = false
var pan_start: Vector2 = Vector2.ZERO
var _press_node_id: String = ""
var _drag_moved: bool = false
var _camera_ready: bool = false
var hovered_node_id: String = ""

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

# Categorías dinámicas
var categories_list: Array = []

# Caché local de texturas de iconos (además de InventoryCache)
var _icon_tex_cache: Dictionary = {}

# Colores (dinámicos desde config)
var cat_colors: Dictionary = {}
var cat_colors_dark: Dictionary = {}

# Tamaños de nodo
var node_types: Dictionary = {
	"small": {"radius": 22.0, "border": 2.0, "glow": 0.3},
	"notable": {"radius": 30.0, "border": 3.0, "glow": 0.6},
	"keystone": {"radius": 40.0, "border": 4.0, "glow": 1.0}
}

func setup(p_inv_main):
	inv_main = p_inv_main
	mouse_filter = Control.MOUSE_FILTER_PASS
	# set_script() en runtime puede no habilitar _input solo; forzarlo
	set_process_input(true)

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
	var header = HBoxContainer.new()
	header.name = "TalentsHeader"
	header.mouse_filter = Control.MOUSE_FILTER_PASS
	header.add_theme_constant_override("separation", 6)
	master_v.add_child(header)

	points_label = Label.new()
	points_label.add_theme_font_size_override("font_size", 13)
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

	# Botón de resumen de beneficios (texto compacto para no desbordar)
	summary_btn = Button.new()
	summary_btn.text = "📊 RESUMEN"
	summary_btn.tooltip_text = "Ver desglose detallado de bonificaciones activas del árbol"
	summary_btn.pressed.connect(_toggle_summary_panel)
	header.add_child(summary_btn)

	# Botones de acción
	save_btn = Button.new()
	save_btn.text = "💾 GUARDAR"
	save_btn.visible = false
	save_btn.pressed.connect(_on_save_pressed)
	header.add_child(save_btn)

	cancel_btn = Button.new()
	cancel_btn.text = "❌ CANCELAR"
	cancel_btn.visible = false
	cancel_btn.pressed.connect(_on_cancel_pressed)
	header.add_child(cancel_btn)

	reset_btn = Button.new()
	reset_btn.text = "🔄 RESET (5K)"
	reset_btn.tooltip_text = "Restablecer todos los talentos por 5.000 OHCU"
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

	# ═══ Tooltip (hijo de tree_canvas para que la posición sea correcta) ═══
	tooltip_panel = PanelContainer.new()
	tooltip_panel.name = "TooltipPanel"
	tooltip_panel.visible = false
	tooltip_panel.z_index = 99
	tooltip_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tooltip_style = StyleBoxFlat.new()
	tooltip_style.bg_color = Color(0.04, 0.05, 0.08, 0.94)
	tooltip_style.border_width_left = 0
	tooltip_style.border_width_right = 0
	tooltip_style.border_width_top = 0
	tooltip_style.border_width_bottom = 0
	tooltip_style.content_margin_left = 14
	tooltip_style.content_margin_right = 14
	tooltip_style.content_margin_top = 10
	tooltip_style.content_margin_bottom = 10
	tooltip_style.shadow_color = Color(0, 0, 0, 0.5)
	tooltip_style.shadow_size = 12
	tooltip_style.shadow_offset = Vector2(0, 4)
	tooltip_panel.add_theme_stylebox_override("panel", tooltip_style)
	tree_canvas.add_child(tooltip_panel)

	tooltip_rtl = RichTextLabel.new()
	tooltip_rtl.name = "Tooltip"
	tooltip_rtl.bbcode_enabled = true
	tooltip_rtl.fit_content = true
	tooltip_rtl.visible = false
	tooltip_rtl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tooltip_rtl.z_index = 100
	tooltip_rtl.custom_minimum_size = Vector2(260, 0)
	tooltip_rtl.add_theme_font_size_override("normal_font_size", 13)
	tooltip_rtl.add_theme_color_override("default_color", Color(0.85, 0.85, 0.85))
	tooltip_panel.add_child(tooltip_rtl)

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

	var sum_close_btn = Button.new()
	sum_close_btn.text = "✕"
	sum_close_btn.custom_minimum_size = Vector2(28, 24)
	sum_close_btn.pressed.connect(func(): _set_summary_panel_visible(false))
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

	var available = skill_points - total_pending_cost
	points_label.text = "⚡ PUNTOS: " + str(skill_points) + (" (disp: " + str(available) + ")" if available < skill_points else "")
	points_label.modulate = Color.GREEN if skill_points > 0 else Color.GRAY

	if total_pending_cost > 0:
		pending_label.text = "📝 Pend: " + str(total_pending_cost) + " pts"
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
		if v:
			summary_btn.text = "📊 CERRAR"
			summary_btn.modulate = Color(0, 0.82, 1)
		else:
			summary_btn.text = "📊 RESUMEN"
			summary_btn.modulate = Color.WHITE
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

func _format_stat_value(val: float, is_flat: bool = false, show_plus: bool = true) -> String:
	var prefix = ("+" if val > 0.0001 and show_plus else ("-" if val < -0.0001 else ""))
	var abs_val = abs(val)
	if is_flat:
		return prefix + _format_clean_number(abs_val, 2) + "s"
	else:
		return prefix + _format_clean_number(abs_val * 100.0, 2) + "%"

func _format_dynamic_id(de_type: String, de_id: String) -> String:
	match de_type:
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
		"cd", "cooldown": return "Reducción CD"
		"castTimeMs": return "Tiempo de Cast"
		"bulletSpeed": return "Vel. Proyectil"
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

	# Metadatos para presentación clara y limpia de cada efecto
	var effect_meta = {
		"hp_pct": {"name": "Vida Máxima", "icon": "🛡️", "unit": "%"},
		"hp_regen": {"name": "Regen. de Vida", "icon": "🔧", "unit": "%"},
		"shield_regen": {"name": "Regen. de Escudo", "icon": "🔋", "unit": "%"},
		"energy_efficiency": {"name": "Eficiencia de Energía", "icon": "⚛️", "unit": "%"},
		"repair_cost_reduction": {"name": "Costo de Reparación", "icon": "💸", "unit": "%"},
		"stability": {"name": "Estabilidad de Vuelo", "icon": "🛸", "unit": "%"},
		"laser_dmg_pct": {"name": "Daño Láser", "icon": "🔫", "unit": "%"},
		"ammo_bonus_pct": {"name": "Bonus de Munición", "icon": "💣", "unit": "%"},
		"ignore_shield_pct": {"name": "Perforación de Escudo", "icon": "⚡", "unit": "%"},
		"fire_rate_pct": {"name": "Cadencia de Fuego", "icon": "⚔️", "unit": "%"},
		"speed_pct": {"name": "Velocidad Base", "icon": "🚀", "unit": "%"},
		"minimap_range": {"name": "Rango de Radar", "icon": "📡", "unit": "%"},
		"ohcu_kill_bonus": {"name": "Bonus OHCU por Bajas", "icon": "💎", "unit": "%"},
		"shop_discount": {"name": "Descuento en Tiendas", "icon": "🏪", "unit": "%"},
		"cooldown_reduction": {"name": "Reducción Enfriamiento", "icon": "❄️", "unit": "%"},
		"cooldown_reduction_flat": {"name": "Reducción Enfriamiento (Fijo)", "icon": "⏱️", "unit": "s"},
		"cast_time_reduction": {"name": "Reducción Tiempo Cast", "icon": "⚡", "unit": "%"},
		"cast_time_reduction_flat": {"name": "Reducción Tiempo Cast (Fijo)", "icon": "⏱️", "unit": "s"},
		"group_bonus": {"name": "Bonus en Escuadrón", "icon": "👥", "unit": "%"},
		"boss_loot_bonus": {"name": "Botín de Jefes", "icon": "👑", "unit": "%"},
		"dash_distance": {"name": "Distancia de Dash", "icon": "🌀", "unit": "%"},
		"dmg_pct": {"name": "Daño Total", "icon": "💥", "unit": "%"},
		"heal_pct": {"name": "Curación", "icon": "💚", "unit": "%"},
		"heal_pct_flat": {"name": "Curación (Fijo)", "icon": "💚", "unit": "pts"}
	}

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
			# Efectos dinámicos: skill, weapon, ammo
			if key.begins_with("skill:") or key.begins_with("weapon:") or key.begins_with("ammo:"):
				if saved > 0:
					var already = false
					for de in active_dynamic_effects:
						if de["key"] == key:
							already = true
							break
					if not already:
						active_dynamic_effects.append({
							"key": key,
							"val": float(effects[key]),
							"flat": (effects_meta.get(key, {}).get("flat", false)),
							"total": total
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

	# ═══ 1.5. EFECTOS DINÁMICOS (Skills, Armas, Munición) ═══
	if active_dynamic_effects.size() > 0:
		bb += "[center][color=#f97316][font_size=13][b]⚡ MEJORAS DE HABILIDADES Y MUNICIÓN[/b][/font_size][/color][/center]\n\n"
		for de in active_dynamic_effects:
			var de_parts = de["key"].split(":")
			var de_type = de_parts[0]
			var de_id = de_parts[1] if de_parts.size() > 1 else ""
			var de_attr = de_parts[2] if de_parts.size() > 2 else ""
			var de_icon = "🌀" if de_type == "skill" else ("🔫" if de_type == "weapon" else "💥")
			var de_type_label = "Habilidad" if de_type == "skill" else ("Arma" if de_type == "weapon" else "Munición")
			var de_target_label = _format_dynamic_id(de_type, de_id)
			var de_attr_label = _format_dynamic_attr(de_attr)
			var de_flat = de["flat"]
			var de_val = de["val"] * de["total"]
			var de_str = _format_stat_value(de_val, de_flat, true)
			bb += de_icon + " [b]" + de_type_label + " " + de_target_label + " · " + de_attr_label + "[/b]: [color=#10b981][b]" + de_str + "[/b][/color]\n"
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

			var s_str = _format_stat_value(s_val, is_flat, true)
			bb += icon + " [b]" + stat_name + ":[/b] [color=#10b981][b]" + s_str + "[/b][/color]"
			if abs(p_val) > 0.0001:
				var p_str = _format_stat_value(p_val, is_flat, true)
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

				bb += "  [color=#667788]•[/color] " + icon + " [b]" + tname + "[/b] — [color=#aaccff]" + lvl_str + "[/color]\n"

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
					if ek.begins_with("skill:") or ek.begins_with("weapon:") or ek.begins_with("ammo:"):
						if it["total"] > 0:
							var dparts = ek.split(":")
							var dtype = dparts[0]
							var did = dparts[1] if dparts.size() > 1 else ""
							var dattr = dparts[2] if dparts.size() > 2 else ""
							var dicon = "🌀" if dtype == "skill" else ("🔫" if dtype == "weapon" else "💥")
							var dtype_label = "Habilidad" if dtype == "skill" else ("Arma" if dtype == "weapon" else "Munición")
							var dtarget_label = _format_dynamic_id(dtype, did)
							var dattr_label = _format_dynamic_attr(dattr)
							var dyn_base_eff = float(effs[ek])
							var dyn_cur_eff = dyn_base_eff * it["total"]
							var dyn_emeta = effs_meta.get(ek, {})
							var dyn_is_flat_eff = dyn_emeta.get("flat", false)
							var dyn_eff_str = _format_stat_value(dyn_cur_eff, dyn_is_flat_eff, true)
							bb += "    [color=#556677]↳[/color] " + dicon + " " + dtype_label + " " + dtarget_label + " · " + dattr_label + ": [color=#10b981]" + dyn_eff_str + "[/color]\n"
						continue
					var base_eff = float(effs[ek])
					var cur_eff = base_eff * it["total"]
					var emeta = effs_meta.get(ek, {})
					var is_flat_eff = emeta.get("flat", false)
					var em = effect_meta.get(ek, {"name": ek, "unit": "%"})
					var eff_str = _format_stat_value(cur_eff, is_flat_eff, true)
					var flat_label = " (Fijo)" if is_flat_eff else ""
					bb += "    [color=#556677]↳[/color] [color=#8899aa]" + em.get("name", ek) + flat_label + ":[/color] [color=#10b981]" + eff_str + "[/color]\n"

	summary_rtl.append_text(bb)

# ═══════════════════════════════════════════════════════
# DIBUJADO
# ═══════════════════════════════════════════════════════

func _on_tree_draw():
	if not tree_canvas:
		return
	var sz = tree_canvas.size

	# Fondo
	tree_canvas.draw_rect(Rect2(Vector2.ZERO, sz), Color(0.02, 0.04, 0.08))

	# Rejilla
	_draw_grid(sz)

	# Centro visual + bounds
	_draw_center_and_bounds(sz)

	# Conexiones
	_draw_connections()

	# Nodos
	_draw_nodes()

func _draw_grid(sz: Vector2):
	var spacing = max(40.0 * zoom_level, 15.0)
	if spacing < 10:
		return
	var ox = fmod(pan_offset.x, spacing)
	var oy = fmod(pan_offset.y, spacing)
	var c = Color(0, 0.82, 1, 0.04)
	var x = ox
	while x < sz.x:
		tree_canvas.draw_line(Vector2(x, 0), Vector2(x, sz.y), c, 1)
		x += spacing
	var y = oy
	while y < sz.y:
		tree_canvas.draw_line(Vector2(0, y), Vector2(sz.x, y), c, 1)
		y += spacing

func _draw_center_and_bounds(_sz: Vector2):
	if nodes_data.is_empty():
		return
	var bounds = _get_node_bounds()
	var tl = _world_to_screen(bounds.position)
	var br = _world_to_screen(bounds.position + bounds.size)
	var bc = Color(0, 0.82, 1, 0.12)
	_draw_dashed_line(tl, Vector2(br.x, tl.y), bc, 1.0, 8.0, 6.0)
	_draw_dashed_line(Vector2(br.x, tl.y), br, bc, 1.0, 8.0, 6.0)
	_draw_dashed_line(br, Vector2(tl.x, br.y), bc, 1.0, 8.0, 6.0)
	_draw_dashed_line(Vector2(tl.x, br.y), tl, bc, 1.0, 8.0, 6.0)

func _draw_connections():
	for conn in connections_data:
		var from_id = conn.get("from", "")
		var to_id = conn.get("to", "")
		var fp = nodes_data.get(from_id, {})
		var tp = nodes_data.get(to_id, {})
		if fp.is_empty() or tp.is_empty():
			continue

		var from_scr = _world_to_screen(Vector2(fp.get("x", 0), fp.get("y", 0)))
		var to_scr = _world_to_screen(Vector2(tp.get("x", 0), tp.get("y", 0)))

		var from_lvl = _get_total_level(from_id)
		var to_lvl = _get_total_level(to_id)
		var active = from_lvl > 0 and to_lvl > 0

		var col = Color(0, 0.82, 1, 0.4) if active else Color(0, 0.82, 1, 0.12)
		var w = 3.0 if active else 2.0

		if not active:
			_draw_dashed_line(from_scr, to_scr, col, w, 8.0, 6.0)
		else:
			tree_canvas.draw_line(from_scr, to_scr, col, w)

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

func _draw_nodes():
	var time = Time.get_ticks_msec() / 1000.0

	for node_id in nodes_data:
		var nd = nodes_data[node_id]
		var scr = _world_to_screen(Vector2(nd.get("x", 0), nd.get("y", 0)))
		var talent = _get_talent_by_id(node_id)
		if talent.is_empty():
			continue

		var ntype = nd.get("nodeType", "small")
		var ti = node_types.get(ntype, node_types["small"])
		var radius = max(ti["radius"] * zoom_level, ti["radius"] * 0.35)
		var cat = talent.get("category", "engineering")
		var cc = cat_colors.get(cat, Color.CYAN)
		var ccd = cat_colors_dark.get(cat, Color.DARK_BLUE)
		var saved_lvl = _get_saved_level(node_id)
		var pend = pending_points.get(node_id, 0)
		var max_lvl = int(talent.get("maxLevel", 5))
		var is_locked = _is_node_locked(node_id)
		var is_hovered = hovered_node_id == node_id
		var alpha = 0.4 if is_locked else 1.0

		# ════════════ HOVER Y GLOW PREMIUM POLIGONAL ════════════
		# Resplandor cristalino armónico con la categoría del nodo (sin colores discordantes ni formas circulares)
		var hover_rim = cc.lerp(Color.WHITE, 0.65)
		var hover_glow = cc.lerp(Color.WHITE, 0.35)

		# ════════════ SMALL (Hexágono compacto con puntas) ════════════
		if ntype == "small":
			if is_hovered:
				# Doble contorno fino hexagonal que acaricia las 6 puntas
				_draw_hexagon_border(scr, radius + 3.0 * zoom_level, Color(hover_glow.r, hover_glow.g, hover_glow.b, 0.45 * alpha), 1.4)
				_draw_hexagon_border(scr, radius + 6.0 * zoom_level, Color(cc.r, cc.g, cc.b, 0.20 * alpha), 1.0)
				_draw_hexagon(scr, radius, Color(ccd.r * 1.25, ccd.g * 1.25, ccd.b * 1.25, alpha), hover_rim, ti["border"] + 0.6)
				# Micro-destellos sutiles en los 6 vértices
				for i in range(6):
					var a = PI / 3.0 * i - PI / 6.0
					var p1 = scr + Vector2(cos(a), sin(a)) * radius
					var p2 = scr + Vector2(cos(a), sin(a)) * (radius + 3.5 * zoom_level)
					tree_canvas.draw_line(p1, p2, hover_rim, 1.2)
			else:
				_draw_hexagon(scr, radius, Color(ccd.r, ccd.g, ccd.b, alpha), Color(cc.r, cc.g, cc.b, alpha * 0.8), ti["border"])

			# Borde hexagonal punteado si tiene pendientes
			if pend > 0:
				_draw_hexagon_dashed(scr, radius + 4.0 * zoom_level, Color(1, 0.84, 0, 0.85 * alpha), 1.8)

		# ════════════ NOTABLE (Hexágono reforzado de doble borde con rayos) ════════════
		elif ntype == "notable":
			var gp = 0.7 + sin(time * 2.5) * 0.3

			if is_hovered:
				# Doble contorno hexagonal exterior fino y delicado
				_draw_hexagon_border(scr, radius + 3.5 * zoom_level, Color(hover_glow.r, hover_glow.g, hover_glow.b, 0.50 * alpha), 1.6)
				_draw_hexagon_border(scr, radius + 7.0 * zoom_level, Color(cc.r, cc.g, cc.b, 0.22 * alpha), 1.0)
				_draw_hexagon(scr, radius, Color(ccd.r * 1.25, ccd.g * 1.25, ccd.b * 1.25, alpha), hover_rim, ti["border"] + 0.6)
				# 6 rayos de energía cristalina que nacen de los vértices
				for i in range(6):
					var a = PI / 3.0 * i - PI / 6.0
					var p1 = scr + Vector2(cos(a), sin(a)) * (radius - 1 * zoom_level)
					var p2 = scr + Vector2(cos(a), sin(a)) * (radius + 6.5 * zoom_level)
					tree_canvas.draw_line(p1, p2, hover_rim, 1.8)
			else:
				# Pulso suave en aristas exteriores
				_draw_hexagon_border(scr, radius + 2 * zoom_level, Color(cc.r, cc.g, cc.b, 0.18 * gp * alpha), 1.0)
				_draw_hexagon(scr, radius, Color(ccd.r, ccd.g, ccd.b, alpha), Color(cc.r, cc.g, cc.b, alpha * 0.85), ti["border"])
				# Rayos normales en los 6 vértices
				for i in range(6):
					var a = PI / 3.0 * i - PI / 6.0
					var p1 = scr + Vector2(cos(a), sin(a)) * (radius - 2 * zoom_level)
					var p2 = scr + Vector2(cos(a), sin(a)) * (radius + 4 * zoom_level)
					tree_canvas.draw_line(p1, p2, Color(cc.r, cc.g, cc.b, 0.45 * alpha), 1.5)

			if pend > 0:
				_draw_hexagon_dashed(scr, radius + 5.5 * zoom_level, Color(1, 0.84, 0, 0.85 * alpha), 2.0)

		# ════════════ KEYSTONE (Escudo octogonal con diamantes angulares) ════════════
		elif ntype == "keystone":
			var gp = 0.6 + sin(time * 1.8) * 0.4

			if is_hovered:
				# Halo octagonal exterior delicado (sigue con exactitud las 8 puntas del escudo)
				_draw_octagon_outline(scr, radius + 4.5 * zoom_level, Color(hover_glow.r, hover_glow.g, hover_glow.b, 0.55 * alpha), 1.8)
				_draw_octagon_outline(scr, radius + 8.5 * zoom_level, Color(cc.r, cc.g, cc.b, 0.22 * alpha), 1.2)
				# Escudo octogonal principal iluminado con el color de su rama
				_draw_octagon_shield(scr, radius, Color(ccd.r * 1.25, ccd.g * 1.25, ccd.b * 1.25, alpha), hover_rim, 2.8)
			else:
				_draw_octagon_outline(scr, radius + 3 * zoom_level, Color(cc.r, cc.g, cc.b, 0.18 * gp * alpha), 1.0)
				_draw_octagon_shield(scr, radius, Color(ccd.r, ccd.g, ccd.b, alpha), Color(cc.r, cc.g, cc.b, alpha), 2.4)

			# 4 Diamantes flotantes en las diagonales (puntas de las 4 esquinas)
			for i in range(4):
				var a = PI / 2.0 * i + PI / 4.0
				var dist_d = radius + (7.0 if is_hovered else 6.0) * zoom_level
				var dx = scr.x + dist_d * cos(a)
				var dy = scr.y + dist_d * sin(a)
				var ds = (3.8 if is_hovered else 3.0) * zoom_level
				var diamond = PackedVector2Array([
					Vector2(dx, dy - ds), Vector2(dx + ds, dy),
					Vector2(dx, dy + ds), Vector2(dx - ds, dy)
				])
				var d_col = hover_rim if is_hovered else Color(cc.r, cc.g, cc.b, 0.8 * gp * alpha)
				tree_canvas.draw_colored_polygon(diamond, d_col)

			# 4 Micro-diamantes en las puntas cardinales (arriba, abajo, izquierda, derecha)
			for i in range(4):
				var a = PI / 2.0 * i
				var dist_d = radius + (5.5 if is_hovered else 5.0) * zoom_level
				var dx = scr.x + dist_d * cos(a)
				var dy = scr.y + dist_d * sin(a)
				var ds = (2.4 if is_hovered else 2.0) * zoom_level
				var diamond = PackedVector2Array([
					Vector2(dx, dy - ds), Vector2(dx + ds, dy),
					Vector2(dx, dy + ds), Vector2(dx - ds, dy)
				])
				var d_col = hover_glow if is_hovered else Color(cc.r, cc.g, cc.b, 0.55 * gp * alpha)
				tree_canvas.draw_colored_polygon(diamond, d_col)

			if pend > 0:
				_draw_octagon_outline_dashed(scr, radius + 6.5 * zoom_level, Color(1, 0.84, 0, 0.85 * alpha), 2.0)

		# ═══════ Barritas de nivel (justo debajo del nodo con margen generoso) ═══════
		var bar_h = 3.5 * zoom_level
		var bar_gap = (12.0 if ntype == "keystone" else (9.0 if ntype == "notable" else 7.0)) * zoom_level
		var bar_y = scr.y + radius + bar_gap
		_draw_level_bars(scr.x, bar_y, saved_lvl, pend, max_lvl, cc, alpha)

		# ═══════ Texto e icono ═══════
		var default_font = ThemeDB.fallback_font
		if default_font:
			# Fondo poligonal oscuro detrás del icono para nitidez
			_draw_hexagon(scr, radius * 0.52, Color(0.01, 0.02, 0.06, 0.65 * alpha), Color(cc.r, cc.g, cc.b, 0.2 * alpha), 1.0)

			# Icono: textura si el icon es ruta res://, si no emoji
			var icon = talent.get("icon", "🌳")
			var icon_drawn := false
			if typeof(icon) == TYPE_STRING and (icon.begins_with("res://") or icon.contains("/assets/") or icon.ends_with(".png") or icon.ends_with(".webp") or icon.ends_with(".jpg")):
				var tex = _get_talent_icon_texture(icon)
				if tex:
					var base_sz = (radius * 1.15) if ntype != "small" else (radius * 1.05)
					var tex_sz = Vector2(base_sz, base_sz)
					var dest = Rect2(scr - tex_sz * 0.5, tex_sz)
					tree_canvas.draw_texture_rect(tex, dest, false, Color(1, 1, 1, alpha))
					icon_drawn = true
			if not icon_drawn:
				var icon_fs = max(int(16 * zoom_level), 8) if ntype == "small" else (max(int(20 * zoom_level), 10) if ntype == "notable" else max(int(28 * zoom_level), 14))
				var icon_sz = default_font.get_string_size(icon, HORIZONTAL_ALIGNMENT_CENTER, -1, icon_fs)
				tree_canvas.draw_string(default_font, Vector2(scr.x - icon_sz.x * 0.45, scr.y + icon_sz.y * 0.35), icon, HORIZONTAL_ALIGNMENT_LEFT, -1, icon_fs, Color(1, 1, 1, alpha))

			# Nombre: ubicado de manera limpia y con espacio DEBAJO de las barritas (sin taparse jamás)
			var nm = talent.get("name", "")
			var nm_fs = max(int(9 * zoom_level), 6)
			var nm_sz = default_font.get_string_size(nm, HORIZONTAL_ALIGNMENT_CENTER, -1, nm_fs)
			var bg_pad = 2.0 * zoom_level
			var bar_bottom = bar_y + bar_h + bg_pad
			var name_gap = 5.0 * zoom_level
			var name_y = bar_bottom + name_gap + (nm_sz.y * 0.8)
			tree_canvas.draw_string(default_font, Vector2(scr.x - nm_sz.x / 2, name_y), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, nm_fs, Color(1, 1, 1, 0.85 * alpha))

			# Indicador de bloqueado (al centro del nodo si está sellado)
			if is_locked:
				var lk = "🔒"
				var lk_fs = max(int(16 * zoom_level), 6)
				var lk_sz = default_font.get_string_size(lk, HORIZONTAL_ALIGNMENT_CENTER, -1, lk_fs)
				tree_canvas.draw_string(default_font, scr - lk_sz / 2, lk, HORIZONTAL_ALIGNMENT_LEFT, -1, lk_fs, Color(1, 0.84, 0, 0.85))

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
# INPUT
# ═══════════════════════════════════════════════════════

func _on_tree_input(event: InputEvent):
	if not tree_canvas or not is_visible_in_tree():
		return

	# ═══ Presión / botones (gui_input del canvas — siempre activo) ═══
	if event is InputEventMouseButton:
		# Zoom (rueda)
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
				pan_start = event.global_position
				_press_node_id = _get_node_at_position(event.position)
				_drag_moved = false
				is_panning = true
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

		# Middle: zoom 1 + centrar en el origen (0,0)
		if event.button_index == MOUSE_BUTTON_MIDDLE and event.pressed:
			accept_event()
			zoom_level = 1.0
			_center_camera_on_origin()
			return

	# ═══ Motion: pan mientras se arrastra (gui_input) ═══
	if event is InputEventMouseMotion:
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

func _on_tree_mouse_exit():
	# No cortar el hover/pan si el ratón sale un frame al arrastrar
	if is_panning:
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
	if hovered_node_id != "" or (tooltip_panel and tooltip_panel.visible):
		hovered_node_id = ""
		_hide_tooltip()
	_clamp_pan()
	tree_canvas.queue_redraw()

func _end_pan(global_pos: Vector2, on_canvas: bool):
	if not is_panning:
		return
	# Click solo si no se arrastró y se soltó encima de un nodo en el canvas
	var add_id = ""
	if on_canvas and not _drag_moved:
		if _press_node_id != "" and tree_canvas:
			if tree_canvas.get_global_rect().has_point(global_pos):
				add_id = _press_node_id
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
		# Si la pestaña se oculta a mitad de drag, no dejar pan "pegado"
		if not is_visible_in_tree():
			is_panning = false
			_press_node_id = ""
			_drag_moved = false
			hovered_node_id = ""
			_hide_tooltip()

func _zoom_at(mouse_pos: Vector2, dir: float):
	var old_zoom = zoom_level
	# Multiplicativo: natural y estable en 0.15–4.0
	zoom_level = clamp(zoom_level * (1.12 if dir > 0 else 1.0 / 1.12), 0.15, 4.0)
	if old_zoom == zoom_level:
		return

	var world_under_mouse = (mouse_pos - pan_offset) / old_zoom
	pan_offset = mouse_pos - world_under_mouse * zoom_level

	_clamp_pan()
	tree_canvas.queue_redraw()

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
	# Verificar que al menos un nodo padre tenga nivel > 0 o pendientes
	var has_incoming = false
	var has_any_active_parent = false
	for conn in connections_data:
		if conn.get("to", "") == node_id:
			has_incoming = true
			var from_id = conn.get("from", "")
			var from_saved = _get_saved_level(from_id)
			var from_pend = pending_points.get(from_id, 0)
			if from_saved + from_pend > 0:
				has_any_active_parent = true
				break

	if has_incoming and not has_any_active_parent:
		return false

	return true  # Si no tiene conexiones de entrada o al menos un padre está activo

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
	var msg = "¿Resetear todos tus talentos guardados?\nCosto: [color=yellow]5.000 OHCU[/color]\n[i](Se devolverán todos los puntos gastados)[/i]"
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

	var effect_labels = {
		"hp_pct": "Vida Máxima",
		"hp_regen": "Regen Vida", "shield_regen": "Regen Escudo",
		"energy_efficiency": "Eficiencia Energía",
		"repair_cost_reduction": "Costo Reparación", "stability": "Estabilidad",
		"laser_dmg_pct": "Daño Láser", "ammo_bonus_pct": "Munición Extra",
		"ignore_shield_pct": "Perforación Escudo",
		"fire_rate_pct": "Cadencia",
		"speed_pct": "Velocidad", "minimap_range": "Rango Minimapa",
		"ohcu_kill_bonus": "Bonus OHCU", "shop_discount": "Descuento Tienda",
		"cooldown_reduction": "Reducción CD", "cooldown_reduction_flat": "Reducción CD (fijo)",
		"cast_time_reduction": "Reducción Cast", "cast_time_reduction_flat": "Reducción Cast (fijo)",
		"group_bonus": "Bonus Grupo", "boss_loot_bonus": "Loot Bosses",
		"dash_distance": "Distancia Dash", "dmg_pct": "Daño Total"
	}
	# Efectos aplicados actualmente (solo si tiene puntos asignados o pendientes)
	var current_effects_text = ""
	if (saved + pend) > 0:
		var talent_effects_meta = talent.get("effectsMeta", {})
		for key in talent.get("effects", {}):
			var val = float(talent["effects"][key])
			# Desbloqueos
			if key.begins_with("unlock:"):
				if current_effects_text != "":
					current_effects_text += "\n"
				current_effects_text += "  [color=#c084fc]🔓[/color] Desbloquea: [color=#a855f7][b]" + key.substr(7) + "[/b][/color]"
				continue
			# Efectos dinámicos: skill, weapon, ammo
			if key.begins_with("skill:") or key.begins_with("weapon:") or key.begins_with("ammo:"):
				if current_effects_text != "":
					current_effects_text += "\n"
				var parts = key.split(":")
				var fx_type = parts[0]
				var fx_id = parts[1] if parts.size() > 1 else ""
				var fx_attr = parts[2] if parts.size() > 2 else ""
				var fx_icon = "🌀" if fx_type == "skill" else ("🔫" if fx_type == "weapon" else "💥")
				var fx_type_label = "Habilidad" if fx_type == "skill" else ("Arma" if fx_type == "weapon" else "Munición")
				var fx_target_label = _format_dynamic_id(fx_type, fx_id)
				var fx_attr_label = _format_dynamic_attr(fx_attr)
				var dyn_emeta = talent_effects_meta.get(key, {})
				var dyn_is_flat = dyn_emeta.get("flat", false)
				var dyn_applied_val = val * saved
				var dyn_pend_val = val * pend
				var dyn_applied_str = _format_stat_value(dyn_applied_val, dyn_is_flat, true)
				current_effects_text += "  " + fx_icon + " " + fx_type_label + " " + fx_target_label + " · " + fx_attr_label + ": [color=#10b981][b]" + dyn_applied_str + "[/b][/color]"
				if pend > 0:
					var dyn_p_str = _format_stat_value(dyn_pend_val, dyn_is_flat, true)
					current_effects_text += " [color=#ffd700](" + dyn_p_str + " pend.)[/color]"
				current_effects_text += "\n"
				continue
			var label = effect_labels.get(key, key)
			var emeta = talent_effects_meta.get(key, {})
			var is_flat = emeta.get("flat", false)
			var applied_val = val * saved
			var pend_val = val * pend
			var applied_str = _format_stat_value(applied_val, is_flat, true)
			var flat_tag = " [color=#ff9632](fijo)[/color]" if is_flat else ""
			current_effects_text += "  [color=#7ee8a0]▸[/color] " + label + flat_tag + ": [color=#10b981][b]" + applied_str + "[/b][/color]"
			if pend > 0:
				var p_str = _format_stat_value(pend_val, is_flat, true)
				current_effects_text += " [color=#ffd700](" + p_str + " pend.)[/color]"
			current_effects_text += "\n"

	var lock_text = "\n[color=#ff4444]🔒 BLOQUEADO[/color]" if is_locked else ""
	var pend_text = ""
	if pend > 0 and saved == 0:
		pend_text = "\n[color=#ffd700]📝 Pendiente: +" + str(pend) + " punto(s)[/color]"

	tooltip_rtl.clear()
	tooltip_rtl.append_text("[center][color=#" + cc.to_html(false) + "][font_size=16]" + talent.get("name", "") + "[/font_size][/color][/center]")
	tooltip_rtl.append_text("\n[center][color=#667788]" + cat_label.to_upper() + " — " + type_label.to_upper() + "[/color][/center]")
	tooltip_rtl.append_text("\n[center][color=#8899aa]Nivel [color=#ffffff]" + str(int(saved)) + "[/color] / " + str(int(max_lvl)) + "[/color][/center]")
	if pend > 0:
		tooltip_rtl.append_text("\n[center][color=#ffd700](+" + str(pend) + " pendiente)[/color][/center]")
	tooltip_rtl.append_text("\n[color=#556677]─────────────────────[/color]")

	# Sanitizar descripción eliminando cualquier tag residual de cursiva roto
	var raw_desc = talent.get("desc", "Sin descripción").replace("[/i]", "").replace("[i]", "")
	tooltip_rtl.append_text("\n[center][color=#8899aa][i]" + raw_desc + "[/i][/color][/center]")

	if current_effects_text != "":
		tooltip_rtl.append_text("\n[color=#556677]─────────────────────[/color]")
		tooltip_rtl.append_text("\n[color=#aabbcc][font_size=11]EFECTO APLICADO ACTUALMENTE[/font_size][/color]")
		tooltip_rtl.append_text("\n" + current_effects_text)
	tooltip_rtl.append_text(lock_text)
	tooltip_rtl.append_text(pend_text)

	tooltip_rtl.position = Vector2.ZERO
	var tip_pos = screen_pos + Vector2(20, -10)
	if tree_canvas:
		var c_sz = tree_canvas.size
		if tip_pos.x + 280 > c_sz.x:
			tip_pos.x = max(10.0, screen_pos.x - 290)
		if tip_pos.y + 220 > c_sz.y:
			tip_pos.y = max(10.0, c_sz.y - 230)
	tooltip_panel.position = tip_pos
	tooltip_panel.visible = true
	tooltip_rtl.visible = true
	# Ajustar tamaño del panel al contenido
	await get_tree().process_frame
	tooltip_panel.custom_minimum_size = tooltip_rtl.size
	tooltip_panel.size = tooltip_rtl.size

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
		# Solo re-clamp suave; no resetear la vista del jugador
		_clamp_pan()
		tree_canvas.queue_redraw()
		return
	_camera_ready = true
	_center_camera_on_origin()

func _center_camera_on_origin():
	# El punto (0,0) del árbol queda en el centro del canvas
	if not tree_canvas or tree_canvas.size.x <= 0:
		return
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
	if nodes_data.is_empty():
		return Rect2(Vector2(-200, -200), Vector2(400, 400))
	var min_pos = Vector2.ZERO
	var max_pos = Vector2.ZERO
	for node_id in nodes_data:
		var nd = nodes_data[node_id]
		var p = Vector2(nd.get("x", 0), nd.get("y", 0))
		min_pos.x = min(min_pos.x, p.x)
		min_pos.y = min(min_pos.y, p.y)
		max_pos.x = max(max_pos.x, p.x)
		max_pos.y = max(max_pos.y, p.y)
	var pad = 200.0
	return Rect2(min_pos - Vector2(pad, pad), (max_pos - min_pos) + Vector2(pad * 2, pad * 2))

func _get_tree_center() -> Vector2:
	var bounds = _get_node_bounds()
	return bounds.position + bounds.size * 0.5

func _clamp_pan():
	# Soft clamp: solo evita perder el árbol por completo.
	# NO fuerza el origen (0,0) a la pantalla (eso peleaba con el drag y
	# bloqueaba llegar a los bordes al hacer zoom in).
	if not tree_canvas or tree_canvas.size.x <= 0:
		return
	var sz = tree_canvas.size
	if nodes_data.is_empty():
		return

	var bounds = _get_node_bounds()
	var tl = _world_to_screen(bounds.position)
	var br = _world_to_screen(bounds.position + bounds.size)

	# Debe quedar al menos un trozo del árbol visible en cada eje
	var min_visible = min(80.0, sz.x * 0.12, sz.y * 0.12)

	# Árbol casi fuera por la derecha/abajo → empujar de vuelta
	if tl.x > sz.x - min_visible:
		pan_offset.x -= tl.x - (sz.x - min_visible)
	if tl.y > sz.y - min_visible:
		pan_offset.y -= tl.y - (sz.y - min_visible)

	# Árbol casi fuera por la izquierda/arriba → empujar de vuelta
	if br.x < min_visible:
		pan_offset.x += min_visible - br.x
	if br.y < min_visible:
		pan_offset.y += min_visible - br.y

func _get_node_at_position(screen_pos: Vector2) -> String:
	var closest_id = ""
	var closest_dist = INF
	for node_id in nodes_data:
		var nd = nodes_data[node_id]
		var scr = _world_to_screen(Vector2(nd.get("x", 0), nd.get("y", 0)))
		var ntype = nd.get("nodeType", "small")
		var ti = node_types.get(ntype, node_types["small"])
		var radius = max(ti["radius"] * zoom_level, ti["radius"] * 0.35)
		var dist = scr.distance_to(screen_pos)
		if dist <= radius + 8 and dist < closest_dist:
			closest_dist = dist
			closest_id = node_id
	return closest_id

func _get_talent_by_id(talent_id: String) -> Dictionary:
	for t in talents_list:
		if t.get("id", "") == talent_id:
			return t
	return {}

func _get_talent_index_in_category(talent_id: String) -> int:
	var talent = _get_talent_by_id(talent_id)
	if talent.is_empty():
		return -1
	var cat = talent.get("category", "")
	var idx = 0
	for t in talents_list:
		if t.get("category") == cat:
			if t.get("id") == talent_id:
				return idx
			idx += 1
	return -1

func _get_saved_level(node_id: String) -> int:
	var talent = _get_talent_by_id(node_id)
	if talent.is_empty():
		return 0
	var cat = talent.get("category", "")
	var branch = player_skill_tree.get(cat, [])
	var idx = _get_talent_index_in_category(node_id)
	if idx == -1 or idx >= branch.size():
		return 0
	return branch[idx]

func _get_total_level(node_id: String) -> int:
	return _get_saved_level(node_id) + pending_points.get(node_id, 0)

func _is_node_locked(talent_id: String) -> bool:
	var talent = _get_talent_by_id(talent_id)
	if talent.is_empty():
		return false
	var cat = talent.get("category", "")
	var idx = _get_talent_index_in_category(talent_id)
	for locked in locked_config:
		if locked.get("category") == cat and int(locked.get("index", -1)) == idx:
			if talent_system and talent_system.has_method("get_unlocks"):
				var unlocks = talent_system.get_unlocks()
				return ("talent:" + cat + ":" + str(idx)) not in unlocks
			return true
	return false

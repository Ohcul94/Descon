extends Control

# ==============================================================================
# PlayerCombosUI.gd - Visor Dinámico de Combos y Sinergias (Atajo: 'K')
# ==============================================================================
# Muestra en vivo los combos de cargas (chargePools) y combos clásicos activos
# configurados en el servidor (combatCombosConfig), comparándolos contra las
# municiones, esferas y definitiva equipadas actualmente por el piloto.
# ==============================================================================

var is_open: bool = false
var is_dragging: bool = false
var drag_offset: Vector2 = Vector2.ZERO

var window_panel: Panel = null
var header_bar: Control = null
var content_vbox: VBoxContainer = null
var filter_mode: String = "ready" # "all" | "ready" | "pools"
var _filter_buttons: Dictionary = {}

func _nm():
	return get_node_or_null("/root/NetworkManager")

func _ready():
	add_to_group("player_combos_ui")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false

	_build_ui_structure()

	var nm = _nm()
	if nm:
		if nm.has_signal("config_updated") and not nm.config_updated.is_connected(_on_config_changed):
			nm.config_updated.connect(_on_config_changed)
		if nm.has_signal("admin_config_updated") and not nm.admin_config_updated.is_connected(_on_config_changed):
			nm.admin_config_updated.connect(_on_config_changed)

func _on_config_changed(_d = null):
	if is_open:
		update_ui()

func _build_ui_structure():
	window_panel = Panel.new()
	window_panel.name = "CombosWindow"
	window_panel.custom_minimum_size = Vector2(620, 620)
	window_panel.clip_contents = true
	window_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	window_panel.gui_input.connect(func(ev):
		if ev is InputEventMouseButton or ev is InputEventScreenTouch:
			get_viewport().set_input_as_handled()
	)

	var sb_win = StyleBoxFlat.new()
	sb_win.bg_color = Color(0.015, 0.025, 0.045, 0.96)
	sb_win.border_width_left = 2; sb_win.border_width_top = 2
	sb_win.border_width_right = 2; sb_win.border_width_bottom = 2
	sb_win.border_color = Color(1.0, 0.82, 0.28, 0.8)
	sb_win.set_corner_radius_all(8)
	sb_win.shadow_color = Color(0, 0, 0, 0.78)
	sb_win.shadow_size = 24
	window_panel.add_theme_stylebox_override("panel", sb_win)
	add_child(window_panel)

	_reposition_window()

	var margin = MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 12)
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 14)
	window_panel.add_child(margin)

	var main_vbox = VBoxContainer.new()
	main_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main_vbox.add_theme_constant_override("separation", 8)
	margin.add_child(main_vbox)

	# Cabecera arrastrable
	header_bar = PanelContainer.new()
	header_bar.custom_minimum_size = Vector2(0, 34)
	var sb_header = StyleBoxFlat.new()
	sb_header.bg_color = Color(0.04, 0.05, 0.09, 0.92)
	sb_header.border_width_bottom = 1
	sb_header.border_color = Color(1.0, 0.82, 0.28, 0.55)
	sb_header.corner_radius_top_left = 6
	sb_header.corner_radius_top_right = 6
	header_bar.add_theme_stylebox_override("panel", sb_header)
	header_bar.gui_input.connect(_on_header_gui_input)
	main_vbox.add_child(header_bar)

	var h_box = HBoxContainer.new()
	h_box.add_theme_constant_override("separation", 8)
	header_bar.add_child(h_box)

	var icon_title = Label.new()
	icon_title.text = " ⚡ "
	icon_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h_box.add_child(icon_title)

	var title_lbl = Label.new()
	title_lbl.text = "COMBOS Y SINERGIAS DE COMBATE"
	title_lbl.add_theme_font_size_override("font_size", 13)
	title_lbl.add_theme_color_override("font_color", Color(1.0, 0.88, 0.4))
	title_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h_box.add_child(title_lbl)

	var spacer = Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h_box.add_child(spacer)

	var btn_close = Button.new()
	btn_close.text = " ✕ "
	btn_close.custom_minimum_size = Vector2(28, 24)
	btn_close.add_theme_font_size_override("font_size", 11)
	btn_close.add_theme_color_override("font_color", Color(1.0, 0.35, 0.35))
	var sb_close = StyleBoxFlat.new()
	sb_close.bg_color = Color(0.18, 0.05, 0.07, 0.7)
	sb_close.set_corner_radius_all(4)
	btn_close.add_theme_stylebox_override("normal", sb_close)
	btn_close.pressed.connect(func():
		toggle()
		var hud = get_tree().get_first_node_in_group("main_hud")
		if is_instance_valid(hud) and hud.has_method("_update_icon_state"):
			hud._update_icon_state("Combos", false)
	)
	h_box.add_child(btn_close)

	# Subtítulo explicativo + Filtros
	var hint_lbl = Label.new()
	hint_lbl.text = "Se activan automáticamente en combate. Al detonar 1 combo se consumen todas las cargas activas para que elijas qué efecto priorizar."
	hint_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint_lbl.add_theme_font_size_override("font_size", 11)
	hint_lbl.add_theme_color_override("font_color", Color(0.75, 0.82, 0.9))
	main_vbox.add_child(hint_lbl)

	var filter_row = HBoxContainer.new()
	filter_row.add_theme_constant_override("separation", 6)
	main_vbox.add_child(filter_row)

	for f_def in [
		{"id": "all", "text": "Todos"},
		{"id": "ready", "text": "✅ Usables con mi equipo"},
		{"id": "pools", "text": "⚡ Solo Cargas"}
	]:
		var fbtn = Button.new()
		fbtn.text = f_def.text
		fbtn.custom_minimum_size = Vector2(0, 28)
		fbtn.add_theme_font_size_override("font_size", 11)
		fbtn.pressed.connect(func():
			filter_mode = f_def.id
			_refresh_filter_styles()
			update_ui()
		)
		filter_row.add_child(fbtn)
		_filter_buttons[f_def.id] = fbtn
	_refresh_filter_styles()

	# Scroll de tarjetas
	var scroll = ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.clip_contents = true
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	main_vbox.add_child(scroll)

	content_vbox = VBoxContainer.new()
	content_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content_vbox.add_theme_constant_override("separation", 10)
	scroll.add_child(content_vbox)

func _refresh_filter_styles():
	for fid in _filter_buttons:
		var btn: Button = _filter_buttons[fid]
		var active = (fid == filter_mode)
		var sb = StyleBoxFlat.new()
		sb.set_corner_radius_all(5)
		if active:
			sb.bg_color = Color(0.18, 0.25, 0.38, 0.95)
			sb.border_width_bottom = 2
			sb.border_color = Color(1.0, 0.82, 0.28)
			btn.add_theme_color_override("font_color", Color(1.0, 0.9, 0.5))
		else:
			sb.bg_color = Color(0.08, 0.11, 0.17, 0.8)
			btn.add_theme_color_override("font_color", Color(0.75, 0.8, 0.88))
		btn.add_theme_stylebox_override("normal", sb)

func toggle():
	is_open = !is_open
	visible = is_open
	if is_open:
		_reposition_window()
		update_ui()
		if get_parent():
			get_parent().move_child(self, get_parent().get_child_count() - 1)
			z_index = 105
	else:
		z_index = 0

func _input(event: InputEvent):
	if not is_open:
		return
	var focus_node = get_viewport().gui_get_focus_owner()
	if focus_node is LineEdit or focus_node is TextEdit:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		toggle()
		var hud = get_tree().get_first_node_in_group("main_hud")
		if is_instance_valid(hud) and hud.has_method("_update_icon_state"):
			hud._update_icon_state("Combos", false)
		get_viewport().set_input_as_handled()

func _reposition_window():
	if not is_instance_valid(window_panel): return
	var vp_size = get_viewport_rect().size
	var target_w = min(650.0, vp_size.x * 0.94)
	var target_h = min(640.0, vp_size.y * 0.90)
	window_panel.custom_minimum_size = Vector2(target_w, target_h)
	window_panel.size = Vector2(target_w, target_h)
	window_panel.position = Vector2(max(10.0, (vp_size.x - target_w) / 2.0), max(10.0, (vp_size.y - target_h) / 2.0))

func _on_header_gui_input(event: InputEvent):
	var handled = false
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			is_dragging = true
			drag_offset = window_panel.global_position - event.global_position
		else:
			is_dragging = false
		handled = true
	elif event is InputEventScreenTouch:
		if event.pressed:
			is_dragging = true
			drag_offset = window_panel.global_position - event.position
		else:
			is_dragging = false
		handled = true
	elif event is InputEventMouseMotion and is_dragging:
		var new_pos = event.global_position + drag_offset
		var vp_size = get_viewport_rect().size
		new_pos.x = clampf(new_pos.x, 0.0, maxf(0.0, vp_size.x - window_panel.size.x))
		new_pos.y = clampf(new_pos.y, 0.0, maxf(0.0, vp_size.y - window_panel.size.y))
		window_panel.global_position = new_pos
		handled = true
	elif event is InputEventScreenDrag and is_dragging:
		var new_pos = event.position + drag_offset
		var vp_size = get_viewport_rect().size
		new_pos.x = clampf(new_pos.x, 0.0, maxf(0.0, vp_size.x - window_panel.size.x))
		new_pos.y = clampf(new_pos.y, 0.0, maxf(0.0, vp_size.y - window_panel.size.y))
		window_panel.global_position = new_pos
		handled = true
	if handled:
		get_viewport().set_input_as_handled()

func _norm_key(raw: String) -> String:
	var s = raw.strip_edges().to_lower()
	return s.replace("á", "a").replace("é", "e").replace("í", "i").replace("ó", "o").replace("ú", "u")

func _get_player_loadout() -> Dictionary:
	var equipped_ammos: Dictionary = {}
	var equipped_skills: Dictionary = {}
	var has_shield_cap := false
	var p = get_tree().get_first_node_in_group("player")
	if is_instance_valid(p):
		if "ammo_slots" in p and typeof(p.ammo_slots) == TYPE_ARRAY:
			for a in p.ammo_slots:
				var k = _norm_key(str(a))
				if k != "":
					equipped_ammos[k] = true
		if "equipped_ultimate" in p and str(p.equipped_ultimate) != "":
			equipped_skills[_norm_key(str(p.equipped_ultimate))] = true
		if "max_shield" in p and float(p.max_shield) > 0.0:
			has_shield_cap = true
		var sm = p.get_node_or_null("SpheresManager")
		if is_instance_valid(sm) and "spheres_data" in sm:
			for sd in sm.spheres_data:
				if typeof(sd) == TYPE_DICTIONARY and sd.get("equipped") != null:
					var eq = sd.get("equipped")
					var sk = ""
					if typeof(eq) == TYPE_DICTIONARY:
						sk = str(eq.get("skill_name", ""))
					elif eq is Resource and "skill_name" in eq:
						sk = str(eq.skill_name)
					sk = _norm_key(sk)
					if sk != "":
						equipped_skills[sk] = true
	return {
		"ammos": equipped_ammos,
		"skills": equipped_skills,
		"has_shield": has_shield_cap
	}

func _resolve_ammo_name(key: String) -> String:
	var k = key.strip_edges().to_lower()
	if k == "*": return "Cualquier munición"
	var nm = _nm()
	if nm and typeof(nm.server_config) == TYPE_DICTIONARY:
		var shop = nm.server_config.get("shopItems", {})
		var ammos = shop.get("ammo", {})
		if typeof(ammos) == TYPE_DICTIONARY and ammos.has(k):
			var arr = ammos[k]
			if typeof(arr) == TYPE_ARRAY and not arr.is_empty() and typeof(arr[0]) == TYPE_DICTIONARY:
				return str(arr[0].get("name", k.capitalize()))
	return k.capitalize()

func _resolve_skill_name(key: String) -> String:
	var k = _norm_key(key)
	if k == "*": return "Cualquier habilidad"
	var nm = _nm()
	if nm and typeof(nm.server_config) == TYPE_DICTIONARY:
		var skills_cfg = nm.server_config.get("skillsData", {})
		if typeof(skills_cfg) == TYPE_DICTIONARY:
			for sk_k in skills_cfg:
				if _norm_key(str(sk_k)) == k and typeof(skills_cfg[sk_k]) == TYPE_DICTIONARY:
					return str(skills_cfg[sk_k].get("name", str(sk_k)))
	return key.strip_edges()

func _format_token_list(tokens: Array, is_ammo: bool, equipped_map: Dictionary) -> String:
	if tokens.is_empty():
		return "—"
	var parts: Array = []
	for t in tokens:
		var clean = _norm_key(str(t))
		if clean == "": continue
		var disp = _resolve_ammo_name(clean) if is_ammo else _resolve_skill_name(clean)
		if clean == "*" or equipped_map.has(clean):
			parts.append("[color=#80ed99][b]✓ %s[/b][/color]" % disp)
		else:
			parts.append("[color=#cbd5e1]%s[/color]" % disp)
	return ", ".join(parts)

func _describe_detonator_effect(det: Dictionary) -> String:
	var ef = str(det.get("effectType", "bonus_damage_pct"))
	var pct = float(det.get("pctPerStack", 0))
	var flat = int(det.get("flatPerStack", 0))
	var base_ms = int(det.get("baseMs", 0))
	var per_ms = int(det.get("msPerStack", 0))
	var dur_ms = int(det.get("effectDurationMs", 0))
	var rad = int(det.get("aoeRadius", 220))
	match ef:
		"bonus_damage_pct":
			return "+%.0f%% daño extra por carga (si detona con skill, potencia tu siguiente impacto)" % pct
		"bonus_damage_flat":
			return "+%d daño plano por carga (si detona con skill, potencia tu siguiente impacto)" % flat
		"shield_restore":
			return "Restaura %.0f%% escudo máx.%s por carga (requiere escudo equipado)" % [pct, (" + %d" % flat) if flat > 0 else ""]
		"hp_heal":
			return "Cura %.0f%% vida máx.%s por carga (escala con talentos)" % [pct, (" + %d" % flat) if flat > 0 else ""]
		"aoe_burst":
			return "Explosión en área (%dpx): %.0f%% daño ref.%s por carga" % [rad, pct, (" + %d" % flat) if flat > 0 else ""]
		"apply_root":
			return "Enraíza (inmoviliza) %dms + %dms por carga" % [base_ms, per_ms]
		"apply_stun":
			return "Aturde (Stun) %dms + %dms por carga" % [base_ms, per_ms]
		"apply_slow":
			return "Ralentiza %.0f%%/carga por %dms + %dms/carga" % [pct, base_ms, per_ms]
		"apply_silence":
			return "Silencia %dms + %dms por carga" % [base_ms, per_ms]
		"apply_vulnerable":
			return "Aplica Vulnerabilidad: +%.0f%% daño recibido por carga durante %.1fs" % [pct, maxf(0.5, float(dur_ms if dur_ms > 0 else 4000) / 1000.0)]
		"knockback":
			return "Empuja al objetivo %dpx por carga" % flat
		"cd_refund":
			return "Reduce cooldown de tus esferas en %dms + %dms por carga" % [base_ms, per_ms]
		_:
			return ef

func _has_any_match(tokens: Array, equipped_map: Dictionary) -> bool:
	for t in tokens:
		var clean = _norm_key(str(t))
		if clean == "*" or equipped_map.has(clean):
			return true
	return false

func update_ui():
	if not is_instance_valid(content_vbox):
		return
	for ch in content_vbox.get_children():
		content_vbox.remove_child(ch)
		ch.queue_free()

	var nm = _nm()
	var cfg = nm.server_config if (nm and typeof(nm.server_config) == TYPE_DICTIONARY) else {}
	var combos_cfg = cfg.get("combatCombosConfig", {})
	if typeof(combos_cfg) != TYPE_DICTIONARY or combos_cfg.is_empty():
		var empty_lbl = Label.new()
		empty_lbl.text = "Conectate al servidor o actualizá la configuración para ver los combos activos."
		empty_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		empty_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty_lbl.add_theme_color_override("font_color", Color(0.8, 0.8, 0.8))
		content_vbox.add_child(empty_lbl)
		return

	var loadout = _get_player_loadout()
	var pools = combos_cfg.get("chargePools", {})
	var shown_count := 0

	if typeof(pools) == TYPE_DICTIONARY and not pools.is_empty():
		var sec_lbl = Label.new()
		sec_lbl.text = "⚡ COMBOS DE CARGAS ACUMULABLES"
		sec_lbl.add_theme_font_size_override("font_size", 12)
		sec_lbl.add_theme_color_override("font_color", Color(0.45, 0.9, 1.0))
		content_vbox.add_child(sec_lbl)

		for pool_id in pools:
			var pool = pools[pool_id]
			if typeof(pool) != TYPE_DICTIONARY or pool.get("enabled", true) == false:
				continue
			var gens = pool.get("generators", {})
			var gen_ammos: Array = gens.get("ammos", []) if typeof(gens) == TYPE_DICTIONARY else []
			var gen_skills: Array = gens.get("skills", []) if typeof(gens) == TYPE_DICTIONARY else []
			var dets: Array = pool.get("detonators", []) if typeof(pool.get("detonators")) == TYPE_ARRAY else []

			var has_gen = _has_any_match(gen_ammos, loadout.ammos) or _has_any_match(gen_skills, loadout.skills)
			var has_det := false
			for d in dets:
				if typeof(d) != TYPE_DICTIONARY or d.get("enabled", true) == false: continue
				if str(d.get("effectType", "")) == "shield_restore" and not loadout.has_shield: continue
				var tt = str(d.get("triggerType", "any"))
				var trigs = d.get("triggers", [])
				var match_ok = false
				if tt == "ammo": match_ok = _has_any_match(trigs, loadout.ammos)
				elif tt == "skill": match_ok = _has_any_match(trigs, loadout.skills)
				else: match_ok = _has_any_match(trigs, loadout.ammos) or _has_any_match(trigs, loadout.skills)
				if match_ok:
					has_det = true
					break

			var is_ready = has_gen and has_det
			if filter_mode == "ready" and not is_ready:
				continue

			shown_count += 1
			_add_pool_card(pool, loadout, has_gen, has_det)

	if filter_mode != "pools":
		var classic_keys = ["ruptura", "cortocircuito", "hemorragia", "emboscada"]
		var classic_cards: Array = []
		for ck in classic_keys:
			var c = combos_cfg.get(ck, null)
			if typeof(c) != TYPE_DICTIONARY or c.get("enabled", true) == false:
				continue
			var trig_ammos = c.get("triggerAmmos", [])
			var trig_skills = c.get("triggerSkills", [])
			var usable = _has_any_match(trig_ammos, loadout.ammos) and (trig_skills.is_empty() or _has_any_match(trig_skills, loadout.skills))
			if filter_mode == "ready" and not usable:
				continue
			classic_cards.append({"key": ck, "data": c, "usable": usable})

		if not classic_cards.is_empty():
			var c_hdr = Label.new()
			c_hdr.text = "✨ COMBOS CLÁSICOS POR ESTADO"
			c_hdr.add_theme_font_size_override("font_size", 12)
			c_hdr.add_theme_color_override("font_color", Color(1.0, 0.8, 0.4))
			content_vbox.add_child(c_hdr)
			for entry in classic_cards:
				shown_count += 1
				_add_classic_card(entry.key, entry.data, loadout, entry.usable)

	if shown_count == 0:
		var none_lbl = Label.new()
		none_lbl.text = "No tenés combos usables con tu equipamiento actual. Cambiá a 'Todos' para explorar los disponibles." if filter_mode == "ready" else "No hay combos que coincidan con tu filtro actual."
		none_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		none_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		none_lbl.add_theme_color_override("font_color", Color(0.7, 0.78, 0.88))
		content_vbox.add_child(none_lbl)

func _add_pool_card(pool: Dictionary, loadout: Dictionary, has_gen: bool, has_det: bool):
	var col_str = str(pool.get("color", "#4cc9f0"))
	var accent = Color(col_str) if Color.html_is_valid(col_str) else Color("#4cc9f0")

	var card = PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sb = StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.06, 0.11, 0.92)
	sb.border_width_left = 4
	sb.border_width_top = 1; sb.border_width_right = 1; sb.border_width_bottom = 1
	sb.border_color = Color(accent.r, accent.g, accent.b, 0.55)
	sb.set_corner_radius_all(6)
	card.add_theme_stylebox_override("panel", sb)
	content_vbox.add_child(card)

	var m = MarginContainer.new()
	m.add_theme_constant_override("margin_top", 8); m.add_theme_constant_override("margin_bottom", 8)
	m.add_theme_constant_override("margin_left", 10); m.add_theme_constant_override("margin_right", 10)
	card.add_child(m)

	var vb = VBoxContainer.new()
	vb.add_theme_constant_override("separation", 5)
	m.add_child(vb)

	# Título + badge
	var top = HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	vb.add_child(top)

	var title = Label.new()
	var dur_sec = float(pool.get("durationMs", 8000)) / 1000.0
	title.text = "%s %s  (Máx %d cargas · %.1fs)" % [str(pool.get("icon", "⚡")), str(pool.get("name", "Combo")), int(pool.get("maxStacks", 5)), dur_sec]
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.add_theme_font_size_override("font_size", 13)
	title.add_theme_color_override("font_color", accent)
	top.add_child(title)

	var status_lbl = Label.new()
	status_lbl.add_theme_font_size_override("font_size", 10)
	if has_gen and has_det:
		status_lbl.text = "✅ EQUIPADO"
		status_lbl.add_theme_color_override("font_color", Color(0.45, 0.95, 0.55))
	elif has_gen or has_det:
		status_lbl.text = "🔸 PARCIAL"
		status_lbl.add_theme_color_override("font_color", Color(1.0, 0.82, 0.3))
	else:
		status_lbl.text = "⚪ DISPONIBLE"
		status_lbl.add_theme_color_override("font_color", Color(0.6, 0.65, 0.72))
	top.add_child(status_lbl)

	var desc_txt = str(pool.get("desc", ""))
	if desc_txt != "":
		var d_lbl = Label.new()
		d_lbl.text = desc_txt
		d_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		d_lbl.add_theme_font_size_override("font_size", 11)
		d_lbl.add_theme_color_override("font_color", Color(0.75, 0.8, 0.88))
		vb.add_child(d_lbl)

	# Generadores
	var gens = pool.get("generators", {})
	var gen_ammos: Array = gens.get("ammos", []) if typeof(gens) == TYPE_DICTIONARY else []
	var gen_skills: Array = gens.get("skills", []) if typeof(gens) == TYPE_DICTIONARY else []
	var gen_parts: Array = []
	if not gen_ammos.is_empty():
		gen_parts.append("[color=#72efdd]Munición:[/color] " + _format_token_list(gen_ammos, true, loadout.ammos))
	if not gen_skills.is_empty():
		gen_parts.append("[color=#72efdd]Skills:[/color] " + _format_token_list(gen_skills, false, loadout.skills))

	var gen_rtl = RichTextLabel.new()
	gen_rtl.bbcode_enabled = true
	gen_rtl.fit_content = true
	gen_rtl.scroll_active = false
	gen_rtl.add_theme_font_size_override("normal_font_size", 11)
	gen_rtl.text = "🔋 [b]Carga (+%d):[/b] %s" % [int(pool.get("stacksPerHit", 1)), "  |  ".join(gen_parts)]
	vb.add_child(gen_rtl)

	# Detonadores
	var dets: Array = pool.get("detonators", []) if typeof(pool.get("detonators")) == TYPE_ARRAY else []
	for d in dets:
		if typeof(d) != TYPE_DICTIONARY or d.get("enabled", true) == false:
			continue
		var tt = str(d.get("triggerType", "any"))
		var trigs = d.get("triggers", [])
		var trig_text := ""
		if tt == "ammo":
			trig_text = "Al impactar " + _format_token_list(trigs, true, loadout.ammos)
		elif tt == "skill":
			trig_text = "Al usar " + _format_token_list(trigs, false, loadout.skills)
		else:
			trig_text = "Con " + _format_token_list(trigs, false, loadout.skills)
		var min_s = int(d.get("minStacks", 1))
		var eff_desc = _describe_detonator_effect(d)
		var det_rtl = RichTextLabel.new()
		det_rtl.bbcode_enabled = true
		det_rtl.fit_content = true
		det_rtl.scroll_active = false
		det_rtl.add_theme_font_size_override("normal_font_size", 11)
		det_rtl.text = "💥 [color=#ffe066][b]Detona (%d+):[/b][/color] %s → [color=#e2e8f0]%s[/color]" % [min_s, trig_text, eff_desc]
		vb.add_child(det_rtl)

func _add_classic_card(key: String, c: Dictionary, loadout: Dictionary, usable: bool):
	var col_str = str(c.get("color", "#ffe066"))
	var accent = Color(col_str) if Color.html_is_valid(col_str) else Color("#ffe066")

	var card = PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sb = StyleBoxFlat.new()
	sb.bg_color = Color(0.035, 0.05, 0.09, 0.88)
	sb.border_width_left = 3
	sb.border_width_top = 1; sb.border_width_right = 1; sb.border_width_bottom = 1
	sb.border_color = Color(accent.r, accent.g, accent.b, 0.45)
	sb.set_corner_radius_all(6)
	card.add_theme_stylebox_override("panel", sb)
	content_vbox.add_child(card)

	var m = MarginContainer.new()
	m.add_theme_constant_override("margin_top", 7); m.add_theme_constant_override("margin_bottom", 7)
	m.add_theme_constant_override("margin_left", 10); m.add_theme_constant_override("margin_right", 10)
	card.add_child(m)

	var vb = VBoxContainer.new()
	vb.add_theme_constant_override("separation", 3)
	m.add_child(vb)

	var top = HBoxContainer.new()
	vb.add_child(top)
	var lbl = Label.new()
	lbl.text = str(c.get("name", key.capitalize()))
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.add_theme_color_override("font_color", accent)
	top.add_child(lbl)

	var badge = Label.new()
	badge.text = "✅ EQUIPADO" if usable else "⚪ DISPONIBLE"
	badge.add_theme_font_size_override("font_size", 10)
	badge.add_theme_color_override("font_color", Color(0.45, 0.95, 0.55) if usable else Color(0.6, 0.65, 0.72))
	top.add_child(badge)

	var rtl = RichTextLabel.new()
	rtl.bbcode_enabled = true
	rtl.fit_content = true
	rtl.scroll_active = false
	rtl.add_theme_font_size_override("normal_font_size", 11)
	var ammos_txt = _format_token_list(c.get("triggerAmmos", []), true, loadout.ammos)
	var extra_info = "+%.0f%% daño" % float(c.get("bonusDmgPct", 0))
	if key == "ruptura":
		extra_info = "Objetivo con Slow + %s → +%s y micro-stun (%dms)" % [ammos_txt, extra_info, int(c.get("stunMs", 500))]
	elif key == "cortocircuito":
		extra_info = "Objetivo silenciado + %s → +%s (+%d%% vs escudo) y -%dms CD esferas" % [ammos_txt, extra_info, int(c.get("bonusShieldDmgPct", 40)), int(c.get("cdRefundMs", 800))]
	elif key == "hemorragia":
		extra_info = "Objetivo sangrando + %s → +%s y +%d%% curación" % [ammos_txt, extra_info, int(c.get("extraHealPct", 45))]
	elif key == "emboscada":
		var sk_txt = _format_token_list(c.get("triggerSkills", []), false, loadout.skills)
		extra_info = "Usar %s → disparo con %s hace +%s y aplica Slow %d%%" % [sk_txt, ammos_txt, extra_info, int(c.get("slowAmount", 35))]
	rtl.text = extra_info
	vb.add_child(rtl)

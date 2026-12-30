extends Control

# SpheresTab.gd - Vista Unificada de Esferas y Habilidades (1-click UX)
# Mantiene 100% compatibilidad con la autoridad del servidor y configuración de AdminDash:
#   - Slots orbitales (0..3) + Definitiva (Slot 3)
#   - Esferas crafteables instaladas en cada slot (Roja/Azul/Verde/Amarilla)
#   - Lectura dinámica de stats desde server_config.shopItems.spheres
#   - Auto-swap / auto-install sincronizado con inventoryHandlers.js

const StatColors = preload("res://scripts/ui/StatColors.gd")

var inv_main = null
var _preloaded_skills: Array = []
var _texture_cache: Dictionary = {}
var _has_preloaded: bool = false
var _icons_loaded_from_config: bool = false

func preload_resources() -> void:
	_preload_resources_once()

func _get_color_from_skill_type(skill_type: String) -> Color:
	match skill_type.to_upper():
		"ATAQUE": return Color.RED
		"DEFENSA": return Color.AQUA
		"CURACIÓN", "CURACION": return Color.GREEN
		"MOVIMIENTO", "UTILIDAD": return Color.YELLOW
		_: return Color.SLATE_GRAY

# ============================================================
# HELPERS DE ESFERAS FÍSICAS (colores, stats, iconos)
# ============================================================

func _sphere_color_key(slot_data) -> String:
	if typeof(slot_data) != TYPE_DICTIONARY: return ""

	var sp = slot_data.get("sphere")
	if sp != null and typeof(sp) == TYPE_DICTIONARY:
		var c: String = str(sp.get("type", sp.get("sphereColor", ""))).to_lower()
		match c:
			"roja", "red": return "roja"
			"azul", "blue": return "azul"
			"verde", "green": return "verde"
			"amarilla", "amarillo", "yellow": return "amarilla"

	var explicit: String = str(slot_data.get("type", "")).to_lower()
	match explicit:
		"roja", "red": return "roja"
		"azul", "blue": return "azul"
		"verde", "green": return "verde"
		"amarilla", "amarillo", "yellow": return "amarilla"

	var eq = slot_data.get("equipped")
	if eq != null:
		var st = ""
		if typeof(eq) == TYPE_DICTIONARY: st = str(eq.get("type", "")).to_lower()
		elif "type" in eq: st = str(eq.type).to_lower()
		if st != "":
			return _sphere_color_for_type(st)

	return ""

func _sphere_color_name(key: String) -> String:
	match key:
		"roja": return "Roja"
		"azul": return "Azul"
		"verde": return "Verde"
		"amarilla": return "Amarilla"
	return ""

func _sphere_color_of_item(item) -> String:
	if typeof(item) != TYPE_DICTIONARY: return ""
	var sc: String = str(item.get("sphereColor", "")).to_lower()
	if sc != "": return sc
	var iid: String = str(item.get("id", "")).to_lower()
	if iid == "esfera_roja": return "roja"
	if iid == "esfera_azul": return "azul"
	if iid == "esfera_verde": return "verde"
	if iid == "esfera_amarilla": return "amarilla"
	return ""

func _sphere_color_for_type(skill_type: String) -> String:
	var t: String = skill_type.to_lower()
	t = t.replace("ó", "o").replace("é", "e").replace("í", "i").replace("á", "a").replace("ú", "u").replace("ü", "u")
	if t == "ataque": return "roja"
	if t == "defensa": return "azul"
	if t == "curacion": return "verde"
	return "amarilla"

func _skill_type_matches_filter(skill_type: String, filter: String) -> bool:
	if filter == "ANY": return true
	var s_t = skill_type.to_upper().strip_edges()
	var f = filter.to_upper().strip_edges()
	if f == "UTILIDAD" or f == "MOVIMIENTO" or f == "UTILIDAD / MOVIMIENTO":
		return s_t == "UTILIDAD" or s_t == "MOVIMIENTO" or s_t == "UTILIDAD / MOVIMIENTO"
	if f == "CURACIÓN" or f == "CURACION":
		return s_t == "CURACIÓN" or s_t == "CURACION"
	return s_t == f

func _color_to_rgb(key: String) -> Color:
	match key:
		"roja": return Color(0.95, 0.35, 0.32)
		"azul": return Color(0.32, 0.72, 0.98)
		"verde": return Color(0.35, 0.9, 0.45)
		"amarilla": return Color(0.98, 0.9, 0.35)
	return Color.WHITE

func _color_label(key: String) -> String:
	match key:
		"roja": return "ROJA"
		"azul": return "AZUL"
		"verde": return "VERDE"
		"amarilla": return "AMARILLA"
	return ""

func _type_label_for_sphere(key: String) -> String:
	match key:
		"roja": return "ATAQUE"
		"azul": return "DEFENSA"
		"verde": return "CURACIÓN"
		_: return "UTILIDAD"

func _sphere_icon_path(key: String) -> String:
	var cn: String = _sphere_color_name(key)
	if cn == "": return ""
	return "res://assets/Esferas/Esfera" + cn + "1.png"

func _get_sphere_master_config(key: String) -> Dictionary:
	if NetworkManager and NetworkManager.server_config:
		var spheres_cfg = NetworkManager.server_config.get("shopItems", {}).get("spheres", [])
		if typeof(spheres_cfg) == TYPE_ARRAY:
			var target_id = "esfera_" + key
			for ms in spheres_cfg:
				if typeof(ms) == TYPE_DICTIONARY:
					if str(ms.get("id", "")).to_lower() == target_id or str(ms.get("sphereColor", "")).to_lower() == key:
						return ms
	return {}

func _format_stat_entry(stat_key: String, val: float) -> String:
	var pct_val = val * 100.0 if abs(val) < 1.0 else val
	var sign_str = "+" if val >= 0 else ""
	match stat_key:
		"dmg_pct", "dmgPct": return "%s%s%% Daño" % [sign_str, str(snapped(pct_val, 0.1))]
		"shieldPct", "shield_pct": return "%s%s%% Escudo" % [sign_str, str(snapped(pct_val, 0.1))]
		"healPct", "heal_pct": return "%s%s%% Cura" % [sign_str, str(snapped(pct_val, 0.1))]
		"speedPct", "speed_pct": return "%s%s%% Vel." % [sign_str, str(snapped(pct_val, 0.1))]
		"hpPct", "hp_pct": return "%s%s%% Vida" % [sign_str, str(snapped(pct_val, 0.1))]
		"hpMod": return "%s%d Vida" % [sign_str, int(round(val))]
		"shieldMod": return "%s%d Escudo" % [sign_str, int(round(val))]
		"speedMod": return "%s%d Vel." % [sign_str, int(round(val))]
	return ""

func _get_sphere_bonus_text(key: String, installed_sp = null) -> String:
	var cfg = _get_sphere_master_config(key)
	var stats = cfg.get("stats", {}) if not cfg.is_empty() else {}
	if (typeof(stats) != TYPE_DICTIONARY and typeof(stats) != TYPE_ARRAY) or stats.is_empty():
		if typeof(installed_sp) == TYPE_DICTIONARY:
			stats = installed_sp.get("stats", {})
	var parts: Array = []
	if typeof(stats) == TYPE_DICTIONARY:
		for sk in stats:
			var s_txt = _format_stat_entry(str(sk), float(stats[sk]))
			if s_txt != "": parts.append(s_txt)
	elif typeof(stats) == TYPE_ARRAY:
		for entry in stats:
			if typeof(entry) == TYPE_DICTIONARY:
				var s_txt = _format_stat_entry(str(entry.get("key", "")), float(entry.get("val", 0)))
				if s_txt != "": parts.append(s_txt)
	return " • ".join(parts)

func _get_owned_spheres() -> Array:
	var owned: Array = []
	if inv_main == null: return owned
	for item in inv_main.inventory_items:
		if typeof(item) != TYPE_DICTIONARY: continue
		if _sphere_color_of_item(item) != "":
			owned.append(item)
	return owned

func _find_owned_sphere_by_color(key: String):
	for item in _get_owned_spheres():
		if _sphere_color_of_item(item) == key:
			return item
	return null

func _count_installed_by_color() -> Dictionary:
	var counts := {}
	var sm = inv_main.spheres_manager if inv_main else null
	if is_instance_valid(sm):
		for s in sm.spheres_data:
			var key: String = _sphere_color_key(s)
			if key != "":
				counts[key] = int(counts.get(key, 0)) + 1
	return counts

func _count_owned_by_color() -> Dictionary:
	var counts := {}
	for item in _get_owned_spheres():
		var key: String = _sphere_color_of_item(item)
		if key != "":
			counts[key] = int(counts.get(key, 0)) + 1
	return counts

func _player_owns_sphere_color(req_color: String) -> bool:
	var inst_counts = _count_installed_by_color()
	if int(inst_counts.get(req_color, 0)) > 0:
		return true
	var owned_counts = _count_owned_by_color()
	if int(owned_counts.get(req_color, 0)) > 0:
		return true
	return false

func _sync_sphere_swap(target_slot: int, req_color: String):
	var sm = inv_main.spheres_manager if inv_main else null
	if not is_instance_valid(sm) or target_slot < 0 or target_slot >= sm.spheres_data.size(): return
	var cur_sp = sm.spheres_data[target_slot].get("sphere")
	if cur_sp and typeof(cur_sp) == TYPE_DICTIONARY:
		var cur_c = _sphere_color_key(sm.spheres_data[target_slot])
		if cur_c == req_color: return

	for j in range(min(sm.spheres_data.size(), 4)):
		if j == target_slot: continue
		var other_c = _sphere_color_key(sm.spheres_data[j])
		if other_c == req_color:
			var temp_sp = sm.spheres_data[target_slot].get("sphere")
			var temp_type = sm.spheres_data[target_slot].get("type")
			var temp_color = sm.spheres_data[target_slot].get("color")
			var temp_eq = sm.spheres_data[target_slot].get("equipped")

			sm.spheres_data[target_slot]["sphere"] = sm.spheres_data[j].get("sphere")
			sm.spheres_data[target_slot]["type"] = sm.spheres_data[j].get("type")
			sm.spheres_data[target_slot]["color"] = sm.spheres_data[j].get("color")

			sm.spheres_data[j]["sphere"] = temp_sp
			sm.spheres_data[j]["type"] = temp_type
			sm.spheres_data[j]["color"] = temp_color

			var j_new_c = _sphere_color_key(sm.spheres_data[j])
			var temp_eq_type = ""
			if temp_eq != null:
				if typeof(temp_eq) == TYPE_DICTIONARY:
					temp_eq_type = str(temp_eq.get("type", ""))
				elif "type" in temp_eq:
					temp_eq_type = str(temp_eq.type)
			if temp_eq != null and _sphere_color_for_type(temp_eq_type) == j_new_c:
				sm.spheres_data[j]["equipped"] = temp_eq
			else:
				sm.spheres_data[j]["equipped"] = null
			return

	# Si no estaba en otro slot, ver si la tenemos en bodega (el server la auto-instala)
	var owned_item = _find_owned_sphere_by_color(req_color)
	if owned_item != null:
		sm.install_sphere(target_slot, {
			"id": owned_item.get("id", "esfera_" + req_color),
			"name": owned_item.get("name", "Esfera " + _sphere_color_name(req_color)),
			"type": req_color,
			"color": owned_item.get("color", ""),
			"icon": owned_item.get("icon", ""),
			"instanceId": str(owned_item.get("instanceId", ""))
		})

func _install_sphere_direct(slot_id: int, item: Dictionary):
	var sm = inv_main.spheres_manager if inv_main else null
	if not is_instance_valid(sm): return
	if NetworkManager:
		var sc = NetworkManager.check_sphere_slot_requirements(slot_id)
		if not sc.get("ok", true):
			NetworkManager.game_notification.emit({"msg": "SLOT BLOQUEADO: " + str(sc.get("msg", "")), "type": "error"})
			return
	var key = _sphere_color_of_item(item)
	NetworkManager.send_event("equipSphereItem", {"sphereId": slot_id, "instanceId": str(item.get("instanceId", ""))})
	sm.install_sphere(slot_id, {
		"id": item.get("id", ""),
		"name": item.get("name", "Esfera"),
		"type": key,
		"color": item.get("color", ""),
		"icon": item.get("icon", ""),
		"instanceId": str(item.get("instanceId", ""))
	})
	if inv_main:
		inv_main.pending_sphere_item = null
		inv_main.pending_sphere_slot = -1
	update_ui()

func _remove_sphere_direct(slot_id: int):
	var sm = inv_main.spheres_manager if inv_main else null
	NetworkManager.send_event("unequipSphereItem", {"sphereId": slot_id})
	if is_instance_valid(sm):
		sm.remove_sphere(slot_id)
	update_ui()

func _equip_skill_direct(slot_id: int, skill):
	var req_sphere_color: String = _sphere_color_for_type(str(skill.type))
	if NetworkManager:
		var req_check = NetworkManager.check_equip_requirements("", skill.skill_name)
		if not req_check.get("ok", true):
			NetworkManager.game_notification.emit({"msg": "HABILIDAD BLOQUEADA: " + str(req_check.get("msg", "")), "type": "error"})
			return
		var sc = NetworkManager.check_sphere_slot_requirements(slot_id)
		if not sc.get("ok", true):
			NetworkManager.game_notification.emit({"msg": "SLOT BLOQUEADO: " + str(sc.get("msg", "")), "type": "error"})
			return
	if not _player_owns_sphere_color(req_sphere_color):
		if NetworkManager:
			NetworkManager.game_notification.emit({"msg": "REQUIERE ESFERA " + _color_label(req_sphere_color) + ". Fabrícala en CRAFTEO.", "type": "error"})
		return
	_sync_sphere_swap(slot_id, req_sphere_color)
	NetworkManager.send_event("equipSphere", {"sphereId": slot_id, "skill": {"skill_name": skill.skill_name, "power_value": skill.power_value, "type": skill.type}})
	if is_instance_valid(inv_main.spheres_manager):
		inv_main.spheres_manager.equip_item(slot_id, skill)
	inv_main.selected_sphere_slot = -1
	inv_main.pending_skill_to_equip = null
	update_ui()

func setup(p_inv_main):
	inv_main = p_inv_main
	if NetworkManager:
		if NetworkManager.has_signal("ultimate_updated") and not NetworkManager.ultimate_updated.is_connected(_on_ultimate_updated_ui):
			NetworkManager.ultimate_updated.connect(_on_ultimate_updated_ui)
		if NetworkManager.has_signal("config_updated") and not NetworkManager.config_updated.is_connected(_on_config_updated_ui):
			NetworkManager.config_updated.connect(_on_config_updated_ui)
		if NetworkManager.has_signal("admin_config_updated") and not NetworkManager.admin_config_updated.is_connected(_on_config_updated_ui):
			NetworkManager.admin_config_updated.connect(_on_config_updated_ui)

func _on_config_updated_ui(_cfg = {}):
	_texture_cache.clear()
	_icons_loaded_from_config = false
	if _has_preloaded:
		_refresh_skill_icons_if_needed()
	if is_visible_in_tree():
		call_deferred("update_ui")

func _on_ultimate_updated_ui(_data):
	if is_visible_in_tree():
		call_deferred("update_ui")

func update_ui():
	if not inv_main: return
	clip_contents = true

	for n in get_children():
		remove_child(n)
		n.queue_free()

	var sm = inv_main.spheres_manager
	if not is_instance_valid(sm):
		var err = Label.new()
		err.text = "SISTEMA ORBITAL NO INICIALIZADO"
		err.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		err.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
		add_child(err)
		return

	var player_node = get_tree().get_first_node_in_group("player")
	var is_comb = player_node and player_node.has_method("is_in_combat") and player_node.is_in_combat()

	var root_v = VBoxContainer.new()
	root_v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root_v.offset_left = 6; root_v.offset_right = -6
	root_v.offset_top = 4; root_v.offset_bottom = -4
	root_v.add_theme_constant_override("separation", 6)
	add_child(root_v)

	# 1. HEADER COMPACTO (cantidad + bonos totales + estado combate / pendiente)
	_render_top_summary(root_v, sm, player_node, is_comb)

	# 2. FILA DE LOS 4 SLOTS ORBITALES + DEFINITIVA (SIEMPRE VISIBLE ARRIBA)
	_render_orbital_slots_row(root_v, sm, player_node, is_comb)

	# 3. BARRA COMPACTA DE BODEGA DE ESFERAS (SIEMPRE VISIBLE EN 1 FILA)
	_render_owned_spheres_bar(root_v, sm, is_comb)

	# 4. BIBLIOTECA DE HABILIDADES (EN LA MISMA PANTALLA, ABAJO)
	_render_skills_library_inline(root_v, sm, player_node, is_comb)

func _render_top_summary(parent: VBoxContainer, sm, player_node, is_comb: bool):
	var top_h = HBoxContainer.new()
	top_h.alignment = BoxContainer.ALIGNMENT_CENTER
	top_h.add_theme_constant_override("separation", 18)
	parent.add_child(top_h)

	var installed_total = 0
	for i in range(min(sm.spheres_data.size(), 4)):
		if sm.has_installed_sphere(i): installed_total += 1

	var count_lbl = Label.new()
	count_lbl.text = "ESFERAS: %d / 4" % installed_total
	count_lbl.modulate = Color.CYAN if installed_total > 0 else Color(1, 1, 1, 0.5)
	count_lbl.add_theme_font_size_override("font_size", 11)
	top_h.add_child(count_lbl)

	# Bonos pasivos totales de las esferas instaladas (calculados desde Entity.get_equipped_sphere_bonuses)
	if is_instance_valid(player_node):
		var bonuses = Entity.get_equipped_sphere_bonuses(player_node)
		var bonus_parts: Array = []
		if bonuses.get("dmg_pct", 0.0) > 0.01: bonus_parts.append("+%s%% Daño" % str(snapped(bonuses["dmg_pct"], 0.1)))
		if bonuses.get("shield_pct", 0.0) > 0.01: bonus_parts.append("+%s%% Escudo" % str(snapped(bonuses["shield_pct"], 0.1)))
		if bonuses.get("heal_pct", 0.0) > 0.01: bonus_parts.append("+%s%% Cura" % str(snapped(bonuses["heal_pct"], 0.1)))
		if bonuses.get("speed_pct", 0.0) > 0.01: bonus_parts.append("+%s%% Vel." % str(snapped(bonuses["speed_pct"], 0.1)))
		if bonuses.get("hp_pct", 0.0) > 0.01: bonus_parts.append("+%s%% Vida" % str(snapped(bonuses["hp_pct"], 0.1)))
		if not bonus_parts.is_empty():
			var b_lbl = Label.new()
			b_lbl.text = "BONOS: " + "  •  ".join(bonus_parts)
			b_lbl.modulate = Color(0.55, 1.0, 0.75)
			b_lbl.add_theme_font_size_override("font_size", 10)
			top_h.add_child(b_lbl)

	if is_comb:
		var warn = Label.new()
		warn.text = "[BLOQUEADO EN COMBATE]"
		warn.modulate = StatColors.NEGATIVE
		warn.add_theme_font_size_override("font_size", 11)
		top_h.add_child(warn)

	# Banner si viene una esfera pendiente desde HangarTab
	if inv_main.get("pending_sphere_item") != null:
		var p_item = inv_main.pending_sphere_item
		var p_box = HBoxContainer.new()
		p_box.alignment = BoxContainer.ALIGNMENT_CENTER
		p_box.add_theme_constant_override("separation", 10)
		parent.add_child(p_box)

		var b_lbl = Label.new()
		b_lbl.text = ">> CLICK EN UN SLOT ARRIBA PARA INSTALAR: " + str(p_item.get("name", "ESFERA")).to_upper()
		b_lbl.modulate = Color.YELLOW
		b_lbl.add_theme_font_size_override("font_size", 10)
		p_box.add_child(b_lbl)

		var c_btn = Button.new()
		c_btn.text = "CANCELAR"
		c_btn.add_theme_font_size_override("font_size", 9)
		c_btn.pressed.connect(func(): inv_main.pending_sphere_item = null; update_ui())
		p_box.add_child(c_btn)

func _render_orbital_slots_row(parent: VBoxContainer, sm, player_node, is_comb: bool):
	var row = HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 6)
	parent.add_child(row)

	var sel_slot: int = int(inv_main.get("selected_sphere_slot")) if inv_main.get("selected_sphere_slot") != null else -1

	for i in range(4):
		if i >= sm.spheres_data.size(): break
		var s_data = sm.spheres_data[i]
		var sphere_key: String = _sphere_color_key(s_data)
		var equipped = s_data.get("equipped")
		var installed_sp = s_data.get("sphere")
		var has_sphere = (installed_sp != null and typeof(installed_sp) == TYPE_DICTIONARY and not installed_sp.is_empty()) or (equipped != null)

		var slot_check := {"ok": true, "msg": ""}
		if NetworkManager:
			slot_check = NetworkManager.check_sphere_slot_requirements(i)
		var slot_locked: bool = not slot_check.get("ok", true)
		var slot_req_msg: String = str(slot_check.get("msg", ""))

		var sphere_col = _color_to_rgb(sphere_key) if has_sphere else Color(0.55, 0.6, 0.7, 0.5)
		var is_selected = (sel_slot == i)

		var card = PanelContainer.new()
		card.custom_minimum_size = Vector2(0, 148)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var card_sb = StyleBoxFlat.new()
		card_sb.bg_color = Color(0.03, 0.05, 0.09, 0.85)
		card_sb.border_width_left = 2; card_sb.border_width_right = 2
		card_sb.border_width_top = 2; card_sb.border_width_bottom = 2
		card_sb.border_color = Color.CYAN if is_selected else (sphere_col if has_sphere else Color(1, 1, 1, 0.16))
		card_sb.set_corner_radius_all(8)
		card_sb.set_content_margin_all(5)
		card.add_theme_stylebox_override("panel", card_sb)
		if slot_locked:
			card.modulate.a = 0.48
		row.add_child(card)

		var col_v = VBoxContainer.new()
		col_v.add_theme_constant_override("separation", 4)
		card.add_child(col_v)

		# Cabecera del Slot
		var hdr_h = HBoxContainer.new()
		col_v.add_child(hdr_h)
		var title_lbl = Label.new()
		title_lbl.text = "SLOT " + str(i + 1)
		title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		title_lbl.modulate = Color.CYAN if is_selected else sphere_col
		title_lbl.add_theme_font_size_override("font_size", 10)
		hdr_h.add_child(title_lbl)

		if has_sphere and not slot_locked:
			var type_tag = Label.new()
			type_tag.text = _type_label_for_sphere(sphere_key)
			type_tag.modulate = sphere_col
			type_tag.add_theme_font_size_override("font_size", 8)
			hdr_h.add_child(type_tag)

		if slot_locked:
			var lock_v = VBoxContainer.new()
			lock_v.size_flags_vertical = Control.SIZE_EXPAND_FILL
			lock_v.alignment = BoxContainer.ALIGNMENT_CENTER
			col_v.add_child(lock_v)
			var lk = Label.new()
			lk.text = "BLOQUEADO\n" + slot_req_msg
			lk.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			lk.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			lk.modulate = Color(1, 0.4, 0.4)
			lk.add_theme_font_size_override("font_size", 9)
			lock_v.add_child(lk)
			continue

		# --- ZONA ESFERA (Compacta, 1-click cambiar o retirar) ---
		var sp_box = PanelContainer.new()
		sp_box.custom_minimum_size = Vector2(0, 48)
		sp_box.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if not is_comb else Control.CURSOR_ARROW
		var sp_sb = StyleBoxFlat.new()
		sp_sb.bg_color = Color(0.06, 0.09, 0.14, 0.85)
		sp_sb.border_width_left = 2
		sp_sb.border_color = sphere_col
		sp_sb.set_corner_radius_all(5)
		sp_sb.set_content_margin_all(4)
		sp_box.add_theme_stylebox_override("panel", sp_sb)
		col_v.add_child(sp_box)

		var sp_h = HBoxContainer.new()
		sp_h.add_theme_constant_override("separation", 5)
		sp_box.add_child(sp_h)

		if has_sphere:
			var sp_icon_path = _sphere_icon_path(sphere_key)
			var cached_tex = InventoryCache.get_texture(sp_icon_path) if sp_icon_path != "" else null
			if cached_tex:
				var sp_tex = TextureRect.new()
				sp_tex.texture = cached_tex
				sp_tex.custom_minimum_size = Vector2(28, 28)
				sp_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				sp_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				sp_tex.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
				sp_tex.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				sp_tex.modulate = sphere_col
				sp_h.add_child(sp_tex)

			var sp_txt_v = VBoxContainer.new()
			sp_txt_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			sp_txt_v.alignment = BoxContainer.ALIGNMENT_CENTER
			sp_h.add_child(sp_txt_v)

			var sp_name = Label.new()
			var cn = _sphere_color_name(sphere_key)
			sp_name.text = ("ESFERA " + cn).to_upper() if cn != "" else "ESFERA"
			sp_name.modulate = sphere_col
			sp_name.clip_text = true
			sp_name.add_theme_font_size_override("font_size", 9)
			sp_txt_v.add_child(sp_name)

			var bonus_txt = _get_sphere_bonus_text(sphere_key, installed_sp)
			if bonus_txt != "":
				var b_lbl = Label.new()
				b_lbl.text = bonus_txt
				b_lbl.clip_text = true
				b_lbl.modulate = Color(0.85, 0.95, 0.85, 0.85)
				b_lbl.add_theme_font_size_override("font_size", 8)
				sp_txt_v.add_child(b_lbl)

			var sp_btns = VBoxContainer.new()
			sp_btns.add_theme_constant_override("separation", 2)
			sp_h.add_child(sp_btns)

			var slot_idx = i
			var b_swap = Button.new()
			b_swap.text = "⇄"
			b_swap.tooltip_text = "Cambiar esfera"
			b_swap.custom_minimum_size = Vector2(20, 18)
			b_swap.add_theme_font_size_override("font_size", 9)
			b_swap.disabled = is_comb
			b_swap.pressed.connect(func(): _show_quick_sphere_picker(slot_idx))
			sp_btns.add_child(b_swap)

			if installed_sp != null and typeof(installed_sp) == TYPE_DICTIONARY and not installed_sp.is_empty():
				var b_rem = Button.new()
				b_rem.text = "✕"
				b_rem.tooltip_text = "Retirar esfera a bodega"
				b_rem.custom_minimum_size = Vector2(20, 18)
				b_rem.modulate = Color(1, 0.55, 0.35)
				b_rem.add_theme_font_size_override("font_size", 8)
				b_rem.disabled = is_comb
				b_rem.pressed.connect(func(): _remove_sphere_direct(slot_idx))
				sp_btns.add_child(b_rem)
		else:
			var slot_idx_e = i
			var b_add_sp = Button.new()
			b_add_sp.text = "+ INSTALAR ESFERA"
			b_add_sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b_add_sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
			b_add_sp.modulate = Color(0.65, 1.0, 0.75)
			b_add_sp.add_theme_font_size_override("font_size", 9)
			b_add_sp.disabled = is_comb
			b_add_sp.pressed.connect(func():
				if inv_main.get("pending_sphere_item") != null:
					_install_sphere_direct(slot_idx_e, inv_main.pending_sphere_item)
				else:
					_show_quick_sphere_picker(slot_idx_e)
			)
			sp_h.add_child(b_add_sp)

		# Click directo sobre el recuadro de esfera cuando viene una pendiente desde Hangar
		var slot_idx_click = i
		sp_box.gui_input.connect(func(ev):
			if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT and not is_comb:
				if inv_main.get("pending_sphere_item") != null:
					_install_sphere_direct(slot_idx_click, inv_main.pending_sphere_item)
				else:
					_show_quick_sphere_picker(slot_idx_click)
		)

		# --- ZONA HABILIDAD (Compacta, 1-click seleccionar para Biblioteca o desequipar) ---
		var sk_box = PanelContainer.new()
		sk_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
		var sk_sb = StyleBoxFlat.new()
		sk_sb.bg_color = Color(0.02, 0.04, 0.07, 0.85)
		sk_sb.border_width_left = 2
		sk_sb.border_color = Color.CYAN if is_selected else (sphere_col if equipped else Color(1, 1, 1, 0.15))
		sk_sb.set_corner_radius_all(5)
		sk_sb.set_content_margin_all(4)
		sk_box.add_theme_stylebox_override("panel", sk_sb)
		col_v.add_child(sk_box)

		var sk_h = HBoxContainer.new()
		sk_h.add_theme_constant_override("separation", 5)
		sk_box.add_child(sk_h)

		if equipped:
			var s_name = str(equipped.get("skill_name", "SKILL")) if typeof(equipped) == TYPE_DICTIONARY else str(equipped.skill_name)
			var disp_name = _get_skill_display_name(s_name)
			var tex = _load_skill_icon_texture(s_name)
			if tex:
				var ic = TextureRect.new()
				ic.texture = tex
				ic.custom_minimum_size = Vector2(38, 38)
				ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
				ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				sk_h.add_child(ic)

			var sk_v = VBoxContainer.new()
			sk_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			sk_v.alignment = BoxContainer.ALIGNMENT_CENTER
			sk_h.add_child(sk_v)

			var sk_lbl = Label.new()
			sk_lbl.text = disp_name.to_upper()
			sk_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			sk_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			sk_lbl.add_theme_font_size_override("font_size", 9)
			sk_v.add_child(sk_lbl)

			var sk_btns = VBoxContainer.new()
			sk_btns.add_theme_constant_override("separation", 2)
			sk_h.add_child(sk_btns)

			var slot_sk_idx = i
			var b_chg = Button.new()
			b_chg.text = "⇄"
			b_chg.tooltip_text = "Elegir otra habilidad abajo"
			b_chg.custom_minimum_size = Vector2(20, 18)
			b_chg.add_theme_font_size_override("font_size", 9)
			b_chg.disabled = is_comb
			b_chg.pressed.connect(func(): _select_slot_for_skill(slot_sk_idx, sphere_key))
			sk_btns.add_child(b_chg)

			var b_un = Button.new()
			b_un.text = "✕"
			b_un.tooltip_text = "Desequipar habilidad"
			b_un.custom_minimum_size = Vector2(20, 18)
			b_un.modulate = Color(1, 0.45, 0.45)
			b_un.add_theme_font_size_override("font_size", 8)
			b_un.disabled = is_comb
			b_un.pressed.connect(func():
				NetworkManager.send_event("unequipSphere", {"sphereId": slot_sk_idx})
				if is_instance_valid(sm): sm.equip_item(slot_sk_idx, null)
				update_ui()
			)
			sk_btns.add_child(b_un)
		else:
			var slot_sk_empty = i
			var b_pick_sk = Button.new()
			b_pick_sk.text = ("+ ELEGIR SKILL" if has_sphere else "EQUIPAR SKILL")
			b_pick_sk.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b_pick_sk.size_flags_vertical = Control.SIZE_EXPAND_FILL
			b_pick_sk.modulate = Color(0.6, 0.9, 1.0) if has_sphere else Color(1, 1, 1, 0.45)
			b_pick_sk.add_theme_font_size_override("font_size", 9)
			b_pick_sk.disabled = is_comb
			b_pick_sk.pressed.connect(func(): _select_slot_for_skill(slot_sk_empty, sphere_key))
			sk_h.add_child(b_pick_sk)

	# 5ta Tarjeta: DEFINITIVA (Slot 3)
	_render_ultimate_card_compact(row, player_node, is_comb)

func _select_slot_for_skill(slot_idx: int, sphere_key: String):
	inv_main.set_meta("selecting_ultimate", false)
	if int(inv_main.get("selected_sphere_slot")) == slot_idx:
		inv_main.selected_sphere_slot = -1
		inv_main.selected_sphere_type_filter = "ANY"
	else:
		inv_main.selected_sphere_slot = slot_idx
		if sphere_key != "":
			inv_main.selected_sphere_type_filter = _type_label_for_sphere(sphere_key)
		else:
			inv_main.selected_sphere_type_filter = "ANY"
	update_ui()

func _render_ultimate_card_compact(row: HBoxContainer, player_node, is_comb: bool):
	var ult_key: String = str(player_node.get("equipped_ultimate")) if is_instance_valid(player_node) and player_node.get("equipped_ultimate") != null else ""
	var passive_on: bool = bool(player_node.get("ultimate_passive_active")) if is_instance_valid(player_node) and player_node.get("ultimate_passive_active") != null else false
	var skills_data = NetworkManager.server_config.get("skillsData", {}) if NetworkManager and NetworkManager.server_config else {}
	var ult_cfg = skills_data.get(ult_key, {}) if ult_key != "" else {}

	var ult_type_str: String = str(ult_cfg.get("type", "Ataque")) if typeof(ult_cfg) == TYPE_DICTIONARY else "Ataque"
	var ult_color: Color = _get_color_from_skill_type(ult_type_str) if ult_key != "" else Color(0.95, 0.8, 0.3, 0.5)
	var selecting_ult: bool = bool(inv_main.get_meta("selecting_ultimate", false))

	var card = PanelContainer.new()
	card.custom_minimum_size = Vector2(0, 148)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sb = StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.04, 0.08, 0.85)
	sb.border_width_left = 2; sb.border_width_right = 2
	sb.border_width_top = 2; sb.border_width_bottom = 2
	sb.border_color = Color(1.0, 0.85, 0.3) if selecting_ult else ult_color
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(5)
	card.add_theme_stylebox_override("panel", sb)
	row.add_child(card)

	var v = VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	card.add_child(v)

	var hdr = Label.new()
	hdr.text = "DEFINITIVA"
	hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hdr.modulate = Color(1.0, 0.85, 0.3)
	hdr.add_theme_font_size_override("font_size", 10)
	v.add_child(hdr)

	var pas_lbl = Label.new()
	pas_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pas_lbl.add_theme_font_size_override("font_size", 8)
	if ult_key == "":
		pas_lbl.text = "SIN ESFERA"
		pas_lbl.modulate = Color(1, 1, 1, 0.4)
	elif passive_on:
		pas_lbl.text = "★ PASIVA ACTIVA"
		pas_lbl.modulate = StatColors.POSITIVE
	else:
		pas_lbl.text = "PASIVA INACTIVA"
		pas_lbl.modulate = Color(0.55, 0.59, 0.65, 0.72)
	v.add_child(pas_lbl)

	var center_box = VBoxContainer.new()
	center_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	center_box.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(center_box)

	var icon_path = str(ult_cfg.get("icon", "")) if typeof(ult_cfg) == TYPE_DICTIONARY else ""
	var ult_cached_tex = InventoryCache.get_texture(icon_path) if (ult_key != "" and icon_path != "") else null
	if ult_cached_tex:
		var ult_tex = TextureRect.new()
		ult_tex.texture = ult_cached_tex
		ult_tex.custom_minimum_size = Vector2(44, 44)
		ult_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ult_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ult_tex.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		ult_tex.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		center_box.add_child(ult_tex)
	elif ult_key != "":
		var ico = Label.new()
		ico.text = str(ult_cfg.get("emojiIcon", "👑"))
		ico.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		ico.add_theme_font_size_override("font_size", 32)
		ico.modulate = ult_color
		center_box.add_child(ico)

	var ult_lbl = Label.new()
	ult_lbl.text = str(ult_cfg.get("name", ult_key)).to_upper() if ult_key != "" else "SIN DEFINITIVA"
	ult_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ult_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ult_lbl.add_theme_font_size_override("font_size", 9)
	ult_lbl.modulate = Color.WHITE if ult_key != "" else Color(1, 1, 1, 0.35)
	center_box.add_child(ult_lbl)

	var btn_h = HBoxContainer.new()
	btn_h.add_theme_constant_override("separation", 4)
	v.add_child(btn_h)

	var b_sel = Button.new()
	b_sel.text = "CAMBIAR" if ult_key != "" else "+ ELEGIR"
	b_sel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_sel.add_theme_font_size_override("font_size", 9)
	b_sel.disabled = is_comb
	b_sel.pressed.connect(func():
		inv_main.selected_sphere_slot = -1
		inv_main.set_meta("selecting_ultimate", not selecting_ult)
		inv_main.selected_sphere_type_filter = "ANY"
		update_ui()
	)
	btn_h.add_child(b_sel)

	if ult_key != "":
		var b_un = Button.new()
		b_un.text = "✕"
		b_un.custom_minimum_size = Vector2(24, 0)
		b_un.modulate = Color(1, 0.45, 0.45)
		b_un.add_theme_font_size_override("font_size", 9)
		b_un.disabled = is_comb
		b_un.pressed.connect(func():
			if is_instance_valid(player_node):
				player_node.equip_ultimate("")
		)
		btn_h.add_child(b_un)

func _render_owned_spheres_bar(parent: VBoxContainer, sm, is_comb: bool):
	var bar_panel = PanelContainer.new()
	var sb = StyleBoxFlat.new()
	sb.bg_color = Color(0.03, 0.05, 0.09, 0.7)
	sb.border_width_top = 1; sb.border_width_bottom = 1
	sb.border_color = Color(0.25, 0.45, 0.65, 0.4)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(5)
	bar_panel.add_theme_stylebox_override("panel", sb)
	parent.add_child(bar_panel)

	var h = HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 12)
	bar_panel.add_child(h)

	var lbl = Label.new()
	lbl.text = "EN BODEGA:"
	lbl.modulate = Color(0.75, 0.85, 0.95, 0.85)
	lbl.add_theme_font_size_override("font_size", 10)
	h.add_child(lbl)

	var owned_counts = _count_owned_by_color()
	var sel_slot = int(inv_main.get("selected_sphere_slot")) if inv_main.get("selected_sphere_slot") != null else -1

	for key in ["roja", "azul", "verde", "amarilla"]:
		var cnt: int = int(owned_counts.get(key, 0))
		var col = _color_to_rgb(key)

		var btn = Button.new()
		btn.custom_minimum_size = Vector2(0, 26)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.disabled = (cnt <= 0) or is_comb
		btn.modulate = col if cnt > 0 else Color(col.r * 0.7, col.g * 0.7, col.b * 0.7, 0.7)
		var bonus_s = _get_sphere_bonus_text(key)
		btn.text = "%s (%d)" % [_sphere_color_name(key).to_upper(), cnt]
		if cnt > 0:
			btn.tooltip_text = ("Click para instalar en Slot %d" % (sel_slot + 1)) if sel_slot >= 0 else ("Click para instalar en un slot" + (("\n" + bonus_s) if bonus_s != "" else ""))
		else:
			btn.tooltip_text = "No tienes en bodega. Fabrícala en la pestaña Crafteo."
		btn.add_theme_font_size_override("font_size", 10)

		var ic_path = _sphere_icon_path(key)
		var tex = InventoryCache.get_texture(ic_path) if ic_path != "" else null
		if tex:
			btn.icon = tex
			btn.expand_icon = true

		var c_key = key
		btn.pressed.connect(func():
			var item = _find_owned_sphere_by_color(c_key)
			if item == null: return
			if sel_slot >= 0 and sel_slot < sm.spheres_data.size():
				_install_sphere_direct(sel_slot, item)
			else:
				_show_slot_picker("INSTALAR ESFERA", item, true, func(chosen_slot):
					_install_sphere_direct(chosen_slot, item)
				)
		)
		h.add_child(btn)

func _show_quick_sphere_picker(slot_id: int):
	var sm = inv_main.spheres_manager if inv_main else null
	if not is_instance_valid(sm): return

	var owned_counts = _count_owned_by_color()
	var total_owned = 0
	for k in owned_counts: total_owned += int(owned_counts[k])

	var canvas_layer = CanvasLayer.new()
	canvas_layer.name = "QuickSpherePicker"
	canvas_layer.layer = 125
	get_tree().root.add_child(canvas_layer)

	var overlay = Control.new()
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	canvas_layer.add_child(overlay)
	overlay.gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.pressed:
			canvas_layer.queue_free()
	)

	var p = PanelContainer.new()
	p.custom_minimum_size = Vector2(520, 210)
	overlay.add_child(p)
	p.anchor_left = 0.5; p.anchor_right = 0.5
	p.anchor_top = 0.5; p.anchor_bottom = 0.5
	p.grow_horizontal = Control.GROW_DIRECTION_BOTH
	p.grow_vertical = Control.GROW_DIRECTION_BOTH
	p.offset_left = -260; p.offset_right = 260
	p.offset_top = -105; p.offset_bottom = 105

	var sb = StyleBoxFlat.new()
	sb.bg_color = Color(0.02, 0.04, 0.08, 0.97)
	sb.border_width_left = 2; sb.border_width_right = 2
	sb.border_width_top = 3; sb.border_width_bottom = 2
	sb.border_color = Color.CYAN
	sb.set_corner_radius_all(10)
	sb.set_content_margin_all(12)
	p.add_theme_stylebox_override("panel", sb)

	var v = VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	p.add_child(v)

	var title_lbl = Label.new()
	title_lbl.text = "INSTALAR ESFERA EN SLOT " + str(slot_id + 1)
	title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_lbl.modulate = Color.CYAN
	title_lbl.add_theme_font_size_override("font_size", 13)
	v.add_child(title_lbl)

	if total_owned == 0:
		var empty_lbl = Label.new()
		empty_lbl.text = "No tienes esferas disponibles en tu bodega.\nFabrícalas en la pestaña CRAFTEO."
		empty_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty_lbl.modulate = Color(0.85, 0.85, 0.9, 0.8)
		empty_lbl.add_theme_font_size_override("font_size", 11)
		v.add_child(empty_lbl)
	else:
		var h = HBoxContainer.new()
		h.alignment = BoxContainer.ALIGNMENT_CENTER
		h.add_theme_constant_override("separation", 10)
		v.add_child(h)

		for key in ["roja", "azul", "verde", "amarilla"]:
			var cnt = int(owned_counts.get(key, 0))
			var col = _color_to_rgb(key)
			var btn = Button.new()
			btn.custom_minimum_size = Vector2(114, 96)
			btn.disabled = (cnt <= 0)
			btn.modulate = col if cnt > 0 else Color(0.5, 0.5, 0.5, 0.35)

			var bv = VBoxContainer.new()
			bv.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			bv.alignment = BoxContainer.ALIGNMENT_CENTER
			bv.mouse_filter = Control.MOUSE_FILTER_IGNORE
			btn.add_child(bv)

			var ic_path = _sphere_icon_path(key)
			var tex = InventoryCache.get_texture(ic_path) if ic_path != "" else null
			if tex:
				var sp_tex_rect = TextureRect.new()
				sp_tex_rect.texture = tex
				sp_tex_rect.custom_minimum_size = Vector2(36, 36)
				sp_tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				sp_tex_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				sp_tex_rect.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
				sp_tex_rect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				sp_tex_rect.modulate = col
				bv.add_child(sp_tex_rect)

			var nl = Label.new()
			nl.text = "%s (x%d)" % [_sphere_color_name(key).to_upper(), cnt]
			nl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			nl.add_theme_font_size_override("font_size", 10)
			bv.add_child(nl)

			var tl = Label.new()
			tl.text = _type_label_for_sphere(key)
			tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			tl.add_theme_font_size_override("font_size", 8)
			bv.add_child(tl)

			var bl = Label.new()
			bl.text = _get_sphere_bonus_text(key)
			bl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			bl.add_theme_font_size_override("font_size", 8)
			bv.add_child(bl)

			var c_key = key
			btn.pressed.connect(func():
				canvas_layer.queue_free()
				var item = _find_owned_sphere_by_color(c_key)
				if item != null:
					_install_sphere_direct(slot_id, item)
			)
			h.add_child(btn)

	var close_b = Button.new()
	close_b.text = "CERRAR"
	close_b.custom_minimum_size = Vector2(110, 28)
	close_b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	close_b.pressed.connect(func(): canvas_layer.queue_free())
	v.add_child(close_b)

func _show_slot_picker(title: String, item_or_skill, is_sphere: bool, on_slot_chosen: Callable):
	var sm = inv_main.spheres_manager if inv_main else null
	if not is_instance_valid(sm): return

	var canvas_layer = CanvasLayer.new()
	canvas_layer.name = "SlotPickerCanvas"
	canvas_layer.layer = 125
	get_tree().root.add_child(canvas_layer)

	var overlay = Control.new()
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	canvas_layer.add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.pressed:
			canvas_layer.queue_free()
	)

	var p = PanelContainer.new()
	p.custom_minimum_size = Vector2(520, 230)
	overlay.add_child(p)

	p.anchor_left = 0.5; p.anchor_right = 0.5
	p.anchor_top = 0.5; p.anchor_bottom = 0.5
	p.grow_horizontal = Control.GROW_DIRECTION_BOTH
	p.grow_vertical = Control.GROW_DIRECTION_BOTH
	p.offset_left = -260; p.offset_right = 260
	p.offset_top = -115; p.offset_bottom = 115

	var sb = StyleBoxFlat.new()
	sb.bg_color = Color(0.02, 0.04, 0.08, 0.97)
	sb.border_width_left = 2; sb.border_width_right = 2
	sb.border_width_top = 3; sb.border_width_bottom = 2
	sb.border_color = Color.CYAN
	sb.set_corner_radius_all(10)
	sb.set_content_margin_all(12)
	p.add_theme_stylebox_override("panel", sb)

	var v = VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	p.add_child(v)

	var target_name = ""
	if typeof(item_or_skill) == TYPE_DICTIONARY:
		if item_or_skill.has("skill_name") and str(item_or_skill.get("skill_name", "")) != "":
			target_name = _get_skill_display_name(str(item_or_skill.get("skill_name", "")))
		else:
			target_name = str(item_or_skill.get("name", ""))
	elif "skill_name" in item_or_skill:
		target_name = _get_skill_display_name(str(item_or_skill.skill_name))

	var title_lbl = Label.new()
	title_lbl.text = title + ": " + target_name.to_upper()
	title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_lbl.modulate = Color.CYAN
	title_lbl.add_theme_font_size_override("font_size", 13)
	v.add_child(title_lbl)

	var slots_h = HBoxContainer.new()
	slots_h.alignment = BoxContainer.ALIGNMENT_CENTER
	slots_h.add_theme_constant_override("separation", 12)
	v.add_child(slots_h)

	for i in range(min(sm.spheres_data.size(), 4)):
		var s_data = sm.spheres_data[i]
		var sc = {"ok": true, "msg": ""}
		if NetworkManager:
			sc = NetworkManager.check_sphere_slot_requirements(i)
		var slot_locked = not sc.get("ok", true)

		var slot_btn = Button.new()
		slot_btn.custom_minimum_size = Vector2(110, 100)
		slot_btn.disabled = slot_locked
		slot_btn.size_flags_vertical = Control.SIZE_EXPAND_FILL

		var btn_v = VBoxContainer.new()
		btn_v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		btn_v.alignment = BoxContainer.ALIGNMENT_CENTER
		btn_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot_btn.add_child(btn_v)

		var s_name_lbl = Label.new()
		s_name_lbl.text = "SLOT " + str(i + 1)
		s_name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		s_name_lbl.add_theme_font_size_override("font_size", 11)
		s_name_lbl.modulate = Color.WHITE if not slot_locked else Color(0.6, 0.6, 0.6)
		btn_v.add_child(s_name_lbl)

		if slot_locked:
			var lk = Label.new()
			lk.text = "[BLOQUEADO]\n" + str(sc.get("msg", ""))
			lk.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			lk.add_theme_font_size_override("font_size", 8)
			lk.modulate = Color(1, 0.4, 0.4)
			lk.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			btn_v.add_child(lk)
		else:
			var cur_sp = s_data.get("sphere")
			var cur_sk = s_data.get("equipped")

			var sp_txt = "Sin Esfera"
			var sp_col = Color(1, 1, 1, 0.4)
			if cur_sp and typeof(cur_sp) == TYPE_DICTIONARY:
				var sp_c = _sphere_color_of_item(cur_sp)
				sp_txt = str(cur_sp.get("name", "Esfera"))
				sp_col = _color_to_rgb(sp_c)

			var sk_txt = "Sin Skill"
			var sk_col = Color(1, 1, 1, 0.4)
			if cur_sk:
				var raw_sk_name := ""
				if typeof(cur_sk) == TYPE_DICTIONARY:
					raw_sk_name = str(cur_sk.get("skill_name", "Skill"))
				elif "skill_name" in cur_sk:
					raw_sk_name = str(cur_sk.skill_name)
				sk_txt = _get_skill_display_name(raw_sk_name) if raw_sk_name != "" and raw_sk_name != "Skill" else "Skill"
				sk_col = Color(0.6, 1, 0.8)

			var sp_lbl = Label.new()
			sp_lbl.text = ("⇄ " if (is_sphere and cur_sp) else "") + sp_txt
			sp_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			sp_lbl.add_theme_font_size_override("font_size", 9)
			sp_lbl.modulate = sp_col
			sp_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			btn_v.add_child(sp_lbl)

			var sk_lbl = Label.new()
			sk_lbl.text = ("⇄ " if (not is_sphere and cur_sk) else "") + sk_txt
			sk_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			sk_lbl.add_theme_font_size_override("font_size", 8)
			sk_lbl.modulate = sk_col
			sk_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			btn_v.add_child(sk_lbl)

		var target_idx = i
		slot_btn.pressed.connect(func():
			canvas_layer.queue_free()
			on_slot_chosen.call(target_idx)
		)
		slots_h.add_child(slot_btn)

	var close_b = Button.new()
	close_b.text = "CANCELAR"
	close_b.custom_minimum_size = Vector2(110, 28)
	close_b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	close_b.pressed.connect(func(): canvas_layer.queue_free())
	v.add_child(close_b)

# ============================================================
# BIBLIOTECA INLINE (MISMA PANTALLA)
# ============================================================

func _render_skills_library_inline(parent: VBoxContainer, sm, player_node, is_comb: bool):
	var selecting_slot: bool = (inv_main.get("selected_sphere_slot") != null and int(inv_main.selected_sphere_slot) >= 0)
	var selecting_ult: bool = bool(inv_main.get_meta("selecting_ultimate", false)) and not selecting_slot

	var filter_h = HBoxContainer.new()
	filter_h.alignment = BoxContainer.ALIGNMENT_CENTER
	filter_h.add_theme_constant_override("separation", 8)
	parent.add_child(filter_h)

	if selecting_slot:
		var slot_num = int(inv_main.selected_sphere_slot) + 1
		var target_badge = Label.new()
		target_badge.text = "[DESTINO: SLOT %d]" % slot_num
		target_badge.modulate = Color.CYAN
		target_badge.add_theme_font_size_override("font_size", 10)
		filter_h.add_child(target_badge)

		var b_clear = Button.new()
		b_clear.text = "✕"
		b_clear.tooltip_text = "Quitar selección de slot"
		b_clear.add_theme_font_size_override("font_size", 9)
		b_clear.pressed.connect(func(): inv_main.selected_sphere_slot = -1; inv_main.selected_sphere_type_filter = "ANY"; update_ui())
		filter_h.add_child(b_clear)
	elif selecting_ult:
		var u_badge = Label.new()
		u_badge.text = "[ELIGIENDO DEFINITIVA]"
		u_badge.modulate = Color(1.0, 0.85, 0.3)
		u_badge.add_theme_font_size_override("font_size", 10)
		filter_h.add_child(u_badge)

		var b_clear_u = Button.new()
		b_clear_u.text = "VER TODAS"
		b_clear_u.add_theme_font_size_override("font_size", 9)
		b_clear_u.pressed.connect(func(): inv_main.set_meta("selecting_ultimate", false); update_ui())
		filter_h.add_child(b_clear_u)

	var filters = ["ANY", "ATAQUE", "DEFENSA", "CURACIÓN", "UTILIDAD"]
	if not (inv_main.selected_sphere_type_filter in filters):
		inv_main.selected_sphere_type_filter = "ANY"

	for f in filters:
		var fb = Button.new()
		fb.text = ("TODAS" if f == "ANY" else f)
		fb.flat = (inv_main.selected_sphere_type_filter != f)
		fb.add_theme_font_size_override("font_size", 10)
		if f == "ATAQUE": fb.modulate = Color.RED
		elif f == "DEFENSA": fb.modulate = Color.AQUA
		elif f == "CURACIÓN": fb.modulate = Color.GREEN
		elif f == "UTILIDAD": fb.modulate = Color.YELLOW
		var f_val = f
		fb.pressed.connect(func(): inv_main.selected_sphere_type_filter = f_val; update_ui())
		filter_h.add_child(fb)

	var scroll = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size = Vector2(0, 0)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_ALWAYS
	parent.add_child(scroll)

	var grid = GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 8)
	scroll.add_child(grid)

	_preload_resources_once()

	var all_skills = []
	var server_skills = {}
	if NetworkManager and NetworkManager.server_config:
		server_skills = NetworkManager.server_config.get("skillsData", {})

	for skill_info in _preloaded_skills:
		var s_inst = skill_info["instance"]
		var s_name = skill_info["name"]
		var s_type = skill_info["default_type"]
		if server_skills.has(s_name):
			s_type = server_skills[s_name].get("type", s_type)
		all_skills.append({
			"instance": s_inst,
			"color": _get_color_from_skill_type(s_type),
			"icon": skill_info["icon_text"],
			"tex_icon": skill_info["tex_icon"],
			"type": s_type.to_upper()
		})

	var currently_equipped = []
	for s in sm.spheres_data:
		var eq = s.get("equipped")
		if eq: currently_equipped.append(eq.get("skill_name") if typeof(eq) == TYPE_DICTIONARY else eq.skill_name)

	var branch_rank = func(t_str: String) -> int:
		var u = t_str.to_upper().strip_edges().replace("Ó", "O")
		if u == "ATAQUE": return 0
		if u == "DEFENSA": return 1
		if u == "CURACION": return 2
		return 3

	var library_entries: Array = []
	if not selecting_ult:
		for s_info in all_skills:
			if not _skill_type_matches_filter(s_info["type"], inv_main.selected_sphere_type_filter):
				continue
			var s_inst = s_info["instance"]
			var disp = _get_skill_display_name(s_inst.skill_name)
			library_entries.append({
				"is_ult": 0,
				"branch": branch_rank.call(s_info["type"]),
				"sort_name": disp.to_upper(),
				"s_info": s_info
			})

	if not selecting_slot:
		for u_key in server_skills.keys():
			var u_cfg = server_skills[u_key]
			if typeof(u_cfg) != TYPE_DICTIONARY or not bool(u_cfg.get("isUltimate", false)):
				continue
			var u_type = str(u_cfg.get("type", "ATAQUE")).to_upper()
			if not _skill_type_matches_filter(u_type, inv_main.selected_sphere_type_filter):
				continue
			library_entries.append({
				"is_ult": 1,
				"branch": branch_rank.call(u_type),
				"sort_name": str(u_cfg.get("name", u_key)).to_upper(),
				"u_key": u_key,
				"u_cfg": u_cfg
			})

	library_entries.sort_custom(func(a, b):
		if a["branch"] != b["branch"]:
			return a["branch"] < b["branch"]
		if a["is_ult"] != b["is_ult"]:
			return a["is_ult"] < b["is_ult"]
		return a["sort_name"] < b["sort_name"]
	)

	for entry in library_entries:
		if entry["is_ult"] == 0:
			var s_info = entry["s_info"]
			var s_inst = s_info["instance"]
			_create_skill_card_compact(s_inst, s_info["color"], s_info["icon"], s_info.get("tex_icon"), grid, is_equipped_check_if_already_exists(s_inst.skill_name, currently_equipped), is_comb)
		else:
			_create_ultimate_card_compact(entry["u_key"], entry["u_cfg"], grid, player_node, is_comb)

func _create_skill_card_compact(skill, color: Color, icon_text: String, tex_icon: Texture2D, parent, is_equipped: bool, is_comb: bool):
	var skill_card = PanelContainer.new()
	skill_card.custom_minimum_size = Vector2(0, 74)
	skill_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(skill_card)

	var sb = StyleBoxFlat.new()
	sb.bg_color = Color(0.01, 0.02, 0.05, 0.78)
	sb.border_width_left = 4
	sb.border_color = color
	sb.corner_radius_top_right = 6; sb.corner_radius_bottom_right = 6
	sb.set_content_margin_all(6)
	skill_card.add_theme_stylebox_override("panel", sb)

	var hb = HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	skill_card.add_child(hb)

	var icon_box = CenterContainer.new()
	icon_box.custom_minimum_size = Vector2(52, 52)
	hb.add_child(icon_box)

	if tex_icon:
		var icon_rect = TextureRect.new()
		icon_rect.texture = tex_icon
		icon_rect.custom_minimum_size = Vector2(52, 52)
		icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon_rect.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		icon_rect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		icon_box.add_child(icon_rect)
	else:
		var ico = Label.new()
		ico.text = icon_text
		ico.add_theme_font_size_override("font_size", 40)
		ico.modulate = color
		icon_box.add_child(ico)

	var s_name = skill.skill_name
	var display_name = _get_skill_display_name(s_name)
	var description_text = skill.description
	if NetworkManager and NetworkManager.server_config:
		var server_skills = NetworkManager.server_config.get("skillsData", {})
		var lookup_name = _find_server_skill_key(s_name, server_skills)
		if lookup_name != "":
			description_text = server_skills[lookup_name].get("desc", description_text)

	var v_info = VBoxContainer.new()
	v_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v_info.alignment = BoxContainer.ALIGNMENT_CENTER
	v_info.add_theme_constant_override("separation", 2)
	hb.add_child(v_info)

	var req_sphere_color: String = _sphere_color_for_type(str(skill.type))
	var has_sphere_owned: bool = _player_owns_sphere_color(req_sphere_color)

	var title_h = HBoxContainer.new()
	title_h.add_theme_constant_override("separation", 8)
	v_info.add_child(title_h)

	var name_l = Label.new()
	name_l.text = display_name
	name_l.add_theme_font_size_override("font_size", 12)
	name_l.modulate = color
	title_h.add_child(name_l)

	var sp_tag = Label.new()
	sp_tag.text = "[Esfera %s]" % _sphere_color_name(req_sphere_color)
	sp_tag.add_theme_font_size_override("font_size", 9)
	sp_tag.modulate = _color_to_rgb(req_sphere_color) if has_sphere_owned else Color(1, 0.4, 0.4)
	title_h.add_child(sp_tag)

	var desc_l = StatColors.create_desc_label(description_text, 9, Color(0.82, 0.87, 0.94, 0.82))
	v_info.add_child(desc_l)

	var b_equip = Button.new()
	b_equip.text = "EQUIPADA" if is_equipped else "EQUIPAR"
	b_equip.disabled = is_equipped or is_comb
	b_equip.custom_minimum_size = Vector2(78, 30)
	b_equip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b_equip.add_theme_font_size_override("font_size", 10)
	hb.add_child(b_equip)

	var req_msg = ""
	var req_ok = true
	if NetworkManager and not is_equipped:
		var req_check = NetworkManager.check_equip_requirements("", skill.skill_name)
		req_ok = req_check.get("ok", true)
		req_msg = str(req_check.get("msg", ""))

	if not req_ok and not is_equipped:
		b_equip.disabled = true
		b_equip.modulate = StatColors.NEGATIVE
		var req_lbl = Label.new()
		req_lbl.text = "[BLOQUEADO] " + req_msg
		req_lbl.add_theme_font_size_override("font_size", 8)
		req_lbl.modulate = StatColors.NEGATIVE
		v_info.add_child(req_lbl)
		skill_card.modulate.a = 0.55

	if not has_sphere_owned and not is_equipped:
		b_equip.disabled = true
		b_equip.modulate = StatColors.NEGATIVE
		var req_mentions_sphere: bool = (not req_ok) and ("ESFERA" in req_msg.to_upper())
		if not req_mentions_sphere:
			var sp_req_lbl = Label.new()
			sp_req_lbl.text = "Falta Esfera %s (Fabrícala en Crafteo)" % _sphere_color_name(req_sphere_color)
			sp_req_lbl.add_theme_font_size_override("font_size", 8)
			sp_req_lbl.modulate = StatColors.NEGATIVE
			v_info.add_child(sp_req_lbl)
		skill_card.modulate.a = 0.55

	if is_equipped: skill_card.modulate.a = 0.5
	elif is_comb: skill_card.modulate.a = 0.6

	b_equip.pressed.connect(func():
		if inv_main.get("selected_sphere_slot") != null and int(inv_main.selected_sphere_slot) >= 0:
			_equip_skill_direct(int(inv_main.selected_sphere_slot), skill)
		else:
			_show_slot_picker("EQUIPAR HABILIDAD", skill, false, func(chosen_slot):
				_equip_skill_direct(chosen_slot, skill)
			)
	)

func _create_ultimate_card_compact(u_key: String, cfg: Dictionary, parent, player_node, is_comb: bool):
	var branch_type: String = str(cfg.get("type", "Ataque"))
	var branch_color: Color = _get_color_from_skill_type(branch_type)
	var card = PanelContainer.new()
	card.custom_minimum_size = Vector2(0, 74)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(card)

	var sb = StyleBoxFlat.new()
	sb.bg_color = Color(0.02, 0.02, 0.06, 0.82)
	sb.border_width_left = 4
	sb.border_color = branch_color
	sb.corner_radius_top_right = 6; sb.corner_radius_bottom_right = 6
	sb.set_content_margin_all(6)
	card.add_theme_stylebox_override("panel", sb)

	var hb = HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	card.add_child(hb)

	var icon_box = CenterContainer.new()
	icon_box.custom_minimum_size = Vector2(52, 52)
	hb.add_child(icon_box)

	var icon_path = str(cfg.get("icon", ""))
	var emoji_txt = str(cfg.get("emojiIcon", "👑"))
	if emoji_txt == "": emoji_txt = "👑"
	var u_tex = InventoryCache.get_texture(icon_path) if icon_path != "" else null
	if u_tex:
		var tex_rect = TextureRect.new()
		tex_rect.texture = u_tex
		tex_rect.custom_minimum_size = Vector2(52, 52)
		tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tex_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tex_rect.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		tex_rect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		icon_box.add_child(tex_rect)
	else:
		var ico = Label.new()
		ico.text = emoji_txt
		ico.add_theme_font_size_override("font_size", 40)
		ico.modulate = branch_color
		icon_box.add_child(ico)

	var v_info = VBoxContainer.new()
	v_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v_info.alignment = BoxContainer.ALIGNMENT_CENTER
	v_info.add_theme_constant_override("separation", 2)
	hb.add_child(v_info)

	var title_h = HBoxContainer.new()
	title_h.add_theme_constant_override("separation", 8)
	v_info.add_child(title_h)

	var name_l = Label.new()
	name_l.text = str(cfg.get("name", u_key))
	name_l.add_theme_font_size_override("font_size", 12)
	name_l.modulate = branch_color
	title_h.add_child(name_l)

	var badge_l = Label.new()
	badge_l.text = "★ DEFINITIVA"
	badge_l.add_theme_font_size_override("font_size", 9)
	badge_l.modulate = Color(1.0, 0.85, 0.3)
	title_h.add_child(badge_l)

	var desc_l = StatColors.create_desc_label(str(cfg.get("desc", "")), 9, Color(0.82, 0.87, 0.94, 0.82))
	v_info.add_child(desc_l)

	var current_ult: String = str(player_node.get("equipped_ultimate")) if is_instance_valid(player_node) and player_node.get("equipped_ultimate") != null else ""
	var is_equipped: bool = (current_ult == u_key)

	var b_equip = Button.new()
	b_equip.text = "EQUIPADA" if is_equipped else "EQUIPAR"
	b_equip.disabled = is_equipped or is_comb
	b_equip.custom_minimum_size = Vector2(78, 30)
	b_equip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b_equip.add_theme_font_size_override("font_size", 10)
	hb.add_child(b_equip)

	var act_ok: bool = true
	var act_msg: String = ""
	var reqs = cfg.get("requirements", [])
	if typeof(reqs) == TYPE_ARRAY and not reqs.is_empty() and NetworkManager and NetworkManager.has_method("check_requirements_local"):
		var r1 = NetworkManager.check_requirements_local(reqs)
		act_ok = bool(r1.get("ok", true))
		act_msg = str(r1.get("msg", ""))

	if not act_ok and not is_equipped:
		b_equip.disabled = true
		b_equip.modulate = Color(1, 0.4, 0.4)
		var req_lbl = Label.new()
		req_lbl.text = "[BLOQUEADO] " + act_msg
		req_lbl.add_theme_font_size_override("font_size", 8)
		req_lbl.modulate = Color(1, 0.35, 0.35)
		req_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v_info.add_child(req_lbl)
		card.modulate.a = 0.55

	var p_cfg = cfg.get("passive", {})
	var p_reqs = p_cfg.get("requirements", []) if typeof(p_cfg) == TYPE_DICTIONARY else []
	if typeof(p_reqs) == TYPE_ARRAY and not p_reqs.is_empty() and NetworkManager and NetworkManager.has_method("check_requirements_local"):
		var r2 = NetworkManager.check_requirements_local(p_reqs)
		var pas_ok = bool(r2.get("ok", false))
		var pas_msg = str(r2.get("msg", ""))
		var pas_lbl = Label.new()
		pas_lbl.add_theme_font_size_override("font_size", 8)
		pas_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		if pas_ok:
			pas_lbl.text = "★ Pasiva activa"
			pas_lbl.modulate = StatColors.POSITIVE
		else:
			pas_lbl.text = "[PASIVA INACTIVA] " + pas_msg
			pas_lbl.modulate = Color(0.55, 0.59, 0.65, 0.72)
		v_info.add_child(pas_lbl)

	if is_equipped: card.modulate.a = 0.5
	elif is_comb and act_ok: card.modulate.a = 0.6

	b_equip.pressed.connect(func():
		if not is_instance_valid(player_node): return
		if not act_ok:
			if NetworkManager:
				NetworkManager.game_notification.emit({"msg": "DEFINITIVA BLOQUEADA: " + act_msg, "type": "error"})
			return
		player_node.equip_ultimate(u_key)
		inv_main.set_meta("selecting_ultimate", false)
		update_ui()
	)

func _preload_resources_once():
	if not _has_preloaded:
		_preloaded_skills.clear()

		var skill_configs = [
			{"path": "res://scripts/resources/skills/Skill_TurboImpulse.gd", "icon": "⚡"},
			{"path": "res://scripts/resources/skills/Skill_HyperDash.gd", "icon": "💨"},
			{"path": "res://scripts/resources/skills/Skill_Invulnerability.gd", "icon": "🛡️"},
			{"path": "res://scripts/resources/skills/Skill_Blink.gd", "icon": "✨"},
			{"path": "res://scripts/resources/skills/Skill_Resurreccion.gd", "icon": "🕊️"},
			{"path": "res://scripts/resources/skills/Skill_Stealth.gd", "icon": "👻"},
			{"path": "res://scripts/resources/skills/Skill_ShieldCell.gd", "icon": "🛡️"},
			{"path": "res://scripts/resources/skills/Skill_FrostTrail.gd", "icon": "❄️"},
			{"path": "res://scripts/resources/skills/Skill_SmokeBomb.gd", "icon": "☁️"},
			{"path": "res://scripts/resources/skills/Skill_WindBarrier.gd", "icon": "🌀"},
			{"path": "res://scripts/resources/skills/Skill_Provocacion.gd", "icon": "😡"},
			{"path": "res://scripts/resources/skills/Skill_RepairKit.gd", "icon": "🔧"},
			{"path": "res://scripts/resources/skills/Skill_RegenPath.gd", "icon": "🧪"},
			{"path": "res://scripts/resources/skills/Skill_AlphaRegen.gd", "icon": "💚"},
			{"path": "res://scripts/resources/skills/Skill_VitalLink.gd", "icon": "🔗"},
			{"path": "res://scripts/resources/skills/Skill_HealBeacon.gd", "icon": "📡"},
			{"path": "res://scripts/resources/skills/Skill_Reflect.gd", "icon": "🛡️"},
			{"path": "res://scripts/resources/skills/Skill_FearSphere.gd", "icon": "💀"},
			{"path": "res://scripts/resources/skills/Skill_Hookshot.gd", "icon": "🪝"}
		]

		for cfg in skill_configs:
			if ResourceLoader.exists(cfg["path"]):
				var script = InventoryCache.get_cached_script(cfg["path"])
				if not script:
					script = load(cfg["path"])
				if script:
					var s_inst = script.new()
					var s_name = s_inst.skill_name
					var s_type = s_inst.get("type") if "type" in s_inst else "ATAQUE"
					_preloaded_skills.append({
						"instance": s_inst,
						"name": s_name,
						"icon_text": cfg["icon"],
						"tex_icon": null,
						"default_type": s_type
					})
		_has_preloaded = true

	_refresh_skill_icons_if_needed()

func _refresh_skill_icons_if_needed():
	if _icons_loaded_from_config:
		return
	var server_skills = {}
	if NetworkManager and NetworkManager.server_config:
		server_skills = NetworkManager.server_config.get("skillsData", {})
	if typeof(server_skills) != TYPE_DICTIONARY or server_skills.is_empty():
		return
	for skill_info in _preloaded_skills:
		skill_info["tex_icon"] = _load_skill_icon_texture(str(skill_info["name"]))
	_icons_loaded_from_config = true

func _find_server_skill_key(skill_name: String, server_skills: Dictionary) -> String:
	var clean_name = skill_name.to_upper().strip_edges()
	var clean_no_acc = clean_name.replace("Ó", "O").replace("É", "E").replace("Í", "I").replace("Á", "A").replace("Ú", "U").replace("Ü", "U")
	if "REFLECT" in clean_name:
		for key in server_skills.keys():
			if "REFLECT" in key.to_upper():
				return key
	if server_skills.has(clean_name): return clean_name
	if server_skills.has(clean_no_acc): return clean_no_acc
	for key in server_skills.keys():
		var k = str(key).to_upper().strip_edges().replace("Ó", "O").replace("É", "E").replace("Í", "I").replace("Á", "A").replace("Ú", "U").replace("Ü", "U")
		if k == clean_no_acc:
			return key
	return ""

func _get_skill_display_name(s_name: String) -> String:
	if NetworkManager and NetworkManager.server_config:
		var server_skills = NetworkManager.server_config.get("skillsData", {})
		var key = _find_server_skill_key(s_name, server_skills)
		if key != "":
			return str(server_skills[key].get("name", server_skills[key].get("label", s_name)))
	return s_name

func _load_skill_icon_texture(skill_name: String) -> Texture2D:
	var clean_name = skill_name.to_upper().strip_edges()
	if _texture_cache.has(clean_name):
		return _texture_cache[clean_name]

	var server_skills = {}
	if NetworkManager and NetworkManager.server_config:
		server_skills = NetworkManager.server_config.get("skillsData", {})

	# No cachear null si todavía no llegó skillsData desde el servidor
	if typeof(server_skills) != TYPE_DICTIONARY or server_skills.is_empty():
		return null

	var lookup_key = _find_server_skill_key(skill_name, server_skills)
	if lookup_key == "":
		_texture_cache[clean_name] = null
		return null

	var icon_path = server_skills[lookup_key].get("icon", "")
	var lower_path = icon_path.to_lower() if icon_path else ""
	if icon_path == "" or not (lower_path.ends_with(".png") or lower_path.ends_with(".jpg") or lower_path.ends_with(".jpeg") or lower_path.ends_with(".webp")):
		_texture_cache[clean_name] = null
		return null

	var tex = InventoryCache.get_texture(icon_path)
	_texture_cache[clean_name] = tex
	return tex

func is_equipped_check_if_already_exists(s_name: String, currently_equipped: Array) -> bool:
	for eq in currently_equipped:
		if eq == s_name:
			return true
	return false

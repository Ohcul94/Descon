extends Control

# ShopTab.gd - MÓDULO DE TIENDA INTERESTELAR (v300.70)
# Corregido: Detección de naves adquiridas, limpieza de UI y previsualización 3D en modal centrado.

const ItemInfoHelper = preload("res://scripts/ui/inventory/ItemInfoHelper.gd")
const CurrencyUI = preload("res://scripts/ui/CurrencyUI.gd")
const StatColors = preload("res://scripts/ui/StatColors.gd")
const ForgedUI = preload("res://scripts/ui/ForgedUIStyle.gd")

const AMMO_TAB_LABELS = {
	"laser": "LÁSER",
	"missile": "MISIL",
	"mine": "MINA",
	"melee": "CUERPO A CUERPO",
	"heal": "CURACIÓN",
	"siphon": "SIFÓN",
	"emp": "PEM",
	"electron": "ELECTRÓN"
}

var inv_main = null
var shop_tab = "weapons"
var ammo_sub_tab = "laser"
var preview_mesh: Node3D = null

func setup(p_inv_main):
	inv_main = p_inv_main
	set_process(true)

func update_ui():
	if not inv_main: return
	var h = self
	for n in h.get_children(): 
		h.remove_child(n)
		n.queue_free()
		
	preview_mesh = null
	
	var main_v = VBoxContainer.new()
	main_v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	main_v.mouse_filter = Control.MOUSE_FILTER_STOP # v305.40: Bloquear click-through
	h.add_child(main_v)
	h.mouse_filter = Control.MOUSE_FILTER_STOP
	
	# --- BARRA DE CATEGORÍAS ---
	var bar = HBoxContainer.new(); bar.add_theme_constant_override("separation", 10); main_v.add_child(bar)
	var lbats = {"weapons": "ARMAS", "shields": "ESCUDOS", "engines": "PROPULSIÓN", "extras": "ALAS", "ammo": "MUNICIONES"}
	for k in lbats:
		var b = Button.new(); b.text = lbats[k]
		b.add_theme_font_size_override("font_size", 13)
		_apply_tab_style(b, shop_tab == k)
		b.pressed.connect(func(): shop_tab = k; update_ui())
		bar.add_child(b)
	
	# Grilla de 3 columnas
	var scr = ScrollContainer.new(); scr.size_flags_vertical = 3; main_v.add_child(scr)
	var grid = GridContainer.new(); grid.columns = 3; grid.size_flags_horizontal = 3; grid.add_theme_constant_override("h_separation", 16); grid.add_theme_constant_override("v_separation", 16); scr.add_child(grid)
	
	if shop_tab == "ships":
		for ship in GameConstants.SHIP_MODELS:
			if not ship.get("hidden", false):
				_create_shop_card(ship, "ships", grid)
	elif shop_tab == "ammo":
		_render_ammo_shop(main_v, grid)
	else:
		var items = GameConstants.SHOP_ITEMS.get(shop_tab, [])
		for it in items:
			if it.get("hidden", false): continue # v620.0: Ojito de visibilidad
			if it.get("inShop") == false: continue # Configurable desde AdminDash: no comerciable en tienda
			_create_shop_card(it, shop_tab, grid)

func _apply_tab_style(b: Button, active: bool) -> void:
	b.add_theme_stylebox_override("normal", ForgedUI.make_tab_button_style(active, false))
	b.add_theme_stylebox_override("hover", ForgedUI.make_tab_button_style(active, true))
	b.add_theme_stylebox_override("pressed", ForgedUI.make_tab_button_style(true, true))
	b.add_theme_color_override("font_color", ForgedUI.TEXT_TITLE if active else ForgedUI.TEXT_SECONDARY)
	b.add_theme_color_override("font_hover_color", ForgedUI.GOLD_BRIGHT)

func _role_color(role_key: String) -> Color:
	match role_key.to_lower():
		"ataque": return Color(0.94, 0.32, 0.28, 1.0)
		"defensa": return Color(0.24, 0.74, 0.98, 1.0)
		"curacion", "curación": return Color(0.22, 0.86, 0.46, 1.0)
		"utilidad": return Color(0.96, 0.78, 0.24, 1.0)
	return ForgedUI.GOLD_MUTED

func _role_display_name(role_key: String) -> String:
	match role_key.to_lower():
		"ataque": return "ATAQUE"
		"defensa": return "DEFENSA"
		"curacion", "curación": return "CURACIÓN"
		"utilidad": return "UTILIDAD"
	return role_key.to_upper()

func _create_shop_card(it, cat, parent):
	var role_str = str(it.get("role", "")).to_lower().strip_edges()
	var accent_col = _role_color(role_str) if role_str != "" else ForgedUI.GOLD_MUTED

	var p = PanelContainer.new()
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if cat == "ships":
		p.custom_minimum_size = Vector2(260, 150)
	elif cat == "ammo":
		p.custom_minimum_size = Vector2(260, 185)
	else:
		p.custom_minimum_size = Vector2(260, 260)

	var card_style = ForgedUI.make_card_style(accent_col, Color(0.055, 0.050, 0.044, 0.92), 2)
	card_style.content_margin_left = 12
	card_style.content_margin_right = 12
	card_style.content_margin_top = 10
	card_style.content_margin_bottom = 10
	p.add_theme_stylebox_override("panel", card_style)

	var v = VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 5)
	p.add_child(v)

	var n = Label.new()
	n.text = str(it.get("name", ""))
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	n.add_theme_font_size_override("font_size", 15)
	n.add_theme_color_override("font_color", ForgedUI.TEXT_TITLE)
	n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(n)

	# Subtítulo de Grado y Rol en español
	var tier_num = int(it.get("tier", 0))
	if tier_num > 0 or role_str != "":
		var meta_parts: Array = []
		if tier_num > 0:
			meta_parts.append("GRADO " + str(tier_num))
		if role_str != "":
			meta_parts.append("ROL: " + _role_display_name(role_str))
		var meta_lbl = Label.new()
		meta_lbl.text = " · ".join(meta_parts)
		meta_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		meta_lbl.add_theme_font_size_override("font_size", 12)
		meta_lbl.add_theme_color_override("font_color", accent_col)
		v.add_child(meta_lbl)

	# Mostrar modelo 3D (.glb) o icono 2D en la tienda
	var model_path = ModelIconGenerator.resolve_model_path(it) if cat != "ships" else ""
	if cat != "ships":
		var icon_path = str(it.get("icon", ""))
		var icon_rect = ModelIconGenerator.make_icon_rect(it, icon_path, Vector2(96, 96))
		if icon_rect:
			var preview_box = PanelContainer.new()
			var p_sb = StyleBoxFlat.new()
			p_sb.bg_color = Color(0.025, 0.023, 0.020, 0.85)
			p_sb.border_color = Color(accent_col.r, accent_col.g, accent_col.b, 0.45)
			p_sb.set_border_width_all(1)
			p_sb.set_corner_radius_all(4)
			p_sb.set_content_margin_all(4)
			preview_box.add_theme_stylebox_override("panel", p_sb)
			preview_box.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			var tex_container = CenterContainer.new()
			tex_container.custom_minimum_size = Vector2(96, 96)
			tex_container.add_child(icon_rect)
			preview_box.add_child(tex_container)
			if model_path != "":
				preview_box.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
				preview_box.tooltip_text = "Clic para inspeccionar modelo 3D"
				preview_box.gui_input.connect(func(ev):
					if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
						_open_module_3d_modal(it, cat)
				)
			v.add_child(preview_box)

	# Mostrar estadísticas y modificadores con colores semánticos
	var stats = _item_stats(it, cat)
	for s in stats:
		var sl = Label.new()
		sl.text = s[0]
		sl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sl.add_theme_font_size_override("font_size", 13)
		sl.add_theme_color_override("font_color", s[1])
		v.add_child(sl)

	var desc_txt = str(it.get("desc", ""))
	if cat == "ships" and desc_txt == "" and not it.get("isBase", false):
		desc_txt = "Diseño visual • Hereda estadísticas de la Nave Básica"
	if desc_txt != "":
		var d = Label.new()
		d.text = desc_txt
		d.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		d.add_theme_font_size_override("font_size", 12)
		d.add_theme_color_override("font_color", ForgedUI.TEXT_SECONDARY)
		d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(d)

	var spacer = Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(spacer)

	var is_owned = false
	if cat == "ships":
		var target_id = int(it["id"])
		for owned_id in inv_main.owned_ships:
			if int(owned_id) == target_id:
				is_owned = true; break
	elif cat == "ammo":
		var p_node = get_tree().get_first_node_in_group("player")
		if is_instance_valid(p_node) and p_node.get("ammo") != null:
			var user_ammo = p_node.get("ammo")
			if user_ammo.has(ammo_sub_tab) and user_ammo[ammo_sub_tab].size() > 0 and user_ammo[ammo_sub_tab][0] > 0:
				is_owned = true

	if is_owned:
		var l = Label.new()
		l.text = "ADQUIRIDO" if cat == "ammo" else "NAVE ADQUIRIDA"
		l.add_theme_color_override("font_color", StatColors.POSITIVE)
		l.add_theme_font_size_override("font_size", 13)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(l)
	else:
		var pr = it["prices"]
		if pr.get("hubs", 0) > 0:
			var b1 = Button.new()
			b1.custom_minimum_size = Vector2(0, 32)
			CurrencyUI.setup_currency_button(b1, "hubs", int(pr["hubs"]), 12)
			v.add_child(b1)
			b1.pressed.connect(func(): _buy_request(cat, it, "hubs"))
		if pr.get("ohcu", 0) > 0:
			var b2 = Button.new()
			b2.custom_minimum_size = Vector2(0, 32)
			CurrencyUI.setup_currency_button(b2, "ohcu", int(pr["ohcu"]), 12)
			v.add_child(b2)
			b2.pressed.connect(func(): _buy_request(cat, it, "ohcu"))

	# Botón de vista previa 3D giratoria para naves o módulos con modelo .glb
	if cat == "ships":
		var btn_detalles = Button.new()
		btn_detalles.text = "VER DETALLES 3D"
		btn_detalles.add_theme_font_size_override("font_size", 12)
		btn_detalles.pressed.connect(func(): _open_detail_modal(it))
		v.add_child(btn_detalles)
	elif model_path != "":
		var btn_3d = Button.new()
		btn_3d.text = "VER MODELO 3D"
		btn_3d.custom_minimum_size = Vector2(0, 26)
		btn_3d.add_theme_font_size_override("font_size", 11)
		btn_3d.pressed.connect(func(): _open_module_3d_modal(it, cat))
		v.add_child(btn_3d)

	parent.add_child(p)

# Devuelve lista de [texto, color] con la stat principal y los modificadores del ítem
func _item_stats(it, cat) -> Array:
	var out: Array = []
	var base_val = float(it.get("base", 0))
	match cat:
		"weapons":
			if base_val != 0.0: out.append(["Ataque: +" + _fmt_num(base_val), StatColors.ATTACK])
			out.append_array(_mod_lines(it, ["hpMod", "shieldMod", "speedMod", "dmgMod"]))
		"shields":
			if base_val != 0.0: out.append(["Escudo: +" + _fmt_num(base_val), StatColors.SHIELD])
			out.append_array(_mod_lines(it, ["hpMod", "shieldMod", "speedMod", "dmgMod"]))
		"engines":
			if base_val != 0.0: out.append(["Velocidad: +" + _fmt_num(base_val), StatColors.SPEED])
			out.append_array(_mod_lines(it, ["shieldMod", "hpMod", "speedMod", "dmgMod"]))
		"extras":
			out.append_array(_mod_lines(it, ["dmgMod", "hpMod", "shieldMod", "speedMod"]))
		"ammo":
			out.append_array(_ammo_stats_lines(it))
		"spheres":
			var effs = ItemInfoHelper.sphere_item_effect_texts(it)
			var s_color = it.get("color", "#a855f7")
			var clr = Color(s_color) if typeof(s_color) == TYPE_STRING and s_color != "" else StatColors.SPECIAL
			for eff in effs:
				out.append([eff, clr])
	return out

func _ammo_stats_lines(it: Dictionary) -> Array:
	var out: Array = []
	var a_type = str(it.get("ammo_type", ""))
	var t_idx = int(it.get("tier_index", 0))

	var ts = get_tree().get_first_node_in_group("talent_system")
	var dyn_bonuses: Dictionary = ts.get_dynamic_bonuses() if is_instance_valid(ts) else {}
	var dmg_bonus = dyn_bonuses.get("ammo:" + a_type + ":damage", null)
	var r_bonus = dyn_bonuses.get("ammo:" + a_type + ":range", null)
	var spd_bonus = dyn_bonuses.get("ammo:" + a_type + ":bulletSpeed", null)
	var cd_bonus = dyn_bonuses.get("ammo:" + a_type + ":cooldown", null)

	# 1. Daño
	if GameConstants and a_type != "":
		var mults = GameConstants.AMMO_MULTIPLIERS.get(a_type, [])
		if typeof(mults) == TYPE_ARRAY and t_idx < mults.size() and mults[t_idx] != null:
			var base_m = float(mults[t_idx])
			if dmg_bonus:
				var d_val = float(dmg_bonus.get("val", 0.0))
				if dmg_bonus.get("flat", false):
					var total_m = base_m + d_val
					out.append(["Daño: x%s + %s = x%s" % [_fmt_num(base_m), _fmt_num(d_val), _fmt_num(total_m)], StatColors.ATTACK])
				elif d_val != 0.0:
					var total_m = base_m * (1.0 + d_val)
					var added_m = total_m - base_m
					out.append(["Daño: x%s + %s (+%s%%) = x%s" % [_fmt_num(base_m), _fmt_num(added_m), _fmt_num(d_val * 100.0), _fmt_num(total_m)], StatColors.ATTACK])
				else:
					out.append(["Daño: x%s" % [_fmt_num(base_m)], StatColors.ATTACK])
			else:
				out.append(["Daño: x%s" % [_fmt_num(base_m)], StatColors.ATTACK])

	# 2. Alcance
	if it.has("range"):
		var base_r = float(it.range)
		if r_bonus:
			var r_val = float(r_bonus.get("val", 0.0))
			if r_bonus.get("flat", false):
				var total_r = base_r + r_val
				out.append(["Alcance: %s + %s = %s" % [_fmt_num(base_r), _fmt_num(r_val), _fmt_num(total_r)], StatColors.RANGE])
			elif r_val != 0.0:
				var added = base_r * r_val
				var total_r = base_r * (1.0 + r_val)
				out.append(["Alcance: %s + %s (+%s%%) = %s" % [_fmt_num(base_r), _fmt_num(added), _fmt_num(r_val * 100.0), _fmt_num(total_r)], StatColors.RANGE])
			else:
				out.append(["Alcance: %s" % [_fmt_num(base_r)], StatColors.RANGE])
		else:
			out.append(["Alcance: %s" % [_fmt_num(base_r)], StatColors.RANGE])

	# 3. Velocidad
	if it.has("bulletSpeed"):
		var base_spd = float(it.bulletSpeed)
		if spd_bonus:
			var s_val = float(spd_bonus.get("val", 0.0))
			if spd_bonus.get("flat", false):
				var total_spd = base_spd + s_val
				out.append(["Velocidad: %s + %s = %s" % [_fmt_num(base_spd), _fmt_num(s_val), _fmt_num(total_spd)], StatColors.SPEED])
			elif s_val != 0.0:
				var added = base_spd * s_val
				var total_spd = base_spd * (1.0 + s_val)
				out.append(["Velocidad: %s + %s (+%s%%) = %s" % [_fmt_num(base_spd), _fmt_num(added), _fmt_num(s_val * 100.0), _fmt_num(total_spd)], StatColors.SPEED])
			else:
				out.append(["Velocidad: %s" % [_fmt_num(base_spd)], StatColors.SPEED])
		else:
			out.append(["Velocidad: %s" % [_fmt_num(base_spd)], StatColors.SPEED])

	# 4. Cooldown
	if it.has("cooldown"):
		var base_cd_ms = float(it.cooldown)
		var base_s = _fmt_num(base_cd_ms / 1000.0) + "s"
		if cd_bonus:
			var c_val = float(cd_bonus.get("val", 0.0))
			if c_val != 0.0:
				var total_cd_ms = max(50.0, base_cd_ms * (1.0 - abs(c_val)))
				var diff_ms = base_cd_ms - total_cd_ms
				var diff_s = diff_ms / 1000.0
				var total_s = _fmt_num(total_cd_ms / 1000.0) + "s"
				out.append(["Recarga: %s - %s (-%s%%) = %s" % [base_s, _fmt_num(diff_s) + "s", _fmt_num(abs(c_val) * 100.0), total_s], StatColors.COOLDOWN])
			else:
				out.append(["Recarga: %s" % [base_s], StatColors.COOLDOWN])
		else:
			out.append(["Recarga: %s" % [base_s], StatColors.COOLDOWN])

	if it.has("castTimeMs") and int(it.castTimeMs) > 0:
		out.append(["Canalizado: " + _fmt_num(float(it.castTimeMs) / 1000.0) + "s", StatColors.COOLDOWN])
	if it.has("explosionRadius") and int(it.explosionRadius) > 0:
		out.append(["Radio de explosión: " + _fmt_num(it.explosionRadius), StatColors.CRIT])

	return out

func _fmt_num(v) -> String:
	var f = float(v)
	if abs(f - round(f)) < 0.0001:
		return str(int(round(f)))
	var s = "%.2f" % f
	while s.ends_with("0"):
		s = s.substr(0, s.length() - 1)
	if s.ends_with("."):
		s = s.substr(0, s.length() - 1)
	return s

func _mod_lines(it, keys) -> Array:
	var out: Array = []
	var names = { "hpMod": "Vida", "shieldMod": "Escudo", "speedMod": "Velocidad", "dmgMod": "Ataque" }
	for k in keys:
		var v = float(it.get(k, 0))
		if v == 0.0: continue
		var t = it.get(k + "Type", "percent")
		out.append([("+" if v > 0 else "") + _fmt_num(v) + ("%" if t == "percent" else "") + " " + names[k], StatColors.color_for_mod(k, v)])
	return out

func _mods_bbcode(it, cat) -> String:
	var out = ""
	var base_val = float(it.get("base", 0))
	match cat:
		"weapons":
			if base_val != 0.0: out += " [color=" + StatColors.hex(StatColors.ATTACK) + "]Ataque: +" + _fmt_num(base_val) + "[/color]"
		"shields":
			if base_val != 0.0: out += " [color=" + StatColors.hex(StatColors.SHIELD) + "]Escudo: +" + _fmt_num(base_val) + "[/color]"
		"engines":
			if base_val != 0.0: out += " [color=" + StatColors.hex(StatColors.SPEED) + "]Velocidad: +" + _fmt_num(base_val) + "[/color]"
		"ammo":
			var a_type = str(it.get("ammo_type", ""))
			var t_idx = int(it.get("tier_index", 0))
			if GameConstants and a_type != "":
				var mults = GameConstants.AMMO_MULTIPLIERS.get(a_type, [])
				if typeof(mults) == TYPE_ARRAY and t_idx < mults.size() and mults[t_idx] != null:
					out += " [color=" + StatColors.hex(StatColors.ATTACK) + "]Daño: x" + _fmt_num(float(mults[t_idx])) + "[/color]"
			if it.has("range"):
				out += " [color=" + StatColors.hex(StatColors.RANGE) + "]Alcance: " + _fmt_num(it.range) + "[/color]"
			if it.has("bulletSpeed"):
				out += " [color=" + StatColors.hex(StatColors.SPEED) + "]Vel.: " + _fmt_num(it.bulletSpeed) + "[/color]"
			if it.has("cooldown"):
				var cd_s = _fmt_num(float(it.cooldown) / 1000.0) + "s"
				out += " [color=" + StatColors.hex(StatColors.COOLDOWN) + "]Recarga: " + cd_s + "[/color]"
			if it.has("castTimeMs") and int(it.castTimeMs) > 0:
				out += " [color=" + StatColors.hex(StatColors.COOLDOWN) + "]Canalizado: " + _fmt_num(float(it.castTimeMs) / 1000.0) + "s[/color]"
			if it.has("explosionRadius") and int(it.explosionRadius) > 0:
				out += " [color=" + StatColors.hex(StatColors.CRIT) + "]Radio: " + _fmt_num(it.explosionRadius) + "[/color]"
			return "ESTADÍSTICAS:" + out + "\n\n"
		"spheres":
			var effs = ItemInfoHelper.sphere_item_effect_texts(it)
			for eff in effs:
				out += " [color=" + StatColors.hex(StatColors.SPECIAL) + "]" + eff + "[/color]"
			if out == "": return ""
			return "EFECTO:" + out + "\n\n"
	var names = { "hpMod": "Vida", "shieldMod": "Escudo", "speedMod": "Velocidad", "dmgMod": "Ataque" }
	var keys = []
	match cat:
		"weapons": keys = ["hpMod", "shieldMod", "speedMod", "dmgMod"]
		"shields": keys = ["hpMod", "shieldMod", "speedMod", "dmgMod"]
		"engines": keys = ["shieldMod", "hpMod", "speedMod", "dmgMod"]
		"extras": keys = ["dmgMod", "hpMod", "shieldMod", "speedMod"]
	for k in keys:
		var v = float(it.get(k, 0))
		if v == 0.0: continue
		var t = it.get(k + "Type", "percent")
		var c_hex = StatColors.hex(StatColors.color_for_mod(k, v))
		out += " [color=" + c_hex + "]" + ("+" if v > 0 else "") + _fmt_num(v) + ("%" if t == "percent" else "") + " " + names[k] + "[/color]"
	if out == "": return ""
	return "OTORGA:" + out + "\n\n"

func _open_detail_modal(it):
	# Crear CanvasLayer para centrado automático independiente de resolución
	var canvas_layer = CanvasLayer.new()
	canvas_layer.name = "DetailCanvasLayer"
	canvas_layer.layer = UIWindowManager.get_modal_layer()
	get_tree().root.add_child(canvas_layer)
	
	if inv_main:
		inv_main.active_modales.append(canvas_layer)
		inv_main.modal_active = true
		
	var close_detail_modal = func():
		UIWindowManager.unregister_modal(canvas_layer)
		preview_mesh = null
		if inv_main:
			if canvas_layer in inv_main.active_modales:
				inv_main.active_modales.erase(canvas_layer)
			inv_main.modal_active = inv_main.active_modales.size() > 0
		if is_instance_valid(canvas_layer):
			canvas_layer.queue_free()

	UIWindowManager.register_modal(canvas_layer, close_detail_modal)
	
	# Crear overlay oscuro translúcido responsivo
	var overlay = ColorRect.new()
	overlay.name = "DetailOverlay"
	overlay.color = Color(0, 0, 0, 0.8)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	canvas_layer.add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	
	# Contenedor de centrado automático
	var center = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(center)
	
	# Panel de Detalles
	var p = PanelContainer.new()
	p.custom_minimum_size = Vector2(580, 420)
	center.add_child(p)
	
	var sb = StyleBoxFlat.new()
	sb.bg_color = Color(0.01, 0.04, 0.08, 0.98)
	sb.border_width_left = 2; sb.border_width_top = 2; sb.border_width_right = 2; sb.border_width_bottom = 2
	sb.border_color = Color.CYAN
	sb.corner_radius_top_left = 8; sb.corner_radius_top_right = 8; sb.corner_radius_bottom_left = 8; sb.corner_radius_bottom_right = 8
	p.add_theme_stylebox_override("panel", sb)
	
	# Margen interno
	var margin = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 15)
	margin.add_theme_constant_override("margin_right", 15)
	margin.add_theme_constant_override("margin_top", 15)
	margin.add_theme_constant_override("margin_bottom", 15)
	p.add_child(margin)
	
	var v_main = VBoxContainer.new()
	v_main.add_theme_constant_override("separation", 15)
	margin.add_child(v_main)
	
	# Cabecera (Nombre + Botón cerrar X)
	var header = HBoxContainer.new()
	v_main.add_child(header)
	
	var l_title = Label.new()
	l_title.text = str(it["name"]).to_upper() + " - PREVISUALIZACIÓN DE NAVE"
	l_title.add_theme_font_size_override("font_size", 13)
	l_title.modulate = Color.CYAN
	header.add_child(l_title)
	
	var spacer = Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(spacer)
	
	# Botón de Cerrar [X] forjado
	var btn_close_x = preload("res://scripts/ui/ForgedUIStyle.gd").make_close_button(close_detail_modal, 32.0, "Cerrar")
	header.add_child(btn_close_x)
	
	# Separación de contenido (HBox)
	var content_h = HBoxContainer.new()
	content_h.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content_h.add_theme_constant_override("separation", 20)
	v_main.add_child(content_h)
	
	# --- COLUMNA IZQUIERDA: 3D VIEWPORT ---
	var left_v = VBoxContainer.new()
	left_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_v.size_flags_stretch_ratio = 1.1
	content_h.add_child(left_v)
	
	var vp_container = SubViewportContainer.new()
	vp_container.stretch = true
	vp_container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vp_container.custom_minimum_size = Vector2(260, 260)
	left_v.add_child(vp_container)
	
	var vp = SubViewport.new()
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_DISABLED
	vp.positional_shadow_atlas_size = 0
	if "use_hdr_3d" in vp: vp.use_hdr_3d = false
	vp_container.add_child(vp)
	
	var node3d = Node3D.new()
	vp.add_child(node3d)
	
	# Iluminación de tres puntos AAA
	var env = WorldEnvironment.new()
	var world_env = Environment.new()
	world_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world_env.ambient_light_color = Color(0.15, 0.15, 0.3)
	world_env.ambient_light_energy = 0.4
	world_env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment = world_env
	node3d.add_child(env)
	
	# Cámara (Añadida al árbol ANTES de look_at)
	var cam = Camera3D.new()
	cam.projection = Camera3D.PROJECTION_PERSPECTIVE
	cam.fov = 40.0
	cam.position = Vector3(0, 1.3, 3.3)
	node3d.add_child(cam)
	cam.look_at(Vector3(0, 0.1, 0))
	
	# Luz Clave (Key Light)
	var key_light = DirectionalLight3D.new()
	key_light.light_energy = 1.8
	key_light.light_color = Color(1.0, 0.9, 0.75)
	key_light.shadow_enabled = false
	key_light.rotation_degrees = Vector3(-35, 45, 0)
	node3d.add_child(key_light)
	
	# Luz de Relleno (Fill Light)
	var fill_light = DirectionalLight3D.new()
	fill_light.light_energy = 0.6
	fill_light.light_color = Color(0.7, 0.8, 1.0)
	fill_light.shadow_enabled = false
	fill_light.rotation_degrees = Vector3(25, -135, 0)
	node3d.add_child(fill_light)
	
	# Cargar modelo GLB (limpio de tilts de gameplay)
	var ship_id = int(it["id"])
	var glb_path = ""
	var ship_data = {}
	if GameConstants.SHIP_MODELS:
		for s in GameConstants.SHIP_MODELS:
			if int(s.get("id")) == ship_id:
				ship_data = s
				break
				
	if ship_data.has("assetPath") and ship_data.assetPath != "":
		glb_path = ship_data.assetPath
	else:
		match ship_id:
			1: glb_path = "res://assets/Personajes/3D/Nave1/futuristic+jet+3d+model_Clone1.glb"
			2: glb_path = "res://assets/Personajes/3D/Nave2/Nave2.glb"
			3: glb_path = "res://assets/Personajes/3D/Nave3/Nave3.glb"
			4: glb_path = "res://assets/Personajes/3D/Nave4/Nave4.glb"
			5: glb_path = "res://assets/Personajes/3D/Nave5/Nave5.glb"
			6: glb_path = "res://assets/Personajes/3D/Nave6/Nave6.glb"
		
	if glb_path != "" and ResourceLoader.exists(glb_path):
		var model_scene = InventoryCache.get_model(glb_path)
		if not model_scene:
			model_scene = load(glb_path)
		if model_scene:
			var model = model_scene.instantiate()
			_clean_internal_lights_in_ui(model)
			
			var pivot = Node3D.new()
			pivot.name = "ShipPivot"
			node3d.add_child(pivot)
			pivot.add_child(model)
			
			pivot.scale = Vector3(1.3, 1.3, 1.3)
			
			# Orientación base configurada en AdminDash
			var rx = float(ship_data.get("rotX", 0))
			var ry = float(ship_data.get("rotY", 0))
			var rz = float(ship_data.get("rotZ", 0))
			model.rotation_degrees = Vector3(rx, ry, rz)
				
			preview_mesh = pivot
			
	# --- COLUMNA DERECHA: DETALLES Y ACCIÓN ---
	var right_v = VBoxContainer.new()
	right_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_v.size_flags_stretch_ratio = 1.0
	right_v.alignment = BoxContainer.ALIGNMENT_CENTER
	right_v.add_theme_constant_override("separation", 12)
	content_h.add_child(right_v)
	
	# Especificaciones
	var spec_lbl = Label.new()
	spec_lbl.text = "ESPECIFICACIONES TÉCNICAS:"
	spec_lbl.modulate = Color.GOLD
	spec_lbl.add_theme_font_size_override("font_size", 12)
	right_v.add_child(spec_lbl)
	
	var stats_grid = GridContainer.new()
	stats_grid.columns = 2
	stats_grid.add_theme_constant_override("h_separation", 15)
	stats_grid.add_theme_constant_override("v_separation", 8)
	right_v.add_child(stats_grid)
	
	var add_stat = func(lbl_text, val_text, color):
		var l_lbl = Label.new()
		l_lbl.text = lbl_text
		l_lbl.add_theme_font_size_override("font_size", 13)
		l_lbl.modulate = Color(1, 1, 1, 0.5)
		stats_grid.add_child(l_lbl)
		
		var l_val = Label.new()
		l_val.text = val_text
		l_val.add_theme_font_size_override("font_size", 13)
		l_val.modulate = color
		stats_grid.add_child(l_val)
		
	var base_ship = GameConstants.get_base_ship()
	var eff_hp = it.get("hp", base_ship.get("hp", 0))
	var eff_sh = it.get("shield", base_ship.get("shield", 0))
	var eff_sp = it.get("speed", base_ship.get("speed", 0))
	add_stat.call("Integridad de Casco (HP):", inv_main._format_val(eff_hp), StatColors.HP)
	add_stat.call("Generador de Escudo (SH):", inv_main._format_val(eff_sh), StatColors.SHIELD)
	add_stat.call("Empuje de Motores (VEL):", inv_main._format_val(eff_sp), StatColors.SPEED)
	
	var slots = it.get("slots", base_ship.get("slots", {"w": 1, "s": 1, "e": 1, "x": 1}))
	var slots_text = "Base: %d Armas | %d Escudos | %d Propulsión | %d Alas" % [slots.get("w", 1), slots.get("s", 1), slots.get("e", 1), slots.get("x", 1)]
	add_stat.call("Ranuras Base:", slots_text, StatColors.SPECIAL)
	if not it.get("isBase", false):
		add_stat.call("Tipo:", "Diseño visual (Hereda de Nave Básica)", ForgedUI.GOLD_BRIGHT)
	
	# Verificar propiedad de la nave
	var is_owned = false
	var target_id = int(it["id"])
	for owned_id in inv_main.owned_ships:
		if int(owned_id) == target_id:
			is_owned = true; break
			
	# Espacio divisor
	var divisor = Control.new()
	divisor.custom_minimum_size = Vector2(0, 10)
	right_v.add_child(divisor)
	
	if is_owned:
		var l_owned = Label.new()
		l_owned.text = "NAVE ADQUIRIDA Y DISPONIBLE EN EL HANGAR"
		l_owned.modulate = Color.GREEN
		l_owned.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l_owned.add_theme_font_size_override("font_size", 12)
		l_owned.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		right_v.add_child(l_owned)
	else:
		var pr = it["prices"]
		var btn_container = VBoxContainer.new()
		btn_container.add_theme_constant_override("separation", 10)
		right_v.add_child(btn_container)
		
		if pr.get("hubs", 0) > 0:
			var b1 = Button.new()
			b1.custom_minimum_size = Vector2(0, 36)
			CurrencyUI.setup_currency_button(b1, "hubs", int(pr["hubs"]), 12, "ADQUIRIR")
			b1.pressed.connect(func():
				_buy_request("ships", it, "hubs")
				close_detail_modal.call()
			)
			btn_container.add_child(b1)
			
		if pr.get("ohcu", 0) > 0:
			var b2 = Button.new()
			b2.custom_minimum_size = Vector2(0, 36)
			CurrencyUI.setup_currency_button(b2, "ohcu", int(pr["ohcu"]), 12, "ADQUIRIR")
			b2.pressed.connect(func():
				_buy_request("ships", it, "ohcu")
				close_detail_modal.call()
			)
			btn_container.add_child(b2)
			
	# Pie del modal
	var footer = HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_CENTER
	v_main.add_child(footer)
	
	var btn_close = Button.new()
	btn_close.text = "   CERRAR DETALLES   "
	btn_close.custom_minimum_size = Vector2(150, 32)
	btn_close.pressed.connect(close_detail_modal)
	footer.add_child(btn_close)

func _clean_internal_lights_in_ui(node):
	for child in node.get_children():
		if child is Light3D:
			child.queue_free()
		else:
			_clean_internal_lights_in_ui(child)

func _process(delta):
	if is_instance_valid(preview_mesh):
		preview_mesh.rotate_y(delta * 0.5)


# Icono de cada tipo de munición (el mismo asset para todos sus tiers)
var AMMO_TYPE_ICONS = {
	"laser": "res://assets/Municiones/Iconos/laser/Laser.png",
	"missile": "res://assets/Municiones/Iconos/missile/Missile.png",
	"mine": "res://assets/Municiones/Iconos/mine/Mine.png",
	"melee": "res://assets/Municiones/Iconos/melee/Melee.png",
	"heal": "res://assets/Municiones/Iconos/heal/Heal.png",
	"siphon": "res://assets/Municiones/Iconos/siphon/Siphon.png",
	"emp": "res://assets/Municiones/Iconos/emp/Emp.png",
	"electron": "res://assets/Municiones/Iconos/electron/Electron.png"
}

func _open_module_3d_modal(it: Dictionary, cat: String):
	var model_path = ModelIconGenerator.resolve_model_path(it)
	if model_path == "" or not ResourceLoader.exists(model_path):
		return

	var canvas_layer = CanvasLayer.new()
	canvas_layer.name = "Module3DCanvasLayer"
	canvas_layer.layer = UIWindowManager.get_modal_layer()
	get_tree().root.add_child(canvas_layer)

	if inv_main:
		inv_main.active_modales.append(canvas_layer)
		inv_main.modal_active = true

	var close_modal = func():
		UIWindowManager.unregister_modal(canvas_layer)
		preview_mesh = null
		if inv_main:
			if canvas_layer in inv_main.active_modales:
				inv_main.active_modales.erase(canvas_layer)
			inv_main.modal_active = inv_main.active_modales.size() > 0
		if is_instance_valid(canvas_layer):
			canvas_layer.queue_free()

	UIWindowManager.register_modal(canvas_layer, close_modal)

	var overlay = ColorRect.new()
	overlay.color = Color(0, 0, 0, 0.78)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			close_modal.call()
	)
	canvas_layer.add_child(overlay)

	var center = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(center)

	var role_str = str(it.get("role", "")).to_lower().strip_edges()
	var accent_col = _role_color(role_str) if role_str != "" else ForgedUI.GOLD_BRIGHT

	var p = PanelContainer.new()
	p.custom_minimum_size = Vector2(560, 380)
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	ForgedUI.apply_forged_chrome(p, true, false)
	center.add_child(p)

	var margin = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 14)
	p.add_child(margin)

	var v_main = VBoxContainer.new()
	v_main.add_theme_constant_override("separation", 12)
	margin.add_child(v_main)

	var header = HBoxContainer.new()
	v_main.add_child(header)

	var l_title = Label.new()
	l_title.text = str(it.get("name", "MÓDULO")).to_upper()
	l_title.add_theme_font_size_override("font_size", 16)
	l_title.add_theme_color_override("font_color", ForgedUI.TEXT_TITLE)
	header.add_child(l_title)

	var spacer_h = Control.new()
	spacer_h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(spacer_h)

	var btn_close_x = ForgedUI.make_close_button(close_modal, 30.0, "Cerrar")
	header.add_child(btn_close_x)

	var content_h = HBoxContainer.new()
	content_h.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content_h.add_theme_constant_override("separation", 18)
	v_main.add_child(content_h)

	# Viewport 3D giratorio del módulo
	var vp_container = SubViewportContainer.new()
	vp_container.stretch = true
	vp_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vp_container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vp_container.custom_minimum_size = Vector2(260, 260)
	content_h.add_child(vp_container)

	var vp = SubViewport.new()
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_DISABLED
	vp.positional_shadow_atlas_size = 0
	if "use_hdr_3d" in vp: vp.use_hdr_3d = false
	vp_container.add_child(vp)

	var node3d = Node3D.new()
	vp.add_child(node3d)

	var env = WorldEnvironment.new()
	var world_env = Environment.new()
	world_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world_env.ambient_light_color = Color(0.72, 0.76, 0.85)
	world_env.ambient_light_energy = 1.35
	env.environment = world_env
	node3d.add_child(env)

	var key_light = DirectionalLight3D.new()
	key_light.light_energy = 1.8
	key_light.rotation_degrees = Vector3(-40, -35, 0)
	node3d.add_child(key_light)

	var fill_light = DirectionalLight3D.new()
	fill_light.light_energy = 0.75
	fill_light.light_color = Color(0.8, 0.88, 1.0)
	fill_light.rotation_degrees = Vector3(25, 140, 0)
	node3d.add_child(fill_light)

	var cam = Camera3D.new()
	cam.fov = 38.0
	cam.position = Vector3(0.75, 0.85, 2.3)
	node3d.add_child(cam)
	cam.look_at(Vector3.ZERO)

	var model_scene = InventoryCache.get_model(model_path)
	if model_scene:
		var model = model_scene.instantiate()
		_clean_internal_lights_in_ui(model)
		var pivot = Node3D.new()
		node3d.add_child(pivot)
		var holder = Node3D.new()
		pivot.add_child(holder)
		holder.add_child(model)

		var aabb = AABB()
		var first = true
		for mi in model.find_children("*", "MeshInstance3D", true):
			var local_a = mi.get_aabb()
			var gt = mi.global_transform
			var min_v = Vector3(INF, INF, INF)
			var max_v = Vector3(-INF, -INF, -INF)
			for i in range(8):
				var pt = gt * local_a.get_endpoint(i)
				min_v = Vector3(minf(min_v.x, pt.x), minf(min_v.y, pt.y), minf(min_v.z, pt.z))
				max_v = Vector3(maxf(max_v.x, pt.x), maxf(max_v.y, pt.y), maxf(max_v.z, pt.z))
			var ga = AABB(min_v, max_v - min_v)
			if first:
				aabb = ga; first = false
			else:
				aabb = aabb.merge(ga)
		if not first:
			var max_dim = maxf(aabb.size.x, maxf(aabb.size.y, aabb.size.z))
			if max_dim > 0.0001:
				var s = 1.65 / max_dim
				holder.scale = Vector3.ONE * s
				holder.position = -aabb.get_center() * s
		preview_mesh = pivot

	# Columna derecha: datos y compra
	var right_v = VBoxContainer.new()
	right_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_v.alignment = BoxContainer.ALIGNMENT_CENTER
	right_v.add_theme_constant_override("separation", 8)
	content_h.add_child(right_v)

	var tier_num = int(it.get("tier", 0))
	if tier_num > 0 or role_str != "":
		var m_parts: Array = []
		if tier_num > 0: m_parts.append("GRADO " + str(tier_num))
		if role_str != "": m_parts.append("ROL: " + _role_display_name(role_str))
		var m_lbl = Label.new()
		m_lbl.text = " · ".join(m_parts)
		m_lbl.add_theme_font_size_override("font_size", 13)
		m_lbl.add_theme_color_override("font_color", accent_col)
		right_v.add_child(m_lbl)

	for s in _item_stats(it, cat):
		var sl = Label.new()
		sl.text = s[0]
		sl.add_theme_font_size_override("font_size", 14)
		sl.add_theme_color_override("font_color", s[1])
		right_v.add_child(sl)

	var desc_txt = str(it.get("desc", ""))
	if desc_txt != "":
		var d_lbl = Label.new()
		d_lbl.text = desc_txt
		d_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		d_lbl.add_theme_font_size_override("font_size", 13)
		d_lbl.add_theme_color_override("font_color", ForgedUI.TEXT_SECONDARY)
		right_v.add_child(d_lbl)

	var div = Control.new()
	div.custom_minimum_size = Vector2(0, 8)
	right_v.add_child(div)

	var pr = it.get("prices", {})
	if pr.get("hubs", 0) > 0:
		var b1 = Button.new()
		b1.custom_minimum_size = Vector2(0, 34)
		CurrencyUI.setup_currency_button(b1, "hubs", int(pr["hubs"]), 12, "ADQUIRIR")
		b1.pressed.connect(func():
			close_modal.call()
			_buy_request(cat, it, "hubs")
		)
		right_v.add_child(b1)
	if pr.get("ohcu", 0) > 0:
		var b2 = Button.new()
		b2.custom_minimum_size = Vector2(0, 34)
		CurrencyUI.setup_currency_button(b2, "ohcu", int(pr["ohcu"]), 12, "ADQUIRIR")
		b2.pressed.connect(func():
			close_modal.call()
			_buy_request(cat, it, "ohcu")
		)
		right_v.add_child(b2)

func _render_ammo_shop(parent, grid):
	var bar = HBoxContainer.new(); bar.add_theme_constant_override("separation", 8); parent.add_child(bar); parent.move_child(bar, 1)
	for t in ["laser", "missile", "mine", "melee", "heal", "siphon", "emp", "electron"]:
		var b = Button.new()
		b.text = str(AMMO_TAB_LABELS.get(t, t.to_upper()))
		b.add_theme_font_size_override("font_size", 12)
		_apply_tab_style(b, ammo_sub_tab == t)
		b.pressed.connect(func(): ammo_sub_tab = t; update_ui())
		bar.add_child(b)
	var ammo_base = GameConstants.SHOP_ITEMS.get("ammo", {})
	var items = ammo_base.get(ammo_sub_tab, [])
	var icon_path = str(AMMO_TYPE_ICONS.get(ammo_sub_tab, ""))
	for idx in range(items.size()):
		var it = items[idx]
		if it.get("hidden", false): continue # v620.0: Ojito de visibilidad
		var it_view = it.duplicate()
		it_view["ammo_type"] = ammo_sub_tab
		it_view["tier_index"] = idx
		if icon_path != "" and str(it_view.get("icon", "")) == "":
			it_view["icon"] = icon_path
		_create_shop_card(it_view, "ammo", grid)

func _buy_request(cat, it, cur):
	var price = it["prices"][cur]
	var wallet = inv_main.hubs if cur == "hubs" else inv_main.ohcu
	if wallet < price: 
		inv_main._show_result_modal("FONDOS INSUFICIENTES", "No tienes suficientes " + cur.to_upper() + " para esta operación.")
		return

	var cur_hex = StatColors.hex(CurrencyUI.get_currency_color(cur))
	var msg = "¿Deseas adquirir [color=cyan]" + it["name"] + "[/color] por [color=" + cur_hex + "]" + inv_main._format_val(price) + " " + cur.to_upper() + "[/color]?\n\n"
	msg += _mods_bbcode(it, cat)
	inv_main._show_modal("CONFIRMAR ADQUISICIÓN", msg, func():
		NetworkManager.send_event("buyItem", {"category": cat, "itemId": it["id"], "currency": cur, "amount": 1})
		if AudioManager and AudioManager.has_method("play_ui_buy_craft"):
			AudioManager.play_ui_buy_craft()
	)

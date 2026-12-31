extends Control

# WeaponsTab.gd - SISTEMA DE ARMAMENTO DINÁMICO (v1.0 - Premium AAA)
# Permite asignar dinámicamente las 7 municiones a los slots Q, W, E.

const StatColors = preload("res://scripts/ui/StatColors.gd")

var inv_main = null
var status_lbl = null # v690.0: Etiqueta inferior para mensajes de requisitos en rojo

# Colores y descripciones de las armas para diseño premium
var WEAPONS_DATA = {
	"laser": {
		"name": "LÁSER FRONTAL",
		"desc": "Proyectil de energía continua. Rango medio, daño estable.",
		"color": Color.CYAN,
		"icon": "⚡",
		"icon_path": "res://assets/Municiones/Iconos/laser/Laser.png"
	},
	"missile": {
		"name": "MISIL TÁCTICO",
		"desc": "Misil teleguiado de alta potencia y daño en área.",
		"color": Color(1.0, 0.5, 0.0), # Naranja
		"icon": "🚀",
		"icon_path": "res://assets/Municiones/Iconos/missile/Missile.png"
	},
	"mine": {
		"name": "MINA DE PROXIMIDAD",
		"desc": "Trampa explosiva de alta densidad para control de zona.",
		"color": Color.YELLOW,
		"icon": "💥",
		"icon_path": "res://assets/Municiones/Iconos/mine/Mine.png"
	},
	"melee": {
		"name": "CORTADOR MELEE",
		"desc": "Sierra de plasma a corta distancia para naves ofensivas/tanques.",
		"color": Color.RED,
		"icon": "⚔️",
		"icon_path": "res://assets/Municiones/Iconos/melee/Melee.png"
	},
	"heal": {
		"name": "PROYECTIL CURATIVO",
		"desc": "Soporte táctico. Cura la estructura de la nave aliada seleccionada.",
		"color": Color.GREEN,
		"icon": "💚",
		"icon_path": "res://assets/Municiones/Iconos/heal/Heal.png"
	},
	"siphon": {
		"name": "ROBO DE VIDA",
		"desc": "Drena el escudo y la vida del enemigo para reparar tus sistemas.",
		"color": Color(1.0, 0.0, 1.0), # Púrpura/Rosa
		"icon": "🔮",
		"icon_path": "res://assets/Municiones/Iconos/siphon/Siphon.png"
	},
	"emp": {
		"name": "PULSO EMP",
		"desc": "Desactiva sensores y sistemas enemigos. Silencia habilidades.",
		"color": Color(0.2, 0.5, 1.0), # Azul eléctrico
		"icon": "📡",
		"icon_path": "res://assets/Municiones/Iconos/emp/Emp.png"
	},
	"electron": {
		"name": "ELECTRÓN",
		"desc": "Bomba de energía parabólica. Explota en área y otorga velocidad acumulable al impactar.",
		"color": Color(0.3, 0.7, 1.0), # Celeste eléctrico
		"icon": "⚛️",
		"icon_path": "res://assets/Municiones/Iconos/electron/Electron.png"
	}
}

# === LECTURA DINÁMICA DE STATS DESDE ADMIN DASH (config.json → GameConstants) ===

func _ammo_tier_cfg(w_id: String, t_idx: int) -> Dictionary:
	if not GameConstants:
		return {}
	var ammo_base = GameConstants.SHOP_ITEMS.get("ammo", {})
	var list = ammo_base.get(w_id, [])
	if typeof(list) != TYPE_ARRAY or t_idx < 0 or t_idx >= list.size():
		return {}
	var entry = list[t_idx]
	return entry if typeof(entry) == TYPE_DICTIONARY else {}

# Normaliza TODO tiempo a segundos (nunca mezclar ms y s en la UI del juego)
func _fmt_time_ms(v) -> String:
	var sec = float(v) / 1000.0
	return _fmt_num(sec) + "s"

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

func _ammo_mechanics_text(cfg: Dictionary) -> String:
	var mechs = cfg.get("mechanics", [])
	if typeof(mechs) != TYPE_ARRAY or mechs.is_empty():
		return ""
	var mech_lib = {}
	if GameConstants and typeof(GameConstants.FULL_CONFIG) == TYPE_DICTIONARY:
		mech_lib = GameConstants.FULL_CONFIG.get("ammoMechLib", {})
	if typeof(mech_lib) != TYPE_DICTIONARY:
		mech_lib = {}
	var out := PackedStringArray()
	for m in mechs:
		if typeof(m) != TYPE_DICTIONARY:
			continue
		var mtype = str(m.get("type", ""))
		var minfo = mech_lib.get(mtype, {}) if typeof(mech_lib) == TYPE_DICTIONARY else {}
		if typeof(minfo) != TYPE_DICTIONARY:
			minfo = {}
		var mlabel = str(minfo.get("label", mtype))
		var micon = str(minfo.get("icon", "•"))
		var mfields = minfo.get("fields", [])
		if typeof(mfields) != TYPE_ARRAY:
			mfields = []
		var vals := PackedStringArray()
		for f in mfields:
			if not m.has(f):
				continue
			var fv = m[f]
			match str(f):
				"duration":
					vals.append(_fmt_time_ms(fv))
				"chance":
					vals.append(_fmt_num(fv) + "%")
				"damagePerSecond":
					vals.append(_fmt_num(fv) + "/s")
				"radius":
					vals.append(str(int(fv)))
				"amount", "slowAmount":
					vals.append("-" + str(int(fv)) + " vel.")
				"healPctPvE":
					vals.append("PvE: +" + _fmt_num(fv) + "% vida")
				"healPctVictimPvP":
					vals.append("Aliado PvP: +" + _fmt_num(fv) + "%")
				"healPctAttackerPvP":
					vals.append("Propia PvP: +" + _fmt_num(fv) + "%")
				"siphonPct":
					vals.append("Robo: +" + _fmt_num(fv) + "%")
				"speedBuffPct":
					vals.append("+" + _fmt_num(fv) + "% vel.")
				"speedBuffDurationMs":
					vals.append(_fmt_time_ms(fv))
				"speedBuffMaxStacks":
					vals.append("máx " + str(int(fv)) + " acum.")
				_:
					vals.append(str(fv))
		var line = micon + " " + mlabel
		if not vals.is_empty():
			line += " " + " · ".join(vals)
		out.append(line)
	return " | ".join(out)

# Desglose estructurado de estadísticas para la munición: Base, Modificador (talento/adición) y Total resultante
func _get_ammo_breakdown(w_id: String, t_idx: int) -> Dictionary:
	var cfg = _ammo_tier_cfg(w_id, t_idx)
	var res = {
		"has_data": false,
		"w_id": w_id,
		"t_idx": t_idx,
		"lines": []
	}
	if cfg.is_empty():
		return res
	res.has_data = true

	var p = get_tree().get_first_node_in_group("player")
	var ship_dmg = float(p.base_laser_damage) if (is_instance_valid(p) and "base_laser_damage" in p) else 100.0

	var ts = get_tree().get_first_node_in_group("talent_system")
	var dyn_bonuses: Dictionary = ts.get_dynamic_bonuses() if is_instance_valid(ts) else {}
	var dmg_bonus = dyn_bonuses.get("ammo:" + w_id + ":damage", null)
	var r_bonus = dyn_bonuses.get("ammo:" + w_id + ":range", null)
	var spd_bonus = dyn_bonuses.get("ammo:" + w_id + ":bulletSpeed", null)
	var cd_bonus = dyn_bonuses.get("ammo:" + w_id + ":cooldown", null)

	# 1. Multiplicador de Daño
	if GameConstants:
		var mults = GameConstants.AMMO_MULTIPLIERS.get(w_id, [])
		if typeof(mults) == TYPE_ARRAY and t_idx < mults.size() and mults[t_idx] != null:
			var base_m = float(mults[t_idx])
			var base_dmg = round(ship_dmg * base_m)
			var d_line = ""
			if dmg_bonus:
				var d_val = float(dmg_bonus.get("val", 0.0))
				var total_m = base_m
				if dmg_bonus.get("flat", false):
					total_m += d_val
					var final_dmg = round(ship_dmg * total_m)
					var added_dmg = final_dmg - base_dmg
					d_line = "💥 Daño: %s + %s = %s" % [_fmt_num(base_dmg), _fmt_num(added_dmg), _fmt_num(final_dmg)]
				elif d_val != 0.0:
					total_m = base_m * (1.0 + d_val)
					var final_dmg = round(ship_dmg * total_m)
					var added_dmg = final_dmg - base_dmg
					d_line = "💥 Daño: %s + %s (+%s%%) = %s" % [_fmt_num(base_dmg), _fmt_num(added_dmg), _fmt_num(d_val * 100.0), _fmt_num(final_dmg)]
				else:
					d_line = "💥 Daño: %s (x%s)" % [_fmt_num(base_dmg), _fmt_num(base_m)]
			else:
				d_line = "💥 Daño: %s (x%s)" % [_fmt_num(base_dmg), _fmt_num(base_m)]
			res.lines.append({
				"tag": "dmg",
				"text": d_line,
				"color": StatColors.ATTACK
			})

	# 2. Alcance
	if cfg.has("range"):
		var base_r = float(cfg.range)
		var r_line = ""
		if r_bonus:
			var r_val = float(r_bonus.get("val", 0.0))
			if r_bonus.get("flat", false):
				var total_r = base_r + r_val
				r_line = "🎯 Alcance: %s + %s = %s" % [_fmt_num(base_r), _fmt_num(r_val), _fmt_num(total_r)]
			elif r_val != 0.0:
				var added = base_r * r_val
				var total_r = base_r * (1.0 + r_val)
				r_line = "🎯 Alcance: %s + %s (+%s%%) = %s" % [_fmt_num(base_r), _fmt_num(added), _fmt_num(r_val * 100.0), _fmt_num(total_r)]
			else:
				r_line = "🎯 Alcance: %s" % [_fmt_num(base_r)]
		else:
			r_line = "🎯 Alcance: %s" % [_fmt_num(base_r)]
		res.lines.append({
			"tag": "range",
			"text": r_line,
			"color": StatColors.RANGE
		})

	# 3. Velocidad
	if cfg.has("bulletSpeed"):
		var base_spd = float(cfg.bulletSpeed)
		var s_line = ""
		if spd_bonus:
			var s_val = float(spd_bonus.get("val", 0.0))
			if spd_bonus.get("flat", false):
				var total_spd = base_spd + s_val
				s_line = "⚡ Velocidad: %s + %s = %s" % [_fmt_num(base_spd), _fmt_num(s_val), _fmt_num(total_spd)]
			elif s_val != 0.0:
				var added = base_spd * s_val
				var total_spd = base_spd * (1.0 + s_val)
				s_line = "⚡ Velocidad: %s + %s (+%s%%) = %s" % [_fmt_num(base_spd), _fmt_num(added), _fmt_num(s_val * 100.0), _fmt_num(total_spd)]
			else:
				s_line = "⚡ Velocidad: %s" % [_fmt_num(base_spd)]
		else:
			s_line = "⚡ Velocidad: %s" % [_fmt_num(base_spd)]
		res.lines.append({
			"tag": "speed",
			"text": s_line,
			"color": StatColors.SPEED
		})

	# 4. Cooldown y Cadencia
	if cfg.has("cooldown"):
		var base_cd_ms = float(cfg.cooldown)
		var cd_line = ""
		if cd_bonus:
			var c_val = float(cd_bonus.get("val", 0.0))
			if c_val != 0.0:
				var total_cd_ms = max(50.0, base_cd_ms * (1.0 - abs(c_val)))
				var diff_ms = base_cd_ms - total_cd_ms
				var base_cd_s = _fmt_time_ms(base_cd_ms)
				var total_cd_s = _fmt_time_ms(total_cd_ms)
				cd_line = "⏱️ Recarga: %s - %s (-%s%%) = %s" % [base_cd_s, _fmt_time_ms(diff_ms), _fmt_num(abs(c_val) * 100.0), total_cd_s]
			else:
				cd_line = "⏱️ Recarga: %s" % [_fmt_time_ms(base_cd_ms)]
		else:
			cd_line = "⏱️ Recarga: %s" % [_fmt_time_ms(base_cd_ms)]
		res.lines.append({
			"tag": "cooldown",
			"text": cd_line,
			"color": StatColors.COOLDOWN
		})

	# 5. Canalizado
	if cfg.has("castTimeMs") and int(cfg.castTimeMs) > 0:
		var base_cast_ms = float(cfg.castTimeMs)
		var cast_red = 0.0
		var cast_bonus = dyn_bonuses.get("ammo:" + w_id + ":castTimeMs", null)
		if cast_bonus:
			cast_red += abs(float(cast_bonus.get("val", 0.0)))
		if is_instance_valid(ts) and ts.has_method("get_bonuses"):
			cast_red += abs(float(ts.get_bonuses().get("cast_time_reduction", 0.0)))
		var cast_txt = ""
		if cast_red > 0.001:
			var total_cast_ms = roundf(base_cast_ms * maxf(0.1, 1.0 - cast_red))
			cast_txt = "⏳ Canalizado: %s (-%s%%) = %s" % [_fmt_time_ms(base_cast_ms), _fmt_num(cast_red * 100.0), _fmt_time_ms(total_cast_ms)]
		else:
			cast_txt = "⏳ Canalizado: " + _fmt_time_ms(base_cast_ms)
		res.lines.append({
			"tag": "castTime",
			"text": cast_txt,
			"color": StatColors.COOLDOWN
		})

	# 6. Radio de explosión
	if cfg.has("explosionRadius") and int(cfg.explosionRadius) > 0:
		res.lines.append({
			"tag": "explosionRadius",
			"text": "💣 Radio de explosión: " + str(int(cfg.explosionRadius)),
			"color": StatColors.CRIT
		})

	# 7. Duración en mapa
	if cfg.has("lifetimeMs") and int(cfg.lifetimeMs) > 0:
		res.lines.append({
			"tag": "lifetime",
			"text": "⏳ Duración en mapa: " + _fmt_time_ms(cfg.lifetimeMs),
			"color": StatColors.COOLDOWN
		})

	# 8. Efectos específicos de munición
	match w_id:
		"heal":
			if cfg.has("healPctPvE"):
				res.lines.append({"tag": "heal_pve", "text": "💚 Cura: +" + str(int(cfg.healPctPvE)) + "% del daño como vida (PvE)", "color": StatColors.HEAL})
			if cfg.has("healPctVictimPvP") or cfg.has("healPctAttackerPvP"):
				res.lines.append({"tag": "heal_pvp", "text": "💚 Cura PvP: aliado +" + str(int(cfg.get("healPctVictimPvP", 80))) + "% / atacante +" + str(int(cfg.get("healPctAttackerPvP", 30))) + "%", "color": StatColors.HEAL})
		"siphon":
			if cfg.has("siphonPct"):
				res.lines.append({"tag": "siphon", "text": "🔮 Robo de vida: absorbe +" + str(int(cfg.siphonPct)) + "% del daño infligido", "color": StatColors.SPECIAL})
		"emp":
			if cfg.has("silenceDurationMs"):
				res.lines.append({"tag": "emp", "text": "📡 Silencio EMP: desactiva habilidades por " + _fmt_time_ms(cfg.silenceDurationMs), "color": StatColors.RANGE})
		"melee":
			if cfg.has("slowDurationMs"):
				res.lines.append({"tag": "melee", "text": "⚔️ Ralentización: " + _fmt_time_ms(cfg.slowDurationMs) + " (-" + str(int(cfg.get("slowAmount", 200))) + " vel.)", "color": StatColors.NEGATIVE})
		"electron":
			if cfg.has("speedBuffPct"):
				res.lines.append({"tag": "electron", "text": "⚛️ Buff Velocidad: +" + str(int(cfg.speedBuffPct)) + "% por impacto (" + _fmt_time_ms(cfg.get("speedBuffDurationMs", 3000)) + ", máx " + str(int(cfg.get("speedBuffMaxStacks", 4))) + " acum.)", "color": StatColors.SPEED})

	var mech_text = _ammo_mechanics_text(cfg)
	if mech_text != "":
		res.lines.append({"tag": "mechanics", "text": "⚙️ " + mech_text, "color": Color(0.95, 0.85, 0.55)})

	return res

# Devuelve una línea (o varias) con TODOS los inputs configurados en Admin Dash
func _ammo_stats_text(w_id: String, t_idx: int) -> String:
	var breakdown = _get_ammo_breakdown(w_id, t_idx)
	if not breakdown.has_data or breakdown.lines.is_empty():
		return ""
	var parts := PackedStringArray()
	for l in breakdown.lines:
		parts.append(l["text"])
	return " · ".join(parts)

func _ammo_icon_texture(w_id: String) -> Texture2D:
	var path = str(WEAPONS_DATA.get(w_id, {}).get("icon_path", ""))
	if path.is_empty():
		return null
	return InventoryCache.get_texture(path)

# Icono limpio de munición (sin contenedor SciFiFrame, respetando exactamente la imagen y su marco original)
func _make_unified_ammo_slot(w_id: String, slot_size: float, locked := false, key_text := "") -> Control:
	# Panel como raíz: respeta custom_minimum_size dentro de HBox/VBox de forma fiable
	var root = Panel.new()
	root.name = "AmmoIconSlot"
	root.custom_minimum_size = Vector2(slot_size, slot_size)
	root.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	root.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.clip_contents = false
	root.add_theme_stylebox_override("panel", StyleBoxEmpty.new())

	var cfg = WEAPONS_DATA.get(w_id, {})
	var accent: Color = cfg.get("color", Color(0.0, 0.82, 0.96))
	accent.a = 0.85
	if locked:
		accent = Color(1.0, 0.35, 0.35, 0.85)

	# Icono: FULL_RECT sin márgenes extra ni tinte, igual que en el HUD
	var tex = _ammo_icon_texture(w_id)
	if tex:
		var ammo_icon = TextureRect.new()
		ammo_icon.name = "AmmoIcon"
		ammo_icon.texture = tex
		ammo_icon.layout_mode = 1
		ammo_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ammo_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ammo_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ammo_icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		root.add_child(ammo_icon)
		ammo_icon.anchor_left = 0.0
		ammo_icon.anchor_top = 0.0
		ammo_icon.anchor_right = 1.0
		ammo_icon.anchor_bottom = 1.0
		ammo_icon.offset_left = 0
		ammo_icon.offset_top = 0
		ammo_icon.offset_right = 0
		ammo_icon.offset_bottom = 0
		if locked:
			ammo_icon.modulate = Color(1.0, 1.0, 1.0, 0.55)
	elif w_id != "":
		var fallback = Label.new()
		fallback.text = "🔒" if locked else str(cfg.get("icon", "—"))
		fallback.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		fallback.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		fallback.add_theme_font_size_override("font_size", 18)
		fallback.modulate = accent
		fallback.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(fallback)
		fallback.layout_mode = 1
		fallback.anchor_left = 0.0
		fallback.anchor_top = 0.0
		fallback.anchor_right = 1.0
		fallback.anchor_bottom = 1.0
		fallback.offset_left = 0
		fallback.offset_top = 0
		fallback.offset_right = 0
		fallback.offset_bottom = 0

	# Tecla de atajo (arriba centrada/izquierda, igual que en HUD)
	if key_text != "":
		var key_lbl = Label.new()
		key_lbl.name = "Key"
		key_lbl.text = key_text
		key_lbl.add_theme_font_size_override("font_size", 13)
		key_lbl.add_theme_color_override("font_outline_color", Color.BLACK)
		key_lbl.add_theme_constant_override("outline_size", 3)
		key_lbl.modulate = Color.WHITE if not locked else Color(1, 0.5, 0.5)
		key_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(key_lbl)
		key_lbl.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
		key_lbl.offset_top = 2

	return root

# Helper visual: renderiza las aclaraciones/stats en chips compactos uno al lado del otro
func _build_stats_flow(lines: Array, font_size: int = 9) -> HFlowContainer:
	var flow = HFlowContainer.new()
	flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	flow.add_theme_constant_override("h_separation", 5)
	flow.add_theme_constant_override("v_separation", 4)
	flow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for item in lines:
		var chip = PanelContainer.new()
		chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var c: Color = item["color"]
		var csb = StyleBoxFlat.new()
		csb.bg_color = Color(c.r * 0.14, c.g * 0.14, c.b * 0.16, 0.72)
		csb.border_color = Color(c.r, c.g, c.b, 0.30)
		csb.set_border_width_all(1)
		csb.set_corner_radius_all(4)
		csb.content_margin_left = 6
		csb.content_margin_right = 6
		csb.content_margin_top = 2
		csb.content_margin_bottom = 2
		chip.add_theme_stylebox_override("panel", csb)

		var s_lbl = Label.new()
		s_lbl.text = str(item["text"])
		s_lbl.add_theme_font_size_override("font_size", font_size)
		s_lbl.add_theme_color_override("font_color", c)
		s_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chip.add_child(s_lbl)
		flow.add_child(chip)
	return flow

# Helper visual: botón compacto y estilizado para asignar Q / W
func _style_assign_button(btn: Button, border_col: Color, bg_col: Color, hover_col: Color):
	var sb_n = StyleBoxFlat.new()
	sb_n.bg_color = bg_col
	sb_n.border_color = border_col
	sb_n.set_border_width_all(1)
	sb_n.set_corner_radius_all(5)
	var sb_h = sb_n.duplicate()
	sb_h.bg_color = hover_col
	btn.add_theme_stylebox_override("normal", sb_n)
	btn.add_theme_stylebox_override("hover", sb_h)
	btn.add_theme_stylebox_override("pressed", sb_h)
	btn.add_theme_stylebox_override("disabled", sb_n)

func setup(p_inv_main):
	inv_main = p_inv_main

func update_ui():
	if not inv_main: return
	var root_tab = self
	
	# Limpieza de nodos antiguos
	for n in root_tab.get_children(): 
		root_tab.remove_child(n)
		n.queue_free()
	
	var master_v = VBoxContainer.new()
	master_v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	master_v.offset_top = 8
	master_v.offset_bottom = -8
	master_v.offset_left = 10
	master_v.offset_right = -10
	master_v.add_theme_constant_override("separation", 10)
	root_tab.add_child(master_v)
	
	# 1. Cabecera compacta
	var header = HBoxContainer.new()
	master_v.add_child(header)
	
	var title = Label.new()
	title.text = "CONFIGURACIÓN DE MUNICIÓN DE COMBATE"
	title.add_theme_font_size_override("font_size", 13)
	title.modulate = Color.CYAN
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	
	# Comprobar si está en combate
	var p = get_tree().get_first_node_in_group("player")
	var is_comb = p and p.has_method("is_in_combat") and p.is_in_combat()
	
	if is_comb:
		var comb_warning = Label.new()
		comb_warning.text = "⚠️ SISTEMA BLOQUEADO: EN COMBATE"
		comb_warning.modulate = Color(1.0, 0.35, 0.35)
		comb_warning.add_theme_font_size_override("font_size", 13)
		header.add_child(comb_warning)
		
	# 2. SECCIÓN SUPERIOR: SLOTS EQUIPADOS (Q y W uno al lado del otro, arriba de todo)
	var slots_hdr = Label.new()
	slots_hdr.text = "SLOTS DE ACCESO RÁPIDO HUD (ACTIVOS)"
	slots_hdr.add_theme_font_size_override("font_size", 12)
	slots_hdr.modulate = Color(0.7, 0.82, 0.94, 0.78)
	master_v.add_child(slots_hdr)

	# Precalcular breakdowns una sola vez por render (evita recalcular los slots equipados dos veces)
	var breakdowns_cache: Dictionary = {}
	if is_instance_valid(p):
		for w_id in WEAPONS_DATA:
			var t_idx = int(p.selected_ammo.get(w_id, 0))
			breakdowns_cache[w_id] = _get_ammo_breakdown(w_id, t_idx)

	var slots_row = HBoxContainer.new()
	slots_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slots_row.add_theme_constant_override("separation", 12)
	master_v.add_child(slots_row)
	
	_render_equipped_slots(slots_row, p, is_comb, breakdowns_cache)
	
	master_v.add_child(HSeparator.new())
	
	# 3. SECCIÓN INFERIOR: BIBLIOTECA DE MUNICIONES EN GRILLA DE 2 COLUMNAS
	var lib_title = Label.new()
	lib_title.text = "TECNOLOGÍAS DE MUNICIÓN DISPONIBLES"
	lib_title.add_theme_font_size_override("font_size", 12)
	lib_title.modulate = Color(0.7, 0.82, 0.94, 0.78)
	master_v.add_child(lib_title)
	
	var scroll = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	master_v.add_child(scroll)
	
	var grid = GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 10)
	scroll.add_child(grid)
	
	_render_weapons_library(grid, p, is_comb, breakdowns_cache)
	
	# v690.0: Zona de mensajes de requisitos (rojo) al pie del panel
	status_lbl = Label.new()
	status_lbl.name = "StatusLabel"
	status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_lbl.add_theme_font_size_override("font_size", 13)
	status_lbl.custom_minimum_size = Vector2(0, 18)
	status_lbl.modulate = Color(1.0, 0.35, 0.35)
	master_v.add_child(status_lbl)

func _render_equipped_slots(parent, p, is_comb, breakdowns_cache: Dictionary = {}):
	if not p or not p.get("ammo_slots"): return
	
	var keys = ["Q", "W"]
	for i in range(min(2, p.ammo_slots.size())):
		var w_id = p.ammo_slots[i]
		var is_empty = (w_id == "" or w_id == null)
		var w_cfg = WEAPONS_DATA.get(w_id, {"name": "", "desc": "", "color": Color(0.4, 0.4, 0.4, 0.5), "icon": "—"})
		var col: Color = w_cfg["color"]
		
		var t_idx = p.selected_ammo.get(w_id, 0) if not is_empty else 0
		
		var slot_panel = PanelContainer.new()
		slot_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slot_panel.custom_minimum_size = Vector2(0, 82)
		parent.add_child(slot_panel)
		
		var sb = StyleBoxFlat.new()
		sb.bg_color = Color(col.r * 0.08, col.g * 0.08, col.b * 0.11, 0.90) if not is_empty else Color(0.02, 0.03, 0.06, 0.72)
		sb.border_width_left = 3
		sb.border_width_top = 1
		sb.border_width_right = 1
		sb.border_width_bottom = 1
		sb.border_color = Color(col.r, col.g, col.b, 0.75) if not is_empty else Color(1, 1, 1, 0.12)
		sb.set_corner_radius_all(8)
		sb.content_margin_left = 10
		sb.content_margin_right = 10
		sb.content_margin_top = 8
		sb.content_margin_bottom = 8
		slot_panel.add_theme_stylebox_override("panel", sb)
		
		var hb = HBoxContainer.new()
		hb.add_theme_constant_override("separation", 12)
		slot_panel.add_child(hb)
		
		# Icono limpio con la tecla Q / W
		var icon_slot = _make_unified_ammo_slot(
			"" if is_empty else w_id,
			58.0,
			false,
			keys[i]
		)
		hb.add_child(icon_slot)
		
		if is_empty:
			var empty_v = VBoxContainer.new()
			empty_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			empty_v.alignment = BoxContainer.ALIGNMENT_CENTER
			hb.add_child(empty_v)

			var empty_lbl = Label.new()
			empty_lbl.text = "SLOT %s VACÍO" % keys[i]
			empty_lbl.add_theme_font_size_override("font_size", 13)
			empty_lbl.modulate = Color(1, 1, 1, 0.35)
			empty_v.add_child(empty_lbl)
		else:
			var details_v = VBoxContainer.new()
			details_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			details_v.alignment = BoxContainer.ALIGNMENT_CENTER
			details_v.add_theme_constant_override("separation", 5)
			hb.add_child(details_v)

			var top_row = HBoxContainer.new()
			top_row.add_theme_constant_override("separation", 8)
			details_v.add_child(top_row)
			
			var name_lbl = Label.new()
			name_lbl.text = w_cfg["name"]
			name_lbl.add_theme_font_size_override("font_size", 14)
			name_lbl.modulate = col
			name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			top_row.add_child(name_lbl)
			
			var slot_tag = Label.new()
			slot_tag.text = "ACTIVO EN [%s]" % keys[i]
			slot_tag.add_theme_font_size_override("font_size", 13)
			slot_tag.modulate = Color(0.35, 0.95, 0.65, 0.9)
			top_row.add_child(slot_tag)

			# Aclaraciones/stats en chips horizontales uno al lado del otro
			var breakdown = breakdowns_cache.get(w_id, _get_ammo_breakdown(w_id, int(t_idx)))
			if breakdown.has_data and not breakdown.lines.is_empty():
				var stats_flow = _build_stats_flow(breakdown.lines, 8)
				stats_flow.name = "EqStatsContainer"
				details_v.add_child(stats_flow)

		if is_comb:
			slot_panel.modulate.a = 0.55

func _render_weapons_library(grid, p, is_comb, breakdowns_cache: Dictionary = {}):
	if not p: return
	
	var keys = ["Q", "W"]
	var slot_count = min(2, p.ammo_slots.size())
	
	for w_id in WEAPONS_DATA:
		var w_cfg = WEAPONS_DATA[w_id]
		var col: Color = w_cfg["color"]
		
		# v690.0: Validar requisitos del tier actualmente seleccionado para este tipo de munición
		var t_idx = int(p.selected_ammo.get(w_id, 0))
		var locked := false
		var lock_msg := ""
		if NetworkManager and NetworkManager.has_method("check_equip_requirements"):
			var req_check = NetworkManager.check_equip_requirements("", "", w_id, t_idx)
			locked = not req_check.get("ok", true)
			lock_msg = str(req_check.get("msg", "REQUISITOS NO CUMPLIDOS"))
		
		# v690.1: Índice del slot donde ya está equipada esta munición (-1 si no está)
		var equipped_slot_idx := -1
		for j in range(slot_count):
			if p.ammo_slots[j] == w_id:
				equipped_slot_idx = j
				break
		
		var card = PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(card)
		
		var sb = StyleBoxFlat.new()
		if equipped_slot_idx >= 0:
			sb.bg_color = Color(col.r * 0.10, col.g * 0.10, col.b * 0.12, 0.90)
			sb.border_color = Color(col.r, col.g, col.b, 0.80)
		elif locked:
			sb.bg_color = Color(0.04, 0.03, 0.05, 0.72)
			sb.border_color = Color(1.0, 0.35, 0.35, 0.35)
		else:
			sb.bg_color = Color(0.03, 0.05, 0.09, 0.86)
			sb.border_color = Color(col.r, col.g, col.b, 0.42)
		sb.border_width_left = 3
		sb.border_width_top = 1
		sb.border_width_right = 1
		sb.border_width_bottom = 1
		sb.set_corner_radius_all(8)
		sb.content_margin_left = 10
		sb.content_margin_top = 8
		sb.content_margin_right = 10
		sb.content_margin_bottom = 8
		card.add_theme_stylebox_override("panel", sb)
		
		var card_v = VBoxContainer.new()
		card_v.add_theme_constant_override("separation", 7)
		card.add_child(card_v)
		
		# Fila superior: Icono + Nombre/Desc + Botones Q / W compactos
		var top_h = HBoxContainer.new()
		top_h.add_theme_constant_override("separation", 10)
		card_v.add_child(top_h)
		
		var icon_slot = _make_unified_ammo_slot(w_id, 52.0, locked, "")
		top_h.add_child(icon_slot)
		
		var info_v = VBoxContainer.new()
		info_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info_v.alignment = BoxContainer.ALIGNMENT_CENTER
		info_v.add_theme_constant_override("separation", 2)
		top_h.add_child(info_v)
		
		var title_h = HBoxContainer.new()
		title_h.add_theme_constant_override("separation", 6)
		info_v.add_child(title_h)
		
		if locked:
			var lock_icon = Label.new()
			lock_icon.text = "🔒"
			lock_icon.add_theme_font_size_override("font_size", 13)
			lock_icon.add_theme_color_override("font_outline_color", Color.BLACK)
			lock_icon.add_theme_constant_override("outline_size", 2)
			lock_icon.modulate = Color(1.0, 0.35, 0.35)
			title_h.add_child(lock_icon)
		
		var name_lbl = Label.new()
		name_lbl.text = w_cfg["name"]
		name_lbl.add_theme_font_size_override("font_size", 14)
		name_lbl.modulate = col
		title_h.add_child(name_lbl)
		
		var desc_lbl = StatColors.create_desc_label(str(w_cfg["desc"]), 9, Color(0.82, 0.87, 0.94, 0.82))
		info_v.add_child(desc_lbl)
		
		# Botones Q / W compactos y centrados verticalmente (no estirados)
		var btn_h = HBoxContainer.new()
		btn_h.alignment = BoxContainer.ALIGNMENT_CENTER
		btn_h.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		btn_h.add_theme_constant_override("separation", 5)
		top_h.add_child(btn_h)
		
		for i in range(slot_count):
			var btn = Button.new()
			btn.custom_minimum_size = Vector2(34, 30)
			btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			btn.add_theme_font_size_override("font_size", 13)
			
			if equipped_slot_idx == i:
				btn.text = "✔"
				btn.add_theme_color_override("font_color", Color(0.2, 1.0, 0.45))
				_style_assign_button(btn, Color(0.2, 0.95, 0.45, 0.85), Color(0.06, 0.24, 0.12, 0.9), Color(0.06, 0.24, 0.12, 0.9))
				btn.mouse_filter = Control.MOUSE_FILTER_IGNORE
			elif equipped_slot_idx >= 0:
				btn.text = "✕"
				btn.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.3))
				_style_assign_button(btn, Color(1, 1, 1, 0.10), Color(0.05, 0.06, 0.09, 0.55), Color(0.05, 0.06, 0.09, 0.55))
				btn.disabled = true
				btn.tooltip_text = "YA EQUIPADA EN SLOT " + keys[equipped_slot_idx]
			elif locked:
				btn.text = "🔒"
				btn.disabled = true
				_style_assign_button(btn, Color(1.0, 0.35, 0.35, 0.35), Color(0.14, 0.04, 0.05, 0.65), Color(0.14, 0.04, 0.05, 0.65))
				btn.tooltip_text = "MUNICIÓN BLOQUEADA: " + lock_msg
			else:
				if is_comb:
					btn.disabled = true
				btn.text = keys[i]
				btn.add_theme_color_override("font_color", Color(0.88, 0.96, 1.0))
				_style_assign_button(btn, Color(col.r, col.g, col.b, 0.65), Color(0.06, 0.10, 0.16, 0.92), Color(col.r * 0.28, col.g * 0.28, col.b * 0.32, 0.95))
				btn.pressed.connect(_on_equip_pressed.bind(i, w_id))
			
			btn_h.add_child(btn)
		
		# Fila inferior: aclaraciones/stats en chips compactos una al lado de la otra
		var breakdown = breakdowns_cache.get(w_id, _get_ammo_breakdown(w_id, t_idx))
		if breakdown.has_data and not breakdown.lines.is_empty():
			var stats_flow = _build_stats_flow(breakdown.lines, 9)
			stats_flow.name = "StatsContainer"
			card_v.add_child(stats_flow)

		# Aviso rojo de requisito faltante si está bloqueada
		if locked:
			var lock_lbl = Label.new()
			lock_lbl.text = "🔒 BLOQUEADA: " + lock_msg
			lock_lbl.add_theme_font_size_override("font_size", 13)
			lock_lbl.modulate = Color(1.0, 0.35, 0.35)
			card_v.add_child(lock_lbl)

func _on_equip_pressed(slot_idx: int, ammo_type: String):
	print("[WEAPONS-TAB] Intentando equipar munición: ", ammo_type, " en slot ", slot_idx)
	var p = get_tree().get_first_node_in_group("player")
	if not p:
		print("[WEAPONS-TAB] Error: No se encontró el nodo del jugador.")
		return
	
	if p.has_method("is_in_combat") and p.is_in_combat():
		print("[WEAPONS-TAB] Cancelado: El jugador está en combate.")
		return
	
	# v690.1: Cada munición solo puede equiparse una vez (no repetir en 2 slots)
	if ammo_type in p.ammo_slots:
		_show_status("⚠️ " + WEAPONS_DATA.get(ammo_type, {}).get("name", ammo_type.to_upper()) + " YA ESTÁ EQUIPADA EN OTRO SLOT")
		print("[WEAPONS-TAB] Cancelado: munición ya equipada en otro slot.")
		return
	
	# v690.0: Validar requisitos (nivel, misión, desbloqueo, esferas) del tier seleccionado
	if NetworkManager and NetworkManager.has_method("check_equip_requirements"):
		var tier = int(p.selected_ammo.get(ammo_type, 0))
		var req_check = NetworkManager.check_equip_requirements("", "", ammo_type, tier)
		if not req_check.get("ok", true):
			_show_status("🔒 MUNICIÓN BLOQUEADA: " + str(req_check.get("msg", "REQUISITOS NO CUMPLIDOS")))
			print("[WEAPONS-TAB] Cancelado por requisitos: ", req_check.get("msg", ""))
			return
		
	if p.has_method("set_ammo_slot"):
		print("[WEAPONS-TAB] Llamando a set_ammo_slot en Player.")
		p.set_ammo_slot(slot_idx, ammo_type)
		AudioManager.play_sfx("ui_click")
		_show_status("")
		update_ui()
	else:
		print("[WEAPONS-TAB] Error: El jugador no tiene el método set_ammo_slot.")

# v690.0: Mensaje inferior del panel (rojo por defecto)
func _show_status(p_text: String, p_color := Color(1.0, 0.35, 0.35)):
	if is_instance_valid(status_lbl):
		status_lbl.text = p_text
		status_lbl.modulate = p_color
		if p_text != "":
			var lbl = status_lbl
			var tw_status = lbl.create_tween()
			tw_status.tween_interval(5.0)
			tw_status.tween_callback(func():
				if is_instance_valid(lbl):
					lbl.text = ""
			)
	else:
		print("[WEAPONS-TAB] " + p_text)

func _format_val(v):
	var s = str(int(v))
	var r = ""
	var c = 0
	for i in range(s.length()-1,-1,-1):
		r = s[i] + r
		c += 1
		if c == 3 and i != 0:
			r = "." + r
			c = 0
	return r

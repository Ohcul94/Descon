extends Control

# EstadisticasTab.gd - Panel completo de estadísticas del jugador
# Muestra base de nave, modificadores de equipamiento, esferas, talentos y stats finales.

var inv_main = null

# Actualización parcial (sin reconstruir todo el menú)
var _built = false
var _structure_sig = ""
var _status_tick = 0.0
var _speed_tick = 0.0
var _content_v = null
var _equip_box = null
var _last_equip_sig = ""
var _status_box = null
var _lbl_hp = null
var _lbl_shield = null
var _lbl_speed = null
var _lbl_dmg = null
var _lbl_heal = null
var _lbl_vision = null
var _lbl_hp_regen = null
var _lbl_sh_regen = null
var _lbl_level = null
var _exp_bar: ProgressBar = null
var _exp_lbl = null

func setup(p_inv_main):
	inv_main = p_inv_main
	set_process(true)
	if NetworkManager:
		if not NetworkManager.inventory_data.is_connected(_on_live_stats_event):
			NetworkManager.inventory_data.connect(_on_live_stats_event)
		if not NetworkManager.player_stat_sync.is_connected(_on_live_stats_event):
			NetworkManager.player_stat_sync.connect(_on_live_stats_event)
		if not NetworkManager.ship_equip_data.is_connected(_on_live_stats_event):
			NetworkManager.ship_equip_data.connect(_on_live_stats_event)

func _on_live_stats_event(_d = null):
	if not is_visible_in_tree():
		return
	call_deferred("update_ui")

func update_ui():
	if not inv_main: return
	var player = get_tree().get_first_node_in_group("player")
	if not is_instance_valid(player):
		_invalidate()
		var err = Label.new()
		err.text = "ESPERANDO CONEXIÓN CON EL PILOTO..."
		err.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		err.modulate = Color.CYAN
		err.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
		add_child(err)
		return

	var sig = _structure_signature(player)
	if not _built or sig != _structure_sig:
		_rebuild_full(player, sig)
	else:
		_refresh_values(player)

func _force_rebuild():
	_built = false
	update_ui()

func _process(delta):
	if not is_visible_in_tree() or not _built:
		return
	var player = get_tree().get_first_node_in_group("player")
	if not is_instance_valid(player):
		return
	_speed_tick += delta
	if _speed_tick >= 0.1:
		_speed_tick = 0.0
		if is_instance_valid(_lbl_speed):
			var spd_val = float(player.get_effective_move_speed()) if player.has_method("get_effective_move_speed") else float(player.get("speed") if player.get("speed") != null else 0.0)
			var spd_state = _get_speed_display_state(player, spd_val)
			_lbl_speed.text = _fmt_final(spd_state.speed, 0.0)
			_lbl_speed.modulate = spd_state.color
	_status_tick += delta
	if _status_tick >= 1.0:
		_status_tick = 0.0
		# Solo secciones con timers vivos (evita parpadeo de munición)
		if is_instance_valid(_status_box):
			_clear_children(_status_box)
			_add_status_effects(_status_box, player)

func _invalidate():
	_built = false
	_structure_sig = ""
	_last_equip_sig = ""
	_content_v = null
	_equip_box = null
	_status_box = null
	_lbl_hp = null
	_lbl_shield = null
	_lbl_speed = null
	_lbl_dmg = null
	_lbl_heal = null
	_lbl_vision = null
	_lbl_hp_regen = null
	_lbl_sh_regen = null
	_lbl_level = null
	_exp_bar = null
	_exp_lbl = null
	for n in get_children():
		remove_child(n)
		n.queue_free()

func _structure_signature(player) -> String:
	var parts = [str(player.current_ship_id)]
	var sm = player.get_node_or_null("SpheresManager")
	if is_instance_valid(sm):
		for sd in sm.spheres_data:
			var sph = sd.get("sphere")
			if typeof(sph) == TYPE_DICTIONARY:
				parts.append(str(sph.get("id", "")))
	var ts = get_tree().get_first_node_in_group("talent_system")
	if is_instance_valid(ts):
		parts.append(str(ts.get_bonuses()))
		parts.append(str(ts.get_talent_unlocks()))
		parts.append(str(ts.get_dynamic_bonuses()))
	return "|".join(parts)

func _rebuild_full(player, sig: String):
	var last_scroll_v = -1
	var prev_scroll = _find_scroll_container()
	if prev_scroll:
		last_scroll_v = prev_scroll.scroll_vertical

	_invalidate()
	_build_ui(player)
	_structure_sig = sig
	_built = true

	if last_scroll_v >= 0:
		var scroll = _find_scroll_container()
		if scroll:
			scroll.scroll_vertical = last_scroll_v
			scroll.set_deferred("scroll_vertical", last_scroll_v)

func _refresh_values(player):
	if not _built or not is_instance_valid(_content_v):
		_built = false
		update_ui()
		return

	var ship_base = _get_ship_base(player)
	var equip_mods = _get_equipment_modifiers(player)
	var sphere_mods = _get_sphere_modifiers(player)
	var talent_bonuses = _get_talent_bonuses(player)
	var final_stats = _calculate_final(player, ship_base, equip_mods, sphere_mods, talent_bonuses)

	if is_instance_valid(_lbl_hp):
		_lbl_hp.text = _fmt_final(final_stats.hp, player.current_hp)
	if is_instance_valid(_lbl_shield):
		_lbl_shield.text = _fmt_final(final_stats.shield, player.current_shield)
	if is_instance_valid(_lbl_speed):
		var spd_state = _get_speed_display_state(player, final_stats.speed)
		_lbl_speed.text = _fmt_final(spd_state.speed, 0.0)
		_lbl_speed.modulate = spd_state.color
	if is_instance_valid(_lbl_dmg):
		_lbl_dmg.text = _fmt_final(final_stats.damage, 0.0)
	if is_instance_valid(_lbl_heal):
		_lbl_heal.text = _fmt_heal_bonus(final_stats.heal_pct, final_stats.heal_flat)
	if is_instance_valid(_lbl_vision):
		_lbl_vision.text = _format_number(final_stats.vision)
	if is_instance_valid(_lbl_hp_regen):
		_lbl_hp_regen.text = _format_number(player.hp_regen)
	if is_instance_valid(_lbl_sh_regen):
		_lbl_sh_regen.text = _format_number(player.sh_regen)
	if is_instance_valid(_lbl_level):
		_lbl_level.text = str(player.level)
	_update_exp_refs(player)

	if is_instance_valid(_equip_box):
		var eq_sig = str(player.equipped)
		if eq_sig != _last_equip_sig:
			_last_equip_sig = eq_sig
			_clear_children(_equip_box)
			_populate_equipment_section(_equip_box, equip_mods)

	if is_instance_valid(_status_box):
		_clear_children(_status_box)
		_add_status_effects(_status_box, player)

func _update_exp_refs(player):
	if not is_instance_valid(_exp_lbl):
		return
	var next_exp = floor(1000.0 * pow(max(1, player.level), 1.5))
	var pct = clamp((player.current_exp / next_exp) * 100.0, 0.0, 100.0) if next_exp > 0 else 0.0
	_exp_lbl.text = str(int(pct)) + "% (" + _format_number(player.current_exp) + " / " + _format_number(next_exp) + ")"
	if is_instance_valid(_exp_bar):
		_exp_bar.value = pct

func _clear_children(c):
	if not is_instance_valid(c):
		return
	for n in c.get_children():
		c.remove_child(n)
		n.queue_free()

func _fmt_heal_bonus(heal_pct: float, heal_flat: float) -> String:
	var pct_num = roundi(heal_pct * 100.0)
	var flat_num = roundi(heal_flat)
	var parts: Array = []
	if pct_num != 0:
		parts.append(("+" if pct_num > 0 else "") + str(pct_num) + "%")
	if flat_num != 0:
		parts.append(("+" if flat_num > 0 else "") + str(flat_num) + " fijo")
	if parts.is_empty():
		return "0%"
	return " ".join(parts)

func _fmt_final(final_val: float, current_val: float) -> String:
	if current_val > 0.0:
		return _format_number(current_val) + " / " + _format_number(final_val)
	return _format_number(final_val)

func _find_scroll_container() -> ScrollContainer:
	var master = get_node_or_null("StatsMasterVBox")
	if not master:
		return null
	for n in master.get_children():
		if n is ScrollContainer:
			return n
	return null

func _populate_equipment_section(parent, equip_mods):
	# Weapons
	if equip_mods.weapons.size() > 0:
		_add_sub_header(parent, "🔫 Armas Equipadas", Color(1.0, 0.4, 0.3))
		for w in equip_mods.weapons:
			_add_item_mod_row(parent, w.name, "Daño", w.base_dmg, "+")
			if w.get("dmg_mod", 0.0) != 0.0:
				_add_item_mod_row(parent, "", "Daño Mod", w.dmg_mod, "+" if w.dmg_mod > 0 else "", w.dmg_mod_flat)
			if w.hp_mod != 0.0:
				_add_item_mod_row(parent, "", "HP Mod", w.hp_mod, "+" if w.hp_mod > 0 else "", w.hp_mod_flat)
			if w.get("shield_mod", 0.0) != 0.0:
				_add_item_mod_row(parent, "", "Escudo Mod", w.shield_mod, "+" if w.shield_mod > 0 else "", w.shield_mod_flat)
			if w.speed_mod != 0.0:
				_add_item_mod_row(parent, "", "Vel. Mod", w.speed_mod, "+" if w.speed_mod > 0 else "", w.speed_mod_flat)

	# Shields
	if equip_mods.shields.size() > 0:
		_add_sub_header(parent, "🛡️ Escudos Equipados", Color(0.3, 0.7, 1.0))
		for s in equip_mods.shields:
			_add_item_mod_row(parent, s.name, "Escudo", s.base_val, "+")
			if s.get("dmg_mod", 0.0) != 0.0:
				_add_item_mod_row(parent, "", "Daño Mod", s.dmg_mod, "+" if s.dmg_mod > 0 else "", s.dmg_mod_flat)
			if s.hp_mod != 0.0:
				_add_item_mod_row(parent, "", "HP Mod", s.hp_mod, "+" if s.hp_mod > 0 else "", s.hp_mod_flat)
			if s.get("shield_mod", 0.0) != 0.0:
				_add_item_mod_row(parent, "", "Escudo Mod", s.shield_mod, "+" if s.shield_mod > 0 else "", s.shield_mod_flat)
			if s.speed_mod != 0.0:
				_add_item_mod_row(parent, "", "Vel. Mod", s.speed_mod, "+" if s.speed_mod > 0 else "", s.speed_mod_flat)

	# Engines
	if equip_mods.engines.size() > 0:
		_add_sub_header(parent, "🚀 Motores Equipados", Color(1.0, 0.8, 0.0))
		for e in equip_mods.engines:
			_add_item_mod_row(parent, e.name, "Velocidad", e.base_val, "+")
			if e.get("dmg_mod", 0.0) != 0.0:
				_add_item_mod_row(parent, "", "Daño Mod", e.dmg_mod, "+" if e.dmg_mod > 0 else "", e.dmg_mod_flat)
			if e.shield_mod != 0.0:
				_add_item_mod_row(parent, "", "Escudo Mod", e.shield_mod, "+" if e.shield_mod > 0 else "", e.shield_mod_flat)
			if e.hp_mod != 0.0:
				_add_item_mod_row(parent, "", "HP Mod", e.hp_mod, "+" if e.hp_mod > 0 else "", e.hp_mod_flat)
			if e.get("speed_mod", 0.0) != 0.0:
				_add_item_mod_row(parent, "", "Vel. Mod", e.speed_mod, "+" if e.speed_mod > 0 else "", e.speed_mod_flat)

	# Extras
	if equip_mods.extras.size() > 0:
		_add_sub_header(parent, "🔧 Extras Equipados", Color(0.8, 0.5, 1.0))
		for x in equip_mods.extras:
			_add_item_mod_row(parent, x.name, "HP Base", x.base_val, "+")

	# Totales de equipamiento
	if equip_mods.total_hp != 0.0 or equip_mods.hp_mod_pct != 0.0 \
			or equip_mods.total_shield != 0.0 or equip_mods.shield_mod_pct != 0.0 \
			or equip_mods.total_speed != 0.0 or equip_mods.speed_mod_pct != 0.0 \
			or equip_mods.total_dmg != 0.0 or equip_mods.get("dmg_mod_pct", 0.0) != 0.0:
		_add_separator(parent)
		_add_sub_header(parent, "📊 TOTAL Equipamiento", Color(1.0, 0.85, 0.3))
		if equip_mods.total_hp != 0.0 or equip_mods.hp_mod_pct != 0.0:
			_add_mod_summary(parent, "HP Equip", equip_mods.total_hp, equip_mods.hp_mod_pct)
		if equip_mods.total_shield != 0.0 or equip_mods.shield_mod_pct != 0.0:
			_add_mod_summary(parent, "Escudo Equip", equip_mods.total_shield, equip_mods.shield_mod_pct)
		if equip_mods.total_speed != 0.0 or equip_mods.speed_mod_pct != 0.0:
			_add_mod_summary(parent, "Vel. Equip", equip_mods.total_speed, equip_mods.speed_mod_pct)
		if equip_mods.total_dmg != 0.0 or equip_mods.get("dmg_mod_pct", 0.0) != 0.0:
			_add_mod_summary(parent, "Daño Equip", equip_mods.total_dmg, equip_mods.get("dmg_mod_pct", 0.0))

func _build_ui(player):
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP

	var master_v = VBoxContainer.new()
	master_v.name = "StatsMasterVBox"
	master_v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	master_v.add_theme_constant_override("separation", 6)
	master_v.mouse_filter = Control.MOUSE_FILTER_PASS
	master_v.clip_contents = true
	add_child(master_v)

	# Header
	var header = HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	master_v.add_child(header)

	var title_lbl = Label.new()
	title_lbl.text = "📊 CENTRO DE ESTADÍSTICAS DEL PILOTO"
	title_lbl.add_theme_font_size_override("font_size", 12)
	title_lbl.modulate = Color(0, 0.82, 1)
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_lbl.clip_text = true
	header.add_child(title_lbl)

	var refresh_btn = Button.new()
	refresh_btn.text = "🔄 REFRESCAR"
	refresh_btn.add_theme_font_size_override("font_size", 11)
	refresh_btn.custom_minimum_size = Vector2(96, 26)
	refresh_btn.pressed.connect(func(): _force_rebuild())
	header.add_child(refresh_btn)

	# Scroll principal
	var scroll = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.mouse_filter = Control.MOUSE_FILTER_PASS
	master_v.add_child(scroll)

	var content_v = VBoxContainer.new()
	content_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content_v.add_theme_constant_override("separation", 8)
	content_v.mouse_filter = Control.MOUSE_FILTER_PASS
	scroll.add_child(content_v)
	_content_v = content_v

	# Recopilar datos
	var ship_base = _get_ship_base(player)
	var equip_mods = _get_equipment_modifiers(player)
	var sphere_mods = _get_sphere_modifiers(player)
	var talent_bonuses = _get_talent_bonuses(player)
	var final_stats = _calculate_final(player, ship_base, equip_mods, sphere_mods, talent_bonuses)

	# ═══ SECCIÓN 1: STATS FINALES (PRIMERO - Lo más importante) ═══
	_add_section_header(content_v, "📈 STATS FINALES CALCULADOS", Color(0.0, 1.0, 0.5))

	_lbl_hp = _add_final_stat_row(content_v, "❤️ Vida Máxima", final_stats.hp, player.current_hp, Color(0.2, 1.0, 0.3))
	_lbl_shield = _add_final_stat_row(content_v, "🛡️ Escudo Máximo", final_stats.shield, player.current_shield, Color(0.3, 0.7, 1.0))
	var spd_state = _get_speed_display_state(player, final_stats.speed)
	_lbl_speed = _add_final_stat_row(content_v, "🚀 Velocidad Final", spd_state.speed, 0.0, spd_state.color)
	_lbl_dmg = _add_final_stat_row(content_v, "💥 Daño", final_stats.damage, 0.0, Color(1.0, 0.3, 0.2))
	_lbl_heal = _add_info_row(content_v, "💚 Bonus de Curación", _fmt_heal_bonus(final_stats.heal_pct, final_stats.heal_flat), Color(0.3, 1.0, 0.6))
	_lbl_vision = _add_stat_row(content_v, "👁️ Rango de Visión", final_stats.vision, Color(0.6, 0.6, 0.8))

	_add_separator(content_v)
	_add_sub_header(content_v, "🔧 Regeneración", Color(0.4, 0.8, 0.6))
	_lbl_hp_regen = _add_stat_row(content_v, "Regen. de Vida", player.hp_regen, Color(0.2, 1.0, 0.3))
	_lbl_sh_regen = _add_stat_row(content_v, "Regen. de Escudo", player.sh_regen, Color(0.3, 0.7, 1.0))

	# ═══ SECCIÓN 2: NAVE ACTUAL ═══
	_add_section_header(content_v, "🚀 NAVE ACTUAL", Color(0, 0.82, 1))
	var ship_name = _get_ship_name(player.current_ship_id)
	_add_info_row(content_v, "Modelo", ship_name, Color.WHITE)
	_add_info_row(content_v, "ID", str(player.current_ship_id), Color.GRAY)
	_lbl_level = _add_info_row(content_v, "Nivel", str(player.level), Color(0.3, 1.0, 0.5))
	_add_exp_bar(content_v, player)

	# ═══ SECCIÓN 3: STATS BASE DE NAVE ═══
	_add_section_header(content_v, "📐 STATS BASE (Nave)", Color(0.0, 0.9, 0.7))
	_add_stat_row(content_v, "HP Base", ship_base.hp, Color(0.2, 1.0, 0.3))
	_add_stat_row(content_v, "Escudo Base", ship_base.shield, Color(0.3, 0.7, 1.0))
	_add_stat_row(content_v, "Velocidad Base", ship_base.speed, Color(1.0, 0.9, 0.2))
	_add_stat_row(content_v, "Daño Base", ship_base.base_dmg, Color(1.0, 0.3, 0.2))
	_add_stat_row(content_v, "Visión", ship_base.vision, Color(0.6, 0.6, 0.8))

	# ═══ SECCIÓN 4: MODIFICADORES DE EQUIPAMIENTO ═══
	_add_section_header(content_v, "⚙️ MODIFICADORES DE EQUIPAMIENTO", Color(1.0, 0.6, 0.0))
	_equip_box = VBoxContainer.new()
	_equip_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_equip_box.add_theme_constant_override("separation", 4)
	content_v.add_child(_equip_box)
	_last_equip_sig = str(player.equipped)
	_populate_equipment_section(_equip_box, equip_mods)

	# ═══ SECCIÓN 5: MODIFICADORES DE ESFERAS ═══
	_add_section_header(content_v, "🔮 MODIFICADORES DE ESFERAS", Color(0.8, 0.3, 1.0))
	var sm = player.get_node_or_null("SpheresManager")
	var config_spheres_display = []
	if NetworkManager and NetworkManager.server_config:
		config_spheres_display = NetworkManager.server_config.get("shopItems", {}).get("spheres", [])
	if is_instance_valid(sm):
		var has_any_sphere = false
		for i in range(min(sm.spheres_data.size(), 4)):
			var sd = sm.spheres_data[i]
			var sphere = sd.get("sphere")
			if sphere != null and typeof(sphere) == TYPE_DICTIONARY:
				has_any_sphere = true
				var s_name = str(sphere.get("name", sphere.get("id", "Esfera " + str(i + 1))))
				var s_color = str(sphere.get("type", sphere.get("sphereColor", "Desconocido")))
				_add_info_row(content_v, "Slot " + str(i + 1), s_name + " (" + s_color + ")", Color(0.8, 0.5, 1.0))
				# Buscar stats en la config maestra (mismo lookup que _get_sphere_modifiers)
				var sphere_id = str(sphere.get("id", ""))
				var master_stats_display = {}
				for ms in config_spheres_display:
					if str(ms.get("id", "")) == sphere_id:
						master_stats_display = ms.get("stats", {})
						break
				if master_stats_display.is_empty():
					master_stats_display = sphere.get("stats", {})
				# Mostrar cada stat de la esfera
				if typeof(master_stats_display) == TYPE_DICTIONARY:
					for key in master_stats_display:
						_add_stat_mod_row(content_v, key, float(master_stats_display[key]))
				elif typeof(master_stats_display) == TYPE_ARRAY:
					for entry in master_stats_display:
						if typeof(entry) == TYPE_DICTIONARY:
							_add_stat_mod_row(content_v, str(entry.get("key", "")), float(entry.get("val", 0)))
		if not has_any_sphere:
			_add_info_row(content_v, "", "Sin esferas instaladas", Color.GRAY)
	else:
		_add_info_row(content_v, "", "Sistema de esferas no disponible", Color.GRAY)

	if sphere_mods.hp_flat != 0.0 or sphere_mods.hp_pct != 0.0 \
			or sphere_mods.shield_flat != 0.0 or sphere_mods.shield_pct != 0.0 \
			or sphere_mods.speed_flat != 0.0 or sphere_mods.speed_pct != 0.0 \
			or sphere_mods.dmg_pct != 0.0 or sphere_mods.heal_pct != 0.0:
		_add_separator(content_v)
		_add_sub_header(content_v, "📊 TOTAL Esferas", Color(0.8, 0.5, 1.0))
		if sphere_mods.hp_flat != 0.0 or sphere_mods.hp_pct != 0.0:
			_add_mod_summary(content_v, "  HP", sphere_mods.hp_flat, sphere_mods.hp_pct)
		if sphere_mods.shield_flat != 0.0 or sphere_mods.shield_pct != 0.0:
			_add_mod_summary(content_v, "  Escudo", sphere_mods.shield_flat, sphere_mods.shield_pct)
		if sphere_mods.speed_flat != 0.0 or sphere_mods.speed_pct != 0.0:
			_add_mod_summary(content_v, "  Velocidad", sphere_mods.speed_flat, sphere_mods.speed_pct)
		if sphere_mods.dmg_pct != 0.0:
			_add_mod_summary(content_v, "  Daño", 0.0, sphere_mods.dmg_pct)
		if sphere_mods.heal_pct != 0.0:
			_add_mod_summary(content_v, "  Curación", 0.0, sphere_mods.heal_pct)

	# ═══ SECCIÓN 6: BONIFICACIONES DE TALENTOS ═══
	_add_section_header(content_v, "🌟 BONIFICACIONES DE TALENTOS", Color(0.75, 0.2, 1.0))
	var ts = get_tree().get_first_node_in_group("talent_system")
	if is_instance_valid(ts):
		var bonuses = ts.get_bonuses()
		var has_any_bonus = false
		for key in bonuses:
			var val = float(bonuses[key])
			if abs(val) > 0.0001:
				has_any_bonus = true
				var is_flat = key.ends_with("_flat")
				var display_name = _get_effect_display_name(key)
				_add_talent_bonus_row(content_v, display_name, val, is_flat)
		if not has_any_bonus:
			_add_info_row(content_v, "", "Sin talentos asignados", Color.GRAY)

		# Desbloqueos
		var unlocks = ts.get_talent_unlocks()
		if unlocks.size() > 0:
			_add_separator(content_v)
			_add_sub_header(content_v, "🔓 Desbloqueos Activos", Color(0.65, 0.4, 0.9))
			for uid in unlocks:
				_add_info_row(content_v, "", uid, Color(0.75, 0.5, 1.0))

		# Bonuses dinámicos
		var dynamic = ts.get_dynamic_bonuses()
		if dynamic.size() > 0:
			_add_separator(content_v)
			_add_sub_header(content_v, "⚡ Mejoras de Habilidades y Munición", Color(1.0, 0.7, 0.2))
			for key in dynamic:
				var d = dynamic[key]
				var val = float(d.get("val", 0.0))
				var is_flat = bool(d.get("flat", false))
				var display_name = _format_dynamic_bonus_name(key)
				_add_talent_bonus_row(content_v, display_name, val, is_flat)
	else:
		_add_info_row(content_v, "", "Sistema de talentos no disponible", Color.GRAY)

	# ═══ SECCIÓN 7: ESTADOS ACTIVOS ═══
	_add_section_header(content_v, "🔮 ESTADOS ACTIVOS", Color(0.8, 0.3, 0.5))
	_status_box = VBoxContainer.new()
	_status_box.add_theme_constant_override("separation", 2)
	content_v.add_child(_status_box)
	_add_status_effects(_status_box, player)


# ═══════════════════════════════════════════════════════
# RECOLECCIÓN DE DATOS
# ═══════════════════════════════════════════════════════

func _get_ship_base(player) -> Dictionary:
	var result = {"hp": 3000.0, "shield": 1000.0, "speed": 300.0, "base_dmg": 100.0, "vision": 1300.0}
	for ship in GameConstants.SHIP_MODELS:
		if ship.id == player.current_ship_id:
			result.hp = float(ship.get("hp", 3000))
			result.shield = float(ship.get("shield", 1000))
			result.speed = float(ship.get("speed", 300))
			result.vision = float(ship.get("vision", 1300))
			if ship.has("baseDmg"):
				result.base_dmg = float(ship.baseDmg)
			elif ship.has("base_damage"):
				result.base_dmg = float(ship.base_damage)
			break
	return result

func _get_equipment_modifiers(player) -> Dictionary:
	var result = {
		"weapons": [], "shields": [], "engines": [], "extras": [],
		"weapon_ids": [],
		"total_hp": 0.0, "total_shield": 0.0, "total_speed": 0.0,
		"total_dmg": 0.0, "total_weapons_dmg": 0.0, "dmg_mod_flat": 0.0,
		"hp_mod_pct": 0.0, "shield_mod_pct": 0.0, "speed_mod_pct": 0.0, "dmg_mod_pct": 0.0,
		"shield_base_raw": 0.0, "shield_hp_flat_raw": 0.0, "shield_hp_pct_raw": 0.0,
		"shield_sh_flat_raw": 0.0, "shield_sh_pct_raw": 0.0, "shield_sp_flat_raw": 0.0, "shield_sp_pct_raw": 0.0,
		"engine_base_raw": 0.0, "engine_hp_flat_raw": 0.0, "engine_hp_pct_raw": 0.0,
		"engine_sh_flat_raw": 0.0, "engine_sh_pct_raw": 0.0, "engine_sp_flat_raw": 0.0, "engine_sp_pct_raw": 0.0
	}
	var equipped = player.equipped
	if typeof(equipped) != TYPE_DICTIONARY:
		return result

	# Weapons (w)
	if equipped.has("w") and typeof(equipped["w"]) == TYPE_ARRAY:
		for item in equipped["w"]:
			if typeof(item) != TYPE_DICTIONARY: continue
			var wid = str(item.get("id", ""))
			if wid != "":
				result.weapon_ids.append(wid)
			var w = {
				"name": str(item.get("name", item.get("id", "Arma"))),
				"base_dmg": float(item.get("base", 0)),
				"dmg_mod": 0.0, "dmg_mod_flat": false,
				"hp_mod": 0.0, "hp_mod_flat": false,
				"shield_mod": 0.0, "shield_mod_flat": false,
				"speed_mod": 0.0, "speed_mod_flat": false
			}
			var dv = float(item.get("dmgMod", 0))
			if dv != 0.0:
				if item.get("dmgModType", "percent") == "flat":
					w.dmg_mod = dv; w.dmg_mod_flat = true
					result.dmg_mod_flat += dv
					result.total_dmg += dv
				else:
					w.dmg_mod = dv; w.dmg_mod_flat = false
					result.dmg_mod_pct += dv
			var hv = float(item.get("hpMod", 0))
			if item.get("hpModType", "percent") == "flat":
				w.hp_mod = hv; w.hp_mod_flat = true
				result.total_hp += hv
			else:
				w.hp_mod = hv; w.hp_mod_flat = false
				result.hp_mod_pct += hv
			var shv_w = float(item.get("shieldMod", 0))
			if item.get("shieldModType", "percent") == "flat":
				w.shield_mod = shv_w; w.shield_mod_flat = true
				result.total_shield += shv_w
			else:
				w.shield_mod = shv_w; w.shield_mod_flat = false
				result.shield_mod_pct += shv_w
			var sv = float(item.get("speedMod", 0))
			if item.get("speedModType", "percent") == "flat":
				w.speed_mod = sv; w.speed_mod_flat = true
				result.total_speed += sv
			else:
				w.speed_mod = sv; w.speed_mod_flat = false
				result.speed_mod_pct += sv
			result.weapons.append(w)
			result.total_weapons_dmg += w.base_dmg
			result.total_dmg += w.base_dmg

	# Shields (s)
	if equipped.has("s") and typeof(equipped["s"]) == TYPE_ARRAY:
		for item in equipped["s"]:
			if typeof(item) != TYPE_DICTIONARY: continue
			var s = {
				"name": str(item.get("name", item.get("id", "Escudo"))),
				"base_val": float(item.get("base", 0)),
				"dmg_mod": 0.0, "dmg_mod_flat": false,
				"hp_mod": 0.0, "hp_mod_flat": false,
				"shield_mod": 0.0, "shield_mod_flat": false,
				"speed_mod": 0.0, "speed_mod_flat": false
			}
			var dv_s = float(item.get("dmgMod", 0))
			if dv_s != 0.0:
				if item.get("dmgModType", "percent") == "flat":
					s.dmg_mod = dv_s; s.dmg_mod_flat = true
					result.dmg_mod_flat += dv_s
					result.total_dmg += dv_s
				else:
					s.dmg_mod = dv_s; s.dmg_mod_flat = false
					result.dmg_mod_pct += dv_s
			var hv = float(item.get("hpMod", 0))
			if item.get("hpModType", "percent") == "flat":
				s.hp_mod = hv; s.hp_mod_flat = true
				result.total_hp += hv
				result.shield_hp_flat_raw += hv
			else:
				s.hp_mod = hv; s.hp_mod_flat = false
				result.hp_mod_pct += hv
				result.shield_hp_pct_raw += hv
			var shv_s = float(item.get("shieldMod", 0))
			if item.get("shieldModType", "percent") == "flat":
				s.shield_mod = shv_s; s.shield_mod_flat = true
				result.total_shield += shv_s
				result.shield_sh_flat_raw += shv_s
			else:
				s.shield_mod = shv_s; s.shield_mod_flat = false
				result.shield_mod_pct += shv_s
				result.shield_sh_pct_raw += shv_s
			var sv = float(item.get("speedMod", 0))
			if item.get("speedModType", "percent") == "flat":
				s.speed_mod = sv; s.speed_mod_flat = true
				result.total_speed += sv
				result.shield_sp_flat_raw += sv
			else:
				s.speed_mod = sv; s.speed_mod_flat = false
				result.speed_mod_pct += sv
				result.shield_sp_pct_raw += sv
			result.shields.append(s)
			result.total_shield += s.base_val
			result.shield_base_raw += s.base_val

	# Engines (e)
	if equipped.has("e") and typeof(equipped["e"]) == TYPE_ARRAY:
		for item in equipped["e"]:
			if typeof(item) != TYPE_DICTIONARY: continue
			var e = {
				"name": str(item.get("name", item.get("id", "Motor"))),
				"base_val": float(item.get("base", 0)),
				"dmg_mod": 0.0, "dmg_mod_flat": false,
				"shield_mod": 0.0, "shield_mod_flat": false,
				"hp_mod": 0.0, "hp_mod_flat": false,
				"speed_mod": 0.0, "speed_mod_flat": false
			}
			var dv_e = float(item.get("dmgMod", 0))
			if dv_e != 0.0:
				if item.get("dmgModType", "percent") == "flat":
					e.dmg_mod = dv_e; e.dmg_mod_flat = true
					result.dmg_mod_flat += dv_e
					result.total_dmg += dv_e
				else:
					e.dmg_mod = dv_e; e.dmg_mod_flat = false
					result.dmg_mod_pct += dv_e
			var shv = float(item.get("shieldMod", 0))
			if item.get("shieldModType", "percent") == "flat":
				e.shield_mod = shv; e.shield_mod_flat = true
				result.total_shield += shv
				result.engine_sh_flat_raw += shv
			else:
				e.shield_mod = shv; e.shield_mod_flat = false
				result.shield_mod_pct += shv
				result.engine_sh_pct_raw += shv
			var hv = float(item.get("hpMod", 0))
			if item.get("hpModType", "percent") == "flat":
				e.hp_mod = hv; e.hp_mod_flat = true
				result.total_hp += hv
				result.engine_hp_flat_raw += hv
			else:
				e.hp_mod = hv; e.hp_mod_flat = false
				result.hp_mod_pct += hv
				result.engine_hp_pct_raw += hv
			var sv_e = float(item.get("speedMod", 0))
			if item.get("speedModType", "percent") == "flat":
				e.speed_mod = sv_e; e.speed_mod_flat = true
				result.total_speed += sv_e
				result.engine_sp_flat_raw += sv_e
			else:
				e.speed_mod = sv_e; e.speed_mod_flat = false
				result.speed_mod_pct += sv_e
				result.engine_sp_pct_raw += sv_e
			result.engines.append(e)
			result.total_speed += e.base_val
			result.engine_base_raw += e.base_val

	# Extras (x)
	if equipped.has("x") and typeof(equipped["x"]) == TYPE_ARRAY:
		for item in equipped["x"]:
			if typeof(item) != TYPE_DICTIONARY: continue
			var x = {
				"name": str(item.get("name", item.get("id", "Extra"))),
				"base_val": float(item.get("base", 0))
			}
			result.extras.append(x)
			result.total_hp += x.base_val

	return result

func _get_sphere_modifiers(player) -> Dictionary:
	return Entity.get_equipped_sphere_bonuses(player)

func _get_talent_bonuses(_player) -> Dictionary:
	var ts = get_tree().get_first_node_in_group("talent_system")
	if is_instance_valid(ts):
		return ts.get_bonuses()
	return {}

func _calculate_final(player, ship_base: Dictionary, equip_mods: Dictionary, sphere_mods: Dictionary, talent_bonuses: Dictionary) -> Dictionary:
	var result = {"hp": 0.0, "shield": 0.0, "speed": 0.0, "damage": 0.0, "vision": 0.0, "heal_pct": 0.0, "heal_flat": 0.0}

	var shield_equip_mult = maxf(0.1, 1.0 + float(talent_bonuses.get("shield_equip_pct", 0.0)))
	var engine_equip_mult = maxf(0.1, 1.0 + float(talent_bonuses.get("engine_equip_pct", 0.0)))
	var sphere_stats_mult = maxf(0.1, 1.0 + float(talent_bonuses.get("sphere_stats_pct", 0.0)))
	var ult_passive_mult = maxf(0.1, 1.0 + float(talent_bonuses.get("ult_passive_pct", 0.0)))

	var extra_sh_equip_hp_flat = equip_mods.get("shield_hp_flat_raw", 0.0) * (shield_equip_mult - 1.0)
	var extra_sh_equip_sh_flat = (equip_mods.get("shield_base_raw", 0.0) + equip_mods.get("shield_sh_flat_raw", 0.0)) * (shield_equip_mult - 1.0)
	var extra_sh_equip_sp_flat = equip_mods.get("shield_sp_flat_raw", 0.0) * (shield_equip_mult - 1.0)
	var extra_en_equip_hp_flat = equip_mods.get("engine_hp_flat_raw", 0.0) * (engine_equip_mult - 1.0)
	var extra_en_equip_sh_flat = equip_mods.get("engine_sh_flat_raw", 0.0) * (engine_equip_mult - 1.0)
	var extra_en_equip_sp_flat = (equip_mods.get("engine_base_raw", 0.0) + equip_mods.get("engine_sp_flat_raw", 0.0)) * (engine_equip_mult - 1.0)

	var ult_hp_pct = 0.0
	var ult_sh_pct = 0.0
	var ult_spd_pct = 0.0
	var ult_dmg_pct = 0.0
	var ult_heal_pct = 0.0
	if is_instance_valid(player) and player.get("ultimate_passive_active") == true and str(player.get("equipped_ultimate")) != "" and NetworkManager and NetworkManager.server_config:
		var u_cfg = NetworkManager.server_config.get("skillsData", {}).get(str(player.equipped_ultimate), {})
		if typeof(u_cfg) == TYPE_DICTIONARY:
			var ps = u_cfg.get("passive", {}).get("stats", {})
			if typeof(ps) == TYPE_DICTIONARY:
				ult_hp_pct = float(ps.get("hpPct", 0.0)) * ult_passive_mult
				ult_sh_pct = float(ps.get("shieldPct", 0.0)) * ult_passive_mult
				ult_spd_pct = float(ps.get("speedPct", 0.0)) * ult_passive_mult
				ult_dmg_pct = (float(ps.get("dmgPct", 0.0)) / 100.0) * ult_passive_mult
				ult_heal_pct = (float(ps.get("healPct", 0.0)) / 100.0) * ult_passive_mult

	var base_hp = ship_base.hp + equip_mods.total_hp + extra_sh_equip_hp_flat + extra_en_equip_hp_flat + sphere_mods.get("hp_flat", 0.0) * sphere_stats_mult
	var base_sh = ship_base.shield + equip_mods.total_shield + extra_sh_equip_sh_flat + extra_en_equip_sh_flat + sphere_mods.get("shield_flat", 0.0) * sphere_stats_mult
	var base_spd = ship_base.speed + equip_mods.total_speed + extra_sh_equip_sp_flat + extra_en_equip_sp_flat + sphere_mods.get("speed_flat", 0.0) * sphere_stats_mult
	var base_dmg = ship_base.base_dmg + equip_mods.get("total_weapons_dmg", 0.0)

	var eq_hp_pct = equip_mods.hp_mod_pct + equip_mods.get("shield_hp_pct_raw", 0.0) * (shield_equip_mult - 1.0) + equip_mods.get("engine_hp_pct_raw", 0.0) * (engine_equip_mult - 1.0)
	var eq_sh_pct = equip_mods.shield_mod_pct + equip_mods.get("shield_sh_pct_raw", 0.0) * (shield_equip_mult - 1.0) + equip_mods.get("engine_sh_pct_raw", 0.0) * (engine_equip_mult - 1.0)
	var eq_spd_pct = equip_mods.speed_mod_pct + equip_mods.get("shield_sp_pct_raw", 0.0) * (shield_equip_mult - 1.0) + equip_mods.get("engine_sp_pct_raw", 0.0) * (engine_equip_mult - 1.0)

	var hp_mod_mult = maxf(0.1, 1.0 + (eq_hp_pct + sphere_mods.get("hp_pct", 0.0) * sphere_stats_mult + ult_hp_pct) / 100.0)
	var sh_mod_mult = maxf(0.1, 1.0 + (eq_sh_pct + sphere_mods.get("shield_pct", 0.0) * sphere_stats_mult + ult_sh_pct) / 100.0)
	var spd_mod_mult = maxf(0.2, 1.0 + (eq_spd_pct + sphere_mods.get("speed_pct", 0.0) * sphere_stats_mult + ult_spd_pct) / 100.0)
	var dmg_mod_mult = 1.0 + equip_mods.get("dmg_mod_pct", 0.0) / 100.0

	var weapon_talent_bonus = float(talent_bonuses.get("weapon_equip_pct", 0.0))
	var ts = get_tree().get_first_node_in_group("talent_system")
	if is_instance_valid(ts):
		var dyn = ts.get_dynamic_bonuses()
		for wid in equip_mods.get("weapon_ids", []):
			if dyn.has("weapon:" + str(wid) + ":base"):
				weapon_talent_bonus += float(dyn["weapon:" + str(wid) + ":base"].get("val", 0.0))

	var t_hp_pct = float(talent_bonuses.get("hp_pct", 0.0))
	var t_sh_pct = float(talent_bonuses.get("sh_pct", 0.0))
	var t_spd_pct = float(talent_bonuses.get("speed_pct", 0.0))
	var t_dmg_pct = float(talent_bonuses.get("dmg_pct", 0.0)) + float(talent_bonuses.get("laser_dmg_pct", 0.0)) + weapon_talent_bonus + (sphere_mods.get("dmg_pct", 0.0) / 100.0) * sphere_stats_mult + ult_dmg_pct

	result.hp = round((base_hp) * maxf(0.15, 1.0 + t_hp_pct) * hp_mod_mult)
	result.shield = round((base_sh) * maxf(0.15, 1.0 + t_sh_pct) * sh_mod_mult)
	var battery_pct = clampf(float(talent_bonuses.get("keystone_battery_pct", 0.0)), 0.0, 0.8)
	if battery_pct > 0.0:
		var converted = round(result.hp * battery_pct)
		result.hp = maxf(100.0, result.hp - converted)
		result.shield += round(converted * 1.5)
	result.speed = round((base_spd) * maxf(0.3, 1.0 + t_spd_pct) * spd_mod_mult)
	result.damage = round((base_dmg * (1.0 + t_dmg_pct) * dmg_mod_mult) + equip_mods.get("dmg_mod_flat", 0.0))
	result.vision = ship_base.vision
	result.heal_pct = float(talent_bonuses.get("heal_pct", 0.0)) + (float(sphere_mods.get("heal_pct", 0.0)) / 100.0) * sphere_stats_mult + ult_heal_pct
	result.heal_flat = float(talent_bonuses.get("heal_pct_flat", 0.0))

	# Buffs de velocidad activos (Electron + Dash/Turbo temporal)
	if player.electron_speed_buff_timer > 0.0:
		var bonus_pct = (player.electron_speed_buff_pct * player.electron_speed_buff_stacks) / 100.0
		result.speed = round(result.speed * (1.0 + bonus_pct))
	result.speed += float(player.get("_temp_speed_bonus"))

	if player.get("is_dead") or player.get("is_stunned") or player.get("is_rooted") or (player.get("is_polymorphed") and not player.get("poly_can_move")):
		result.speed = 0.0
	else:
		# Ralentizaciones activas (slow del servidor + freeze ambiental) — misma fórmula que Player._apply_movement
		var slow_val = (result.speed * (player.slow_points / 100.0)) if player.slow_is_percentage else player.slow_points
		var freeze_val = 0.0
		var fv = player.get("_freeze_slow_val")
		if fv != null:
			freeze_val = float(fv)
		result.speed = round(max(10.0, result.speed - slow_val - freeze_val))

	return result

func _get_speed_display_state(player, fallback_speed: float) -> Dictionary:
	var spd := fallback_speed
	if is_instance_valid(player) and player.has_method("get_effective_move_speed"):
		spd = float(player.get_effective_move_speed())
	var se = player.status_effects if ("status_effects" in player and typeof(player.status_effects) == TYPE_DICTIONARY) else {}
	var is_immobilized = (spd <= 0.0) or bool(se.get("stunned", false)) or bool(se.get("frozen", false)) or bool(se.get("rooted", false)) or bool(player.get("is_dead")) or bool(player.get("is_stunned")) or bool(player.get("is_rooted"))
	if is_immobilized:
		return {"speed": 0.0, "color": Color(1.0, 0.35, 0.35)}
	var is_slowed = bool(se.get("slowed", false)) \
		or (player.get("slow_timer") != null and float(player.get("slow_timer")) > 0.0) \
		or (player.get("slow_points") != null and float(player.get("slow_points")) > 0.0) \
		or (player.get("_freeze_slow_val") != null and float(player.get("_freeze_slow_val")) > 0.5) \
		or ("debuffs" in player and player.debuffs.has("slow"))
	if is_slowed:
		return {"speed": spd, "color": Color(0.0, 0.78, 1.0)}
	return {"speed": spd, "color": Color(1.0, 0.9, 0.2)}


# ═══════════════════════════════════════════════════════
# COMPONENTES DE UI
# ═══════════════════════════════════════════════════════

func _add_section_header(parent, text: String, color: Color):
	var sep = HSeparator.new()
	sep.modulate = Color(color.r, color.g, color.b, 0.3)
	parent.add_child(sep)

	var lbl = Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.modulate = color
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(lbl)

func _add_sub_header(parent, text: String, color: Color):
	var lbl = Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.modulate = Color(color.r, color.g, color.b, 0.85)
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.offset_left = 12.0
	parent.add_child(lbl)

func _add_info_row(parent, label: String, value: String, color: Color) -> Label:
	var h = HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	h.offset_left = 8.0
	parent.add_child(h)

	if label != "":
		var l = Label.new()
		l.text = label
		l.add_theme_font_size_override("font_size", 10)
		l.modulate = Color(0.6, 0.65, 0.75)
		l.custom_minimum_size.x = 110.0
		h.add_child(l)

	var v = Label.new()
	v.text = value
	v.add_theme_font_size_override("font_size", 10)
	v.modulate = color
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	return v

func _add_stat_row(parent, label: String, value: float, color: Color) -> Label:
	var h = HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	h.offset_left = 8.0
	parent.add_child(h)

	var l = Label.new()
	l.text = label
	l.add_theme_font_size_override("font_size", 10)
	l.modulate = Color(0.6, 0.65, 0.75)
	l.custom_minimum_size.x = 130.0
	h.add_child(l)

	var v = Label.new()
	v.text = _format_number(value)
	v.add_theme_font_size_override("font_size", 10)
	v.modulate = color
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	return v

func _add_stat_mod_row(parent, key: String, val: float):
	if abs(val) < 0.0001: return
	var display = _get_stat_key_display(key)
	var is_pct = key.ends_with("Pct") or key.ends_with("pct") or key.ends_with("_pct")
	var prefix = "+" if val > 0 else ""
	var text = ""
	if is_pct:
		var pct_val = val * 100.0 if abs(val) < 1.0 else val
		text = prefix + _format_number(pct_val) + "%"
	else:
		text = prefix + _format_number(val)
	_add_info_row(parent, "  " + display, text, Color(0.7, 0.8, 1.0))

func _add_item_mod_row(parent, item_name: String, stat_name: String, val: float, prefix: String = "+", is_flat: bool = true):
	if abs(val) < 0.0001: return
	var h = HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	h.offset_left = 20.0
	parent.add_child(h)

	if item_name != "":
		var n = Label.new()
		n.text = item_name
		n.add_theme_font_size_override("font_size", 9)
		n.modulate = Color(0.5, 0.55, 0.65)
		n.custom_minimum_size.x = 100.0
		h.add_child(n)
	else:
		var spacer = Control.new()
		spacer.custom_minimum_size.x = 100.0
		h.add_child(spacer)

	var s = Label.new()
	s.text = stat_name
	s.add_theme_font_size_override("font_size", 9)
	s.modulate = Color(0.55, 0.6, 0.7)
	s.custom_minimum_size.x = 70.0
	h.add_child(s)

	var sign_prefix = "-" if val < 0 else prefix
	var suffix = "" if is_flat else "%"
	var v = Label.new()
	v.text = sign_prefix + _format_number(abs(val)) + suffix
	v.add_theme_font_size_override("font_size", 9)
	v.modulate = Color(0.2, 1.0, 0.5) if val > 0 else Color(1.0, 0.3, 0.3)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)

func _add_mod_summary(parent, label: String, flat_val: float, pct_val: float):
	var h = HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	h.offset_left = 12.0
	parent.add_child(h)

	var l = Label.new()
	l.text = label
	l.add_theme_font_size_override("font_size", 10)
	l.modulate = Color(0.6, 0.65, 0.75)
	l.custom_minimum_size.x = 120.0
	h.add_child(l)

	var parts = []
	if abs(flat_val) > 0.0001:
		var prefix = "+" if flat_val > 0 else ""
		parts.append(prefix + _format_number(flat_val))
	if abs(pct_val) > 0.0001:
		var prefix = "+" if pct_val > 0 else ""
		parts.append(prefix + _format_number(pct_val) + "%")
	var v = Label.new()
	v.text = " | ".join(parts)
	v.add_theme_font_size_override("font_size", 10)
	v.modulate = Color(0.3, 1.0, 0.6)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)

func _add_talent_bonus_row(parent, display_name: String, val: float, is_flat: bool):
	if abs(val) < 0.0001: return
	var h = HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	h.offset_left = 8.0
	parent.add_child(h)

	var l = Label.new()
	l.text = display_name
	l.add_theme_font_size_override("font_size", 10)
	l.modulate = Color(0.6, 0.65, 0.75)
	l.custom_minimum_size.x = 180.0
	h.add_child(l)

	var prefix = "+" if val > 0 else ""
	var display_val = ""
	if is_flat:
		display_val = prefix + _format_number(val)
	else:
		var pct_val = val * 100.0 if abs(val) < 1.0 else val
		display_val = prefix + _format_number(pct_val) + "%"

	var v = Label.new()
	v.text = display_val
	v.add_theme_font_size_override("font_size", 10)
	v.modulate = Color(0.5, 0.85, 1.0)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)

func _add_final_stat_row(parent, label: String, final_val: float, current_val: float, color: Color) -> Label:
	var h = HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	h.offset_left = 8.0
	parent.add_child(h)

	var l = Label.new()
	l.text = label
	l.add_theme_font_size_override("font_size", 11)
	l.modulate = Color(0.7, 0.75, 0.85)
	l.custom_minimum_size.x = 150.0
	h.add_child(l)

	var v = Label.new()
	v.text = _fmt_final(final_val, current_val)
	v.add_theme_font_size_override("font_size", 11)
	v.modulate = color
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	return v

func _add_exp_bar(parent, player):
	var h = HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	h.offset_left = 8.0
	parent.add_child(h)

	var l = Label.new()
	l.text = "Experiencia"
	l.add_theme_font_size_override("font_size", 10)
	l.modulate = Color(0.6, 0.65, 0.75)
	l.custom_minimum_size.x = 110.0
	l.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	h.add_child(l)

	var next_exp = floor(1000.0 * pow(max(1, player.level), 1.5))
	var pct = clamp((player.current_exp / next_exp) * 100.0, 0.0, 100.0) if next_exp > 0 else 0.0

	var bar_v = VBoxContainer.new()
	bar_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar_v.add_theme_constant_override("separation", 4)
	h.add_child(bar_v)

	var pb = ProgressBar.new()
	pb.custom_minimum_size = Vector2(0, 10)
	pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pb.show_percentage = false
	pb.min_value = 0.0
	pb.max_value = 100.0
	pb.value = pct

	var sb_bg = StyleBoxFlat.new()
	sb_bg.bg_color = Color(0.05, 0.08, 0.13, 0.9)
	sb_bg.border_width_left = 1
	sb_bg.border_width_top = 1
	sb_bg.border_width_right = 1
	sb_bg.border_width_bottom = 1
	sb_bg.border_color = Color(0.12, 0.22, 0.35, 0.8)
	sb_bg.corner_radius_top_left = 2
	sb_bg.corner_radius_top_right = 2
	sb_bg.corner_radius_bottom_right = 2
	sb_bg.corner_radius_bottom_left = 2
	pb.add_theme_stylebox_override("background", sb_bg)

	var sb_fill = StyleBoxFlat.new()
	sb_fill.bg_color = Color(0.18, 0.68, 1.0)
	sb_fill.corner_radius_top_left = 2
	sb_fill.corner_radius_top_right = 2
	sb_fill.corner_radius_bottom_right = 2
	sb_fill.corner_radius_bottom_left = 2
	pb.add_theme_stylebox_override("fill", sb_fill)

	bar_v.add_child(pb)

	var pct_lbl = Label.new()
	pct_lbl.text = str(int(pct)) + "% (" + _format_number(player.current_exp) + " / " + _format_number(next_exp) + ")"
	pct_lbl.add_theme_font_size_override("font_size", 9)
	pct_lbl.modulate = Color(0.55, 0.7, 0.85)
	bar_v.add_child(pct_lbl)

	_exp_bar = pb
	_exp_lbl = pct_lbl

func _add_status_effects(parent, player):
	var has_effects = false

	if player.is_stunned:
		_add_info_row(parent, "  ⚡ Stun", str(int(player.stun_timer)) + "s", Color(1.0, 0.8, 0.2))
		has_effects = true
	if player.is_feared:
		_add_info_row(parent, "  💫 Miedo", str(int(player.fear_timer)) + "s", Color(0.8, 0.2, 0.8))
		has_effects = true
	if player.is_polymorphed:
		_add_info_row(parent, "  🟦 Polimorfia", str(int(player.poly_timer)) + "s", Color(0.2, 0.8, 1.0))
		has_effects = true
	var freeze_val = float(player.get("_freeze_slow_val")) if player.get("_freeze_slow_val") != null else 0.0
	if player.slow_points > 0.0 or freeze_val > 0.5:
		var slow_parts = []
		if player.slow_points > 0.0:
			slow_parts.append(str(int(player.slow_points)) + ("%" if player.slow_is_percentage else ""))
		if freeze_val > 0.5:
			slow_parts.append("-" + str(roundi(freeze_val)) + " vel.")
		_add_info_row(parent, "  ❄️ Ralentización", " | ".join(slow_parts), Color(0.3, 0.7, 1.0))
		has_effects = true
	if player.heal_timer > 0.0:
		_add_info_row(parent, "  💚 Curación Activa", str(int(player.heal_timer)) + "s (x" + str(player.heal_stacks) + ")", Color(0.2, 1.0, 0.3))
		has_effects = true
	if player.electron_speed_buff_timer > 0.0:
		_add_info_row(parent, "  ⚡ Buff Electron", "+" + str(int(player.electron_speed_buff_pct)) + "% (x" + str(player.electron_speed_buff_stacks) + ")", Color(1.0, 0.9, 0.0))
		has_effects = true
	if player.poison_timer > 0.0:
		_add_info_row(parent, "  🧪 Veneno", str(int(player.poison_timer)) + "s", Color(0.7, 0.1, 0.9))
		has_effects = true
	if player.bleed_timer > 0.0:
		_add_info_row(parent, "  🩸 Sangrado", str(int(player.bleed_timer)) + "s", Color(0.9, 0.1, 0.1))
		has_effects = true
	if player.is_invulnerable:
		_add_info_row(parent, "  🛡️ Invulnerable", "ACTIVO", Color(1.0, 0.9, 0.3))
		has_effects = true

	if not has_effects:
		_add_info_row(parent, "", "Sin estados activos", Color(0.4, 0.45, 0.5))


# ═══════════════════════════════════════════════════════
# UTILIDADES
# ═══════════════════════════════════════════════════════

func _get_ship_name(ship_id: int) -> String:
	for ship in GameConstants.SHIP_MODELS:
		if ship.id == ship_id:
			return str(ship.get("name", "Nave " + str(ship_id)))
	return "Nave " + str(ship_id)

func _get_effect_display_name(key: String) -> String:
	var names = {
		"hp_pct": "Vida Máxima",
		"sh_pct": "Escudo Máximo",
		"dmg_pct": "Daño Total",
		"speed_pct": "Velocidad Base",
		"hp_regen": "Regen. Vida",
		"shield_regen": "Regen. Escudo",
		"armor_pct": "Armadura",
		"energy_efficiency": "Eficiencia Energía",
		"stability": "Estabilidad",
		"crit_chance": "Crítico Chance",
		"crit_dmg": "Crítico Daño",
		"fire_rate_pct": "Cadencia de Fuego",
		"evasion_pct": "Evasión",
		"cooldown_reduction": "Reducción CD",
		"cooldown_reduction_flat": "Reducción CD",
		"cast_time_reduction": "Reducción Cast",
		"cast_time_reduction_flat": "Reducción Cast",
		"ignore_shield_pct": "Perforación Escudo",
		"accuracy_pct": "Precisión",
		"ammo_bonus_pct": "Bonus Munición",
		"laser_dmg_pct": "Daño Láser",
		"repair_cost_reduction": "Costo Reparación",
		"minimap_range": "Rango Radar",
		"ohcu_kill_bonus": "Bonus OHCU por Bajas",
		"shop_discount": "Descuento Tienda",
		"group_bonus": "Bonus Escuadrón",
		"boss_loot_bonus": "Botín Jefes",
		"dash_distance": "Distancia Dash",
		"heal_pct": "Curación",
		"heal_pct_flat": "Curación",
		"sphere_stats_pct": "Potencia Esferas",
		"shield_equip_pct": "Escudos Equipados",
		"engine_equip_pct": "Motores Equipados",
		"weapon_equip_pct": "Armas Equipadas",
		"ult_passive_pct": "Pasiva Definitiva",
		"basic_dmg_pct": "Daño Ataque Básico",
		"basic_finisher_dmg_pct": "Daño Remate Básico",
		"basic_passive_power_pct": "Pasiva Ataque Básico",
		"combo_duration_pct": "Duración Cargas",
		"bonus_slot_w": "Ranura Arma Extra",
		"bonus_slot_s": "Ranura Escudo Extra",
		"bonus_slot_e": "Ranura Motor Extra",
		"keystone_battery_pct": "Conversión Vida → Escudo"
	}
	return names.get(key, key)

func _format_dynamic_bonus_name(key: String) -> String:
	if not key.contains(":"):
		return _get_effect_display_name(key)

	var parts = key.split(":")
	if parts.size() < 3:
		return key

	var cat = parts[0]
	var target_id = parts[1]
	var attr = parts[2]

	var target_name = target_id
	match cat:
		"ammo":
			match target_id:
				"laser": target_name = "Munición Láser"
				"missile": target_name = "Munición Misil"
				"mine": target_name = "Munición Mina"
				"melee": target_name = "Munición Melee"
				"heal": target_name = "Munición Curación"
				"siphon": target_name = "Munición Siphon"
				"emp": target_name = "Munición EMP"
				"electron": target_name = "Munición Electrón"
				_: target_name = "Munición " + target_id.capitalize()
		"weapon":
			match target_id:
				"las1": target_name = "Arma Láser 1"
				"las2": target_name = "Arma Láser 2"
				_:
					target_name = "Arma " + target_id.capitalize()
					if NetworkManager and NetworkManager.server_config:
						var weapons = NetworkManager.server_config.get("shopItems", {}).get("weapons", [])
						for w in weapons:
							if str(w.get("id", "")) == target_id:
								target_name = "Arma " + str(w.get("name", target_id))
								break
		"skill":
			var skill_names = {
				"SK-ATK-01": "Reflejo Omega",
				"SK-ATK-02": "Esfera de Terror",
				"SK-ATK-03": "Gancho Abisal",
				"SK-DEF-01": "Escudo Celular",
				"SK-DEF-03": "Bomba de Humo",
				"SK-DEF-04": "Camino de Hielo",
				"SK-DEF-05": "Barrera de Viento",
				"SK-DEF-06": "Provocación",
				"SK-HEAL-01": "Auto-Reparación",
				"SK-HEAL-02": "Nano-Regeneración",
				"SK-HEAL-03": "Regeneración Alfa",
				"SK-HEAL-04": "Vínculo Vital",
				"SK-HEAL-05": "Baliza de Curación",
				"SK-UTIL-01": "Turbo-Impulso",
				"SK-UTIL-02": "Hiper-Impulso",
				"SK-UTIL-03": "Invulnerabilidad",
				"SK-UTIL-04": "Destello",
				"SK-UTIL-05": "Invisibilidad",
				"SK-UTIL-06": "Resurrección"
			}
			target_name = "Habilidad " + skill_names.get(target_id, target_id)
			if NetworkManager and NetworkManager.server_config:
				var sdata = NetworkManager.server_config.get("skillsData", {})
				for sk_key in sdata:
					var sitem = sdata[sk_key]
					if typeof(sitem) == TYPE_DICTIONARY and str(sitem.get("id", "")) == target_id:
						target_name = "Habilidad " + str(sitem.get("name", sitem.get("label", sk_key)))
						break

	var attr_name = attr
	match attr:
		"damage": attr_name = "Daño"
		"range": attr_name = "Alcance"
		"cd", "cooldown": attr_name = "Reducción CD"
		"castTimeMs": attr_name = "Tiempo de Cast"
		"bulletSpeed": attr_name = "Vel. Proyectil"
		"base": attr_name = "Daño Base"
		"amount": attr_name = "Efectividad"
		"heal_amount": attr_name = "Curación"
		"duration": attr_name = "Duración"
		"taunt_duration": attr_name = "Duración Provocación"
		"radius": attr_name = "Radio"
		"speed": attr_name = "Velocidad"
		_: attr_name = attr.capitalize()

	return target_name + ": " + attr_name

func _get_stat_key_display(key: String) -> String:
	match key:
		"hpMod": return "HP"
		"shieldMod": return "Escudo"
		"speedMod": return "Velocidad"
		"hpPct", "hp_pct": return "HP"
		"shieldPct", "shield_pct": return "Escudo"
		"speedPct", "speed_pct": return "Velocidad"
		"healPct", "heal_pct", "healMod": return "Curación"
		"dmgMod", "dmgPct", "dmg_pct": return "Daño"
		"critChance": return "Crítico Chance"
		"critDmg": return "Crítico Daño"
		"evasion": return "Evasión"
		"armor": return "Armadura"
		"regen": return "Regeneración"
		"hpRegen": return "Regen. Vida"
		"shieldRegen": return "Regen. Escudo"
		_: return key

func _format_number(val: float) -> String:
	var rounded = round(val)
	if is_equal_approx(rounded, round(rounded)):
		return str(int(round(rounded)))
	var s = "%.1f" % val
	if s.ends_with(".0"):
		s = s.substr(0, s.length() - 2)
	return s

func _add_separator(parent):
	var sep = HSeparator.new()
	sep.custom_minimum_size.y = 2
	sep.modulate = Color(0, 0.82, 1, 0.15)
	parent.add_child(sep)

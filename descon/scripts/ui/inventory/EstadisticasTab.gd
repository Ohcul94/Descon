extends Control

# ==============================================================================
# EstadisticasTab.gd - Hoja de Personaje / Piloto AAA (Estilo PoE x Descon)
# ==============================================================================
# Muestra base de nave, modificadores de equipamiento, esferas, talentos y stats
# finales con diseño "Aether & Gold" coherente con los iconos de Talentos/Skills.
# 100% compatible con actualización en vivo, servidor autoritativo y escalado.
# ==============================================================================

const StatColors = preload("res://scripts/ui/StatColors.gd")
const ForgedUIStyle = preload("res://scripts/ui/ForgedUIStyle.gd")

const TAB_OVERVIEW  := 0
const TAB_EQUIPMENT := 1
const TAB_SYNERGIES := 2

var inv_main = null

# Estado de construcción y actualización parcial (sin reconstruir todo el menú)
var _built: bool = false
var _structure_sig: String = ""
var _speed_tick: float = 0.0
var _active_tab: int = TAB_OVERVIEW
var _container_width: float = 490.0

var _content_v: VBoxContainer = null
var _hero_grid: GridContainer = null
var _secondary_grid: GridContainer = null
var _talents_grid: GridContainer = null
var _base_grid: GridContainer = null

var _tab_buttons: Array = []
var _btn_tab_equip: Button = null
var _tab_pages: Array = []
var _equip_box: VBoxContainer = null
var _last_equip_sig: String = ""

# Visor 3D de la nave (GLB girando, igual que en Inventario)
var _ship_vp_container: SubViewportContainer = null
var _ship_sub_viewport: SubViewport = null
var _ship_pivot: Node3D = null
var _current_rendered_ship_id: int = -1

# Referencias vivas (actualizadas sin rebuild)
var _lbl_hp: Label = null
var _lbl_hp_sub: Label = null
var _lbl_shield: Label = null
var _lbl_shield_sub: Label = null
var _lbl_speed: Label = null
var _lbl_speed_sub: Label = null
var _lbl_dmg: Label = null
var _lbl_dmg_sub: Label = null
var _lbl_heal: Label = null
var _lbl_vision: Label = null
var _lbl_level: Label = null
var _exp_bar: ProgressBar = null
var _exp_lbl: Label = null
var _vital_hp_bar: ProgressBar = null
var _vital_hp_lbl: Label = null
var _vital_sh_bar: ProgressBar = null
var _vital_sh_lbl: Label = null

# Tarjetas hero para actualizar tooltips de desglose
var _card_hp: PanelContainer = null
var _card_shield: PanelContainer = null
var _card_dmg: PanelContainer = null
var _card_speed: PanelContainer = null


func setup(p_inv_main) -> void:
	inv_main = p_inv_main
	set_process(true)
	if NetworkManager:
		if not NetworkManager.inventory_data.is_connected(_on_live_stats_event):
			NetworkManager.inventory_data.connect(_on_live_stats_event)
		if not NetworkManager.player_stat_sync.is_connected(_on_live_stats_event):
			NetworkManager.player_stat_sync.connect(_on_live_stats_event)
		if not NetworkManager.ship_equip_data.is_connected(_on_live_stats_event):
			NetworkManager.ship_equip_data.connect(_on_live_stats_event)


func on_container_width_changed(new_w: float) -> void:
	_container_width = new_w
	_apply_responsive_columns()


func _apply_responsive_columns() -> void:
	var hero_cols := 2
	if _container_width >= 740.0:
		hero_cols = 4
	elif _container_width < 340.0:
		hero_cols = 1

	var two_col := 2 if _container_width >= 430.0 else 1
	var base_cols := 3 if _container_width >= 560.0 else (2 if _container_width >= 360.0 else 1)

	if is_instance_valid(_hero_grid):
		_hero_grid.columns = hero_cols
	if is_instance_valid(_secondary_grid):
		_secondary_grid.columns = two_col
	if is_instance_valid(_talents_grid):
		_talents_grid.columns = two_col
	if is_instance_valid(_base_grid):
		_base_grid.columns = base_cols


func _on_live_stats_event(_d = null) -> void:
	if not is_visible_in_tree():
		return
	call_deferred("update_ui")


func update_ui() -> void:
	if not inv_main:
		return
	var player = get_tree().get_first_node_in_group("player")
	if not is_instance_valid(player):
		_invalidate()
		var err := Label.new()
		err.text = "ESPERANDO ENLACE CON EL PILOTO..."
		err.theme_type_variation = &"ForgedTitle"
		err.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		err.add_theme_color_override("font_color", ForgedUIStyle.GOLD_PRIMARY)
		err.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
		add_child(err)
		return

	var sig := _structure_signature(player)
	if not _built or sig != _structure_sig:
		_rebuild_full(player, sig)
	else:
		_refresh_values(player)


func _force_rebuild() -> void:
	_built = false
	update_ui()


func _process(delta: float) -> void:
	if not is_visible_in_tree() or not _built:
		return
	# Rotación continua del modelo 3D de la nave
	if is_instance_valid(_ship_pivot):
		_ship_pivot.rotation.y += delta * 0.65

	var player = get_tree().get_first_node_in_group("player")
	if not is_instance_valid(player):
		return

	_speed_tick += delta
	if _speed_tick >= 0.1:
		_speed_tick = 0.0
		if is_instance_valid(_lbl_speed):
			var spd_val := float(player.get_effective_move_speed()) if player.has_method("get_effective_move_speed") else float(player.get("speed") if player.get("speed") != null else 0.0)
			var spd_state := _get_speed_display_state(player, spd_val)
			_lbl_speed.text = _format_number(spd_state.speed)
			_lbl_speed.add_theme_color_override("font_color", spd_state.color)
			if is_instance_valid(_lbl_speed_sub):
				_lbl_speed_sub.text = _get_speed_status_label(player, spd_state)
				_lbl_speed_sub.add_theme_color_override("font_color", spd_state.color if spd_state.color == StatColors.NEGATIVE else ForgedUIStyle.TEXT_SECONDARY)

		# Vitales en vivo (HP / Escudo actuales)
		_update_vital_bars_live(player)


func _invalidate() -> void:
	_built = false
	_structure_sig = ""
	_last_equip_sig = ""
	_content_v = null
	_hero_grid = null
	_secondary_grid = null
	_talents_grid = null
	_base_grid = null
	_tab_buttons.clear()
	_btn_tab_equip = null
	_tab_pages.clear()
	_equip_box = null
	_ship_vp_container = null
	_ship_sub_viewport = null
	_ship_pivot = null
	_current_rendered_ship_id = -1
	_lbl_hp = null
	_lbl_hp_sub = null
	_lbl_shield = null
	_lbl_shield_sub = null
	_lbl_speed = null
	_lbl_speed_sub = null
	_lbl_dmg = null
	_lbl_dmg_sub = null
	_lbl_heal = null
	_lbl_vision = null
	_lbl_level = null
	_exp_bar = null
	_exp_lbl = null
	_vital_hp_bar = null
	_vital_hp_lbl = null
	_vital_sh_bar = null
	_vital_sh_lbl = null
	_card_hp = null
	_card_shield = null
	_card_dmg = null
	_card_speed = null
	for n in get_children():
		remove_child(n)
		n.queue_free()


func _structure_signature(player) -> String:
	var parts := [str(player.current_ship_id)]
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


func _rebuild_full(player, sig: String) -> void:
	var last_scroll_v := -1
	var prev_scroll := _find_scroll_container()
	if prev_scroll:
		last_scroll_v = prev_scroll.scroll_vertical

	_invalidate()
	_build_ui(player)
	_structure_sig = sig
	_built = true
	_apply_responsive_columns()

	if last_scroll_v >= 0:
		var scroll := _find_scroll_container()
		if scroll:
			scroll.scroll_vertical = last_scroll_v
			scroll.set_deferred("scroll_vertical", last_scroll_v)


func _refresh_values(player) -> void:
	if not _built or not is_instance_valid(_content_v):
		_built = false
		update_ui()
		return

	var ship_base := _get_ship_base(player)
	var equip_mods := _get_equipment_modifiers(player)
	var sphere_mods := _get_sphere_modifiers(player)
	var talent_bonuses := _get_talent_bonuses(player)
	var final_stats := _calculate_final(player, ship_base, equip_mods, sphere_mods, talent_bonuses)

	if is_instance_valid(_lbl_hp):
		_lbl_hp.text = _format_number(final_stats.hp)
	if is_instance_valid(_lbl_hp_sub):
		_lbl_hp_sub.text = "Regen +%s/s" % _format_number(player.hp_regen)
	if is_instance_valid(_lbl_shield):
		_lbl_shield.text = _format_number(final_stats.shield)
	if is_instance_valid(_lbl_shield_sub):
		_lbl_shield_sub.text = "Regen +%s/s" % _format_number(player.sh_regen)
	if is_instance_valid(_lbl_speed):
		var spd_state := _get_speed_display_state(player, final_stats.speed)
		_lbl_speed.text = _format_number(spd_state.speed)
		_lbl_speed.add_theme_color_override("font_color", spd_state.color)
		if is_instance_valid(_lbl_speed_sub):
			_lbl_speed_sub.text = _get_speed_status_label(player, spd_state)
	if is_instance_valid(_lbl_dmg):
		_lbl_dmg.text = _format_number(final_stats.damage)
	if is_instance_valid(_lbl_dmg_sub):
		_lbl_dmg_sub.text = "Base %s  |  Armas +%s" % [_format_number(ship_base.base_dmg), _format_number(equip_mods.total_weapons_dmg)]
	if is_instance_valid(_lbl_heal):
		_lbl_heal.text = _fmt_heal_bonus(final_stats.heal_pct, final_stats.heal_flat)
	if is_instance_valid(_lbl_vision):
		_lbl_vision.text = _format_number(final_stats.vision)
	if is_instance_valid(_lbl_level):
		_lbl_level.text = "NV. %d" % int(player.level)

	_update_3d_ship_model(int(player.current_ship_id))
	_update_exp_refs(player)
	_update_vital_bars_values(player, final_stats.hp, final_stats.shield)
	_update_hero_tooltips(ship_base, equip_mods, sphere_mods, talent_bonuses, final_stats)

	var equip_count: int = equip_mods.weapons.size() + equip_mods.shields.size() + equip_mods.engines.size() + equip_mods.extras.size()
	if is_instance_valid(_btn_tab_equip):
		_btn_tab_equip.text = "EQUIPO (%d)" % equip_count

	if is_instance_valid(_equip_box):
		var eq_sig := str(player.equipped)
		if eq_sig != _last_equip_sig:
			_last_equip_sig = eq_sig
			_clear_children(_equip_box)
			_populate_equipment_section(_equip_box, equip_mods)


func _update_vital_bars_live(player) -> void:
	if not is_instance_valid(_vital_hp_bar) and not is_instance_valid(_vital_sh_bar):
		return
	var max_hp := float(player.max_hp) if ("max_hp" in player and float(player.max_hp) > 0.0) else (_vital_hp_bar.max_value if is_instance_valid(_vital_hp_bar) else 100.0)
	var max_sh := float(player.max_shield) if ("max_shield" in player and float(player.max_shield) >= 0.0) else (_vital_sh_bar.max_value if is_instance_valid(_vital_sh_bar) else 0.0)
	_update_vital_bars_values(player, max_hp, max_sh)


func _update_vital_bars_values(player, max_hp: float, max_sh: float) -> void:
	if is_instance_valid(_vital_hp_bar):
		var cur_hp := clampf(float(player.current_hp), 0.0, maxf(1.0, max_hp))
		_vital_hp_bar.max_value = maxf(1.0, max_hp)
		_vital_hp_bar.value = cur_hp
		if is_instance_valid(_vital_hp_lbl):
			_vital_hp_lbl.text = "%s / %s" % [_format_number(cur_hp), _format_number(max_hp)]
	if is_instance_valid(_vital_sh_bar):
		var cur_sh := clampf(float(player.current_shield), 0.0, maxf(1.0, max_sh))
		_vital_sh_bar.max_value = maxf(1.0, max_sh)
		_vital_sh_bar.value = cur_sh if max_sh > 0.0 else 0.0
		if is_instance_valid(_vital_sh_lbl):
			_vital_sh_lbl.text = "%s / %s" % [_format_number(cur_sh), _format_number(max_sh)]


func _update_exp_refs(player) -> void:
	if not is_instance_valid(_exp_lbl):
		return
	var next_exp := floorf(1000.0 * pow(max(1, player.level), 1.5))
	var pct := clampf((player.current_exp / next_exp) * 100.0, 0.0, 100.0) if next_exp > 0.0 else 0.0
	_exp_lbl.text = "EXP %d%%  (%s / %s)" % [int(pct), _format_number(player.current_exp), _format_number(next_exp)]
	if is_instance_valid(_exp_bar):
		_exp_bar.value = pct


func _clear_children(c) -> void:
	if not is_instance_valid(c):
		return
	for n in c.get_children():
		c.remove_child(n)
		n.queue_free()


func _fmt_heal_bonus(heal_pct: float, heal_flat: float) -> String:
	var pct_num := roundi(heal_pct * 100.0)
	var flat_num := roundi(heal_flat)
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
	var master := get_node_or_null("StatsMasterVBox")
	if not master:
		return null
	for n in master.get_children():
		if n is ScrollContainer:
			return n
	return null


# ==============================================================================
# CONSTRUCCIÓN PRINCIPAL DE LA HOJA DE PILOTO AAA
# ==============================================================================

func _build_ui(player) -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_PASS

	var ship_base := _get_ship_base(player)
	var equip_mods := _get_equipment_modifiers(player)
	var sphere_mods := _get_sphere_modifiers(player)
	var talent_bonuses := _get_talent_bonuses(player)
	var final_stats := _calculate_final(player, ship_base, equip_mods, sphere_mods, talent_bonuses)

	var master_v := VBoxContainer.new()
	master_v.name = "StatsMasterVBox"
	master_v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	master_v.add_theme_constant_override("separation", 8)
	master_v.mouse_filter = Control.MOUSE_FILTER_PASS
	master_v.clip_contents = true
	add_child(master_v)

	# 1. TARJETA DE IDENTIDAD / HERO BANNER (Fija arriba, estilo PoE)
	master_v.add_child(_build_pilot_hero_banner(player, final_stats))

	# 2. BARRA DE SUB-PESTAÑAS (RESUMEN | EQUIPO | SINERGIAS)
	var equip_count: int = equip_mods.weapons.size() + equip_mods.shields.size() + equip_mods.engines.size() + equip_mods.extras.size()
	var syn_count: int = _count_active_synergies(player)
	master_v.add_child(_build_subtab_bar(equip_count, syn_count))

	# 3. SCROLL CONTAINER PARA LA PESTAÑA ACTIVA
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.mouse_filter = Control.MOUSE_FILTER_PASS
	master_v.add_child(scroll)

	var content_v := VBoxContainer.new()
	content_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content_v.add_theme_constant_override("separation", 10)
	content_v.mouse_filter = Control.MOUSE_FILTER_PASS
	scroll.add_child(content_v)
	_content_v = content_v

	# Páginas de cada pestaña
	var page_overview := _build_overview_page(player, ship_base, equip_mods, sphere_mods, talent_bonuses, final_stats)
	var page_equipment := _build_equipment_page(player, ship_base, equip_mods)
	var page_synergies := _build_synergies_page(player, sphere_mods)

	_tab_pages = [page_overview, page_equipment, page_synergies]
	for p in _tab_pages:
		content_v.add_child(p)

	_select_tab(_active_tab)
	_update_hero_tooltips(ship_base, equip_mods, sphere_mods, talent_bonuses, final_stats)


# --- 1. HERO BANNER: MEDALLÓN DE NAVE + EXP + VITALES ---
func _build_pilot_hero_banner(player, final_stats: Dictionary) -> Control:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", ForgedUIStyle.make_card_style(ForgedUIStyle.GOLD_PRIMARY, Color(0.052, 0.064, 0.086, 0.94), 3))

	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(h)

	# Visor 3D limpio sin contenedor ni marco: solo el GLB girando + placa Nivel abajo
	var medal_wrap := Control.new()
	medal_wrap.custom_minimum_size = Vector2(116, 94)
	medal_wrap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	medal_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(medal_wrap)

	var ship_icon_holder := Control.new()
	ship_icon_holder.position = Vector2(0, 0)
	ship_icon_holder.size = Vector2(116, 82)
	ship_icon_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	medal_wrap.add_child(ship_icon_holder)

	_setup_3d_ship_viewport(ship_icon_holder)
	_update_3d_ship_model(int(player.current_ship_id))

	# Placa de nivel en oro envejecido debajo de la nave (único lugar donde se muestra el nivel)
	var lvl_badge := PanelContainer.new()
	lvl_badge.position = Vector2(32, 74)
	lvl_badge.custom_minimum_size = Vector2(52, 18)
	var sb_lvl := StyleBoxFlat.new()
	sb_lvl.bg_color = Color(0.06, 0.05, 0.03, 0.98)
	sb_lvl.border_color = ForgedUIStyle.GOLD_BRIGHT
	sb_lvl.set_border_width_all(1)
	sb_lvl.set_corner_radius_all(3)
	sb_lvl.content_margin_left = 4
	sb_lvl.content_margin_right = 4
	sb_lvl.content_margin_top = 1
	sb_lvl.content_margin_bottom = 1
	lvl_badge.add_theme_stylebox_override("panel", sb_lvl)
	medal_wrap.add_child(lvl_badge)

	_lbl_level = Label.new()
	_lbl_level.text = "NV. %d" % int(player.level)
	_lbl_level.theme_type_variation = &"ForgedValue"
	_lbl_level.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lbl_level.add_theme_font_size_override("font_size", 9)
	_lbl_level.add_theme_color_override("font_color", ForgedUIStyle.GOLD_BRIGHT)
	lvl_badge.add_child(_lbl_level)

	# Columna derecha: Nombre de nave + Vitales en vivo + Barra de EXP
	var right_v := VBoxContainer.new()
	right_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_v.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	right_v.add_theme_constant_override("separation", 5)
	right_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(right_v)

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 6)
	right_v.add_child(top_row)

	var ship_name_lbl := Label.new()
	ship_name_lbl.text = _get_ship_name(player.current_ship_id).to_upper()
	ship_name_lbl.theme_type_variation = &"ForgedTitle"
	ship_name_lbl.add_theme_font_size_override("font_size", 12)
	ship_name_lbl.add_theme_color_override("font_color", ForgedUIStyle.TEXT_TITLE)
	ship_name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ship_name_lbl.clip_text = true
	top_row.add_child(ship_name_lbl)

	var ship_id_lbl := Label.new()
	ship_id_lbl.text = "CHASIS #%s" % str(player.current_ship_id)
	ship_id_lbl.add_theme_font_size_override("font_size", 9)
	ship_id_lbl.add_theme_color_override("font_color", ForgedUIStyle.TEXT_MUTED)
	top_row.add_child(ship_id_lbl)

	# Vitales: Casco (HP) y Escudo
	var vitals_row := HBoxContainer.new()
	vitals_row.add_theme_constant_override("separation", 8)
	right_v.add_child(vitals_row)

	var hp_pack := _make_vital_bar("CASCO", StatColors.HP, float(player.current_hp), final_stats.hp)
	_vital_hp_bar = hp_pack.bar
	_vital_hp_lbl = hp_pack.lbl
	vitals_row.add_child(hp_pack.root)

	var sh_pack := _make_vital_bar("ESCUDO", StatColors.SHIELD, float(player.current_shield), final_stats.shield)
	_vital_sh_bar = sh_pack.bar
	_vital_sh_lbl = sh_pack.lbl
	vitals_row.add_child(sh_pack.root)

	# Barra de Experiencia
	var exp_box := VBoxContainer.new()
	exp_box.add_theme_constant_override("separation", 2)
	right_v.add_child(exp_box)

	var next_exp := floorf(1000.0 * pow(max(1, player.level), 1.5))
	var pct := clampf((player.current_exp / next_exp) * 100.0, 0.0, 100.0) if next_exp > 0.0 else 0.0

	_exp_lbl = Label.new()
	_exp_lbl.text = "EXP %d%%  (%s / %s)" % [int(pct), _format_number(player.current_exp), _format_number(next_exp)]
	_exp_lbl.add_theme_font_size_override("font_size", 9)
	_exp_lbl.add_theme_color_override("font_color", ForgedUIStyle.TEXT_SECONDARY)
	exp_box.add_child(_exp_lbl)

	_exp_bar = ProgressBar.new()
	_exp_bar.custom_minimum_size = Vector2(0, 7)
	_exp_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_exp_bar.show_percentage = false
	_exp_bar.min_value = 0.0
	_exp_bar.max_value = 100.0
	_exp_bar.value = pct
	_exp_bar.add_theme_stylebox_override("background", ForgedUIStyle.make_bar_bg_style(ForgedUIStyle.GOLD_MUTED))
	_exp_bar.add_theme_stylebox_override("fill", ForgedUIStyle.make_bar_fill_style(ForgedUIStyle.GOLD_PRIMARY))
	exp_box.add_child(_exp_bar)

	return card


func _make_vital_bar(tag: String, col: Color, cur_val: float, max_val: float) -> Dictionary:
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 2)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 4)
	v.add_child(head)

	var t_lbl := Label.new()
	t_lbl.text = tag
	t_lbl.add_theme_font_size_override("font_size", 8)
	t_lbl.add_theme_color_override("font_color", Color(col.r, col.g, col.b, 0.90))
	head.add_child(t_lbl)

	var val_lbl := Label.new()
	val_lbl.text = "%s / %s" % [_format_number(cur_val), _format_number(max_val)]
	val_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	val_lbl.add_theme_font_size_override("font_size", 9)
	val_lbl.add_theme_color_override("font_color", ForgedUIStyle.TEXT_PRIMARY)
	val_lbl.clip_text = true
	head.add_child(val_lbl)

	var pb := ProgressBar.new()
	pb.custom_minimum_size = Vector2(0, 6)
	pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pb.show_percentage = false
	pb.min_value = 0.0
	pb.max_value = maxf(1.0, max_val)
	pb.value = clampf(cur_val, 0.0, maxf(1.0, max_val))
	pb.add_theme_stylebox_override("background", ForgedUIStyle.make_bar_bg_style(Color(col.r, col.g, col.b, 0.35)))
	pb.add_theme_stylebox_override("fill", ForgedUIStyle.make_bar_fill_style(col))
	v.add_child(pb)

	return {"root": v, "bar": pb, "lbl": val_lbl}


# ==============================================================================
# VISOR 3D DE LA NAVE (GLB GIRANDO — paridad con PlayerInventoryUI)
# ==============================================================================
func _setup_3d_ship_viewport(parent: Control) -> void:
	_ship_vp_container = SubViewportContainer.new()
	_ship_vp_container.stretch = true
	_ship_vp_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ship_vp_container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	parent.add_child(_ship_vp_container)

	_ship_sub_viewport = SubViewport.new()
	_ship_sub_viewport.own_world_3d = true
	_ship_sub_viewport.transparent_bg = true
	_ship_sub_viewport.msaa_3d = Viewport.MSAA_DISABLED
	_ship_sub_viewport.positional_shadow_atlas_size = 0
	if "use_hdr_3d" in _ship_sub_viewport:
		_ship_sub_viewport.use_hdr_3d = false
	_ship_vp_container.add_child(_ship_sub_viewport)

	var node3d := Node3D.new()
	_ship_sub_viewport.add_child(node3d)

	var env := WorldEnvironment.new()
	var w_env := Environment.new()
	w_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	w_env.ambient_light_color = Color(0.22, 0.27, 0.36)
	w_env.ambient_light_energy = 0.75
	w_env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment = w_env
	node3d.add_child(env)

	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_PERSPECTIVE
	cam.fov = 34.0
	cam.position = Vector3(0, 0.72, 2.05)
	node3d.add_child(cam)
	cam.look_at_from_position(cam.position, Vector3(0, 0.0, 0))

	var key_light := DirectionalLight3D.new()
	key_light.light_energy = 1.9
	key_light.light_color = Color(1.0, 0.95, 0.85)
	key_light.shadow_enabled = false
	key_light.rotation_degrees = Vector3(-35, 45, 0)
	node3d.add_child(key_light)

	var fill_light := DirectionalLight3D.new()
	fill_light.light_energy = 0.8
	fill_light.light_color = Color(0.4, 0.8, 1.0)
	fill_light.shadow_enabled = false
	fill_light.rotation_degrees = Vector3(25, -135, 0)
	node3d.add_child(fill_light)

	_ship_pivot = Node3D.new()
	_ship_pivot.name = "StatsShipPivot"
	_ship_pivot.scale = Vector3.ONE
	node3d.add_child(_ship_pivot)


func _update_3d_ship_model(ship_id: int) -> void:
	if not is_instance_valid(_ship_pivot):
		return
	if _current_rendered_ship_id == ship_id and _ship_pivot.get_child_count() > 0:
		return

	_current_rendered_ship_id = ship_id
	for c in _ship_pivot.get_children():
		_ship_pivot.remove_child(c)
		c.queue_free()

	var ship_data: Dictionary = {}
	if GameConstants.SHIP_MODELS:
		for s in GameConstants.SHIP_MODELS:
			if int(s.get("id", -1)) == ship_id:
				ship_data = s
				break

	var glb_path := ""
	if ship_data.has("assetPath") and str(ship_data.assetPath) != "":
		glb_path = str(ship_data.assetPath)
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
			var instance = model_scene.instantiate()
			_clean_internal_lights(instance)
			if ship_id >= 1 and ship_id <= 6:
				_make_materials_unshaded(instance)
			_ship_pivot.add_child(instance)
			var rx := float(ship_data.get("rotX", 0))
			var ry := float(ship_data.get("rotY", 0))
			var rz := float(ship_data.get("rotZ", 0))
			instance.rotation_degrees = Vector3(rx, ry, rz)
			_fit_ship_model_to_pivot(instance, 1.38)


func _fit_ship_model_to_pivot(model_root: Node3D, target_extent: float) -> void:
	var bounds := _compute_mesh_aabb(model_root)
	if bounds.size.length_squared() <= 0.0001:
		return
	var max_dim := maxf(bounds.size.x, maxf(bounds.size.y, bounds.size.z))
	if max_dim <= 0.0001:
		return
	var s := target_extent / max_dim
	model_root.scale = Vector3(s, s, s)
	var center := bounds.get_center() * s
	model_root.position = -center


func _compute_mesh_aabb(node: Node) -> AABB:
	var combined := AABB()
	var has_any := false
	var stack: Array = [[node, Transform3D.IDENTITY]]
	while not stack.is_empty():
		var pair: Array = stack.pop_back()
		var cur: Node = pair[0]
		var tr: Transform3D = pair[1]
		var next_tr := tr
		if cur is Node3D and cur != node:
			next_tr = tr * cur.transform
		if cur is MeshInstance3D and cur.mesh != null:
			var a: AABB = next_tr * cur.mesh.get_aabb()
			if not has_any:
				combined = a
				has_any = true
			else:
				combined = combined.merge(a)
		for ch in cur.get_children():
			stack.append([ch, next_tr])
	return combined


func _clean_internal_lights(node: Node) -> void:
	for child in node.get_children():
		if child is Light3D:
			child.queue_free()
		else:
			_clean_internal_lights(child)


func _make_materials_unshaded(node: Node) -> void:
	if node is MeshInstance3D:
		if node.material_override and node.material_override is BaseMaterial3D:
			if node.material_override.shading_mode != BaseMaterial3D.SHADING_MODE_UNSHADED:
				node.material_override = node.material_override.duplicate()
				node.material_override.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		else:
			var s_count: int = node.get_surface_override_material_count()
			if s_count == 0 and node.mesh:
				s_count = node.mesh.get_surface_count()
			for i in range(s_count):
				var mat = node.get_surface_override_material(i)
				if mat and mat is BaseMaterial3D:
					if mat.shading_mode != BaseMaterial3D.SHADING_MODE_UNSHADED:
						var dup = mat.duplicate()
						dup.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
						node.set_surface_override_material(i, dup)
	for c in node.get_children():
		_make_materials_unshaded(c)


# --- 2. BARRA DE SUB-PESTAÑAS ESTILO POE ---
func _build_subtab_bar(equip_count: int, syn_count: int) -> Control:
	var wrap := VBoxContainer.new()
	wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wrap.add_theme_constant_override("separation", 0)

	var bar := HBoxContainer.new()
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_theme_constant_override("separation", 4)
	wrap.add_child(bar)

	var defs := [
		["RESUMEN", TAB_OVERVIEW],
		["EQUIPO (%d)" % equip_count, TAB_EQUIPMENT],
		["SINERGIAS (%d)" % syn_count, TAB_SYNERGIES]
	]

	_tab_buttons.clear()
	_btn_tab_equip = null
	for d in defs:
		var idx: int = d[1]
		var btn := Button.new()
		btn.text = d[0]
		btn.focus_mode = Control.FOCUS_NONE
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.add_theme_font_size_override("font_size", 10)
		btn.pressed.connect(func(): _select_tab(idx))
		bar.add_child(btn)
		_tab_buttons.append(btn)
		if idx == TAB_EQUIPMENT:
			_btn_tab_equip = btn

	# Línea dorada de anclaje debajo de las pestañas
	var rule := ColorRect.new()
	rule.custom_minimum_size = Vector2(0, 1)
	rule.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rule.color = Color(ForgedUIStyle.GOLD_PRIMARY.r, ForgedUIStyle.GOLD_PRIMARY.g, ForgedUIStyle.GOLD_PRIMARY.b, 0.55)
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrap.add_child(rule)

	return wrap


func _select_tab(idx: int) -> void:
	_active_tab = clampi(idx, 0, max(0, _tab_pages.size() - 1))
	for i in range(_tab_pages.size()):
		if is_instance_valid(_tab_pages[i]):
			_tab_pages[i].visible = (i == _active_tab)
	for i in range(_tab_buttons.size()):
		var btn: Button = _tab_buttons[i]
		if not is_instance_valid(btn):
			continue
		var active := (i == _active_tab)
		btn.add_theme_stylebox_override("normal", ForgedUIStyle.make_tab_button_style(active, false))
		btn.add_theme_stylebox_override("hover", ForgedUIStyle.make_tab_button_style(active, true))
		btn.add_theme_stylebox_override("pressed", ForgedUIStyle.make_tab_button_style(true, false))
		btn.add_theme_color_override("font_color", ForgedUIStyle.GOLD_BRIGHT if active else ForgedUIStyle.TEXT_SECONDARY)
		btn.add_theme_color_override("font_hover_color", ForgedUIStyle.TEXT_TITLE)


# --- 3A. PESTAÑA RESUMEN (COMBATE, SECUNDARIOS, ESTADOS) ---
func _build_overview_page(player, ship_base: Dictionary, equip_mods: Dictionary, _sphere_mods: Dictionary, talent_bonuses: Dictionary, final_stats: Dictionary) -> VBoxContainer:
	var page := VBoxContainer.new()
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.add_theme_constant_override("separation", 10)
	page.mouse_filter = Control.MOUSE_FILTER_PASS

	page.add_child(ForgedUIStyle.make_ornate_section_header("ATRIBUTOS PRINCIPALES", ForgedUIStyle.GOLD_PRIMARY))

	# Grilla 2x2 (o 4x1 al ensanchar) de tarjetas Hero con iconos propios de Talentos
	_hero_grid = GridContainer.new()
	_hero_grid.columns = 2
	_hero_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hero_grid.add_theme_constant_override("h_separation", 8)
	_hero_grid.add_theme_constant_override("v_separation", 8)
	page.add_child(_hero_grid)

	var hp_card := _make_hero_stat_card(
		"VIDA MÁXIMA",
		_format_number(final_stats.hp),
		"Regen +%s/s" % _format_number(player.hp_regen),
		StatColors.HP,
		ForgedUIStyle.ICON_HP_SHIELD,
		false
	)
	_card_hp = hp_card.card
	_lbl_hp = hp_card.val_lbl
	_lbl_hp_sub = hp_card.sub_lbl
	_hero_grid.add_child(_card_hp)

	var sh_card := _make_hero_stat_card(
		"ESCUDO MÁXIMO",
		_format_number(final_stats.shield),
		"Regen +%s/s" % _format_number(player.sh_regen),
		StatColors.SHIELD,
		ForgedUIStyle.ICON_DEFENSE_ROOT,
		false
	)
	_card_shield = sh_card.card
	_lbl_shield = sh_card.val_lbl
	_lbl_shield_sub = sh_card.sub_lbl
	_hero_grid.add_child(_card_shield)

	var dmg_card := _make_hero_stat_card(
		"DAÑO DE COMBATE",
		_format_number(final_stats.damage),
		"Base %s  |  Armas +%s" % [_format_number(ship_base.base_dmg), _format_number(equip_mods.total_weapons_dmg)],
		StatColors.ATTACK,
		ForgedUIStyle.ICON_DAMAGE,
		true
	)
	_card_dmg = dmg_card.card
	_lbl_dmg = dmg_card.val_lbl
	_lbl_dmg_sub = dmg_card.sub_lbl
	_hero_grid.add_child(_card_dmg)

	var spd_state := _get_speed_display_state(player, final_stats.speed)
	var spd_card := _make_hero_stat_card(
		"VELOCIDAD",
		_format_number(spd_state.speed),
		_get_speed_status_label(player, spd_state),
		spd_state.color,
		ForgedUIStyle.ICON_SPEED,
		false
	)
	_card_speed = spd_card.card
	_lbl_speed = spd_card.val_lbl
	_lbl_speed_sub = spd_card.sub_lbl
	_hero_grid.add_child(_card_speed)

	# --- ATRIBUTOS SECUNDARIOS Y UTILIDAD ---
	page.add_child(ForgedUIStyle.make_ornate_section_header("UTILIDAD Y DEFENSAS", StatColors.RANGE))

	var sec_panel := PanelContainer.new()
	sec_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sec_panel.add_theme_stylebox_override("panel", ForgedUIStyle.make_card_style(ForgedUIStyle.STEEL_MID, ForgedUIStyle.BG_CARD_ALT, 2))
	page.add_child(sec_panel)

	_secondary_grid = GridContainer.new()
	_secondary_grid.columns = 2
	_secondary_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_secondary_grid.add_theme_constant_override("h_separation", 12)
	_secondary_grid.add_theme_constant_override("v_separation", 4)
	sec_panel.add_child(_secondary_grid)

	_lbl_heal = _add_kv_cell(_secondary_grid, "Bonus Curación", _fmt_heal_bonus(final_stats.heal_pct, final_stats.heal_flat), StatColors.HEAL)
	_lbl_vision = _add_kv_cell(_secondary_grid, "Rango de Visión", _format_number(final_stats.vision), StatColors.RANGE)

	# Mostrar además stats de combate avanzadas provenientes de talentos si están activas
	var extra_combat_keys := [
		["crit_chance", "Prob. Crítico", false],
		["crit_dmg", "Daño Crítico", false],
		["cooldown_reduction", "Reducción CD", false],
		["cast_time_reduction", "Reducción Cast", false],
		["fire_rate_pct", "Cadencia Fuego", false],
		["armor_pct", "Armadura", false],
		["evasion_pct", "Evasión", false],
		["ignore_shield_pct", "Perf. Escudo", false]
	]
	for ek in extra_combat_keys:
		var k: String = ek[0]
		var val := float(talent_bonuses.get(k, 0.0))
		if abs(val) > 0.0001:
			var pct_v := val * 100.0 if abs(val) < 1.0 else val
			var txt := ("+" if pct_v > 0.0 else "") + _format_number(pct_v) + "%"
			_add_kv_cell(_secondary_grid, ek[1], txt, StatColors.color_for_mod(k, val))

	return page


func _make_hero_stat_card(title_str: String, val_str: String, sub_str: String, accent: Color, icon_path: String, golden_frame: bool) -> Dictionary:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.mouse_filter = Control.MOUSE_FILTER_PASS
	card.add_theme_stylebox_override("panel", ForgedUIStyle.make_card_style(accent, ForgedUIStyle.BG_CARD, 3))

	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 9)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(h)

	var icon_box := ForgedUIStyle.make_framed_icon(icon_path, 42.0, golden_frame, accent)
	icon_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(icon_box)

	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	v.add_theme_constant_override("separation", 1)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(v)

	var title_lbl := Label.new()
	title_lbl.text = title_str
	title_lbl.add_theme_font_size_override("font_size", 9)
	title_lbl.add_theme_color_override("font_color", ForgedUIStyle.TEXT_SECONDARY)
	title_lbl.clip_text = true
	v.add_child(title_lbl)

	var val_lbl := Label.new()
	val_lbl.text = val_str
	val_lbl.theme_type_variation = &"ForgedValue"
	val_lbl.add_theme_font_size_override("font_size", 16)
	val_lbl.add_theme_color_override("font_color", accent)
	val_lbl.clip_text = true
	v.add_child(val_lbl)

	var sub_lbl := Label.new()
	sub_lbl.text = sub_str
	sub_lbl.add_theme_font_size_override("font_size", 9)
	sub_lbl.add_theme_color_override("font_color", ForgedUIStyle.TEXT_MUTED)
	sub_lbl.clip_text = true
	v.add_child(sub_lbl)

	return {"card": card, "val_lbl": val_lbl, "sub_lbl": sub_lbl}


func _update_hero_tooltips(ship_base: Dictionary, equip_mods: Dictionary, sphere_mods: Dictionary, talent_bonuses: Dictionary, final_stats: Dictionary) -> void:
	if is_instance_valid(_card_hp):
		var lines := [
			"DESGLOSE DE VIDA MÁXIMA",
			"• Base de Nave: %s" % _format_number(ship_base.hp),
			"• Equipamiento: +%s  |  %+.1f%%" % [_format_number(equip_mods.total_hp), equip_mods.hp_mod_pct],
			"• Esferas: +%s  |  %+.1f%%" % [_format_number(sphere_mods.get("hp_flat", 0.0)), sphere_mods.get("hp_pct", 0.0)],
			"• Talentos: %+.1f%%" % (float(talent_bonuses.get("hp_pct", 0.0)) * 100.0),
			"• Final Calculado: %s" % _format_number(final_stats.hp)
		]
		_card_hp.tooltip_text = "\n".join(lines)

	if is_instance_valid(_card_shield):
		var lines := [
			"DESGLOSE DE ESCUDO MÁXIMO",
			"• Base de Nave: %s" % _format_number(ship_base.shield),
			"• Equipamiento: +%s  |  %+.1f%%" % [_format_number(equip_mods.total_shield), equip_mods.shield_mod_pct],
			"• Esferas: +%s  |  %+.1f%%" % [_format_number(sphere_mods.get("shield_flat", 0.0)), sphere_mods.get("shield_pct", 0.0)],
			"• Talentos: %+.1f%%" % (float(talent_bonuses.get("sh_pct", 0.0)) * 100.0),
			"• Final Calculado: %s" % _format_number(final_stats.shield)
		]
		_card_shield.tooltip_text = "\n".join(lines)

	if is_instance_valid(_card_dmg):
		var t_dmg := (float(talent_bonuses.get("dmg_pct", 0.0)) + float(talent_bonuses.get("laser_dmg_pct", 0.0))) * 100.0
		var lines := [
			"DESGLOSE DE DAÑO",
			"• Daño Base Nave: %s" % _format_number(ship_base.base_dmg),
			"• Armas Equipadas: +%s" % _format_number(equip_mods.total_weapons_dmg),
			"• Mod. Equipamiento: +%s  |  %+.1f%%" % [_format_number(equip_mods.dmg_mod_flat), equip_mods.dmg_mod_pct],
			"• Esferas: %+.1f%%" % float(sphere_mods.get("dmg_pct", 0.0)),
			"• Talentos: %+.1f%%" % t_dmg,
			"• Final Calculado: %s" % _format_number(final_stats.damage)
		]
		_card_dmg.tooltip_text = "\n".join(lines)

	if is_instance_valid(_card_speed):
		var lines := [
			"DESGLOSE DE VELOCIDAD",
			"• Base de Nave: %s" % _format_number(ship_base.speed),
			"• Motores y Equipo: +%s  |  %+.1f%%" % [_format_number(equip_mods.total_speed), equip_mods.speed_mod_pct],
			"• Esferas: +%s  |  %+.1f%%" % [_format_number(sphere_mods.get("speed_flat", 0.0)), sphere_mods.get("speed_pct", 0.0)],
			"• Talentos: %+.1f%%" % (float(talent_bonuses.get("speed_pct", 0.0)) * 100.0),
			"• Final Efectivo: %s" % _format_number(final_stats.speed)
		]
		_card_speed.tooltip_text = "\n".join(lines)


func _get_speed_status_label(player, spd_state: Dictionary) -> String:
	if spd_state.speed <= 0.0:
		return "INMOVILIZADO"
	if spd_state.color == StatColors.NEGATIVE:
		return "RALENTIZADO"
	if is_instance_valid(player) and float(player.get("electron_speed_buff_timer") if player.get("electron_speed_buff_timer") != null else 0.0) > 0.0:
		return "IMPULSO ACTIVO"
	return "Propulsión nominal"


# --- 3B. PESTAÑA EQUIPAMIENTO (BASE + TOTALES + PIEZAS) ---
func _build_equipment_page(player, ship_base: Dictionary, equip_mods: Dictionary) -> VBoxContainer:
	var page := VBoxContainer.new()
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.add_theme_constant_override("separation", 10)
	page.mouse_filter = Control.MOUSE_FILTER_PASS

	# Chasis base de la nave
	page.add_child(ForgedUIStyle.make_ornate_section_header("ATRIBUTOS BASE DE NAVE", ForgedUIStyle.STEEL_LIGHT))

	var base_card := PanelContainer.new()
	base_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	base_card.add_theme_stylebox_override("panel", ForgedUIStyle.make_card_style(ForgedUIStyle.STEEL_MID, ForgedUIStyle.BG_CARD_ALT, 2))
	page.add_child(base_card)

	_base_grid = GridContainer.new()
	_base_grid.columns = 2
	_base_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_base_grid.add_theme_constant_override("h_separation", 10)
	_base_grid.add_theme_constant_override("v_separation", 4)
	base_card.add_child(_base_grid)

	_add_kv_cell(_base_grid, "HP Base", _format_number(ship_base.hp), StatColors.HP)
	_add_kv_cell(_base_grid, "Escudo Base", _format_number(ship_base.shield), StatColors.SHIELD)
	_add_kv_cell(_base_grid, "Daño Base", _format_number(ship_base.base_dmg), StatColors.ATTACK)
	_add_kv_cell(_base_grid, "Velocidad Base", _format_number(ship_base.speed), StatColors.SPEED)
	_add_kv_cell(_base_grid, "Visión Base", _format_number(ship_base.vision), StatColors.RANGE)

	# Equipamiento dinámico
	page.add_child(ForgedUIStyle.make_ornate_section_header("EQUIPAMIENTO INSTALADO", StatColors.ATTACK))

	_equip_box = VBoxContainer.new()
	_equip_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_equip_box.add_theme_constant_override("separation", 6)
	page.add_child(_equip_box)
	_last_equip_sig = str(player.equipped)
	_populate_equipment_section(_equip_box, equip_mods)

	return page


func _populate_equipment_section(parent: Control, equip_mods: Dictionary) -> void:
	# Tarjeta dorada de totales primero para lectura instantánea
	var has_totals: bool = (
		equip_mods.total_hp != 0.0 or equip_mods.hp_mod_pct != 0.0
		or equip_mods.total_shield != 0.0 or equip_mods.shield_mod_pct != 0.0
		or equip_mods.total_speed != 0.0 or equip_mods.speed_mod_pct != 0.0
		or equip_mods.total_dmg != 0.0 or equip_mods.get("dmg_mod_pct", 0.0) != 0.0
	)
	if has_totals:
		var tot_card := PanelContainer.new()
		tot_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tot_card.add_theme_stylebox_override("panel", ForgedUIStyle.make_card_style(ForgedUIStyle.GOLD_PRIMARY, Color(0.085, 0.078, 0.052, 0.90), 3))
		parent.add_child(tot_card)

		var tot_v := VBoxContainer.new()
		tot_v.add_theme_constant_override("separation", 5)
		tot_card.add_child(tot_v)

		var tot_title := Label.new()
		tot_title.text = "RESUMEN TOTAL DE EQUIPAMIENTO"
		tot_title.theme_type_variation = &"ForgedSection"
		tot_title.add_theme_font_size_override("font_size", 10)
		tot_title.add_theme_color_override("font_color", ForgedUIStyle.GOLD_BRIGHT)
		tot_v.add_child(tot_title)

		var tot_flow := HFlowContainer.new()
		tot_flow.add_theme_constant_override("h_separation", 6)
		tot_flow.add_theme_constant_override("v_separation", 5)
		tot_v.add_child(tot_flow)

		if equip_mods.total_dmg != 0.0 or equip_mods.get("dmg_mod_pct", 0.0) != 0.0:
			tot_flow.add_child(_make_summary_chip("Daño", equip_mods.total_dmg, equip_mods.get("dmg_mod_pct", 0.0), StatColors.ATTACK))
		if equip_mods.total_hp != 0.0 or equip_mods.hp_mod_pct != 0.0:
			tot_flow.add_child(_make_summary_chip("HP", equip_mods.total_hp, equip_mods.hp_mod_pct, StatColors.HP))
		if equip_mods.total_shield != 0.0 or equip_mods.shield_mod_pct != 0.0:
			tot_flow.add_child(_make_summary_chip("Escudo", equip_mods.total_shield, equip_mods.shield_mod_pct, StatColors.SHIELD))
		if equip_mods.total_speed != 0.0 or equip_mods.speed_mod_pct != 0.0:
			tot_flow.add_child(_make_summary_chip("Velocidad", equip_mods.total_speed, equip_mods.speed_mod_pct, StatColors.SPEED))

	var any_items := false

	# Armas
	if equip_mods.weapons.size() > 0:
		any_items = true
		_add_category_label(parent, "ARMAS (%d)" % equip_mods.weapons.size(), StatColors.ATTACK)
		for w in equip_mods.weapons:
			var mods := [["Daño", w.base_dmg, true]]
			if w.get("dmg_mod", 0.0) != 0.0:
				mods.append(["Daño", w.dmg_mod, w.dmg_mod_flat])
			if w.hp_mod != 0.0:
				mods.append(["HP", w.hp_mod, w.hp_mod_flat])
			if w.get("shield_mod", 0.0) != 0.0:
				mods.append(["Escudo", w.shield_mod, w.shield_mod_flat])
			if w.speed_mod != 0.0:
				mods.append(["Vel.", w.speed_mod, w.speed_mod_flat])
			parent.add_child(_make_equipment_item_card(w.name, w.get("raw_item", {}), mods, StatColors.ATTACK, ForgedUIStyle.ICON_DAMAGE))

	# Escudos
	if equip_mods.shields.size() > 0:
		any_items = true
		_add_category_label(parent, "ESCUDOS (%d)" % equip_mods.shields.size(), StatColors.SHIELD)
		for s in equip_mods.shields:
			var mods := [["Escudo", s.base_val, true]]
			if s.get("dmg_mod", 0.0) != 0.0:
				mods.append(["Daño", s.dmg_mod, s.dmg_mod_flat])
			if s.hp_mod != 0.0:
				mods.append(["HP", s.hp_mod, s.hp_mod_flat])
			if s.get("shield_mod", 0.0) != 0.0:
				mods.append(["Escudo", s.shield_mod, s.shield_mod_flat])
			if s.speed_mod != 0.0:
				mods.append(["Vel.", s.speed_mod, s.speed_mod_flat])
			parent.add_child(_make_equipment_item_card(s.name, s.get("raw_item", {}), mods, StatColors.SHIELD, ForgedUIStyle.ICON_DEFENSE_ROOT))

	# Motores
	if equip_mods.engines.size() > 0:
		any_items = true
		_add_category_label(parent, "MOTORES (%d)" % equip_mods.engines.size(), StatColors.SPEED)
		for e in equip_mods.engines:
			var mods := [["Velocidad", e.base_val, true]]
			if e.get("dmg_mod", 0.0) != 0.0:
				mods.append(["Daño", e.dmg_mod, e.dmg_mod_flat])
			if e.shield_mod != 0.0:
				mods.append(["Escudo", e.shield_mod, e.shield_mod_flat])
			if e.hp_mod != 0.0:
				mods.append(["HP", e.hp_mod, e.hp_mod_flat])
			if e.get("speed_mod", 0.0) != 0.0:
				mods.append(["Vel.", e.speed_mod, e.speed_mod_flat])
			parent.add_child(_make_equipment_item_card(e.name, e.get("raw_item", {}), mods, StatColors.SPEED, ForgedUIStyle.ICON_SPEED))

	# Extras
	if equip_mods.extras.size() > 0:
		any_items = true
		_add_category_label(parent, "EXTRAS (%d)" % equip_mods.extras.size(), StatColors.SPECIAL)
		for x in equip_mods.extras:
			var mods := [["HP Base", x.base_val, true]]
			parent.add_child(_make_equipment_item_card(x.name, x.get("raw_item", {}), mods, StatColors.SPECIAL, ForgedUIStyle.ICON_HP_SHIELD))

	if not any_items:
		parent.add_child(_make_empty_notice("Sin equipamiento instalado en esta nave."))


func _make_equipment_item_card(item_name: String, raw_item: Dictionary, mods: Array, accent: Color, fallback_icon: String) -> PanelContainer:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", ForgedUIStyle.make_card_style(accent, ForgedUIStyle.BG_CARD, 2))

	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	card.add_child(h)

	# Icono real del ítem (o fallback de categoría) dentro de Marco Contenedor
	var slot_box := Control.new()
	slot_box.custom_minimum_size = Vector2(34, 34)
	slot_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slot_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(slot_box)

	var bg := ColorRect.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.offset_left = 2; bg.offset_top = 2; bg.offset_right = -2; bg.offset_bottom = -2
	bg.color = ForgedUIStyle.BG_VOID
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot_box.add_child(bg)

	var item_rect: TextureRect = null
	var mig = get_node_or_null("/root/ModelIconGenerator")
	if is_instance_valid(mig) and not raw_item.is_empty():
		item_rect = mig.make_icon_rect(raw_item, str(raw_item.get("icon", "")), Vector2(28, 28))
	if item_rect == null:
		item_rect = TextureRect.new()
		item_rect.texture = ForgedUIStyle.get_texture(fallback_icon)
		item_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		item_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		item_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	item_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	item_rect.offset_left = 3; item_rect.offset_top = 3; item_rect.offset_right = -3; item_rect.offset_bottom = -3
	slot_box.add_child(item_rect)

	var frame_tex := ForgedUIStyle.get_texture(ForgedUIStyle.TEX_FRAME_STEEL)
	if frame_tex != null:
		var fr := TextureRect.new()
		fr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		fr.texture = frame_tex
		fr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		fr.stretch_mode = TextureRect.STRETCH_SCALE
		fr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot_box.add_child(fr)

	# Nombre + chips de modificadores
	var right_v := VBoxContainer.new()
	right_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_v.add_theme_constant_override("separation", 4)
	h.add_child(right_v)

	var name_lbl := Label.new()
	name_lbl.text = item_name
	name_lbl.theme_type_variation = &"ForgedValue"
	name_lbl.add_theme_font_size_override("font_size", 10)
	name_lbl.add_theme_color_override("font_color", ForgedUIStyle.TEXT_PRIMARY)
	name_lbl.clip_text = true
	right_v.add_child(name_lbl)

	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 5)
	flow.add_theme_constant_override("v_separation", 3)
	right_v.add_child(flow)

	for m in mods:
		var stat_name: String = m[0]
		var val: float = float(m[1])
		var is_flat: bool = bool(m[2])
		if abs(val) < 0.0001:
			continue
		var sign_p := "+" if val > 0.0 else "-"
		var suf := "" if is_flat else "%"
		var col := StatColors.color_for_mod(stat_name, val)
		flow.add_child(_make_stat_pill("%s%s%s %s" % [sign_p, _format_number(abs(val)), suf, stat_name], col))

	return card


# --- 3C. PESTAÑA SINERGIAS (ESFERAS + TALENTOS + MEJORAS) ---
func _build_synergies_page(player, sphere_mods: Dictionary) -> VBoxContainer:
	var page := VBoxContainer.new()
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.add_theme_constant_override("separation", 10)
	page.mouse_filter = Control.MOUSE_FILTER_PASS

	# --- ESFERAS ---
	page.add_child(ForgedUIStyle.make_ornate_section_header("MATRIZ DE ESFERAS", StatColors.SPECIAL))

	var sm = player.get_node_or_null("SpheresManager")
	var config_spheres_display := []
	if NetworkManager and NetworkManager.server_config:
		config_spheres_display = NetworkManager.server_config.get("shopItems", {}).get("spheres", [])

	if is_instance_valid(sm):
		var has_any_sphere := false
		for i in range(min(sm.spheres_data.size(), 4)):
			var sd = sm.spheres_data[i]
			var sphere = sd.get("sphere")
			if sphere != null and typeof(sphere) == TYPE_DICTIONARY:
				has_any_sphere = true
				var s_name := str(sphere.get("name", sphere.get("id", "Esfera " + str(i + 1))))
				var s_color := str(sphere.get("type", sphere.get("sphereColor", "")))
				var s_display := s_name if (s_color == "" or s_color.to_lower() in s_name.to_lower()) else (s_name + " (" + s_color + ")")

				var sphere_id := str(sphere.get("id", ""))
				var master_stats_display = {}
				for ms in config_spheres_display:
					if str(ms.get("id", "")) == sphere_id:
						master_stats_display = ms.get("stats", {})
						break
				if master_stats_display.is_empty():
					master_stats_display = sphere.get("stats", {})

				var stat_entries := []
				if typeof(master_stats_display) == TYPE_DICTIONARY:
					for key in master_stats_display:
						stat_entries.append([str(key), float(master_stats_display[key])])
				elif typeof(master_stats_display) == TYPE_ARRAY:
					for entry in master_stats_display:
						if typeof(entry) == TYPE_DICTIONARY:
							stat_entries.append([str(entry.get("key", "")), float(entry.get("val", 0))])

				page.add_child(_make_sphere_card(i + 1, s_display, s_color, sphere, stat_entries))
		if not has_any_sphere:
			page.add_child(_make_empty_notice("Sin esferas instaladas en la matriz."))
	else:
		page.add_child(_make_empty_notice("Sistema de esferas no disponible."))

	# Total Esferas
	var has_sph_tot: bool = (
		sphere_mods.hp_flat != 0.0 or sphere_mods.hp_pct != 0.0
		or sphere_mods.shield_flat != 0.0 or sphere_mods.shield_pct != 0.0
		or sphere_mods.speed_flat != 0.0 or sphere_mods.speed_pct != 0.0
		or sphere_mods.dmg_pct != 0.0 or sphere_mods.heal_pct != 0.0
	)
	if has_sph_tot:
		var stot := PanelContainer.new()
		stot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		stot.add_theme_stylebox_override("panel", ForgedUIStyle.make_card_style(StatColors.SPECIAL, Color(0.08, 0.055, 0.11, 0.88), 3))
		page.add_child(stot)

		var sv := VBoxContainer.new()
		sv.add_theme_constant_override("separation", 5)
		stot.add_child(sv)

		var st_lbl := Label.new()
		st_lbl.text = "TOTAL BONIFICACIÓN DE ESFERAS"
		st_lbl.theme_type_variation = &"ForgedSection"
		st_lbl.add_theme_font_size_override("font_size", 10)
		st_lbl.add_theme_color_override("font_color", StatColors.SPECIAL)
		sv.add_child(st_lbl)

		var sflow := HFlowContainer.new()
		sflow.add_theme_constant_override("h_separation", 6)
		sflow.add_theme_constant_override("v_separation", 5)
		sv.add_child(sflow)

		if sphere_mods.hp_flat != 0.0 or sphere_mods.hp_pct != 0.0:
			sflow.add_child(_make_summary_chip("HP", sphere_mods.hp_flat, sphere_mods.hp_pct, StatColors.HP))
		if sphere_mods.shield_flat != 0.0 or sphere_mods.shield_pct != 0.0:
			sflow.add_child(_make_summary_chip("Escudo", sphere_mods.shield_flat, sphere_mods.shield_pct, StatColors.SHIELD))
		if sphere_mods.speed_flat != 0.0 or sphere_mods.speed_pct != 0.0:
			sflow.add_child(_make_summary_chip("Velocidad", sphere_mods.speed_flat, sphere_mods.speed_pct, StatColors.SPEED))
		if sphere_mods.dmg_pct != 0.0:
			sflow.add_child(_make_summary_chip("Daño", 0.0, sphere_mods.dmg_pct, StatColors.ATTACK))
		if sphere_mods.heal_pct != 0.0:
			sflow.add_child(_make_summary_chip("Curación", 0.0, sphere_mods.heal_pct, StatColors.HEAL))

	# --- BONIFICACIONES DE TALENTOS ---
	page.add_child(ForgedUIStyle.make_ornate_section_header("BONIFICACIONES DE TALENTOS", ForgedUIStyle.GOLD_PRIMARY))

	var ts = get_tree().get_first_node_in_group("talent_system")
	if is_instance_valid(ts):
		var bonuses: Dictionary = ts.get_bonuses()
		var active_bonuses := []
		for key in bonuses:
			var val := float(bonuses[key])
			if abs(val) > 0.0001:
				active_bonuses.append([str(key), val])

		if active_bonuses.size() > 0:
			var t_card := PanelContainer.new()
			t_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			t_card.add_theme_stylebox_override("panel", ForgedUIStyle.make_card_style(ForgedUIStyle.GOLD_MUTED, ForgedUIStyle.BG_CARD_ALT, 2))
			page.add_child(t_card)

			_talents_grid = GridContainer.new()
			_talents_grid.columns = 2
			_talents_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_talents_grid.add_theme_constant_override("h_separation", 12)
			_talents_grid.add_theme_constant_override("v_separation", 4)
			t_card.add_child(_talents_grid)

			for entry in active_bonuses:
				var k: String = entry[0]
				var val: float = entry[1]
				var is_flat := k.ends_with("_flat")
				var display_name := _get_effect_display_name(k)
				var prefix := "+" if val > 0.0 else ""
				var disp_val := (prefix + _format_number(val)) if is_flat else (prefix + _format_number(val * 100.0 if abs(val) < 1.0 else val) + "%")
				var lower_better := k.ends_with(":cd") or k.ends_with(":cooldown") or k.ends_with(":castTimeMs")
				_add_kv_cell(_talents_grid, display_name, disp_val, StatColors.color_for_mod(k, val, lower_better))
		else:
			page.add_child(_make_empty_notice("Sin puntos de talento asignados."))

		# Desbloqueos Activos
		var unlocks: Array = ts.get_talent_unlocks()
		if unlocks.size() > 0:
			page.add_child(ForgedUIStyle.make_ornate_section_header("DESBLOQUEOS CLAVE", ForgedUIStyle.GOLD_BRIGHT))
			var u_flow := HFlowContainer.new()
			u_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			u_flow.add_theme_constant_override("h_separation", 6)
			u_flow.add_theme_constant_override("v_separation", 6)
			page.add_child(u_flow)
			for uid in unlocks:
				u_flow.add_child(_make_stat_pill(str(uid), ForgedUIStyle.GOLD_BRIGHT))

		# Bonuses Dinámicos (Habilidades y Munición)
		var dynamic: Dictionary = ts.get_dynamic_bonuses()
		if dynamic.size() > 0:
			page.add_child(ForgedUIStyle.make_ornate_section_header("MEJORAS DE HABILIDADES Y MUNICIÓN", StatColors.CRIT))
			var d_card := PanelContainer.new()
			d_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			d_card.add_theme_stylebox_override("panel", ForgedUIStyle.make_card_style(StatColors.CRIT, ForgedUIStyle.BG_CARD_ALT, 2))
			page.add_child(d_card)

			var d_v := VBoxContainer.new()
			d_v.add_theme_constant_override("separation", 4)
			d_card.add_child(d_v)

			for key in dynamic:
				var d = dynamic[key]
				var val := float(d.get("val", 0.0))
				if abs(val) < 0.0001:
					continue
				var is_flat := bool(d.get("flat", false))
				var display_name := _format_dynamic_bonus_name(str(key))
				var prefix := "+" if val > 0.0 else ""
				var disp_val := (prefix + _format_number(val)) if is_flat else (prefix + _format_number(val * 100.0 if abs(val) < 1.0 else val) + "%")
				var k_str := str(key)
				var lower_better := k_str.ends_with(":cd") or k_str.ends_with(":cooldown") or k_str.ends_with(":castTimeMs")
				_add_kv_cell(d_v, display_name, disp_val, StatColors.color_for_mod(k_str, val, lower_better))
	else:
		page.add_child(_make_empty_notice("Sistema de talentos no disponible."))

	return page


func _make_sphere_card(slot_num: int, title_str: String, color_type: String, raw_sphere: Dictionary, stat_entries: Array) -> PanelContainer:
	var accent := _color_for_sphere_type(color_type, title_str)
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", ForgedUIStyle.make_card_style(accent, ForgedUIStyle.BG_CARD, 2))

	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	card.add_child(h)

	var tex_path := _icon_path_for_sphere(color_type, title_str, raw_sphere)
	var icon_box := ForgedUIStyle.make_framed_icon(tex_path, 36.0, false, accent)
	icon_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(icon_box)

	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 4)
	h.add_child(v)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 6)
	v.add_child(top)

	var slot_lbl := Label.new()
	slot_lbl.text = "SLOT %d" % slot_num
	slot_lbl.add_theme_font_size_override("font_size", 8)
	slot_lbl.add_theme_color_override("font_color", accent)
	top.add_child(slot_lbl)

	var name_lbl := Label.new()
	name_lbl.text = title_str
	name_lbl.theme_type_variation = &"ForgedValue"
	name_lbl.add_theme_font_size_override("font_size", 10)
	name_lbl.add_theme_color_override("font_color", ForgedUIStyle.TEXT_PRIMARY)
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_lbl.clip_text = true
	top.add_child(name_lbl)

	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 5)
	flow.add_theme_constant_override("v_separation", 3)
	v.add_child(flow)

	for entry in stat_entries:
		var k: String = entry[0]
		var val: float = float(entry[1])
		if abs(val) < 0.0001:
			continue
		var display := _get_stat_key_display(k)
		var is_pct := k.ends_with("Pct") or k.ends_with("pct") or k.ends_with("_pct")
		var prefix := "+" if val > 0.0 else ""
		var txt := (prefix + _format_number(val * 100.0 if abs(val) < 1.0 else val) + "%") if is_pct else (prefix + _format_number(val))
		flow.add_child(_make_stat_pill("%s %s" % [txt, display], StatColors.color_for_mod(k, val)))

	return card


func _color_for_sphere_type(s_type: String, s_name: String) -> Color:
	var low := (s_type + " " + s_name).to_lower()
	if "roja" in low or "red" in low or "ataque" in low:
		return StatColors.ATTACK
	if "azul" in low or "blue" in low or "defensa" in low:
		return StatColors.SHIELD
	if "verde" in low or "green" in low or "cura" in low:
		return StatColors.HEAL
	if "amarilla" in low or "yellow" in low or "util" in low:
		return StatColors.SPEED
	return StatColors.SPECIAL


func _icon_path_for_sphere(s_type: String, s_name: String, raw_sphere: Dictionary) -> String:
	var explicit := str(raw_sphere.get("icon", "")).strip_edges()
	if explicit != "" and ResourceLoader.exists(explicit):
		return explicit
	var low := (s_type + " " + s_name).to_lower()
	if "roja" in low or "red" in low or "ataque" in low:
		return "res://assets/Esferas/EsferaRoja1.png"
	if "azul" in low or "blue" in low or "defensa" in low:
		return "res://assets/Esferas/EsferaAzul1.png"
	if "verde" in low or "green" in low or "cura" in low:
		return "res://assets/Esferas/EsferaVerde1.png"
	if "amarilla" in low or "yellow" in low or "util" in low:
		return "res://assets/Esferas/EsferaAmarilla1.png"
	return ForgedUIStyle.ICON_COOLDOWN


func _count_active_synergies(player) -> int:
	var total := 0
	var sm = player.get_node_or_null("SpheresManager")
	if is_instance_valid(sm):
		for sd in sm.spheres_data:
			if typeof(sd.get("sphere")) == TYPE_DICTIONARY:
				total += 1
	var ts = get_tree().get_first_node_in_group("talent_system")
	if is_instance_valid(ts):
		for k in ts.get_bonuses():
			if abs(float(ts.get_bonuses()[k])) > 0.0001:
				total += 1
		total += ts.get_talent_unlocks().size()
	return total


# ==============================================================================
# HELPERS VISUALES COMPACTOS
# ==============================================================================

func _add_kv_cell(parent: Control, label_txt: String, val_txt: String, val_color: Color) -> Label:
	var row := PanelContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.036, 0.044, 0.060, 0.65)
	sb.border_color = Color(ForgedUIStyle.STEEL_DARK.r, ForgedUIStyle.STEEL_DARK.g, ForgedUIStyle.STEEL_DARK.b, 0.85)
	sb.border_width_bottom = 1
	sb.set_corner_radius_all(2)
	sb.content_margin_left = 7
	sb.content_margin_right = 7
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	row.add_theme_stylebox_override("panel", sb)
	parent.add_child(row)

	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	row.add_child(h)

	var dot := ColorRect.new()
	dot.custom_minimum_size = Vector2(3, 10)
	dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	dot.color = Color(val_color.r, val_color.g, val_color.b, 0.85)
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(dot)

	var l := Label.new()
	l.text = label_txt
	l.add_theme_font_size_override("font_size", 10)
	l.add_theme_color_override("font_color", ForgedUIStyle.TEXT_SECONDARY)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.clip_text = true
	h.add_child(l)

	var v := Label.new()
	v.text = val_txt
	v.theme_type_variation = &"ForgedValue"
	v.add_theme_font_size_override("font_size", 10)
	v.add_theme_color_override("font_color", val_color)
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	h.add_child(v)
	return v


func _make_stat_pill(txt: String, accent: Color) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", ForgedUIStyle.make_chip_style(accent, 0.16))
	var lbl := Label.new()
	lbl.text = txt
	lbl.theme_type_variation = &"ForgedValue"
	lbl.add_theme_font_size_override("font_size", 9)
	lbl.add_theme_color_override("font_color", Color(
		lerpf(accent.r, 1.0, 0.22),
		lerpf(accent.g, 1.0, 0.22),
		lerpf(accent.b, 1.0, 0.22),
		1.0
	))
	p.add_child(lbl)
	return p


func _make_summary_chip(label: String, flat_val: float, pct_val: float, fallback_col: Color) -> PanelContainer:
	var parts := []
	if abs(flat_val) > 0.0001:
		parts.append(("+" if flat_val > 0.0 else "") + _format_number(flat_val))
	if abs(pct_val) > 0.0001:
		parts.append(("+" if pct_val > 0.0 else "") + _format_number(pct_val) + "%")
	var net := flat_val if abs(flat_val) > 0.0001 else pct_val
	var col := StatColors.NEGATIVE if net < 0.0 else fallback_col
	return _make_stat_pill("%s: %s" % [label, " / ".join(parts)], col)


func _add_category_label(parent: Control, txt: String, col: Color) -> void:
	var l := Label.new()
	l.text = txt
	l.theme_type_variation = &"ForgedSection"
	l.add_theme_font_size_override("font_size", 9)
	l.add_theme_color_override("font_color", col)
	parent.add_child(l)


func _make_empty_notice(txt: String) -> Label:
	var l := Label.new()
	l.text = txt
	l.add_theme_font_size_override("font_size", 10)
	l.add_theme_color_override("font_color", ForgedUIStyle.TEXT_MUTED)
	return l


# ==============================================================================
# RECOLECCIÓN Y CÁLCULO DE DATOS (Paridad 100% con el servidor)
# ==============================================================================

func _get_ship_base(player) -> Dictionary:
	var result := {"hp": 3000.0, "shield": 1000.0, "speed": 300.0, "base_dmg": 100.0, "vision": 1300.0}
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
	var result := {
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
			if typeof(item) != TYPE_DICTIONARY:
				continue
			var wid := str(item.get("id", ""))
			if wid != "":
				result.weapon_ids.append(wid)
			var w := {
				"name": str(item.get("name", item.get("id", "Arma"))),
				"raw_item": item,
				"base_dmg": float(item.get("base", 0)),
				"dmg_mod": 0.0, "dmg_mod_flat": false,
				"hp_mod": 0.0, "hp_mod_flat": false,
				"shield_mod": 0.0, "shield_mod_flat": false,
				"speed_mod": 0.0, "speed_mod_flat": false
			}
			var dv := float(item.get("dmgMod", 0))
			if dv != 0.0:
				if item.get("dmgModType", "percent") == "flat":
					w.dmg_mod = dv; w.dmg_mod_flat = true
					result.dmg_mod_flat += dv
					result.total_dmg += dv
				else:
					w.dmg_mod = dv; w.dmg_mod_flat = false
					result.dmg_mod_pct += dv
			var hv := float(item.get("hpMod", 0))
			if item.get("hpModType", "percent") == "flat":
				w.hp_mod = hv; w.hp_mod_flat = true
				result.total_hp += hv
			else:
				w.hp_mod = hv; w.hp_mod_flat = false
				result.hp_mod_pct += hv
			var shv_w := float(item.get("shieldMod", 0))
			if item.get("shieldModType", "percent") == "flat":
				w.shield_mod = shv_w; w.shield_mod_flat = true
				result.total_shield += shv_w
			else:
				w.shield_mod = shv_w; w.shield_mod_flat = false
				result.shield_mod_pct += shv_w
			var sv := float(item.get("speedMod", 0))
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
			if typeof(item) != TYPE_DICTIONARY:
				continue
			var s := {
				"name": str(item.get("name", item.get("id", "Escudo"))),
				"raw_item": item,
				"base_val": float(item.get("base", 0)),
				"dmg_mod": 0.0, "dmg_mod_flat": false,
				"hp_mod": 0.0, "hp_mod_flat": false,
				"shield_mod": 0.0, "shield_mod_flat": false,
				"speed_mod": 0.0, "speed_mod_flat": false
			}
			var dv_s := float(item.get("dmgMod", 0))
			if dv_s != 0.0:
				if item.get("dmgModType", "percent") == "flat":
					s.dmg_mod = dv_s; s.dmg_mod_flat = true
					result.dmg_mod_flat += dv_s
					result.total_dmg += dv_s
				else:
					s.dmg_mod = dv_s; s.dmg_mod_flat = false
					result.dmg_mod_pct += dv_s
			var hv := float(item.get("hpMod", 0))
			if item.get("hpModType", "percent") == "flat":
				s.hp_mod = hv; s.hp_mod_flat = true
				result.total_hp += hv
				result.shield_hp_flat_raw += hv
			else:
				s.hp_mod = hv; s.hp_mod_flat = false
				result.hp_mod_pct += hv
				result.shield_hp_pct_raw += hv
			var shv_s := float(item.get("shieldMod", 0))
			if item.get("shieldModType", "percent") == "flat":
				s.shield_mod = shv_s; s.shield_mod_flat = true
				result.total_shield += shv_s
				result.shield_sh_flat_raw += shv_s
			else:
				s.shield_mod = shv_s; s.shield_mod_flat = false
				result.shield_mod_pct += shv_s
				result.shield_sh_pct_raw += shv_s
			var sv := float(item.get("speedMod", 0))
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
			if typeof(item) != TYPE_DICTIONARY:
				continue
			var e := {
				"name": str(item.get("name", item.get("id", "Motor"))),
				"raw_item": item,
				"base_val": float(item.get("base", 0)),
				"dmg_mod": 0.0, "dmg_mod_flat": false,
				"shield_mod": 0.0, "shield_mod_flat": false,
				"hp_mod": 0.0, "hp_mod_flat": false,
				"speed_mod": 0.0, "speed_mod_flat": false
			}
			var dv_e := float(item.get("dmgMod", 0))
			if dv_e != 0.0:
				if item.get("dmgModType", "percent") == "flat":
					e.dmg_mod = dv_e; e.dmg_mod_flat = true
					result.dmg_mod_flat += dv_e
					result.total_dmg += dv_e
				else:
					e.dmg_mod = dv_e; e.dmg_mod_flat = false
					result.dmg_mod_pct += dv_e
			var shv := float(item.get("shieldMod", 0))
			if item.get("shieldModType", "percent") == "flat":
				e.shield_mod = shv; e.shield_mod_flat = true
				result.total_shield += shv
				result.engine_sh_flat_raw += shv
			else:
				e.shield_mod = shv; e.shield_mod_flat = false
				result.shield_mod_pct += shv
				result.engine_sh_pct_raw += shv
			var hv := float(item.get("hpMod", 0))
			if item.get("hpModType", "percent") == "flat":
				e.hp_mod = hv; e.hp_mod_flat = true
				result.total_hp += hv
				result.engine_hp_flat_raw += hv
			else:
				e.hp_mod = hv; e.hp_mod_flat = false
				result.hp_mod_pct += hv
				result.engine_hp_pct_raw += hv
			var sv_e := float(item.get("speedMod", 0))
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
			if typeof(item) != TYPE_DICTIONARY:
				continue
			var x := {
				"name": str(item.get("name", item.get("id", "Extra"))),
				"raw_item": item,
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
	var result := {"hp": 0.0, "shield": 0.0, "speed": 0.0, "damage": 0.0, "vision": 0.0, "heal_pct": 0.0, "heal_flat": 0.0}

	var shield_equip_mult := maxf(0.1, 1.0 + float(talent_bonuses.get("shield_equip_pct", 0.0)))
	var engine_equip_mult := maxf(0.1, 1.0 + float(talent_bonuses.get("engine_equip_pct", 0.0)))
	var sphere_stats_mult := maxf(0.1, 1.0 + float(talent_bonuses.get("sphere_stats_pct", 0.0)))
	var ult_passive_mult := maxf(0.1, 1.0 + float(talent_bonuses.get("ult_passive_pct", 0.0)))

	var extra_sh_equip_hp_flat: float = equip_mods.get("shield_hp_flat_raw", 0.0) * (shield_equip_mult - 1.0)
	var extra_sh_equip_sh_flat: float = (equip_mods.get("shield_base_raw", 0.0) + equip_mods.get("shield_sh_flat_raw", 0.0)) * (shield_equip_mult - 1.0)
	var extra_sh_equip_sp_flat: float = equip_mods.get("shield_sp_flat_raw", 0.0) * (shield_equip_mult - 1.0)
	var extra_en_equip_hp_flat: float = equip_mods.get("engine_hp_flat_raw", 0.0) * (engine_equip_mult - 1.0)
	var extra_en_equip_sh_flat: float = equip_mods.get("engine_sh_flat_raw", 0.0) * (engine_equip_mult - 1.0)
	var extra_en_equip_sp_flat: float = (equip_mods.get("engine_base_raw", 0.0) + equip_mods.get("engine_sp_flat_raw", 0.0)) * (engine_equip_mult - 1.0)

	var ult_hp_pct := 0.0
	var ult_sh_pct := 0.0
	var ult_spd_pct := 0.0
	var ult_dmg_pct := 0.0
	var ult_heal_pct := 0.0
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

	var base_hp: float = ship_base.hp + equip_mods.total_hp + extra_sh_equip_hp_flat + extra_en_equip_hp_flat + sphere_mods.get("hp_flat", 0.0) * sphere_stats_mult
	var base_sh: float = ship_base.shield + equip_mods.total_shield + extra_sh_equip_sh_flat + extra_en_equip_sh_flat + sphere_mods.get("shield_flat", 0.0) * sphere_stats_mult
	var base_spd: float = ship_base.speed + equip_mods.total_speed + extra_sh_equip_sp_flat + extra_en_equip_sp_flat + sphere_mods.get("speed_flat", 0.0) * sphere_stats_mult
	var base_dmg: float = ship_base.base_dmg + equip_mods.get("total_weapons_dmg", 0.0)

	var eq_hp_pct: float = equip_mods.hp_mod_pct + equip_mods.get("shield_hp_pct_raw", 0.0) * (shield_equip_mult - 1.0) + equip_mods.get("engine_hp_pct_raw", 0.0) * (engine_equip_mult - 1.0)
	var eq_sh_pct: float = equip_mods.shield_mod_pct + equip_mods.get("shield_sh_pct_raw", 0.0) * (shield_equip_mult - 1.0) + equip_mods.get("engine_sh_pct_raw", 0.0) * (engine_equip_mult - 1.0)
	var eq_spd_pct: float = equip_mods.speed_mod_pct + equip_mods.get("shield_sp_pct_raw", 0.0) * (shield_equip_mult - 1.0) + equip_mods.get("engine_sp_pct_raw", 0.0) * (engine_equip_mult - 1.0)

	var hp_mod_mult := maxf(0.1, 1.0 + (eq_hp_pct + sphere_mods.get("hp_pct", 0.0) * sphere_stats_mult + ult_hp_pct) / 100.0)
	var sh_mod_mult := maxf(0.1, 1.0 + (eq_sh_pct + sphere_mods.get("shield_pct", 0.0) * sphere_stats_mult + ult_sh_pct) / 100.0)
	var spd_mod_mult := maxf(0.2, 1.0 + (eq_spd_pct + sphere_mods.get("speed_pct", 0.0) * sphere_stats_mult + ult_spd_pct) / 100.0)
	var dmg_mod_mult: float = 1.0 + equip_mods.get("dmg_mod_pct", 0.0) / 100.0

	var weapon_talent_bonus := float(talent_bonuses.get("weapon_equip_pct", 0.0))
	var ts = get_tree().get_first_node_in_group("talent_system")
	if is_instance_valid(ts):
		var dyn = ts.get_dynamic_bonuses()
		for wid in equip_mods.get("weapon_ids", []):
			if dyn.has("weapon:" + str(wid) + ":base"):
				weapon_talent_bonus += float(dyn["weapon:" + str(wid) + ":base"].get("val", 0.0))

	var t_hp_pct := float(talent_bonuses.get("hp_pct", 0.0))
	var t_sh_pct := float(talent_bonuses.get("sh_pct", 0.0))
	var t_spd_pct := float(talent_bonuses.get("speed_pct", 0.0))
	var t_dmg_pct: float = float(talent_bonuses.get("dmg_pct", 0.0)) + float(talent_bonuses.get("laser_dmg_pct", 0.0)) + weapon_talent_bonus + (float(sphere_mods.get("dmg_pct", 0.0)) / 100.0) * sphere_stats_mult + ult_dmg_pct

	result.hp = round((base_hp) * maxf(0.15, 1.0 + t_hp_pct) * hp_mod_mult)
	result.shield = round((base_sh) * maxf(0.15, 1.0 + t_sh_pct) * sh_mod_mult)
	var battery_pct := clampf(float(talent_bonuses.get("keystone_battery_pct", 0.0)), 0.0, 0.8)
	if battery_pct > 0.0:
		var converted := roundf(result.hp * battery_pct)
		result.hp = maxf(100.0, result.hp - converted)
		result.shield += roundf(converted * 1.5)
	result.speed = round((base_spd) * maxf(0.3, 1.0 + t_spd_pct) * spd_mod_mult)
	result.damage = round((base_dmg * (1.0 + t_dmg_pct) * dmg_mod_mult) + equip_mods.get("dmg_mod_flat", 0.0))
	result.vision = ship_base.vision
	result.heal_pct = float(talent_bonuses.get("heal_pct", 0.0)) + (float(sphere_mods.get("heal_pct", 0.0)) / 100.0) * sphere_stats_mult + ult_heal_pct
	result.heal_flat = float(talent_bonuses.get("heal_pct_flat", 0.0))

	if player.electron_speed_buff_timer > 0.0:
		var bonus_pct: float = (player.electron_speed_buff_pct * player.electron_speed_buff_stacks) / 100.0
		result.speed = round(result.speed * (1.0 + bonus_pct))
	result.speed += float(player.get("_temp_speed_bonus"))

	if player.get("is_dead") or player.get("is_stunned") or player.get("is_rooted") or (player.get("is_polymorphed") and not player.get("poly_can_move")):
		result.speed = 0.0
	else:
		var slow_val: float = (result.speed * (player.slow_points / 100.0)) if player.slow_is_percentage else player.slow_points
		var freeze_val := 0.0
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
	var is_immobilized: bool = (spd <= 0.0) or bool(se.get("stunned", false)) or bool(se.get("frozen", false)) or bool(se.get("rooted", false)) or bool(player.get("is_dead")) or bool(player.get("is_stunned")) or bool(player.get("is_rooted"))
	if is_immobilized:
		return {"speed": 0.0, "color": StatColors.NEGATIVE}
	var is_slowed: bool = bool(se.get("slowed", false)) \
		or (player.get("slow_timer") != null and float(player.get("slow_timer")) > 0.0) \
		or (player.get("slow_points") != null and float(player.get("slow_points")) > 0.0) \
		or (player.get("_freeze_slow_val") != null and float(player.get("_freeze_slow_val")) > 0.5) \
		or ("debuffs" in player and player.debuffs.has("slow"))
	if is_slowed:
		return {"speed": spd, "color": StatColors.NEGATIVE}
	return {"speed": spd, "color": StatColors.SPEED}


# ==============================================================================
# UTILIDADES Y DICCIONARIOS DE NOMBRES
# ==============================================================================

func _get_ship_name(ship_id: int) -> String:
	for ship in GameConstants.SHIP_MODELS:
		if ship.id == ship_id:
			return str(ship.get("name", "Nave " + str(ship_id)))
	return "Nave " + str(ship_id)


func _get_effect_display_name(key: String) -> String:
	var names := {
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
		"keystone_battery_pct": "Conversión Vida -> Escudo"
	}
	return names.get(key, key)


func _format_dynamic_bonus_name(key: String) -> String:
	if not key.contains(":"):
		return _get_effect_display_name(key)

	var parts := key.split(":")
	if parts.size() < 3:
		return key

	var cat := parts[0]
	var target_id := parts[1]
	var attr := parts[2]

	var target_name := target_id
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
			var skill_names := {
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

	var attr_name := attr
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
	var rounded := roundf(val)
	if is_equal_approx(rounded, roundf(rounded)):
		return str(int(roundf(rounded)))
	var s := "%.1f" % val
	if s.ends_with(".0"):
		s = s.substr(0, s.length() - 2)
	return s

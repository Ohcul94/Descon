extends CanvasLayer

# DeathModalUI.gd (v2.0 - Modal de Muerte con Recap estilo MOBA)
# Interfaz espacial con cuenta regresiva, resumen de quien te mato, desglose por skill/ataque y botin perdido.

var countdown_ms: float = 120000.0
var timer_active: bool = false
var is_open: bool = false

var control_root: Control = null
var overlay: ColorRect = null
var panel_container: PanelContainer = null
var label_title: Label = null
var label_timer: Label = null
var label_status: Label = null
var btn_lobby: Button = null
var btn_wait: Button = null

# Controles del Recap de Muerte
var recap_summary_box: PanelContainer = null
var recap_killer_lbl: Label = null
var recap_meta_lbl: Label = null
var recap_bars_lbl: RichTextLabel = null
var recap_scroll: ScrollContainer = null
var recap_list_vbox: VBoxContainer = null

var local_player: Node = null

func _ready():
	name = "DeathModalUI"
	layer = 210 # Por encima del HUD y de todas las ventanas normales

	overlay = ColorRect.new()
	overlay.color = Color(0.04, 0.01, 0.05, 0.78)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(overlay)

	control_root = Control.new()
	control_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	control_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(control_root)

	overlay.visible = false
	overlay.modulate.a = 0.0
	control_root.visible = false

	panel_container = PanelContainer.new()
	panel_container.custom_minimum_size = Vector2(620, 470)
	panel_container.anchor_left = 0.5
	panel_container.anchor_right = 0.5
	panel_container.anchor_top = 0.5
	panel_container.anchor_bottom = 0.5
	panel_container.offset_left = -310
	panel_container.offset_right = 310
	panel_container.offset_top = -245
	panel_container.offset_bottom = 245
	panel_container.pivot_offset = Vector2(310, 245)

	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.015, 0.075, 0.97)
	sb.border_width_top = 4
	sb.border_width_bottom = 2
	sb.border_width_left = 2
	sb.border_width_right = 2
	sb.border_color = Color(1.0, 0.12, 0.45, 0.95)
	sb.corner_radius_top_left = 10
	sb.corner_radius_top_right = 10
	sb.corner_radius_bottom_left = 10
	sb.corner_radius_bottom_right = 10
	sb.shadow_color = Color(1.0, 0.0, 0.4, 0.16)
	sb.shadow_size = 25
	panel_container.add_theme_stylebox_override("panel", sb)
	control_root.add_child(panel_container)

	var margin_container: MarginContainer = MarginContainer.new()
	margin_container.add_theme_constant_override("margin_top", 16)
	margin_container.add_theme_constant_override("margin_bottom", 16)
	margin_container.add_theme_constant_override("margin_left", 20)
	margin_container.add_theme_constant_override("margin_right", 20)
	panel_container.add_child(margin_container)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	margin_container.add_child(vbox)

	# Cabecera: Título + Timer en una fila compacta
	var header_hbox: HBoxContainer = HBoxContainer.new()
	header_hbox.add_theme_constant_override("separation", 12)
	vbox.add_child(header_hbox)

	label_title = Label.new()
	label_title.text = "¡SISTEMAS CRÍTICOS: NAVE DESTRUIDA!"
	label_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label_title.add_theme_color_override("font_color", Color(1.0, 0.25, 0.35))
	label_title.add_theme_font_size_override("font_size", 15)
	header_hbox.add_child(label_title)

	label_timer = Label.new()
	label_timer.text = "02:00"
	label_timer.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	label_timer.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label_timer.add_theme_color_override("font_color", Color(0.95, 0.95, 0.98))
	label_timer.add_theme_font_size_override("font_size", 22)
	header_hbox.add_child(label_timer)

	# Bloque Resumen de Muerte (Último golpe + stats globales)
	recap_summary_box = PanelContainer.new()
	var sum_sb: StyleBoxFlat = StyleBoxFlat.new()
	sum_sb.bg_color = Color(0.09, 0.03, 0.12, 0.9)
	sum_sb.border_width_left = 3
	sum_sb.border_width_top = 1
	sum_sb.border_width_right = 1
	sum_sb.border_width_bottom = 1
	sum_sb.border_color = Color(1.0, 0.3, 0.45, 0.6)
	sum_sb.set_corner_radius_all(6)
	recap_summary_box.add_theme_stylebox_override("panel", sum_sb)
	vbox.add_child(recap_summary_box)

	var sum_margin: MarginContainer = MarginContainer.new()
	sum_margin.add_theme_constant_override("margin_top", 8)
	sum_margin.add_theme_constant_override("margin_bottom", 8)
	sum_margin.add_theme_constant_override("margin_left", 12)
	sum_margin.add_theme_constant_override("margin_right", 12)
	recap_summary_box.add_child(sum_margin)

	var sum_vbox: VBoxContainer = VBoxContainer.new()
	sum_vbox.add_theme_constant_override("separation", 4)
	sum_margin.add_child(sum_vbox)

	recap_killer_lbl = Label.new()
	recap_killer_lbl.text = "Analizando telemetría de combate..."
	recap_killer_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	recap_killer_lbl.add_theme_color_override("font_color", Color(1.0, 0.85, 0.35))
	recap_killer_lbl.add_theme_font_size_override("font_size", 13)
	sum_vbox.add_child(recap_killer_lbl)

	recap_meta_lbl = Label.new()
	recap_meta_lbl.text = ""
	recap_meta_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	recap_meta_lbl.add_theme_color_override("font_color", Color(0.75, 0.82, 0.92))
	recap_meta_lbl.add_theme_font_size_override("font_size", 13)
	sum_vbox.add_child(recap_meta_lbl)

	recap_bars_lbl = RichTextLabel.new()
	recap_bars_lbl.bbcode_enabled = true
	recap_bars_lbl.fit_content = true
	recap_bars_lbl.scroll_active = false
	recap_bars_lbl.add_theme_font_size_override("normal_font_size", 11)
	sum_vbox.add_child(recap_bars_lbl)

	# Scroll del desglose estilo LoL
	recap_scroll = ScrollContainer.new()
	recap_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	recap_scroll.custom_minimum_size = Vector2(0, 190)
	recap_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vbox.add_child(recap_scroll)

	recap_list_vbox = VBoxContainer.new()
	recap_list_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	recap_list_vbox.add_theme_constant_override("separation", 8)
	recap_scroll.add_child(recap_list_vbox)

	# Mensaje de estado
	label_status = Label.new()
	label_status.text = "Selecciona una opción antes del auto-retorno al Lobby."
	label_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label_status.add_theme_color_override("font_color", Color(0.68, 0.72, 0.8))
	label_status.add_theme_font_size_override("font_size", 13)
	vbox.add_child(label_status)

	# Fila de Botones
	var hbox_btns: HBoxContainer = HBoxContainer.new()
	hbox_btns.alignment = BoxContainer.ALIGNMENT_CENTER
	hbox_btns.add_theme_constant_override("separation", 18)
	vbox.add_child(hbox_btns)

	btn_lobby = Button.new()
	btn_lobby.text = "REVIVIR EN LOBBY"
	btn_lobby.custom_minimum_size = Vector2(185, 38)
	btn_lobby.pressed.connect(_on_revive_lobby_pressed)

	var sb_lobby: StyleBoxFlat = StyleBoxFlat.new()
	sb_lobby.bg_color = Color(0.0, 0.4, 0.5, 0.35)
	sb_lobby.border_width_left = 1
	sb_lobby.border_width_right = 1
	sb_lobby.border_width_top = 1
	sb_lobby.border_width_bottom = 1
	sb_lobby.border_color = Color(0.0, 0.8, 1.0)
	sb_lobby.set_corner_radius_all(4)
	btn_lobby.add_theme_stylebox_override("normal", sb_lobby)

	var sb_lobby_h: StyleBoxFlat = sb_lobby.duplicate()
	sb_lobby_h.bg_color = Color(0.0, 0.5, 0.6, 0.6)
	btn_lobby.add_theme_stylebox_override("hover", sb_lobby_h)
	hbox_btns.add_child(btn_lobby)

	btn_wait = Button.new()
	btn_wait.text = "ESPERAR ALIADO"
	btn_wait.custom_minimum_size = Vector2(185, 38)
	btn_wait.pressed.connect(_on_wait_pressed)

	var sb_wait: StyleBoxFlat = StyleBoxFlat.new()
	sb_wait.bg_color = Color(0.4, 0.0, 0.4, 0.35)
	sb_wait.border_width_left = 1
	sb_wait.border_width_right = 1
	sb_wait.border_width_top = 1
	sb_wait.border_width_bottom = 1
	sb_wait.border_color = Color(0.9, 0.1, 0.9)
	sb_wait.set_corner_radius_all(4)
	btn_wait.add_theme_stylebox_override("normal", sb_wait)

	var sb_wait_h: StyleBoxFlat = sb_wait.duplicate()
	sb_wait_h.bg_color = Color(0.5, 0.0, 0.5, 0.6)
	btn_wait.add_theme_stylebox_override("hover", sb_wait_h)
	hbox_btns.add_child(btn_wait)

	_connect_network_signals()

func _exit_tree():
	_disconnect_network_signals()

func _connect_network_signals():
	var nm: Node = get_node_or_null("/root/NetworkManager")
	if is_instance_valid(nm) and nm.has_signal("death_recap_received"):
		if not nm.death_recap_received.is_connected(_on_death_recap_received):
			nm.death_recap_received.connect(_on_death_recap_received)

func _disconnect_network_signals():
	var nm: Node = get_node_or_null("/root/NetworkManager")
	if is_instance_valid(nm) and nm.has_signal("death_recap_received"):
		if nm.death_recap_received.is_connected(_on_death_recap_received):
			nm.death_recap_received.disconnect(_on_death_recap_received)

func _on_death_recap_received(data: Variant):
	if typeof(data) == TYPE_DICTIONARY:
		_render_death_recap(data)

func _clear_recap_list():
	if not is_instance_valid(recap_list_vbox):
		return
	for child in recap_list_vbox.get_children():
		child.queue_free()

func _render_death_recap(data: Dictionary):
	_clear_recap_list()

	var kb: Dictionary = data.get("killingBlow", {}) if typeof(data.get("killingBlow", {})) == TYPE_DICTIONARY else {}
	var killer_name: String = str(kb.get("attackerName", "Sector Hostil"))
	var killer_kind: String = str(kb.get("attackerKind", "enemy"))
	var kb_source: String = str(kb.get("sourceName", "Ataque Mortal"))
	var kb_dmg: int = int(kb.get("damage", 0))
	var kb_crit: bool = bool(kb.get("isCrit", false))

	var kind_icon: String = "👾"
	if killer_kind == "player":
		kind_icon = "🚀"
	elif killer_kind == "env":
		kind_icon = "☢️"

	var crit_txt: String = " [CRÍTICO]" if kb_crit else ""
	if kb_dmg > 0:
		recap_killer_lbl.text = "💀 Último golpe: %s %s — %s (%d daño%s)" % [kind_icon, killer_name, kb_source, kb_dmg, crit_txt]
	else:
		recap_killer_lbl.text = "💀 Te destruyó: %s %s (%s)" % [kind_icon, killer_name, kb_source]

	var zone_name: String = str(data.get("zoneName", "Sector"))
	var dur_sec: float = float(data.get("combatDurationMs", 0)) / 1000.0
	var total_dmg: int = int(data.get("totalDamage", 0))
	var shield_dmg: int = int(data.get("totalShieldDmg", 0))
	var hp_dmg: int = int(data.get("totalHpDmg", 0))
	var healed: int = int(data.get("healingReceived", 0))

	recap_meta_lbl.text = "📍 %s  •  ⏱ %.1fs en combate  •  💥 Daño total: %d" % [zone_name, dur_sec, total_dmg]

	var heal_part: String = ""
	if healed > 0:
		heal_part = "   |   [color=#4ade80]✚ Curado: %d[/color]" % healed
	recap_bars_lbl.text = "[color=#38bdf8]🛡 Escudo absorbido: %d[/color]   |   [color=#fb7185]❤ Vida perdida: %d[/color]%s" % [shield_dmg, hp_dmg, heal_part]

	var attackers_raw: Variant = data.get("attackers", [])
	var attackers: Array = attackers_raw if typeof(attackers_raw) == TYPE_ARRAY else []

	if attackers.is_empty():
		var empty_lbl: Label = Label.new()
		empty_lbl.text = "No se registraron impactos previos recientes."
		empty_lbl.add_theme_color_override("font_color", Color(0.65, 0.68, 0.75))
		empty_lbl.add_theme_font_size_override("font_size", 13)
		recap_list_vbox.add_child(empty_lbl)
	else:
		for atk_var in attackers:
			if typeof(atk_var) != TYPE_DICTIONARY:
				continue
			var atk: Dictionary = atk_var
			_add_attacker_card(atk)

	# Resumen de botín perdido si hubo drop
	var drop_raw: Variant = data.get("droppedLoot", null)
	if typeof(drop_raw) == TYPE_DICTIONARY:
		var drop_info: Dictionary = drop_raw
		var items_raw: Variant = drop_info.get("items", [])
		var items_arr: Array = items_raw if typeof(items_raw) == TYPE_ARRAY else []
		var lost_slots: bool = bool(drop_info.get("lostExtraSlots", false))
		var ship_lost: bool = bool(drop_info.get("shipDestroyed", false))
		if not items_arr.is_empty() or lost_slots or ship_lost:
			_add_dropped_loot_card(drop_info, items_arr)

func _add_attacker_card(atk: Dictionary):
	var card: PanelContainer = PanelContainer.new()
	var csb: StyleBoxFlat = StyleBoxFlat.new()
	csb.bg_color = Color(0.08, 0.04, 0.11, 0.88)
	csb.border_width_left = 1
	csb.border_width_top = 1
	csb.border_width_right = 1
	csb.border_width_bottom = 1
	csb.border_color = Color(0.35, 0.25, 0.48, 0.65)
	csb.set_corner_radius_all(6)
	card.add_theme_stylebox_override("panel", csb)
	recap_list_vbox.add_child(card)

	var mc: MarginContainer = MarginContainer.new()
	mc.add_theme_constant_override("margin_top", 7)
	mc.add_theme_constant_override("margin_bottom", 7)
	mc.add_theme_constant_override("margin_left", 10)
	mc.add_theme_constant_override("margin_right", 10)
	card.add_child(mc)

	var cv: VBoxContainer = VBoxContainer.new()
	cv.add_theme_constant_override("separation", 5)
	mc.add_child(cv)

	var atk_name: String = str(atk.get("attackerName", "Hostil"))
	var atk_kind: String = str(atk.get("attackerKind", "enemy"))
	var atk_dmg: int = int(atk.get("totalDamage", 0))
	var atk_pct: int = int(atk.get("percent", 0))
	var atk_hits: int = int(atk.get("hits", 0))

	var icon: String = "👾"
	var accent: Color = Color(1.0, 0.45, 0.35)
	if atk_kind == "player":
		icon = "🚀"
		accent = Color(1.0, 0.25, 0.55)
	elif atk_kind == "env":
		icon = "☢️"
		accent = Color(0.95, 0.75, 0.2)

	var top_row: HBoxContainer = HBoxContainer.new()
	cv.add_child(top_row)

	var name_lbl: Label = Label.new()
	name_lbl.text = "%s %s (%d golpes)" % [icon, atk_name, atk_hits]
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_lbl.add_theme_color_override("font_color", Color(0.95, 0.96, 1.0))
	name_lbl.add_theme_font_size_override("font_size", 14)
	top_row.add_child(name_lbl)

	var dmg_lbl: Label = Label.new()
	dmg_lbl.text = "%d (%d%%)" % [atk_dmg, atk_pct]
	dmg_lbl.add_theme_color_override("font_color", accent)
	dmg_lbl.add_theme_font_size_override("font_size", 14)
	top_row.add_child(dmg_lbl)

	# Barra de porcentaje visual
	var bar_bg: ColorRect = ColorRect.new()
	bar_bg.custom_minimum_size = Vector2(0, 5)
	bar_bg.color = Color(0.15, 0.12, 0.2, 0.9)
	cv.add_child(bar_bg)

	var bar_fill: ColorRect = ColorRect.new()
	bar_fill.anchor_left = 0.0
	bar_fill.anchor_top = 0.0
	bar_fill.anchor_bottom = 1.0
	bar_fill.anchor_right = clampf(float(atk_pct) / 100.0, 0.02, 1.0)
	bar_fill.color = accent
	bar_bg.add_child(bar_fill)

	# Desglose de habilidades / ataques de este atacante
	var sources_raw: Variant = atk.get("sources", [])
	var sources: Array = sources_raw if typeof(sources_raw) == TYPE_ARRAY else []
	for src_var in sources:
		if typeof(src_var) != TYPE_DICTIONARY:
			continue
		var src: Dictionary = src_var
		var row: HBoxContainer = HBoxContainer.new()
		cv.add_child(row)

		var s_name: String = str(src.get("sourceName", "Ataque"))
		var s_cat: String = str(src.get("sourceCategory", "attack"))
		var s_dmg: int = int(src.get("damage", 0))
		var s_pct: int = int(src.get("percent", 0))
		var s_hits: int = int(src.get("hits", 1))
		var s_crits: int = int(src.get("crits", 0))
		var s_sh: int = int(src.get("shieldDmg", 0))
		var s_hp: int = int(src.get("hpDmg", 0))

		var cat_tag: String = _category_badge(s_cat)
		var crit_tag: String = " ★%d" % s_crits if s_crits > 0 else ""

		var src_lbl: Label = Label.new()
		src_lbl.text = "  %s %s x%d%s" % [cat_tag, s_name, s_hits, crit_tag]
		src_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		src_lbl.add_theme_color_override("font_color", Color(0.8, 0.84, 0.92))
		src_lbl.add_theme_font_size_override("font_size", 13)
		row.add_child(src_lbl)

		var src_val_lbl: Label = Label.new()
		src_val_lbl.text = "%d (%d%%) [🛡%d / ❤%d]" % [s_dmg, s_pct, s_sh, s_hp]
		src_val_lbl.add_theme_color_override("font_color", Color(0.7, 0.78, 0.88))
		src_val_lbl.add_theme_font_size_override("font_size", 12)
		row.add_child(src_val_lbl)

func _category_badge(cat: String) -> String:
	match cat:
		"basic": return "[Básico]"
		"ammo": return "[Munición]"
		"ultimate": return "[Definitiva]"
		"combo": return "[Combo]"
		"reflect": return "[Reflejo]"
		"debuff": return "[Estado]"
		"env": return "[Ambiente]"
		"mechanic": return "[Habilidad]"
		_: return "[Ataque]"

func _add_dropped_loot_card(drop_info: Dictionary, items_arr: Array):
	var card: PanelContainer = PanelContainer.new()
	var csb: StyleBoxFlat = StyleBoxFlat.new()
	csb.bg_color = Color(0.14, 0.03, 0.04, 0.9)
	csb.border_width_left = 2
	csb.border_width_top = 1
	csb.border_width_right = 1
	csb.border_width_bottom = 1
	csb.border_color = Color(1.0, 0.35, 0.25, 0.75)
	csb.set_corner_radius_all(6)
	card.add_theme_stylebox_override("panel", csb)
	recap_list_vbox.add_child(card)

	var mc: MarginContainer = MarginContainer.new()
	mc.add_theme_constant_override("margin_top", 6)
	mc.add_theme_constant_override("margin_bottom", 6)
	mc.add_theme_constant_override("margin_left", 10)
	mc.add_theme_constant_override("margin_right", 10)
	card.add_child(mc)

	var cv: VBoxContainer = VBoxContainer.new()
	cv.add_theme_constant_override("separation", 3)
	mc.add_child(cv)

	var title_lbl: Label = Label.new()
	var mode_str: String = str(drop_info.get("pvpMode", "drop")).to_upper()
	title_lbl.text = "📦 Botín Perdido en Zona (%s)" % mode_str
	title_lbl.add_theme_color_override("font_color", Color(1.0, 0.55, 0.3))
	title_lbl.add_theme_font_size_override("font_size", 14)
	cv.add_child(title_lbl)

	if bool(drop_info.get("shipDestroyed", false)):
		var ship_lbl: Label = Label.new()
		ship_lbl.text = "  • Nave destruida permanentemente (Modo Infierno)"
		ship_lbl.add_theme_color_override("font_color", Color(1.0, 0.3, 0.3))
		ship_lbl.add_theme_font_size_override("font_size", 13)
		cv.add_child(ship_lbl)

	if bool(drop_info.get("lostExtraSlots", false)):
		var slot_lbl: Label = Label.new()
		slot_lbl.text = "  • Ranuras extra instaladas reiniciadas"
		slot_lbl.add_theme_color_override("font_color", Color(1.0, 0.65, 0.35))
		slot_lbl.add_theme_font_size_override("font_size", 13)
		cv.add_child(slot_lbl)

	for it_var in items_arr:
		if typeof(it_var) != TYPE_DICTIONARY:
			continue
		var it: Dictionary = it_var
		var it_lbl: Label = Label.new()
		var it_name: String = str(it.get("name", "Ítem"))
		var it_amt: int = int(it.get("amount", 1))
		var it_col: Color = Color.from_string(str(it.get("color", "#e2e8f0")), Color(0.9, 0.92, 0.95))
		it_lbl.text = "  • %s x%d" % [it_name, it_amt]
		it_lbl.add_theme_color_override("font_color", it_col)
		it_lbl.add_theme_font_size_override("font_size", 13)
		cv.add_child(it_lbl)

func open_modal():
	_connect_network_signals()
	visible = true
	local_player = get_tree().get_first_node_in_group("player")
	if AudioManager and AudioManager.has_method("play_player_death"):
		AudioManager.play_player_death()
	countdown_ms = 120000.0
	timer_active = true
	is_open = true

	if is_instance_valid(overlay):
		overlay.visible = true
		overlay.modulate.a = 0.0
	if is_instance_valid(control_root):
		control_root.visible = true
	if is_instance_valid(btn_lobby):
		btn_lobby.visible = true
	if is_instance_valid(btn_wait):
		btn_wait.visible = true
	if is_instance_valid(label_timer):
		label_timer.visible = true
	if is_instance_valid(label_status):
		label_status.text = "Selecciona una opción antes del auto-retorno al Lobby."
		label_status.add_theme_color_override("font_color", Color(0.68, 0.72, 0.8))

	# Cargar el recap cacheado si llegó justo antes de abrir el modal
	var nm: Node = get_node_or_null("/root/NetworkManager")
	if is_instance_valid(nm) and "last_death_recap" in nm and typeof(nm.last_death_recap) == TYPE_DICTIONARY and not nm.last_death_recap.is_empty():
		_render_death_recap(nm.last_death_recap)
	else:
		_clear_recap_list()
		recap_killer_lbl.text = "💀 Nave destruida"
		recap_meta_lbl.text = "Esperando resumen de combate..."
		recap_bars_lbl.text = ""

	if is_instance_valid(panel_container):
		panel_container.scale = Vector2(0.85, 0.85)

	var tw: Tween = create_tween().set_parallel(true)
	if is_instance_valid(overlay):
		tw.tween_property(overlay, "modulate:a", 1.0, 0.25).set_trans(Tween.TRANS_SINE)
	if is_instance_valid(panel_container):
		tw.tween_property(panel_container, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func close_modal():
	if is_open:
		is_open = false
		timer_active = false

		if is_instance_valid(overlay) and is_instance_valid(panel_container):
			var tw: Tween = create_tween().set_parallel(true)
			tw.tween_property(overlay, "modulate:a", 0.0, 0.2).set_trans(Tween.TRANS_SINE)
			tw.tween_property(panel_container, "scale", Vector2(0.85, 0.85), 0.2).set_trans(Tween.TRANS_SINE)

			await tw.finished
			if not is_open:
				if is_instance_valid(overlay): overlay.visible = false
				if is_instance_valid(control_root): control_root.visible = false
		else:
			if is_instance_valid(overlay): overlay.visible = false
			if is_instance_valid(control_root): control_root.visible = false
	else:
		if is_instance_valid(overlay): overlay.visible = false
		if is_instance_valid(control_root): control_root.visible = false

func close():
	close_modal()

func _process(delta):
	if is_open and timer_active:
		countdown_ms -= delta * 1000.0
		if countdown_ms <= 0:
			countdown_ms = 0
			timer_active = false
			_revive_at_lobby()
		else:
			_update_timer_display()

		var pulse: float = 0.8 + sin(Time.get_ticks_msec() * 0.006) * 0.2
		label_title.modulate.a = pulse

func _update_timer_display():
	var total_secs: int = int(ceil(countdown_ms / 1000.0))
	var mins: int = int(float(total_secs) / 60.0)
	var secs: int = total_secs % 60
	label_timer.text = "%02d:%02d" % [mins, secs]

func _on_revive_lobby_pressed():
	_revive_at_lobby()

func _revive_at_lobby():
	var nm: Node = get_node_or_null("/root/NetworkManager")
	if is_instance_valid(nm) and "last_death_recap" in nm:
		nm.last_death_recap = {}
	await get_tree().create_timer(0.5).timeout
	if is_instance_valid(local_player):
		local_player.current_zone = 1
		local_player.respawn()
	close_modal()

func _on_wait_pressed():
	timer_active = false
	label_timer.visible = false
	btn_wait.visible = false
	label_status.text = "Transmisor de baliza activo. Esperando resurrección de aliado..."
	label_status.add_theme_color_override("font_color", Color(0.2, 0.9, 0.4))

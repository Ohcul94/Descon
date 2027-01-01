extends Control

# BasicAttackTab.gd - Pestaña de Ataques Básicos y Pasivas Únicas (Logística F1)
# Refresco reactivo en vivo: al equipar o salir de combate habilita/actualiza sin cerrar el modal.

const StatColors = preload("res://scripts/ui/StatColors.gd")

var inv_main: Node = null
var _active_filter: String = "all"
var _signals_bound: bool = false
var _bound_player: Node = null
var _right_scroll: ScrollContainer = null
var _saved_scroll: int = 0
var _last_combat_locked: bool = false
var _last_combat_rem_sec: int = 0
var _last_style_id: String = ""
var _last_passive_id: String = ""
var _poll_accum: float = 0.0
var _combat_warn_lbl: Label = null
var _last_update_frame: int = -1

func setup(p_inv_main: Node) -> void:
	inv_main = p_inv_main
	set_process(true)
	_connect_signals()

func _ready() -> void:
	set_process(true)
	_connect_signals()

func _connect_signals() -> void:
	if not _signals_bound:
		_signals_bound = true
		if NetworkManager:
			if NetworkManager.has_signal("basic_attack_updated") and not NetworkManager.basic_attack_updated.is_connected(_on_remote_basic_updated):
				NetworkManager.basic_attack_updated.connect(_on_remote_basic_updated)
			if NetworkManager.has_signal("config_updated") and not NetworkManager.config_updated.is_connected(_on_remote_basic_updated):
				NetworkManager.config_updated.connect(_on_remote_basic_updated)
		if not visibility_changed.is_connected(_on_visibility_changed):
			visibility_changed.connect(_on_visibility_changed)
	_bind_player_signal()

func _bind_player_signal() -> void:
	if not is_inside_tree():
		return
	var p_node: Node = get_tree().get_first_node_in_group("player")
	if is_instance_valid(p_node) and p_node != _bound_player:
		if is_instance_valid(_bound_player) and _bound_player.has_signal("basic_attack_changed"):
			if _bound_player.basic_attack_changed.is_connected(_on_player_basic_changed):
				_bound_player.basic_attack_changed.disconnect(_on_player_basic_changed)
		_bound_player = p_node
		if p_node.has_signal("basic_attack_changed") and not p_node.basic_attack_changed.is_connected(_on_player_basic_changed):
			p_node.basic_attack_changed.connect(_on_player_basic_changed)

func _exit_tree() -> void:
	if UIWindowManager.is_reparenting:
		return
	if NetworkManager:
		if NetworkManager.has_signal("basic_attack_updated") and NetworkManager.basic_attack_updated.is_connected(_on_remote_basic_updated):
			NetworkManager.basic_attack_updated.disconnect(_on_remote_basic_updated)
		if NetworkManager.has_signal("config_updated") and NetworkManager.config_updated.is_connected(_on_remote_basic_updated):
			NetworkManager.config_updated.disconnect(_on_remote_basic_updated)
	if is_instance_valid(_bound_player) and _bound_player.has_signal("basic_attack_changed"):
		if _bound_player.basic_attack_changed.is_connected(_on_player_basic_changed):
			_bound_player.basic_attack_changed.disconnect(_on_player_basic_changed)
	_bound_player = null
	_signals_bound = false

func _on_visibility_changed() -> void:
	if is_visible_in_tree():
		_bind_player_signal()
		if _last_update_frame != Engine.get_process_frames():
			call_deferred("update_ui")

func _on_player_basic_changed() -> void:
	if is_visible_in_tree():
		call_deferred("update_ui")

func _on_remote_basic_updated(data: Variant = null) -> void:
	if typeof(data) == TYPE_DICTIONARY and is_inside_tree():
		var data_dict: Dictionary = data
		var raw_ba: Variant = data_dict.get("basicAttack", data_dict)
		if typeof(raw_ba) == TYPE_DICTIONARY:
			var ba_dict: Dictionary = raw_ba
			if ba_dict.has("styleId") or ba_dict.has("passiveId"):
				var p_node: Node = get_tree().get_first_node_in_group("player")
				if is_instance_valid(p_node) and p_node.has_method("_apply_basic_attack_dict"):
					var cur_s: String = str(p_node.get("equipped_basic_style"))
					var cur_p: String = str(p_node.get("equipped_basic_passive"))
					var new_s: String = str(ba_dict.get("styleId", cur_s)).strip_edges()
					var new_p: String = str(ba_dict.get("passiveId", cur_p)).strip_edges()
					if cur_s != new_s or cur_p != new_p:
						p_node.call("_apply_basic_attack_dict", ba_dict)
	if is_visible_in_tree():
		call_deferred("update_ui")

func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_poll_accum += delta
	if _poll_accum < 0.15:
		return
	_poll_accum = 0.0

	_bind_player_signal()
	var p_node: Node = get_tree().get_first_node_in_group("player")
	if not is_instance_valid(p_node):
		return
	var cfg: Dictionary = _get_config(p_node)
	var c_info: Dictionary = _get_combat_lock_info(p_node, cfg)
	var locked: bool = bool(c_info.get("locked", false))
	var rem_sec: int = int(c_info.get("rem_sec", 0))
	var cur_s: String = str(p_node.get("equipped_basic_style"))
	var cur_p: String = str(p_node.get("equipped_basic_passive"))

	if locked != _last_combat_locked or cur_s != _last_style_id or cur_p != _last_passive_id:
		update_ui()
		return

	if locked and rem_sec != _last_combat_rem_sec:
		_last_combat_rem_sec = rem_sec
		if is_instance_valid(_combat_warn_lbl):
			_combat_warn_lbl.text = "⚠️ BLOQUEADO EN COMBATE (%ds)" % rem_sec

func _get_combat_lock_info(p_node: Node, _cfg: Dictionary) -> Dictionary:
	if not is_instance_valid(p_node):
		return {"locked": false, "rem_sec": 0}
	var lock_ms: float = 10000.0
	if p_node.has_method("get_combat_lock_delay_ms"):
		lock_ms = maxf(0.0, float(p_node.call("get_combat_lock_delay_ms")))
	elif NetworkManager and typeof(NetworkManager.server_config) == TYPE_DICTIONARY:
		var pc: Variant = NetworkManager.server_config.get("pilotConfig", {})
		var pilot_cfg: Dictionary = pc as Dictionary if typeof(pc) == TYPE_DICTIONARY else {}
		var is_safe: bool = GameConstants != null and GameConstants.is_safe_zone(p_node.get("current_zone"))
		lock_ms = maxf(0.0, float(pilot_cfg.get("combatLockSafeZoneMs" if is_safe else "combatLockOtherZonesMs", 10000.0 if is_safe else 60000.0)))
	if lock_ms <= 0.0:
		return {"locked": false, "rem_sec": 0}

	var raw_lct: Variant = p_node.get("last_combat_time")
	var lct: float = float(raw_lct) if raw_lct != null else 0.0
	if lct > 0.0:
		var elapsed: float = float(Time.get_ticks_msec()) - lct
		if elapsed >= 0.0 and elapsed < lock_ms:
			var rem_s: int = maxi(1, int(ceil((lock_ms - elapsed) / 1000.0)))
			return {"locked": true, "rem_sec": rem_s}
	return {"locked": false, "rem_sec": 0}

func _fmt_num(v: Variant) -> String:
	var f: float = float(v)
	if absf(f - roundf(f)) < 0.001:
		return str(int(roundf(f)))
	return "%.2f" % f

func _fmt_ms(v: Variant) -> String:
	return _fmt_num(float(v) / 1000.0) + "s"

func _fmt_cast_ms(v: Variant) -> String:
	var ms: float = maxf(0.0, float(v))
	if ms <= 0.0:
		return "Instantáneo"
	return "%d ms" % int(roundf(ms))

func _parse_color(hex_str: String, fallback: Color) -> Color:
	if hex_str != "" and Color.html_is_valid(hex_str):
		return Color(hex_str)
	return fallback

func _get_basic_key_label() -> String:
	if InputMap.has_action("basic_attack"):
		var evs: Array[InputEvent] = InputMap.action_get_events("basic_attack")
		if not evs.is_empty():
			return evs[0].as_text().replace(" (Physical)", "").replace(" - Physical", "").to_upper()
	return "A"

func _get_config(p_node: Node) -> Dictionary:
	if is_instance_valid(p_node) and p_node.has_method("get_basic_attacks_config"):
		var raw_cfg: Variant = p_node.call("get_basic_attacks_config")
		if typeof(raw_cfg) == TYPE_DICTIONARY and not (raw_cfg as Dictionary).is_empty():
			return raw_cfg as Dictionary
	if GameConstants and typeof(GameConstants.BASIC_ATTACKS_CONFIG) == TYPE_DICTIONARY:
		return GameConstants.BASIC_ATTACKS_CONFIG
	return {}

func _equip_selection(style_id: String, passive_id: String) -> void:
	if NetworkManager:
		NetworkManager.send_event("equipBasicAttack", {
			"styleId": style_id,
			"passiveId": passive_id
		})

func _confirm_equip_unmatched_passive(style_id: String, passive_id: String, msg: String) -> void:
	var dlg := ConfirmationDialog.new()
	dlg.title = "⚠️ Pasiva sin skill activo"
	dlg.dialog_text = msg
	dlg.ok_button_text = "Equipar igual"
	dlg.cancel_button_text = "Cancelar"
	dlg.confirmed.connect(func():
		_equip_selection(style_id, passive_id)
		if is_instance_valid(dlg):
			dlg.queue_free()
	)
	dlg.canceled.connect(func():
		if is_instance_valid(dlg):
			dlg.queue_free()
	)
	add_child(dlg)
	dlg.popup_centered()

func _normalize_skill_key(raw_name: String) -> String:
	var s: String = raw_name.strip_edges().to_upper()
	if s == "REFLECT":
		return "REFLECT-OMEGA"
	return s

func _get_player_active_build(p_node: Node) -> Dictionary:
	var skills: Array[String] = []
	var sphere_count: int = 0
	var has_ultimate: bool = false
	var ammos: Array[String] = ["laser", "missile"]

	if is_instance_valid(p_node):
		var sm: Node = p_node.get_node_or_null("SpheresManager")
		if is_instance_valid(sm) and sm.has_method("get_equipped_skill"):
			for i in range(4):
				var sk_v: Variant = sm.call("get_equipped_skill", i)
				if typeof(sk_v) == TYPE_DICTIONARY:
					var sk: Dictionary = sk_v as Dictionary
					var sk_name: String = _normalize_skill_key(str(sk.get("skill_name", sk.get("name", ""))))
					if sk_name != "":
						sphere_count += 1
						if not skills.has(sk_name):
							skills.append(sk_name)
		var ult_name: String = _normalize_skill_key(str(p_node.get("equipped_ultimate")))
		if ult_name != "" and ult_name != "NULL":
			has_ultimate = true
			if not skills.has(ult_name):
				skills.append(ult_name)
		var raw_ammos: Variant = p_node.get("ammo_slots")
		if typeof(raw_ammos) == TYPE_ARRAY and not (raw_ammos as Array).is_empty():
			ammos.clear()
			for a_v in raw_ammos as Array:
				var a_str: String = str(a_v).strip_edges().to_lower()
				if a_str != "" and not ammos.has(a_str):
					ammos.append(a_str)
	return {
		"skills": skills,
		"sphere_count": sphere_count,
		"has_ultimate": has_ultimate,
		"ammos": ammos
	}

func _check_pool_synergy(pool_id: String, active_build: Dictionary, charge_pools: Dictionary) -> Dictionary:
	var pool_dict: Dictionary = _as_dict(charge_pools.get(pool_id, {}))
	if pool_dict.is_empty() or not bool(pool_dict.get("enabled", true)):
		return {"active": false, "matched": [], "required": [], "pool_name": pool_id}
	var pool_name: String = str(pool_dict.get("name", pool_id))
	var dets_v: Variant = pool_dict.get("detonators", [])
	var matched: Array[String] = []
	var required: Array[String] = []
	var active_skills: Array = active_build.get("skills", [])
	var active_ammos: Array = active_build.get("ammos", [])

	if typeof(dets_v) == TYPE_ARRAY:
		for d_v in dets_v as Array:
			if typeof(d_v) != TYPE_DICTIONARY:
				continue
			var d: Dictionary = d_v as Dictionary
			if not bool(d.get("enabled", true)):
				continue
			var t_type: String = str(d.get("triggerType", "skill")).to_lower()
			var trigs_v: Variant = d.get("triggers", [])
			if typeof(trigs_v) != TYPE_ARRAY:
				continue
			for tr_v in trigs_v as Array:
				var tr_raw: String = str(tr_v).strip_edges()
				if tr_raw == "":
					continue
				if t_type == "ammo":
					var tr_low: String = tr_raw.to_lower()
					if not required.has(tr_raw.to_upper()):
						required.append(tr_raw.to_upper())
					if active_ammos.has(tr_low) and not matched.has(tr_raw.to_upper()):
						matched.append(tr_raw.to_upper())
				else:
					var tr_up: String = _normalize_skill_key(tr_raw)
					if not required.has(tr_raw):
						required.append(tr_raw)
					if active_skills.has(tr_up) and not matched.has(tr_raw):
						matched.append(tr_raw)
	return {
		"active": not matched.is_empty(),
		"matched": matched,
		"required": required,
		"pool_name": pool_name
	}

func _evaluate_passive_synergy(pas: Dictionary, active_build: Dictionary) -> Dictionary:
	var eff: String = str(pas.get("effectType", ""))
	var ep: Dictionary = _as_dict(pas.get("effectParams", {}))
	var pas_name: String = str(pas.get("name", "Pasiva"))
	var combos_cfg: Dictionary = _as_dict(NetworkManager.server_config.get("combatCombosConfig", {})) if (NetworkManager and typeof(NetworkManager.server_config) == TYPE_DICTIONARY) else {}
	var charge_pools: Dictionary = _as_dict(combos_cfg.get("chargePools", {}))

	if eff == "generate_charge_pool":
		var pool_id: String = str(ep.get("poolId", ""))
		var p_chk: Dictionary = _check_pool_synergy(pool_id, active_build, charge_pools)
		if bool(p_chk.get("active", false)):
			var m_arr: Array = p_chk.get("matched", [])
			return {"priority": 0, "needs_confirm": false, "status_text": "✓ Activo con: " + ", ".join(PackedStringArray(m_arr)), "confirm_msg": ""}
		var req_arr: Array = p_chk.get("required", [])
		var req_txt: String = ", ".join(PackedStringArray(req_arr)) if not req_arr.is_empty() else str(p_chk.get("pool_name", pool_id))
		return {
			"priority": 2,
			"needs_confirm": true,
			"status_text": "⚠️ Requiere skill activo: " + req_txt,
			"confirm_msg": "La pasiva \"%s\" genera cargas de %s, pero no tenés equipado ningún skill o munición que las consuma (%s).\n\n¿Querés equiparla igual?" % [pas_name, str(p_chk.get("pool_name", pool_id)), req_txt]
		}

	if eff == "refresh_charge_pools":
		var pid: String = str(ep.get("poolId", "*"))
		if pid == "*" or pid == "":
			var any_matched: Array[String] = []
			for k in charge_pools.keys():
				var sub_chk: Dictionary = _check_pool_synergy(str(k), active_build, charge_pools)
				if bool(sub_chk.get("active", false)):
					for m_item in sub_chk.get("matched", []):
						if not any_matched.has(str(m_item)):
							any_matched.append(str(m_item))
			if not any_matched.is_empty():
				return {"priority": 0, "needs_confirm": false, "status_text": "✓ Mantiene cargas de: " + ", ".join(PackedStringArray(any_matched)), "confirm_msg": ""}
			return {
				"priority": 2,
				"needs_confirm": true,
				"status_text": "⚠️ No tenés skills activos que usen cargas de combo",
				"confirm_msg": "La pasiva \"%s\" refresca cargas de combo, pero actualmente no tenés equipado ningún skill que utilice cargas.\n\n¿Querés equiparla igual?" % pas_name
			}
		var sp_chk: Dictionary = _check_pool_synergy(pid, active_build, charge_pools)
		if bool(sp_chk.get("active", false)):
			var m2: Array = sp_chk.get("matched", [])
			return {"priority": 0, "needs_confirm": false, "status_text": "✓ Mantiene cargas de: " + ", ".join(PackedStringArray(m2)), "confirm_msg": ""}
		var req2: Array = sp_chk.get("required", [])
		var req2_txt: String = ", ".join(PackedStringArray(req2)) if not req2.is_empty() else str(sp_chk.get("pool_name", pid))
		return {
			"priority": 2,
			"needs_confirm": true,
			"status_text": "⚠️ Requiere skill activo: " + req2_txt,
			"confirm_msg": "La pasiva \"%s\" refresca cargas de %s, pero no tenés equipado ningún skill que las use (%s).\n\n¿Querés equiparla igual?" % [pas_name, str(sp_chk.get("pool_name", pid)), req2_txt]
		}

	if eff == "cdr_spheres":
		var inc_ult: bool = bool(ep.get("includeUltimate", false))
		var has_sp: bool = int(active_build.get("sphere_count", 0)) > 0 or (inc_ult and bool(active_build.get("has_ultimate", false)))
		if has_sp:
			return {"priority": 0, "needs_confirm": false, "status_text": "✓ Activo con tus habilidades equipadas", "confirm_msg": ""}
		return {
			"priority": 2,
			"needs_confirm": true,
			"status_text": "⚠️ No tenés habilidades equipadas para reducir CD",
			"confirm_msg": "La pasiva \"%s\" reduce el enfriamiento de habilidades, pero actualmente no tenés ninguna habilidad equipada.\n\n¿Querés equiparla igual?" % pas_name
		}

	# Genéricas: funcionan con cualquier build
	return {"priority": 1, "needs_confirm": false, "status_text": "", "confirm_msg": ""}

func _passive_filter_category(eff: String) -> String:
	if eff in ["refresh_charge_pools", "generate_charge_pool"]:
		return "cargas"
	if eff in ["bonus_vs_shield", "execute_bonus", "echo_strike", "aoe_splash", "apply_bleed", "apply_vulnerable"]:
		return "dano"
	if eff in ["shield_restore", "hp_heal"]:
		return "supervivencia"
	return "utilidad"

func _style_icon_tex(style_cfg: Dictionary) -> Texture2D:
	var path: String = str(style_cfg.get("iconPath", ""))
	if path != "":
		return InventoryCache.get_texture(path)
	return null

func _as_dict(v: Variant) -> Dictionary:
	if typeof(v) == TYPE_DICTIONARY:
		return v as Dictionary
	return {}

func update_ui() -> void:
	if not is_instance_valid(inv_main):
		return
	var cur_frame := Engine.get_process_frames()
	if _last_update_frame == cur_frame:
		return
	_last_update_frame = cur_frame

	if is_instance_valid(_right_scroll):
		_saved_scroll = _right_scroll.scroll_vertical
	_right_scroll = null
	_combat_warn_lbl = null

	for c in get_children():
		remove_child(c)
		c.queue_free()

	_bind_player_signal()
	var p_node: Node = get_tree().get_first_node_in_group("player")
	var cfg: Dictionary = _get_config(p_node)
	var c_info: Dictionary = _get_combat_lock_info(p_node, cfg)
	var is_comb: bool = bool(c_info.get("locked", false))
	var rem_sec: int = int(c_info.get("rem_sec", 0))

	var styles: Dictionary = _as_dict(cfg.get("styles", {}))
	var passives: Dictionary = _as_dict(cfg.get("passives", {}))
	var triggers_lib: Dictionary = _as_dict(cfg.get("triggersLib", {}))

	var raw_style: Variant = p_node.get("equipped_basic_style") if is_instance_valid(p_node) else null
	var raw_pas: Variant = p_node.get("equipped_basic_passive") if is_instance_valid(p_node) else null
	var cur_style_id: String = str(raw_style) if (raw_style != null and str(raw_style) != "") else str(cfg.get("defaultStyleId", "melee_sable"))
	var cur_passive_id: String = str(raw_pas) if raw_pas != null else ""

	_last_combat_locked = is_comb
	_last_combat_rem_sec = rem_sec
	_last_style_id = cur_style_id
	_last_passive_id = cur_passive_id

	var cur_style: Dictionary = _as_dict(styles.get(cur_style_id, {}))
	var cur_passive: Dictionary = _as_dict(passives.get(cur_passive_id, {})) if cur_passive_id != "" else {}
	var cur_category: String = str(cur_style.get("category", "melee"))

	var master_v := VBoxContainer.new()
	master_v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	master_v.offset_left = 10; master_v.offset_right = -10
	master_v.offset_top = 10; master_v.offset_bottom = -10
	master_v.add_theme_constant_override("separation", 12)
	add_child(master_v)

	# Cabecera
	var header := HBoxContainer.new()
	master_v.add_child(header)

	var title := Label.new()
	title.text = "SISTEMA DE ATAQUE BÁSICO Y PASIVA ÚNICA (TECLA: %s)" % _get_basic_key_label()
	title.add_theme_font_size_override("font_size", 13)
	title.modulate = Color(1.0, 0.85, 0.28)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)

	if is_comb:
		var warn := Label.new()
		warn.text = "⚠️ BLOQUEADO EN COMBATE (%ds)" % maxi(1, rem_sec)
		warn.modulate = StatColors.NEGATIVE
		warn.add_theme_font_size_override("font_size", 13)
		header.add_child(warn)
		_combat_warn_lbl = warn

	master_v.add_child(HSeparator.new())

	# Split Principal
	var main_h := HBoxContainer.new()
	main_h.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main_h.add_theme_constant_override("separation", 18)
	master_v.add_child(main_h)

	# === COLUMNA IZQUIERDA: BUILD ACTIVA ===
	var left_panel := PanelContainer.new()
	left_panel.custom_minimum_size = Vector2(290, 0)
	var left_sb := StyleBoxFlat.new()
	left_sb.bg_color = Color(0.03, 0.06, 0.11, 0.92)
	left_sb.border_color = Color(0.0, 0.82, 0.96, 0.45)
	left_sb.set_border_width_all(1)
	left_sb.set_corner_radius_all(8)
	left_sb.content_margin_left = 14; left_sb.content_margin_right = 14
	left_sb.content_margin_top = 14; left_sb.content_margin_bottom = 14
	left_panel.add_theme_stylebox_override("panel", left_sb)
	main_h.add_child(left_panel)

	var left_v := VBoxContainer.new()
	left_v.add_theme_constant_override("separation", 10)
	left_panel.add_child(left_v)

	var sub_lbl := Label.new()
	sub_lbl.text = "CONFIGURACIÓN ACTIVA"
	sub_lbl.add_theme_font_size_override("font_size", 13)
	sub_lbl.modulate = Color(0.65, 0.78, 0.92)
	left_v.add_child(sub_lbl)

	if not cur_style.is_empty():
		var s_col: Color = _parse_color(str(cur_style.get("color", "#00e5ff")), Color.CYAN)
		var st_row := HBoxContainer.new()
		st_row.add_theme_constant_override("separation", 10)
		left_v.add_child(st_row)

		var tex: Texture2D = _style_icon_tex(cur_style)
		if tex != null:
			var tex_rect := TextureRect.new()
			tex_rect.texture = tex
			tex_rect.custom_minimum_size = Vector2(46, 46)
			tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tex_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			st_row.add_child(tex_rect)
		else:
			var ico := Label.new()
			ico.text = str(cur_style.get("icon", "⚔️"))
			ico.add_theme_font_size_override("font_size", 28)
			st_row.add_child(ico)

		var name_v := VBoxContainer.new()
		name_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		st_row.add_child(name_v)

		var s_name := Label.new()
		s_name.text = str(cur_style.get("name", cur_style_id)).to_upper()
		s_name.add_theme_font_size_override("font_size", 14)
		s_name.modulate = s_col
		name_v.add_child(s_name)

		var s_cat := Label.new()
		s_cat.text = "Arquetipo: " + cur_category.to_upper()
		s_cat.add_theme_font_size_override("font_size", 12)
		s_cat.modulate = Color(0.7, 0.78, 0.88)
		name_v.add_child(s_cat)

		var s_desc := StatColors.create_desc_label(str(cur_style.get("desc", "")), 11, Color(0.84, 0.9, 0.96))
		left_v.add_child(s_desc)

		var raw_base_dmg: Variant = p_node.get("base_laser_damage") if is_instance_valid(p_node) else null
		var ship_dmg: float = float(raw_base_dmg) if raw_base_dmg != null else 100.0
		var dmg_pct: float = float(cur_style.get("damagePct", 100.0))
		var fin_dmg_pct: float = float(cur_style.get("finisherDamagePct", round(dmg_pct * float(cur_style.get("finisherMult", 1.4)))))
		var est_dmg: float = round(ship_dmg * (dmg_pct / 100.0))
		var est_fin: float = round(ship_dmg * (fin_dmg_pct / 100.0))
		var cast_txt: String = _fmt_cast_ms(cur_style.get("castTimeMs", 100.0))

		var stats_box := VBoxContainer.new()
		stats_box.add_theme_constant_override("separation", 4)
		left_v.add_child(stats_box)
		var stat_lines: Array[Array] = [
			["💥 Daño estimado: %s (%s%%)" % [_fmt_num(est_dmg), _fmt_num(dmg_pct)], StatColors.ATTACK],
			["🔥 Remate (Golpe %d): %s (%s%%)" % [int(cur_style.get("comboLength", 3)), _fmt_num(est_fin), _fmt_num(fin_dmg_pct)], StatColors.CRIT],
			["🎯 Alcance: %s" % _fmt_num(cur_style.get("range", 220)), StatColors.RANGE],
			["⏱️ CD entre ataques: %s" % _fmt_ms(cur_style.get("cooldownMs", 480)), StatColors.COOLDOWN],
			["⏲️ CD post-combo: %s" % _fmt_ms(cur_style.get("finisherCooldownMs", cur_style.get("cooldownMs", 480))), StatColors.COOLDOWN],
			["⚡ Duración de stacks: %s" % _fmt_ms(cur_style.get("comboResetMs", 2400)), StatColors.COOLDOWN],
			["⏳ Casteo: %s" % cast_txt, StatColors.COOLDOWN]
		]
		for line_data in stat_lines:
			var l := Label.new()
			l.text = str(line_data[0])
			l.add_theme_font_size_override("font_size", 13)
			l.modulate = line_data[1] as Color
			stats_box.add_child(l)

	left_v.add_child(HSeparator.new())

	var pas_hdr := Label.new()
	pas_hdr.text = "PASIVA ÚNICA EQUIPADA"
	pas_hdr.add_theme_font_size_override("font_size", 13)
	pas_hdr.modulate = Color(1.0, 0.85, 0.35)
	left_v.add_child(pas_hdr)

	if not cur_passive.is_empty():
		var p_col: Color = _parse_color(str(cur_passive.get("color", "#ffd166")), Color("#ffd166"))
		var p_title := Label.new()
		p_title.text = "%s %s" % [str(cur_passive.get("icon", "✦")), str(cur_passive.get("name", cur_passive_id))]
		p_title.add_theme_font_size_override("font_size", 13)
		p_title.modulate = p_col
		left_v.add_child(p_title)

		var p_desc := StatColors.create_desc_label(str(cur_passive.get("desc", "")), 11, Color(0.9, 0.94, 0.98))
		left_v.add_child(p_desc)

		var unequip_btn := Button.new()
		unequip_btn.text = "QUITAR PASIVA"
		unequip_btn.disabled = is_comb
		unequip_btn.pressed.connect(_equip_selection.bind(cur_style_id, ""))
		left_v.add_child(unequip_btn)
	else:
		var empty_p := Label.new()
		empty_p.text = "Ninguna pasiva equipada.\nSeleccioná una de la lista de la derecha para potenciar tu ataque básico."
		empty_p.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty_p.add_theme_font_size_override("font_size", 13)
		empty_p.modulate = Color(0.6, 0.66, 0.74)
		left_v.add_child(empty_p)

	# === COLUMNA DERECHA: SELECTOR DE ESTILOS + CATÁLOGO DE PASIVAS ===
	var right_scroll := ScrollContainer.new()
	right_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main_h.add_child(right_scroll)
	_right_scroll = right_scroll

	var right_v := VBoxContainer.new()
	right_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_v.add_theme_constant_override("separation", 14)
	right_scroll.add_child(right_v)

	# 1. Estilos (4 tipos)
	var styles_title := Label.new()
	styles_title.text = "1. ELEGÍ TU ESTILO DE ATAQUE BÁSICO"
	styles_title.add_theme_font_size_override("font_size", 14)
	styles_title.modulate = Color(0.35, 0.9, 1.0)
	right_v.add_child(styles_title)

	var styles_grid := GridContainer.new()
	styles_grid.columns = 2
	styles_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	styles_grid.add_theme_constant_override("h_separation", 10)
	styles_grid.add_theme_constant_override("v_separation", 10)
	right_v.add_child(styles_grid)

	for s_id in styles.keys():
		var st_dict: Dictionary = _as_dict(styles[s_id])
		if st_dict.is_empty() or not bool(st_dict.get("enabled", true)):
			continue
		styles_grid.add_child(_build_style_card(str(s_id), st_dict, str(s_id) == cur_style_id, cur_passive_id, is_comb))

	right_v.add_child(HSeparator.new())

	# 2. Filtros + Pasivas Únicas
	var pas_top := HBoxContainer.new()
	pas_top.add_theme_constant_override("separation", 8)
	right_v.add_child(pas_top)

	var pas_title := Label.new()
	pas_title.text = "2. PASIVAS ÚNICAS DISPONIBLES"
	pas_title.add_theme_font_size_override("font_size", 14)
	pas_title.modulate = Color(1.0, 0.85, 0.35)
	pas_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pas_top.add_child(pas_title)

	var filter_defs: Array[Array] = [
		["all", "Todas"],
		["cargas", "Cargas/Combos"],
		["dano", "Daño"],
		["supervivencia", "Escudo/Cura"],
		["utilidad", "Utilidad/CDR"]
	]
	for f_pair in filter_defs:
		var f_key: String = str(f_pair[0])
		var f_lbl: String = str(f_pair[1])
		var fb := Button.new()
		fb.text = f_lbl
		fb.toggle_mode = true
		fb.button_pressed = (_active_filter == f_key)
		fb.pressed.connect(_set_filter.bind(f_key))
		pas_top.add_child(fb)

	var pas_grid := GridContainer.new()
	pas_grid.columns = 2
	pas_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pas_grid.add_theme_constant_override("h_separation", 10)
	pas_grid.add_theme_constant_override("v_separation", 10)
	right_v.add_child(pas_grid)

	var active_build: Dictionary = _get_player_active_build(p_node)
	var pas_entries: Array[Dictionary] = []
	for p_id in passives.keys():
		var pas_dict: Dictionary = _as_dict(passives[p_id])
		if pas_dict.is_empty() or not bool(pas_dict.get("enabled", true)):
			continue
		if _active_filter != "all" and _passive_filter_category(str(pas_dict.get("effectType", ""))) != _active_filter:
			continue
		var syn: Dictionary = _evaluate_passive_synergy(pas_dict, active_build)
		pas_entries.append({
			"id": str(p_id),
			"pas": pas_dict,
			"syn": syn,
			"is_eq": (str(p_id) == cur_passive_id)
		})

	# Ordenar: primero skills activados (0) y genéricos (1), al final los sin skill activado (2)
	pas_entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var pa: int = int(_as_dict(a.get("syn", {})).get("priority", 1))
		var pb: int = int(_as_dict(b.get("syn", {})).get("priority", 1))
		if pa != pb:
			return pa < pb
		if bool(a.get("is_eq", false)) != bool(b.get("is_eq", false)):
			return bool(a.get("is_eq", false))
		var na: String = str(_as_dict(a.get("pas", {})).get("name", a.get("id", "")))
		var nb: String = str(_as_dict(b.get("pas", {})).get("name", b.get("id", "")))
		return na.nocasecmp_to(nb) < 0
	)

	for entry in pas_entries:
		pas_grid.add_child(_build_passive_card(str(entry["id"]), _as_dict(entry["pas"]), bool(entry["is_eq"]), cur_style_id, cur_category, triggers_lib, is_comb, _as_dict(entry["syn"])))

	if _saved_scroll > 0:
		right_scroll.set_deferred("scroll_vertical", _saved_scroll)

func _set_filter(f_key: String) -> void:
	_active_filter = f_key
	update_ui()

func _check_reqs_local(reqs: Variant) -> Dictionary:
	if typeof(reqs) != TYPE_ARRAY:
		return {"ok": true, "msg": ""}
	var req_arr: Array = reqs as Array
	if req_arr.is_empty() or not NetworkManager or not NetworkManager.has_method("check_requirements_local"):
		return {"ok": true, "msg": ""}
	var raw_chk: Variant = NetworkManager.call("check_requirements_local", req_arr)
	if typeof(raw_chk) == TYPE_DICTIONARY:
		return raw_chk as Dictionary
	return {"ok": true, "msg": ""}

func _build_style_card(s_id: String, st: Dictionary, is_eq: bool, cur_passive_id: String, is_comb: bool) -> Control:
	var col: Color = _parse_color(str(st.get("color", "#00e5ff")), Color.CYAN)
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(col.r * 0.14, col.g * 0.14, col.b * 0.16, 0.92) if is_eq else Color(0.04, 0.07, 0.12, 0.88)
	sb.border_color = col if is_eq else Color(1, 1, 1, 0.12)
	sb.set_border_width_all(2 if is_eq else 1)
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 10; sb.content_margin_right = 10
	sb.content_margin_top = 10; sb.content_margin_bottom = 10
	card.add_theme_stylebox_override("panel", sb)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	card.add_child(vb)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	vb.add_child(top)

	var tex: Texture2D = _style_icon_tex(st)
	if tex != null:
		var tex_rect := TextureRect.new()
		tex_rect.texture = tex
		tex_rect.custom_minimum_size = Vector2(48, 48)
		tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tex_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tex_rect.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		tex_rect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		top.add_child(tex_rect)

	var title_v := VBoxContainer.new()
	title_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_v.alignment = BoxContainer.ALIGNMENT_CENTER
	title_v.add_theme_constant_override("separation", 2)
	top.add_child(title_v)

	var lbl := Label.new()
	lbl.text = str(st.get("name", s_id)) if tex != null else ("%s %s" % [str(st.get("icon", "⚔️")), str(st.get("name", s_id))])
	lbl.add_theme_font_size_override("font_size", 13)
	lbl.modulate = col
	title_v.add_child(lbl)

	var meta := Label.new()
	meta.text = "%s%% · %s · CD %s/%s · ⏳ %s" % [
		_fmt_num(st.get("damagePct", 100)),
		_fmt_num(st.get("range", 220)),
		_fmt_ms(st.get("cooldownMs", 480)),
		_fmt_ms(st.get("finisherCooldownMs", st.get("cooldownMs", 480))),
		_fmt_cast_ms(st.get("castTimeMs", 100))
	]
	meta.add_theme_font_size_override("font_size", 12)
	meta.modulate = Color(0.75, 0.82, 0.9)
	title_v.add_child(meta)

	var desc := StatColors.create_desc_label(str(st.get("desc", "")), 10, Color(0.84, 0.88, 0.94))
	vb.add_child(desc)

	var chk: Dictionary = _check_reqs_local(st.get("requirements", []))
	var req_ok: bool = bool(chk.get("ok", true))
	var req_msg: String = str(chk.get("msg", ""))

	if not req_ok:
		var r_lbl := Label.new()
		r_lbl.text = "🔒 " + req_msg
		r_lbl.add_theme_font_size_override("font_size", 12)
		r_lbl.modulate = Color(1.0, 0.35, 0.35)
		vb.add_child(r_lbl)

	var btn := Button.new()
	btn.text = "✅ EQUIPADO" if is_eq else "EQUIPAR ESTILO"
	btn.disabled = is_eq or is_comb or not req_ok
	btn.pressed.connect(_equip_selection.bind(s_id, cur_passive_id))
	vb.add_child(btn)

	return card

func _build_passive_card(p_id: String, pas: Dictionary, is_eq: bool, cur_style_id: String, cur_category: String, triggers_lib: Dictionary, is_comb: bool, syn: Dictionary = {}) -> Control:
	var syn_prio: int = int(syn.get("priority", 1))
	var needs_confirm: bool = bool(syn.get("needs_confirm", false))
	var status_txt: String = str(syn.get("status_text", ""))
	var confirm_msg: String = str(syn.get("confirm_msg", ""))
	var allowed_v: Variant = pas.get("allowedCategories", [])
	var cat_ok: bool = true
	var allowed_psa := PackedStringArray()
	if typeof(allowed_v) == TYPE_ARRAY:
		var allowed_arr: Array = allowed_v as Array
		if not allowed_arr.is_empty():
			cat_ok = allowed_arr.has(cur_category)
			for cat_item in allowed_arr:
				allowed_psa.append(str(cat_item))

	var chk: Dictionary = _check_reqs_local(pas.get("requirements", []))
	var req_ok: bool = bool(chk.get("ok", true))
	var req_msg: String = str(chk.get("msg", ""))
	var is_inactive: bool = (not is_eq) and (needs_confirm or not cat_ok or not req_ok)

	var col: Color = _parse_color(str(pas.get("color", "#ffd166")), Color("#ffd166"))
	var muted_gray: Color = Color(0.55, 0.59, 0.65, 0.75)
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sb := StyleBoxFlat.new()
	if is_eq:
		sb.bg_color = Color(col.r * 0.14, col.g * 0.14, col.b * 0.16, 0.92)
		sb.border_color = col
	elif is_inactive:
		sb.bg_color = Color(0.04, 0.05, 0.07, 0.70)
		sb.border_color = Color(0.35, 0.38, 0.44, 0.38)
	else:
		sb.bg_color = Color(0.04, 0.07, 0.12, 0.88)
		sb.border_color = Color(0.25, 0.95, 0.55, 0.35) if syn_prio == 0 else Color(1, 1, 1, 0.1)
	sb.set_border_width_all(2 if is_eq else 1)
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 10; sb.content_margin_right = 10
	sb.content_margin_top = 8; sb.content_margin_bottom = 8
	card.add_theme_stylebox_override("panel", sb)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 5)
	card.add_child(vb)

	var top := HBoxContainer.new()
	vb.add_child(top)

	var lbl := Label.new()
	lbl.text = "%s %s" % [str(pas.get("icon", "✦")), str(pas.get("name", p_id))]
	lbl.add_theme_font_size_override("font_size", 14)
	lbl.modulate = muted_gray if is_inactive else col
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(lbl)

	var trig_key: String = str(pas.get("trigger", "on_hit"))
	var trig_info: Dictionary = _as_dict(triggers_lib.get(trig_key, {}))
	var trig_txt: String = str(trig_info.get("label", trig_key)) if not trig_info.is_empty() else trig_key
	var trig_lbl := Label.new()
	trig_lbl.text = trig_txt
	trig_lbl.add_theme_font_size_override("font_size", 13)
	trig_lbl.modulate = Color(0.48, 0.52, 0.58, 0.72) if is_inactive else Color(0.65, 0.76, 0.88)
	top.add_child(trig_lbl)

	if is_inactive:
		var desc := Label.new()
		desc.text = str(pas.get("desc", ""))
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc.add_theme_font_size_override("font_size", 12)
		desc.modulate = muted_gray
		vb.add_child(desc)
	else:
		var desc := StatColors.create_desc_label(str(pas.get("desc", "")), 10, Color(0.86, 0.9, 0.96))
		vb.add_child(desc)

	if not cat_ok:
		var c_warn := Label.new()
		c_warn.text = "Inactiva · Solo compatible con: " + ", ".join(allowed_psa)
		c_warn.add_theme_font_size_override("font_size", 13)
		c_warn.modulate = muted_gray
		vb.add_child(c_warn)

	if not req_ok:
		var r_lbl := Label.new()
		r_lbl.text = "🔒 " + req_msg
		r_lbl.add_theme_font_size_override("font_size", 13)
		r_lbl.modulate = StatColors.NEGATIVE
		vb.add_child(r_lbl)

	if status_txt != "":
		var syn_lbl := Label.new()
		syn_lbl.text = status_txt
		syn_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		syn_lbl.add_theme_font_size_override("font_size", 13)
		syn_lbl.modulate = muted_gray if needs_confirm else StatColors.POSITIVE
		vb.add_child(syn_lbl)

	var btn := Button.new()
	btn.text = "QUITAR PASIVA" if is_eq else "EQUIPAR PASIVA"
	btn.disabled = is_comb or not cat_ok or not req_ok
	if is_eq:
		btn.pressed.connect(_equip_selection.bind(cur_style_id, ""))
	elif needs_confirm:
		btn.pressed.connect(_confirm_equip_unmatched_passive.bind(cur_style_id, p_id, confirm_msg))
	else:
		btn.pressed.connect(_equip_selection.bind(cur_style_id, p_id))
	vb.add_child(btn)

	return card

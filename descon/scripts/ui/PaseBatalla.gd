extends Control

const CurrencyUI = preload("res://scripts/ui/CurrencyUI.gd")

var is_open = false
var battle_pass_data = null
var bp_config = null
var modal_active = false
var active_modales = []
var scroll_offset = 0
var _currency_hit_rects: Array = [] # [{rect: Rect2, currency: String}]
var _hovered_currency_idx: int = -1
var _hit_area: Control = null

func _ready():
	add_to_group("battlepass_ui")
	add_to_group("hud")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	_hit_area = Control.new()
	_hit_area.name = "HitArea"
	_hit_area.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_hit_area)

	var btn_close := preload("res://scripts/ui/ForgedUIStyle.gd").make_close_button(func():
		if is_open:
			toggle()
	, 26.0, "Cerrar (F4 / ESC)")
	btn_close.name = "BtnCloseBP"
	btn_close.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	btn_close.offset_left = -36.0
	btn_close.offset_right = -10.0
	btn_close.offset_top = 6.0
	btn_close.offset_bottom = 32.0
	_hit_area.add_child(btn_close)

	if NetworkManager:
		NetworkManager.battle_pass_state.connect(_on_battle_pass_state)
		if NetworkManager.is_logged_in:
			_request_state()
		else:
			NetworkManager.login_success.connect(_on_login_success_bp)

	visible = false

func _request_state():
	if NetworkManager:
		NetworkManager.send_event("getBattlePassState", {})

func _on_battle_pass_state(data: Variant):
	if typeof(data) == TYPE_DICTIONARY:
		battle_pass_data = data.get("battlePass", {})
		var c = data.get("config")
		bp_config = c if typeof(c) == TYPE_DICTIONARY else {}
		if is_open:
			queue_redraw()

func toggle():
	is_open = !is_open
	visible = is_open

	if is_open:
		scroll_offset = 0
		_request_state()
		UIWindowManager.register_open(self, close, _handle_sub_escape, _hit_area)
	else:
		UIWindowManager.register_close(self)
		for m in active_modales:
			if is_instance_valid(m):
				m.queue_free()
		active_modales.clear()
		modal_active = false

	queue_redraw()

func close():
	if is_open:
		is_open = false
		visible = false
		UIWindowManager.register_close(self)
		for m in active_modales:
			if is_instance_valid(m):
				m.queue_free()
		active_modales.clear()
		modal_active = false
		queue_redraw()

func close_modal():
	close()

func _handle_sub_escape() -> bool:
	while active_modales.size() > 0:
		var m = active_modales.pop_back()
		if is_instance_valid(m):
			m.queue_free()
			modal_active = active_modales.size() > 0
			return true
	return false

func _input(event):
	var focusNode = get_viewport().gui_get_focus_owner()
	if focusNode is LineEdit or focusNode is TextEdit:
		return

	if not NetworkManager.is_logged_in:
		return

	if event.is_action_pressed("ui_battlepass"):
		toggle()
		get_viewport().set_input_as_handled()
		return

	if not is_open:
		return

	if event is InputEventMouseMotion and is_open:
		if not UIWindowManager.is_window_at_point(self, event.position):
			if _hovered_currency_idx != -1:
				_hovered_currency_idx = -1
				tooltip_text = ""
				CurrencyUI.hide_tooltip_if_target(self, false)
			return
		var hit_idx := _find_currency_hit(event.position)
		if hit_idx != _hovered_currency_idx:
			_hovered_currency_idx = hit_idx
			if hit_idx >= 0:
				var entry = _currency_hit_rects[hit_idx]
				var cid := str(entry["currency"])
				var r: Rect2 = entry["rect"]
				var global_r := Rect2(global_position + r.position, r.size)
				tooltip_text = CurrencyUI.get_currency_name(cid)
				CurrencyUI.show_tooltip_at_rect(self, global_r, CurrencyUI.get_currency_name(cid), CurrencyUI.get_currency_color(cid), false)
			else:
				tooltip_text = ""
				CurrencyUI.hide_tooltip_if_target(self, false)

	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if not UIWindowManager.is_window_at_point(self, event.position):
			return
		var hit_idx := _find_currency_hit(event.position)
		if hit_idx >= 0:
			var entry = _currency_hit_rects[hit_idx]
			var cid := str(entry["currency"])
			var r: Rect2 = entry["rect"]
			var global_r := Rect2(global_position + r.position, r.size)
			CurrencyUI.toggle_tooltip_at_rect(self, global_r, CurrencyUI.get_currency_name(cid), CurrencyUI.get_currency_color(cid))
			get_viewport().set_input_as_handled()
			return

	if event is InputEventMouseButton and event.pressed:
		if not UIWindowManager.is_window_at_point(self, event.position):
			return
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			scroll_offset = max(scroll_offset - 30, 0)
			queue_redraw()
			get_viewport().set_input_as_handled()
			return
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			var levels_config = bp_config.get("levels", []) if bp_config else []
			var total_h = levels_config.size() * 120
			var visible_h = (get_viewport_rect().size.y * 0.85) - 120
			var max_scroll = max(0, total_h - visible_h)
			scroll_offset = min(scroll_offset + 30, max_scroll)
			queue_redraw()
			get_viewport().set_input_as_handled()
			return

func _draw():
	if not visible:
		return

	var screen_size = get_viewport_rect().size
	var r_size = Vector2(screen_size.x * 0.85, screen_size.y * 0.85)
	var r_pos = (screen_size - r_size) / 2.0
	if is_instance_valid(_hit_area):
		_hit_area.position = r_pos
		_hit_area.size = r_size
	var f = get_theme_font("font")
	if not f:
		f = get_theme_default_font()

	var header_h = 35
	var info_h = 32
	var content_top = r_pos.y + header_h + info_h + 6
	var content_bottom = r_pos.y + r_size.y - 5
	var card_w = r_size.x - 50
	var card_h = 110
	var card_gap = 10
	var half_w = card_w / 2 - 5

	draw_rect(Rect2(r_pos, r_size), Color(0.052, 0.048, 0.044, 0.98))
	draw_rect(Rect2(r_pos, r_size), Color(0.56, 0.45, 0.28, 0.85), false, 1.5)

	_currency_hit_rects.clear()
	if not battle_pass_data or not bp_config:
		HUDFrame.draw_tactical_modal(self, r_pos, r_size, "PASE DE BATALLA")
		var msg = "Cargando..." if not battle_pass_data else "Cargando configuracion..."
		draw_string(f, r_pos + Vector2(24, 68), msg, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.68, 0.65, 0.60))
		return

	var has_vip = battle_pass_data.get("isVip", false)
	var level = battle_pass_data.get("level", 1)
	var exp_val = battle_pass_data.get("exp", 0)
	var levels_config = bp_config.get("levels", []) if bp_config else []
	var current_level_config = null
	for l in levels_config:
		if l.get("level") == level:
			current_level_config = l
			break
	var exp_required = current_level_config.get("expRequired", 2000) if current_level_config else 2000

	# 1. Dibujar el contenido dinámico (las tarjetas de nivel) primero
	var levels_start_y = content_top - scroll_offset

	for i in range(levels_config.size()):
		var lvl = levels_config[i]
		var lvl_num = lvl.get("level", i + 1)
		var lvl_exp = lvl.get("expRequired", 2000)
		var free_reward = lvl.get("freeReward", null)
		var vip_reward = lvl.get("vipReward", null)
		var y_pos = levels_start_y + i * (card_h + card_gap)

		var clip_top = max(y_pos, content_top)
		var clip_bottom = min(y_pos + card_h, content_bottom)
		if clip_top >= clip_bottom:
			continue

		var clipped_h = clip_bottom - clip_top
		var is_current = lvl_num == level
		var is_locked = lvl_num > level
		var claimed_free = battle_pass_data.get("claimedFree", []).has(lvl_num)
		var claimed_vip = battle_pass_data.get("claimedVip", []).has(lvl_num)

		var card_color = Color(0.072, 0.066, 0.058, 0.94)
		var card_border = Color(0.38, 0.30, 0.20, 0.65)
		if is_current:
			card_color = Color(0.115, 0.098, 0.072, 0.96)
			card_border = Color(0.84, 0.72, 0.48, 0.92)
		elif is_locked:
			card_color = Color(0.042, 0.039, 0.036, 0.82)
			card_border = Color(0.22, 0.19, 0.16, 0.50)

		draw_rect(Rect2(r_pos.x + 25, clip_top, card_w, clipped_h), card_color)
		draw_rect(Rect2(r_pos.x + 25, clip_top, card_w, clipped_h), card_border, false, 1.2)

		var lx = r_pos.x + 30
		var rx = r_pos.x + 30 + half_w + 10
		var sep_x = r_pos.x + 25 + half_w + 5

		# Textos y líneas usando coordenadas relativas a y_pos en lugar de clip_top para que suban fluido
		var top_line_y = y_pos + 18
		if top_line_y >= content_top and top_line_y < content_bottom:
			draw_string(f, Vector2(lx, top_line_y), "NIVEL " + str(int(lvl_num)), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.90, 0.83, 0.69) if not is_locked else Color(0.45, 0.42, 0.38))
			draw_string(f, Vector2(lx + 80, top_line_y), "EXP " + str(int(lvl_exp)), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.60, 0.56, 0.50))
			if is_locked and not is_current:
				draw_string(f, Vector2(r_pos.x + 25 + card_w - 10, top_line_y), "BLOQ", HORIZONTAL_ALIGNMENT_RIGHT, -1, 9, Color(0.50, 0.46, 0.42))

		var sep_top = max(y_pos + 22, content_top)
		var sep_bottom = min(y_pos + card_h - 10, content_bottom)
		if sep_top < sep_bottom:
			draw_rect(Rect2(sep_x, sep_top, 1, sep_bottom - sep_top), Color(0.38, 0.30, 0.20, 0.55))

		var label_y = y_pos + 40
		if label_y >= content_top and label_y < content_bottom:
			draw_string(f, Vector2(lx, label_y), "GRATIS", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.3, 1, 0.3))
			draw_string(f, Vector2(rx, label_y), "VIP", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1, 0.8, 0))

		var free_label = _format_short_reward(free_reward) if free_reward else "-"
		var free_color = Color(0.5, 1, 0.5)
		var free_cur = _get_reward_currency(free_reward)
		if free_cur != "":
			free_color = CurrencyUI.get_currency_color(free_cur)
		if claimed_free:
			free_label = "RECLAMADO"
			free_color = Color(0.4, 0.4, 0.4)
		elif free_reward == null:
			free_color = Color(0.3, 0.3, 0.3)

		var reward_y = y_pos + 58
		if reward_y >= content_top and reward_y < content_bottom:
			draw_string(f, Vector2(lx, reward_y), free_label, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, free_color)
			if free_cur != "" and not claimed_free:
				_currency_hit_rects.append({"rect": Rect2(lx, reward_y - 12, 110, 16), "currency": free_cur})

		var vip_label = _format_short_reward(vip_reward) if vip_reward else "-"
		var vip_color = Color(1, 0.9, 0.3)
		var vip_cur = _get_reward_currency(vip_reward)
		if vip_cur != "":
			vip_color = CurrencyUI.get_currency_color(vip_cur)
		if claimed_vip:
			vip_label = "RECLAMADO"
			vip_color = Color(0.4, 0.4, 0.4)
		elif not has_vip:
			vip_label = "BLOQUEADO"
			vip_color = Color(0.4, 0.3, 0.1)
		elif vip_reward == null:
			vip_color = Color(0.3, 0.3, 0.3)
		if reward_y >= content_top and reward_y < content_bottom:
			draw_string(f, Vector2(rx, reward_y), vip_label, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, vip_color)
			if vip_cur != "" and not claimed_vip and has_vip:
				_currency_hit_rects.append({"rect": Rect2(rx, reward_y - 12, 110, 16), "currency": vip_cur})

		var lock_y = y_pos + 68
		var lock_clip_top = max(lock_y, content_top)
		var lock_clip_bottom = min(lock_y + 16, content_bottom)
		if not has_vip and vip_reward and lock_clip_top < lock_clip_bottom:
			draw_rect(Rect2(rx, lock_clip_top, half_w - 5, lock_clip_bottom - lock_clip_top), Color(0.3, 0.2, 0, 0.5))
			var lock_text_y = lock_y + 12
			if lock_text_y >= content_top and lock_text_y < content_bottom:
				draw_string(f, Vector2(rx + 4, lock_text_y), "HAZTE VIP PARA ACCEDER", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(1, 0.8, 0.3))

		var actual_y = y_pos + card_h - 10
		if is_current and actual_y >= content_top and actual_y < content_bottom:
			draw_string(f, Vector2(r_pos.x + 25 + card_w - 10, actual_y), "ACTUAL", HORIZONTAL_ALIGNMENT_RIGHT, -1, 9, Color(0.84, 0.72, 0.48))

	# 2. Tapas de fondo y cabecera forjada en hierro y bronce envejecido
	draw_rect(Rect2(r_pos.x + 2, r_pos.y + 2, r_size.x - 4, content_top - r_pos.y - 2), Color(0.052, 0.048, 0.044, 1.0))
	draw_rect(Rect2(r_pos.x + 2, content_bottom, r_size.x - 4, r_pos.y + r_size.y - content_bottom - 2), Color(0.052, 0.048, 0.044, 1.0))

	# Cabecera hierro oscuro + bronce envejecido
	draw_rect(Rect2(r_pos.x + 2, r_pos.y + 2, r_size.x - 4, header_h), Color(0.040, 0.036, 0.031, 1.0))
	var season = str(bp_config.get("seasonName", "PASE DE BATALLA")).to_upper()
	draw_string(f, r_pos + Vector2(24, 24), season, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.90, 0.83, 0.69))
	var vip_text = "VIP" if has_vip else "FREE"
	draw_string(f, r_pos + Vector2(r_size.x - 140, 24), vip_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.95, 0.80, 0.40) if has_vip else Color(0.60, 0.56, 0.50))

	# Botón X forjado arriba a la derecha
	var close_tex = preload("res://scripts/ui/ForgedUIStyle.gd").get_texture("res://assets/UI/btn_close_forged.png")
	var close_rect = Rect2(r_pos.x + r_size.x - 38, r_pos.y + 6, 26, 26)
	if close_tex != null:
		draw_texture_rect(close_tex, close_rect, false)
	else:
		draw_rect(close_rect, Color(0.56, 0.45, 0.28), false, 1.2)
		draw_string(f, close_rect.position + Vector2(8, 18), "X", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.90, 0.83, 0.69))

	# Panel de nivel/exp en obsidiana cálida
	var info_y = r_pos.y + header_h + 2
	draw_rect(Rect2(r_pos.x + 4, info_y, r_size.x - 8, info_h), Color(0.062, 0.056, 0.048, 1.0))
	var info_text = "NIVEL " + str(int(level)) + "   |   " + str(int(exp_val)) + " / " + str(int(exp_required)) + " EXP"
	draw_string(f, Vector2(r_pos.x, info_y + 21), info_text, HORIZONTAL_ALIGNMENT_CENTER, r_size.x, 13, Color(0.90, 0.83, 0.69))

	# Línea separadora en bronce envejecido
	var sep_y = content_top - 2
	draw_rect(Rect2(r_pos.x + 6, sep_y, r_size.x - 12, 1.5), Color(0.56, 0.45, 0.28, 0.65))

	# Doble marco perimetral hierro pavonado + bronce envejecido
	draw_rect(Rect2(r_pos, r_size), Color(0.045, 0.040, 0.035, 0.99), false, 3.5)
	draw_rect(Rect2(r_pos + Vector2(3, 3), r_size - Vector2(6, 6)), Color(0.56, 0.45, 0.28, 0.92), false, 1.4)

	# 3. Barra de scroll en bronce envejecido
	var total_h = levels_config.size() * (card_h + card_gap)
	var visible_h = content_bottom - content_top
	if total_h > visible_h:
		var sb_w = 8
		var sb_x = r_pos.x + r_size.x - sb_w - 8
		var sb_track_h = visible_h
		var sb_track_y = content_top

		var track_sb = StyleBoxFlat.new()
		track_sb.bg_color = Color(0.03, 0.028, 0.025, 0.75)
		track_sb.set_corner_radius_all(3)
		draw_style_box(track_sb, Rect2(sb_x, sb_track_y, sb_w, sb_track_h))

		var max_scroll = total_h - visible_h
		var scroll_ratio = clamp(float(scroll_offset) / float(max_scroll), 0.0, 1.0) if max_scroll > 0 else 0.0
		var thumb_h = (visible_h / float(total_h)) * sb_track_h
		thumb_h = max(thumb_h, 25)
		var thumb_y = sb_track_y + scroll_ratio * (sb_track_h - thumb_h)

		var grabber_sb = StyleBoxFlat.new()
		grabber_sb.bg_color = Color(0.54, 0.44, 0.27, 0.85)
		grabber_sb.border_color = Color(0.84, 0.72, 0.48, 0.65)
		grabber_sb.set_border_width_all(1)
		grabber_sb.set_corner_radius_all(3)
		draw_style_box(grabber_sb, Rect2(sb_x, thumb_y, sb_w, thumb_h))

func _get_reward_currency(reward) -> String:
	if not reward:
		return ""
	if reward.get("hubs", 0) > 0:
		return "hubs"
	if reward.get("ohcu", 0) > 0:
		return "ohcu"
	return ""

func _find_currency_hit(pos: Vector2) -> int:
	for i in range(_currency_hit_rects.size()):
		if _currency_hit_rects[i]["rect"].has_point(pos):
			return i
	return -1

func _format_short_reward(reward):
	if not reward:
		return "-"
	if reward.get("isPremium", false):
		return "VIP"
	if reward.get("itemName", ""):
		var amt = int(reward.get("itemAmount", 1))
		return (reward.itemName + " x" + str(amt)) if amt > 1 else reward.itemName
	if reward.get("hubs", 0) > 0:
		return CurrencyUI.get_currency_icon("hubs") + " " + CurrencyUI.format_number(int(reward.hubs))
	if reward.get("ohcu", 0) > 0:
		return CurrencyUI.get_currency_icon("ohcu") + " " + CurrencyUI.format_number(int(reward.ohcu))
	if reward.get("exp", 0) > 0:
		return str(int(reward.exp)) + " EXP"
	if reward.get("shipId", 0) > 0:
		return "Nave #" + str(int(reward.shipId))
	return "-"

func _show_result_modal(title, msg):
	modal_active = true
	preload("res://scripts/ui/ForgedUIStyle.gd").create_alert_modal(
		self, str(title), str(msg), active_modales,
		func(): modal_active = active_modales.size() > 0,
		136
	)

func _on_login_success_bp(_d = null) -> void:
	_request_state()

func _exit_tree() -> void:
	if UIWindowManager.is_reparenting:
		return
	if NetworkManager:
		if NetworkManager.battle_pass_state.is_connected(_on_battle_pass_state):
			NetworkManager.battle_pass_state.disconnect(_on_battle_pass_state)
		if NetworkManager.login_success.is_connected(_on_login_success_bp):
			NetworkManager.login_success.disconnect(_on_login_success_bp)

extends Control

# ==============================================================================
# PlayerClanUI.gd - Módulo Standalone de Gestión de Clan / Flota (Atajo: 'G')
# ==============================================================================
# - Ventana flotante/arrastrable "GESTIÓN DE CLAN Y FLOTA"
# - Creación, solicitudes de ingreso, lista de miembros, roles y configuración de clan
# - Sincronía autoritativa en tiempo real con NetworkManager y el servidor
# ==============================================================================

const ClanTabScript = preload("res://scripts/ui/inventory/ClanTab.gd")

var is_open: bool = false
var is_dragging: bool = false
var drag_offset: Vector2 = Vector2.ZERO

var window_panel: PanelContainer = null
var header_bar: Control = null
var clan_tab_instance: Control = null
var active_modales: Array = []

# Datos de clan expuestos para ClanTab.gd
var clan_data = null
var pending_clans = []
var received_invites = []
var last_clan_subtab = 0


func _ready():
	add_to_group("clan_ui")
	add_to_group("player_clan_ui")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false

	_build_ui_structure()
	_connect_signals()


func _connect_signals():
	if NetworkManager:
		if not NetworkManager.clan_data.is_connected(_on_clan_data_received):
			NetworkManager.clan_data.connect(_on_clan_data_received)
		if not NetworkManager.clan_member_status.is_connected(_on_clan_member_status):
			NetworkManager.clan_member_status.connect(_on_clan_member_status)
		if NetworkManager.has_signal("config_updated"):
			if not NetworkManager.config_updated.is_connected(_on_server_config_updated):
				NetworkManager.config_updated.connect(_on_server_config_updated)
		if NetworkManager.has_signal("game_notification"):
			if not NetworkManager.game_notification.is_connected(_on_game_notification):
				NetworkManager.game_notification.connect(_on_game_notification)


func _on_server_config_updated(_cfg: Dictionary = {}):
	if is_open:
		update_ui()


func _on_clan_data_received(data):
	clan_data = data
	if is_open:
		update_ui()


func _on_clan_member_status(data):
	if clan_data and typeof(clan_data) == TYPE_DICTIONARY and clan_data.has("members"):
		var target_user = str(data.get("user", "")).to_lower()
		for m in clan_data["members"]:
			if str(m.get("username", "")).to_lower() == target_user:
				m["online"] = data.get("online", false)
				break
	if is_open:
		update_ui()


func _on_game_notification(data: Dictionary):
	var msg = str(data.get("msg", ""))
	var type = str(data.get("type", "info"))
	if is_open and type == "error":
		_show_result_modal("AVISO DE FLOTA", msg)


# ==============================================================================
# CONSTRUCCIÓN DE LA ESTRUCTURA UI
# ==============================================================================
func _build_ui_structure():
	var blocker = Control.new()
	blocker.name = "ClickBlocker"
	blocker.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	blocker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(blocker)

	# Ventana flotante principal
	window_panel = PanelContainer.new()
	window_panel.name = "ClanWindow"
	window_panel.custom_minimum_size = Vector2(660, 500)
	window_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	window_panel.gui_input.connect(func(ev):
		if ev is InputEventMouseButton or ev is InputEventScreenTouch:
			get_viewport().set_input_as_handled()
	)

	const _ForgedUI = preload("res://scripts/ui/ForgedUIStyle.gd")
	_ForgedUI.apply_forged_chrome(window_panel, true, false)
	add_child(window_panel)

	_reposition_window()

	var margin = MarginContainer.new()
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 12)
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 14)
	window_panel.add_child(margin)

	var main_vbox = VBoxContainer.new()
	main_vbox.add_theme_constant_override("separation", 8)
	margin.add_child(main_vbox)

	# Cabecera arrastrable
	header_bar = PanelContainer.new()
	header_bar.custom_minimum_size = Vector2(0, 34)
	preload("res://scripts/ui/ForgedUIStyle.gd").bind_forged_header_feedback(header_bar)
	header_bar.gui_input.connect(_on_header_gui_input)
	main_vbox.add_child(header_bar)

	var h_box = HBoxContainer.new()
	h_box.add_theme_constant_override("separation", 8)
	header_bar.add_child(h_box)

	h_box.add_child(preload("res://scripts/ui/ForgedUIStyle.gd").make_header_icon("Clan", 22.0))

	var title_lbl = Label.new()
	title_lbl.text = "GESTIÓN DE CLAN Y FLOTA"
	title_lbl.add_theme_font_size_override("font_size", 14)
	title_lbl.add_theme_color_override("font_color", Color(1.0, 0.88, 0.45))
	title_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h_box.add_child(title_lbl)

	var spacer_h = Control.new()
	spacer_h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer_h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h_box.add_child(spacer_h)

	var btn_close = preload("res://scripts/ui/ForgedUIStyle.gd").make_close_button(toggle, 26.0, "Cerrar (G / ESC)")
	h_box.add_child(btn_close)

	# Instancia del módulo de Clan
	clan_tab_instance = Control.new()
	clan_tab_instance.name = "ClanTabModule"
	clan_tab_instance.set_script(ClanTabScript)
	clan_tab_instance.size_flags_vertical = Control.SIZE_EXPAND_FILL
	clan_tab_instance.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if clan_tab_instance.has_method("setup"):
		clan_tab_instance.setup(self)
	main_vbox.add_child(clan_tab_instance)


# Compatibilidad con métodos llamados desde ClanTab.gd
func hide_item_info():
	pass

func _show_modal(title: String, message: String, on_confirm: Callable, extra_control: Control = null):
	_close_all_modales()
	preload("res://scripts/ui/ForgedUIStyle.gd").create_confirm_modal(self, title, message, on_confirm, extra_control, active_modales, Callable(), 135)


func _show_result_modal(title: String, message: String):
	_close_all_modales()
	preload("res://scripts/ui/ForgedUIStyle.gd").create_alert_modal(self, title, message, active_modales, Callable(), 136)


func update_ui():
	if not is_open: return
	if is_instance_valid(clan_tab_instance) and clan_tab_instance.has_method("update_ui"):
		clan_tab_instance.update_ui()


func toggle():
	is_open = !is_open
	visible = is_open

	if is_open:
		_reposition_window()
		_connect_signals()
		if NetworkManager:
			NetworkManager.send_event("getClanData", {})
		update_ui()
		UIWindowManager.register_open(self, func():
			if is_open: toggle()
		, _handle_sub_escape, window_panel)
	else:
		_close_all_modales()
		UIWindowManager.register_close(self)

	var hud = get_tree().get_first_node_in_group("hud")
	if is_instance_valid(hud) and hud.has_method("_update_icon_state"):
		hud._update_icon_state("Clan", is_open)


func _handle_sub_escape() -> bool:
	if active_modales.size() > 0:
		var m = active_modales.pop_back()
		if is_instance_valid(m): m.queue_free()
		return true
	return false


func _reposition_window():
	var vp_size = get_viewport_rect().size
	var target_w = min(660.0, vp_size.x * 0.95)
	var target_h = min(500.0, vp_size.y * 0.90)
	window_panel.custom_minimum_size = Vector2(target_w, target_h)
	window_panel.size = Vector2(target_w, target_h)
	var pos_x = max(10.0, (vp_size.x - target_w) / 2.0)
	var pos_y = max(10.0, (vp_size.y - target_h) / 2.0)
	window_panel.position = Vector2(pos_x, pos_y)


func _close_all_modales():
	for m in active_modales:
		if is_instance_valid(m): m.queue_free()
	active_modales.clear()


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
	elif (event is InputEventMouseMotion or event is InputEventScreenDrag) and is_dragging:
		var event_pos = event.global_position if "global_position" in event else event.position
		var new_pos = event_pos + drag_offset
		var vp_size = get_viewport_rect().size
		new_pos.x = clampf(new_pos.x, 0, vp_size.x - window_panel.size.x)
		new_pos.y = clampf(new_pos.y, 0, vp_size.y - window_panel.size.y)
		window_panel.global_position = new_pos
		handled = true

	if handled:
		get_viewport().set_input_as_handled()


func _input(event: InputEvent):
	var focus_node = get_viewport().gui_get_focus_owner()
	if focus_node is LineEdit or focus_node is TextEdit: return

	if event.is_action_pressed("ui_clan") or (event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_G):
		toggle()
		get_viewport().set_input_as_handled()
		return

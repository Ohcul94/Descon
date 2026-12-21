extends Control

# ==============================================================================
# PlayerTalentsUI.gd - Módulo Standalone del Árbol de Talentos (Atajo: 'T')
# ==============================================================================
# - Ventana flotante/arrastrable "ÁRBOL DE TALENTOS DE COMBATE"
# - Canvas interactivo con zoom, arrastre (pan), puntos asignables y reset
# - Sincronía autoritativa en tiempo real con TalentSystem y el servidor
# ==============================================================================

const TalentsTabScript = preload("res://scripts/ui/inventory/TalentsTab.gd")

var is_open: bool = false
var is_dragging: bool = false
var drag_offset: Vector2 = Vector2.ZERO

var window_panel: PanelContainer = null
var header_bar: Control = null
var talents_tab_instance: Control = null
var active_modales: Array = []

var ohcu: int:
	get:
		var p = get_tree().get_first_node_in_group("player")
		return int(p.ohculianos) if is_instance_valid(p) and "ohculianos" in p else 0


func _ready():
	add_to_group("talents_ui")
	add_to_group("player_talents_ui")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false

	_build_ui_structure()
	_connect_signals()
	var vp = get_viewport()
	if vp and not vp.size_changed.is_connected(_on_viewport_size_changed):
		vp.size_changed.connect(_on_viewport_size_changed)


func _on_viewport_size_changed():
	if is_open and is_instance_valid(window_panel):
		_reposition_window()


func _connect_signals():
	if NetworkManager:
		if NetworkManager.has_signal("config_updated"):
			if not NetworkManager.config_updated.is_connected(_on_server_config_updated):
				NetworkManager.config_updated.connect(_on_server_config_updated)
		if NetworkManager.has_signal("game_notification"):
			if not NetworkManager.game_notification.is_connected(_on_game_notification):
				NetworkManager.game_notification.connect(_on_game_notification)

	var ts = get_tree().get_first_node_in_group("talent_system")
	if is_instance_valid(ts) and ts.has_signal("talents_updated"):
		if not ts.talents_updated.is_connected(_on_talents_updated):
			ts.talents_updated.connect(_on_talents_updated)


func _on_server_config_updated(_cfg: Dictionary = {}):
	if is_open:
		update_ui()


func _on_talents_updated():
	if is_open:
		update_ui()


func _on_game_notification(data: Dictionary):
	var msg = str(data.get("msg", ""))
	var type = str(data.get("type", "info"))
	if is_open and type == "error":
		_show_result_modal("AVISO DE TALENTOS", msg)


# ==============================================================================
# CONSTRUCCIÓN DE LA ESTRUCTURA UI
# ==============================================================================
func _build_ui_structure():
	var blocker = Control.new()
	blocker.name = "ClickBlocker"
	blocker.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	blocker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(blocker)

	# Ventana flotante principal (adaptable al 85% de la pantalla)
	window_panel = PanelContainer.new()
	window_panel.name = "TalentsWindow"
	window_panel.mouse_filter = Control.MOUSE_FILTER_STOP

	window_panel.gui_input.connect(func(ev):
		if ev is InputEventMouseButton or ev is InputEventScreenTouch:
			get_viewport().set_input_as_handled()
	)

	var sb_win = StyleBoxFlat.new()
	sb_win.bg_color = Color(0.012, 0.022, 0.035, 0.96)
	sb_win.border_width_left = 2; sb_win.border_width_top = 2
	sb_win.border_width_right = 2; sb_win.border_width_bottom = 2
	sb_win.border_color = Color(0.0, 0.82, 0.96, 0.75)
	sb_win.set_corner_radius_all(8)
	sb_win.shadow_color = Color(0, 0, 0, 0.7)
	sb_win.shadow_size = 25
	window_panel.add_theme_stylebox_override("panel", sb_win)
	add_child(window_panel)

	_reposition_window()

	var margin = MarginContainer.new()
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_bottom", 8)
	margin.add_theme_constant_override("margin_left", 10)
	margin.add_theme_constant_override("margin_right", 10)
	window_panel.add_child(margin)

	var main_vbox = VBoxContainer.new()
	main_vbox.add_theme_constant_override("separation", 8)
	margin.add_child(main_vbox)

	# Cabecera arrastrable
	header_bar = PanelContainer.new()
	header_bar.custom_minimum_size = Vector2(0, 34)
	var sb_header = StyleBoxFlat.new()
	sb_header.bg_color = Color(0.02, 0.05, 0.08, 0.9)
	sb_header.border_width_bottom = 1
	sb_header.border_color = Color(0.0, 0.82, 0.96, 0.4)
	sb_header.corner_radius_top_left = 6
	sb_header.corner_radius_top_right = 6
	header_bar.add_theme_stylebox_override("panel", sb_header)
	header_bar.gui_input.connect(_on_header_gui_input)
	main_vbox.add_child(header_bar)

	var h_box = HBoxContainer.new()
	h_box.add_theme_constant_override("separation", 8)
	header_bar.add_child(h_box)

	var icon_title = Label.new()
	icon_title.text = " 🧬 "
	icon_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h_box.add_child(icon_title)

	var title_lbl = Label.new()
	title_lbl.text = "ÁRBOL DE TALENTOS Y ESPECIALIZACIÓN"
	title_lbl.add_theme_font_size_override("font_size", 12)
	title_lbl.add_theme_color_override("font_color", Color(0.0, 0.9, 1.0))
	title_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h_box.add_child(title_lbl)

	var spacer_h = Control.new()
	spacer_h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer_h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h_box.add_child(spacer_h)

	var btn_close = Button.new()
	btn_close.text = " ✕ "
	btn_close.custom_minimum_size = Vector2(28, 24)
	btn_close.add_theme_font_size_override("font_size", 11)
	btn_close.add_theme_color_override("font_color", Color(1.0, 0.35, 0.35))
	var sb_close = StyleBoxFlat.new()
	sb_close.bg_color = Color(0.18, 0.05, 0.07, 0.7)
	sb_close.set_corner_radius_all(4)
	btn_close.add_theme_stylebox_override("normal", sb_close)
	btn_close.pressed.connect(toggle)
	h_box.add_child(btn_close)

	# Instancia del lienzo de Talentos
	talents_tab_instance = Control.new()
	talents_tab_instance.name = "TalentsTabModule"
	talents_tab_instance.set_script(TalentsTabScript)
	talents_tab_instance.size_flags_vertical = Control.SIZE_EXPAND_FILL
	talents_tab_instance.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if talents_tab_instance.has_method("setup"):
		talents_tab_instance.setup(self)
	main_vbox.add_child(talents_tab_instance)


# Compatibilidad con métodos llamados desde TalentsTab.gd / ItemInfoHelper
func hide_item_info():
	pass

func _show_modal(title: String, message: String, on_confirm: Callable, extra_control: Control = null):
	_close_all_modales()

	# 1. Overlay a pantalla completa con atenuación y bloqueo de clics externos
	var overlay = PanelContainer.new()
	overlay.name = "TalentsConfirmModalOverlay"
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	var sb_dim = StyleBoxFlat.new()
	sb_dim.bg_color = Color(0.0, 0.0, 0.0, 0.72)
	overlay.add_theme_stylebox_override("panel", sb_dim)
	add_child(overlay)
	active_modales.append(overlay)

	# 2. CenterContainer para centrado geométrico perfecto (evita estiramiento vertical)
	var center = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(center)

	# 3. Contenedor Sci-Fi
	var m = PanelContainer.new()
	m.custom_minimum_size = Vector2(420, 180)
	m.mouse_filter = Control.MOUSE_FILTER_STOP
	var sb = StyleBoxFlat.new()
	sb.bg_color = Color(0.012, 0.022, 0.038, 0.98)
	sb.border_width_left = 2; sb.border_width_top = 2
	sb.border_width_right = 2; sb.border_width_bottom = 2
	sb.border_color = Color(0.0, 0.85, 1.0, 0.85)
	sb.set_corner_radius_all(8)
	sb.corner_detail = 12
	sb.anti_aliasing = true
	sb.shadow_color = Color(0, 0, 0, 0.8)
	sb.shadow_size = 22
	m.add_theme_stylebox_override("panel", sb)
	center.add_child(m)

	var margin = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 22)
	margin.add_theme_constant_override("margin_right", 22)
	margin.add_theme_constant_override("margin_top", 18)
	margin.add_theme_constant_override("margin_bottom", 18)
	m.add_child(margin)

	var v = VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 14)
	margin.add_child(v)

	var t = Label.new()
	t.text = "🧬  " + title.to_upper()
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_font_size_override("font_size", 13)
	t.add_theme_color_override("font_color", Color(0.0, 0.9, 1.0))
	v.add_child(t)

	var rtl = RichTextLabel.new()
	rtl.bbcode_enabled = true
	rtl.text = "[center]" + message + "[/center]"
	rtl.fit_content = true
	rtl.scroll_active = false
	rtl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rtl.custom_minimum_size = Vector2(340, 0)
	rtl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(rtl)

	if is_instance_valid(extra_control):
		v.add_child(extra_control)

	var hb = HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_theme_constant_override("separation", 18)
	v.add_child(hb)

	var btn_ok = Button.new()
	btn_ok.text = "CONFIRMAR"
	btn_ok.custom_minimum_size = Vector2(130, 34)
	btn_ok.add_theme_font_size_override("font_size", 10)
	var sb_ok = StyleBoxFlat.new()
	sb_ok.bg_color = Color(0.0, 0.55, 0.75, 0.35)
	sb_ok.border_width_left = 1; sb_ok.border_width_top = 1; sb_ok.border_width_right = 1; sb_ok.border_width_bottom = 1
	sb_ok.border_color = Color(0.0, 0.85, 1.0)
	sb_ok.set_corner_radius_all(5)
	btn_ok.add_theme_stylebox_override("normal", sb_ok)
	var sb_okh = StyleBoxFlat.new()
	sb_okh.bg_color = Color(0.0, 0.7, 0.95, 0.55)
	sb_okh.border_width_left = 1; sb_okh.border_width_top = 1; sb_okh.border_width_right = 1; sb_okh.border_width_bottom = 1
	sb_okh.border_color = Color(0.3, 0.95, 1.0)
	sb_okh.set_corner_radius_all(5)
	btn_ok.add_theme_stylebox_override("hover", sb_okh)
	btn_ok.add_theme_color_override("font_color", Color.WHITE)
	btn_ok.pressed.connect(func():
		active_modales.erase(overlay)
		overlay.queue_free()
		on_confirm.call()
	)
	hb.add_child(btn_ok)

	var btn_cancel = Button.new()
	btn_cancel.text = "CANCELAR"
	btn_cancel.custom_minimum_size = Vector2(130, 34)
	btn_cancel.add_theme_font_size_override("font_size", 10)
	var sb_c = StyleBoxFlat.new()
	sb_c.bg_color = Color(0.08, 0.12, 0.16, 0.7)
	sb_c.border_width_left = 1; sb_c.border_width_top = 1; sb_c.border_width_right = 1; sb_c.border_width_bottom = 1
	sb_c.border_color = Color(0.3, 0.45, 0.6, 0.5)
	sb_c.set_corner_radius_all(5)
	btn_cancel.add_theme_stylebox_override("normal", sb_c)
	var sb_ch = StyleBoxFlat.new()
	sb_ch.bg_color = Color(0.14, 0.18, 0.24, 0.85)
	sb_ch.border_width_left = 1; sb_ch.border_width_top = 1; sb_ch.border_width_right = 1; sb_ch.border_width_bottom = 1
	sb_ch.border_color = Color(0.5, 0.7, 0.9, 0.7)
	sb_ch.set_corner_radius_all(5)
	btn_cancel.add_theme_stylebox_override("hover", sb_ch)
	btn_cancel.add_theme_color_override("font_color", Color(0.8, 0.85, 0.9))
	btn_cancel.pressed.connect(func():
		active_modales.erase(overlay)
		overlay.queue_free()
	)
	hb.add_child(btn_cancel)


func _show_result_modal(title: String, message: String):
	_close_all_modales()

	var overlay = PanelContainer.new()
	overlay.name = "TalentsResultModalOverlay"
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	var sb_dim = StyleBoxFlat.new()
	sb_dim.bg_color = Color(0.0, 0.0, 0.0, 0.72)
	overlay.add_theme_stylebox_override("panel", sb_dim)
	add_child(overlay)
	active_modales.append(overlay)

	var center = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(center)

	var m = PanelContainer.new()
	m.custom_minimum_size = Vector2(380, 160)
	m.mouse_filter = Control.MOUSE_FILTER_STOP
	var sb = StyleBoxFlat.new()
	sb.bg_color = Color(0.012, 0.022, 0.038, 0.98)
	sb.border_width_left = 2; sb.border_width_top = 2
	sb.border_width_right = 2; sb.border_width_bottom = 2
	sb.border_color = Color(1.0, 0.45, 0.45, 0.85)
	sb.set_corner_radius_all(8)
	sb.corner_detail = 12
	sb.anti_aliasing = true
	sb.shadow_color = Color(0, 0, 0, 0.8)
	sb.shadow_size = 20
	m.add_theme_stylebox_override("panel", sb)
	center.add_child(m)

	var margin = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 20)
	margin.add_theme_constant_override("margin_right", 20)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_bottom", 16)
	m.add_child(margin)

	var v = VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 14)
	margin.add_child(v)

	var t = Label.new()
	t.text = "⚠️  " + title.to_upper()
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_font_size_override("font_size", 12)
	t.add_theme_color_override("font_color", Color(1.0, 0.45, 0.45))
	v.add_child(t)

	var rtl = RichTextLabel.new()
	rtl.bbcode_enabled = true
	rtl.text = "[center]" + message + "[/center]"
	rtl.fit_content = true
	rtl.scroll_active = false
	rtl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rtl.custom_minimum_size = Vector2(320, 0)
	rtl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(rtl)

	var btn_ok = Button.new()
	btn_ok.text = "ENTENDIDO"
	btn_ok.custom_minimum_size = Vector2(130, 34)
	btn_ok.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	btn_ok.add_theme_font_size_override("font_size", 10)
	var sb_ok = StyleBoxFlat.new()
	sb_ok.bg_color = Color(0.8, 0.25, 0.25, 0.35)
	sb_ok.border_width_left = 1; sb_ok.border_width_top = 1; sb_ok.border_width_right = 1; sb_ok.border_width_bottom = 1
	sb_ok.border_color = Color(1.0, 0.4, 0.4)
	sb_ok.set_corner_radius_all(5)
	btn_ok.add_theme_stylebox_override("normal", sb_ok)
	var sb_okh = StyleBoxFlat.new()
	sb_okh.bg_color = Color(0.9, 0.3, 0.3, 0.55)
	sb_okh.border_width_left = 1; sb_okh.border_width_top = 1; sb_okh.border_width_right = 1; sb_okh.border_width_bottom = 1
	sb_okh.border_color = Color(1.0, 0.6, 0.6)
	sb_okh.set_corner_radius_all(5)
	btn_ok.add_theme_stylebox_override("hover", sb_okh)
	btn_ok.add_theme_color_override("font_color", Color.WHITE)
	btn_ok.pressed.connect(func():
		active_modales.erase(overlay)
		overlay.queue_free()
	)
	v.add_child(btn_ok)


func update_ui():
	if not is_open: return
	if is_instance_valid(talents_tab_instance) and talents_tab_instance.has_method("update_ui"):
		talents_tab_instance.update_ui()


func toggle():
	is_open = !is_open
	visible = is_open

	if is_open:
		_reposition_window()
		_connect_signals()
		update_ui()
		if get_parent():
			get_parent().move_child(self, get_parent().get_child_count() - 1)
			z_index = 105
		_deferred_initial_refresh()
	else:
		_close_all_modales()
		z_index = 0


func _deferred_initial_refresh():
	await get_tree().process_frame
	if is_open:
		_reposition_window()
		if is_instance_valid(talents_tab_instance) and talents_tab_instance.has_method("update_ui"):
			talents_tab_instance.update_ui()


func _reposition_window():
	if not is_instance_valid(window_panel):
		return
	var vp_size = get_viewport_rect().size
	if vp_size.x <= 0 or vp_size.y <= 0:
		return
	var target_w = max(320.0, vp_size.x * 0.85)
	var target_h = max(240.0, vp_size.y * 0.85)
	window_panel.custom_minimum_size = Vector2(target_w, target_h)
	window_panel.size = Vector2(target_w, target_h)
	var pos_x = (vp_size.x - target_w) * 0.5
	var pos_y = (vp_size.y - target_h) * 0.5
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

	if event.is_action_pressed("ui_talents") or (event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_T):
		toggle()
		get_viewport().set_input_as_handled()
		return

	if not is_open: return

	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		if active_modales.size() > 0:
			var m = active_modales.pop_back()
			if is_instance_valid(m): m.queue_free()
			get_viewport().set_input_as_handled()
			return
		toggle()
		get_viewport().set_input_as_handled()

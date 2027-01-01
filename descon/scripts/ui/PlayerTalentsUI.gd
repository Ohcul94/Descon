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

	const _ForgedUI = preload("res://scripts/ui/ForgedUIStyle.gd")
	_ForgedUI.apply_forged_chrome(window_panel, true, false)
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
	preload("res://scripts/ui/ForgedUIStyle.gd").bind_forged_header_feedback(header_bar)
	header_bar.gui_input.connect(_on_header_gui_input)
	main_vbox.add_child(header_bar)

	var h_box = HBoxContainer.new()
	h_box.add_theme_constant_override("separation", 8)
	header_bar.add_child(h_box)

	h_box.add_child(preload("res://scripts/ui/ForgedUIStyle.gd").make_header_icon("Talents", 22.0))

	var title_lbl = Label.new()
	title_lbl.text = "ÁRBOL DE TALENTOS Y ESPECIALIZACIÓN"
	title_lbl.add_theme_font_size_override("font_size", 14)
	title_lbl.add_theme_color_override("font_color", preload("res://scripts/ui/ForgedUIStyle.gd").TEXT_TITLE)
	title_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h_box.add_child(title_lbl)

	var spacer_h = Control.new()
	spacer_h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer_h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h_box.add_child(spacer_h)

	var btn_close = preload("res://scripts/ui/ForgedUIStyle.gd").make_close_button(toggle, 26.0, "Cerrar (T / ESC)")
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
	preload("res://scripts/ui/ForgedUIStyle.gd").create_confirm_modal(self, title, message, on_confirm, extra_control, active_modales, Callable(), 135)


func _show_result_modal(title: String, message: String):
	_close_all_modales()
	preload("res://scripts/ui/ForgedUIStyle.gd").create_alert_modal(self, title, message, active_modales, Callable(), 136)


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
		UIWindowManager.register_open(self, func():
			if is_open: toggle()
		, _handle_sub_escape, window_panel)
		_deferred_initial_refresh()
	else:
		_close_all_modales()
		UIWindowManager.register_close(self)

	var hud = get_tree().get_first_node_in_group("hud")
	if is_instance_valid(hud) and hud.has_method("_update_icon_state"):
		hud._update_icon_state("Talents", is_open)


func _handle_sub_escape() -> bool:
	if active_modales.size() > 0:
		var m = active_modales.pop_back()
		if is_instance_valid(m): m.queue_free()
		return true
	if is_instance_valid(talents_tab_instance) and "summary_panel" in talents_tab_instance:
		var sp = talents_tab_instance.summary_panel
		if is_instance_valid(sp) and sp.visible and talents_tab_instance.has_method("_set_summary_panel_visible"):
			talents_tab_instance._set_summary_panel_visible(false)
			return true
	return false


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

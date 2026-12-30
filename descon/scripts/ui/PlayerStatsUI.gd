extends Control

# ==============================================================================
# PlayerStatsUI.gd - Ventana de Estadísticas del Piloto (Atajo: 'C')
# ==============================================================================
# - Estética "Aether & Gold" coherente con iconos de Talentos y Habilidades
# - Ventana flotante arrastrable y redimensionable (mouse/touch)
# - Escala de texto controlada globalmente desde SettingsManager
# - Persistencia automática de posición y tamaño en user://ui_windows.cfg
# ==============================================================================

const EstadisticasTabScript = preload("res://scripts/ui/inventory/EstadisticasTab.gd")
const ForgedUIStyle = preload("res://scripts/ui/ForgedUIStyle.gd")
const ForgedWindowFrame = preload("res://scripts/ui/ForgedWindowFrame.gd")

const WINDOW_CFG_PATH := "user://ui_windows.cfg"
const CFG_SECTION := "player_stats"

const DEFAULT_SIZE := Vector2(490.0, 620.0)
const MIN_SIZE := Vector2(360.0, 420.0)

var is_open: bool = false
var is_dragging: bool = false
var is_resizing: bool = false
var drag_offset: Vector2 = Vector2.ZERO
var _resize_start_mouse: Vector2 = Vector2.ZERO
var _resize_start_size: Vector2 = Vector2.ZERO

var _saved_pos: Vector2 = Vector2(-1.0, -1.0)
var _saved_size: Vector2 = DEFAULT_SIZE
var _has_custom_layout: bool = false
var _last_header_click_msec: int = 0

var window_panel: Control = null
var _bg_rect: ColorRect = null
var _frame_overlay: Control = null
var header_bar: Control = null
var stats_tab_instance: Control = null
var _title_lbl: Label = null
var _resize_grip: Control = null
var _open_tween: Tween = null


func _ready() -> void:
	add_to_group("stats_ui")
	add_to_group("player_stats_ui")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false

	_load_window_prefs()
	_build_ui_structure()

	var vp := get_viewport()
	if vp and not vp.size_changed.is_connected(_on_viewport_resized):
		vp.size_changed.connect(_on_viewport_resized)


func _build_ui_structure() -> void:
	var blocker := Control.new()
	blocker.name = "ClickBlocker"
	blocker.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	blocker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(blocker)

	# Contenedor principal de la ventana flotante
	window_panel = Control.new()
	window_panel.name = "StatsWindow"
	window_panel.theme = ForgedUIStyle.get_theme()
	window_panel.clip_contents = false
	window_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	window_panel.gui_input.connect(func(ev):
		if ev is InputEventMouseButton or ev is InputEventScreenTouch:
			get_viewport().set_input_as_handled()
	)
	add_child(window_panel)

	# Capa 1: Fondo metálico-técnico con shader AAA (obsidiana + micro-circuitos)
	_bg_rect = ColorRect.new()
	_bg_rect.name = "ForgedSurface"
	_bg_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bg_rect.color = Color(1.0, 1.0, 1.0, 1.0)
	_bg_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat = ForgedUIStyle.make_panel_shader_material()
	if mat != null:
		_bg_rect.material = mat
	else:
		_bg_rect.color = ForgedUIStyle.BG_PLATE
	window_panel.add_child(_bg_rect)

	# Capa 2: Contenido interior con márgenes limpios
	var margin := MarginContainer.new()
	margin.name = "ContentMargin"
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 12)
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.mouse_filter = Control.MOUSE_FILTER_PASS
	window_panel.add_child(margin)

	var main_vbox := VBoxContainer.new()
	main_vbox.name = "MainVBox"
	main_vbox.add_theme_constant_override("separation", 8)
	main_vbox.mouse_filter = Control.MOUSE_FILTER_PASS
	margin.add_child(main_vbox)

	# --- CABECERA LIMPIA (Solo nombre del jugador + botón cerrar) ---
	header_bar = PanelContainer.new()
	header_bar.name = "HeaderBar"
	header_bar.custom_minimum_size = Vector2(0, 34)
	header_bar.mouse_default_cursor_shape = Control.CURSOR_ARROW
	var sb_header := ForgedUIStyle.make_header_stylebox()
	header_bar.add_theme_stylebox_override("panel", sb_header)
	header_bar.mouse_entered.connect(func():
		if not is_dragging:
			var sb_h := ForgedUIStyle.make_header_stylebox()
			sb_h.bg_color = Color(0.085, 0.075, 0.062, 0.99)
			sb_h.border_color = Color(ForgedUIStyle.GOLD_BRIGHT.r, ForgedUIStyle.GOLD_BRIGHT.g, ForgedUIStyle.GOLD_BRIGHT.b, 0.72)
			header_bar.add_theme_stylebox_override("panel", sb_h)
	)
	header_bar.mouse_exited.connect(func():
		if not is_dragging:
			header_bar.add_theme_stylebox_override("panel", ForgedUIStyle.make_header_stylebox())
	)
	header_bar.gui_input.connect(_on_header_gui_input)
	main_vbox.add_child(header_bar)

	var h_box := HBoxContainer.new()
	h_box.add_theme_constant_override("separation", 8)
	h_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header_bar.add_child(h_box)

	_title_lbl = Label.new()
	_title_lbl.text = "PILOTO"
	_title_lbl.theme_type_variation = &"ForgedTitle"
	_title_lbl.add_theme_font_size_override("font_size", 13)
	_title_lbl.add_theme_color_override("font_color", ForgedUIStyle.TEXT_TITLE)
	_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_title_lbl.clip_text = true
	_title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h_box.add_child(_title_lbl)

	var btn_close = ForgedUIStyle.make_close_button(toggle, 26.0, "Cerrar (C / ESC)")
	h_box.add_child(btn_close)

	# --- MÓDULO DE CONTENIDO DE ESTADÍSTICAS ---
	stats_tab_instance = Control.new()
	stats_tab_instance.name = "EstadisticasTabModule"
	stats_tab_instance.set_script(EstadisticasTabScript)
	stats_tab_instance.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stats_tab_instance.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if stats_tab_instance.has_method("setup"):
		stats_tab_instance.setup(self)
	main_vbox.add_child(stats_tab_instance)

	# Capa 3: Marco metálico forjado superpuesto (biseles dorados, esquinas, cresta)
	_frame_overlay = ForgedWindowFrame.new()
	_frame_overlay.name = "ForgedFrameOverlay"
	_frame_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_frame_overlay.show_resize_hint = not _is_mobile_layout()
	window_panel.add_child(_frame_overlay)

	# Capa 4: Asa interactiva de redimensionamiento en esquina inferior derecha
	_resize_grip = Control.new()
	_resize_grip.name = "ResizeGrip"
	_resize_grip.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_resize_grip.offset_left = -22.0
	_resize_grip.offset_top = -22.0
	_resize_grip.offset_right = 0.0
	_resize_grip.offset_bottom = 0.0
	_resize_grip.mouse_filter = Control.MOUSE_FILTER_STOP
	_resize_grip.mouse_default_cursor_shape = Control.CURSOR_FDIAGSIZE
	_resize_grip.tooltip_text = "Arrastra para cambiar el tamaño"
	_resize_grip.gui_input.connect(_on_resize_grip_input)
	window_panel.add_child(_resize_grip)

	_apply_window_geometry()


func _make_header_btn(text_str: String, tip: String, danger: bool, min_sz: Vector2) -> Button:
	var btn := Button.new()
	btn.text = text_str
	btn.tooltip_text = tip
	btn.custom_minimum_size = min_sz
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_font_size_override("font_size", 10)
	var col: Color = ForgedUIStyle.DANGER_TEXT if danger else ForgedUIStyle.TEXT_TITLE
	btn.add_theme_color_override("font_color", col)
	btn.add_theme_color_override("font_hover_color", Color.WHITE if danger else ForgedUIStyle.GOLD_BRIGHT)
	btn.add_theme_color_override("font_pressed_color", Color.WHITE)
	btn.add_theme_stylebox_override("normal", ForgedUIStyle.make_icon_button_style(danger, false, false))
	btn.add_theme_stylebox_override("hover", ForgedUIStyle.make_icon_button_style(danger, true, false))
	btn.add_theme_stylebox_override("pressed", ForgedUIStyle.make_icon_button_style(danger, true, true))
	return btn


func _is_mobile_layout() -> bool:
	var sm = get_node_or_null("/root/SettingsManager")
	if sm and sm.get("mobile_mode"):
		return true
	return get_viewport_rect().size.x < 560.0


func update_ui() -> void:
	if not is_open:
		return
	if is_instance_valid(_title_lbl):
		var p = get_tree().get_first_node_in_group("player")
		if is_instance_valid(p):
			var clan_txt := ("[" + str(p.clan_tag) + "] ") if str(p.get("clan_tag")) != "" else ""
			_title_lbl.text = "%s%s" % [clan_txt, str(p.username)]
		else:
			_title_lbl.text = ""
	if is_instance_valid(stats_tab_instance) and stats_tab_instance.has_method("update_ui"):
		stats_tab_instance.update_ui()


func toggle() -> void:
	is_open = !is_open
	visible = is_open

	if is_open:
		_apply_window_geometry()
		update_ui()
		if get_parent():
			get_parent().move_child(self, get_parent().get_child_count() - 1)
			z_index = 105
		_play_open_animation()
	else:
		is_dragging = false
		is_resizing = false
		z_index = 0


func _play_open_animation() -> void:
	if not is_instance_valid(window_panel):
		return
	if _open_tween != null and _open_tween.is_valid():
		_open_tween.kill()
	window_panel.modulate.a = 0.0
	_open_tween = create_tween()
	_open_tween.set_ease(Tween.EASE_OUT)
	_open_tween.set_trans(Tween.TRANS_CUBIC)
	_open_tween.tween_property(window_panel, "modulate:a", 1.0, 0.14)


func _on_viewport_resized() -> void:
	if is_instance_valid(window_panel):
		_apply_window_geometry()


func _reset_window_layout() -> void:
	_saved_size = DEFAULT_SIZE
	_saved_pos = Vector2(-1.0, -1.0)
	_has_custom_layout = false
	_apply_window_geometry()
	_save_window_prefs()


func _apply_window_geometry() -> void:
	if not is_instance_valid(window_panel):
		return
	var vp_size := get_viewport_rect().size
	if vp_size.x <= 10.0 or vp_size.y <= 10.0:
		return

	var mobile := _is_mobile_layout()
	if is_instance_valid(_resize_grip):
		_resize_grip.visible = not mobile
	if is_instance_valid(_frame_overlay):
		_frame_overlay.show_resize_hint = not mobile

	window_panel.scale = Vector2.ONE

	var max_w := maxf(320.0, vp_size.x - 16.0)
	var max_h := maxf(360.0, vp_size.y - 16.0)

	var desired_w: float
	var desired_h: float
	if mobile:
		desired_w = minf(max_w, vp_size.x * 0.96)
		desired_h = minf(max_h, vp_size.y * 0.90)
	else:
		var base_sz := _saved_size if _has_custom_layout else DEFAULT_SIZE
		desired_w = clampf(base_sz.x, minf(MIN_SIZE.x, max_w), max_w)
		desired_h = clampf(base_sz.y, minf(MIN_SIZE.y, max_h), max_h)

	window_panel.custom_minimum_size = Vector2(minf(MIN_SIZE.x, desired_w), minf(MIN_SIZE.y, desired_h))
	window_panel.size = Vector2(desired_w, desired_h)

	var target_pos: Vector2
	if not mobile and _has_custom_layout and _saved_pos.x >= 0.0 and _saved_pos.y >= 0.0:
		target_pos = _saved_pos
	else:
		target_pos = Vector2(
			maxf(8.0, (vp_size.x - desired_w) * 0.5),
			maxf(8.0, (vp_size.y - desired_h) * 0.5)
		)

	target_pos.x = clampf(target_pos.x, 4.0, maxf(4.0, vp_size.x - desired_w - 4.0))
	target_pos.y = clampf(target_pos.y, 4.0, maxf(4.0, vp_size.y - desired_h - 4.0))
	window_panel.position = target_pos

	if is_instance_valid(stats_tab_instance) and stats_tab_instance.has_method("on_container_width_changed"):
		stats_tab_instance.on_container_width_changed(desired_w)


func _reposition_window() -> void:
	_apply_window_geometry()


func _on_header_gui_input(event: InputEvent) -> void:
	var handled := false
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			var now := Time.get_ticks_msec()
			if now - _last_header_click_msec < 320:
				_last_header_click_msec = 0
				_reset_window_layout()
				get_viewport().set_input_as_handled()
				return
			_last_header_click_msec = now
			is_dragging = true
			header_bar.mouse_default_cursor_shape = Control.CURSOR_DRAG
			drag_offset = window_panel.global_position - event.global_position
		else:
			if is_dragging:
				is_dragging = false
				header_bar.mouse_default_cursor_shape = Control.CURSOR_ARROW
				_saved_pos = window_panel.position
				_has_custom_layout = true
				_save_window_prefs()
		handled = true
	elif event is InputEventScreenTouch:
		if event.pressed:
			is_dragging = true
			drag_offset = window_panel.global_position - event.position
		else:
			if is_dragging:
				is_dragging = false
				_saved_pos = window_panel.position
				_has_custom_layout = true
				_save_window_prefs()
		handled = true
	elif (event is InputEventMouseMotion or event is InputEventScreenDrag) and is_dragging:
		var event_pos: Vector2 = event.global_position if "global_position" in event else event.position
		var new_pos := event_pos + drag_offset
		var vp_size := get_viewport_rect().size
		new_pos.x = clampf(new_pos.x, 4.0, maxf(4.0, vp_size.x - window_panel.size.x - 4.0))
		new_pos.y = clampf(new_pos.y, 4.0, maxf(4.0, vp_size.y - window_panel.size.y - 4.0))
		window_panel.global_position = new_pos
		handled = true

	if handled:
		get_viewport().set_input_as_handled()


func _on_resize_grip_input(event: InputEvent) -> void:
	var handled := false
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			is_resizing = true
			_resize_start_mouse = event.global_position
			_resize_start_size = window_panel.size
		else:
			if is_resizing:
				is_resizing = false
				_saved_size = window_panel.size
				_saved_pos = window_panel.position
				_has_custom_layout = true
				_save_window_prefs()
		handled = true
	elif event is InputEventScreenTouch:
		if event.pressed:
			is_resizing = true
			_resize_start_mouse = event.position
			_resize_start_size = window_panel.size
		else:
			if is_resizing:
				is_resizing = false
				_saved_size = window_panel.size
				_saved_pos = window_panel.position
				_has_custom_layout = true
				_save_window_prefs()
		handled = true
	elif (event is InputEventMouseMotion or event is InputEventScreenDrag) and is_resizing:
		var cur_pos: Vector2 = event.global_position if "global_position" in event else event.position
		var delta := cur_pos - _resize_start_mouse
		var vp_size := get_viewport_rect().size
		var max_w := maxf(MIN_SIZE.x, vp_size.x - window_panel.position.x - 8.0)
		var max_h := maxf(MIN_SIZE.y, vp_size.y - window_panel.position.y - 8.0)
		var new_w := clampf(_resize_start_size.x + delta.x, MIN_SIZE.x, max_w)
		var new_h := clampf(_resize_start_size.y + delta.y, MIN_SIZE.y, max_h)
		window_panel.size = Vector2(new_w, new_h)
		if is_instance_valid(stats_tab_instance) and stats_tab_instance.has_method("on_container_width_changed"):
			stats_tab_instance.on_container_width_changed(new_w)
		handled = true

	if handled:
		get_viewport().set_input_as_handled()


func _load_window_prefs() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(WINDOW_CFG_PATH) != OK:
		return
	if not cfg.has_section(CFG_SECTION):
		return
	_has_custom_layout = bool(cfg.get_value(CFG_SECTION, "custom", false))
	var w := float(cfg.get_value(CFG_SECTION, "width", DEFAULT_SIZE.x))
	var h := float(cfg.get_value(CFG_SECTION, "height", DEFAULT_SIZE.y))
	_saved_size = Vector2(maxf(MIN_SIZE.x, w), maxf(MIN_SIZE.y, h))
	var px := float(cfg.get_value(CFG_SECTION, "pos_x", -1.0))
	var py := float(cfg.get_value(CFG_SECTION, "pos_y", -1.0))
	_saved_pos = Vector2(px, py)


func _save_window_prefs() -> void:
	var cfg := ConfigFile.new()
	cfg.load(WINDOW_CFG_PATH)
	cfg.set_value(CFG_SECTION, "custom", _has_custom_layout)
	cfg.set_value(CFG_SECTION, "width", _saved_size.x)
	cfg.set_value(CFG_SECTION, "height", _saved_size.y)
	cfg.set_value(CFG_SECTION, "pos_x", _saved_pos.x)
	cfg.set_value(CFG_SECTION, "pos_y", _saved_pos.y)
	cfg.save(WINDOW_CFG_PATH)


func _input(event: InputEvent) -> void:
	var focus_node := get_viewport().gui_get_focus_owner()
	if focus_node is LineEdit or focus_node is TextEdit:
		return

	if event.is_action_pressed("ui_stats") or (event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_C):
		toggle()
		get_viewport().set_input_as_handled()
		return

	if not is_open:
		return

	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		toggle()
		get_viewport().set_input_as_handled()

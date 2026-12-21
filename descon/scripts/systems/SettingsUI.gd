extends Control

# SettingsUI.gd (v1.1 - 7 Slots Unificados) 

signal closed

var _is_binding: bool = false
var _binding_action: String = ""
var _binding_label: Button = null
var _mobcam_row: Control = null
var _mobcam_sens_slider: HSlider = null
var _mobcam_sens_lbl: Label = null
var _action_labels: Dictionary = {} # Nombres legibles de cada acción (para el modal de conflicto)
var _pending_conflict_action: String = "" # Acción pendiente de confirmar en el modal
var _pending_conflict_event: InputEvent = null
var _conflict_modal: Node = null

func _ready():
	add_to_group("inventory_ui") # v2.6: Unir al grupo de bloqueo global de UI
	add_to_group("settings_ui")  # Para escalado dinámico de fuentes
	_setup_ui()
	visible = false

func _setup_ui():
	for child in get_children():
		remove_child(child)
		child.queue_free()
	
	# v2.3: Capa de bloqueo total (Click-through prevention)
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	
	# Fondo Oscurecedor (Bloquea clicks al minimapa/chat)
	var bg = ColorRect.new()
	bg.name = "Dimmer"
	bg.color = Color(0, 0, 0, 0.6)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(bg)

	# Panel Central (El menú real)
	var main_panel = PanelContainer.new()
	main_panel.name = "MainPanel"
	add_child(main_panel)
	
	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.05, 0.1, 0.95)
	style.border_width_left = 2; style.border_width_top = 2
	style.border_width_right = 2; style.border_width_bottom = 2
	style.border_color = Color.CYAN
	style.set_corner_radius_all(8)
	main_panel.add_theme_stylebox_override("panel", style)
	
	_update_size()
	if not get_viewport().size_changed.is_connected(_update_size):
		get_viewport().size_changed.connect(_update_size)
	
	var margin = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 20)
	margin.add_theme_constant_override("margin_right", 20)
	margin.add_theme_constant_override("margin_top", 20)
	margin.add_theme_constant_override("margin_bottom", 20)
	main_panel.add_child(margin)
	
	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 15)
	margin.add_child(vbox)
	
	# Contenedor de Cabecera (Titulo + [X])
	var header = HBoxContainer.new()
	vbox.add_child(header)
	
	# Titulo
	var title = Label.new()
	title.text = "CONFIGURACIÓN DE JUEGO"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 18)
	header.add_child(title)
	
	# Botón de Cerrar [X] - Agrandado para celulares
	var x_btn = Button.new()
	x_btn.text = " X "
	x_btn.custom_minimum_size = Vector2(50, 50)
	x_btn.add_theme_font_size_override("font_size", 16)
	x_btn.pressed.connect(func(): close())
	header.add_child(x_btn)
	
	vbox.add_child(HSeparator.new())
	
	# --- CONTENEDOR DE TABS (v2.0) ---
	var tabs = TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(tabs)
	
	# ========================== TAB 1: JUEGO ==========================
	var scroll_game = ScrollContainer.new()
	scroll_game.name = "JUEGO"
	scroll_game.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tabs.add_child(scroll_game)
	
	var margin_game = MarginContainer.new()
	margin_game.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin_game.add_theme_constant_override("margin_left", 20)
	margin_game.add_theme_constant_override("margin_right", 20)
	margin_game.add_theme_constant_override("margin_top", 20)
	scroll_game.add_child(margin_game)
	
	var game_vbox = VBoxContainer.new()
	game_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	game_vbox.add_theme_constant_override("separation", 10)
	margin_game.add_child(game_vbox)
	
	# --- SELECTOR DE PLATAFORMA ---
	var plat_label = Label.new()
	plat_label.text = "🎮 SELECCIONAR PLATAFORMA DE CONTROL:"
	plat_label.add_theme_font_size_override("font_size", 14)
	plat_label.add_theme_color_override("font_color", Color.YELLOW)
	game_vbox.add_child(plat_label)
	
	var plat_option = OptionButton.new()
	plat_option.add_item("MODO PC (Mouse & Teclado)", 0)
	plat_option.add_item("MODO CELULAR (Joystick & MOBA)", 1)
	plat_option.selected = 1 if SettingsManager.mobile_mode else 0
	game_vbox.add_child(plat_option)
	
	game_vbox.add_child(HSeparator.new())

	# --- CONTENEDORES DE CONFIGURACIÓN ---
	var pc_config = VBoxContainer.new()
	pc_config.visible = not SettingsManager.mobile_mode
	game_vbox.add_child(pc_config)
	
	var mob_config_root = VBoxContainer.new()
	mob_config_root.visible = SettingsManager.mobile_mode
	game_vbox.add_child(mob_config_root)

	# --- DETALLE PC ---
	var pc_header = Label.new()
	pc_header.text = "🖥️ AJUSTES MODO PC"
	pc_header.add_theme_color_override("font_color", Color.CYAN)
	pc_config.add_child(pc_header)
	
	var pc_desc = Label.new()
	pc_desc.text = "Control clásico. El disparo va hacia el cursor del mouse."
	pc_desc.add_theme_font_size_override("font_size", 10)
	pc_desc.add_theme_color_override("font_color", Color(0.7, 0.7, 0.7, 1))
	pc_config.add_child(pc_desc)
	
	var player = get_tree().get_first_node_in_group("player")
	var cast_hbox = HBoxContainer.new()
	cast_hbox.add_theme_constant_override("separation", 20)
	pc_config.add_child(cast_hbox)
	
	var cast_vbox = VBoxContainer.new()
	cast_hbox.add_child(cast_vbox)
	
	var cast_label = Label.new()
	cast_label.text = "MODO DE LANZAMIENTO (PC):"
	cast_vbox.add_child(cast_label)
	
	var cast_option = OptionButton.new()
	cast_option.add_item("Quick Cast (Instantáneo)", 0)
	cast_option.add_item("On Release (Al soltar)", 1)
	cast_option.add_item("Normal Cast (Aim & Click)", 2)
	
	if player and player.get("_skill_controller"):
		cast_option.selected = player._skill_controller.config.cast_mode
	elif get_node_or_null("/root/SettingsManager"):
		cast_option.selected = SettingsManager.cast_mode_cache
	
	cast_option.item_selected.connect(_on_cast_mode_changed)
	cast_vbox.add_child(cast_option)

	# --- DETALLE MÓVIL ---
	var mob_header = Label.new()
	mob_header.text = "📱 AJUSTES MODO CELULAR"
	mob_header.add_theme_color_override("font_color", Color(1.0, 0.7, 0.3))
	mob_config_root.add_child(mob_header)

	var sens_vbox = VBoxContainer.new()
	mob_config_root.add_child(sens_vbox)
	
	var sens_header = HBoxContainer.new()
	sens_vbox.add_child(sens_header)
	
	var sens_lbl = Label.new()
	sens_lbl.text = "SENSIBILIDAD DE APUNTADO (DRAG):"
	sens_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sens_header.add_child(sens_lbl)
	
	var sens_val_lbl = Label.new()
	sens_val_lbl.text = "%.2fx (%d%%)" % [SettingsManager.mobile_aim_sensitivity, int(round(SettingsManager.mobile_aim_sensitivity * 100.0))]
	sens_val_lbl.add_theme_color_override("font_color", Color(0.2, 1.0, 0.6))
	sens_header.add_child(sens_val_lbl)
	
	var sens_slider = HSlider.new()
	sens_slider.min_value = 0.2; sens_slider.max_value = 3.0; sens_slider.step = 0.05
	sens_slider.value = SettingsManager.mobile_aim_sensitivity
	sens_slider.value_changed.connect(func(val):
		SettingsManager.mobile_aim_sensitivity = val
		sens_val_lbl.text = "%.2fx (%d%%)" % [val, int(round(val * 100.0))]
		SettingsManager.save_settings()
	)
	sens_vbox.add_child(sens_slider)
	
	var sens_hint = Label.new()
	sens_hint.text = "Ajusta qué tan lejos llega la mira al arrastrar el dedo en las habilidades."
	sens_hint.add_theme_font_size_override("font_size", 10)
	sens_hint.add_theme_color_override("font_color", Color(0.6, 0.8, 0.6, 1))
	sens_vbox.add_child(sens_hint)
	
	mob_config_root.add_child(HSeparator.new())

	var mob_cam_vbox = VBoxContainer.new()
	mob_config_root.add_child(mob_cam_vbox)
	
	var mob_cam_header = HBoxContainer.new()
	mob_cam_vbox.add_child(mob_cam_header)
	
	var mob_cam_lbl = Label.new()
	mob_cam_lbl.text = "SENSIBILIDAD DE CÁMARA (TOUCH / JOYSTICK):"
	mob_cam_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mob_cam_header.add_child(mob_cam_lbl)
	
	var mob_cam_val_lbl = Label.new()
	mob_cam_val_lbl.text = "%.2fx (%d%%)" % [SettingsManager.mobile_camera_sensitivity, int(round(SettingsManager.mobile_camera_sensitivity * 100.0))]
	mob_cam_val_lbl.add_theme_color_override("font_color", Color(0.2, 1.0, 0.6))
	mob_cam_header.add_child(mob_cam_val_lbl)
	
	var mob_cam_slider = HSlider.new()
	mob_cam_slider.min_value = 0.2; mob_cam_slider.max_value = 3.0; mob_cam_slider.step = 0.05
	mob_cam_slider.value = SettingsManager.mobile_camera_sensitivity
	mob_cam_slider.value_changed.connect(func(val):
		SettingsManager.mobile_camera_sensitivity = val
		mob_cam_val_lbl.text = "%.2fx (%d%%)" % [val, int(round(val * 100.0))]
		SettingsManager.save_settings()
	)
	mob_cam_vbox.add_child(mob_cam_slider)
	
	var mob_cam_hint = Label.new()
	mob_cam_hint.text = "Velocidad de giro de la cámara al deslizar el panel táctil o joystick en celular."
	mob_cam_hint.add_theme_font_size_override("font_size", 10)
	mob_cam_hint.add_theme_color_override("font_color", Color(0.6, 0.8, 0.6, 1))
	mob_cam_vbox.add_child(mob_cam_hint)
	
	mob_config_root.add_child(HSeparator.new())
	
	var inv_check = CheckButton.new()
	inv_check.text = "INVERTIR EJE Y (APUNTADO)"
	inv_check.button_pressed = SettingsManager.mobile_invert_y
	inv_check.toggled.connect(func(v):
		SettingsManager.mobile_invert_y = v
		SettingsManager.save_settings()
	)
	mob_config_root.add_child(inv_check)

	# CONECTAR SELECTOR
	plat_option.item_selected.connect(func(idx):
		var is_mob = (idx == 1)
		SettingsManager.mobile_mode = is_mob
		SettingsManager.save_settings()
		
		pc_config.visible = not is_mob
		mob_config_root.visible = is_mob
		
		var hud = get_tree().get_first_node_in_group("hud")
		if hud:
			if hud.has_method("sync_platform_mode"):
				hud.sync_platform_mode()
			elif hud.has_method("_update_joystick_visibility"):
				hud._update_joystick_visibility()
		
		var map_node = get_tree().get_first_node_in_group("map")
		if map_node and map_node.has_method("_on_mobile_camera_edit_toggled"):
			if not is_mob:
				map_node._on_mobile_camera_edit_toggled(0)
			else:
				map_node._on_mobile_camera_edit_toggled(SettingsManager.mobile_camera_edit_enabled)
		
		# Actualizar visibilidad de controles de cámara móvil en pestaña GRÁFICOS
		if _mobcam_row: _mobcam_row.visible = is_mob
		if _mobcam_sens_slider: _mobcam_sens_slider.visible = is_mob
		if _mobcam_sens_lbl: _mobcam_sens_lbl.visible = is_mob
	)
	
	# ========================== TAB 2: TECLAS ==========================
	var scroll_keys = ScrollContainer.new()
	scroll_keys.name = "TECLAS"
	scroll_keys.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tabs.add_child(scroll_keys)
	
	var margin_keys = MarginContainer.new()
	margin_keys.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin_keys.add_theme_constant_override("margin_left", 20)
	margin_keys.add_theme_constant_override("margin_right", 20)
	margin_keys.add_theme_constant_override("margin_top", 20)
	scroll_keys.add_child(margin_keys)
	
	var keys_vbox = VBoxContainer.new()
	keys_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	keys_vbox.add_theme_constant_override("separation", 10)
	margin_keys.add_child(keys_vbox)
	
	var keys_label = Label.new()
	keys_label.text = "ASIGNACIÓN DE TECLAS:"
	keys_vbox.add_child(keys_label)
	
	var slots = {
		"basic_attack": "ATAQUE BÁSICO",
		"slot_1": "SLOT 1 (MUNICIÓN 1)", "slot_2": "SLOT 2 (MUNICIÓN 2)", "slot_3": "SLOT 3 (DEFINITIVA)",
		"slot_4": "SLOT 4 (HABILIDAD 1)", "slot_5": "SLOT 5 (HABILIDAD 2)", 
		"slot_6": "SLOT 6 (HABILIDAD 3)", "slot_7": "SLOT 7 (HABILIDAD 4)",
		"auto_target_self": "AUTO-LANZAR HABILIDADES",
		"stay_still": "QUEDARSE QUIETO (DETENER NAVEGACIÓN)",
		"ui_menu": "MENÚ DE SISTEMA (ESC)", "ui_inventory": "INVENTARIO (V)", "ui_logistics": "MENÚ DE LOGÍSTICA / FLOTA (F1)", "ui_battlepass": "PASE DE BATALLA (F4)",
		"ui_talents": "ÁRBOL DE TALENTOS (T)", "ui_combos": "COMBOS Y SINERGIAS (K)", "ui_clan": "CLAN / FLOTA (G)", "ui_quests": "DIARIO DE MISIONES (L)",
		"ui_events": "MENÚ DE EVENTOS (F2)",
		"ui_housing": "MENÚ DE HOUSING (F3)",
		"ui_map": "MAPA GRANDE (TAB)", "ui_galaxy_map": "MAPA GALÁCTICO (M)", "ui_party": "EQUIPO (P)", "ui_pvp_toggle": "MODO COMBATE (Z)", "ui_stats": "ESTADÍSTICAS (C)",
		"portal_jump": "INGRESAR AL PORTAL",
		"toggle_free_camera": "MODO CÁMARA LIBRE 3D",
		"loot_claim": "ABRIR BOTÍN / RECOLECTAR (ESPACIO)",
		"ui_inspect": "INSPECCIONAR OBJETIVO (Y)",
		"chat_toggle": "ABRIR / CERRAR CHAT"
	}
	_action_labels = slots.duplicate()
	
	for action in slots:
		var row = HBoxContainer.new()
		var name_lbl = Label.new()
		name_lbl.text = slots[action]
		name_lbl.custom_minimum_size.x = 160
		row.add_child(name_lbl)
		
		var btn = Button.new()
		btn.text = _get_action_key_text(action)
		btn.custom_minimum_size.x = 120
		btn.pressed.connect(_on_bind_pressed.bind(action, btn))
		row.add_child(btn)
		keys_vbox.add_child(row)
	

	# --- AJUSTES DE CONTROL PC ---
	var sens_pc_label = Label.new()
	sens_pc_label.text = "AJUSTES DE PRECISIÓN (PC):"
	sens_pc_label.add_theme_color_override("font_color", Color.CYAN)
	pc_config.add_child(sens_pc_label)
	
	var click_lbl = Label.new()
	click_lbl.text = "SENSIBILIDAD DE CLICK (MOVIMIENTO):"
	pc_config.add_child(click_lbl)
	var click_slider = HSlider.new()
	click_slider.min_value = 0.5; click_slider.max_value = 2.0; click_slider.step = 0.1
	if get_node_or_null("/root/SettingsManager"): click_slider.value = SettingsManager.click_sensitivity
	click_slider.value_changed.connect(func(val): SettingsManager.click_sensitivity = val; SettingsManager.save_settings())
	pc_config.add_child(click_slider)
	
	# --- ASIGNACIÓN DE CLICKS (PC) ---
	pc_config.add_child(HSeparator.new())
	
	var clicks_lbl = Label.new()
	clicks_lbl.text = "ASIGNACIÓN DE CLICKS (Navegación / Cámara):"
	pc_config.add_child(clicks_lbl)
	
	var clicks_option = OptionButton.new()
	clicks_option.add_item("Click Derecho navega / Click Izquierdo mueve cámara", 0)
	clicks_option.add_item("Click Izquierdo navega / Click Derecho mueve cámara", 1)
	
	if get_node_or_null("/root/SettingsManager"):
		if SettingsManager.control_move_btn == "LMB":
			clicks_option.selected = 1
		else:
			clicks_option.selected = 0
			
	clicks_option.item_selected.connect(func(idx):
		if get_node_or_null("/root/SettingsManager"):
			if idx == 0:
				SettingsManager.control_move_btn = "RMB"
				SettingsManager.control_cam_rotate_btn = "LMB"
			else:
				SettingsManager.control_move_btn = "LMB"
				SettingsManager.control_cam_rotate_btn = "RMB"
			SettingsManager.save_settings()
	)
	pc_config.add_child(clicks_option)
	
	# --- BOTÓN DE TARGET ---
	var target_btn_lbl = Label.new()
	target_btn_lbl.text = "BOTÓN DE TARGET (Selección de objetivos):"
	pc_config.add_child(target_btn_lbl)
	
	var target_btn_option = OptionButton.new()
	target_btn_option.add_item("Click Izquierdo", 0)
	target_btn_option.add_item("Click Derecho", 1)
	
	if get_node_or_null("/root/SettingsManager"):
		if SettingsManager.control_target_btn == "RMB":
			target_btn_option.selected = 1
		else:
			target_btn_option.selected = 0
			
	target_btn_option.item_selected.connect(func(idx):
		if get_node_or_null("/root/SettingsManager"):
			if idx == 0:
				SettingsManager.control_target_btn = "LMB"
			else:
				SettingsManager.control_target_btn = "RMB"
			SettingsManager.save_settings()
	)
	pc_config.add_child(target_btn_option)

	# --- SENSIBILIDAD DE CÁMARA (PC) ---
	var pc_cam_vbox = VBoxContainer.new()
	pc_config.add_child(pc_cam_vbox)
	
	var pc_cam_header = HBoxContainer.new()
	pc_cam_vbox.add_child(pc_cam_header)
	
	var pc_cam_lbl = Label.new()
	pc_cam_lbl.text = "SENSIBILIDAD DE CÁMARA (MOUSE):"
	pc_cam_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pc_cam_header.add_child(pc_cam_lbl)
	
	var pc_cam_val_lbl = Label.new()
	pc_cam_val_lbl.text = "%.2fx (%d%%)" % [SettingsManager.pc_camera_sensitivity, int(round(SettingsManager.pc_camera_sensitivity * 100.0))]
	pc_cam_val_lbl.add_theme_color_override("font_color", Color(0.2, 1.0, 0.6))
	pc_cam_header.add_child(pc_cam_val_lbl)
	
	var pc_cam_slider = HSlider.new()
	pc_cam_slider.min_value = 0.2; pc_cam_slider.max_value = 3.0; pc_cam_slider.step = 0.05
	pc_cam_slider.value = SettingsManager.pc_camera_sensitivity
	pc_cam_slider.value_changed.connect(func(val):
		SettingsManager.pc_camera_sensitivity = val
		pc_cam_val_lbl.text = "%.2fx (%d%%)" % [val, int(round(val * 100.0))]
		SettingsManager.save_settings()
	)
	pc_cam_vbox.add_child(pc_cam_slider)
	
	var pc_cam_hint = Label.new()
	pc_cam_hint.text = "Velocidad de giro de la cámara libre o híbrida al arrastrar el mouse."
	pc_cam_hint.add_theme_font_size_override("font_size", 10)
	pc_cam_hint.add_theme_color_override("font_color", Color(0.6, 0.8, 0.6, 1))
	pc_cam_vbox.add_child(pc_cam_hint)

	# ========================== TAB 3: GRÁFICOS Y ACCESIBILIDAD ==========================
	var scroll_gfx = ScrollContainer.new()
	scroll_gfx.name = "GRÁFICOS"
	scroll_gfx.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tabs.add_child(scroll_gfx)
	
	var margin_gfx = MarginContainer.new()
	margin_gfx.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin_gfx.add_theme_constant_override("margin_left", 20)
	margin_gfx.add_theme_constant_override("margin_right", 20)
	margin_gfx.add_theme_constant_override("margin_top", 20)
	scroll_gfx.add_child(margin_gfx)
	
	var gfx_vbox = VBoxContainer.new()
	gfx_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gfx_vbox.add_theme_constant_override("separation", 12)
	margin_gfx.add_child(gfx_vbox)
	
	# Versión Web: perfil de rendimiento fijo (ver SettingsManager.apply_web_profile)
	var is_web_ui = OS.has_feature("web")
	var web_lock_tip = "Fijado en la versión Web para máximo rendimiento en el navegador."
	if is_web_ui:
		var web_note = Label.new()
		web_note.text = "VERSIÓN WEB: calidad Baja, 30 FPS y cielo sin estrellas están fijados para que el juego corra fluido en el navegador. Para máxima calidad, descargá la versión de PC."
		web_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		web_note.add_theme_color_override("font_color", Color(1.0, 0.8, 0.3))
		gfx_vbox.add_child(web_note)
		gfx_vbox.add_child(HSeparator.new())
	
	# --- MODO DE PANTALLA ---
	var win_mode_lbl = Label.new()
	win_mode_lbl.text = "MODO DE PANTALLA:"
	gfx_vbox.add_child(win_mode_lbl)
	
	var win_mode_option = OptionButton.new()
	win_mode_option.add_item("Ventana", 0)
	win_mode_option.add_item("Pantalla Completa", 1)
	win_mode_option.add_item("Ventana sin Bordes", 2)
	
	if get_node_or_null("/root/SettingsManager"):
		win_mode_option.selected = SettingsManager.window_mode
		
	win_mode_option.item_selected.connect(func(idx):
		if get_node_or_null("/root/SettingsManager"):
			SettingsManager.apply_window_mode(idx)
			SettingsManager.save_settings()
	)
	if is_web_ui:
		win_mode_option.disabled = true
		win_mode_option.tooltip_text = "En el navegador usá F11 para pantalla completa."
	gfx_vbox.add_child(win_mode_option)
	
	# --- RESOLUCIÓN DE PANTALLA ---
	var res_lbl = Label.new()
	res_lbl.text = "RESOLUCIÓN DE PANTALLA (SOLO MODO VENTANA):"
	gfx_vbox.add_child(res_lbl)
	
	var res_option = OptionButton.new()
	var res_options = [
		"Auto / Nativa",
		"1024x768",
		"1280x720",
		"1280x800",
		"1366x768",
		"1440x900",
		"1600x900",
		"1920x1080",
		"1920x1200",
		"2560x1440",
		"3840x2160"
	]
	for opt in res_options:
		res_option.add_item(opt)
		
	if get_node_or_null("/root/SettingsManager"):
		var current_res = SettingsManager.screen_resolution
		var res_idx = res_options.find(current_res)
		if res_idx == -1:
			res_option.add_item(current_res)
			res_option.selected = res_option.item_count - 1
		else:
			res_option.selected = res_idx
			
	res_option.item_selected.connect(func(idx):
		if get_node_or_null("/root/SettingsManager"):
			var selected_text = res_option.get_item_text(idx)
			if SettingsManager.window_mode != 0:
				SettingsManager.window_mode = 0
				win_mode_option.selected = 0
			SettingsManager.apply_resolution(selected_text)
			SettingsManager.save_settings()
	)
	if is_web_ui:
		res_option.disabled = true
		res_option.tooltip_text = "En el navegador la resolución la define la ventana."
	gfx_vbox.add_child(res_option)
	
	gfx_vbox.add_child(HSeparator.new())
	
	# CALIDAD GRÁFICA
	var gfx_label = Label.new()
	gfx_label.text = "CALIDAD DE MODELOS 3D:"
	gfx_vbox.add_child(gfx_label)
	
	var is_mob_ui = OS.has_feature("mobile") or OS.has_feature("android") or OS.has_feature("ios")
	var gfx_option = OptionButton.new()
	gfx_option.add_item("Baja (Rendimiento)", 0)
	gfx_option.add_item("Media (Recomendado)", 1)
	gfx_option.add_item("Alta (Gama Alta Móvil)" if is_mob_ui else "Alta (PCs Potentes)", 2)
	
	if get_node_or_null("/root/SettingsManager"):
		gfx_option.selected = SettingsManager.get_graphics_quality()
	
	gfx_option.item_selected.connect(_on_graphics_quality_changed)
	if is_web_ui:
		gfx_option.selected = 0
		gfx_option.disabled = true
		gfx_option.tooltip_text = web_lock_tip
	gfx_vbox.add_child(gfx_option)
	
	gfx_vbox.add_child(HSeparator.new())

	# --- ESCALA DE RENDERIZADO 3D (NITIDEZ) ---
	var scale3d_title_lbl = Label.new()
	scale3d_title_lbl.text = "ESCALA DE RENDERIZADO 3D (NITIDEZ):"
	gfx_vbox.add_child(scale3d_title_lbl)
	
	var scale3d_hbox = HBoxContainer.new()
	scale3d_hbox.add_theme_constant_override("separation", 15)
	gfx_vbox.add_child(scale3d_hbox)
	
	var scale3d_slider = HSlider.new()
	scale3d_slider.min_value = 0.3
	scale3d_slider.max_value = 1.0
	scale3d_slider.step = 0.05
	if is_web_ui and get_node_or_null("/root/SettingsManager"):
		scale3d_slider.min_value = SettingsManager.WEB_RENDER_SCALE_MIN
		scale3d_slider.max_value = SettingsManager.WEB_RENDER_SCALE_MAX
	scale3d_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	
	var scale3d_val_lbl = Label.new()
	scale3d_val_lbl.custom_minimum_size.x = 50
	scale3d_val_lbl.add_theme_color_override("font_color", Color.YELLOW)
	
	if get_node_or_null("/root/SettingsManager"):
		scale3d_slider.value = SettingsManager.render_scale_3d
		scale3d_val_lbl.text = str(int(SettingsManager.render_scale_3d * 100)) + "%"
	else:
		scale3d_slider.value = 1.0
		scale3d_val_lbl.text = "100%"
		
	scale3d_slider.value_changed.connect(func(val):
		scale3d_val_lbl.text = str(int(val * 100)) + "%"
		if get_node_or_null("/root/SettingsManager"):
			SettingsManager.render_scale_3d = val
			SettingsManager.save_settings()
			# Forzar actualización en vivo de la escala de renderizado en el mapa actual o cinemática de Login
			var current_map = get_tree().get_first_node_in_group("map")
			if is_instance_valid(current_map) and current_map.has_method("update_graphics_quality"):
				current_map.update_graphics_quality()
			var vfx_sys = get_node_or_null("/root/VFXSystem")
			if is_instance_valid(vfx_sys) and vfx_sys.has_method("update_login_cinematic_quality"):
				vfx_sys.update_login_cinematic_quality()
	)
	
	scale3d_hbox.add_child(scale3d_slider)
	scale3d_hbox.add_child(scale3d_val_lbl)
	
	var scale3d_hint = Label.new()
	scale3d_hint.text = "Reduce la resolución interna del espacio 3D para ganar rendimiento, manteniendo la nitidez de la interfaz al 100%."
	scale3d_hint.add_theme_font_size_override("font_size", 10)
	scale3d_hint.add_theme_color_override("font_color", Color(0.7, 0.7, 0.7, 1))
	gfx_vbox.add_child(scale3d_hint)
	
	gfx_vbox.add_child(HSeparator.new())
	
	# LÍMITE DE FPS
	var fps_lbl = Label.new()
	fps_lbl.text = "LÍMITE DE FPS:"
	gfx_vbox.add_child(fps_lbl)
	
	var fps_option = OptionButton.new()
	fps_option.add_item("30 FPS", 0)
	fps_option.add_item("60 FPS (Por Defecto)", 1)
	fps_option.add_item("90 FPS", 2)
	fps_option.add_item("120 FPS", 3)
	
	var fps_idx = 1
	if get_node_or_null("/root/SettingsManager"):
		match SettingsManager.fps_limit:
			30: fps_idx = 0
			60: fps_idx = 1
			90: fps_idx = 2
			120: fps_idx = 3
	fps_option.selected = fps_idx
	fps_option.item_selected.connect(_on_fps_limit_changed)
	if is_web_ui:
		fps_option.selected = 0
		fps_option.disabled = true
		fps_option.tooltip_text = web_lock_tip
	gfx_vbox.add_child(fps_option)
	
	gfx_vbox.add_child(HSeparator.new())
	
	# v2.9: Estilo para Checkboxes (Reborde visible SOLO en la caja)
	var check_style = StyleBoxFlat.new()
	check_style.bg_color = Color(0.1, 0.1, 0.1, 0.8)
	check_style.border_width_left = 2; check_style.border_width_top = 2
	check_style.border_width_right = 2; check_style.border_width_bottom = 2
	check_style.border_color = Color.CYAN
	check_style.set_corner_radius_all(4)
	
	# EFECTO DE PARPADEO
	var row_flash = HBoxContainer.new()
	row_flash.add_theme_constant_override("separation", 10)
	gfx_vbox.add_child(row_flash)
	
	var flash_check = CheckBox.new()
	flash_check.text = ""
	flash_check.add_theme_stylebox_override("normal", check_style)
	flash_check.add_theme_stylebox_override("pressed", check_style)
	flash_check.add_theme_stylebox_override("hover", check_style)
	if get_node_or_null("/root/SettingsManager"): flash_check.button_pressed = SettingsManager.hit_flash_enabled
	flash_check.toggled.connect(func(val): SettingsManager.hit_flash_enabled = val; SettingsManager.save_settings())
	row_flash.add_child(flash_check)
	
	var flash_lbl = Label.new()
	flash_lbl.text = "EFECTO DE PARPADEO (RECIBIR DAÑO)"
	row_flash.add_child(flash_lbl)
	
	# TEMBLOR DE CÁMARA
	var row_shake = HBoxContainer.new()
	row_shake.add_theme_constant_override("separation", 10)
	gfx_vbox.add_child(row_shake)
	
	var shake_check = CheckBox.new()
	shake_check.text = ""
	shake_check.add_theme_stylebox_override("normal", check_style)
	shake_check.add_theme_stylebox_override("pressed", check_style)
	shake_check.add_theme_stylebox_override("hover", check_style)
	if get_node_or_null("/root/SettingsManager"): shake_check.button_pressed = SettingsManager.camera_shake_enabled
	shake_check.toggled.connect(func(val): SettingsManager.camera_shake_enabled = val; SettingsManager.save_settings())
	row_shake.add_child(shake_check)
	
	var shake_lbl = Label.new()
	shake_lbl.text = "TEMBLOR DE CÁMARA"
	row_shake.add_child(shake_lbl)

	
	var shake_slider = HSlider.new()
	shake_slider.min_value = 0.0; shake_slider.max_value = 10.0; shake_slider.step = 0.1
	if get_node_or_null("/root/SettingsManager"): shake_slider.value = SettingsManager.camera_shake_intensity
	shake_slider.value_changed.connect(func(val): SettingsManager.camera_shake_intensity = val; SettingsManager.save_settings())
	gfx_vbox.add_child(shake_slider)

	gfx_vbox.add_child(HSeparator.new())

	# MODO DE CÁMARA 3D (MÓVIL) — 3 Opciones Excluyentes
	var vbox_cam = VBoxContainer.new()
	vbox_cam.name = "CamModeSelectionVBox"
	vbox_cam.add_theme_constant_override("separation", 6)
	vbox_cam.visible = SettingsManager.mobile_mode if SettingsManager else true
	gfx_vbox.add_child(vbox_cam)
	
	var cam_title = Label.new()
	cam_title.text = "🎥 MODO DE CÁMARA 3D:"
	cam_title.add_theme_color_override("font_color", Color(0, 0.85, 1.0))
	cam_title.add_theme_font_size_override("font_size", 13)
	vbox_cam.add_child(cam_title)
	
	var cur_mode = int(SettingsManager.mobile_camera_edit_enabled) if SettingsManager else 0
	
	var checks_vbox = HBoxContainer.new()
	checks_vbox.add_theme_constant_override("separation", 15)
	vbox_cam.add_child(checks_vbox)
	
	var check_fija = CheckBox.new()
	check_fija.text = "3D Fija"
	check_fija.button_pressed = (cur_mode == 0)
	checks_vbox.add_child(check_fija)
	
	var check_editable = CheckBox.new()
	check_editable.text = "3D Libre Editable"
	check_editable.button_pressed = (cur_mode == 1)
	checks_vbox.add_child(check_editable)
	
	var check_libre = CheckBox.new()
	check_libre.text = "3D Libre"
	check_libre.button_pressed = (cur_mode == 2)
	checks_vbox.add_child(check_libre)
	
	var update_cam_selection = func(selected_mode: int):
		if not SettingsManager: return
		SettingsManager.mobile_camera_edit_enabled = selected_mode
		SettingsManager.save_settings()
		
		check_fija.button_pressed = (selected_mode == 0)
		check_editable.button_pressed = (selected_mode == 1)
		check_libre.button_pressed = (selected_mode == 2)
		
		var map_node = get_tree().get_first_node_in_group("map")
		if map_node and map_node.has_method("_on_mobile_camera_edit_toggled"):
			map_node._on_mobile_camera_edit_toggled(selected_mode)
			
		var hud = get_tree().get_first_node_in_group("hud")
		if hud and hud.has_method("_update_icon_state"):
			hud._update_icon_state("CamEdit", selected_mode)
	
	check_fija.pressed.connect(func(): update_cam_selection.call(0))
	check_editable.pressed.connect(func(): update_cam_selection.call(1))
	check_libre.pressed.connect(func(): update_cam_selection.call(2))
	
	_mobcam_row = vbox_cam

	# Slider de sensibilidad de órbita táctil
	var mobcam_sens_slider = HSlider.new()
	mobcam_sens_slider.min_value = 0.2
	mobcam_sens_slider.max_value = 3.0
	mobcam_sens_slider.step = 0.1
	
	var has_mobcam_sens = "mobile_camera_sensitivity" in SettingsManager
	mobcam_sens_slider.value = SettingsManager.mobile_camera_sensitivity if has_mobcam_sens else 1.0
	mobcam_sens_slider.visible = SettingsManager.mobile_mode
	mobcam_sens_slider.value_changed.connect(func(val):
		if "mobile_camera_sensitivity" in SettingsManager:
			SettingsManager.mobile_camera_sensitivity = val
		SettingsManager.save_settings()
	)
	gfx_vbox.add_child(mobcam_sens_slider)

	_mobcam_sens_slider = mobcam_sens_slider

	var mobcam_sens_lbl = Label.new()
	mobcam_sens_lbl.text = "SENSIBILIDAD DE ÓRBITA TÁCTIL"
	mobcam_sens_lbl.visible = SettingsManager.mobile_mode
	mobcam_sens_lbl.add_theme_font_size_override("font_size", 10)
	mobcam_sens_lbl.add_theme_color_override("font_color", Color(0.6, 0.8, 0.6, 1))
	gfx_vbox.add_child(mobcam_sens_lbl)

	_mobcam_sens_lbl = mobcam_sens_lbl

	gfx_vbox.add_child(HSeparator.new())

	# ESTRELLAS EN EL CIELO
	var row_stars = HBoxContainer.new()
	row_stars.add_theme_constant_override("separation", 10)
	gfx_vbox.add_child(row_stars)

	var stars_check = CheckBox.new()
	stars_check.text = ""
	stars_check.add_theme_stylebox_override("normal", check_style)
	stars_check.add_theme_stylebox_override("pressed", check_style)
	stars_check.add_theme_stylebox_override("hover", check_style)
	
	var has_show_stars = "show_stars" in SettingsManager
	if get_node_or_null("/root/SettingsManager"):
		stars_check.button_pressed = SettingsManager.show_stars if has_show_stars else false
	stars_check.toggled.connect(func(val):
		if "show_stars" in SettingsManager:
			SettingsManager.show_stars = val
		SettingsManager.save_settings()
		var map_node = get_tree().get_first_node_in_group("map")
		if map_node and map_node.has_method("update_sky_dome_visibility"):
			map_node.update_sky_dome_visibility()
		var vfx_sys = get_node_or_null("/root/VFXSystem")
		if is_instance_valid(vfx_sys) and vfx_sys.has_method("update_login_cinematic_quality"):
			vfx_sys.update_login_cinematic_quality()
		var world_node = get_tree().get_first_node_in_group("world_node")
		if world_node and world_node.has_method("update_stars_visibility"):
			world_node.update_stars_visibility()
	)
	row_stars.add_child(stars_check)
	if is_web_ui:
		stars_check.button_pressed = false
		stars_check.disabled = true
		stars_check.tooltip_text = web_lock_tip

	var stars_lbl = Label.new()
	stars_lbl.text = "ACTIVAR ESTRELLAS EN EL CIELO"
	row_stars.add_child(stars_lbl)

	# EFECTOS AVANZADOS DE CIELO (3D / AURORAS / NEBULOSA)
	var row_sky_fx = HBoxContainer.new()
	row_sky_fx.add_theme_constant_override("separation", 10)
	gfx_vbox.add_child(row_sky_fx)

	var sky_fx_check = CheckBox.new()
	sky_fx_check.text = ""
	sky_fx_check.add_theme_stylebox_override("normal", check_style)
	sky_fx_check.add_theme_stylebox_override("pressed", check_style)
	sky_fx_check.add_theme_stylebox_override("hover", check_style)
	
	var has_sky_fx = "show_sky_effects" in SettingsManager
	if get_node_or_null("/root/SettingsManager"):
		sky_fx_check.button_pressed = SettingsManager.show_sky_effects if has_sky_fx else true
	sky_fx_check.toggled.connect(func(val):
		if "show_sky_effects" in SettingsManager:
			SettingsManager.show_sky_effects = val
		SettingsManager.save_settings()
		var map_node = get_tree().get_first_node_in_group("map")
		if map_node and map_node.has_method("update_sky_dome_visibility"):
			map_node.update_sky_dome_visibility()
		var vfx_sys = get_node_or_null("/root/VFXSystem")
		if is_instance_valid(vfx_sys) and vfx_sys.has_method("update_login_cinematic_quality"):
			vfx_sys.update_login_cinematic_quality()
	)
	row_sky_fx.add_child(sky_fx_check)
	if is_web_ui:
		sky_fx_check.button_pressed = false
		sky_fx_check.disabled = true
		sky_fx_check.tooltip_text = web_lock_tip

	var sky_fx_lbl = Label.new()
	sky_fx_lbl.text = "EFECTOS AVANZADOS DE CIELO (3D / AURORAS / NEBULOSA)"
	row_sky_fx.add_child(sky_fx_lbl)

	# MINIMAPA ROTATORIO
	var row_minimap = HBoxContainer.new()
	row_minimap.add_theme_constant_override("separation", 10)
	gfx_vbox.add_child(row_minimap)

	var minimap_check = CheckBox.new()
	minimap_check.text = ""
	minimap_check.add_theme_stylebox_override("normal", check_style)
	minimap_check.add_theme_stylebox_override("pressed", check_style)
	minimap_check.add_theme_stylebox_override("hover", check_style)
	
	var has_minimap_rotate = "minimap_rotate" in SettingsManager
	if get_node_or_null("/root/SettingsManager"):
		minimap_check.button_pressed = SettingsManager.minimap_rotate if has_minimap_rotate else false
	minimap_check.toggled.connect(func(val):
		if "minimap_rotate" in SettingsManager:
			SettingsManager.minimap_rotate = val
		SettingsManager.save_settings()
	)
	row_minimap.add_child(minimap_check)

	var minimap_lbl = Label.new()
	minimap_lbl.text = "MINIMAPA ROTATORIO (GIRA CON LA NAVE)"
	row_minimap.add_child(minimap_lbl)

	var vis_title = Label.new()
	vis_title.text = "Visibilidad:"
	vis_title.add_theme_color_override("font_color", Color.CYAN)
	gfx_vbox.add_child(vis_title)

	var make_entity_check = func(label: String, setting_key: String):
		var row = HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		gfx_vbox.add_child(row)

		var chk = CheckBox.new()
		chk.text = ""
		chk.add_theme_stylebox_override("normal", check_style)
		chk.add_theme_stylebox_override("pressed", check_style)
		chk.add_theme_stylebox_override("hover", check_style)
		if get_node_or_null("/root/SettingsManager"):
			chk.button_pressed = SettingsManager.get(setting_key)
		chk.toggled.connect(func(val):
			SettingsManager.set(setting_key, val)
			SettingsManager.save_settings()
			if setting_key.ends_with("_bars"):
				SettingsManager.update_entity_hud_live()
			else:
				SettingsManager.update_entity_tags_live()
		)
		row.add_child(chk)

		var lbl = Label.new()
		lbl.text = label
		row.add_child(lbl)

	make_entity_check.call("TAGS JUGADORES (NOMBRE)", "show_player_tags")
	make_entity_check.call("MOSTRAR MI PROPIO NOMBRE/CLAN", "show_own_name_tag")
	make_entity_check.call("TAGS ENEMIGOS (NOMBRE)", "show_enemy_tags")
	make_entity_check.call("BARRAS VIDA/ESCUDO JUGADORES", "show_player_bars")
	make_entity_check.call("BARRAS VIDA/ESCUDO ENEMIGOS", "show_enemy_bars")
	make_entity_check.call("NÚMEROS VIDA/ESCUDO JUGADORES", "show_player_stats")
	make_entity_check.call("NÚMEROS VIDA/ESCUDO ENEMIGOS", "show_enemy_stats")

	# VISIBILIDAD DE ESFERAS ORBITALES
	var row_spheres_own = HBoxContainer.new()
	row_spheres_own.add_theme_constant_override("separation", 10)
	gfx_vbox.add_child(row_spheres_own)

	var own_spheres_check = CheckBox.new()
	own_spheres_check.text = ""
	own_spheres_check.add_theme_stylebox_override("normal", check_style)
	own_spheres_check.add_theme_stylebox_override("pressed", check_style)
	own_spheres_check.add_theme_stylebox_override("hover", check_style)
	if get_node_or_null("/root/SettingsManager"):
		own_spheres_check.button_pressed = SettingsManager.show_own_spheres
	own_spheres_check.toggled.connect(func(val):
		SettingsManager.show_own_spheres = val
		SettingsManager.save_settings()
		SettingsManager.update_entity_spheres_live()
	)
	row_spheres_own.add_child(own_spheres_check)

	var own_spheres_lbl = Label.new()
	own_spheres_lbl.text = "VER ESFERAS 3D PROPIAS"
	row_spheres_own.add_child(own_spheres_lbl)

	var row_spheres_other = HBoxContainer.new()
	row_spheres_other.add_theme_constant_override("separation", 10)
	gfx_vbox.add_child(row_spheres_other)

	var other_spheres_check = CheckBox.new()
	other_spheres_check.text = ""
	other_spheres_check.add_theme_stylebox_override("normal", check_style)
	other_spheres_check.add_theme_stylebox_override("pressed", check_style)
	other_spheres_check.add_theme_stylebox_override("hover", check_style)
	if get_node_or_null("/root/SettingsManager"):
		other_spheres_check.button_pressed = SettingsManager.show_other_spheres
	other_spheres_check.toggled.connect(func(val):
		SettingsManager.show_other_spheres = val
		SettingsManager.save_settings()
		SettingsManager.update_entity_spheres_live()
	)
	row_spheres_other.add_child(other_spheres_check)

	var other_spheres_lbl = Label.new()
	other_spheres_lbl.text = "VER ESFERAS 3D DE OTROS JUGADORES"
	row_spheres_other.add_child(other_spheres_lbl)
	# Bottom spacer para forzar scroll en cualquier pantalla
	var bot_spacer = Control.new()
	bot_spacer.custom_minimum_size.y = 200
	gfx_vbox.add_child(bot_spacer)

	# ========================== TAB 4: SONIDO ==========================
	var scroll_audio = ScrollContainer.new()
	scroll_audio.name = "SONIDO"
	scroll_audio.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tabs.add_child(scroll_audio)
	
	var margin_audio = MarginContainer.new()
	margin_audio.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin_audio.add_theme_constant_override("margin_left", 20)
	margin_audio.add_theme_constant_override("margin_right", 20)
	margin_audio.add_theme_constant_override("margin_top", 20)
	scroll_audio.add_child(margin_audio)
	
	var audio_vbox = VBoxContainer.new()
	audio_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	audio_vbox.add_theme_constant_override("separation", 10)
	margin_audio.add_child(audio_vbox)
	
	var sm_audio = get_node_or_null("/root/SettingsManager")
	var categories_container = VBoxContainer.new()
	categories_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	categories_container.add_theme_constant_override("separation", 10)
	
	# --- CONTROL MAESTRO (TODO EL JUEGO) ---
	var master_panel = PanelContainer.new()
	var master_style = StyleBoxFlat.new()
	master_style.bg_color = Color(0.08, 0.12, 0.18, 0.92)
	master_style.border_width_left = 2; master_style.border_width_top = 2
	master_style.border_width_right = 2; master_style.border_width_bottom = 2
	master_style.border_color = Color.CYAN
	master_style.set_corner_radius_all(6)
	master_panel.add_theme_stylebox_override("panel", master_style)
	audio_vbox.add_child(master_panel)
	
	var master_margin = MarginContainer.new()
	master_margin.add_theme_constant_override("margin_left", 14)
	master_margin.add_theme_constant_override("margin_right", 14)
	master_margin.add_theme_constant_override("margin_top", 10)
	master_margin.add_theme_constant_override("margin_bottom", 10)
	master_panel.add_child(master_margin)
	
	var master_vbox = VBoxContainer.new()
	master_vbox.add_theme_constant_override("separation", 8)
	master_margin.add_child(master_vbox)
	
	var master_header = HBoxContainer.new()
	master_header.add_theme_constant_override("separation", 12)
	master_vbox.add_child(master_header)
	
	var master_title = Label.new()
	master_title.text = "VOLUMEN GENERAL (TODO EL JUEGO)"
	master_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	master_title.add_theme_color_override("font_color", Color.CYAN)
	master_title.add_theme_font_size_override("font_size", 14)
	master_header.add_child(master_title)
	
	var master_toggle_btn = Button.new()
	master_toggle_btn.custom_minimum_size = Vector2(180, 34)
	master_header.add_child(master_toggle_btn)
	
	var master_slider_row = HBoxContainer.new()
	master_slider_row.add_theme_constant_override("separation", 12)
	master_vbox.add_child(master_slider_row)
	
	var master_slider = HSlider.new()
	master_slider.min_value = 0; master_slider.max_value = 100; master_slider.step = 1
	master_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if sm_audio:
		master_slider.value = sm_audio.audio_master_volume
	master_slider_row.add_child(master_slider)
	
	var master_val_lbl = Label.new()
	master_val_lbl.custom_minimum_size.x = 110
	master_val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	master_val_lbl.add_theme_color_override("font_color", Color.YELLOW)
	master_slider_row.add_child(master_val_lbl)
	
	var _refresh_master_ui = func():
		if not sm_audio: return
		var is_muted: bool = bool(sm_audio.audio_master_muted)
		var vol: int = int(round(sm_audio.audio_master_volume))
		if is_muted:
			master_toggle_btn.text = "🔇 REACTIVAR TODO"
			master_toggle_btn.modulate = Color(1.0, 0.55, 0.45)
			master_val_lbl.text = "SILENCIADO"
			categories_container.modulate.a = 0.55
		else:
			master_toggle_btn.text = "🔊 MUTEAR TODO"
			master_toggle_btn.modulate = Color(0.65, 1.0, 0.8)
			master_val_lbl.text = "0% (silencio)" if vol <= 0 else str(vol) + "%"
			categories_container.modulate.a = 1.0
	_refresh_master_ui.call()
	
	master_toggle_btn.pressed.connect(func():
		if not sm_audio: return
		sm_audio.set_all_audio_muted(not bool(sm_audio.audio_master_muted))
		_refresh_master_ui.call()
	)
	master_slider.value_changed.connect(func(val):
		if not sm_audio: return
		sm_audio.audio_master_volume = float(val)
		sm_audio.save_settings()
		sm_audio.apply_audio_settings()
		_refresh_master_ui.call()
	)
	
	var audio_master_hint = Label.new()
	audio_master_hint.text = "Configurá el volumen y el silencio de cada grupo por separado. Silenciar todo no borra tus niveles guardados."
	audio_master_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	audio_master_hint.add_theme_font_size_override("font_size", 11)
	audio_master_hint.modulate.a = 0.72
	audio_vbox.add_child(audio_master_hint)
	
	audio_vbox.add_child(categories_container)
	
	var _add_audio_category = func(title_text: String, desc_text: String, vol_prop: String, mute_prop: String):
		var row_panel = PanelContainer.new()
		var row_style = StyleBoxFlat.new()
		row_style.bg_color = Color(0.06, 0.08, 0.12, 0.82)
		row_style.border_width_left = 1; row_style.border_width_top = 1
		row_style.border_width_right = 1; row_style.border_width_bottom = 1
		row_style.border_color = Color(0.22, 0.45, 0.58, 0.65)
		row_style.set_corner_radius_all(5)
		row_panel.add_theme_stylebox_override("panel", row_style)
		categories_container.add_child(row_panel)
		
		var row_margin = MarginContainer.new()
		row_margin.add_theme_constant_override("margin_left", 12)
		row_margin.add_theme_constant_override("margin_right", 12)
		row_margin.add_theme_constant_override("margin_top", 8)
		row_margin.add_theme_constant_override("margin_bottom", 8)
		row_panel.add_child(row_margin)
		
		var cat_vbox = VBoxContainer.new()
		cat_vbox.add_theme_constant_override("separation", 4)
		row_margin.add_child(cat_vbox)
		
		var top_row = HBoxContainer.new()
		top_row.add_theme_constant_override("separation", 10)
		cat_vbox.add_child(top_row)
		
		var cat_lbl = Label.new()
		cat_lbl.text = title_text
		cat_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cat_lbl.add_theme_color_override("font_color", Color(0.7, 0.95, 1.0))
		top_row.add_child(cat_lbl)
		
		var val_lbl = Label.new()
		val_lbl.custom_minimum_size.x = 95
		val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		val_lbl.add_theme_color_override("font_color", Color.YELLOW)
		top_row.add_child(val_lbl)
		
		var mute_btn = Button.new()
		mute_btn.custom_minimum_size = Vector2(108, 28)
		top_row.add_child(mute_btn)
		
		var slider = HSlider.new()
		slider.min_value = 0; slider.max_value = 100; slider.step = 1
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if sm_audio:
			slider.value = float(sm_audio.get(vol_prop))
		cat_vbox.add_child(slider)
		
		var hint_lbl = Label.new()
		hint_lbl.text = desc_text
		hint_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		hint_lbl.add_theme_font_size_override("font_size", 10)
		hint_lbl.modulate.a = 0.65
		cat_vbox.add_child(hint_lbl)
		
		var _update_cat_ui = func():
			if not sm_audio: return
			var is_m: bool = bool(sm_audio.get(mute_prop))
			var v: int = int(round(float(sm_audio.get(vol_prop))))
			if is_m:
				mute_btn.text = "🔇 MUTE"
				mute_btn.modulate = Color(1.0, 0.55, 0.45)
				val_lbl.text = "SILENCIADO"
				slider.modulate.a = 0.45
			else:
				mute_btn.text = "🔊 ACTIVO"
				mute_btn.modulate = Color(0.75, 1.0, 0.85)
				val_lbl.text = "0%" if v <= 0 else str(v) + "%"
				slider.modulate.a = 1.0
		_update_cat_ui.call()
		
		mute_btn.pressed.connect(func():
			if not sm_audio: return
			sm_audio.set(mute_prop, not bool(sm_audio.get(mute_prop)))
			sm_audio.save_settings()
			sm_audio.apply_audio_settings()
			_update_cat_ui.call()
		)
		slider.value_changed.connect(func(val):
			if not sm_audio: return
			sm_audio.set(vol_prop, float(val))
			sm_audio.save_settings()
			sm_audio.apply_audio_settings()
			_update_cat_ui.call()
		)
	
	_add_audio_category.call("MÚSICA DE ZONA", "Música de fondo de cada sector o estación.", "music_volume", "music_muted")
	_add_audio_category.call("MENÚES E INTERFAZ (UI)", "Clics de botones y pestañas, equipar/desequipar, comprar, craftear y errores.", "ui_volume", "ui_muted")
	_add_audio_category.call("HABILIDADES Y DEFINITIVAS", "Lanzamiento de skills y ultimates.", "skills_volume", "skills_muted")
	_add_audio_category.call("ATAQUES BÁSICOS Y DISPAROS", "Ataques básicos y disparos de munición.", "combat_volume", "combat_muted")
	_add_audio_category.call("IMPACTOS Y EXPLOSIONES", "Golpes en escudo/casco, críticos, muertes y explosiones.", "impacts_volume", "impacts_muted")
	_add_audio_category.call("MECÁNICAS DE ENEMIGOS Y JEFES", "Habilidades especiales de enemigos, jefes y meteoritos.", "mechanics_volume", "mechanics_muted")
	_add_audio_category.call("RECOMPENSAS, EVENTOS Y CHAT", "Subir de nivel, misiones completadas, botín, recursos, portales y susurros.", "events_volume", "events_muted")
	_add_audio_category.call("OTROS JUGADORES (MULTIJUGADOR)", "Controla o silencia las habilidades, disparos e impactos de otros jugadores.", "other_players_volume", "other_players_muted")
	
	# Bottom spacer para forzar scroll
	var audio_spacer = Control.new()
	audio_spacer.custom_minimum_size.y = 140
	audio_vbox.add_child(audio_spacer)

	# ========================== TAB 5: INTERFAZ Y LAYOUT ==========================
	var scroll_hud = ScrollContainer.new()
	scroll_hud.name = "INTERFAZ Y LAYOUT"
	scroll_hud.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tabs.add_child(scroll_hud)
	
	var margin_hud = MarginContainer.new()
	margin_hud.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin_hud.add_theme_constant_override("margin_left", 20)
	margin_hud.add_theme_constant_override("margin_right", 20)
	margin_hud.add_theme_constant_override("margin_top", 20)
	scroll_hud.add_child(margin_hud)
	
	var hud_vbox = VBoxContainer.new()
	hud_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hud_vbox.add_theme_constant_override("separation", 15)
	margin_hud.add_child(hud_vbox)
	
	var layout_lbl = Label.new()
	layout_lbl.text = "PERSONALIZACIÓN DE INTERFAZ:"
	layout_lbl.add_theme_color_override("font_color", Color.CYAN)
	hud_vbox.add_child(layout_lbl)
	
	var hud_ref = get_tree().get_first_node_in_group("hud")
	if not is_instance_valid(hud_ref):
		var no_hud_lbl = Label.new()
		no_hud_lbl.text = "Disponible una vez que ingreses a una partida."
		no_hud_lbl.add_theme_color_override("font_color", Color(0.8, 0.8, 0.5))
		hud_vbox.add_child(no_hud_lbl)
	var layouts_data = []
	if hud_ref and hud_ref.get("_hud_layouts"):
		layouts_data = hud_ref._hud_layouts
		
	var active_idx = -1
	if hud_ref and hud_ref.get("active_slot_index") != null:
		active_idx = hud_ref.active_slot_index

	for i in range(4):
		var slot_data = {"name": "Slot %d" % (i+1)}
		if i < layouts_data.size(): slot_data = layouts_data[i]
		
		var row = HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		hud_vbox.add_child(row)
		
		# v266.300: Indicador de Slot Activo
		var active_indicator = Label.new()
		active_indicator.text = " ▶ " if i == active_idx else "   "
		active_indicator.add_theme_color_override("font_color", Color.YELLOW)
		row.add_child(active_indicator)
		
		var name_edit = LineEdit.new()
		name_edit.text = slot_data.name
		name_edit.placeholder_text = "Nombre del Layout"
		name_edit.custom_minimum_size.x = 130
		name_edit.editable = is_instance_valid(hud_ref)
		if i == active_idx: name_edit.add_theme_color_override("font_color", Color.YELLOW)
		row.add_child(name_edit)
		
		# Conectar el guardado del nombre del layout
		name_edit.text_submitted.connect(func(new_name):
			if hud_ref:
				hud_ref.rename_layout_slot(i, new_name)
			name_edit.release_focus()
		)
		name_edit.focus_exited.connect(func():
			if hud_ref:
				hud_ref.rename_layout_slot(i, name_edit.text)
		)
		
		var apply_btn = Button.new()
		apply_btn.text = "USAR"
		apply_btn.custom_minimum_size.x = 60
		apply_btn.modulate = Color.GREEN
		apply_btn.disabled = not is_instance_valid(hud_ref)
		apply_btn.pressed.connect(func():
			if hud_ref: hud_ref.apply_layout_slot(i)
			refresh_ui() # Refrescar para ver el indicador sin perder el tab
		)
		row.add_child(apply_btn)
		
		var edit_btn = Button.new()
		edit_btn.text = "EDITAR"
		edit_btn.modulate = Color.CYAN
		edit_btn.disabled = not is_instance_valid(hud_ref)
		edit_btn.pressed.connect(func():
			if hud_ref: hud_ref.toggle_hud_editing(i)
		)
		row.add_child(edit_btn)

	# ========================== TAB 6: FUENTES Y TEXTOS ==========================
	var scroll_font = ScrollContainer.new()
	scroll_font.name = "FUENTES"
	scroll_font.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tabs.add_child(scroll_font)
	
	var margin_font = MarginContainer.new()
	margin_font.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin_font.add_theme_constant_override("margin_left", 20)
	margin_font.add_theme_constant_override("margin_right", 20)
	margin_font.add_theme_constant_override("margin_top", 20)
	scroll_font.add_child(margin_font)
	
	var font_vbox = VBoxContainer.new()
	font_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	font_vbox.add_theme_constant_override("separation", 15)
	margin_font.add_child(font_vbox)
	
	var font_title = Label.new()
	font_title.text = "CONFIGURACIÓN DE TAMAÑOS DE TEXTO:"
	font_title.add_theme_color_override("font_color", Color.CYAN)
	font_vbox.add_child(font_title)
	
	var make_font_slider = func(label_text: String, min_v: int, max_v: int, current_v: int, key_name: String):
		var bold_key = key_name.replace("font_size_", "bold_")
		var row = HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		font_vbox.add_child(row)
		
		var lbl = Label.new()
		lbl.text = label_text
		lbl.custom_minimum_size.x = 220
		row.add_child(lbl)
		
		var slider = HSlider.new()
		slider.min_value = min_v
		slider.max_value = max_v
		slider.step = 1
		slider.value = current_v
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(slider)
		
		var val_lbl = Label.new()
		val_lbl.text = str(current_v) + " px"
		val_lbl.custom_minimum_size.x = 50
		val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(val_lbl)
		
		var bold_chk = CheckBox.new()
		bold_chk.text = "Negrita"
		bold_chk.button_pressed = SettingsManager.get(bold_key)
		row.add_child(bold_chk)
		
		slider.value_changed.connect(func(val):
			var i_val = int(val)
			val_lbl.text = str(i_val) + " px"
			SettingsManager.set(key_name, i_val)
			SettingsManager.save_settings()
			
			if key_name == "font_size_menus":
				SettingsManager.apply_menu_fonts_live()
			else:
				SettingsManager.update_entity_tags_live()
		)
		
		bold_chk.toggled.connect(func(pressed):
			SettingsManager.set(bold_key, pressed)
			SettingsManager.save_settings()
			
			if bold_key == "bold_menus":
				SettingsManager.apply_menu_fonts_live()
			else:
				SettingsManager.update_entity_tags_live()
		)

	make_font_slider.call("Nombre de Jugadores:", 8, 24, SettingsManager.font_size_player_name, "font_size_player_name")
	make_font_slider.call("Vida/Escudo Jugadores:", 6, 20, SettingsManager.font_size_player_stats, "font_size_player_stats")
	make_font_slider.call("Nombre de Enemigos:", 8, 24, SettingsManager.font_size_enemy_name, "font_size_enemy_name")
	make_font_slider.call("Vida/Escudo Enemigos:", 6, 20, SettingsManager.font_size_enemy_stats, "font_size_enemy_stats")
	make_font_slider.call("Burbujas de Chat:", 6, 24, SettingsManager.font_size_chat_bubble, "font_size_chat_bubble")
	make_font_slider.call("Fuentes de Menús (Base):", 8, 24, SettingsManager.font_size_menus, "font_size_menus")

	# ========================== PIE DE PÁGINA (BOTONES COMUNES) ==========================

	vbox.add_child(HSeparator.new())
	
	var reset_btn = Button.new()
	reset_btn.text = "REESTABLECER VALORES DE FÁBRICA"
	reset_btn.modulate = Color.ORANGE
	reset_btn.pressed.connect(func():
		SettingsManager.reset_to_factory()
		_setup_ui()
	)
	vbox.add_child(reset_btn)
	
	var close_btn = Button.new()
	close_btn.text = "CERRAR Y GUARDAR"
	close_btn.custom_minimum_size.y = 40
	close_btn.pressed.connect(func(): 
		close()
	)
	vbox.add_child(close_btn)

func _get_action_key_text(action: String) -> String:
	if not InputMap.has_action(action): return "NO DEFINIDA"
	var events = InputMap.action_get_events(action)
	if events.size() > 0:
		var txt = events[0].as_text().replace(" (Physical)", "")
		if txt.contains("Physical"): txt = txt.replace("Physical", "").strip_edges()
		if txt.begins_with("Mouse Button"): txt = "M" + txt.replace("Mouse Button ", "")
		return txt.to_upper()
	return "NINGUNA"


func _on_bind_pressed(action: String, label_node: Button):
	if _is_binding: return
	_is_binding = true
	_binding_action = action
	_binding_label = label_node
	label_node.text = "[ PULSA TECLA ]"
	label_node.modulate = Color.YELLOW

func _input(event):
	# v2.8: Cerrar con ESC
	if visible and event.is_action_pressed("ui_menu"):
		close()
		get_viewport().set_input_as_handled()
		return

	if _is_binding and event is InputEventKey and event.pressed:
		# Mientras el modal de conflicto esté abierto, ignorar otras teclas
		if is_instance_valid(_conflict_modal):
			return
		if not is_instance_valid(_binding_label):
			_is_binding = false
			return
		_request_rebind(_binding_action, event, _binding_label)
		get_viewport().set_input_as_handled()

# v420: Solicitar rebind con detección de conflicto de tecla
func _request_rebind(action: String, new_event: InputEvent, label: Button):
	var conflicted = _find_conflicting_action(action, new_event)
	if conflicted != "":
		_pending_conflict_action = action
		_pending_conflict_event = new_event
		_show_conflict_modal(conflicted, new_event)
	else:
		_finish_rebind(action, new_event, label)

# Buscar otra acción que ya tenga la misma tecla asignada (para avisar y quitársela)
func _find_conflicting_action(action: String, event: InputEvent) -> String:
	if event is InputEventKey:
		for other in SettingsManager.default_keys:
			if other == action: continue
			if not InputMap.has_action(other): continue
			for ev in InputMap.action_get_events(other):
				if ev is InputEventKey and ev.physical_keycode == event.physical_keycode:
					return other
	return ""

# Aplicar el rebind y cerrar el estado de bindeo
func _finish_rebind(action: String, new_event: InputEvent, label: Button):
	_rebind_action(action, new_event)
	_is_binding = false
	if is_instance_valid(label):
		label.text = _get_action_key_text(action)
		label.modulate = Color.WHITE

func _show_conflict_modal(conflicted: String, event: InputEvent):
	var key_txt = event.as_text().replace(" (Physical)", "").replace(" - Physical", "").to_upper()
	var conflicted_label = _action_labels.get(conflicted, conflicted)
	
	# Usar un CanvasLayer para garantizar que se renderice encima de toda la UI
	var canvas_layer = CanvasLayer.new()
	canvas_layer.name = "ConflictCanvasLayer"
	
	# Si el menú de configuración está dentro de un CanvasLayer, nos colocamos por encima
	var parent_canvas = get_parent()
	if parent_canvas is CanvasLayer:
		canvas_layer.layer = parent_canvas.layer + 5
	else:
		canvas_layer.layer = 130
		
	get_tree().root.add_child(canvas_layer)
	_conflict_modal = canvas_layer
	
	var overlay = Control.new()
	overlay.name = "ConflictOverlay"
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	canvas_layer.add_child(overlay)
	
	var dim = ColorRect.new()
	dim.color = Color(0, 0, 0, 0.75)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.add_child(dim)
	
	var panel = PanelContainer.new()
	panel.name = "Panel"
	panel.custom_minimum_size = Vector2(420, 220)
	overlay.add_child(panel)
	
	# Centrado dinámico robusto nativo con anchors
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.anchor_top = 0.5
	panel.anchor_bottom = 0.5
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	panel.offset_left = -panel.custom_minimum_size.x / 2.0
	panel.offset_right = panel.custom_minimum_size.x / 2.0
	panel.offset_top = -panel.custom_minimum_size.y / 2.0
	panel.offset_bottom = panel.custom_minimum_size.y / 2.0
	
	# Estilo visual estándar del sistema (Borde cian, fondo azul profundo)
	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.01, 0.04, 0.08, 1)
	style.border_width_top = 3
	style.border_color = Color.CYAN
	style.set_corner_radius_all(4)
	panel.add_theme_stylebox_override("panel", style)
	
	var margin = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 20)
	margin.add_theme_constant_override("margin_right", 20)
	margin.add_theme_constant_override("margin_top", 20)
	margin.add_theme_constant_override("margin_bottom", 20)
	panel.add_child(margin)
	
	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 20)
	margin.add_child(vbox)
	
	var title = Label.new()
	title.text = "⚠️ CONFLICTO DE TECLA"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.modulate = Color.CYAN
	title.add_theme_font_size_override("font_size", 14)
	vbox.add_child(title)
	
	var msg = RichTextLabel.new()
	msg.bbcode_enabled = true
	msg.text = "[center]La tecla [color=yellow]" + key_txt + "[/color] ya está asignada a:\n\n[color=cyan]" + conflicted_label + "[/color]\n\n¿Confirmás el cambio? (La acción anterior quedará vacía).[/center]"
	msg.fit_content = true
	vbox.add_child(msg)
	
	var btn_row = HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 20)
	vbox.add_child(btn_row)
	
	var confirm_btn = Button.new()
	confirm_btn.text = "  CONFIRMAR  "
	confirm_btn.custom_minimum_size = Vector2(120, 40)
	confirm_btn.pressed.connect(_on_conflict_confirm)
	btn_row.add_child(confirm_btn)
	
	var cancel_btn = Button.new()
	cancel_btn.text = "  CANCELAR  "
	cancel_btn.custom_minimum_size = Vector2(120, 40)
	cancel_btn.pressed.connect(_on_conflict_cancel)
	btn_row.add_child(cancel_btn)

func _on_conflict_confirm():
	if _pending_conflict_action == "" or _pending_conflict_event == null:
		return
	var action = _pending_conflict_action
	var event = _pending_conflict_event
	var label = _binding_label
	_pending_conflict_action = ""
	_pending_conflict_event = null
	_close_conflict_modal()
	_finish_rebind(action, event, label)

func _on_conflict_cancel():
	_pending_conflict_action = ""
	_pending_conflict_event = null
	_is_binding = false
	if is_instance_valid(_binding_label):
		_binding_label.text = _get_action_key_text(_binding_action)
		_binding_label.modulate = Color.WHITE
	_close_conflict_modal()

func _close_conflict_modal():
	if is_instance_valid(_conflict_modal):
		_conflict_modal.queue_free()
	_conflict_modal = null

func _rebind_action(action: String, new_event: InputEvent):
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	InputMap.action_erase_events(action)
	InputMap.action_add_event(action, new_event)
	
	# Quitar la misma tecla de las demás acciones (evita que una letra haga 2 funciones)
	if new_event is InputEventKey:
		for other in SettingsManager.default_keys:
			if other == action: continue
			if not InputMap.has_action(other): continue
			for ev in InputMap.action_get_events(other):
				if ev is InputEventKey and ev.physical_keycode == new_event.physical_keycode:
					InputMap.action_erase_events(other)
					break
	
	# v262.10: Autoguardado Inmediato (Evita pérdida si se cierra con ESC)
	SettingsManager.save_settings()
	
	# Actualizar tooltips del HUD (ej: botón Quedarse Quieto)
	var hud = get_tree().get_first_node_in_group("hud")
	if hud and hud.has_method("_update_icon_tooltips"):
		hud._update_icon_tooltips()

func _on_cast_mode_changed(idx: int):
	var player = get_tree().get_first_node_in_group("player")
	if player and player.get("_skill_controller"):
		player._skill_controller.config.cast_mode = idx
	
	if get_node_or_null("/root/SettingsManager"):
		SettingsManager.cast_mode_cache = idx
		SettingsManager.save_settings()

func _on_graphics_quality_changed(idx: int):
	if OS.has_feature("web"):
		return # Web: calidad fija en Baja
	if get_node_or_null("/root/SettingsManager"):
		SettingsManager.graphics_quality = idx
		
		# Ajustar render_scale_3d según preset por defecto por comodidad
		var is_mob = OS.has_feature("mobile") or OS.has_feature("android") or OS.has_feature("ios")
		if is_mob:
			match idx:
				0: SettingsManager.render_scale_3d = 0.35
				1: SettingsManager.render_scale_3d = 0.60
				2: SettingsManager.render_scale_3d = 0.75 # 75% en celulares (~1080p en QHD+) previene sobrecalentamiento manteniendo nitidez total
		else:
			match idx:
				0: SettingsManager.render_scale_3d = 0.30
				1: SettingsManager.render_scale_3d = 0.60
				2: SettingsManager.render_scale_3d = 1.0 # 100% nativo para PC
			
		SettingsManager.save_settings()
		print("[SETTINGS] Calidad gráfica cambiada a: ", idx, " | Escala 3D: ", SettingsManager.render_scale_3d, " (Móvil: ", is_mob, ")")
		
		# Refrescar la UI para reflejar el cambio en los sliders/opciones
		refresh_ui()
		
		# Forzar actualización de luces y viewport del mapa activo o cinemática de Login
		var map_node = get_tree().get_first_node_in_group("map")
		if map_node and map_node.has_method("update_graphics_quality"):
			map_node.update_graphics_quality()
		var vfx_sys = get_node_or_null("/root/VFXSystem")
		if is_instance_valid(vfx_sys) and vfx_sys.has_method("update_login_cinematic_quality"):
			vfx_sys.update_login_cinematic_quality()
		
		# Forzar actualización en vivo de las naves y enemigos existentes
		for ent in get_tree().get_nodes_in_group("entities"):
			if ent.has_method("_setup_3d_visuals"):
				# Limpiar metadata para forzar regeneración sin usar la caché
				ent.set_meta("current_glb", "")
				if ent.is_in_group("enemies") and ent.has_method("_setup_enemy_visuals"):
					ent._setup_enemy_visuals()
				elif (ent.is_in_group("player") or ent.is_in_group("remote_players")) and ent.has_method("_setup_ship_visuals"):
					ent._setup_ship_visuals()

func _on_fps_limit_changed(idx: int):
	var fps = 60
	match idx:
		0: fps = 30
		1: fps = 60
		2: fps = 90
		3: fps = 120
	if get_node_or_null("/root/SettingsManager"):
		SettingsManager.apply_fps_limit(fps)
		SettingsManager.save_settings()

func close():
	SettingsManager.save_settings()
	visible = false
	if get_parent() is CanvasLayer:
		get_parent().visible = false
	closed.emit()

func open(initial_tab: int = -1):
	_setup_ui()
	if initial_tab >= 0:
		var tabs = find_child("*TabContainer*", true, false)
		if tabs and initial_tab < tabs.get_tab_count():
			tabs.current_tab = initial_tab
	visible = true
	if get_parent() is CanvasLayer:
		get_parent().visible = true
	
	# v266.131: Esperar un frame para que Godot calcule el nuevo tamaño mínimo
	await get_tree().process_frame
	_update_size()

# v266.310: Refrescar la UI manteniendo el Tab actual
func refresh_ui():
	var current_tab = 0
	var tabs = find_child("*TabContainer*", true, false)
	if tabs: current_tab = tabs.current_tab
	
	_setup_ui()
	
	tabs = find_child("*TabContainer*", true, false)
	if tabs: tabs.current_tab = current_tab

func _update_size():
	var screen_size = get_viewport_rect().size
	var r_size = Vector2(screen_size.x * 0.85, screen_size.y * 0.85)
	var r_pos = (screen_size - r_size) / 2.0
	
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	
	var panel = get_node_or_null("MainPanel")
	if panel:
		panel.size = r_size
		panel.position = r_pos
		panel.custom_minimum_size = r_size

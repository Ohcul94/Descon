extends Control

# MainHUD.gd (Omni-HUD Coordinator v200.0)

const MinimapScript = preload("res://scripts/ui/Minimap.gd")
const TutorialGuideScript = preload("res://scripts/ui/TutorialGuideUI.gd")
const StatColors = preload("res://scripts/ui/StatColors.gd")

# Referencias a Componentes Principales
@onready var center_stats = $CenterStats
@onready var radar_window = $RadarWindow
@onready var skills_hud = $Skills
@onready var control_bar = get_node_or_null("ControlBar")

# Referencias a Textos y Diagnósticos
@onready var fps_label = $TopLeft/FPS
@onready var ms_label = $TopLeft/MS
@onready var online_label = $TopLeft/ONLINE

var server_time_label: Label = null
var server_date_label: Label = null

var radar_title: Label = null # v243.60: Titulo del Minimapa (Nombre del Sector)
var virtual_joystick = null # Controlado por TouchControls.gd

var _esc_menu: Control = null
var _settings_menu: Control = null
var _bug_report_ui: Control = null
var _support_mailbox_ui: Control = null
var _pvp_status: bool = false
var _blind_overlay: ColorRect = null # v260.90: Efecto de Ceguera (Humo)
var _selected_node_for_editing: Control = null # v266.530: Persistencia de selección para sliders
var is_editing_layout: bool = false
var _editing_slot_index: int = -1 # v266.300: Slot que se está editando
var _layout_backup: Dictionary = {} # Para cancelar cambios
var _visibility_before_editing: Dictionary = {} # Preserva visibilidad exacta activa antes de entrar al editor
var _hud_visibility_initialized: bool = false
var active_slot_index: int = 0 # v266.300: Para mostrar cuál está en uso
var _hud_layouts: Array = [] # v266.130: Almacén de slots (Máx 4)
var is_selecting_trade_target: bool = false # v300.080: Modo selección de trade
var _trade_select_start_time: float = 0.0

var _cooldown_shader: Shader = null
var _last_applied_layout: Dictionary = {}
var _last_applied_config: Dictionary = {}
var _combat_meter: Control = null
var _tutorial_ui = null
var _combat_timer_panel: PanelContainer = null
var _combat_timer_lbl: Label = null
var _combat_timer_bar: ColorRect = null
var _combat_in_combat: bool = false
var _combat_remaining_sec: float = 0.0
var _combat_total_sec: float = 10.0

func _ready():
	add_to_group("hud")
	print("[MainHUD] Inicializando coordinador central modular v200.0")
	
	# Inicializar Reloj del Servidor (Horario de Argentina) en TopLeft
	var top_left = get_node_or_null("TopLeft")
	if top_left:
		var margin_c = MarginContainer.new()
		margin_c.name = "PaddingContainer"
		margin_c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		margin_c.add_theme_constant_override("margin_left", 16)
		margin_c.add_theme_constant_override("margin_top", 12)
		margin_c.add_theme_constant_override("margin_right", 12)
		margin_c.add_theme_constant_override("margin_bottom", 12)
		
		var vbox = VBoxContainer.new()
		vbox.name = "VBox"
		margin_c.add_child(vbox)
		
		var children_to_move = []
		for child in top_left.get_children():
			children_to_move.append(child)
		for child in children_to_move:
			top_left.remove_child(child)
			vbox.add_child(child)
			
		top_left.add_child(margin_c)
		
		var spacer = Control.new()
		spacer.custom_minimum_size.y = 4
		vbox.add_child(spacer)
		
		server_time_label = Label.new()
		server_time_label.name = "ServerTimeLabel"
		server_time_label.add_theme_color_override("font_color", Color(0.0, 0.85, 1.0))
		server_time_label.add_theme_font_size_override("font_size", 14)
		server_time_label.add_theme_constant_override("outline_size", 4)
		server_time_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
		vbox.add_child(server_time_label)
		
		server_date_label = Label.new()
		server_date_label.name = "ServerDateLabel"
		server_date_label.add_theme_color_override("font_color", Color(0.6, 0.8, 0.9, 0.8))
		server_date_label.add_theme_font_size_override("font_size", 13)
		server_date_label.add_theme_constant_override("outline_size", 3)
		server_date_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
		vbox.add_child(server_date_label)

	# v905.1: Click en FPS para abrir diagnóstico (Solo en Dev / Debug Build)
	if is_instance_valid(fps_label) and OS.is_debug_build():
		fps_label.mouse_filter = Control.MOUSE_FILTER_STOP
		fps_label.tooltip_text = "Click o presiona F9 para panel de diagnóstico (Debug)"
		fps_label.gui_input.connect(func(ev):
			if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
				_toggle_perf_diag_panel()
		)
	
	# v302.99: Atajo de Desarrollador para simular móvil en PC
	set_process_input(true)
	
	# COMPONENTIZACIÓN: Inyección Dinámica de Scripts de Componentes
	_inject_components()
	
	if skills_hud and skills_hud.has_method("_ready"):
		skills_hud._ready()
	if control_bar and control_bar.has_method("_ready"):
		control_bar._ready()
	if center_stats:
		center_stats.visible = false
	
	# v210.190: Inyectar HUD Notifier (Paridad con Web)
	_setup_notifier()
	
	# v266.155: Soporte para cambio de resolución en tiempo real
	get_viewport().size_changed.connect(_on_viewport_resize)
	if NetworkManager:
		if not NetworkManager.connection_lost.is_connected(close_all_hud_modals):
			NetworkManager.connection_lost.connect(close_all_hud_modals)

	if SettingsManager and SettingsManager.mobile_mode:
		_setup_mobile_camera_pad()
		_update_icon_state("CamEdit", SettingsManager.mobile_camera_edit_enabled)
	
	# Setup Social Media Camera UI (diferido para no bloquear inicialización de hijos)
	call_deferred("_setup_social_media_camera_ui")
	_setup_combat_timer_badge()
	
	_aggressive_hide(self)
	_update_icon_tooltips()
	
	for child in get_children():
		if child.has_method("toggle_minimize"):
			if not child.minimized.is_connected(_on_minimize_pressed):
				child.minimized.connect(_on_minimize_pressed)
	
	if NetworkManager:
		if not NetworkManager.auth_success.is_connected(_on_server_data_received):
			NetworkManager.auth_success.connect(_on_server_data_received)
		if NetworkManager.current_user_data and not NetworkManager.current_user_data.is_empty():
			_on_server_data_received(NetworkManager.current_user_data)
		NetworkManager.player_updated.connect(_on_server_player_updated)
		NetworkManager.enemy_kill_session.connect(_on_enemy_kill_reward)
		
		# v240.50: Sincronizar Errores de Autorización (Bloqueo de Cambio de Nave, etc)
		if not NetworkManager.auth_error.is_connected(_on_auth_error_notify):
			NetworkManager.auth_error.connect(_on_auth_error_notify)
		
		# v240.90: Sincronía de Mensajes del Servidor (Combat Logs, Info de Juego)
		if not NetworkManager.game_notification.is_connected(_on_game_notification):
			NetworkManager.game_notification.connect(_on_game_notification)
		
		# v260.91: Conexión de Ceguera
		if not NetworkManager.blind_state.is_connected(_on_blind_state):
			NetworkManager.blind_state.connect(_on_blind_state)
		if NetworkManager.has_signal("combat_state_sync") and not NetworkManager.combat_state_sync.is_connected(_on_combat_state_sync):
			NetworkManager.combat_state_sync.connect(_on_combat_state_sync)
		if NetworkManager.has_signal("clear_zone_entities") and not NetworkManager.clear_zone_entities.is_connected(_on_combat_timer_clear):
			NetworkManager.clear_zone_entities.connect(_on_combat_timer_clear)
		if not NetworkManager.connection_lost.is_connected(_on_combat_timer_clear):
			NetworkManager.connection_lost.connect(_on_combat_timer_clear)
		
		_setup_blind_overlay()

		# v300.050: Conexiones de TRADE
		NetworkManager.trade_invitation_received.connect(_on_trade_invitation_received)
		NetworkManager.trade_started.connect(_on_trade_started)

		# Conexiones de Defensa del Altar
		NetworkManager.altar_defense_invitation.connect(_on_altar_defense_invitation)
		NetworkManager.altar_defense_cancelled.connect(_on_altar_defense_cancelled)
		NetworkManager.altar_defense_success.connect(_on_altar_defense_success)

	# v305.95: Aplicar Marcos Sci-Fi (Diseño Aerospace Tactical Glass AAA)
	# CenterStats eliminado del HUD (datos en pestaña Estadísticas del inventario)
	if center_stats:
		center_stats.visible = false
	_apply_sci_fi_frame(radar_window, false, "radar", Color(0.0, 0.82, 0.96, 0.85)) # Minimapa con marco táctico de radar
	
	# v306.10: Aplicar a Panel de Equipo con marco visible
	var party_hud = get_node_or_null("PartyHUD")
	if party_hud: _apply_sci_fi_frame(party_hud, false, "panel", Color(0.0, 0.82, 0.96, 0.85), "ESCUADRÓN")
	if control_bar: _apply_sci_fi_frame(control_bar, true)
	
	# v306.50: Slots de Habilidades sin contenedor/marco exterior (manteniendo edición individual y grupal en layouts)
	if skills_hud:
		for slot in skills_hud.get_children():
			if slot is Control and "Slot" in slot.name:
				_apply_sci_fi_frame(slot, true)
				slot.clip_contents = false
	
	# v305.95: El chat puede tardar un frame en instanciarse
	get_tree().process_frame.connect(func():
		var chats = get_tree().get_nodes_in_group("chat_ui")
		for chat in chats: _apply_sci_fi_frame(chat, false, "panel", Color(0.0, 0.82, 0.96, 0.85), "Chat")
	, CONNECT_ONE_SHOT)

	# v370.4: Inicializar Combat Meter
	_setup_combat_meter()
	if _combat_meter: _apply_sci_fi_frame(_combat_meter, false, "panel", Color(0.0, 0.82, 0.96, 0.85), "Metricas")

	# v266.360: Inicializar visualizador de estados activos
	_setup_status_effects_panel()
	
	# Inicializar target frame
	_setup_target_frame()
	clear_target()

	# v906.0: Precargar el mapa galáctico (PlayerMapUI) al entrar al mundo para que la
	# primera pulsación de M no pague parseo de escena + construcción de UI (tildón).
	_ensure_player_map.call_deferred()

func _inject_components():
	# 1. Componente de Habilidades
	if skills_hud and skills_hud.get_script() != load("res://scripts/systems/SkillsHUD.gd"):
		skills_hud.set_script(load("res://scripts/systems/SkillsHUD.gd"))
		print("[MainHUD] Script SkillsHUD.gd inyectado en $Skills")
	
	# 2. Componente de Controles Táctiles y Joystick
	if control_bar and control_bar.get_script() != load("res://scripts/systems/TouchControls.gd"):
		control_bar.set_script(load("res://scripts/systems/TouchControls.gd"))
		print("[MainHUD] Script TouchControls.gd inyectado en $ControlBar")
		
	# 3. Estadísticas eliminadas del HUD (ya no existe el panel CenterStats)
	
func _on_game_notification(data: Dictionary):
	var msg = data.get("msg", "")
	var type = data.get("type", "info")
	notify(msg, type)

func _on_server_data_received(p_data: Dictionary):
	if p_data.has("gameData"):
		var gd = p_data.gameData
		var layout = gd.get("hudPositions", gd.get("hud_layout", {}))
		var config = gd.get("hudConfig", gd.get("hud_config", {}))
		_hud_layouts = gd.get("hudLayouts", []) # v266.130
		
		# v266.640: Si el layout está vacío (jugador nuevo), aplicar el default de fábrica
		if layout.is_empty():
			_restore_default_layout()
		else:
			_apply_hud_data(layout, config)
		
		# v266.300: Determinar slot activo
		_update_active_slot_index(layout)

func _update_active_slot_index(current_layout: Dictionary):
	if _hud_layouts.is_empty() or current_layout.is_empty(): 
		active_slot_index = -1
		return
		
	for i in range(_hud_layouts.size()):
		var slot = _hud_layouts[i]
		if slot and slot.has("positions") and typeof(slot.positions) == TYPE_DICTIONARY:
			if slot.positions == current_layout:
				active_slot_index = i
				return
	active_slot_index = -1

func _input(event: InputEvent):
	# v905.1: MONITOR DE RENDIMIENTO Y TELEMETRÍA EN TIEMPO REAL (Solo en Dev / Debug Build)
	if OS.is_debug_build() and event is InputEventKey and event.pressed and event.keycode == KEY_F9:
		_toggle_perf_diag_panel()
		get_viewport().set_input_as_handled()
		return

	# v302.99: SIMULADOR DE MÓVIL PARA PC (Atajo F10 — solo en Debug Build)
	if OS.is_debug_build() and event is InputEventKey and event.pressed and event.keycode == KEY_F10:
		if SettingsManager:
			SettingsManager.mobile_mode = !SettingsManager.mobile_mode
			SettingsManager.save_settings()
			if SettingsManager.has_method("_apply_mobile_window_size"):
				SettingsManager._apply_mobile_window_size()
			
			if NetworkManager:
				NetworkManager.logout()
			get_tree().reload_current_scene()
			return

	# Social Media Camera UI Toggle (F7 — solo en Debug Build)
	if OS.is_debug_build() and event is InputEventKey and event.pressed and event.keycode == KEY_F7:
		toggle_social_media_camera_ui()
		get_viewport().set_input_as_handled()
		return

	if not NetworkManager or not NetworkManager.is_logged_in: return

	# v266.120: Atajo de teclado para cerrar edición
	if is_editing_layout and event.is_action_pressed("ui_menu"):
		_restore_layout_backup()
		toggle_hud_editing()
		get_viewport().set_input_as_handled()
		return
		
	# v266.99: Sistema Absoluto de Arrastre por Geometría
	if is_editing_layout:
		if (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT) or event is InputEventScreenTouch:
			if _is_pos_over_priority_ui(event.position, true): return
			
			# v270: Prioridad absoluta al PropertyPanel - si el clic cae sobre él, no interceptar
			var edit_ui_pp = get_node_or_null("EditLayoutUI")
			if edit_ui_pp:
				var pp_check = edit_ui_pp.find_child("PropertyPanel", true, false)
				if pp_check and pp_check.visible and pp_check.get_global_rect().has_point(event.position):
					return # Permitir que Godot procese el clic en sliders/inputs del panel
			
			if event.pressed:
				var clicked_node = null
				var handle = get_node_or_null("SkillsMasterHandle")
				
				# 1. Chequear manija maestra
				if handle and handle.visible and handle.get_global_rect().has_point(event.position):
					clicked_node = skills_hud
				
				# 2. Chequear colisión con las cajas celestes visuales (DragOverlay) del Canvas Layer de Edición
				var edit_container = get_node_or_null("EditLayoutUI")
				if not clicked_node and edit_container:
					var candidates = []
					for child in edit_container.get_children():
						if child.name.begins_with("DragOverlay_") and child.visible:
							if child.get_global_rect().has_point(event.position):
								candidates.append(child)
								
					if candidates.size() > 0:
						# Ordenar por área (de menor a mayor) para dar prioridad absoluta a botones y elementos específicos
						candidates.sort_custom(func(a, b):
							return (a.size.x * a.size.y) < (b.size.x * b.size.y)
						)
						var selected_overlay = candidates[0]
						var hud_id = selected_overlay.name.replace("DragOverlay_", "")
						clicked_node = _get_hud_node(hud_id)
				
				if clicked_node:
					_dragging_node = clicked_node
					_drag_offset = event.position
					_node_start_positions.clear()
					_node_start_positions[clicked_node] = clicked_node.global_position
					
					if clicked_node.name == "Skills":
						for child in clicked_node.get_children():
							if child is Control and child.name != "DragOverlay" and child.top_level:
								_node_start_positions[child] = child.global_position
					
					# v266.500: Mostrar y actualizar Panel de Propiedades
					var edit_ui = get_node_or_null("EditLayoutUI")
					if edit_ui:
						_selected_node_for_editing = clicked_node
						var pp = edit_ui.find_child("PropertyPanel", true, false)
						if pp:
							pp.visible = true
							# v270: Traer PropertyPanel al frente para que reciba input por encima de DragOverlays
							edit_ui.move_child(pp, edit_ui.get_child_count() - 1)
							var t_name = pp.find_child("TargetName", true, false)
							if t_name: t_name.text = clicked_node.name.to_upper()
							
							var s_slider = pp.find_child("ScaleSlider", true, false)
							if s_slider: s_slider.value = clicked_node.scale.x / 2.0
							
							var a_slider = pp.find_child("AlphaSlider", true, false)
							if a_slider: a_slider.value = clicked_node.modulate.a
							
							var s_val = pp.find_child("ScaleVal", true, false)
							if s_val: s_val.text = str(int(clicked_node.scale.x * 100))
							var a_val = pp.find_child("AlphaVal", true, false)
							if a_val: a_val.text = str(int(clicked_node.modulate.a * 100))
							
							var r_row = pp.find_child("RowsRow", true, false)
							if r_row:
								r_row.visible = (clicked_node.name == "ControlBar")
								if clicked_node.name == "ControlBar" and "rows" in clicked_node:
									var r_opt = r_row.find_child("RowsOption", true, false)
									if r_opt:
										var target_idx = 0 if clicked_node.rows == 1 else 1
										r_opt.selected = target_idx
					
					clicked_node.top_level = true
								
					get_viewport().set_input_as_handled()
					return
			else:
				if _dragging_node:
					_sync_all_drag_overlays()
				_dragging_node = null
				
		elif (event is InputEventMouseMotion or event is InputEventScreenDrag) and _dragging_node:
			var delta = event.position - _drag_offset
			
			for node in _node_start_positions.keys():
				if is_instance_valid(node):
					node.global_position = _node_start_positions[node] + delta
					_sync_scifi_frame(node)
			
			if _dragging_node.name == "Skills":
				var handle = get_node_or_null("SkillsMasterHandle")
				if handle: handle.global_position = _node_start_positions[_dragging_node] + delta + Vector2(260, -30)
			
			_sync_all_drag_overlays()
			get_viewport().set_input_as_handled()
			return

	# v300.090: CLIC PARA TRADE (Feedback Pro)
	if is_selecting_trade_target:
		if Time.get_ticks_msec() - _trade_select_start_time < 150:
			return
		if event is InputEventMouseButton and event.pressed:
			if event.button_index == MOUSE_BUTTON_LEFT:
				var target = _get_entity_under_mouse()
				if target:
					var tid = target.get_meta("socket_id") if target.has_meta("socket_id") else (target.get("entity_id") if target.has("entity_id") else target.name)
					NetworkManager.send_event("tradeInvite", tid)
					notify("INVITACIÓN ENVIADA A " + target.name.to_upper(), "info")
				else:
					notify("SELECCIÓN CANCELADA", "warn")
				_cancel_trade_selection()
				get_viewport().set_input_as_handled()
				return
			elif event.button_index == MOUSE_BUTTON_RIGHT:
				_cancel_trade_selection()
				get_viewport().set_input_as_handled()
				return
		elif event.is_action_pressed("ui_cancel") or (event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE):
			_cancel_trade_selection()
			get_viewport().set_input_as_handled()
			return

	# Manejo centralizado de ESCAPE (LIFO por orden de apertura de ventanas y modales)
	var is_esc_press: bool = (
		(event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE)
		or event.is_action_pressed("ui_menu")
		or event.is_action_pressed("ui_cancel")
	)
	if is_esc_press:
		var esc_focus := get_viewport().gui_get_focus_owner()
		# Si el foco está escribiendo en el Chat, soltar el foco del Chat sin cerrar ventanas detrás
		if esc_focus is LineEdit or esc_focus is TextEdit:
			var in_chat := false
			var p_walk: Node = esc_focus
			while is_instance_valid(p_walk):
				if p_walk.is_in_group("chat_ui"):
					in_chat = true
					break
				p_walk = p_walk.get_parent()
			if in_chat:
				esc_focus.release_focus()
				get_viewport().set_input_as_handled()
				return

		if UIWindowManager.try_handle_escape():
			get_viewport().set_input_as_handled()
			return

		if is_instance_valid(_target_entity):
			clear_target()
			get_viewport().set_input_as_handled()
			return

		if event.is_action_pressed("ui_menu") and not (esc_focus is LineEdit or esc_focus is TextEdit):
			toggle_esc_menu()
			get_viewport().set_input_as_handled()
			return

	var ui_nodes = get_tree().get_nodes_in_group("inventory_ui")
	for ui in ui_nodes:
		if ui.visible:
			if event.is_action_pressed("ui_events") or event.is_action_pressed("ui_inventory") or event.is_action_pressed("ui_logistics") or event.is_action_pressed("ui_party") or event.is_action_pressed("ui_housing") or event.is_action_pressed("ui_inspect") or event.is_action_pressed("ui_quests") or event.is_action_pressed("ui_combos") or (event is InputEventKey and (event.keycode == KEY_Y or event.keycode == KEY_L)):
				break
			return

	var focus_node = get_viewport().gui_get_focus_owner()
	if focus_node is LineEdit or focus_node is TextEdit: return
	if is_instance_valid(_settings_menu) and _settings_menu.visible: return

	if event.is_action_pressed("ui_inventory"):
		toggle_player_inventory()
		get_viewport().set_input_as_handled()
		return

	if event.is_action_pressed("ui_logistics"):
		toggle_logistics_menu()
		get_viewport().set_input_as_handled()
		return

	if event.is_action_pressed("ui_menu"):
		toggle_esc_menu()
		get_viewport().set_input_as_handled()
	
	if event.is_action_pressed("ui_party"):
		_on_icon_pressed("Party")
		get_viewport().set_input_as_handled()

	if event.is_action_pressed("ui_events"):
		_on_icon_pressed("Events")
		get_viewport().set_input_as_handled()

	if event.is_action_pressed("ui_housing"):
		toggle_housing_panel()
		get_viewport().set_input_as_handled()

	if event.is_action_pressed("ui_inspect") or (event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_Y):
		toggle_player_inspect()
		get_viewport().set_input_as_handled()
		return

	if event.is_action_pressed("ui_quests") or (event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_L):
		toggle_player_quests()
		get_viewport().set_input_as_handled()
		return

	if event.is_action_pressed("ui_combos"):
		toggle_player_combos()
		get_viewport().set_input_as_handled()
		return

	if event.is_action_pressed("ui_pvp_toggle"):
		var requested_status = !_pvp_status
		if NetworkManager:
			NetworkManager.send_event("togglePvP", requested_status)
		get_viewport().set_input_as_handled()
	
	# Click o toque táctil para targetear entidades (configurable) o deseleccionar al soltar sin arrastrar
	if event is InputEventMouseButton or event is InputEventScreenTouch:
		var is_mouse = event is InputEventMouseButton
		var is_touch = event is InputEventScreenTouch
		var target_btn = MOUSE_BUTTON_LEFT
		if SettingsManager and SettingsManager.get("control_target_btn") == "RMB":
			target_btn = MOUSE_BUTTON_RIGHT
			
		if is_touch or (is_mouse and event.button_index == target_btn):
			if is_editing_layout or is_selecting_trade_target: return
			var p_node = get_tree().get_first_node_in_group("player")
			if is_instance_valid(p_node) and p_node.get("_skill_controller") and p_node._skill_controller.is_aiming: return
			if _settings_menu and _settings_menu.visible: return
			if is_instance_valid(_esc_menu) and _esc_menu.visible: return
			
			# v314.10: Evitar deseleccionar al hacer clic sobre elementos de la interfaz de usuario
			if _is_pos_over_priority_ui(event.position, false): return
			
			if event.pressed:
				_target_pressed = true
				_target_press_pos = event.position
				var target = _find_target_entity(event.position)
				if is_instance_valid(target):
					set_target(target)
					_target_entity_pressed = true
				else:
					_target_entity_pressed = false
			else:
				if _target_pressed:
					_target_pressed = false
					var drag_dist = event.position.distance_to(_target_press_pos)
					# Si se clickeó en el vacío y no se arrastró la cámara (distancia menor a 8px), se deselecciona al soltar
					if not _target_entity_pressed and drag_dist < 8.0:
						clear_target()
	
func _apply_hud_data(layout: Dictionary, config: Dictionary):
	var _screen_size = get_viewport_rect().size
	_last_applied_layout = layout
	if not config.is_empty():
		_last_applied_config = config
	
	# Asegurar que TargetFrame tenga posición aunque no esté en el layout guardado
	if not layout.has("TargetFrame"):
		layout["TargetFrame"] = { "x": 540, "y": 80, "scale": 0.5, "alpha": 1.0 }
	# Asegurar posición para BasicAttackSlot si el layout guardado es previo a este sistema
	if not layout.has("BasicAttackSlot"):
		if layout.has("LaserSlot") and typeof(layout["LaserSlot"]) == TYPE_DICTIONARY:
			var ls_data: Dictionary = layout["LaserSlot"]
			var bs_data: Dictionary = ls_data.duplicate(true)
			bs_data["x"] = float(ls_data.get("x", 364.5)) - 85.0
			layout["BasicAttackSlot"] = bs_data
		else:
			layout["BasicAttackSlot"] = { "x": 279.5, "y": 714, "scale": 0.5, "alpha": 1.0 }
	
	if skills_hud and not is_editing_layout:
		for child in skills_hud.get_children():
			if child is Control and child.name != "DragOverlay":
				child.top_level = false
	for win_id in layout:
		var pos_data = layout[win_id]
		var node = _get_hud_node(win_id)
		if node and typeof(pos_data) == TYPE_DICTIONARY:
			if node.name == "ControlBar" and node.has_method("set_rows"):
				var rows_val = int(pos_data.get("rows", 1))
				node.set_rows(rows_val)
				
			var rx = float(pos_data.get("x", 0.0))
			var ry = float(pos_data.get("y", 0.0))
			
			var sc_val = float(pos_data.get("scale", 0.5))
			var final_sc = sc_val * 2.0
			node.pivot_offset = Vector2.ZERO # ✅ Forzar punto de pivote en (0,0) para alineación de escala perfecta
			node.scale = Vector2(final_sc, final_sc)
			node.modulate.a = float(pos_data.get("alpha", 1.0))

			var is_corner_win = node.name in ["CenterStats", "RadarWindow", "ChatUI", "PartyHUD", "ControlBar", "Skills", "StatusEffects", "TargetFrame", "PortalBtnContainer", "CombatMeter", "TopLeft", "CamTouchPadContainer", "CamEdit"] or "Chat" in node.name or "Party" in node.name
			
			if is_corner_win:
				# v1.45: Emulación de Anclaje Cuadrantal Absoluto (top_level = true) SIN MUTILACIÓN ESCALAR
				node.top_level = true
				node.anchor_left = 0
				node.anchor_top = 0
				node.anchor_right = 0
				node.anchor_bottom = 0
				
				var rs_temp = node.size
				if node.name == "CenterStats": rs_temp = Vector2(250, 140)
				elif node.name == "RadarWindow": rs_temp = Vector2(220, 220)
				elif "Chat" in node.name: rs_temp = Vector2(340, 220)
				elif "Party" in node.name: rs_temp = Vector2(220, 200)
				elif "ControlBar" in node.name:
					rs_temp = Vector2(340, 45)
				elif node.name == "Skills": rs_temp = Vector2(660, 65)
				elif node.name == "StatusEffects": rs_temp = Vector2(500, 55)
				elif node.name == "TargetFrame": rs_temp = Vector2(200, 65)
				elif node.name == "PortalBtnContainer": rs_temp = Vector2(80, 80)
				elif node.name == "CombatMeter": rs_temp = Vector2(350, 220)
				elif node.name == "TopLeft": rs_temp = Vector2(180, 120)
				elif node.name == "CamTouchPadContainer" or node.name == "CamEdit": rs_temp = Vector2(190, 240)
				elif rs_temp.x <= 0: rs_temp = node.get_combined_minimum_size()
				if rs_temp.x <= 0: rs_temp = Vector2(100, 100)
				
				var base_w = rs_temp.x
				var base_h = rs_temp.y
				
				var godot_visual_w = rs_temp.x * final_sc
				var godot_visual_h = rs_temp.y * final_sc
				
				var original_w = 1280.0
				var original_h = 800.0
				var f_pos = Vector2.ZERO
				
				# X: Alineación inteligente de 3 vías (Izquierda, Centro, Derecha) - Escalable
				var left_thresh_x = original_w / 3.0
				var right_thresh_x = original_w * 2.0 / 3.0
				var cx = rx + (base_w / 2.0)
				
				var align_x = str(pos_data.get("align_x", ""))
				if align_x == "":
					if cx < left_thresh_x: align_x = "left"
					elif cx > right_thresh_x: align_x = "right"
					else: align_x = "center"
					
				if align_x == "left":
					# 1. Alineado a la izquierda
					f_pos.x = rx
				elif align_x == "right":
					# 2. Alineado a la derecha
					var margin_right = float(pos_data.get("margin_right", original_w - (rx + base_w)))
					if margin_right < 0: margin_right = 0
					f_pos.x = _screen_size.x - godot_visual_w - margin_right
				else:
					# 3. Alineado al centro
					var offset_x = float(pos_data.get("offset_x", cx - (original_w / 2.0)))
					f_pos.x = (_screen_size.x / 2.0) + offset_x - (godot_visual_w / 2.0)
					
				# Y: Alineación inteligente de 3 vías (Arriba, Centro, Abajo) - Escalable
				var top_thresh_y = original_h / 3.0
				var bottom_thresh_y = original_h * 2.0 / 3.0
				var cy = ry + (base_h / 2.0)
				
				var align_y = str(pos_data.get("align_y", ""))
				if align_y == "":
					if cy < top_thresh_y: align_y = "top"
					elif cy > bottom_thresh_y: align_y = "bottom"
					else: align_y = "center"
					
				if align_y == "top":
					# 1. Alineado arriba
					f_pos.y = ry
				elif align_y == "bottom":
					# 2. Alineado abajo
					var margin_bottom = float(pos_data.get("margin_bottom", original_h - (ry + base_h)))
					if margin_bottom < 0: margin_bottom = 0
					f_pos.y = _screen_size.y - godot_visual_h - margin_bottom
				else:
					# 3. Alineado al centro
					var offset_y = float(pos_data.get("offset_y", cy - (original_h / 2.0)))
					f_pos.y = (_screen_size.y / 2.0) + offset_y - (godot_visual_h / 2.0)
					
				node.global_position = f_pos
				_sync_scifi_frame(node)
			else:
				# v1.31: Matemática Proporcional para Slots huérfanos/desacoplados
				var is_detached = bool(pos_data.get("detached", false))
				if is_detached:
					node.top_level = true
					var scale_x = _screen_size.x / 1280.0
					var scale_y = _screen_size.y / 800.0
					var final_pos = Vector2(rx * scale_x, ry * scale_y)
					
					var rs_temp = node.size
					if "Slot" in node.name or node.name in ["Util1", "Util2", "Def", "Cur"]: rs_temp = Vector2(65, 65)
					elif rs_temp.x <= 0: rs_temp = node.get_combined_minimum_size()
					if rs_temp.x <= 0: rs_temp = Vector2(100, 100)
					
					var ns_temp = rs_temp * node.scale
					final_pos.x = clamp(final_pos.x, 0, _screen_size.x - ns_temp.x)
					final_pos.y = clamp(final_pos.y, 0, _screen_size.y - ns_temp.y)
					node.global_position = final_pos
					_sync_scifi_frame(node)
				else:
					node.top_level = false
	
	# v531.3: Control de Visibilidad independiente del Layout
	# Los layouts cambian posiciones/escala, NO determinan qué ventanas están activas.
	var _default_wins = ["RadarWindow", "ChatUI", "PartyHUD", "ControlBar", "StatusEffects", "TargetFrame", "PortalBtnContainer", "CombatMeter", "TopLeft", "Skills"]
	if SettingsManager and SettingsManager.mobile_mode:
		_default_wins.append("CamEdit")
		
	if not config.is_empty():
		_hud_visibility_initialized = true
		for win_id in config:
			var node = _get_hud_node(win_id)
			if node:
				node.visible = bool(config[win_id])
				_update_icon_state(win_id, node.visible)
		# v901.0: Paneles aún sin config guardada => visibles por defecto (checkeados en la lista 👁️)
		for win_id in _default_wins:
			if config.has(win_id) or win_id == "CamEdit":
				continue # CamEdit tiene 3 estados y lo gobierna SettingsManager
			var def_node = _get_hud_node(win_id)
			if def_node:
				def_node.visible = true
				_update_icon_state(win_id, true)
		# CenterStats oculto definitivamente — datos ahora en pestaña Estadísticas
		if center_stats:
			center_stats.visible = false
	elif not _hud_visibility_initialized:
		# Fallback exclusivo para primer inicio de jugador nuevo sin preferencias previas
		_hud_visibility_initialized = true
		for win_id in _default_wins:
			var n = _get_hud_node(win_id)
			if n and not n.visible:
				n.visible = true
				_update_icon_state(win_id, n.visible)

func _on_viewport_resize():
	if not _last_applied_layout.is_empty():
		_apply_hud_data(_last_applied_layout, _last_applied_config)
	elif is_instance_valid(NetworkManager):
		var data = NetworkManager.current_user_data
		if typeof(data) == TYPE_DICTIONARY and data.has("hud_layout"):
			_apply_hud_data(data["hud_layout"], data.get("hud_config", {}))
			
	var cam_pad = get_node_or_null("CamTouchPadContainer")
	if cam_pad:
		var screen_s = get_viewport_rect().size
		cam_pad.position = Vector2(screen_s.x - 210, (screen_s.y / 2.0) - 115)

var _cached_hud_player: Node = null
var _hud_stats_throttle: float = 0.5

func _process(_delta):
	_update_combat_timer_badge(_delta)
	# Trade Highlight visual feedback
	if is_selecting_trade_target:
		var target = _get_entity_under_mouse()
		for p in get_tree().get_nodes_in_group("remote_players"):
			if is_instance_valid(p):
				if p == target:
					p.modulate = Color(2.5, 2.5, 0.5) # Pintar de color amarillo/dorado brillante estilo skill
					p.scale = p.scale.lerp(Vector2(1.15, 1.15), 0.1)
				else:
					p.modulate = Color.WHITE
					p.scale = p.scale.lerp(Vector2.ONE, 0.1)

	if not is_instance_valid(_cached_hud_player):
		_cached_hud_player = get_tree().get_first_node_in_group("player")
	var p_node = _cached_hud_player
	if not is_instance_valid(p_node) or p_node.get("is_dead") or p_node.get("entity_id") == "" or not NetworkManager.is_logged_in:
		visible = false
		return
	else:
		visible = true
	
	if OS.is_debug_build(): _update_perf_diag(_delta)

	# Throttle de labels de telemetría/reloj (cada 0.5s en vez de 60 veces/seg)
	_hud_stats_throttle += _delta
	if _hud_stats_throttle >= 0.5:
		_hud_stats_throttle = 0.0
		if fps_label: fps_label.text = "FPS: " + str(Engine.get_frames_per_second())
		if ms_label: ms_label.text = "MS: " + str(NetworkManager.current_ms)
		if is_instance_valid(online_label):
			online_label.text = "ONLINE: " + str(NetworkManager.online_count)

		# Actualizar Reloj del Servidor (Horario de Argentina UTC-3)
		if is_instance_valid(server_time_label) or is_instance_valid(server_date_label):
			var server_time_ms = NetworkManager.get_secure_server_time_ms()
			var argentina_time_sec = int((server_time_ms - 3 * 3600 * 1000) / 1000.0)
			var datetime = Time.get_datetime_dict_from_unix_time(argentina_time_sec)
			
			if is_instance_valid(server_time_label):
				server_time_label.text = "%02d:%02d" % [datetime["hour"], datetime["minute"]]
				
			if is_instance_valid(server_date_label):
				var short_year = datetime["year"] % 100
				server_date_label.text = "%02d/%02d/%02d" % [datetime["day"], datetime["month"], short_year]

	# v266.360: Actualizar UI de estados activos
	_update_status_effects_ui()
	
	# Rotar lentamente el contenedor de previsualización 3D del target en la UI
	if is_instance_valid(_target_model_holder) and _target_model_holder.get_child_count() > 0:
		_target_model_holder.rotate_y(_delta * 0.4)
	
	# Actualizar target frame
	_update_target_frame()
	
	# v325.2: Sincronizar todos los overlays de arrastre si estamos editando el layout
	if is_editing_layout:
		_sync_all_drag_overlays()
	
	# Sincronizar marcos SciFi de contenedores (CombatMeter, CenterStats, etc.)
	# Necesario porque cambiar scale no dispara resized/item_rect_changed en Godot
	_sync_all_scifi_frames()

func _on_minimize_pressed(id: String):
	var node = _get_hud_node(id)
	if node:
		node.visible = false
		_update_icon_state(id, false)
		# v531.2: Persistir visibilidad (si estaba abierta y la cerraste, recordar cerrada)
		_persist_hud_visibility()

func _on_icon_pressed(id: String):
	if id == "Stats":
		toggle_player_stats()
		return

	if id == "CamEdit":
		if SettingsManager and SettingsManager.mobile_mode:
			var current_state = int(SettingsManager.mobile_camera_edit_enabled)
			var next_state = (current_state + 1) % 3
			SettingsManager.mobile_camera_edit_enabled = next_state
			SettingsManager.save_settings()
			
			match next_state:
				0:
					notify("CÁMARA: FIJA", "success")
				1:
					notify("CÁMARA: LIBRE EDITABLE", "info")
				2:
					notify("CÁMARA: LIBRE BLOQUEADA", "warn")
			
			var map_node = get_tree().get_first_node_in_group("map")
			if map_node and map_node.has_method("_on_mobile_camera_edit_toggled"):
				map_node._on_mobile_camera_edit_toggled(next_state)
				
			_update_icon_state("CamEdit", next_state)
		return

	if id == "Events":
		toggle_events_panel()
		if is_instance_valid(_events_panel):
			_update_icon_state("Events", _events_panel.visible)
		return
		
	if id == "Housing":
		toggle_housing_panel()
		return
		
	if id == "Stay":
		var player = get_tree().get_first_node_in_group("player")
		if is_instance_valid(player) and player.has_method("stay_still"):
			player.stay_still()
		notify_tutorial_event("player_stop")
		return

	if id == "Inventory":
		toggle_player_inventory()
		return

	if id == "Map":
		toggle_player_map()
		return

	if id == "Talents":
		toggle_player_talents()
		return

	if id == "Combos":
		toggle_player_combos()
		return

	if id == "Clan":
		toggle_player_clan()
		return

	if id == "Party" or id == "Squad":
		toggle_player_party()
		return

	if id == "Inspect":
		toggle_player_inspect()
		return

	if id == "Quests" or id == "Misiones":
		toggle_player_quests()
		return

	if id == "Logistics":
		toggle_logistics_menu()
		return

	if id == "EscMenu":
		toggle_esc_menu()
		if is_instance_valid(_esc_menu):
			_update_icon_state("EscMenu", _esc_menu.visible)
		return
		
	var node = _get_hud_node(id)
	if node:
		if node.has_method("toggle"):
			node.toggle()
		else:
			node.visible = !node.visible
		_update_icon_state(id, node.visible)
		# v531.2: Persistir visibilidad para recordar si estaba abierta/cerrada al próximo login (cualquier ventana HUD)
		_persist_hud_visibility()

# v531.2: Guardar visibilidad de todas las ventanas HUD en el servidor (hudConfig) para recordar estado abierto/cerrado
# Se llama tras cada toggle/minimize. No interfiere con posiciones (hudPositions).
func _persist_hud_visibility():
	if is_editing_layout:
		return # No persistir estado ficticio del editor (todas forzadas visibles)
	var wins = ["RadarWindow", "ChatUI", "PartyHUD", "ControlBar", "StatusEffects", "TargetFrame", "PortalBtnContainer", "CombatMeter", "TopLeft", "Skills"]
	if SettingsManager and SettingsManager.mobile_mode:
		wins.append("CamEdit")
	var config = {}
	for win_id in wins:
		var n = _get_hud_node(win_id)
		if n:
			config[win_id] = n.visible
	# Actualizar cache local y respaldo para resize
	_last_applied_config = config
	if NetworkManager and NetworkManager.network_connected:
		NetworkManager.current_user_data["hudConfig"] = config
		NetworkManager.current_user_data["hud_config"] = config
		NetworkManager.send_event("saveHudLayout", {"config": config})

func _get_hud_node(id: String):
	var real_id = id
	if id == "Chat": real_id = "ChatUI"
	if id == "Stats": real_id = "CenterStats"  # Legacy mapping, no longer used for icon press
	if id == "Squad" or id == "Party": real_id = "PartyHUD"
	if id == "SkillsContainer": real_id = "Skills"
	if id == "Status" or id == "StatusEffects": real_id = "StatusEffects"
	if id == "PortalBtnContainer": real_id = "PortalBtnContainer"
	if id == "BattlePass": real_id = "PaseBatalla"
	if id == "CamEdit" or id == "CamTouchPadContainer": real_id = "CamTouchPadContainer"
	if id == "TargetFrame": real_id = "TargetFrame"
	if id == "CombatMeter": real_id = "CombatMeter"
	
	var node = get_node_or_null(real_id)
	
	if not node and skills_hud:
		node = skills_hud.get_node_or_null(id)
	
	if not node and get_parent():
		node = get_parent().get_node_or_null(real_id)
		
	if not node:
		var all_hud = get_tree().get_nodes_in_group("hud")
		if all_hud.size() > 0:
			node = all_hud[0].find_child(real_id, true, false)
			
	if not node and get_tree():
		node = get_tree().root.find_child(real_id, true, false)
			
	return node

func _update_icon_state(id: String, state_val: Variant):
	if id == "CamEdit" or id == "CamTouchPadContainer":
		# v302.140: Activar/Ocultar el Control Flotante AAA de Cámara Libre en Celular
		var cam_pad = get_node_or_null("CamTouchPadContainer")
		if cam_pad:
			var is_mob = SettingsManager.mobile_mode if SettingsManager else false
			cam_pad.visible = (int(state_val) == 1) and is_mob
		
		# Actualizar el icono en la barra de controles táctiles
		var icon = null
		if control_bar:
			icon = control_bar.find_child("IconCamEdit", true, false)
		if not icon:
			icon = find_child("IconCamEdit", true, false)
		if icon:
			match int(state_val):
				0:
					icon.text = "🎥"
					icon.modulate = Color(0.4, 0.4, 0.4, 0.6)
				1:
					icon.text = "🎥"
					icon.modulate = Color.WHITE
				2:
					icon.text = "🔒"
					icon.modulate = Color(1.0, 0.85, 0.2)
		return
	var is_active = bool(state_val)
	if control_bar:
		var icon = control_bar.get_node_or_null("Icon" + id)
		if icon: icon.modulate = Color.WHITE if is_active else Color(0.4, 0.4, 0.4, 0.6)

func _aggressive_hide(node):
	for child in node.get_children():
		if child is Button:
			if child.text == "-" or child.name == "MinBtn":
				child.visible = false; child.queue_free()
		if child is Label:
			var t = child.text.to_upper()
			if "SISTEMA" in t or "RECON" in t:
				radar_title = child
				child.text = "LOCALIZANDO..."

func set_map_name(p_name: String):
	if is_instance_valid(radar_title):
		radar_title.text = p_name.to_upper()
	elif is_instance_valid(radar_window):
		for child in radar_window.get_children():
			if child is Label:
				var t = child.text.to_upper()
				if "SISTEMA" in t or "RECON" in t or "LOCALIZANDO" in t:
					radar_title = child
					child.text = p_name.to_upper()
					break

# --- SISTEMA HUD NOTIFIER v210.190 ---
var _notifier_container: VBoxContainer = null

func _setup_notifier():
	var layer = CanvasLayer.new()
	layer.name = "HUD_Notifier_Layer"
	layer.layer = 220 # Capa súper elevada para dibujar arriba de todos los paneles y modales
	add_child(layer)
	
	_notifier_container = VBoxContainer.new()
	_notifier_container.name = "HUD_Notifier"
	_notifier_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_notifier_container.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 20)
	_notifier_container.offset_top = 60 
	_notifier_container.grow_horizontal = Control.GROW_DIRECTION_BOTH 
	_notifier_container.grow_vertical = Control.GROW_DIRECTION_END  
	_notifier_container.alignment = BoxContainer.ALIGNMENT_BEGIN
	layer.add_child(_notifier_container)

func notify(msg: String, type: String = "info"):
	if not _notifier_container: return
	
	var existing = null
	for child in _notifier_container.get_children():
		if child.get_meta("raw_msg", "") == msg:
			existing = child; break
		
		if "RECOMPENSA" in msg and "RECOMPENSA" in child.get_meta("raw_msg", ""):
			var units = ["EXP", "HUBS", "OHCU"]
			for u in units:
				if u in msg and u in child.get_meta("raw_msg", ""):
					existing = child; break
			if existing: break

	if existing:
		var old_msg = existing.get_meta("raw_msg", "")
		if "RECOMPENSA" in msg and "RECOMPENSA" in old_msg:
			var regex = RegEx.new()
			regex.compile("\\+([\\d\\.]+)")
			var m1 = regex.search(old_msg)
			var m2 = regex.search(msg)
			if m1 and m2:
				var val1 = float(m1.get_string(1).replace(".", ""))
				var val2 = float(m2.get_string(1).replace(".", ""))
				var unit = "EXP"
				if "HUBS" in msg: unit = "HUBS"
				elif "OHCU" in msg: unit = "OHCU"
				
				var new_total = val1 + val2
				var new_msg = "RECOMPENSA: +" + _format_val(new_total) + " " + unit
				existing.text = new_msg
				existing.set_meta("raw_msg", new_msg)
				_animate_notification(existing, true)
				return
		
		var count = existing.get_meta("count", 1) + 1
		existing.set_meta("count", count)
		existing.text = msg + " x" + str(count)
		_animate_notification(existing, true)
		return

	if _notifier_container.get_child_count() >= 5:
		var first = _notifier_container.get_child(0)
		if is_instance_valid(first): first.queue_free()

	var label = Label.new()
	label.text = msg
	label.set_meta("raw_msg", msg)
	label.set_meta("count", 1)
	
	var font_size = 10
	if type == "admin_notification":
		font_size = 20
	label.add_theme_font_size_override("font_size", font_size)
	
	var sb = StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0.7)
	sb.border_width_right = 3
	sb.content_margin_left = 12
	sb.content_margin_right = 8
	sb.content_margin_top = 3
	sb.content_margin_bottom = 3
	
	match type:
		"error": sb.border_color = StatColors.NEGATIVE
		"warn": sb.border_color = StatColors.WARNING
		"success": sb.border_color = StatColors.POSITIVE
		"exp": sb.border_color = StatColors.EXP_TEXT
		"hubs": sb.border_color = StatColors.HUBS
		"ohcu": sb.border_color = StatColors.OHCU
		"info": sb.border_color = StatColors.UI_ACCENT
		"whisper": sb.border_color = Color.from_string("#c084fc", Color.VIOLET)
		"admin_notification": sb.border_color = Color.from_string("#bc13fe", Color.PURPLE)
		_: sb.border_color = StatColors.UI_ACCENT
	
	label.add_theme_stylebox_override("normal", sb)
	label.modulate = sb.border_color
	
	_notifier_container.add_child(label)
	_animate_notification(label)

func _animate_notification(node: Label, is_update: bool = false):
	var tw = create_tween().set_parallel(true)
	if not is_update:
		node.modulate.a = 0
		node.scale = Vector2(0.8, 0.8) 
		tw.tween_property(node, "modulate:a", 1.0, 0.2)
		tw.tween_property(node, "scale", Vector2(1.0, 1.0), 0.2)
	else:
		tw.tween_property(node, "scale", Vector2(1.1, 1.1), 0.1)
		tw.chain().tween_property(node, "scale", Vector2(1.0, 1.0), 0.1)
	
	var wait_tw = create_tween()
	wait_tw.tween_interval(4.0)
	wait_tw.tween_property(node, "modulate:a", 0.0, 0.5)
	wait_tw.finished.connect(node.queue_free)

func _format_val(v):
	var s = str(int(v))
	var r = ""
	var c = 0
	for i in range(s.length()-1,-1,-1):
		r = s[i] + r
		c += 1
		if c == 3 and i != 0:
			r = "." + r
			c = 0
	return r

# --- MENÚ ESC v220.85 ---
func toggle_esc_menu():
	if _esc_menu and _esc_menu.visible:
		_close_esc_menu()
		if is_editing_layout: toggle_hud_editing()
		return
	
	if not _esc_menu:
		_create_esc_menu()
	
	_esc_menu.visible = true
	_esc_menu.reset_size()
	_esc_menu.global_position = (get_viewport_rect().size - _esc_menu.size) / 2.0
	_update_icon_state("EscMenu", true)
	UIWindowManager.register_open(_esc_menu, _close_esc_menu)

func _get_default_positions() -> Dictionary:
	var default_layout = {
		"ChatUI":          { "x": 12,    "y": 545,   "scale": 0.5, "alpha": 1.0 },
		"RadarWindow":     { "x": 1066,  "y": 564,   "scale": 0.5, "alpha": 1.0 },
		"SkillsContainer": { "x": 101,   "y": 684,   "scale": 0.5, "alpha": 1.0 },
		"BasicAttackSlot": { "x": 279.5, "y": 714,   "scale": 0.5, "alpha": 1.0 },
		"LaserSlot":       { "x": 364.5, "y": 714,   "scale": 0.5, "alpha": 1.0 },
		"MissileSlot":     { "x": 449.5, "y": 714,   "scale": 0.5, "alpha": 1.0 },
		"MineSlot":        { "x": 534.5, "y": 714,   "scale": 0.5, "alpha": 1.0 },
		"Sphere1Slot":     { "x": 619.5, "y": 714,   "scale": 0.5, "alpha": 1.0 },
		"Sphere2Slot":     { "x": 704.5, "y": 714,   "scale": 0.5, "alpha": 1.0 },
		"Sphere3Slot":     { "x": 789.5, "y": 714,   "scale": 0.5, "alpha": 1.0 },
		"Sphere4Slot":     { "x": 874.5, "y": 714,   "scale": 0.5, "alpha": 1.0 },
		"PartyHUD":        { "x": 10,    "y": 120,   "scale": 0.5, "alpha": 1.0 },
		"ControlBar":      { "x": 10,    "y": 745,   "scale": 0.5, "alpha": 1.0, "rows": 2 },
		"StatusEffects":   { "x": 390,   "y": 620,   "scale": 0.5, "alpha": 1.0 },
		"TargetFrame":     { "x": 540,   "y": 80,    "scale": 0.5, "alpha": 1.0 },
		"PortalBtnContainer": { "x": 540, "y": 610, "scale": 0.5, "alpha": 1.0 },
		"CamTouchPadContainer": { "x": 1060, "y": 250,   "scale": 0.5, "alpha": 1.0 },
		"CombatMeter":         { "x": 940,  "y": 180,   "scale": 0.5, "alpha": 1.0 },
		"TopLeft":             { "x": 10,   "y": 10,    "scale": 0.5, "alpha": 1.0 },
	}
	
	if NetworkManager and NetworkManager.current_user_data.has("adminConfig"):
		var admin_cfg = NetworkManager.current_user_data.adminConfig
		if admin_cfg.has("pilotConfig") and admin_cfg.pilotConfig.has("defaultLayout"):
			var server_layout = admin_cfg.pilotConfig.defaultLayout
			for key in server_layout:
				if server_layout[key] != null and typeof(server_layout[key]) == TYPE_DICTIONARY:
					default_layout[key] = server_layout[key]
	return default_layout

func _restore_default_layout():
	if not is_editing_layout:
		active_slot_index = -1
		if NetworkManager:
			NetworkManager.send_event("saveHudLayout", { "positions": {} })
	
	var default_layout = _get_default_positions()
	var default_config = {
		"RadarWindow": true, "ChatUI": true, "PartyHUD": true,
		"ControlBar": true, "StatusEffects": true, "TargetFrame": true,
		"PortalBtnContainer": true, "CombatMeter": true, "TopLeft": true
	}
	_apply_hud_data(default_layout, default_config)
	
	var editor_ui = get_node_or_null("EditLayoutUI")
	if editor_ui:
		var pp = editor_ui.find_child("PropertyPanel", true, false)
		if pp:
			var s_slider = pp.find_child("ScaleSlider", true, false)
			if s_slider: s_slider.value = 0.5
			var a_slider = pp.find_child("AlphaSlider", true, false)
			if a_slider: a_slider.value = 1.0

	print("[MainHUD] Layout de fábrica restaurado.")
	
	if is_editing_layout:
		await get_tree().process_frame
		for win_id in ["Skills", "RadarWindow", "ChatUI"]:
			var win = _get_hud_node(win_id)
			if win:
				var gp = win.global_position
				win.top_level = true
				win.global_position = gp
		
		var handle = get_node_or_null("SkillsMasterHandle")
		if handle and skills_hud:
			handle.global_position = skills_hud.global_position + Vector2(260, -30)

func _create_esc_menu():
	var forged = preload("res://scripts/ui/ForgedUIStyle.gd")
	var canvas = CanvasLayer.new()
	canvas.name = "EscCanvas"
	canvas.layer = 100
	add_child(canvas)
	
	_esc_menu = PanelContainer.new()
	_esc_menu.name = "EscMenu"
	_esc_menu.theme = forged.get_theme()
	_esc_menu.custom_minimum_size = Vector2(280, 0)
	_esc_menu.mouse_filter = Control.MOUSE_FILTER_STOP
	forged.apply_forged_chrome(_esc_menu, true, false)
	canvas.add_child(_esc_menu)
	
	var outer_vbox = VBoxContainer.new()
	outer_vbox.add_theme_constant_override("separation", 0)
	_esc_menu.add_child(outer_vbox)
	
	# Cabecera unificada forjada: [Ícono] + [MENÚ DE SISTEMA] + [X]
	var header_bar = PanelContainer.new()
	header_bar.name = "HeaderBar"
	header_bar.mouse_filter = Control.MOUSE_FILTER_STOP
	forged.bind_forged_header_feedback(header_bar)
	outer_vbox.add_child(header_bar)
	
	var hdr_hbox = HBoxContainer.new()
	hdr_hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hdr_hbox.add_theme_constant_override("separation", 8)
	header_bar.add_child(hdr_hbox)
	
	var hdr_ico = forged.make_header_icon("EscMenu", 18.0)
	hdr_hbox.add_child(hdr_ico)
	
	var title = Label.new()
	title.text = "MENÚ DE SISTEMA"
	title.theme_type_variation = &"ForgedTitle"
	title.add_theme_font_size_override("font_size", 14)
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hdr_hbox.add_child(title)
	
	var x_btn = forged.make_close_button(func():
		_close_esc_menu()
	, 22.0, "Cerrar (ESC)")
	hdr_hbox.add_child(x_btn)
	
	# Arrastre desde la cabecera
	header_bar.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
			if ev.pressed:
				header_bar.set_meta("esc_drag_active", true)
				header_bar.set_meta("esc_drag_offset", _esc_menu.global_position - _esc_menu.get_global_mouse_position())
			else:
				header_bar.set_meta("esc_drag_active", false)
			header_bar.accept_event()
		elif ev is InputEventMouseMotion and bool(header_bar.get_meta("esc_drag_active", false)):
			var vp_sz: Vector2 = _esc_menu.get_viewport_rect().size
			var off: Vector2 = header_bar.get_meta("esc_drag_offset", Vector2.ZERO)
			var tgt: Vector2 = _esc_menu.get_global_mouse_position() + off
			tgt.x = clampf(tgt.x, 0.0, maxf(0.0, vp_sz.x - _esc_menu.size.x))
			tgt.y = clampf(tgt.y, 0.0, maxf(0.0, vp_sz.y - _esc_menu.size.y))
			_esc_menu.global_position = tgt
			header_bar.accept_event()
	)
	
	var body_margin = MarginContainer.new()
	body_margin.add_theme_constant_override("margin_left", 16)
	body_margin.add_theme_constant_override("margin_right", 16)
	body_margin.add_theme_constant_override("margin_top", 14)
	body_margin.add_theme_constant_override("margin_bottom", 16)
	outer_vbox.add_child(body_margin)
	
	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	body_margin.add_child(vbox)
	
	var make_esc_btn := func(label_txt: String, col_accent: Color = Color(0, 0, 0, 0), is_danger: bool = false) -> Button:
		var b = Button.new()
		b.text = label_txt
		b.custom_minimum_size = Vector2(0, 32)
		b.focus_mode = Control.FOCUS_NONE
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		b.add_theme_font_size_override("font_size", 13)
		if is_danger:
			var sb_n = StyleBoxFlat.new()
			sb_n.bg_color = forged.DANGER_BG
			sb_n.border_color = forged.DANGER_BORDER
			sb_n.set_border_width_all(1)
			sb_n.set_corner_radius_all(3)
			var sb_h = sb_n.duplicate()
			sb_h.bg_color = forged.DANGER_BG.lightened(0.18)
			sb_h.border_color = forged.DANGER_TEXT
			b.add_theme_stylebox_override("normal", sb_n)
			b.add_theme_stylebox_override("hover", sb_h)
			b.add_theme_stylebox_override("pressed", sb_h)
			b.add_theme_color_override("font_color", forged.DANGER_TEXT)
			b.add_theme_color_override("font_hover_color", Color(1.0, 0.72, 0.68, 1.0))
		elif col_accent.a > 0.0:
			b.add_theme_color_override("font_color", col_accent)
		return b
	
	var config_btn: Button = make_esc_btn.call("CONFIGURACIONES")
	config_btn.pressed.connect(func():
		_close_esc_menu()
		_open_settings()
	)
	vbox.add_child(config_btn)
	
	var trade_btn: Button = make_esc_btn.call("INVITAR A COMERCIAR (CLIC)")
	trade_btn.pressed.connect(_on_esc_trade_pressed)
	vbox.add_child(trade_btn)
	
	var bug_btn: Button = make_esc_btn.call("REPORTAR BUGS")
	bug_btn.name = "BugReportButton"
	bug_btn.pressed.connect(_open_bug_report)
	vbox.add_child(bug_btn)
	
	var mail_btn: Button = make_esc_btn.call("BUZÓN DE SOPORTE")
	mail_btn.name = "SupportMailboxButton"
	mail_btn.pressed.connect(_open_support_mailbox)
	vbox.add_child(mail_btn)

	var allow_replay := true
	var constants = get_node_or_null("/root/Constants")
	if is_instance_valid(constants) and "TUTORIAL_CONFIG" in constants and typeof(constants.TUTORIAL_CONFIG) == TYPE_DICTIONARY:
		allow_replay = bool(constants.TUTORIAL_CONFIG.get("allowReplayFromMenu", true))
	if allow_replay:
		var tut_btn: Button = make_esc_btn.call("GUÍA / TUTORIAL")
		tut_btn.name = "TutorialReplayButton"
		tut_btn.pressed.connect(_on_esc_tutorial_pressed)
		vbox.add_child(tut_btn)
	
	var sep = HSeparator.new()
	vbox.add_child(sep)
	
	var logout_btn: Button = make_esc_btn.call("CERRAR SESIÓN", Color(0, 0, 0, 0), true)
	logout_btn.pressed.connect(func():
		if NetworkManager:
			NetworkManager.logout()
		_close_esc_menu()
		var vfx = get_node_or_null("/root/VFXSystem")
		if vfx and vfx.has_method("start_login_cinematic"):
			vfx.start_login_cinematic()
	)
	vbox.add_child(logout_btn)
	
	var close_btn: Button = make_esc_btn.call("VOLVER AL JUEGO", forged.TEXT_TITLE)
	close_btn.pressed.connect(func():
		_close_esc_menu()
	)
	vbox.add_child(close_btn)
	
	_esc_menu.size = _esc_menu.get_combined_minimum_size()
	
func set_pvp_status(enabled: bool):
	_on_server_player_updated({"id": NetworkManager.my_socket_id, "pvpEnabled": enabled})

func _on_server_player_updated(data: Dictionary):
	if not data.has("id"): return
	
	var my_id = NetworkManager.my_socket_id if NetworkManager else ""
	var is_local = (str(data.id) == str(my_id))
	
	if is_local:
		if data.has("pvpEnabled"):
			var old_status = _pvp_status
			_pvp_status = data.pvpEnabled
			
			if is_instance_valid(_esc_menu):
				var pvp_btn = _esc_menu.find_child("PvPButton", true, false)
				if is_instance_valid(pvp_btn):
					pvp_btn.text = "MODO COMBATE: " + ("ACTIVO" if _pvp_status else "SEGURO")
					pvp_btn.modulate = Color.RED if _pvp_status else Color.GREEN
			
			if old_status != _pvp_status:
				notify("Modo Combate: " + ("Activado" if _pvp_status else "Desactivado"), "success")
	
	for entity in get_tree().get_nodes_in_group("entities"):
		if str(entity.entity_id) == str(data.id):
			if data.has("pvpEnabled"):
				entity.pvp_status = data.pvpEnabled
				if entity.name_tag:
					entity.name_tag.modulate = Color.WHITE
			break

func _on_enemy_kill_reward(data: Dictionary):
	var h = int(data.get("hubs", 0))
	var o = int(data.get("ohcu", 0))
	var e = int(data.get("exp", 0))
	
	if e > 0: notify("RECOMPENSA: +" + _format_val(e) + " EXP", "exp")
	if h > 0: notify("RECOMPENSA: +" + _format_val(h) + " HUBS", "hubs")
	if o > 0: notify("RECOMPENSA: +" + _format_val(o) + " OHCU", "ohcu")

func _update_icon_tooltips():
	if control_bar and control_bar.has_method("_update_icon_tooltips"):
		control_bar._update_icon_tooltips()

func _open_settings():
	if not _settings_menu:
		var s_script = load("res://scripts/systems/SettingsUI.gd")
		if s_script:
			var canvas = CanvasLayer.new()
			canvas.name = "SettingsLayer"
			canvas.layer = 150
			add_child(canvas)
			
			_settings_menu = s_script.new()
			canvas.add_child(_settings_menu)
			_settings_menu.closed.connect(func(): toggle_esc_menu())

	if _settings_menu:
		_settings_menu.open()
		var canvas = _settings_menu.get_parent()
		if canvas is CanvasLayer:
			canvas.visible = true

# --- GUÍA DE JUEGO / TUTORIAL ---
func _ensure_tutorial_ui() -> void:
	if is_instance_valid(_tutorial_ui):
		return
	_tutorial_ui = TutorialGuideScript.new()
	_tutorial_ui.name = "TutorialGuideUI"
	_tutorial_ui.set_hud_ref(self)
	add_child(_tutorial_ui)

func try_start_tutorial() -> void:
	_ensure_tutorial_ui()
	if is_instance_valid(_tutorial_ui):
		_tutorial_ui.try_start_on_login()

func replay_tutorial() -> void:
	_ensure_tutorial_ui()
	if is_instance_valid(_tutorial_ui):
		_tutorial_ui.start_tutorial(0, true)

func notify_tutorial_event(event_name: String) -> void:
	if is_instance_valid(_tutorial_ui):
		_tutorial_ui.notify_tutorial_event(event_name)

func _on_esc_tutorial_pressed() -> void:
	_close_esc_menu()
	replay_tutorial()

# --- v1.0: MODAL DE REPORTE DE BUGS (Menú ESC) ---
func _open_bug_report():
	_close_esc_menu()
	if not is_instance_valid(_bug_report_ui):
		var script = load("res://scripts/systems/BugReportUI.gd")
		if script:
			var canvas = CanvasLayer.new()
			canvas.name = "BugReportLayer"
			canvas.layer = 140
			add_child(canvas)
			_bug_report_ui = script.new()
			canvas.add_child(_bug_report_ui)
			_bug_report_ui.closed.connect(func(): _bug_report_ui.visible = false)
	if is_instance_valid(_bug_report_ui) and _bug_report_ui.has_method("open"):
		_bug_report_ui.open()

func _open_support_mailbox():
	_close_esc_menu()
	if not is_instance_valid(_support_mailbox_ui):
		var script = load("res://scripts/systems/SupportMailboxUI.gd")
		if script:
			var canvas = CanvasLayer.new()
			canvas.name = "SupportMailboxLayer"
			canvas.layer = 140
			add_child(canvas)
			_support_mailbox_ui = script.new()
			canvas.add_child(_support_mailbox_ui)
			_support_mailbox_ui.closed.connect(func(): _support_mailbox_ui.visible = false)
	if is_instance_valid(_support_mailbox_ui) and _support_mailbox_ui.has_method("open"):
		_support_mailbox_ui.open()

func _is_pos_over_priority_ui(p: Vector2, ignore_editable: bool = false) -> bool:
	if not ignore_editable:
		if radar_window and radar_window.visible:
			if radar_window.get_global_rect().has_point(p): return true
		
		var chat_nodes = get_tree().get_nodes_in_group("chat_ui")
		for chat in chat_nodes:
			if chat is Control and chat.visible:
				if chat.get_global_rect().has_point(p): return true
		
		if control_bar and control_bar.visible:
			if control_bar.get_global_rect().has_point(p): return true
			
		var p_hud = get_node_or_null("PartyHUD")
		if p_hud and p_hud.visible:
			if p_hud.get_global_rect().has_point(p): return true

	# Ventanas modales y tácticas flotantes (Inventario, Stats, Clan, Talentos, Mapa, Inspeccionar, Misiones, Baúl, Trade, etc.)
	if UIWindowManager.is_point_over_any_window(p):
		return true

	var floating_groups = [
		"inventory_ui", "player_inventory_ui", "stats_ui", "player_stats_ui",
		"clan_ui", "player_clan_ui", "talents_ui", "player_talents_ui",
		"map_ui", "player_map_ui", "inspect_ui", "player_inspect_ui",
		"party_ui", "player_party_ui", "quests_ui", "player_quests_ui",
		"vault_ui", "trade_ui", "market_ui", "events_ui", "battlepass_ui",
		"camera_ui", "social_camera_ui"
	]
	for grp in floating_groups:
		var grp_nodes = get_tree().get_nodes_in_group(grp)
		for ui in grp_nodes:
			if not is_instance_valid(ui) or not ui.visible: continue
			if ui is Control:
				# Si tiene window_panel flotante (la ventana real), verificar el rectángulo de la ventana
				if "window_panel" in ui and is_instance_valid(ui.window_panel) and ui.window_panel.visible:
					if ui.window_panel.get_global_rect().has_point(p):
						return true
				elif ui.mouse_filter != Control.MOUSE_FILTER_IGNORE and ui.get_global_rect().has_point(p):
					return true
			elif ui is CanvasLayer:
				for c in ui.get_children():
					if c is Control and c.visible:
						if "window_panel" in c and is_instance_valid(c.window_panel) and c.window_panel.visible:
							if c.window_panel.get_global_rect().has_point(p):
								return true
						elif c.mouse_filter != Control.MOUSE_FILTER_IGNORE and c.get_global_rect().has_point(p):
							return true

	if _esc_menu and _esc_menu.visible:
		if _esc_menu.get_global_rect().has_point(p): return true
		
	if _settings_menu and _settings_menu.visible:
		if _settings_menu.get_global_rect().has_point(p): return true

	var edit_ui = get_node_or_null("EditLayoutUI")
	if edit_ui and edit_ui.visible:
		# v316.50: Solo bloquear clics sobre el contenido interactivo de la barra (botones y título), no sobre toda su franja horizontal vacía
		var top_content = edit_ui.find_child("TopBarContent", true, false)
		if top_content and top_content.visible and top_content.get_global_rect().has_point(p): return true
		var prop_panel = edit_ui.find_child("PropertyPanel", true, false)
		if prop_panel and prop_panel.visible and prop_panel.get_global_rect().has_point(p): return true
		
	return false

func _setup_blind_overlay():
	if _blind_overlay: return
	_blind_overlay = ColorRect.new()
	_blind_overlay.name = "BlindOverlay"
	_blind_overlay.color = Color(0, 0, 0, 0)
	_blind_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_blind_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_blind_overlay.z_index = 200
	add_child(_blind_overlay)

func _on_blind_state(data: Dictionary):
	var active = data.get("active", false)
	var tw = create_tween()
	if active:
		tw.tween_property(_blind_overlay, "color:a", 1.0, 0.05)
	else:
		tw.tween_property(_blind_overlay, "color:a", 0.0, 0.1)

# --- SISTEMA DE EDICIÓN DE HUD v266.300 ---
func toggle_hud_editing(slot_index: int = -1):
	if is_editing_layout and slot_index != -1: return
	
	is_editing_layout = !is_editing_layout
	
	# v370.8: Al entrar al editor, restaurar la barra expandida para poder arrastrarla
	if is_editing_layout and control_bar and control_bar.has_method("set_collapsed"):
		control_bar.set_collapsed(false)
	
	var edit_container = get_node_or_null("EditLayoutUI")
	if is_editing_layout:
		_editing_slot_index = slot_index if slot_index >= 0 else active_slot_index
		_capture_visibility_before_editing()
		_backup_layout()
		if center_stats:
			center_stats.visible = false
		
		if _editing_slot_index >= 0 and _editing_slot_index < _hud_layouts.size():
			var slot = _hud_layouts[_editing_slot_index]
			if slot.has("positions") and not slot.positions.is_empty():
				_apply_hud_data(slot.positions, {})
		
		if not edit_container:
			edit_container = CanvasLayer.new()
			edit_container.name = "EditLayoutUI"
			edit_container.layer = 175
			
			var grid = ColorRect.new()
			grid.name = "AlignmentGrid"
			grid.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
			edit_container.add_child(grid)
			
			var mat = ShaderMaterial.new()
			var sh = Shader.new()
			sh.code = "shader_type canvas_item;
				void fragment() {
					vec2 grid = fract(SCREEN_UV * vec2(32.0, 20.0) - vec2(0.5, 0.5));
					float line = step(0.98, grid.x) + step(0.98, grid.y);
					float axis_h = step(0.498, SCREEN_UV.y) * step(SCREEN_UV.y, 0.502);
					float axis_v = step(0.498, SCREEN_UV.x) * step(SCREEN_UV.x, 0.502);
					vec4 grid_color = vec4(0.0, 1.0, 1.0, line * 0.1);
					vec4 axis_color = vec4(1.0, 0.2, 0.2, (axis_h + axis_v) * 0.8);
					COLOR = mix(grid_color, axis_color, clamp(axis_h + axis_v, 0.0, 1.0));
				}"
			mat.shader = sh
			grid.material = mat
			
			var panel = HBoxContainer.new()
			panel.name = "TopBar"
			edit_container.add_child(panel)
			
			panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
			panel.custom_minimum_size.y = 50
			panel.alignment = BoxContainer.ALIGNMENT_CENTER
			panel.add_theme_constant_override("separation", 20)
			panel.offset_top = 10
			
			var prop_panel = PanelContainer.new()
			prop_panel.name = "PropertyPanel"
			prop_panel.visible = false
			prop_panel.custom_minimum_size = Vector2(250, 120)
			
			edit_container.add_child(prop_panel)
			prop_panel.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
			prop_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
			prop_panel.offset_right = -20
			prop_panel.offset_top = -60
			
			var prop_style = StyleBoxFlat.new()
			prop_style.bg_color = Color(0, 0, 0, 0.85)
			prop_style.border_width_left = 2; prop_style.border_color = Color.CYAN
			prop_panel.add_theme_stylebox_override("panel", prop_style)
			
			var prop_vbox = VBoxContainer.new()
			prop_vbox.add_theme_constant_override("separation", 10)
			prop_panel.add_child(prop_vbox)
			
			var prop_title = Label.new()
			prop_title.name = "TargetName"
			prop_title.text = "PROPIEDADES"
			prop_title.add_theme_color_override("font_color", Color.YELLOW)
			prop_vbox.add_child(prop_title)
			
			var scale_row = HBoxContainer.new()
			prop_vbox.add_child(scale_row)
			var scale_lbl = Label.new()
			scale_lbl.text = "ESC:"
			scale_lbl.custom_minimum_size.x = 40
			scale_row.add_child(scale_lbl)
			
			var scale_slider = HSlider.new()
			scale_slider.name = "ScaleSlider"
			scale_slider.min_value = 0.05; scale_slider.max_value = 1.0; scale_slider.step = 0.01
			scale_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			
			var scale_val_edit = LineEdit.new()
			scale_val_edit.name = "ScaleVal"
			scale_val_edit.text = "100"
			scale_val_edit.custom_minimum_size.x = 45
			scale_val_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
			
			scale_slider.value_changed.connect(func(v):
				if _selected_node_for_editing: 
					var final_v = v * 2.0
					_selected_node_for_editing.scale = Vector2(final_v, final_v)
					scale_val_edit.text = str(int(final_v * 100))
					
					# v312.40: Forzar sincronización de escala y posición en overlays top-level (como TargetFrame)
					var overlay = _selected_node_for_editing.get_node_or_null("DragOverlay")
					if overlay and overlay.visible:
						overlay.scale = _selected_node_for_editing.scale
						overlay.global_position = _selected_node_for_editing.global_position
						overlay.pivot_offset = _selected_node_for_editing.pivot_offset
						overlay.size = _selected_node_for_editing.size
					
					if _selected_node_for_editing.name == "Skills":
						var handle = get_node_or_null("SkillsMasterHandle")
						if handle: handle.global_position = _selected_node_for_editing.global_position + Vector2(-35, 0)
			)
			
			scale_val_edit.text_submitted.connect(func(new_text):
				var val = float(new_text) / 100.0
				scale_slider.value = val / 2.0
				scale_val_edit.release_focus()
			)
			
			scale_row.add_child(scale_slider)
			scale_row.add_child(scale_val_edit)
			
			var alpha_row = HBoxContainer.new()
			prop_vbox.add_child(alpha_row)
			var alpha_lbl = Label.new()
			alpha_lbl.text = "OPA:"
			alpha_lbl.custom_minimum_size.x = 40
			alpha_row.add_child(alpha_lbl)
			
			var alpha_slider = HSlider.new()
			alpha_slider.name = "AlphaSlider"
			alpha_slider.min_value = 0.01; alpha_slider.max_value = 1.0; alpha_slider.step = 0.01
			alpha_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			
			var alpha_val_edit = LineEdit.new()
			alpha_val_edit.name = "AlphaVal"
			alpha_val_edit.text = "100"
			alpha_val_edit.custom_minimum_size.x = 45
			alpha_val_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
			
			alpha_slider.value_changed.connect(func(v):
				if _selected_node_for_editing: 
					_selected_node_for_editing.modulate.a = v
					alpha_val_edit.text = str(int(v * 100))
			)
			
			alpha_val_edit.text_submitted.connect(func(new_text):
				var val = float(new_text) / 100.0
				alpha_slider.value = val
				alpha_val_edit.release_focus()
			)
			
			alpha_row.add_child(alpha_slider)
			alpha_row.add_child(alpha_val_edit)
			
			var rows_row = HBoxContainer.new()
			rows_row.name = "RowsRow"
			rows_row.visible = false
			prop_vbox.add_child(rows_row)
			
			var rows_lbl = Label.new()
			rows_lbl.text = "FILAS:"
			rows_lbl.custom_minimum_size.x = 40
			rows_row.add_child(rows_lbl)
			
			var rows_option = OptionButton.new()
			rows_option.name = "RowsOption"
			rows_option.add_item("1 Fila (H)", 1)
			rows_option.add_item("2 Filas (V)", 2)
			rows_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			rows_row.add_child(rows_option)
			
			rows_option.item_selected.connect(func(idx):
				var r_count = rows_option.get_item_id(idx)
				if _selected_node_for_editing and _selected_node_for_editing.name == "ControlBar":
					if _selected_node_for_editing.has_method("set_rows"):
						_selected_node_for_editing.set_rows(r_count)
						await get_tree().process_frame
						var overlay = edit_container.get_node_or_null("DragOverlay_" + _selected_node_for_editing.name) if edit_container else null
						if overlay:
							_sync_overlay_for_node(_selected_node_for_editing, _selected_node_for_editing.name)
			)
			
			var save_btn = Button.new()
			save_btn.text = " ✔ GUARDAR CAMBIOS "
			save_btn.modulate = Color.GREEN
			save_btn.custom_minimum_size = Vector2(170, 38)
			save_btn.pressed.connect(func():
				_save_hud_positions(_editing_slot_index)
				toggle_hud_editing()
			)
			panel.add_child(save_btn)
			
			var cancel_btn = Button.new()
			cancel_btn.text = " ✕ SALIR SIN GUARDAR "
			cancel_btn.modulate = Color.ORANGE
			cancel_btn.custom_minimum_size = Vector2(170, 38)
			cancel_btn.pressed.connect(func():
				_restore_layout_backup()
				if is_editing_layout:
					toggle_hud_editing(-1) 
			)
			panel.add_child(cancel_btn)
			
			var restore_btn = Button.new()
			preload("res://scripts/ui/ForgedUIStyle.gd").style_reset_button(restore_btn, 24.0, "Restablecer HUD a valores de fábrica", "VALORES DE FÁBRICA")
			restore_btn.modulate = Color.RED
			restore_btn.custom_minimum_size = Vector2(170, 38)
			restore_btn.pressed.connect(_restore_default_layout)
			panel.add_child(restore_btn)
			
			add_child(edit_container)
		
		edit_container.visible = true
	else:
		if edit_container: 
			var pp = edit_container.find_child("PropertyPanel", true, false)
			if pp: pp.visible = false
			edit_container.visible = false
			# Destruir overlays de arrastre al cerrar el editor
			for child in edit_container.get_children():
				if child.name.begins_with("DragOverlay_"):
					child.queue_free()
		_editing_slot_index = -1
	
	if is_instance_valid(_settings_menu): _settings_menu.close()
	if is_instance_valid(_esc_menu): _esc_menu.visible = false
	
	# Hacer que todo sea movible
	if is_instance_valid(skills_hud):
		var handle = get_node_or_null("SkillsMasterHandle")
		if is_editing_layout:
			if not handle:
				handle = Button.new()
				handle.name = "SkillsMasterHandle"
				handle.text = "::"
				handle.custom_minimum_size = Vector2(60, 20)
				add_child(handle)
			
			handle.visible = true
			handle.global_position = skills_hud.global_position + Vector2(260, -30)
		elif handle:
			handle.visible = false
			
		for child in skills_hud.get_children():
			if child is Control and child.name != "DragOverlay":
				if is_editing_layout:
					child.visible = true
				_make_node_draggable(child, child.name)
		
	# Ventanas Mayores
	var wins = ["RadarWindow", "ChatUI", "PartyHUD", "ControlBar", "StatusEffects", "TargetFrame", "PortalBtnContainer", "CombatMeter", "TopLeft", "Skills"]
	if SettingsManager and SettingsManager.mobile_mode:
		wins.append("CamEdit")
		
	for win_id in wins:
		var win = _get_hud_node(win_id)
		if win:
			if is_editing_layout:
				win.visible = true
				win.pivot_offset = Vector2.ZERO # ✅ Resetear a cero para evitar desfase de escala al arrastrar y editar
				var gp = win.global_position
				win.top_level = true
				win.global_position = gp
				win.mouse_filter = Control.MOUSE_FILTER_STOP
			else:
				win.mouse_filter = Control.MOUSE_FILTER_IGNORE if win_id == "StatusEffects" else Control.MOUSE_FILTER_PASS
			
			_make_node_draggable(win, win_id)
			
	# Si acabamos de salir de edición de layout, restaurar visibilidad exacta previa
	if not is_editing_layout:
		_restore_visibility_after_editing()

func _make_node_draggable(node: Control, _hud_id: String):
	if not node: return
	
	var edit_container = get_node_or_null("EditLayoutUI")
	var overlay = edit_container.get_node_or_null("DragOverlay_" + _hud_id) if edit_container else null
	if is_editing_layout:
		if not overlay and edit_container:
			# v325.2: Usar Control con ColorRect y ReferenceRect sobre edit_container para evitar recortes (clip_contents) de padres
			overlay = Control.new()
			overlay.name = "DragOverlay_" + _hud_id
			overlay.mouse_filter = Control.MOUSE_FILTER_STOP
			
			var is_circular = _hud_id in ["PortalBtnContainer"]
			
			# Fondo translúcido (solo si no es circular)
			var bg = ColorRect.new()
			bg.name = "Background"
			bg.color = Color(0.0, 0.04, 0.07, 0.35)
			bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
			bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			bg.visible = not is_circular
			overlay.add_child(bg)
			
			# Borde finito de 1 píxel (solo si no es circular)
			var border = ReferenceRect.new()
			border.name = "Border"
			border.border_color = Color(0.0, 0.85, 1.0, 0.85)
			border.border_width = 1.0
			border.editor_only = false
			border.mouse_filter = Control.MOUSE_FILTER_IGNORE
			border.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			border.visible = not is_circular
			overlay.add_child(border)
			
			# Dibujo circular vectorial premium
			if is_circular:
				var circle_draw = func():
					var center = overlay.size / 2.0
					var radius = overlay.size.x / 2.0 - 1.0
					overlay.draw_circle(center, radius, Color(0.0, 0.04, 0.07, 0.35))
					overlay.draw_arc(center, radius, 0, TAU, 64, Color(0.0, 0.85, 1.0, 0.85), 1.0, true)
				overlay.draw.connect(circle_draw)
			
			# Añadir etiqueta descriptiva pequeña en el centro (solo si no es slot de Habilidad/Esfera)
			var is_slot = "Slot" in _hud_id or _hud_id in ["Util1", "Util2", "Def", "Cur"]
			if not is_slot and _hud_id != "RadarWindow":
				var lbl = Label.new()
				lbl.name = "OverlayLabel"
				var clean_name = _hud_id
				if clean_name == "ChatUI": clean_name = "CHAT"
				elif clean_name == "PartyHUD": clean_name = "EQUIPO"
				elif clean_name == "ControlBar": clean_name = "CONTROLES"
				elif clean_name == "StatusEffects": clean_name = "ESTADOS ACTÍVOS"
				elif clean_name == "TargetFrame": clean_name = "MARCO OBJETIVO"
				elif clean_name == "PortalBtnContainer": clean_name = "BOTÓN ACCIÓN"
				elif clean_name == "CamEdit" or clean_name == "CamTouchPadContainer": clean_name = "CAM 3D"
				elif clean_name == "CombatMeter": clean_name = "MÉTRICAS DE COMBATE"
				elif clean_name == "Skills": clean_name = "CONTENEDOR HABILIDADES"
				elif clean_name == "TopLeft": clean_name = "DIAGNÓSTICOS"
				
				lbl.text = clean_name
				lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
				lbl.add_theme_font_size_override("font_size", 13)
				lbl.add_theme_color_override("font_color", Color(0.0, 0.85, 1.0, 0.95))
				lbl.add_theme_color_override("font_outline_color", Color.BLACK)
				lbl.add_theme_constant_override("outline_size", 2)
				lbl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
				overlay.add_child(lbl)
			
			edit_container.add_child(overlay)
		
		if overlay:
			overlay.visible = true
			_sync_overlay_for_node(node, _hud_id)
		
		# Desactivar botones táctiles e interactivos del juego para evitar que consuman clicks en el editor
		var t_btn = node.get_node_or_null("TouchButton")
		if t_btn: t_btn.disabled = true
		var click_btn = node.find_child("ClickButton", true, false)
		if click_btn and click_btn is Button: click_btn.disabled = true
	elif overlay:
		overlay.visible = false
		var t_btn = node.get_node_or_null("TouchButton")
		if t_btn: t_btn.disabled = false
		var click_btn = node.find_child("ClickButton", true, false)
		if click_btn and click_btn is Button: click_btn.disabled = false

func _sync_all_drag_overlays():
	if skills_hud:
		for child in skills_hud.get_children():
			if child is Control and child.name != "DragOverlay":
				_sync_overlay_for_node(child, child.name)
				
	var wins = ["RadarWindow", "ChatUI", "PartyHUD", "ControlBar", "StatusEffects", "TargetFrame", "PortalBtnContainer", "CombatMeter", "TopLeft", "Skills"]
	if SettingsManager and SettingsManager.mobile_mode:
		wins.append("CamEdit")
		
	for win_id in wins:
		var win = _get_hud_node(win_id)
		if win:
			_sync_overlay_for_node(win, win_id)

func _sync_overlay_for_node(node: Control, hud_id: String):
	var edit_container = get_node_or_null("EditLayoutUI")
	if not edit_container: return
	var overlay = edit_container.get_node_or_null("DragOverlay_" + hud_id)
	if is_instance_valid(overlay) and overlay.visible:
		# v325.2: Sincronizar en base a dimensiones multiplicadas por la escala, manteniendo escala=1.0 para bordes vectoriales perfectos de 1px
		var target_node = node
		if hud_id == "PortalBtnContainer":
			var btn = node.find_child("PortalJumpBtn", true, false)
			if not btn:
				btn = node.find_child("PanelContainer", true, false)
			if btn: target_node = btn
			
		var size_temp = target_node.size
		if "Slot" in target_node.name or target_node.name in ["Util1", "Util2", "Def", "Cur"]:
			size_temp = Vector2(65, 65)
		elif size_temp.x <= 0:
			size_temp = target_node.get_combined_minimum_size()
		if size_temp.x <= 0:
			size_temp = Vector2(100, 100)
			
		var sc = target_node.scale
		overlay.size = size_temp * sc
		overlay.scale = Vector2.ONE # Mantener escala limpia para que el StyleBoxFlat/ReferenceRect dibuje bordes nítidos de 1px
		
		# Ajustar la posición global basándonos en el pivote del nodo original
		overlay.global_position = target_node.global_position + target_node.pivot_offset * (Vector2.ONE - sc)

var _dragging_node: Control = null
var _drag_offset: Vector2 = Vector2.ZERO
var _node_start_positions: Dictionary = {}

func apply_layout_slot(index: int):
	if index < 0: return
	
	var slot = null
	if index < _hud_layouts.size():
		slot = _hud_layouts[index]
	
	if slot and slot.has("positions") and not slot.positions.is_empty():
		_apply_hud_data(slot.positions, {})
		print("[MainHUD] Slot aplicado: ", slot.name)
		
		active_slot_index = index
		if NetworkManager:
			NetworkManager.current_user_data["hudPositions"] = slot.positions
			NetworkManager.current_user_data["hud_layout"] = slot.positions
			
			var payload = { "positions": slot.positions }
			NetworkManager.send_event("saveHudLayout", payload)
	else:
		print("[MainHUD] Slot vacío, aplicando posiciones por defecto sin alterar visibilidad.")
		active_slot_index = index
		_apply_hud_data(_get_default_positions(), {})

func rename_layout_slot(index: int, new_name: String):
	if index < 0 or index >= 4: return
	
	# Asegurar que la lista local tenga los slots necesarios
	while _hud_layouts.size() <= index:
		_hud_layouts.append({
			"name": "Slot %d" % (_hud_layouts.size() + 1),
			"positions": {}
		})
		
	_hud_layouts[index].name = new_name
	
	var payload = {
		"slotIndex": index,
		"name": new_name,
		"positions": _hud_layouts[index].get("positions", {})
	}
	
	if NetworkManager:
		NetworkManager.send_event("saveHudLayout", payload)
		print("[MainHUD] Slot renombrado local y remoto: ", new_name)

func _save_hud_positions(slot_index: int = -1, slot_name: String = ""):
	var _screen_size = get_viewport_rect().size
	var get_normalized_pos = func(win: Control, original_w: float, original_h: float):
		var nx = win.global_position.x
		var ny = win.global_position.y
		
		var is_corner_win = win.name in ["CenterStats", "RadarWindow", "ChatUI", "PartyHUD", "ControlBar", "Skills", "StatusEffects", "TargetFrame", "PortalBtnContainer", "CombatMeter", "TopLeft", "CamTouchPadContainer", "CamEdit"] or "Chat" in win.name or "Party" in win.name

		if is_corner_win:
			var base_w = win.size.x
			var base_h = win.size.y
			if win.name == "Skills": base_w = 660; base_h = 65
			elif win.name == "CenterStats": base_w = 250; base_h = 140
			elif win.name == "RadarWindow": base_w = 220; base_h = 220
			elif "Chat" in win.name: base_w = 340; base_h = 220
			elif "Party" in win.name: base_w = 220; base_h = 200
			elif "ControlBar" in win.name:
				base_w = 340; base_h = 45
			elif "StatusEffects" in win.name: base_w = 500; base_h = 55
			elif "TargetFrame" in win.name: base_w = 200; base_h = 65
			elif "PortalBtnContainer" in win.name: base_w = 80; base_h = 80
			elif "CombatMeter" in win.name: base_w = 350; base_h = 220
			elif "TopLeft" in win.name: base_w = 180; base_h = 120
			elif "CamTouchPadContainer" in win.name or "CamEdit" in win.name: base_w = 190; base_h = 240
			
			var godot_w = base_w * win.scale.x
			var godot_h = base_h * win.scale.y
			
			# X: Normalización de 3 vías (Izquierda, Centro, Derecha)
			var screen_cx = nx + (godot_w / 2.0)
			var align_x = "center"
			var margin_right = _screen_size.x - (nx + godot_w)
			var offset_x = screen_cx - (_screen_size.x / 2.0)
			
			if screen_cx < (_screen_size.x / 3.0):
				align_x = "left"
			elif screen_cx > (_screen_size.x * 2.0 / 3.0):
				align_x = "right"
				nx = original_w - base_w - margin_right
			else:
				align_x = "center"
				nx = (original_w / 2.0) + offset_x - (base_w / 2.0)
				
			# Y: Normalización de 3 vías (Arriba, Centro, Abajo)
			var screen_cy = ny + (godot_h / 2.0)
			var align_y = "center"
			var margin_bottom = _screen_size.y - (ny + godot_h)
			var offset_y = screen_cy - (_screen_size.y / 2.0)
			
			if screen_cy < (_screen_size.y / 3.0):
				align_y = "top"
			elif screen_cy > (_screen_size.y * 2.0 / 3.0):
				align_y = "bottom"
				ny = original_h - base_h - margin_bottom
			else:
				align_y = "center"
				ny = (original_h / 2.0) + offset_y - (base_h / 2.0)
				
			return {
				"x": nx,
				"y": ny,
				"align_x": align_x,
				"align_y": align_y,
				"margin_right": margin_right,
				"margin_bottom": margin_bottom,
				"offset_x": offset_x,
				"offset_y": offset_y
			}
		else:
			var scale_x = original_w / _screen_size.x
			var scale_y = original_h / _screen_size.y
			return {
				"x": nx * scale_x,
				"y": ny * scale_y
			}

	var layout = {}
	if skills_hud:
		var norm_skills = get_normalized_pos.call(skills_hud, 1280.0, 800.0)
		var sdata = { 
			"x": norm_skills.x, "y": norm_skills.y,
			"scale": skills_hud.scale.x / 2.0, "alpha": skills_hud.modulate.a
		}
		if norm_skills.has("align_x"): sdata["align_x"] = norm_skills.align_x
		if norm_skills.has("align_y"): sdata["align_y"] = norm_skills.align_y
		if norm_skills.has("margin_right"): sdata["margin_right"] = norm_skills.margin_right
		if norm_skills.has("margin_bottom"): sdata["margin_bottom"] = norm_skills.margin_bottom
		if norm_skills.has("offset_x"): sdata["offset_x"] = norm_skills.offset_x
		if norm_skills.has("offset_y"): sdata["offset_y"] = norm_skills.offset_y
		layout["SkillsContainer"] = sdata
		
		for child in skills_hud.get_children():
			if child.name == "DragOverlay": continue
			var cpos = get_normalized_pos.call(child, 1280.0, 800.0)
			layout[child.name] = { 
				"x": cpos.x, "y": cpos.y,
				"scale": child.scale.x / 2.0, "alpha": child.modulate.a,
				"detached": child.top_level
			}
	
	for win_id in ["RadarWindow", "ChatUI", "PartyHUD", "ControlBar", "StatusEffects", "TargetFrame", "PortalBtnContainer", "CamEdit", "CombatMeter", "TopLeft"]:
		var win = _get_hud_node(win_id)
		if win:
			var wpos = get_normalized_pos.call(win, 1280.0, 800.0)
			var wdata = { 
				"x": wpos.x, "y": wpos.y,
				"scale": win.scale.x / 2.0, "alpha": win.modulate.a
			}
			if wpos.has("align_x"): wdata["align_x"] = wpos.align_x
			if wpos.has("align_y"): wdata["align_y"] = wpos.align_y
			if wpos.has("margin_right"): wdata["margin_right"] = wpos.margin_right
			if wpos.has("margin_bottom"): wdata["margin_bottom"] = wpos.margin_bottom
			if wpos.has("offset_x"): wdata["offset_x"] = wpos.offset_x
			if wpos.has("offset_y"): wdata["offset_y"] = wpos.offset_y
			if win_id == "ControlBar" and "rows" in win:
				wdata["rows"] = win.rows
			layout[win_id] = wdata
	
	if NetworkManager:
		NetworkManager.current_user_data["hudPositions"] = layout
		NetworkManager.current_user_data["hud_layout"] = layout
		_last_applied_layout = layout
		
		_update_active_slot_index(layout)
		
		var payload = { "positions": layout }
		if slot_index >= 0:
			payload["slotIndex"] = slot_index
			
			# Asegurar slots locales
			while _hud_layouts.size() <= slot_index:
				_hud_layouts.append({
					"name": "Slot %d" % (_hud_layouts.size() + 1),
					"positions": {}
				})
				
			_hud_layouts[slot_index].positions = layout
			if slot_name != "": 
				_hud_layouts[slot_index].name = slot_name
				payload["name"] = slot_name
			else:
				payload["name"] = _hud_layouts[slot_index].name
		
		active_slot_index = slot_index
		NetworkManager.send_event("saveHudLayout", payload)
		notify("LAYOUT GUARDADO CORRECTAMENTE", "info")

func _backup_layout():
	_layout_backup.clear()
	if not _last_applied_layout.is_empty():
		_layout_backup = _last_applied_layout.duplicate(true)
	elif NetworkManager and typeof(NetworkManager.current_user_data) == TYPE_DICTIONARY and NetworkManager.current_user_data.has("hudPositions"):
		_layout_backup = NetworkManager.current_user_data["hudPositions"].duplicate(true)

func _restore_layout_backup():
	if _layout_backup.is_empty(): return
	_apply_hud_data(_layout_backup, {})

func _capture_visibility_before_editing():
	_visibility_before_editing.clear()
	var wins = ["RadarWindow", "ChatUI", "PartyHUD", "ControlBar", "StatusEffects", "TargetFrame", "PortalBtnContainer", "CombatMeter", "TopLeft", "Skills"]
	if SettingsManager and SettingsManager.mobile_mode:
		wins.append("CamEdit")
		
	for win_id in wins:
		var win = _get_hud_node(win_id)
		if win:
			_visibility_before_editing[win_id] = win.visible
			
	if is_instance_valid(skills_hud):
		for child in skills_hud.get_children():
			if child is Control and child.name != "DragOverlay":
				_visibility_before_editing["SkillSlot_" + child.name] = child.visible

func _restore_visibility_after_editing():
	if _visibility_before_editing.is_empty():
		return
		
	for win_id in _visibility_before_editing:
		if win_id.begins_with("SkillSlot_"):
			var slot_name = win_id.trim_prefix("SkillSlot_")
			if is_instance_valid(skills_hud):
				var slot_node = skills_hud.get_node_or_null(slot_name)
				if slot_node:
					slot_node.visible = _visibility_before_editing[win_id]
		else:
			var win = _get_hud_node(win_id)
			if win:
				win.visible = _visibility_before_editing[win_id]
				_update_icon_state(win_id, win.visible)
				
	# En móvil, asegurar comportamiento correcto del touchpad (el joystick es flotante, no del editor)
	if SettingsManager and SettingsManager.mobile_mode:
		var cam_pad = get_node_or_null("CamTouchPadContainer")
		if cam_pad:
			cam_pad.visible = (int(SettingsManager.mobile_camera_edit_enabled) == 1)
			
	_visibility_before_editing.clear()
	_persist_hud_visibility()

# --- v305.95: SISTEMA DE MARCOS DINÁMICOS ---
func _apply_sci_fi_frame(node: Control, invisible: bool = false, variant_type: String = "panel", custom_accent: Color = Color(0.0, 0.82, 0.96, 0.85), title_text: String = ""):
	if not node: return
	
	node.clip_contents = true
	node.mouse_filter = Control.MOUSE_FILTER_STOP
	
	var clean_node = func(target, recursive_func):
		if target.name == "CombatMeter":
			return
		for child in target.get_children():
			# v306.17: Evitar limpiar los renglones de miembros de equipo (PartyMemberRow)
			if "PartyMemberRow" in child.name or (child.get_script() and "PartyMemberRow" in child.get_script().resource_path):
				continue
				
			var c_name = child.name.to_lower()
			if c_name == "header" or c_name == "title" or c_name == "titlebar" or c_name == "min":
				child.visible = false
			
			if child is TextureRect:
				# No tocar los TextureRects (íconos de habilidad)
				continue
				
			if child is VBoxContainer or child.name == "Minimap" or child.name == "VBox" or child.name == "Scroll":
				var margin_left = 14.0
				var margin_right = 14.0
				var margin_top = 26.0
				var margin_bottom = 10.0
				
				if target.name == "RadarWindow":
					margin_left = 0.0; margin_right = 0.0; margin_top = 0.0; margin_bottom = 0.0
				elif target.name.contains("Slot"):
					margin_left = 4.0; margin_right = 4.0; margin_top = 4.0; margin_bottom = 4.0
				elif target.name == "CombatMeter":
					margin_left = 12.0; margin_right = 12.0; margin_top = 26.0; margin_bottom = 10.0
				elif "Chat" in target.name or target.name == "Window":
					margin_left = 14.0; margin_right = 14.0; margin_top = 26.0; margin_bottom = 10.0
				elif target.name == "CenterStats":
					margin_left = 14.0; margin_right = 14.0; margin_top = 26.0; margin_bottom = 10.0
				
				# v306.18: Solo aplicar márgenes a contenedores de primer nivel del HUD y sus paneles principales
				var is_hud_target = target is HUDWindow or target.name in ["CenterStats", "RadarWindow", "ChatUI", "Window", "PartyHUD", "ControlBar", "Skills", "StatusEffects", "TargetFrame", "CombatMeter"]
				if is_hud_target:
					if "Party" in target.name:
						# Centrar horizontalmente (ancho 160) y estirar verticalmente con márgenes de 26px
						child.layout_mode = 1
						child.anchor_left = 0.5
						child.anchor_right = 0.5
						child.anchor_top = 0
						child.anchor_bottom = 1
						child.offset_left = -80
						child.offset_right = 80
						child.offset_top = 26
						child.offset_bottom = -20
					else:
						child.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
						child.offset_left = margin_left
						child.offset_top = margin_top
						child.offset_right = -margin_right
						child.offset_bottom = -margin_bottom
				
			if child is PanelContainer or child is Panel:
				child.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
				child.clip_contents = true
			
			if child is Label and (child.text.contains("SISTEMA") or child.text.contains("LOBY") or child.text.contains("CHAT")):
				child.visible = false
			recursive_func.call(child, recursive_func)

	if node is PanelContainer or node is Panel or node is Control:
		node.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
		node.self_modulate = Color(1, 1, 1, 0)
		if node.name == "CenterStats": 
			node.custom_minimum_size = Vector2(250, 140)
			node.size = Vector2(250, 140)
		elif node.name == "RadarWindow": 
			node.custom_minimum_size = Vector2(220, 220)
			node.size = Vector2(220, 220)
		elif "Chat" in node.name: 
			node.custom_minimum_size = Vector2(340, 220)
			node.size = Vector2(340, 220)
		elif "Party" in node.name: 
			node.custom_minimum_size.x = 220
			node.size.x = 220
		elif node.name == "CombatMeter":
			node.custom_minimum_size = Vector2(350, 220)
			node.size = Vector2(350, 220)
		elif "ControlBar" in node.name: 
			node.custom_minimum_size = Vector2(340, 45)
			node.size = Vector2(340, 45)
		elif "Slot" in node.name: 
			node.custom_minimum_size = Vector2(65, 65)
			node.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
			if node is Button: 
				node.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
				node.add_theme_stylebox_override("hover", StyleBoxEmpty.new())
				node.add_theme_stylebox_override("pressed", StyleBoxEmpty.new())
	
	clean_node.call(node, clean_node)
	if invisible: return
	
	var frame_script = load("res://scripts/ui/HUDFrame.gd")
	if not frame_script: return
	var frame = Control.new(); frame.set_script(frame_script); frame.name = "SciFiFrame"
	if "variant" in frame: frame.set("variant", variant_type)
	if "accent_color" in frame: frame.set("accent_color", custom_accent)
	if "title" in frame: frame.set("title", title_text)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	
	# ✅ Para CUALQUIER nodo: insertar como hijo DIRECTO en el índice 0
	# con PRESET_FULL_RECT. Al estar en el índice 0, queda detrás de todos los demás hijos
	# (tablas, botones, contenido) y hereda escala, posición, modulación (opacidad del configurador)
	# y visibilidad de forma 100% nativa sin requerir sincronización manual.
	node.clip_contents = false
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	node.add_child(frame)
	node.move_child(frame, 0)

	# Cabecera interactiva forjada (arrastre libre + hover/clic dorado) para Chat, Métricas y Escuadrón
	if variant_type == "panel" and title_text != "":
		if "show_header_plate" in frame:
			frame.set("show_header_plate", false)
		_attach_forged_hud_header(node, title_text)

func _attach_forged_hud_header(node: Control, title_text: String):
	if not is_instance_valid(node):
		return
	var old_overlay = node.get_node_or_null("ForgedHeaderOverlay")
	if is_instance_valid(old_overlay):
		old_overlay.queue_free()

	var forged = preload("res://scripts/ui/ForgedUIStyle.gd")
	var overlay = Control.new()
	overlay.name = "ForgedHeaderOverlay"
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.add_child(overlay)

	var header_bar = PanelContainer.new()
	header_bar.name = "ForgedHeaderBar"
	header_bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	header_bar.offset_left = 4.0
	header_bar.offset_top = 3.0
	header_bar.offset_right = -4.0
	header_bar.offset_bottom = 26.0
	header_bar.mouse_filter = Control.MOUSE_FILTER_STOP
	header_bar.theme = forged.get_theme()
	forged.bind_forged_header_feedback(header_bar)
	overlay.add_child(header_bar)

	var hbox = HBoxContainer.new()
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_theme_constant_override("separation", 6)
	header_bar.add_child(hbox)

	var icon_id := ""
	if "Party" in node.name:
		icon_id = "Squad"
	elif node.name == "CombatMeter":
		icon_id = "Stats"
	elif "Chat" in node.name:
		icon_id = "UIList"
	if icon_id != "":
		var ico = forged.make_header_icon(icon_id, 14.0)
		hbox.add_child(ico)

	var title_lbl = Label.new()
	title_lbl.text = title_text.to_upper()
	title_lbl.theme_type_variation = &"ForgedTitle"
	title_lbl.add_theme_font_size_override("font_size", 12)
	title_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_child(title_lbl)

	var close_panel_cb := func():
		if is_editing_layout:
			return
		_hide_hud_panel_synced(node.name)
	var x_btn = forged.make_close_button(close_panel_cb, 16.0, "Ocultar panel")
	hbox.add_child(x_btn)

	if not node.get_meta("forged_vis_sync_bound", false):
		node.set_meta("forged_vis_sync_bound", true)
		node.visibility_changed.connect(func():
			if is_instance_valid(control_bar) and control_bar.has_method("_refresh_ui_list_state"):
				control_bar._refresh_ui_list_state()
		)

	header_bar.gui_input.connect(func(ev: InputEvent):
		if is_editing_layout:
			header_bar.set_meta("forged_drag_active", false)
			return
		if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
			if ev.pressed:
				header_bar.set_meta("forged_drag_active", true)
				header_bar.set_meta("forged_drag_offset", node.global_position - node.get_global_mouse_position())
			else:
				header_bar.set_meta("forged_drag_active", false)
			header_bar.accept_event()
		elif ev is InputEventScreenTouch:
			if ev.pressed:
				header_bar.set_meta("forged_drag_active", true)
				header_bar.set_meta("forged_drag_offset", node.global_position - ev.position)
			else:
				header_bar.set_meta("forged_drag_active", false)
			header_bar.accept_event()
		elif (ev is InputEventMouseMotion or ev is InputEventScreenDrag) and bool(header_bar.get_meta("forged_drag_active", false)):
			var ptr_pos: Vector2 = node.get_global_mouse_position() if ev is InputEventMouseMotion else ev.position
			var offset_v: Vector2 = header_bar.get_meta("forged_drag_offset", Vector2.ZERO)
			var target_pos: Vector2 = ptr_pos + offset_v
			var vp_size: Vector2 = node.get_viewport_rect().size
			var scaled_sz: Vector2 = node.size * node.scale
			target_pos.x = clampf(target_pos.x, 0.0, maxf(0.0, vp_size.x - scaled_sz.x))
			target_pos.y = clampf(target_pos.y, 0.0, maxf(0.0, vp_size.y - scaled_sz.y))
			node.global_position = target_pos
			header_bar.accept_event()
	)

func _hide_hud_panel_synced(panel_id: String):
	var n = _get_hud_node(panel_id)
	if not is_instance_valid(n):
		return
	if panel_id == "CombatMeter" and "_user_closed" in n:
		n._user_closed = true
	n.visible = false
	_update_icon_state(panel_id, false)
	if is_instance_valid(control_bar) and control_bar.has_method("_refresh_ui_list_state"):
		control_bar._refresh_ui_list_state()
	_persist_hud_visibility()

func _sync_scifi_frame_now(_node: Control):
	pass

func _sync_all_scifi_frames():
	pass

func _sync_scifi_frame(_node: Control):
	pass

# --- v300.060: GESTIÓN DE TRADE ---
func _on_trade_invitation_received(data):
	is_selecting_trade_target = false
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	
	var panel = Panel.new()
	panel.custom_minimum_size = Vector2(300, 120)
	panel.name = "TradeInvitePopup"
	
	var sb = StyleBoxFlat.new()
	sb.bg_color = Color(0, 0.05, 0.1, 0.9)
	sb.border_width_left = 3; sb.border_color = Color.CYAN
	sb.set_corner_radius_all(4)
	panel.add_theme_stylebox_override("panel", sb)
	
	var vbox = VBoxContainer.new()
	vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 10)
	panel.add_child(vbox)
	
	var title = Label.new()
	title.text = "SOLICITUD DE COMERCIO"
	title.add_theme_color_override("font_color", Color.CYAN)
	title.add_theme_font_size_override("font_size", 14)
	vbox.add_child(title)
	
	var info = Label.new()
	info.text = data.fromName.to_upper() + " quiere comerciar."
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(info)
	
	var hbox = HBoxContainer.new()
	hbox.alignment = BoxContainer.ALIGNMENT_END
	vbox.add_child(hbox)
	
	var btn_acc = Button.new()
	btn_acc.text = "ACEPTAR"
	btn_acc.modulate = Color.GREEN
	btn_acc.pressed.connect(func():
		NetworkManager.send_event("tradeAcceptInvite", data.fromId)
		panel.queue_free()
	)
	hbox.add_child(btn_acc)
	
	var btn_rej = Button.new()
	btn_rej.text = "RECHAZAR"
	btn_rej.modulate = Color.RED
	btn_rej.pressed.connect(func(): panel.queue_free())
	hbox.add_child(btn_rej)
	
	add_child(panel)
	
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.pivot_offset = panel.custom_minimum_size / 2.0
	panel.scale = Vector2.ZERO
	
	var tw = create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(panel, "scale", Vector2.ONE, 0.4)
	
	await get_tree().create_timer(5.0).timeout
	if is_instance_valid(panel):
		var tw2 = create_tween()
		tw2.tween_property(panel, "scale", Vector2.ZERO, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
		tw2.finished.connect(panel.queue_free)

func _on_trade_started(data):
	var old = get_node_or_null("TradeHUD")
	if old: 
		old.queue_free()

	var trade_scene = load("res://scripts/ui/TradeHUD.gd")
	if trade_scene:
		var trade_hud = CanvasLayer.new()
		trade_hud.name = "TradeHUD_" + str(Time.get_ticks_msec())
		trade_hud.layer = 100
		
		trade_hud.set_script(trade_scene)
		_build_trade_ui_runtime(trade_hud)
		add_child(trade_hud)
		
		trade_hud.setup(data)

func _build_trade_ui_runtime(node):
	var main_frame = Panel.new()
	main_frame.name = "MainFrame"
	node.add_child(main_frame)
	
	main_frame.anchor_left = 0.1
	main_frame.anchor_right = 0.9
	main_frame.anchor_top = 0.1
	main_frame.anchor_bottom = 0.9
	main_frame.offset_left = 0; main_frame.offset_right = 0
	main_frame.offset_top = 0; main_frame.offset_bottom = 0
	
	var sb = StyleBoxFlat.new()
	sb.bg_color = Color(0, 0.05, 0.1, 0.95)
	sb.border_width_left = 2; sb.border_width_top = 2
	sb.border_width_right = 2; sb.border_width_bottom = 2
	sb.border_color = Color.CYAN; sb.set_corner_radius_all(10)
	main_frame.add_theme_stylebox_override("panel", sb)
	
	var layout = VBoxContainer.new()
	layout.name = "ContentLayout"
	layout.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 15)
	main_frame.add_child(layout)
	
	var header = HBoxContainer.new()
	header.name = "Header"
	var partner_lbl = Label.new()
	partner_lbl.name = "PartnerName"
	partner_lbl.text = "SISTEMA DE COMERCIO INTERGALÁCTICO"
	partner_lbl.add_theme_color_override("font_color", Color.CYAN)
	partner_lbl.add_theme_font_size_override("font_size", 18)
	header.add_child(partner_lbl)
	
	var spacer = Control.new(); spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL; header.add_child(spacer)
	
	# Botón de Cerrar [X] forjado - Agrandado para celulares
	var close_btn = preload("res://scripts/ui/ForgedUIStyle.gd").make_close_button(func():
		if NetworkManager: NetworkManager.send_event("tradeCancel", {})
		node.queue_free()
	, 40.0, "Cerrar")
	close_btn.name = "CloseButton"
	header.add_child(close_btn)
	
	layout.add_child(header)
	layout.add_child(HSeparator.new())
	
	var columns_container = HBoxContainer.new()
	columns_container.name = "Columns"
	columns_container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columns_container.add_theme_constant_override("separation", 15)
	layout.add_child(columns_container)
	
	var col_names = ["TU OFERTA", "SU OFERTA", "BODEGA", "EQUIPADO"]
	var col_ids = ["MySide", "PartnerSide", "InventorySide", "EquippedSide"]
	
	for i in range(4):
		var col = VBoxContainer.new()
		col.name = col_ids[i]
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.size_flags_vertical = Control.SIZE_EXPAND_FILL
		
		var title = Label.new()
		title.text = col_names[i]
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		title.add_theme_color_override("font_color", Color.AQUA)
		col.add_child(title)
		
		var scroll = ScrollContainer.new()
		scroll.name = "ScrollContainer" 
		scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_child(scroll)
		
		var grid = GridContainer.new()
		grid.name = "OfferGrid" if i < 2 else ("InventoryGrid" if i == 2 else "EquippedGrid")
		grid.columns = 3
		grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scroll.add_child(grid)
		
		columns_container.add_child(col)
		if i < 3: columns_container.add_child(VSeparator.new())
	
	var footer = HBoxContainer.new()
	footer.name = "Footer"
	footer.alignment = BoxContainer.ALIGNMENT_CENTER
	layout.add_child(HSeparator.new())
	
	var status = Label.new(); status.name = "StatusLabel"; status.text = "NEGOCIANDO..."; footer.add_child(status)
	var f_spacer = Control.new(); f_spacer.custom_minimum_size.x = 50; footer.add_child(f_spacer)
	
	var confirm = Button.new()
	confirm.name = "ConfirmButton"
	confirm.text = "CONFIRMAR OFERTA"
	confirm.custom_minimum_size = Vector2(200, 45)
	confirm.modulate = Color.CYAN
	footer.add_child(confirm)
	layout.add_child(footer)

# --- v300.280: FUNCIONES DE SOPORTE TRADE ---
func _on_esc_trade_pressed():
	_close_esc_menu()
	is_selecting_trade_target = true
	_trade_select_start_time = Time.get_ticks_msec()
	Input.set_default_cursor_shape(Input.CURSOR_CROSS)
	notify("MODO COMERCIO: SELECCIONA UN PILOTO", "info")

func _cancel_trade_selection():
	is_selecting_trade_target = false
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	for p in get_tree().get_nodes_in_group("remote_players"):
		if is_instance_valid(p):
			p.modulate = Color.WHITE
			p.scale = Vector2.ONE

func _close_esc_menu():
	if is_instance_valid(_esc_menu):
		_esc_menu.visible = false
		UIWindowManager.register_close(_esc_menu)
	_update_icon_state("EscMenu", false)

func _get_entity_under_mouse():
	var m_pos = get_viewport().get_canvas_transform().affine_inverse() * get_viewport().get_mouse_position()
	var best_dist = 60.0
	var best_target = null
	
	for p in get_tree().get_nodes_in_group("remote_players"):
		if is_instance_valid(p):
			var visual_pos = p.get_visual_position() if p.has_method("get_visual_position") else p.global_position
			var dist = visual_pos.distance_to(m_pos)
			
			if dist < best_dist:
				best_dist = dist
				best_target = p
	return best_target

func _find_target_entity(screen_pos: Vector2 = Vector2.ZERO):
	var sp = screen_pos if screen_pos != Vector2.ZERO else get_viewport().get_mouse_position()
	var m_pos = get_viewport().get_canvas_transform().affine_inverse() * sp
	var is_mobile = SettingsManager and SettingsManager.mobile_mode
	var best_dist = 90.0 if is_mobile else 60.0
	var best_target = null
	
	for e in get_tree().get_nodes_in_group("entities"):
		if not is_instance_valid(e) or e.is_dead: continue
		var visual_pos = e.get_visual_position() if e.has_method("get_visual_position") else e.global_position
		var dist = visual_pos.distance_to(m_pos)
		var click_radius = (best_dist + 35.0) if e.get("is_healer_totem") == true else best_dist
		if dist < click_radius and dist < best_dist:
			best_dist = dist
			best_target = e

	for r in get_tree().get_nodes_in_group("resource_nodes"):
		if not is_instance_valid(r) or not r.visible or not r.is_active or r.remaining_stacks <= 0: continue
		var visual_pos = r.get_visual_position() if r.has_method("get_visual_position") else r.global_position
		var dist_v = visual_pos.distance_to(m_pos)
		var dist_g = r.global_position.distance_to(m_pos)
		var dist = minf(dist_v, dist_g)
		if dist < (best_dist + 30.0):
			best_dist = dist
			best_target = r
	
	return best_target

var _events_panel: Control = null
func toggle_events_panel():
	if not is_instance_valid(_events_panel):
		var res = load("res://scenes/ui/EventsPanel.tscn")
		if res:
			_events_panel = res.instantiate()
		else:
			_events_panel = Control.new()
			_events_panel.set_script(load("res://scripts/ui/EventsPanel.gd"))
		add_child(_events_panel)
		
	if _events_panel.has_method("toggle"):
		_events_panel.toggle()
	else:
		_events_panel.visible = !_events_panel.visible

var _housing_panel: Control = null
func toggle_housing_panel():
	if not is_instance_valid(_housing_panel):
		_housing_panel = Control.new()
		_housing_panel.name = "HousingPanel"
		_housing_panel.set_script(load("res://scripts/ui/HousingPanel.gd"))
		add_child(_housing_panel)
		
	if _housing_panel.has_method("toggle"):
		_housing_panel.toggle()
	else:
		_housing_panel.visible = !_housing_panel.visible

var _player_inventory: Control = null
func toggle_player_inventory():
	if not is_instance_valid(_player_inventory):
		var inv_node = get_tree().get_first_node_in_group("player_inventory_ui")
		if is_instance_valid(inv_node):
			_player_inventory = inv_node
		else:
			var res = load("res://scenes/ui/PlayerInventoryUI.tscn")
			if res:
				_player_inventory = res.instantiate()
			else:
				_player_inventory = Control.new()
				_player_inventory.set_script(load("res://scripts/ui/PlayerInventoryUI.gd"))
			var hud_parent = get_parent() if (get_parent() and get_parent() is CanvasLayer) else self
			hud_parent.add_child(_player_inventory)

	if is_instance_valid(_player_inventory):
		if _player_inventory.has_method("toggle"):
			_player_inventory.toggle()
		else:
			_player_inventory.visible = !_player_inventory.visible
		_update_icon_state("Inventory", _player_inventory.visible)
		if _player_inventory.visible:
			notify_tutorial_event("open_inventory")

var _player_map = null

func _ensure_player_map():
	# v906.0: Solo crear/reutilizar la instancia (usado también por la precarga en _ready)
	if is_instance_valid(_player_map):
		return
	var map_node = get_tree().get_first_node_in_group("player_map_ui")
	if is_instance_valid(map_node):
		_player_map = map_node
		return
	var res = load("res://scenes/ui/PlayerMapUI.tscn")
	if res:
		_player_map = res.instantiate()
	else:
		_player_map = Control.new()
		_player_map.set_script(load("res://scripts/ui/PlayerMapUI.gd"))
	var hud_parent = get_parent() if (get_parent() and get_parent() is CanvasLayer) else self
	hud_parent.add_child(_player_map)

func toggle_player_map():
	_ensure_player_map()

	if is_instance_valid(_player_map):
		if _player_map.has_method("toggle"):
			_player_map.toggle()
		else:
			_player_map.visible = !_player_map.visible
		_update_icon_state("Map", _player_map.visible)
		if _player_map.visible:
			notify_tutorial_event("open_map")

var _player_talents = null

func toggle_player_talents():
	if not is_instance_valid(_player_talents):
		var talents_node = get_tree().get_first_node_in_group("player_talents_ui")
		if is_instance_valid(talents_node):
			_player_talents = talents_node
		else:
			var res = load("res://scenes/ui/PlayerTalentsUI.tscn")
			if res:
				_player_talents = res.instantiate()
			else:
				_player_talents = Control.new()
				_player_talents.set_script(load("res://scripts/ui/PlayerTalentsUI.gd"))
			var hud_parent = get_parent() if (get_parent() and get_parent() is CanvasLayer) else self
			hud_parent.add_child(_player_talents)

	if is_instance_valid(_player_talents):
		if _player_talents.has_method("toggle"):
			_player_talents.toggle()
		else:
			_player_talents.visible = !_player_talents.visible
		_update_icon_state("Talents", _player_talents.visible)

var _player_combos = null

func toggle_player_combos():
	if not is_instance_valid(_player_combos):
		var combos_node = get_tree().get_first_node_in_group("player_combos_ui")
		if is_instance_valid(combos_node):
			_player_combos = combos_node
		else:
			_player_combos = Control.new()
			_player_combos.set_script(load("res://scripts/ui/PlayerCombosUI.gd"))
			var hud_parent = get_parent() if (get_parent() and get_parent() is CanvasLayer) else self
			hud_parent.add_child(_player_combos)

	if is_instance_valid(_player_combos):
		if _player_combos.has_method("toggle"):
			_player_combos.toggle()
		else:
			_player_combos.visible = !_player_combos.visible
		_update_icon_state("Combos", _player_combos.visible)

var _player_clan = null

func toggle_player_clan():
	if not is_instance_valid(_player_clan):
		var clan_node = get_tree().get_first_node_in_group("player_clan_ui")
		if is_instance_valid(clan_node):
			_player_clan = clan_node
		else:
			var res = load("res://scenes/ui/PlayerClanUI.tscn")
			if res:
				_player_clan = res.instantiate()
			else:
				_player_clan = Control.new()
				_player_clan.set_script(load("res://scripts/ui/PlayerClanUI.gd"))
			var hud_parent = get_parent() if (get_parent() and get_parent() is CanvasLayer) else self
			hud_parent.add_child(_player_clan)

	if is_instance_valid(_player_clan):
		if _player_clan.has_method("toggle"):
			_player_clan.toggle()
		else:
			_player_clan.visible = !_player_clan.visible
		_update_icon_state("Clan", _player_clan.visible)
		if _player_clan.visible:
			notify_tutorial_event("open_clan")

var _player_stats = null

func toggle_player_stats():
	if not is_instance_valid(_player_stats):
		var stats_node = get_tree().get_first_node_in_group("player_stats_ui")
		if is_instance_valid(stats_node):
			_player_stats = stats_node
		else:
			var res = load("res://scenes/ui/PlayerStatsUI.tscn")
			if res:
				_player_stats = res.instantiate()
			else:
				_player_stats = Control.new()
				_player_stats.set_script(load("res://scripts/ui/PlayerStatsUI.gd"))
			var hud_parent = get_parent() if (get_parent() and get_parent() is CanvasLayer) else self
			hud_parent.add_child(_player_stats)

	if is_instance_valid(_player_stats):
		if _player_stats.has_method("toggle"):
			_player_stats.toggle()
		else:
			_player_stats.visible = !_player_stats.visible
		_update_icon_state("Stats", _player_stats.visible)
		if _player_stats.visible:
			notify_tutorial_event("open_stats")

var _player_party = null

func toggle_player_party():
	if not is_instance_valid(_player_party):
		var party_node = get_tree().get_first_node_in_group("player_party_ui")
		if is_instance_valid(party_node):
			_player_party = party_node
		else:
			var res = load("res://scenes/ui/PlayerPartyUI.tscn")
			if res:
				_player_party = res.instantiate()
			else:
				_player_party = Control.new()
				_player_party.set_script(load("res://scripts/ui/PlayerPartyUI.gd"))
			var hud_parent = get_parent() if (get_parent() and get_parent() is CanvasLayer) else self
			hud_parent.add_child(_player_party)

	if is_instance_valid(_player_party):
		if _player_party.has_method("toggle"):
			_player_party.toggle()
		else:
			_player_party.visible = !_player_party.visible
		_update_icon_state("Squad", _player_party.visible)
		_update_icon_state("Party", _player_party.visible)
		if _player_party.visible:
			notify_tutorial_event("open_party")

var _player_inspect = null

func toggle_player_inspect():
	if not is_instance_valid(_player_inspect):
		var inspect_node = get_tree().get_first_node_in_group("player_inspect_ui")
		if is_instance_valid(inspect_node):
			_player_inspect = inspect_node
		else:
			var res = load("res://scenes/ui/PlayerInspectUI.tscn")
			if res:
				_player_inspect = res.instantiate()
			else:
				_player_inspect = Control.new()
				_player_inspect.set_script(load("res://scripts/ui/PlayerInspectUI.gd"))
			var hud_parent = get_parent() if (get_parent() and get_parent() is CanvasLayer) else self
			hud_parent.add_child(_player_inspect)

	if is_instance_valid(_player_inspect):
		if _player_inspect.has_method("toggle"):
			_player_inspect.toggle()
		elif _player_inspect.has_method("inspect_current_target"):
			_player_inspect.inspect_current_target()
		else:
			_player_inspect.visible = !_player_inspect.visible
		if _player_inspect.visible:
			notify_tutorial_event("open_inspect")

var _player_quests = null

func toggle_player_quests():
	if not is_instance_valid(_player_quests):
		var quests_node = get_tree().get_first_node_in_group("player_quests_ui")
		if is_instance_valid(quests_node):
			_player_quests = quests_node
		else:
			var res = load("res://scenes/ui/PlayerQuestsUI.tscn")
			if res:
				_player_quests = res.instantiate()
			else:
				_player_quests = Control.new()
				_player_quests.set_script(load("res://scripts/ui/PlayerQuestsUI.gd"))
			var hud_parent = get_parent() if (get_parent() and get_parent() is CanvasLayer) else self
			hud_parent.add_child(_player_quests)

	if is_instance_valid(_player_quests):
		if _player_quests.has_method("toggle"):
			_player_quests.toggle()
		else:
			_player_quests.visible = !_player_quests.visible
		_update_icon_state("Quests", _player_quests.visible)
		if _player_quests.visible:
			notify_tutorial_event("open_quests")

func toggle_logistics_menu():
	var inv = get_tree().get_first_node_in_group("main_inventory_ui")
	if not is_instance_valid(inv):
		for node in get_tree().get_nodes_in_group("inventory_ui"):
			if "is_open" in node and node.has_method("toggle") and not node.is_in_group("player_inventory_ui"):
				inv = node
				break
	if is_instance_valid(inv) and inv.has_method("toggle"):
		inv.toggle()


# --- DEFENSA DEL ALTAR: MODAL DE INVITACIÓN ---
var altar_defense_invite_popup: Panel = null
var altar_defense_timer: Timer = null
var altar_defense_time_left: int = 10

func _on_altar_defense_invitation(data: Dictionary):
	if is_instance_valid(altar_defense_invite_popup):
		altar_defense_invite_popup.queue_free()
	if is_instance_valid(altar_defense_timer):
		altar_defense_timer.queue_free()

	var timeout_ms = data.get("timeoutMs", 10000)
	var leader_name = data.get("leaderName", "LÍDER")
	altar_defense_time_left = int(timeout_ms / 1000)

	altar_defense_invite_popup = Panel.new()
	altar_defense_invite_popup.custom_minimum_size = Vector2(320, 160)
	altar_defense_invite_popup.name = "AltarDefenseInvitePopup"

	var sb = StyleBoxFlat.new()
	sb.bg_color = Color(0.02, 0.02, 0.05, 0.95)
	sb.border_width_left = 3
	sb.border_width_top = 3
	sb.border_width_right = 3
	sb.border_width_bottom = 3
	sb.border_color = Color(0, 0.8, 1) # Cyan
	sb.set_corner_radius_all(6)
	altar_defense_invite_popup.add_theme_stylebox_override("panel", sb)

	var vbox = VBoxContainer.new()
	vbox.name = "VBox"
	vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 12)
	altar_defense_invite_popup.add_child(vbox)

	var title = Label.new()
	title.text = "DEFENSA DEL ALTAR"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_color_override("font_color", Color(0, 0.8, 1))
	title.add_theme_font_size_override("font_size", 14)
	vbox.add_child(title)

	var info = Label.new()
	info.text = leader_name + " quiere inscribir al grupo en Defensa del Altar."
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	info.add_theme_font_size_override("font_size", 13)
	vbox.add_child(info)

	var count_lbl = Label.new()
	count_lbl.name = "CountdownLabel"
	count_lbl.text = "Tiempo restante: " + str(altar_defense_time_left) + "s"
	count_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	count_lbl.add_theme_color_override("font_color", Color.YELLOW)
	vbox.add_child(count_lbl)

	var hbox = HBoxContainer.new()
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	hbox.add_theme_constant_override("separation", 20)
	vbox.add_child(hbox)

	var btn_acc = Button.new()
	btn_acc.text = "ACEPTAR"
	btn_acc.modulate = Color.GREEN
	btn_acc.pressed.connect(func():
		NetworkManager.send_event("acceptAltarDefenseInvite", {})
		_close_altar_defense_invite()
	)
	hbox.add_child(btn_acc)

	var btn_rej = Button.new()
	btn_rej.text = "RECHAZAR"
	btn_rej.modulate = Color.RED
	btn_rej.pressed.connect(func():
		NetworkManager.send_event("rejectAltarDefenseInvite", {})
		_close_altar_defense_invite()
	)
	hbox.add_child(btn_rej)

	add_child(altar_defense_invite_popup)
	altar_defense_invite_popup.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	altar_defense_invite_popup.pivot_offset = altar_defense_invite_popup.custom_minimum_size / 2.0
	altar_defense_invite_popup.scale = Vector2.ZERO

	var tw = create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(altar_defense_invite_popup, "scale", Vector2.ONE, 0.4)

	# Timer for countdown
	altar_defense_timer = Timer.new()
	altar_defense_timer.wait_time = 1.0
	altar_defense_timer.autostart = true
	altar_defense_timer.timeout.connect(func():
		altar_defense_time_left -= 1
		if altar_defense_time_left <= 0:
			_close_altar_defense_invite()
		else:
			if is_instance_valid(altar_defense_invite_popup):
				var lbl = altar_defense_invite_popup.get_node_or_null("VBox/CountdownLabel")
				if lbl:
					lbl.text = "Tiempo restante: " + str(altar_defense_time_left) + "s"
	)
	add_child(altar_defense_timer)

func _close_altar_defense_invite():
	if is_instance_valid(altar_defense_timer):
		altar_defense_timer.queue_free()
	if is_instance_valid(altar_defense_invite_popup):
		var tw = create_tween()
		tw.tween_property(altar_defense_invite_popup, "scale", Vector2.ZERO, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
		tw.finished.connect(altar_defense_invite_popup.queue_free)

func _on_altar_defense_cancelled(data):
	_close_altar_defense_invite()
	var reason = data.get("reason", "Inscripción cancelada.")
	notify("EVENTO CANCELADO: " + reason.to_upper(), "warn")

func _on_altar_defense_success(_data):
	_close_altar_defense_invite()
	notify("¡EVENTO DE ALTARES INICIADO! PREPÁRATE...", "success")

# --- SISTEMA DE VISUALIZACIÓN DE ESTADOS HUD v266.360 ---
var _status_effects_panel: Control = null
var _status_hbox: HBoxContainer = null

# --- SISTEMA DE TARGET FRAME (TARGET + DEBUFFS) ---
var _target_entity: Node2D = null
var _target_press_pos: Vector2 = Vector2.ZERO
var _target_pressed: bool = false
var _target_entity_pressed: bool = false
var _target_frame: Control = null
var _target_vbox: VBoxContainer = null
var _target_name_lbl: Label = null
var _target_speed_lbl: Label = null
var _target_debuff_hbox: HBoxContainer = null
var _target_casts_vbox: VBoxContainer = null
var _target_hp_bar: ColorRect = null
var _target_hp_bg: ColorRect = null
var _target_hp_lbl: Label = null
var _target_sh_bar: ColorRect = null
var _target_sh_bg: ColorRect = null
var _target_sh_lbl: Label = null
var _hp_ratio: float = 1.0
var _sh_ratio: float = 1.0

# Previsualización 3D (Target Frame AAA)
var _target_viewport_container: SubViewportContainer = null
var _target_viewport: SubViewport = null
var _target_preview_root: Node3D = null
var _target_preview_cam: Camera3D = null
var _target_model_holder: Node3D = null
var _last_previewed_glb: String = ""

func _setup_combat_meter():
	if _combat_meter: return
	var script_res = load("res://scripts/ui/CombatMeter.gd")
	if not script_res: return
	_combat_meter = PanelContainer.new()
	_combat_meter.name = "CombatMeter"
	_combat_meter.set_script(script_res)
	_combat_meter.visible = false
	_combat_meter.top_level = true
	_combat_meter.pivot_offset = Vector2.ZERO
	_combat_meter.modulate = Color(1, 1, 1, 1) # Asegurar 100% de opacidad inicial por defecto
	add_child(_combat_meter)

func _setup_status_effects_panel():
	if get_node_or_null("StatusEffects"): return
	
	_status_effects_panel = PanelContainer.new()
	_status_effects_panel.name = "StatusEffects"
	_status_effects_panel.custom_minimum_size = Vector2(500, 55)
	_status_effects_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	
	# Contenedor invisible (StyleBoxEmpty)
	var sb = StyleBoxEmpty.new()
	_status_effects_panel.add_theme_stylebox_override("panel", sb)
	
	_status_hbox = HBoxContainer.new()
	_status_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	_status_hbox.add_theme_constant_override("separation", 6)
	_status_hbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status_hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status_effects_panel.add_child(_status_hbox)
	
	add_child(_status_effects_panel)
	_status_effects_panel.top_level = true
	_status_effects_panel.pivot_offset = Vector2.ZERO

func _get_cooldown_shader() -> Shader:
	if _cooldown_shader == null:
		_cooldown_shader = Shader.new()
		_cooldown_shader.code = "shader_type canvas_item;
render_mode blend_mix;
uniform float progress : hint_range(0.0, 1.0) = 1.0;
void fragment() {
	vec2 uv = UV - vec2(0.5);
	float angle = atan(uv.y, uv.x);
	float target_angle = (angle + PI) / (2.0 * PI);
	target_angle = fract(target_angle + 0.25);
	if (target_angle >= 1.0 - progress) {
		COLOR = vec4(0.0, 0.0, 0.0, 0.55);
	} else {
		COLOR = vec4(0.0);
	}
}"
	return _cooldown_shader

func _get_effect_info(type_key: String, p_node = null) -> Dictionary:
	if is_instance_valid(p_node) and "dynamic_buff_meta" in p_node:
		var dyn = p_node.dynamic_buff_meta.get(type_key, null)
		if typeof(dyn) == TYPE_DICTIONARY:
			var b_state := 2 if bool(dyn.get("is_max", false)) else (1 if bool(dyn.get("ready", false)) else 0)
			return {"icon": str(dyn.get("icon", "⚡")), "color": dyn.get("color", Color("#ffe066")), "border_state": b_state}
	var clean_key = type_key.to_lower().replace("_", "")
	for se_key in Entity.DEBUFF_MAP:
		var info = Entity.DEBUFF_MAP[se_key]
		if se_key.to_lower() == clean_key or info.type.to_lower() == clean_key:
			return {"icon": info.icon, "color": info.color, "border_state": 0}
	for b_key in Entity.BUFF_MAP:
		var info = Entity.BUFF_MAP[b_key]
		if b_key.to_lower() == clean_key or b_key.to_lower().replace("_", "") == clean_key:
			return {"icon": info.icon, "color": info.color, "border_state": 0}
	return {"icon": "🛡️", "color": Color(0.5, 0.5, 0.5), "border_state": 0}

func _update_status_effects_ui():
	if not _status_hbox: return
	
	var p_node = get_tree().get_first_node_in_group("player")
	if not is_instance_valid(p_node):
		_status_effects_panel.visible = false
		return
		
	var is_any_status = not p_node.debuffs.is_empty()
	
	if is_editing_layout:
		_status_effects_panel.visible = true
	else:
		_status_effects_panel.visible = is_any_status
		
	if not _status_effects_panel.visible:
		return
		
	if is_editing_layout and not is_any_status:
		_sync_preview_status_boxes()
		return

	# Limpiar cajas de vista previa si existían
	for child in _status_hbox.get_children():
		if child.has_meta("is_preview"):
			child.queue_free()

	# Eliminar cajas de debuffs que expiraron
	for child in _status_hbox.get_children():
		if not child.has_meta("is_preview"):
			var k = child.get_meta("debuff_key", "")
			if k != "" and not p_node.debuffs.has(k):
				child.queue_free()

	# Crear o actualizar en tiempo real sin destruir el árbol UI por frame
	for key in p_node.debuffs:
		var d = p_node.debuffs[key]
		var info = _get_effect_info(key, p_node)
		var icon = info.icon
		var color = info.color
		var box_color = Color(color.r, color.g, color.b, 0.7)
		
		var time_left = maxf(0.0, d.time_left)
		var total = d.total
		var progress = (time_left / total) if total > 0.01 else 0.0
		
		var txt = "%.1f" % time_left
		if d.stacks > 1:
			txt = "%dx" % d.stacks + txt
			
		_update_or_create_status_box(key, icon, txt, box_color, progress, int(info.get("border_state", 0)))

func _sync_preview_status_boxes():
	var children = _status_hbox.get_children()
	if children.size() == 6 and children[0].has_meta("is_preview"):
		return
	for child in children:
		child.queue_free()
	_add_status_box("❄️", "3.0", Color(0.0, 0.7, 1.0, 0.7), 0.7, true)
	_add_status_box("💚", "3x 4.5", Color(0.0, 0.8, 0.2, 0.7), 0.5, true)
	_add_status_box("⚡", "4x 5.0", Color(1.0, 0.8, 0.0, 0.7), 0.9, true)
	_add_status_box("🩸", "2.1", Color(0.9, 0.1, 0.1, 0.7), 0.3, true)
	_add_status_box("🧪", "5.0", Color(0.7, 0.1, 0.9, 0.7), 0.2, true)
	_add_status_box("🛡️", "1.5", Color(0.5, 0.5, 0.5, 0.7), 0.8, true)

func _update_or_create_status_box(key: String, emoji: String, text: String, color: Color, progress: float = 0.0, border_state: int = 0):
	var box: PanelContainer = null
	for child in _status_hbox.get_children():
		if child.get_meta("debuff_key", "") == key:
			box = child
			break
			
	if not is_instance_valid(box):
		box = PanelContainer.new()
		box.name = "StatusBox_" + key
		box.set_meta("debuff_key", key)
		box.custom_minimum_size = Vector2(32, 32)
		box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		box.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		
		var sb = StyleBoxFlat.new()
		sb.bg_color = color
		sb.border_width_left = 1; sb.border_width_top = 1
		sb.border_width_right = 1; sb.border_width_bottom = 1
		sb.border_color = Color(1, 1, 1, 0.25)
		sb.set_corner_radius_all(4)
		box.add_theme_stylebox_override("panel", sb)
		
		var icon_lbl = Label.new()
		icon_lbl.name = "IconLabel"
		icon_lbl.text = emoji
		icon_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		icon_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		icon_lbl.add_theme_font_size_override("font_size", 20)
		icon_lbl.modulate.a = 0.55
		icon_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(icon_lbl)
		
		var overlay = ColorRect.new()
		overlay.name = "OverlayRect"
		overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var mat = ShaderMaterial.new()
		mat.shader = _get_cooldown_shader()
		overlay.material = mat
		box.add_child(overlay)
		
		var txt_lbl = Label.new()
		txt_lbl.name = "TextLabel"
		txt_lbl.text = text
		txt_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		txt_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		txt_lbl.add_theme_font_size_override("font_size", 12)
		txt_lbl.add_theme_color_override("font_color", Color.WHITE)
		txt_lbl.add_theme_color_override("font_outline_color", Color.BLACK)
		txt_lbl.add_theme_constant_override("outline_size", 3)
		txt_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(txt_lbl)
		
		_status_hbox.add_child(box)

	# Actualización reactiva sin instanciación repetida ni tirones de layout
	var cur_icon_lbl = box.get_node_or_null("IconLabel") as Label
	if is_instance_valid(cur_icon_lbl) and cur_icon_lbl.text != emoji:
		cur_icon_lbl.text = emoji

	var cur_sb = box.get_theme_stylebox("panel")
	if cur_sb is StyleBoxFlat:
		if cur_sb.bg_color != color:
			cur_sb.bg_color = color
		if int(box.get_meta("last_border_state", -1)) != border_state:
			box.set_meta("last_border_state", border_state)
			var bw := 2 if border_state > 0 else 1
			cur_sb.border_width_left = bw
			cur_sb.border_width_top = bw
			cur_sb.border_width_right = bw
			cur_sb.border_width_bottom = bw
			if border_state == 2:
				cur_sb.border_color = Color(1.0, 0.85, 0.2, 1.0)
			elif border_state == 1:
				cur_sb.border_color = Color(0.45, 0.95, 1.0, 0.95)
			else:
				cur_sb.border_color = Color(1.0, 1.0, 1.0, 0.25)

	var cur_txt_lbl = box.get_node_or_null("TextLabel") as Label
	if is_instance_valid(cur_txt_lbl) and cur_txt_lbl.text != text:
		cur_txt_lbl.text = text
		
	var cur_overlay = box.get_node_or_null("OverlayRect") as ColorRect
	if is_instance_valid(cur_overlay) and cur_overlay.material is ShaderMaterial:
		(cur_overlay.material as ShaderMaterial).set_shader_parameter("progress", progress)

func update_skill_slots():
	if not is_instance_valid(skills_hud):
		return
	for slot in skills_hud.get_children():
		if slot is Control and "Slot" in slot.name:
			if slot.has_meta("last_skill_icon_path"):
				slot.remove_meta("last_skill_icon_path")
			var icon = slot.get_node_or_null("SkillIconRect")
			if is_instance_valid(icon):
				icon.queue_free()
	skills_hud.clear_icon_cache()

func _add_status_box(emoji: String, text: String, color: Color, progress: float = 0.0, is_preview: bool = false):
	var box = PanelContainer.new()
	if is_preview:
		box.set_meta("is_preview", true)
	box.custom_minimum_size = Vector2(32, 32)
	box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	box.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	
	var sb = StyleBoxFlat.new()
	sb.bg_color = color
	sb.border_width_left = 1; sb.border_width_top = 1
	sb.border_width_right = 1; sb.border_width_bottom = 1
	sb.border_color = Color(1, 1, 1, 0.25)
	sb.set_corner_radius_all(4)
	box.add_theme_stylebox_override("panel", sb)
	
	var icon_lbl = Label.new()
	icon_lbl.text = emoji
	icon_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	icon_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	icon_lbl.add_theme_font_size_override("font_size", 20)
	icon_lbl.modulate.a = 0.55
	icon_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(icon_lbl)
	
	if progress > 0.0:
		var overlay = ColorRect.new()
		overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var mat = ShaderMaterial.new()
		mat.shader = _get_cooldown_shader()
		mat.set_shader_parameter("progress", progress)
		overlay.material = mat
		box.add_child(overlay)
	
	var txt_lbl = Label.new()
	txt_lbl.text = text
	txt_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	txt_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	txt_lbl.add_theme_font_size_override("font_size", 12)
	txt_lbl.add_theme_color_override("font_color", Color.WHITE)
	txt_lbl.add_theme_color_override("font_outline_color", Color.BLACK)
	txt_lbl.add_theme_constant_override("outline_size", 3)
	txt_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(txt_lbl)
	
	_status_hbox.add_child(box)



# --- SISTEMA DE TARGET FRAME (TARGET + DEBUFFS) ---
func _setup_target_frame():
	if _target_frame: return
	var forged = preload("res://scripts/ui/ForgedUIStyle.gd")
	
	_target_frame = PanelContainer.new()
	_target_frame.name = "TargetFrame"
	_target_frame.theme = forged.get_theme()
	_target_frame.custom_minimum_size = Vector2(276, 0)
	_target_frame.pivot_offset = Vector2(138, 42.0)
	forged.apply_forged_chrome(_target_frame, false, false)

	var tf_margin = MarginContainer.new()
	tf_margin.name = "TargetMargin"
	tf_margin.add_theme_constant_override("margin_left", 10)
	tf_margin.add_theme_constant_override("margin_right", 10)
	tf_margin.add_theme_constant_override("margin_top", 8)
	tf_margin.add_theme_constant_override("margin_bottom", 8)
	_target_frame.add_child(tf_margin)
	
	# Contenedor Vertical Exterior: arriba avatar + barras de vida/escudo, abajo barras de casteo dinámicas
	var outer_vbox = VBoxContainer.new()
	outer_vbox.name = "OuterVBox"
	outer_vbox.add_theme_constant_override("separation", 6)
	tf_margin.add_child(outer_vbox)

	# HBoxContainer principal para separar preview e información
	var main_hbox = HBoxContainer.new()
	main_hbox.name = "MainHBox"
	main_hbox.add_theme_constant_override("separation", 8)
	outer_vbox.add_child(main_hbox)
	
	# 1. Viewport 3D directo (a la izquierda, sin contenedor de fondo)
	_target_viewport_container = SubViewportContainer.new()
	_target_viewport_container.name = "ViewportContainer"
	_target_viewport_container.custom_minimum_size = Vector2(64, 64)
	_target_viewport_container.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	main_hbox.add_child(_target_viewport_container)
	
	_target_viewport = SubViewport.new()
	_target_viewport.name = "Viewport"
	_target_viewport.size = Vector2i(64, 64)
	_target_viewport.transparent_bg = true
	_target_viewport.own_world_3d = true
	_target_viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	_target_viewport_container.add_child(_target_viewport)
	
	_target_preview_root = Node3D.new()
	_target_preview_root.name = "PreviewRoot"
	_target_viewport.add_child(_target_preview_root)
	
	_target_preview_cam = Camera3D.new()
	_target_preview_cam.name = "Camera3D"
	_target_preview_cam.projection = Camera3D.PROJECTION_PERSPECTIVE
	_target_preview_cam.fov = 40.0
	_target_preview_cam.look_at_from_position(Vector3(0, 0.5, 1.8), Vector3(0, 0.1, 0))
	_target_preview_root.add_child(_target_preview_cam)
	
	var target_light = DirectionalLight3D.new()
	target_light.name = "Light3D"
	target_light.rotation_degrees = Vector3(-45, 35, 0)
	target_light.light_energy = 2.0
	_target_preview_root.add_child(target_light)
	
	_target_model_holder = Node3D.new()
	_target_model_holder.name = "ModelHolder"
	_target_preview_root.add_child(_target_model_holder)
	
	# 2. Contenedor de información (a la derecha)
	_target_vbox = VBoxContainer.new()
	_target_vbox.name = "InfoVBox"
	_target_vbox.add_theme_constant_override("separation", 1)
	var margin = 2
	_target_vbox.add_theme_constant_override("margin_left", margin)
	_target_vbox.add_theme_constant_override("margin_right", margin)
	_target_vbox.add_theme_constant_override("margin_top", margin)
	_target_vbox.add_theme_constant_override("margin_bottom", margin)
	_target_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main_hbox.add_child(_target_vbox)
	
	var header = HBoxContainer.new()
	_target_vbox.add_child(header)
	
	_target_name_lbl = Label.new()
	_target_name_lbl.theme_type_variation = &"ForgedTitle"
	_target_name_lbl.add_theme_font_size_override("font_size", 14)
	_target_name_lbl.add_theme_color_override("font_color", forged.TEXT_TITLE)
	_target_name_lbl.add_theme_color_override("font_outline_color", Color.BLACK)
	_target_name_lbl.add_theme_constant_override("outline_size", 3)
	_target_name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_target_name_lbl.clip_text = true
	header.add_child(_target_name_lbl)

	_target_speed_lbl = Label.new()
	_target_speed_lbl.text = ""
	_target_speed_lbl.add_theme_font_size_override("font_size", 12)
	_target_speed_lbl.add_theme_color_override("font_color", Color(0.98, 0.80, 0.08))
	_target_speed_lbl.add_theme_color_override("font_outline_color", Color.BLACK)
	_target_speed_lbl.add_theme_constant_override("outline_size", 3)
	_target_speed_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header.add_child(_target_speed_lbl)
	
	var close_btn = forged.make_close_button(func():
		if is_editing_layout:
			return
		clear_target()
	, 18.0, "Soltar objetivo")
	header.add_child(close_btn)

	var make_bar_frame := func() -> PanelContainer:
		var bf = PanelContainer.new()
		bf.custom_minimum_size = Vector2(0, 16)
		var bsb = StyleBoxFlat.new()
		bsb.bg_color = Color(0.024, 0.022, 0.020, 0.96)
		bsb.border_color = Color(0.46, 0.37, 0.24, 0.72)
		bsb.set_border_width_all(1)
		bsb.set_corner_radius_all(2)
		bsb.content_margin_left = 1
		bsb.content_margin_right = 1
		bsb.content_margin_top = 1
		bsb.content_margin_bottom = 1
		bf.add_theme_stylebox_override("panel", bsb)
		return bf
	
	# HP bar (Vida - arriba)
	var hp_frame: PanelContainer = make_bar_frame.call()
	_target_vbox.add_child(hp_frame)

	var hp_container = Control.new()
	hp_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hp_container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	hp_frame.add_child(hp_container)
	
	_target_hp_bg = ColorRect.new()
	_target_hp_bg.color = Color(0.05, 0.12, 0.07, 0.75)
	_target_hp_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hp_container.add_child(_target_hp_bg)
	
	_target_hp_bar = ColorRect.new()
	_target_hp_bar.color = Color(0.13, 0.77, 0.37, 0.96)
	_target_hp_bar.anchor_top = 0.0
	_target_hp_bar.anchor_bottom = 1.0
	_target_hp_bar.anchor_left = 0.0
	_target_hp_bar.anchor_right = 1.0
	hp_container.add_child(_target_hp_bar)
	
	_target_hp_lbl = Label.new()
	_target_hp_lbl.add_theme_font_size_override("font_size", 12)
	_target_hp_lbl.add_theme_color_override("font_color", Color(0.96, 0.95, 0.92))
	_target_hp_lbl.add_theme_color_override("font_outline_color", Color.BLACK)
	_target_hp_lbl.add_theme_constant_override("outline_size", 3)
	_target_hp_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_target_hp_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hp_container.add_child(_target_hp_lbl)
	_target_hp_lbl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	
	# Shield bar (Escudo - abajo)
	var sh_frame: PanelContainer = make_bar_frame.call()
	_target_vbox.add_child(sh_frame)

	var sh_container = Control.new()
	sh_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sh_container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sh_frame.add_child(sh_container)
	
	_target_sh_bg = ColorRect.new()
	_target_sh_bg.color = Color(0.04, 0.10, 0.16, 0.75)
	_target_sh_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sh_container.add_child(_target_sh_bg)
	
	_target_sh_bar = ColorRect.new()
	_target_sh_bar.color = Color(0.22, 0.74, 0.97, 0.96)
	_target_sh_bar.anchor_top = 0.0
	_target_sh_bar.anchor_bottom = 1.0
	_target_sh_bar.anchor_left = 0.0
	_target_sh_bar.anchor_right = 1.0
	sh_container.add_child(_target_sh_bar)
	
	_target_sh_lbl = Label.new()
	_target_sh_lbl.add_theme_font_size_override("font_size", 12)
	_target_sh_lbl.add_theme_color_override("font_color", Color(0.96, 0.95, 0.92))
	_target_sh_lbl.add_theme_color_override("font_outline_color", Color.BLACK)
	_target_sh_lbl.add_theme_constant_override("outline_size", 3)
	_target_sh_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_target_sh_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	sh_container.add_child(_target_sh_lbl)
	_target_sh_lbl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	
	# Debuff / Combo icons row (centrado en todo el ancho debajo del retrato y barras)
	_target_debuff_hbox = HBoxContainer.new()
	_target_debuff_hbox.add_theme_constant_override("separation", 4)
	_target_debuff_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	_target_debuff_hbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_target_debuff_hbox.visible = false
	outer_vbox.add_child(_target_debuff_hbox)
	
	# Cast bars container (a todo el ancho en outer_vbox, se expande hacia abajo dinámicamente)
	_target_casts_vbox = VBoxContainer.new()
	_target_casts_vbox.name = "TargetCastsVBox"
	_target_casts_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_target_casts_vbox.add_theme_constant_override("separation", 4)
	outer_vbox.add_child(_target_casts_vbox)
	
	add_child(_target_frame)
	_target_frame.top_level = true
	_target_frame.position = Vector2(540, 80)

func set_target(entity):
	if is_instance_valid(entity) and (entity.get("in_strange_dimension") == true or entity.get("is_in_strange_dimension") == true):
		return
	if _target_entity == entity: return
	
	# Limpiar selección anterior
	if is_instance_valid(_target_entity):
		if "debuffs_updated" in _target_entity and _target_entity.debuffs_updated.is_connected(_update_target_debuffs):
			_target_entity.debuffs_updated.disconnect(_update_target_debuffs)
		if "is_selected" in _target_entity:
			_target_entity.is_selected = false
	
	_target_entity = entity
	
	if not is_instance_valid(entity):
		clear_target()
		return
	
	if "is_selected" in entity:
		entity.is_selected = true
	_target_frame.visible = true
	
	if "debuffs_updated" in entity:
		if entity.debuffs_updated.is_connected(_update_target_debuffs):
			entity.debuffs_updated.disconnect(_update_target_debuffs)
		entity.debuffs_updated.connect(_update_target_debuffs)
	
	_update_target_frame()
	_update_target_debuffs()
	_update_3d_target_preview(entity)

func clear_target():
	if is_instance_valid(_target_entity):
		if "debuffs_updated" in _target_entity and _target_entity.debuffs_updated.is_connected(_update_target_debuffs):
			_target_entity.debuffs_updated.disconnect(_update_target_debuffs)
		if "is_selected" in _target_entity:
			_target_entity.is_selected = false
	_target_entity = null
	if _target_frame: _target_frame.visible = false
	if is_instance_valid(_target_sh_bg) and is_instance_valid(_target_sh_bg.get_parent()):
		_target_sh_bg.get_parent().visible = true
	if is_instance_valid(_target_hp_bg):
		_target_hp_bg.color = Color(0, 0.4, 0, 0.2)
	if is_instance_valid(_target_casts_vbox):
		for child in _target_casts_vbox.get_children():
			child.free()
	_clear_3d_target_preview()
	_last_previewed_glb = ""

func _update_target_frame():
	if not is_instance_valid(_target_frame): return
	
	# En modo edición, mostrar siempre para poder posicionarlo
	if is_editing_layout:
		if not _target_frame.visible:
			_target_frame.visible = true
		return
	
	if not _target_frame.visible: return
	if not is_instance_valid(_target_entity) or _target_entity.get("is_dead") == true or not _target_entity.visible or _target_entity.get("in_strange_dimension") == true or _target_entity.get("is_in_strange_dimension") == true:
		clear_target()
		return
		
	# Si es un nodo de recurso y está agotado o inactivo
	if _target_entity.get("is_resource_node") == true and (_target_entity.get("remaining_stacks") <= 0 or not _target_entity.get("is_active")):
		clear_target()
		return

	# Deseleccionar si la entidad se pierde de vista físicamente (por niebla / culling visual del motor)
	if _target_entity.has_meta("_was_screen_visible") and not _target_entity.get_meta("_was_screen_visible"):
		clear_target()
		return
		
	# Deseleccionar si está fuera del rango de visión dinámico del jugador (radar de la nave)
	var player = get_tree().get_first_node_in_group("player")
	if is_instance_valid(player):
		var vision_r = 1300.0
		if "vision_range" in player:
			vision_r = player.vision_range
		var dist = player.global_position.distance_to(_target_entity.global_position)
		if dist > vision_r:
			clear_target()
			return
	
	var ent = _target_entity

	# Caso Nodo de Recurso (muestra Stacks en vivo y oculta escudo)
	if ent.get("is_resource_node") == true:
		_target_name_lbl.text = ent.username if ("username" in ent and ent.username != "") else "Recurso"
		if is_instance_valid(_target_speed_lbl):
			_target_speed_lbl.visible = false
		
		# Ocultar barra de escudo para recursos
		if is_instance_valid(_target_sh_bg) and is_instance_valid(_target_sh_bg.get_parent()):
			_target_sh_bg.get_parent().visible = false
			
		# Configurar barra de HP como barra de Stacks
		if is_instance_valid(_target_hp_bg):
			_target_hp_bg.color = Color(0.4, 0.25, 0.05, 0.3)
		var rem_s = int(ent.get("remaining_stacks"))
		var tot_s = max(1, int(ent.get("total_stacks")))
		_hp_ratio = clamp(float(rem_s) / float(tot_s), 0.0, 1.0)
		_target_hp_bar.anchor_right = _hp_ratio
		_target_hp_bar.offset_right = 0.0
		_target_hp_bar.color = Color(0.98, 0.57, 0.24) # Naranja ámbar SciFi
		_target_hp_lbl.text = "Stacks: %d / %d" % [rem_s, tot_s]
		
		_update_target_casts()
		_update_target_debuffs()
		return

	# Caso normal (Enemigos / Jugadores)
	var max_sh = int(ent.max_shield) if "max_shield" in ent else 0
	if is_instance_valid(_target_sh_bg) and is_instance_valid(_target_sh_bg.get_parent()):
		_target_sh_bg.get_parent().visible = (max_sh > 0)
	if is_instance_valid(_target_hp_bg):
		_target_hp_bg.color = Color(0, 0.4, 0, 0.2)
	
	var name_text = ent.username
	if "clan_tag" in ent and ent.clan_tag != "":
		name_text = "[%s] %s" % [ent.clan_tag, ent.username]
	_target_name_lbl.text = name_text

	if is_instance_valid(_target_speed_lbl):
		_target_speed_lbl.visible = true
		var spd := 0
		if ent.has_method("get_effective_move_speed"):
			spd = int(ent.get_effective_move_speed())
		elif "speed" in ent:
			spd = roundi(float(ent.speed))
		var se = ent.status_effects if ("status_effects" in ent and typeof(ent.status_effects) == TYPE_DICTIONARY) else {}
		var is_immobilized = (spd <= 0) or bool(se.get("stunned", false)) or bool(se.get("frozen", false)) or bool(se.get("rooted", false))
		var is_slowed = bool(se.get("slowed", false)) or (ent.get("slow_timer") != null and float(ent.get("slow_timer")) > 0.0) or (ent.get("slow_points") != null and float(ent.get("slow_points")) > 0.0) or (ent.get("_freeze_slow_val") != null and float(ent.get("_freeze_slow_val")) > 0.5) or ("debuffs" in ent and ent.debuffs.has("slow"))
		if is_immobilized:
			_target_speed_lbl.text = "🚀 0"
			_target_speed_lbl.add_theme_color_override("font_color", Color(1.0, 0.35, 0.35))
		elif is_slowed:
			_target_speed_lbl.text = "🚀 %d" % spd
			_target_speed_lbl.add_theme_color_override("font_color", Color(0.0, 0.78, 1.0))
		else:
			_target_speed_lbl.text = "🚀 %d" % spd
			_target_speed_lbl.add_theme_color_override("font_color", Color(1.0, 0.9, 0.2))
	
	var hp_bar = int(ent._display_hp) if "_display_hp" in ent else int(ent.current_hp)
	var max_hp = int(ent.max_hp) if "max_hp" in ent else 1
	var sh_bar = int(ent._display_shield) if "_display_shield" in ent else int(ent.current_shield)
	
	var hp_text = roundi(ent.current_hp) if "current_hp" in ent else 0
	var sh_text = roundi(ent.current_shield) if "current_shield" in ent else 0
	
	_hp_ratio = clamp(hp_bar / float(max_hp) if max_hp > 0 else 0.0, 0.0, 1.0)
	_sh_ratio = clamp(sh_bar / float(max_sh) if max_sh > 0 else 0.0, 0.0, 1.0)
	
	_target_hp_bar.anchor_right = _hp_ratio
	_target_hp_bar.offset_right = 0.0
	_target_hp_bar.color = Color(0.13, 0.77, 0.37, 0.96) if _hp_ratio > 0.3 else Color(0.94, 0.27, 0.27, 0.96)
	_target_hp_lbl.text = "%d" % hp_text
	
	_target_sh_bar.anchor_right = _sh_ratio
	_target_sh_bar.offset_right = 0.0
	_target_sh_lbl.text = "%d" % sh_text
	
	_update_target_casts()
	_update_target_debuffs()

func _format_seconds(sec: float) -> String:
	var rounded = snappedf(sec, 0.1)
	if is_equal_approx(rounded, roundf(rounded)):
		return "%ds" % [int(roundf(rounded))]
	return "%.1fs" % [rounded]

func _update_target_casts():
	if not is_instance_valid(_target_casts_vbox): return
	
	if not is_instance_valid(_target_entity) or _target_entity.get("is_dead") == true:
		for child in _target_casts_vbox.get_children():
			child.free()
		return

	# Si es un nodo de recurso: barra de casteo con contador en segundos en vivo
	if _target_entity.get("is_resource_node") == true:
		var is_coll = bool(_target_entity.get("collecting"))
		var g_time = float(_target_entity.get("gather_time"))
		var elap = float(_target_entity.get("collect_elapsed"))
		
		var bar_node_name = "TargetCastBar_Resource"
		if is_coll and g_time > 0.0:
			var prog = clampf(elap / maxf(0.01, g_time), 0.0, 1.0)
			var cast_color = Color(0.22, 0.74, 0.97) # Cyan recolección
			var display_name = "Recolectando... %s / %s" % [_format_seconds(elap), _format_seconds(g_time)]
			
			var bar_container: Control = _target_casts_vbox.get_node_or_null(bar_node_name)
			if not is_instance_valid(bar_container):
				bar_container = Control.new()
				bar_container.name = bar_node_name
				bar_container.custom_minimum_size = Vector2(0, 16)
				bar_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				bar_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
				
				var bg_panel = Panel.new()
				bg_panel.name = "BG"
				bg_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
				bg_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
				var style_bg = StyleBoxFlat.new()
				style_bg.bg_color = Color(0.03, 0.03, 0.06, 0.95)
				style_bg.border_width_left = 1; style_bg.border_width_top = 1
				style_bg.border_width_right = 1; style_bg.border_width_bottom = 1
				style_bg.border_color = Color(0.0, 0.0, 0.0, 1.0)
				style_bg.corner_radius_top_left = 3; style_bg.corner_radius_top_right = 3
				style_bg.corner_radius_bottom_left = 3; style_bg.corner_radius_bottom_right = 3
				bg_panel.add_theme_stylebox_override("panel", style_bg)
				bar_container.add_child(bg_panel)
				
				var fill_clip = Control.new()
				fill_clip.name = "FillClip"
				fill_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
				fill_clip.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
				fill_clip.clip_contents = true
				bar_container.add_child(fill_clip)
				
				var fg = ColorRect.new()
				fg.name = "FG"
				fg.mouse_filter = Control.MOUSE_FILTER_IGNORE
				fg.color = cast_color
				fg.anchor_left = 0.0
				fg.anchor_top = 0.0
				fg.anchor_bottom = 1.0
				fg.anchor_right = prog
				fg.offset_left = 0.0
				fg.offset_top = 0.0
				fg.offset_right = 0.0
				fg.offset_bottom = 0.0
				fill_clip.add_child(fg)
				
				var lbl = Label.new()
				lbl.name = "Label"
				lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
				lbl.text = display_name
				lbl.horizontal_alignment = HorizontalAlignment.HORIZONTAL_ALIGNMENT_CENTER
				lbl.vertical_alignment = VerticalAlignment.VERTICAL_ALIGNMENT_CENTER
				lbl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
				lbl.add_theme_color_override("font_color", Color(1, 1, 1, 1))
				lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 1))
				lbl.add_theme_constant_override("outline_size", 2)
				lbl.add_theme_font_size_override("font_size", 12)
				bar_container.add_child(lbl)
				
				_target_casts_vbox.add_child(bar_container)
			else:
				var fg: ColorRect = bar_container.get_node_or_null("FillClip/FG")
				if is_instance_valid(fg):
					fg.anchor_right = prog
					fg.offset_right = 0.0
					fg.color = cast_color
				var lbl: Label = bar_container.get_node_or_null("Label")
				if is_instance_valid(lbl):
					lbl.text = display_name
		else:
			var res_bar = _target_casts_vbox.get_node_or_null(bar_node_name)
			if is_instance_valid(res_bar):
				res_bar.free()
		return
		
	var em = null
	if is_instance_valid(get_tree().current_scene):
		em = get_tree().current_scene.get_node_or_null("EntityManager")
	if not is_instance_valid(em):
		em = get_node_or_null("/root/MainGame/EntityManager")
	if not is_instance_valid(em):
		em = get_tree().root.find_child("EntityManager", true, false)
	if not is_instance_valid(em):
		for child in _target_casts_vbox.get_children():
			child.free()
		return
	
	var eid = em.get_enemy_id_by_node(_target_entity) if em.has_method("get_enemy_id_by_node") else ""
	if eid == "":
		if "entity_id" in _target_entity:
			eid = str(_target_entity.get("entity_id"))
		elif "id" in _target_entity:
			eid = str(_target_entity.get("id"))
		else:
			eid = str(_target_entity.name)

	var mDict = {}
	if eid != "" and em.enemy_cast_visuals.has(eid):
		mDict = em.enemy_cast_visuals[eid]
	else:
		# Fallback robusto por coincidencia de nodo de entidad o meta en enemy_cast_visuals
		for k in em.enemy_cast_visuals.keys():
			var dict_cand = em.enemy_cast_visuals[k]
			for mid_k in dict_cand.keys():
				var entry = dict_cand[mid_k]
				if entry.get("enemy") == _target_entity or (is_instance_valid(entry.get("enemy")) and entry.get("enemy").name == _target_entity.name):
					mDict = dict_cand
					break
			if not mDict.is_empty():
				break
	
	if mDict.is_empty():
		for child in _target_casts_vbox.get_children():
			child.free()
		return
		
	var now = Time.get_ticks_msec()
	var active_mids = []
	
	for mId in mDict.keys():
		var data = mDict[mId]
		var dur = float(data.get("duration", 1000))
		var start = int(data.get("startTime", 0))
		var elapsed = now - start
		if elapsed > (dur + 300.0):
			continue
			
		active_mids.append(mId)
		var prog = clamp(float(elapsed) / max(1.0, dur), 0.0, 1.0)
		var mech_type = str(data.get("type", data.get("mechType", "")))
		var cast_color = data.get("cast_color", em._get_enemy_cast_color(mech_type, mId) if em.has_method("_get_enemy_cast_color") else Color(1.0, 0.48, 0.0))
		var display_name = str(data.get("displayName", "")).strip_edges()
		if display_name == "" or display_name.to_lower() == "<null>" or display_name.to_lower() == "null":
			var raw_d = data.get("raw_data", {})
			display_name = em._get_mechanic_display_name(mech_type, raw_d if typeof(raw_d) == TYPE_DICTIONARY else {}) if em.has_method("_get_mechanic_display_name") else ""
		if display_name == "" or display_name.to_lower() == "<null>" or display_name.to_lower() == "null":
			display_name = mech_type.replace("_", " ").capitalize() if mech_type != "" else "Casteando..."
		
		var bar_node_name = "TargetCastBar_" + str(mId)
		var bar_container: Control = _target_casts_vbox.get_node_or_null(bar_node_name)
		
		if not is_instance_valid(bar_container):
			bar_container = Control.new()
			bar_container.name = bar_node_name
			bar_container.custom_minimum_size = Vector2(0, 16)
			bar_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			bar_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
			
			var bg_panel = Panel.new()
			bg_panel.name = "BG"
			bg_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
			bg_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			var style_bg = StyleBoxFlat.new()
			style_bg.bg_color = Color(0.03, 0.03, 0.06, 0.95)
			style_bg.border_width_left = 1; style_bg.border_width_top = 1
			style_bg.border_width_right = 1; style_bg.border_width_bottom = 1
			style_bg.border_color = Color(0.0, 0.0, 0.0, 1.0)
			style_bg.corner_radius_top_left = 3; style_bg.corner_radius_top_right = 3
			style_bg.corner_radius_bottom_left = 3; style_bg.corner_radius_bottom_right = 3
			bg_panel.add_theme_stylebox_override("panel", style_bg)
			bar_container.add_child(bg_panel)
			
			var fill_clip = Control.new()
			fill_clip.name = "FillClip"
			fill_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
			fill_clip.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			fill_clip.clip_contents = true
			bar_container.add_child(fill_clip)
			
			var fg = ColorRect.new()
			fg.name = "FG"
			fg.mouse_filter = Control.MOUSE_FILTER_IGNORE
			fg.color = cast_color
			fg.anchor_left = 0.0
			fg.anchor_top = 0.0
			fg.anchor_bottom = 1.0
			fg.anchor_right = prog
			fg.offset_left = 0.0
			fg.offset_top = 0.0
			fg.offset_right = 0.0
			fg.offset_bottom = 0.0
			fill_clip.add_child(fg)
			
			var lbl = Label.new()
			lbl.name = "Label"
			lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			lbl.text = display_name
			lbl.horizontal_alignment = HorizontalAlignment.HORIZONTAL_ALIGNMENT_CENTER
			lbl.vertical_alignment = VerticalAlignment.VERTICAL_ALIGNMENT_CENTER
			lbl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			lbl.add_theme_color_override("font_color", Color(1, 1, 1, 1))
			lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 1))
			lbl.add_theme_constant_override("outline_size", 2)
			lbl.add_theme_font_size_override("font_size", 12)
			bar_container.add_child(lbl)
			
			_target_casts_vbox.add_child(bar_container)
		else:
			var fg: ColorRect = bar_container.get_node_or_null("FillClip/FG")
			if is_instance_valid(fg):
				fg.anchor_right = prog
				fg.offset_right = 0.0
				fg.color = cast_color
			var lbl: Label = bar_container.get_node_or_null("Label")
			if is_instance_valid(lbl):
				lbl.text = display_name
	
	for child in _target_casts_vbox.get_children():
		var child_mid = child.name.trim_prefix("TargetCastBar_")
		if not child_mid in active_mids:
			child.free()

func _update_target_debuffs():
	if not is_instance_valid(_target_entity) or not _target_debuff_hbox: return
	
	for child in _target_debuff_hbox.get_children():
		child.queue_free()
	
	var debuff_list = _target_entity.get_debuffs_snapshot() if _target_entity.has_method("get_debuffs_snapshot") else []
	_target_debuff_hbox.visible = not debuff_list.is_empty()
	
	for d in debuff_list:
		var dtype = str(d.get("type", ""))
		var info = _get_effect_info(dtype, _target_entity)
		var icon = str(info.get("icon", "🛡️"))
		var base_col: Color = info.get("color", Color(0.5, 0.5, 0.5))
		var box_color = Color(base_col.r, base_col.g, base_col.b, 0.72)
		var b_state = int(info.get("border_state", 0))
		
		var t_left = d.get("time_left", 0.0)
		var t_tot = d.get("total", t_left)
		_add_target_debuff_icon(icon, t_left, t_tot, box_color, d.get("stacks", 1), b_state)

func _add_target_debuff_icon(icon: String, time_left: float, total: float, color: Color, stacks: int, border_state: int = 0):
	var box = PanelContainer.new()
	box.custom_minimum_size = Vector2(26, 26)
	box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	box.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	
	var sb = StyleBoxFlat.new()
	sb.bg_color = color
	var bw := 2 if border_state > 0 else 1
	sb.border_width_left = bw; sb.border_width_top = bw
	sb.border_width_right = bw; sb.border_width_bottom = bw
	if border_state == 2:
		sb.border_color = Color(1.0, 0.85, 0.2, 1.0)
	elif border_state == 1:
		sb.border_color = Color(0.45, 0.95, 1.0, 0.95)
	else:
		sb.border_color = Color(1, 1, 1, 0.25)
	sb.set_corner_radius_all(4)
	box.add_theme_stylebox_override("panel", sb)
	
	var icon_lbl = Label.new()
	icon_lbl.text = icon
	icon_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	icon_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	icon_lbl.add_theme_font_size_override("font_size", 15)
	icon_lbl.modulate.a = 0.55
	box.add_child(icon_lbl)
	
	# Cooldown Shader Overlay
	var progress = (time_left / total) if total > 0.01 else 0.0
	if progress > 0.0:
		var overlay = ColorRect.new()
		overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
		
		var mat = ShaderMaterial.new()
		mat.shader = _get_cooldown_shader()
		mat.set_shader_parameter("progress", progress)
		overlay.material = mat
		box.add_child(overlay)
	
	var time_text = "%.1f" % time_left if time_left < 9.95 else ">9"
	if stacks > 1:
		time_text = "%dx" % stacks
	var txt_lbl = Label.new()
	txt_lbl.text = time_text
	txt_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	txt_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	txt_lbl.add_theme_font_size_override("font_size", 12)
	txt_lbl.add_theme_color_override("font_color", Color.WHITE)
	txt_lbl.add_theme_color_override("font_outline_color", Color.BLACK)
	txt_lbl.add_theme_constant_override("outline_size", 2)
	box.add_child(txt_lbl)
	
	_target_debuff_hbox.add_child(box)

# v302.140: Control Flotante AAA de Cámara Libre en Móvil (Segundo Joystick 3D + Zoom + Reset)
func _setup_mobile_camera_pad():
	if not (SettingsManager and SettingsManager.mobile_mode):
		var existing_old = get_node_or_null("CamTouchPadContainer")
		if is_instance_valid(existing_old):
			existing_old.queue_free()
		return
	var existing = get_node_or_null("CamTouchPadContainer")
	if is_instance_valid(existing): return
	
	var joy_script = load("res://scripts/ui/CameraJoystick.gd")
	var pad_container: Control = null
	if joy_script:
		pad_container = joy_script.new()
	else:
		pad_container = Control.new()
		pad_container.custom_minimum_size = Vector2(190, 240)
		
	pad_container.name = "CamTouchPadContainer"
	pad_container.size = Vector2(190, 240)
	pad_container.mouse_filter = Control.MOUSE_FILTER_STOP
	
	var screen_s = get_viewport_rect().size
	pad_container.position = Vector2(screen_s.x - 210, (screen_s.y / 2.0) - 120)
	add_child(pad_container)
	pad_container.visible = false
	
	if pad_container.has_signal("camera_pad_closed"):
		pad_container.camera_pad_closed.connect(func():
			_update_icon_state("CamEdit", 2)
		)

# Social Media Camera UI Setup
func _setup_social_media_camera_ui() -> Control:
	var existing = get_node_or_null("SocialMediaCameraUI")
	if is_instance_valid(existing): return existing
	
	var ui_script = load("res://scripts/systems/SocialMediaCameraUI.gd")
	if not ui_script:
		return null
	
	var ui = ui_script.new()
	ui.name = "SocialMediaCameraUI"
	add_child(ui)
	ui.z_index = 150
	ui.visible = false
	
	# Connect to SocialCamera autoload
	var smc = get_node_or_null("/root/SocialCamera")
	if smc:
		ui.set_camera_system(smc)
	
	return ui

func toggle_social_media_camera_ui():
	var ui = get_tree().get_first_node_in_group("social_camera_ui")
	if not is_instance_valid(ui):
		ui = get_node_or_null("SocialMediaCameraUI")
	if not is_instance_valid(ui):
		ui = _setup_social_media_camera_ui()
	
	if is_instance_valid(ui):
		if ui.has_method("toggle_panel"):
			ui.toggle_panel()
		else:
			ui.visible = not ui.visible
			if ui.visible:
				ui.move_to_front()

func sync_platform_mode():
	var is_mob = SettingsManager.mobile_mode if SettingsManager else false
	if is_mob:
		_setup_mobile_camera_pad()
		if SettingsManager:
			_update_icon_state("CamEdit", SettingsManager.mobile_camera_edit_enabled)
	else:
		var cam_pad = get_node_or_null("CamTouchPadContainer")
		if is_instance_valid(cam_pad):
			cam_pad.queue_free()
	if is_instance_valid(control_bar) and control_bar.has_method("sync_platform_mode"):
		control_bar.sync_platform_mode()

func close_all_hud_modals():
	print("[MainHUD] Conexión perdida. Limpiando todos los modales e interfaces activas...")
	UIWindowManager.close_all()
	_close_esc_menu()
	if is_instance_valid(_settings_menu): _settings_menu.visible = false
	if is_instance_valid(_bug_report_ui): _bug_report_ui.visible = false
	if is_instance_valid(_support_mailbox_ui): _support_mailbox_ui.visible = false
	if is_instance_valid(_player_inventory) and "is_open" in _player_inventory and _player_inventory.is_open:
		_player_inventory.toggle()
	elif is_instance_valid(_player_inventory):
		_player_inventory.visible = false
	
	# Buscar y destruir todos los CanvasLayers temporales de interfaz en la escena
	var root = get_tree().root
	if root:
		var layers_to_clean = [
			"SupportMailboxLayer", "BugReportLayer", "PvpWarningCanvas", 
			"DetailCanvasLayer", "ModalCanvasLayer", "ResultCanvasLayer", 
			"ConflictCanvasLayer", "VaultLayer", "TradeHUDLayer", 
			"MarketplaceLayer", "LootLayer", "DeathModalLayer"
		]
		for child in root.get_children():
			if child is CanvasLayer and child.name in layers_to_clean:
				child.queue_free()
			
			# Buscar en subnodos recursivamente
			for subchild in child.find_children("*", "CanvasLayer", true, false):
				if subchild.name in layers_to_clean:
					subchild.queue_free()

# --- PREVISUALIZACIÓN 3D DINÁMICA DEL TARGET ---

func _clear_3d_target_preview():
	if is_instance_valid(_target_model_holder):
		for child in _target_model_holder.get_children():
			child.queue_free()

func _update_3d_target_preview(entity):
	if not is_instance_valid(_target_model_holder):
		return
		
	if not is_instance_valid(entity) or entity.get("is_dead") == true or (entity.get("is_resource_node") == true and (entity.get("remaining_stacks") <= 0 or not entity.get("is_active"))):
		_clear_3d_target_preview()
		_last_previewed_glb = ""
		return
		
	var glb_path = ""
	if entity.has_meta("current_glb"):
		glb_path = str(entity.get_meta("current_glb"))
		
	if glb_path == "":
		var ship_id = entity.get("current_ship_id")
		if ship_id != null and GameConstants.get("SHIP_MODELS") != null:
			for ship in GameConstants.SHIP_MODELS:
				if ship.id == ship_id:
					glb_path = ship.get("assetPath", "")
					break
					
	if glb_path == "":
		if entity.get("is_resource_node") == true:
			var res_fallback = "__resource_fallback__"
			if _last_previewed_glb == res_fallback:
				return
			_clear_3d_target_preview()
			_last_previewed_glb = res_fallback
			_target_model_holder.rotation_degrees = Vector3.ZERO
			var mesh_inst = MeshInstance3D.new()
			var mesh = SphereMesh.new()
			mesh.radius = 0.55
			mesh.height = 1.35
			mesh.radial_segments = 6
			mesh.rings = 3
			mesh_inst.mesh = mesh
			var mat = StandardMaterial3D.new()
			mat.albedo_color = Color(0.98, 0.57, 0.24)
			mat.metallic = 0.35
			mat.roughness = 0.3
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mesh_inst.material_override = mat
			mesh_inst.position = Vector3(0, -0.1, 0)
			_target_model_holder.add_child(mesh_inst)
			return
		else:
			_clear_3d_target_preview()
			_last_previewed_glb = ""
			return
		
	var target_loadout_sig := ""
	if is_instance_valid(entity) and "visual_loadout" in entity:
		target_loadout_sig = EntityModularLoadout.loadout_signature(entity.visual_loadout)
	if is_instance_valid(entity) and "visual_accessories" in entity:
		target_loadout_sig += "|" + EntityModularLoadout.accessories_signature(entity.visual_accessories)
	var preview_key := "%s#%s" % [glb_path, target_loadout_sig]
	if preview_key == _last_previewed_glb:
		return
		
	_clear_3d_target_preview()
	_last_previewed_glb = preview_key
	
	# Reiniciar la rotación del holder al origen antes de cargar un nuevo modelo
	_target_model_holder.rotation_degrees = Vector3.ZERO
	
	# Usar la caché global para evitar caída de FPS en el hilo principal
	var model_scene = null
	if get_node_or_null("/root/VFXSystem") and VFXSystem.has_method("get_cached_resource"):
		model_scene = VFXSystem.get_cached_resource(glb_path)
	else:
		model_scene = load(glb_path)
		
	if model_scene:
		var model = model_scene.instantiate()
		
		# Limpieza de luces internas del GLB
		for child in model.find_children("*", "Light3D", true):
			child.queue_free()

		# Aplicar equipamiento visual modular y accesorios si el target tiene sockets
		if is_instance_valid(entity) and "visual_loadout" in entity:
			EntityModularLoadout.apply_to_model(model, entity.visual_loadout)
		if is_instance_valid(entity) and "visual_accessories" in entity:
			EntityModularLoadout.apply_accessories_to_model(model, entity.visual_accessories)
			
		_target_model_holder.add_child(model)
		
		# Auto-centrado y auto-escalado AAA del modelo (en espacio local de `model`, respetando transforms de padres como scale/rotation)
		var aabb = AABB()
		var first = true
		for mesh in model.find_children("*", "MeshInstance3D", true):
			var local_aabb: AABB = mesh.get_aabb()
			var rel_xform := Transform3D.IDENTITY
			var cur: Node = mesh
			while cur != null and cur != model:
				if cur is Node3D:
					rel_xform = (cur as Node3D).transform * rel_xform
				cur = cur.get_parent()
			var world_aabb: AABB = rel_xform * local_aabb
			if first:
				aabb = world_aabb
				first = false
			else:
				aabb = aabb.merge(world_aabb)
				
		var max_dim = max(aabb.size.x, max(aabb.size.y, aabb.size.z))
		var scale_ui = 1.0
		if max_dim > 0.001:
			scale_ui = 1.25 / max_dim
			
		model.scale = Vector3.ONE * scale_ui
		model.position = -aabb.get_center() * scale_ui
		
		# Aplicar la rotación original (offsets de inclinación/rotación) desde el modelo del juego
		var applied_rot = Vector3(0, 180, 0)
		if is_instance_valid(entity):
			if "_3d_model" in entity and is_instance_valid(entity._3d_model) and entity._3d_model.get_child_count() > 0:
				var orig_mesh = entity._3d_model.get_child(0)
				if is_instance_valid(orig_mesh):
					applied_rot = orig_mesh.rotation_degrees
			elif "model_node" in entity and is_instance_valid(entity.model_node):
				applied_rot = entity.model_node.rotation_degrees
			elif entity.has_meta("rot_y_deg") or entity.has_meta("rotY"):
				var r_y = float(entity.get_meta("rot_y_deg") if entity.has_meta("rot_y_deg") else entity.get_meta("rotY", 0.0))
				applied_rot = Vector3(0, r_y, 0)
			elif "rot_y" in entity:
				applied_rot = Vector3(0, float(entity.rot_y), 0)
				
		model.rotation_degrees = applied_rot
		
		# Aplicar unshaded a los materiales si la función existe en Entity
		_make_preview_materials_unshaded(model)

func _make_preview_materials_unshaded(node: Node):
	if not is_instance_valid(node):
		return
	var stack = [node]
	while stack.size() > 0:
		var curr = stack.pop_back()
		if curr is MeshInstance3D:
			# Para cada material, forzar shading_mode a unshaded
			# get_active_material(i) es la forma correcta en Godot 4 de obtener
			# el material final de la superficie (sea override o el del mesh)
			var mat_count = curr.get_surface_override_material_count()
			if mat_count == 0 and curr.mesh:
				mat_count = curr.mesh.get_surface_count()
			for i in range(mat_count):
				var mat = curr.get_active_material(i)
				if mat is BaseMaterial3D:
					var dup = mat.duplicate()
					dup.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
					curr.set_surface_override_material(i, dup)
		for child in curr.get_children():
			stack.append(child)

# === PANEL DE DIAGNÓSTICO DE RENDIMIENTO (F9) ===
var _perf_panel: PanelContainer = null
var _perf_label: Label = null
var _perf_open: bool = false
var _perf_btn_fog: Button = null
var _perf_btn_minimap: Button = null
var _perf_btn_shadows: Button = null
var _perf_btn_fader: Button = null
var _perf_btn_terrain: Button = null
var _perf_btn_viewport: Button = null

func _toggle_perf_diag_panel():
	if not OS.is_debug_build():
		return
	_perf_open = !_perf_open
	if _perf_open:
		if not is_instance_valid(_perf_panel):
			_create_perf_diag_panel()
		_perf_panel.visible = true
	else:
		if is_instance_valid(_perf_panel):
			_perf_panel.visible = false

func _create_perf_diag_panel():
	_perf_panel = PanelContainer.new()
	_perf_panel.name = "PerfDiagPanel"
	_perf_panel.custom_minimum_size = Vector2(350, 210)
	_perf_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	_perf_panel.position = Vector2(20, 80)
	_perf_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_perf_panel.z_index = 100
	
	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.10, 0.14, 0.92)
	style.border_color = Color(0.2, 0.6, 1.0, 0.8)
	style.set_border_width_all(2)
	style.set_corner_radius_all(6)
	style.content_margin_left = 12
	style.content_margin_right = 12
	style.content_margin_top = 10
	style.content_margin_bottom = 10
	_perf_panel.add_theme_stylebox_override("panel", style)
	
	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	_perf_panel.add_child(vbox)
	
	var title = Label.new()
	title.text = "DIAGNÓSTICO 120 FPS (F9)"
	title.add_theme_color_override("font_color", Color(0.3, 0.8, 1.0))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(title)
	
	_perf_label = Label.new()
	_perf_label.text = "Iniciando métricas..."
	_perf_label.add_theme_color_override("font_color", Color(0.9, 0.9, 0.9))
	vbox.add_child(_perf_label)
	
	var grid = GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 4)
	vbox.add_child(grid)
	
	_perf_btn_fog = Button.new()
	_perf_btn_fog.text = "Niebla: ON"
	_perf_btn_fog.pressed.connect(_perf_toggle_fog)
	grid.add_child(_perf_btn_fog)
	
	_perf_btn_minimap = Button.new()
	_perf_btn_minimap.text = "Minimapa: ON"
	_perf_btn_minimap.pressed.connect(_perf_toggle_minimap)
	grid.add_child(_perf_btn_minimap)
	
	_perf_btn_shadows = Button.new()
	_perf_btn_shadows.text = "Sombras: ON"
	_perf_btn_shadows.pressed.connect(_perf_toggle_shadows)
	grid.add_child(_perf_btn_shadows)
	
	_perf_btn_fader = Button.new()
	_perf_btn_fader.text = "Oclusor: ON"
	_perf_btn_fader.pressed.connect(_perf_toggle_fader)
	grid.add_child(_perf_btn_fader)
	
	_perf_btn_terrain = Button.new()
	_perf_btn_terrain.text = "Terreno: ON"
	_perf_btn_terrain.pressed.connect(_perf_toggle_terrain)
	grid.add_child(_perf_btn_terrain)
	
	_perf_btn_viewport = Button.new()
	_perf_btn_viewport.text = "Lienzo 3D: ON"
	_perf_btn_viewport.pressed.connect(_perf_toggle_viewport)
	grid.add_child(_perf_btn_viewport)
	
	add_child(_perf_panel)

func _update_perf_diag(delta: float):
	if not _perf_open or not is_instance_valid(_perf_label):
		return
	var fps = Engine.get_frames_per_second()
	var ft = delta * 1000.0
	var cpu_proc = Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	var cpu_phys = Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
	var dc = Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	var prim = Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
	var nodes_cnt = Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
	var vram = Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0
	_perf_label.text = "FPS: %d  |  Frame: %.2f ms\nCPU Proc: %.2f ms  |  CPU Phys: %.2f ms\nDraw Calls: %d  |  Primitivas: %d\nNodos: %d  |  VRAM: %.1f MB" % [fps, ft, cpu_proc, cpu_phys, dc, prim, nodes_cnt, vram]

func _perf_toggle_fog():
	var map = get_tree().get_first_node_in_group("map")
	var is_on = true
	if is_instance_valid(map):
		if is_instance_valid(map.fog_of_war) and is_instance_valid(map.fog_of_war.post_process_quad):
			map.fog_of_war.post_process_quad.visible = !map.fog_of_war.post_process_quad.visible
			is_on = map.fog_of_war.post_process_quad.visible
		elif is_instance_valid(map.camera_3d):
			var quad = map.camera_3d.get_node_or_null("FogOfWarQuad")
			if is_instance_valid(quad):
				quad.visible = !quad.visible
				is_on = quad.visible
	# v906.0: Sincronizar con el Minimapa (apaga 3D y Radar a la vez)
	MinimapScript.fog_rendering_enabled = is_on
	var mm = get_node_or_null("RadarWindow/Minimap")
	if is_instance_valid(mm):
		mm.queue_redraw()
	if is_instance_valid(_perf_btn_fog):
		_perf_btn_fog.text = "Niebla: " + ("ON" if is_on else "OFF")
		_perf_btn_fog.modulate = Color.WHITE if is_on else Color.RED

func _perf_toggle_minimap():
	var rw = get_node_or_null("RadarWindow")
	if is_instance_valid(rw):
		rw.visible = !rw.visible
		if is_instance_valid(_perf_btn_minimap):
			_perf_btn_minimap.text = "Minimapa: " + ("ON" if rw.visible else "OFF")
			_perf_btn_minimap.modulate = Color.WHITE if rw.visible else Color.RED

func _perf_toggle_shadows():
	var map = get_tree().get_first_node_in_group("map")
	if is_instance_valid(map) and is_instance_valid(map.sub_viewport):
		var lights = map.sub_viewport.find_children("*", "DirectionalLight3D", true, false)
		var any_on = false
		for l in lights:
			if l is DirectionalLight3D:
				l.shadow_enabled = !l.shadow_enabled
				any_on = l.shadow_enabled
		if is_instance_valid(_perf_btn_shadows):
			_perf_btn_shadows.text = "Sombras: " + ("ON" if any_on else "OFF")
			_perf_btn_shadows.modulate = Color.WHITE if any_on else Color.RED

func _perf_toggle_fader():
	var map = get_tree().get_first_node_in_group("map")
	if is_instance_valid(map) and is_instance_valid(map._occluder_fader):
		var current_proc = map._occluder_fader.is_processing()
		map._occluder_fader.set_process(!current_proc)
		if is_instance_valid(_perf_btn_fader):
			_perf_btn_fader.text = "Oclusor: " + ("OFF" if current_proc else "ON")
			_perf_btn_fader.modulate = Color.RED if current_proc else Color.WHITE

func _perf_toggle_terrain():
	var map = get_tree().get_first_node_in_group("map")
	if is_instance_valid(map) and is_instance_valid(map.terrain_node):
		map.terrain_node.visible = !map.terrain_node.visible
		if is_instance_valid(_perf_btn_terrain):
			_perf_btn_terrain.text = "Terreno: " + ("ON" if map.terrain_node.visible else "OFF")
			_perf_btn_terrain.modulate = Color.WHITE if map.terrain_node.visible else Color.RED

func _perf_toggle_viewport():
	var map = get_tree().get_first_node_in_group("map")
	if is_instance_valid(map) and is_instance_valid(map.sub_viewport):
		var current_mode = map.sub_viewport.render_target_update_mode
		var new_mode = SubViewport.UPDATE_DISABLED if current_mode == SubViewport.UPDATE_ALWAYS else SubViewport.UPDATE_ALWAYS
		map.sub_viewport.render_target_update_mode = new_mode
		var is_on = (new_mode == SubViewport.UPDATE_ALWAYS)
		if is_instance_valid(_perf_btn_viewport):
			_perf_btn_viewport.text = "Lienzo 3D: " + ("ON" if is_on else "OFF")
			_perf_btn_viewport.modulate = Color.WHITE if is_on else Color.RED

func _on_auth_error_notify(msg) -> void:
	notify(str(msg), "warn")

func _setup_combat_timer_badge() -> void:
	if is_instance_valid(_combat_timer_panel):
		return
	_combat_timer_panel = PanelContainer.new()
	_combat_timer_panel.name = "CombatTimerBadge"
	_combat_timer_panel.z_index = 50
	_combat_timer_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_combat_timer_panel.visible = false
	_combat_timer_panel.anchor_left = 0.0
	_combat_timer_panel.anchor_right = 0.0
	_combat_timer_panel.anchor_top = 1.0
	_combat_timer_panel.anchor_bottom = 1.0
	_combat_timer_panel.offset_left = 14.0
	_combat_timer_panel.offset_right = 112.0
	_combat_timer_panel.offset_top = -44.0
	_combat_timer_panel.offset_bottom = -14.0

	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = Color(0.14, 0.04, 0.05, 0.86)
	sb.border_width_left = 2
	sb.border_width_top = 1
	sb.border_width_right = 1
	sb.border_width_bottom = 1
	sb.border_color = Color(1.0, 0.35, 0.25, 0.9)
	sb.set_corner_radius_all(5)
	_combat_timer_panel.add_theme_stylebox_override("panel", sb)
	add_child(_combat_timer_panel)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_theme_constant_override("separation", 2)
	_combat_timer_panel.add_child(vbox)

	var mc: MarginContainer = MarginContainer.new()
	mc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mc.add_theme_constant_override("margin_left", 7)
	mc.add_theme_constant_override("margin_right", 7)
	mc.add_theme_constant_override("margin_top", 3)
	mc.add_theme_constant_override("margin_bottom", 1)
	vbox.add_child(mc)

	_combat_timer_lbl = Label.new()
	_combat_timer_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_combat_timer_lbl.text = "⚔️⏱ 0s"
	_combat_timer_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_combat_timer_lbl.add_theme_font_size_override("font_size", 13)
	_combat_timer_lbl.add_theme_color_override("font_color", Color(1.0, 0.78, 0.35))
	mc.add_child(_combat_timer_lbl)

	var bar_bg: ColorRect = ColorRect.new()
	bar_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar_bg.custom_minimum_size = Vector2(0, 3)
	bar_bg.color = Color(0.22, 0.08, 0.08, 0.9)
	vbox.add_child(bar_bg)

	_combat_timer_bar = ColorRect.new()
	_combat_timer_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_combat_timer_bar.anchor_left = 0.0
	_combat_timer_bar.anchor_top = 0.0
	_combat_timer_bar.anchor_bottom = 1.0
	_combat_timer_bar.anchor_right = 1.0
	_combat_timer_bar.color = Color(1.0, 0.4, 0.25, 0.95)
	bar_bg.add_child(_combat_timer_bar)

func _on_combat_state_sync(data: Variant) -> void:
	if typeof(data) != TYPE_DICTIONARY:
		return
	var d: Dictionary = data
	var in_c: bool = bool(d.get("inCombat", false))
	var rem_ms: float = float(d.get("remainingMs", 0.0))
	var tot_ms: float = float(d.get("totalMs", 10000.0))
	_combat_in_combat = in_c and rem_ms > 0.0
	_combat_remaining_sec = maxf(0.0, rem_ms / 1000.0)
	_combat_total_sec = maxf(1.0, tot_ms / 1000.0)
	if not _combat_in_combat and is_instance_valid(_combat_timer_panel):
		_combat_timer_panel.visible = false

func _on_combat_timer_clear(_arg = null) -> void:
	_combat_in_combat = false
	_combat_remaining_sec = 0.0
	if is_instance_valid(_combat_timer_panel):
		_combat_timer_panel.visible = false

func _update_combat_timer_badge(delta: float) -> void:
	if not is_instance_valid(_combat_timer_panel):
		return
	if not _combat_in_combat:
		# Respaldo local inmediato si aún no llegó el tick de 1s del servidor
		var lp: Node = get_tree().get_first_node_in_group("player")
		if is_instance_valid(lp) and lp.has_method("is_in_combat") and lp.is_in_combat():
			var lock_ms: float = lp.get_combat_lock_delay_ms() if lp.has_method("get_combat_lock_delay_ms") else 10000.0
			var lct: float = float(lp.get("last_combat_time")) if lp.get("last_combat_time") != null else 0.0
			var rem_ms: float = maxf(0.0, lock_ms - (float(Time.get_ticks_msec()) - lct))
			if rem_ms > 0.0:
				_combat_in_combat = true
				_combat_remaining_sec = rem_ms / 1000.0
				_combat_total_sec = maxf(1.0, lock_ms / 1000.0)
	if not _combat_in_combat:
		if _combat_timer_panel.visible:
			_combat_timer_panel.visible = false
		return
	_combat_remaining_sec = maxf(0.0, _combat_remaining_sec - delta)
	if _combat_remaining_sec <= 0.0:
		_combat_in_combat = false
		_combat_timer_panel.visible = false
		return
	_combat_timer_panel.visible = true
	if is_instance_valid(_combat_timer_lbl):
		var secs_int: int = int(ceil(_combat_remaining_sec))
		_combat_timer_lbl.text = "⚔️⏱ %ds" % secs_int
	if is_instance_valid(_combat_timer_bar):
		_combat_timer_bar.anchor_right = clampf(_combat_remaining_sec / _combat_total_sec, 0.0, 1.0)

func _exit_tree() -> void:
	var vp = get_viewport()
	if is_instance_valid(vp) and vp.size_changed.is_connected(_on_viewport_resize):
		vp.size_changed.disconnect(_on_viewport_resize)
	if NetworkManager:
		var sig_list = [
			["connection_lost", close_all_hud_modals],
			["auth_success", _on_server_data_received],
			["player_updated", _on_server_player_updated],
			["enemy_kill_session", _on_enemy_kill_reward],
			["auth_error", _on_auth_error_notify],
			["game_notification", _on_game_notification],
			["blind_state", _on_blind_state],
			["combat_state_sync", _on_combat_state_sync],
			["clear_zone_entities", _on_combat_timer_clear],
			["connection_lost", _on_combat_timer_clear],
			["trade_invitation_received", _on_trade_invitation_received],
			["trade_started", _on_trade_started],
			["altar_defense_invitation", _on_altar_defense_invitation],
			["altar_defense_cancelled", _on_altar_defense_cancelled],
			["altar_defense_success", _on_altar_defense_success]
		]
		for pair in sig_list:
			var s_name: String = pair[0]
			var cb: Callable = pair[1]
			if NetworkManager.has_signal(s_name) and NetworkManager.is_connected(s_name, cb):
				NetworkManager.disconnect(s_name, cb)

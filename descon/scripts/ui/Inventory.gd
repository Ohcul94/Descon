extends Control

# Precarga de pestañas activas de logística (F1)
const SpheresTabScript = preload("res://scripts/ui/inventory/SpheresTab.gd")
const ShopTabScript = preload("res://scripts/ui/inventory/ShopTab.gd")
const WeaponsTabScript = preload("res://scripts/ui/inventory/WeaponsTab.gd")
const BasicAttackTabScript = preload("res://scripts/ui/inventory/BasicAttackTab.gd")
const CraftingTabScript = preload("res://scripts/ui/inventory/CraftingTab.gd")
const StatColors = preload("res://scripts/ui/StatColors.gd")
const CurrencyUI = preload("res://scripts/ui/CurrencyUI.gd")

# Inventory.gd (Omni-Control v164.1 - Phoenix Absolute)
# Saneamiento total de diccionarios (Bracket Notation) + Exorcismo de Título.

var inventory_items = []
var owned_ships = []
var current_ship_id = 1
var equipped_data = {"w": [], "s": [], "e": [], "x": []}
var extra_slots = {"w": 0, "s": 0, "e": 0}
var hubs = 0
var ohcu = 0
var is_open = false

var talent_system = null
var selected_hangar_ship_id = -1 # v210.15: Nave seleccionada para ver en Hangar
var inv_main_preserve_ship_id = -1 # v308.3: ID a preservar tras respuesta del servidor (equip/unequip)

var shop_tab = "ships"
var ammo_sub_tab = "laser"
var modal_active = false
var equipped_by_ship = {} # v210.95: Cache local de equipos de toda la flota
var selected_sphere_slot = -1 # Slot siendo reconfigurado
var selected_sphere_type_filter = "ANY" # Filtro de color para la biblioteca
var spheres_manager = null # Referencia al gestor de esferas del jugador
var clan_data = null # v242.35: Cache de datos de la Flota (Clan)
var last_clan_subtab = 0 # v244.55: Preservar pestaña al refrescar
var pending_clans = [] # v244.90: Solicitudes que el usuario envió y están pendientes
var received_invites = [] # v244.95: Invitaciones que el usuario recibió de clanes
var pending_skill_to_equip = null # v301.5: Habilidad esperando selección de slot
var pending_sphere_slot = -1 # v760.0: Slot esperando selección de esfera (flujo instalación)
var pending_sphere_item = null # v760.0: Esfera (ítem) esperando selección de slot
var active_modales = [] # v307: Registro de modales activos para cerrado en capas (LIFO)
var _last_tab_ui_update_frame: int = -1
var _pending_tab_ui_update: bool = false
var _last_inventory_sig: String = ""
var _last_rendered_tab_sig: Dictionary = {} # tab_name -> snapshot_sig
var _last_refresh_request_msec: int = 0

# Tooltip de stats al click-simple (paridad con el Baúl) — v761.0
var info_panel: PanelContainer = null
var info_title: Label = null
var info_type: Label = null
var info_stats: Label = null
var info_target: Control = null

var _header_hubs_badge: HBoxContainer = null
var _header_ohcu_badge: HBoxContainer = null




func _ready():
	add_to_group("inventory_ui") # v244.70: Coordinación global de UI
	add_to_group("main_inventory_ui") # Grupo específico para la instancia del inventario principal
	mouse_filter = Control.MOUSE_FILTER_STOP # v305.65: Cambiado de IGNORE a STOP para bloqueo global
	
	var win = get_node_or_null("Window")
	if win:
		win.mouse_filter = Control.MOUSE_FILTER_STOP # v244.71: Bloquear click-through
		win.theme = preload("res://scripts/ui/ForgedUIStyle.gd").get_theme()
		_setup_header_currencies(win)
	
	# PROTOCOLO EXORCISMO (v164.1: Ocultar todo nodo Label externo que diga LOGISTICA o similar)
	_aggressive_hide(self)
	var win_title = get_node_or_null("Window/Label")
	if win_title: 
		win_title.visible = false
		win_title.text = ""
	
	if NetworkManager:
		NetworkManager.inventory_data.connect(_on_inventory_received)
		NetworkManager.login_success.connect(_on_inventory_received)
		NetworkManager.auth_success.connect(_on_inventory_received)
		
		# v302.7: Si ya estamos logueados cuando este nodo entra al árbol, hidratar inmediatamente
		if NetworkManager.is_logged_in and NetworkManager.current_user_data:
			_on_inventory_received(NetworkManager.current_user_data)
		
		# v263.010: Recibir datos de equipamiento de nave específica
		if NetworkManager.has_signal("ship_equip_data"):
			NetworkManager.ship_equip_data.connect(_on_ship_equip_data)
		
		# v242.36: Sincronía de Flota
		NetworkManager.clan_data.connect(_on_clan_data_received)
		NetworkManager.clan_member_status.connect(_on_clan_member_status)
		# v244.101: Escuchar errores globales para mostrar modales explícitos
		NetworkManager.game_notification.connect(_on_game_notification)
	
	# v190.62: Sincronía Responsive
	get_viewport().size_changed.connect(queue_redraw)
	
	if PartyManager:
		PartyManager.party_updated.connect(_on_party_updated_ui)
	
	var tabs = get_node_or_null("Window/TabContainer")
	if tabs:
		tabs.offset_top = 40; tabs.offset_left = 15
		tabs.offset_right = -15; tabs.offset_bottom = -15
		# v219.61: Refresco selectivo al cambiar de pestaña
		if not tabs.tab_changed.is_connected(_update_active_tab_ui):
			tabs.tab_changed.connect(func(_idx): _update_active_tab_ui())
	
	# v164.2: Sincronía Táctica de Moneda (F2 -> F1 Sync)
	_connect_to_player_stats()
	
	# v164.95: Buscar y vincular TalentSystem
	# Intentamos buscarlo en el grupo, si no, lo buscaremos bajo el nodo World
	talent_system = get_tree().get_first_node_in_group("talent_system")
	if not is_instance_valid(talent_system):
		var world = get_tree().get_first_node_in_group("world_node")
		if is_instance_valid(world) and world.has_node("TalentSystem"):
			talent_system = world.get_node("TalentSystem")
			
	if is_instance_valid(talent_system):
		talent_system.talents_updated.connect(_update_active_tab_ui)

	# v300.05: Conectar gestor de esferas de forma reactiva
	_ensure_spheres_manager()

	# v302.6: Inicialización inmediata (Eliminado await 1.0s que causaba lag en carga de Hangar)
	await get_tree().process_frame
	
	# v300.01: Módulos modularizados como ventanas independientes -> eliminar de F1 (Logística)
	for tab_name in ["Talentos", "Clan", "Mapa", "Estadisticas", "Hangar", "Equipamiento", "Equipo", "Squad", "Misiones"]:
		var old_tab = get_node_or_null("Window/TabContainer/" + tab_name)
		if old_tab:
			old_tab.queue_free()

	var spheres_node = get_node_or_null("Window/TabContainer/Esferas")
	if spheres_node:
		spheres_node.set_script(SpheresTabScript)
		if spheres_node.has_method("setup"): spheres_node.setup(self)

	var shop_node = get_node_or_null("Window/TabContainer/Tienda")
	if shop_node:
		shop_node.set_script(ShopTabScript)
		if shop_node.has_method("setup"): shop_node.setup(self)
	
	# v219.67: Crear pestañas dinámicas activas de F1 sin renderizar las inactivas
	_update_weapons_ui()
	_update_basic_attack_ui()
	_update_crafting_ui()
	
	# v314.0: Iniciar la precarga en memoria de modelos 3D y texturas de todo el inventario
	InventoryCache.preload_all()
	if spheres_node and spheres_node.has_method("preload_resources"):
		spheres_node.preload_resources()
	
	_refresh_data()
	# v302.6: Forzar refresco tras setup para mostrar datos que llegaron durante el frame de carga
	if is_open:
		_update_active_tab_ui()
	

func _aggressive_hide(node):
	for child in node.get_children():
		if child is Label:
			var t = child.text.to_upper()
			if "LOGISTICA" in t or "EQUIPAMIENTO" in t or "CENTRO" in t:
				child.text = ""
				child.visible = false
				child.queue_free()
		if child.name != "Window":
			_aggressive_hide(child)
		else: # Escanear dentro de Window también por si acaso
			for grandchildren in child.get_children():
				if grandchildren is Label:
					var gt = grandchildren.text.to_upper()
					if "LOGISTICA" in gt or "EQUIPAMIENTO" in gt or "CENTRO" in gt:
						grandchildren.text = ""; grandchildren.visible = false; grandchildren.queue_free()

func _connect_to_player_stats():
	var p = get_tree().get_first_node_in_group("player")
	if is_instance_valid(p):
		if not p.stats_changed.is_connected(_on_player_stats_changed):
			p.stats_changed.connect(_on_player_stats_changed)
			print("[INVENTARIO] Enlace de estadísticas establecido con el Piloto.")

func _ensure_spheres_manager():
	if not is_instance_valid(spheres_manager):
		var player_node = get_tree().get_first_node_in_group("player")
		if is_instance_valid(player_node):
			spheres_manager = player_node.get_node_or_null("SpheresManager")
			if is_instance_valid(spheres_manager) and not spheres_manager.spheres_updated.is_connected(_on_spheres_updated):
				spheres_manager.spheres_updated.connect(_on_spheres_updated)
	elif not spheres_manager.spheres_updated.is_connected(_on_spheres_updated):
		spheres_manager.spheres_updated.connect(_on_spheres_updated)
	return spheres_manager

func _on_spheres_updated():
	if is_open:
		_update_active_tab_ui()

func _on_ship_equip_data(data: Dictionary):
	# v263.010: Recibir equipamiento de nave específica y re-renderizar
	var sid = str(data.get("shipId", -1))
	var equip = data.get("equip", {})
	if sid == "-1" or not equip: return
	equipped_by_ship[sid] = equip
	# Re-renderizar solo si esta nave está seleccionada actualmente y el inventario está abierto
	if is_open and (str(selected_hangar_ship_id) == sid or str(current_ship_id) == sid):
		_update_hangar_ui()

func _update_hangar_ui():
	var h = get_node_or_null("Window/TabContainer/Hangar")
	if h and h.has_method("update_ui"): h.update_ui()

func _on_player_stats_changed(p_data: Dictionary):
	# Actualizar saldos locales y badges unificados de cabecera
	var changed := false
	if p_data.has("hubs"):
		var new_h := int(p_data["hubs"])
		if new_h != hubs:
			hubs = new_h
			changed = true
	if p_data.has("ohcu"):
		var new_o := int(p_data["ohcu"])
		if new_o != ohcu:
			ohcu = new_o
			changed = true
	if changed:
		_update_header_currencies()
		if is_open:
			queue_redraw()

func _draw():
	if not visible: return
	var screen_size = get_viewport_rect().size
	var r_size = Vector2(screen_size.x * 0.85, screen_size.y * 0.85)
	var r_pos = (screen_size - r_size) / 2.0
	
	# Actualizar ventana física (contenedor de pestañas)
	var win = get_node_or_null("Window")
	if win:
		win.position = r_pos
		win.custom_minimum_size = r_size
		win.size = r_size
		win.mouse_filter = Control.MOUSE_FILTER_STOP # v244.71: Bloquear click-through
	
	# v244.72: Refuerzo de bloqueo (Invisible Panel que consume eventos)
	var blocker = get_node_or_null("ClickBlocker")
	if not blocker:
		blocker = Control.new(); blocker.name = "ClickBlocker"
		add_child(blocker); move_child(blocker, 0)
	blocker.position = r_pos; blocker.size = r_size
	blocker.mouse_filter = Control.MOUSE_FILTER_STOP
	
	# Dibujar contenedor modal táctico AAA (Estética Aerospace Tactical Glass)
	HUDFrame.draw_tactical_modal(self, r_pos, r_size, "CENTRO DE COMANDO Y FLOTA", true, _format_val(hubs), _format_val(ohcu))

func _setup_header_currencies(win: Control) -> void:
	if win.get_node_or_null("CurrencyHeaderBox"):
		return
	var hb := HBoxContainer.new()
	hb.name = "CurrencyHeaderBox"
	hb.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	hb.offset_left = -360.0
	hb.offset_right = -70.0
	hb.offset_top = 6.0
	hb.offset_bottom = 32.0
	hb.alignment = BoxContainer.ALIGNMENT_END
	hb.add_theme_constant_override("separation", 14)
	hb.mouse_filter = Control.MOUSE_FILTER_PASS
	win.add_child(hb)

	_header_hubs_badge = CurrencyUI.create_badge("hubs", hubs, 12)
	hb.add_child(_header_hubs_badge)

	_header_ohcu_badge = CurrencyUI.create_badge("ohcu", ohcu, 12)
	hb.add_child(_header_ohcu_badge)

func _update_header_currencies() -> void:
	CurrencyUI.update_badge(_header_hubs_badge, hubs)
	CurrencyUI.update_badge(_header_ohcu_badge, ohcu)

func _format_val(v):
	var s = str(int(v)); var r = ""; var c = 0
	for i in range(s.length()-1,-1,-1):
		r = s[i] + r; c += 1
		if c == 3 and i != 0: r = "." + r; c = 0
	return r

# v761.0: Tooltip de stats al click-simple (misma estética que el Baúl)
func show_item_info(item: Dictionary, target: Control):
	if not is_instance_valid(target): return
	_ensure_info_panel()
	if not is_instance_valid(info_panel): return

	var ItemInfoHelper = preload("res://scripts/ui/inventory/ItemInfoHelper.gd")
	var rarity = int(item.get("rarity", 0))
	var rarity_color = ItemInfoHelper.rarity_color(rarity)
	if item.has("color") and str(item.get("color", "")) != "":
		rarity_color = Color.from_string(str(item["color"]), rarity_color)

	info_panel.add_theme_stylebox_override("panel", StatColors.make_tooltip_style(rarity_color))

	info_title.text = str(item.get("name", "ÍTEM")).to_upper()
	info_title.add_theme_color_override("font_color", rarity_color)

	var amount = int(item.get("amount", 1))
	var type_line = ItemInfoHelper.rarity_label(rarity) + " | " + str(item.get("type", "MÓDULO")).to_upper()
	if amount > 1:
		type_line += " x" + str(amount)
	info_type.text = type_line

	info_stats.text = ItemInfoHelper.format_stats(item)

	info_target = target
	info_panel.visible = true
	# Bugfix: si el panel aún no tiene ancho, AUTOWRAP calcula altura ~1char/línea y explota
	if info_panel.size.x < 50.0:
		info_panel.size = Vector2(200, 80)
	info_panel.reset_size()
	if info_panel.size.y > 420.0:
		info_panel.size = Vector2(maxf(info_panel.size.x, 200.0), 420.0)
	if get_parent() and info_panel.get_parent() == self:
		move_child(info_panel, get_child_count() - 1)

	var target_pos = target.global_position
	var new_pos = target_pos + Vector2(target.size.x + 10, -10)
	if new_pos.x + info_panel.size.x > get_viewport().get_visible_rect().size.x:
		new_pos.x = target_pos.x - info_panel.size.x - 10
	if new_pos.x < 0:
		new_pos.x = target_pos.x + target.size.x + 10
	info_panel.global_position = new_pos

func hide_item_info():
	if is_instance_valid(info_panel):
		info_panel.visible = false
	info_target = null

func _ensure_info_panel():
	if is_instance_valid(info_panel): return

	info_panel = PanelContainer.new()
	info_panel.name = "ItemInfoTooltip"
	info_panel.visible = false
	info_panel.custom_minimum_size = Vector2(200, 70)
	info_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(info_panel)

	var info_margin = MarginContainer.new()
	info_margin.add_theme_constant_override("margin_left", 10)
	info_margin.add_theme_constant_override("margin_right", 10)
	info_margin.add_theme_constant_override("margin_top", 8)
	info_margin.add_theme_constant_override("margin_bottom", 8)
	info_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_panel.add_child(info_margin)

	var info_vbox = VBoxContainer.new()
	info_vbox.add_theme_constant_override("separation", 4)
	info_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_margin.add_child(info_vbox)

	info_title = Label.new()
	info_title.add_theme_font_size_override("font_size", 11)
	info_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info_title.custom_minimum_size.x = 160
	info_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_vbox.add_child(info_title)

	info_type = Label.new()
	info_type.add_theme_font_size_override("font_size", 8)
	info_type.modulate = Color(0.7, 0.7, 0.7)
	info_type.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_vbox.add_child(info_type)

	var info_sep = HSeparator.new()
	info_sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_vbox.add_child(info_sep)

	info_stats = Label.new()
	info_stats.add_theme_font_size_override("font_size", 9)
	info_stats.add_theme_color_override("font_color", Color(0.9, 0.9, 0.9))
	info_stats.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info_stats.custom_minimum_size.x = 160
	info_stats.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_vbox.add_child(info_stats)

func _process(_delta):
	if is_instance_valid(info_panel) and info_panel.visible and (info_target == null or not is_instance_valid(info_target)):
		hide_item_info()

func _input(event):
	# v761.1: Cerrar tooltip de stats — click afuera, ESC, o si el target ya no existe
	if is_instance_valid(info_panel) and info_panel.visible:
		if info_target == null or not is_instance_valid(info_target):
			hide_item_info()
		elif event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
			hide_item_info()
			get_viewport().set_input_as_handled()
			return
		elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			if not info_panel.get_global_rect().has_point(event.position):
				hide_item_info()

	# v303.12: Soporte para toques nativos de Android (InputEventScreenTouch)
	# Evita la pérdida de eventos cuando se emulan clics de mouse.
	var is_click = false
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		is_click = true
	elif event is InputEventScreenTouch and event.pressed:
		is_click = true

	# v244.75: Las funciones de cerrado de menú (ESC y Botón X) deben funcionar SIEMPRE, incluso si estás escribiendo
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		# v307: Cerrar primero los modales activos por orden de capas (LIFO)
		while active_modales.size() > 0:
			var m = active_modales.pop_back()
			if is_instance_valid(m):
				m.queue_free()
				modal_active = active_modales.size() > 0
				get_viewport().set_input_as_handled()
				return

		if pending_skill_to_equip != null or selected_sphere_slot >= 0:
			# Cancelar selección de slot / equipamiento de skill en la vista unificada
			pending_skill_to_equip = null
			selected_sphere_slot = -1
			selected_sphere_type_filter = "ANY"
			var st = get_node_or_null("Window/TabContainer/Esferas")
			if st and st.has_method("update_ui"):
				st.update_ui()
			get_viewport().set_input_as_handled()
			return
			
		if pending_sphere_slot >= 0 or pending_sphere_item != null:
			# v760.0: Cancelar selección de esfera (instalación)
			pending_sphere_slot = -1
			pending_sphere_item = null
			var st = get_node_or_null("Window/TabContainer/Esferas")
			if st and st.has_method("update_ui"):
				st.update_ui()
			get_viewport().set_input_as_handled()
			return
			
		if is_open:
			toggle()
			get_viewport().set_input_as_handled()
			return

	if is_click and visible:
		var screen_size = get_viewport_rect().size
		var r_size = Vector2(screen_size.x * 0.85, screen_size.y * 0.85)
		var r_pos = (screen_size - r_size) / 2
		# Tap target de 60x40 para facil toque en celulares (no solapa con el texto M)
		var x_rect = Rect2(r_pos.x + r_size.x - 60, r_pos.y, 60, 40)
		if x_rect.has_point(event.position): 
			toggle()
			get_viewport().set_input_as_handled()
			return

	# v222.98: Bloquear shortcuts de juego (M, F1, etc) si el usuario está escribiendo (Chat, etc)
	var focusNode = get_viewport().gui_get_focus_owner()
	if focusNode is LineEdit or focusNode is TextEdit: return

	var nm = get_node_or_null("/root/NetworkManager")
	if not nm or not nm.is_logged_in: return

	if event.is_action_pressed("ui_logistics") or (event is InputEventKey and event.pressed and event.keycode == KEY_F1):
		toggle(); get_viewport().set_input_as_handled()

func toggle():
	is_open = !is_open
	visible = is_open
	
	if not is_open:
		hide_item_info()
		# v307: Cerrar de forma limpia cualquier modal huérfano activo al cerrar el inventario
		for m in active_modales:
			if is_instance_valid(m):
				m.queue_free()
		active_modales.clear()
		modal_active = false
		
		# Resetear zona seleccionada al cerrar
		var mt = get_node_or_null("Window/TabContainer/Mapa")
		if mt and "selected_zone_id" in mt:
			mt.selected_zone_id = -1
	
	if is_open: 
		selected_hangar_ship_id = -1
		_ensure_spheres_manager()
		# Evitar spam de getInventory si ya se sincronizó hace menos de 2.5s
		var now_ms := Time.get_ticks_msec()
		if _last_inventory_sig == "" or (now_ms - _last_refresh_request_msec) > 2500:
			_refresh_data()
		_update_active_tab_ui()
		# v190.20: PRIORIDAD ABSOLUTA - Mover al frente de la jerarquía UI
		if get_parent():
			get_parent().move_child(self, get_parent().get_child_count() - 1)
			z_index = 100 
	else:
		z_index = 0
		
	queue_redraw()

func _refresh_data():
	_last_refresh_request_msec = Time.get_ticks_msec()
	if NetworkManager: NetworkManager.send_event("getInventory", {})

func _compute_inventory_signature(data: Dictionary) -> String:
	var sph_sig := ""
	if data.has("spheres") and typeof(data["spheres"]) == TYPE_ARRAY:
		sph_sig = str(data["spheres"])
	elif is_instance_valid(spheres_manager):
		sph_sig = str(spheres_manager.spheres_data)
	var ammo_sig := str(data.get("ammo", "")) + "|" + str(data.get("selectedAmmo", ""))
	return "%d|%d|%d|%d|%s|%s|%s|%s" % [
		hubs, ohcu, current_ship_id, inventory_items.size(),
		str(owned_ships), str(extra_slots), sph_sig, ammo_sig
	] + "|" + str(inventory_items.hash()) + "|" + str(equipped_data.hash())

func _on_inventory_received(data: Dictionary):
	if data.has("player") and typeof(data.player) == TYPE_DICTIONARY:
		data = data.player
	
	# v236.15: Extraer gameData si viene anidado (común en loginSuccess / authSuccess)
	if data.has("gameData") and typeof(data.gameData) == TYPE_DICTIONARY:
		var gd = data.gameData
		for k in gd.keys():
			if not data.has(k) or (data[k] is Array and data[k].is_empty()) or (data[k] is Dictionary and data[k].is_empty()):
				data[k] = gd[k]
	
	# v210.50: ACTUALIZACIÓN SEGURA (Detección de Datos Parciales)
	if data.has("inventory") or data.has("items"):
		inventory_items = data.get("inventory", data.get("items", []))
	if data.has("equipped"):
		equipped_data = data.equipped
	if data.has("extraSlots") and typeof(data.extraSlots) == TYPE_DICTIONARY:
		extra_slots = data.extraSlots.duplicate()
	if data.has("ownedShips"):
		owned_ships = data.ownedShips
	if data.has("currentShipId"):
		current_ship_id = int(data.currentShipId)
	if (data.has("ohcu")): ohcu = int(data.ohcu)
	if (data.has("hubs")): hubs = int(data.hubs)
	_update_header_currencies()
	
	# v300.05: Sincronizar Gestor de Esferas (Esencial para la nueva arquitectura)
	_ensure_spheres_manager()
	if data.has("spheres") and is_instance_valid(spheres_manager):
		var sph_list = data["spheres"]
		if typeof(sph_list) == TYPE_ARRAY:
			for si in range(min(sph_list.size(), 4)):
				spheres_manager.equip_item(si, sph_list[si])
	
	# v300.06: NOTIFICAR A MÓDULOS (Refresco de UI en tiempo real)
	if data.has("pendingClanRequests"): pending_clans = data.pendingClanRequests
	if data.has("receivedClanInvites"): received_invites = data.receivedClanInvites
		
	if data.has("equippedByShip"):
		# v262.999: Normalizar TODAS las claves a string + diagnóstico
		var raw = data.equippedByShip
		equipped_by_ship = {}
		for key in raw.keys():
			equipped_by_ship[str(key)] = raw[key]
	
	var new_sig := _compute_inventory_signature(data)
	var data_changed := (new_sig != _last_inventory_sig)
	_last_inventory_sig = new_sig
	
	# v164.11: Sincronizar con el Player (CRÍTICO PARA MMO SYNC)
	# Siempre actualizamos los datos internos aunque la UI esté cerrada
	var p = get_tree().get_first_node_in_group("player")
	if p:
		p.hubs = hubs
		p.ohculianos = ohcu
		if data.has("inventory") or data.has("items"): p.inventory = inventory_items
		if data.has("equipped"): p.equipped = equipped_data
		if data.has("extraSlots") and typeof(data.extraSlots) == TYPE_DICTIONARY: p.extra_slots = extra_slots.duplicate()
		if data.has("ammo") and typeof(data.ammo) == TYPE_DICTIONARY: p.ammo = data.ammo.duplicate()
		if data.has("selectedAmmo") and typeof(data.selectedAmmo) == TYPE_DICTIONARY: p.selected_ammo = data.selectedAmmo.duplicate()
		if data.has("currentShipId"):
			var ship_changed: bool = (int(p.current_ship_id) != current_ship_id)
			p.current_ship_id = current_ship_id
			if ship_changed and p.has_method("_setup_ship_visuals"):
				p._setup_ship_visuals()
		if data_changed:
			if p.has_method("_recalculate_stats"): p._recalculate_stats()
			elif p.has_method("_emit_stats"): p._emit_stats()
			if p.has_method("update_stats"): 
				p.update_stats({"currentShipId": current_ship_id, "equipped": equipped_data})

	# v303.16: Refresco Diferido SOLO si la UI está abierta y los datos cambiaron (evita doble rebuild en F1)
	if is_open:
		var tab_container = get_node_or_null("Window/TabContainer")
		var active_name := ""
		if tab_container and tab_container.current_tab >= 0 and tab_container.current_tab < tab_container.get_child_count():
			active_name = tab_container.get_child(tab_container.current_tab).name
		if data_changed or _last_rendered_tab_sig.get(active_name, "") != new_sig:
			call_deferred("_update_active_tab_ui")
		queue_redraw()
	
	# v210.16: Conservar selección si es válida
	var did_preserve = false
	var preserved_id_temp = inv_main_preserve_ship_id
	if inv_main_preserve_ship_id != -1:
		# v308.3: Hay una nave a preservar por acción de equip/unequip reciente
		selected_hangar_ship_id = inv_main_preserve_ship_id
		inv_main_preserve_ship_id = -1
		did_preserve = true
	elif selected_hangar_ship_id == -1:
		selected_hangar_ship_id = current_ship_id
		
	# v308.6: Si modificamos una nave no-activa, pedir su equipamiento definitivo al servidor de inmediato
	if did_preserve and preserved_id_temp != current_ship_id:
		if NetworkManager:
			NetworkManager.send_event("getShipEquip", preserved_id_temp)

func _update_active_tab_ui():
	if not is_open: return
	var current_frame = Engine.get_process_frames()
	if _last_tab_ui_update_frame == current_frame:
		if not _pending_tab_ui_update:
			_pending_tab_ui_update = true
			call_deferred("_do_pending_tab_ui_update")
		return
	_last_tab_ui_update_frame = current_frame
	_pending_tab_ui_update = false
	_render_active_tab_ui()

func _do_pending_tab_ui_update():
	_pending_tab_ui_update = false
	if is_open:
		_last_tab_ui_update_frame = Engine.get_process_frames()
		_render_active_tab_ui()

func _render_active_tab_ui():
	hide_item_info()
	var tab_container = get_node_or_null("Window/TabContainer")
	if not tab_container: return
	
	if tab_container.current_tab >= 0 and tab_container.current_tab < tab_container.get_child_count():
		var active_child = tab_container.get_child(tab_container.current_tab)
		if active_child and active_child.has_method("update_ui"):
			active_child.update_ui()
			_last_rendered_tab_sig[active_child.name] = _last_inventory_sig
	
	queue_redraw()

# v300.10: Limpieza de código muerto tras modularización total.
# Las funciones de UI ahora residen en sus respectivos módulos bajo /inventory/

func _on_clan_data_received(data):
	clan_data = data
	_update_clan_ui()

func _on_clan_member_status(data):
	if clan_data and clan_data.has("members"):
		var target_user = str(data.get("user", "")).to_lower()
		for m in clan_data["members"]:
			if str(m.get("username", "")).to_lower() == target_user:
				m["online"] = data["online"]
				break
	_update_clan_ui()

func _update_clan_ui():
	var ct = get_node_or_null("Window/TabContainer/Clan")
	if ct:
		ct.queue_free()

func _update_weapons_ui():
	# v700: pestaña renombrada de "Armas" a "Municiones"
	var wt = get_node_or_null("Window/TabContainer/Municiones")
	if not wt:
		# Compatibilidad si existía el nodo viejo en runtime
		var old = get_node_or_null("Window/TabContainer/Armas")
		if old:
			old.name = "Municiones"
			wt = old
	if not wt:
		var tabs = get_node_or_null("Window/TabContainer")
		if tabs:
			wt = Control.new(); wt.name = "Municiones"; tabs.add_child(wt)
			wt.set_script(WeaponsTabScript)
			if wt.has_method("setup"): wt.setup(self)
			
			# Reordenar pestaña para que aparezca al lado de Esferas (Esferas es 0, Municiones es 1)
			tabs.move_child(wt, 1)
	
	if is_open and wt and wt.has_method("update_ui"): wt.update_ui()

func _update_basic_attack_ui():
	var bt = get_node_or_null("Window/TabContainer/Ataque Básico")
	if not bt:
		var tabs = get_node_or_null("Window/TabContainer")
		if tabs:
			bt = Control.new()
			bt.name = "Ataque Básico"
			bt.set_script(BasicAttackTabScript)
			tabs.add_child(bt)
			if bt.has_method("setup"): bt.setup(self)
			tabs.move_child(bt, min(2, tabs.get_child_count() - 1))
	if is_open and bt and bt.has_method("update_ui"):
		bt.update_ui()

func _update_map_ui():
	var mt = get_node_or_null("Window/TabContainer/Mapa")
	if mt:
		mt.queue_free()

func _update_crafting_ui():
	var ct = get_node_or_null("Window/TabContainer/Crafteo")
	if not ct:
		var tabs = get_node_or_null("Window/TabContainer")
		if tabs:
			ct = Control.new(); ct.name = "Crafteo"; tabs.add_child(ct)
			ct.set_script(CraftingTabScript)
			if ct.has_method("setup"): ct.setup(self)
	
	if is_open and ct and ct.has_method("update_ui"): ct.update_ui()

# v262.520: Traductor de ID de ítem → código de slot (w/s/e/x)
func _get_slot_from_id(item_id: String) -> String:
	if item_id.begins_with("las") or item_id.begins_with("w"): return "w"
	elif item_id.begins_with("sh") or item_id.begins_with("s"): return "s"
	elif item_id.begins_with("en") or item_id.begins_with("e"):
		# v760.0: Las esferas (esfera_*) y expansores (exp_slot_*) son consumibles instalables, no motores
		if item_id.begins_with("esfera_") or item_id.begins_with("exp_slot_"): return "x"
		return "e"
	else: return "x"

func _on_game_notification(data: Dictionary):
	if not is_open: return
	var msg = str(data.get("msg", ""))
	var type = str(data.get("type", "info"))
	
	# v244.101: Si el inventario está abierto y hay un error de flota/piloto, mostrar modal explícito
	if type == "error":
		var m_upper = msg.to_upper()
		if "FLOTA" in m_upper or "PILOTO" in m_upper or "CLAN" in m_upper or "SOLICITUD" in m_upper or "LÍDER" in m_upper or "TAG" in m_upper:
			_show_result_modal("CENTRO DE COMANDO: ERROR", msg)

func _show_modal(title, msg, on_confirm, custom_node = null):
	modal_active = true
	var canvas_layer = CanvasLayer.new()
	canvas_layer.name = "ModalCanvasLayer"
	canvas_layer.layer = 120
	get_tree().root.add_child(canvas_layer)
	active_modales.append(canvas_layer)
	
	var overlay = Control.new()
	overlay.name = "ModalOverlay"
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	canvas_layer.add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	
	var p = PanelContainer.new(); p.custom_minimum_size = Vector2(420, 220)
	overlay.add_child(p)
	
	# Centrado dinámico robusto
	p.anchor_left = 0.5
	p.anchor_right = 0.5
	p.anchor_top = 0.5
	p.anchor_bottom = 0.5
	p.grow_horizontal = Control.GROW_DIRECTION_BOTH
	p.grow_vertical = Control.GROW_DIRECTION_BOTH
	p.offset_left = -p.custom_minimum_size.x / 2.0
	p.offset_right = p.custom_minimum_size.x / 2.0
	p.offset_top = -p.custom_minimum_size.y / 2.0
	p.offset_bottom = p.custom_minimum_size.y / 2.0
	
	var sb = StyleBoxFlat.new(); sb.bg_color = Color(0.01, 0.04, 0.08, 1); sb.border_width_top = 3; sb.border_color = Color.CYAN; p.add_theme_stylebox_override("panel", sb)
	var v = VBoxContainer.new(); v.add_theme_constant_override("separation", 20); p.add_child(v)
	var tl = Label.new(); tl.text = title; tl.horizontal_alignment = 1; tl.modulate = Color.CYAN; tl.add_theme_font_size_override("font_size", 14); v.add_child(tl)
	var rt = RichTextLabel.new(); rt.bbcode_enabled = true; rt.text = "[center]" + msg + "[/center]"; rt.fit_content = true; v.add_child(rt)
	if custom_node: v.add_child(custom_node)
	var hb = HBoxContainer.new(); hb.alignment = BoxContainer.ALIGNMENT_CENTER; hb.add_theme_constant_override("separation", 20); v.add_child(hb)
	var bc = Button.new(); bc.text = "  CONFIRMAR  "; bc.custom_minimum_size = Vector2(120, 40); bc.pressed.connect(func(): 
		on_confirm.call()
		if canvas_layer in active_modales: active_modales.erase(canvas_layer)
		canvas_layer.queue_free()
		modal_active = active_modales.size() > 0
	); hb.add_child(bc)
	var bx = Button.new(); bx.text = "   CANCELAR   "; bx.custom_minimum_size = Vector2(120, 40); bx.pressed.connect(func(): 
		if canvas_layer in active_modales: active_modales.erase(canvas_layer)
		canvas_layer.queue_free()
		modal_active = active_modales.size() > 0
	); hb.add_child(bx)

func _show_result_modal(title, msg):
	var canvas_layer = CanvasLayer.new()
	canvas_layer.name = "ResultCanvasLayer"
	canvas_layer.layer = 121
	get_tree().root.add_child(canvas_layer)
	active_modales.append(canvas_layer)
	
	var overlay = Control.new()
	overlay.name = "ResultOverlay"
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	canvas_layer.add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	
	var p = PanelContainer.new(); p.custom_minimum_size = Vector2(380, 160)
	overlay.add_child(p)
	
	# Centrado dinámico robusto
	p.anchor_left = 0.5
	p.anchor_right = 0.5
	p.anchor_top = 0.5
	p.anchor_bottom = 0.5
	p.grow_horizontal = Control.GROW_DIRECTION_BOTH
	p.grow_vertical = Control.GROW_DIRECTION_BOTH
	p.offset_left = -p.custom_minimum_size.x / 2.0
	p.offset_right = p.custom_minimum_size.x / 2.0
	p.offset_top = -p.custom_minimum_size.y / 2.0
	p.offset_bottom = p.custom_minimum_size.y / 2.0
	
	var sb = StyleBoxFlat.new(); sb.bg_color = Color(0,0.08,0.04, 1); sb.border_width_top = 2; sb.border_color = Color.GREEN; p.add_theme_stylebox_override("panel", sb)
	var v = VBoxContainer.new(); v.add_theme_constant_override("separation", 15); p.add_child(v)
	var tl = Label.new(); tl.text = title; tl.modulate = Color.GREEN; tl.horizontal_alignment = 1; v.add_child(tl)
	var m = Label.new(); m.text = msg; m.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; m.horizontal_alignment = 1; v.add_child(m)
	var b = Button.new(); b.text = "ENTENDIDO"; b.custom_minimum_size = Vector2(100, 35); b.pressed.connect(func(): 
		if canvas_layer in active_modales: active_modales.erase(canvas_layer)
		canvas_layer.queue_free()
		modal_active = active_modales.size() > 0
	); v.add_child(b)

func _update_quests_ui():
	var qt = get_node_or_null("Window/TabContainer/Misiones")
	if qt:
		qt.queue_free()

func _update_estadisticas_ui():
	var et = get_node_or_null("Window/TabContainer/Estadisticas")
	if et:
		et.queue_free()

func _on_party_updated_ui(_d) -> void:
	var pt = get_node_or_null("Window/TabContainer/Equipo")
	if pt and pt.has_method("update_ui"):
		pt.update_ui()
	if is_open:
		_update_clan_ui()

func _exit_tree() -> void:
	var vp := get_viewport()
	if is_instance_valid(vp) and vp.size_changed.is_connected(queue_redraw):
		vp.size_changed.disconnect(queue_redraw)
	if NetworkManager:
		for sig in ["inventory_data", "login_success", "auth_success"]:
			if NetworkManager.is_connected(sig, _on_inventory_received):
				NetworkManager.disconnect(sig, _on_inventory_received)
		if NetworkManager.has_signal("ship_equip_data") and NetworkManager.ship_equip_data.is_connected(_on_ship_equip_data):
			NetworkManager.ship_equip_data.disconnect(_on_ship_equip_data)
		if NetworkManager.clan_data.is_connected(_on_clan_data_received):
			NetworkManager.clan_data.disconnect(_on_clan_data_received)
		if NetworkManager.clan_member_status.is_connected(_on_clan_member_status):
			NetworkManager.clan_member_status.disconnect(_on_clan_member_status)
		if NetworkManager.game_notification.is_connected(_on_game_notification):
			NetworkManager.game_notification.disconnect(_on_game_notification)
	if PartyManager and PartyManager.party_updated.is_connected(_on_party_updated_ui):
		PartyManager.party_updated.disconnect(_on_party_updated_ui)

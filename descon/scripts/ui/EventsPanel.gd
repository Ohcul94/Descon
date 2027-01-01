extends Control

# EventsPanel.gd (v1.3 - Modular Event Center & Altar Defense)
# Sincronizado con la estética del Hangar (F1)

@onready var tabs = $Window/TabContainer
@onready var hunt_tab = get_node_or_null("Window/TabContainer/Hunt")
@onready var extraction_tab = get_node_or_null("Window/TabContainer/Extraction")
@onready var arenas_tab = get_node_or_null("Window/TabContainer/Arenas")
@onready var queue_btn = get_node_or_null("Window/TabContainer/Extraction/QueueButton")
@onready var status_label = get_node_or_null("Window/TabContainer/Extraction/StatusLabel")

var altar_defense_tab: VBoxContainer
var ad_queue_btn: Button
var ad_status_label: Label
var is_in_ad_queue = false

var arena_queue_btn: Button
var arena_status_label: Label
var is_in_arena_queue = false

var is_in_queue = false
var is_open = false

func _ready():
	var _f2_win = get_node_or_null("Window")
	if _f2_win:
		_f2_win.theme = preload("res://scripts/ui/ForgedUIStyle.gd").get_theme()
	if tabs:
		tabs.current_tab = 1 # v1.2: Mostrar Extracción (único construido) por defecto

		# Programmatic setup of Arenas Tab
		if arenas_tab:
			for child in arenas_tab.get_children():
				child.queue_free()
			
			var vbox = VBoxContainer.new()
			vbox.alignment = BoxContainer.ALIGNMENT_CENTER
			vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			arenas_tab.add_child(vbox)
			
			var arena_title = Label.new()
			arena_title.text = "COMBATE EN ARENAS (PVP)"
			arena_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			arena_title.add_theme_font_size_override("font_size", 24)
			arena_title.add_theme_color_override("font_color", Color(1, 0.2, 0.2))
			vbox.add_child(arena_title)
			
			arena_status_label = Label.new()
			arena_status_label.text = "ESTADO: DISPONIBLE"
			arena_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			vbox.add_child(arena_status_label)
			
			var arena_spacer = Control.new()
			arena_spacer.custom_minimum_size = Vector2(0, 20)
			vbox.add_child(arena_spacer)
			
			arena_queue_btn = Button.new()
			arena_queue_btn.custom_minimum_size = Vector2(240, 50)
			arena_queue_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			arena_queue_btn.text = "BUSCAR PARTIDA PVP"
			vbox.add_child(arena_queue_btn)
			arena_queue_btn.pressed.connect(_on_arena_queue_pressed)

		# Programmatic creation of Altar Defense tab
		altar_defense_tab = VBoxContainer.new()
		altar_defense_tab.name = "Defensa del Altar"
		altar_defense_tab.alignment = BoxContainer.ALIGNMENT_CENTER
		
		var ad_title = Label.new()
		ad_title.text = "DEFENSA DEL ALTAR"
		ad_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		ad_title.add_theme_font_size_override("font_size", 24)
		ad_title.add_theme_color_override("font_color", Color(0, 0.8, 1))
		altar_defense_tab.add_child(ad_title)
		
		ad_status_label = Label.new()
		ad_status_label.text = "ESTADO: DISPONIBLE"
		ad_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		altar_defense_tab.add_child(ad_status_label)
		
		var ad_spacer = Control.new()
		ad_spacer.custom_minimum_size = Vector2(0, 20)
		altar_defense_tab.add_child(ad_spacer)
		
		ad_queue_btn = Button.new()
		ad_queue_btn.custom_minimum_size = Vector2(240, 50)
		ad_queue_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		ad_queue_btn.text = "INSCRIBIR GRUPO"
		altar_defense_tab.add_child(ad_queue_btn)
		
		tabs.add_child(altar_defense_tab)
		ad_queue_btn.pressed.connect(_on_ad_queue_pressed)

	add_to_group("events_ui")
	add_to_group("inventory_ui") # v1.2: Tratar como panel principal
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	
	var win = get_node_or_null("Window")
	if win: 
		win.mouse_filter = Control.MOUSE_FILTER_STOP
		# Protocolo de exorcismo de títulos (como en Inventory.gd)
		for child in win.get_children():
			if child is Label: child.visible = false
		# Botón X real en cabecera (respeta apilamiento de CanvasLayer)
		if not win.get_node_or_null("BtnCloseF2"):
			var btn_close := preload("res://scripts/ui/ForgedUIStyle.gd").make_close_button(func():
				if is_open:
					toggle()
			, 26.0, "Cerrar (F2 / ESC)")
			btn_close.name = "BtnCloseF2"
			btn_close.set_anchors_preset(Control.PRESET_TOP_RIGHT)
			btn_close.offset_left = -36.0
			btn_close.offset_right = -10.0
			btn_close.offset_top = 6.0
			btn_close.offset_bottom = 32.0
			win.add_child(btn_close)
	
	if queue_btn:
		queue_btn.pressed.connect(_on_queue_pressed)
		
	if NetworkManager:
		NetworkManager.extraction_queue_joined.connect(_on_queue_joined)
		NetworkManager.extraction_match_found.connect(_on_match_found)
		NetworkManager.extraction_match_countdown.connect(_on_match_countdown)
		NetworkManager.extraction_match_cancelled.connect(_on_extraction_cancelled)
		
		NetworkManager.altar_defense_cancelled.connect(_on_ad_cancelled)
		NetworkManager.altar_defense_success.connect(_on_ad_success)
		
		NetworkManager.arena_queue_joined.connect(_on_arena_queue_joined)
		NetworkManager.arena_queue_left.connect(_on_arena_left)
		NetworkManager.arena_queue_update.connect(_on_arena_queue_update)
		NetworkManager.arena_match_started.connect(_on_arena_match_started)
		NetworkManager.arena_finished.connect(_on_arena_finished)
		
	# Sincronía Responsive
	get_viewport().size_changed.connect(queue_redraw)

func toggle():
	is_open = !is_open
	visible = is_open
	
	if is_open:
		_update_ui()
		UIWindowManager.register_open(self, func():
			if is_open: toggle()
		, Callable(), get_node_or_null("Window"))
	else:
		UIWindowManager.register_close(self)

	var hud = get_tree().get_first_node_in_group("hud")
	if is_instance_valid(hud) and hud.has_method("_update_icon_state"):
		hud._update_icon_state("Events", is_open)
		
	queue_redraw()

func _draw():
	if not visible: return
	var screen_size = get_viewport_rect().size
	# 85% de la pantalla para coincidir exactamente con el Inventario (F1)
	var r_size = Vector2(screen_size.x * 0.85, screen_size.y * 0.85)
	var r_pos = (screen_size - r_size) / 2.0
	
	# Actualizar Window física
	var win = get_node_or_null("Window")
	if win:
		win.position = r_pos
		win.size = r_size
		
		var tabs_node = win.get_node_or_null("TabContainer")
		if tabs_node:
			tabs_node.offset_top = 40; tabs_node.offset_left = 15
			tabs_node.offset_right = -15; tabs_node.offset_bottom = -15
	
	# Dibujar contenedor modal táctico AAA (Estética Aerospace Tactical Glass compartida con F1)
	HUDFrame.draw_tactical_modal(self, r_pos, r_size, "CENTRO DE EVENTOS Y MISIONES", false)

func _input(_event):
	pass

func _update_ui():
	if status_label:
		if is_in_queue:
			status_label.text = "ESTADO: BUSCANDO PARTIDA..."
			status_label.modulate = Color.GREEN
			queue_btn.text = "CANCELAR COLA"
		else:
			status_label.text = "ESTADO: DISPONIBLE"
			status_label.modulate = Color.WHITE
			queue_btn.text = "APLICAR EN COLA"
			
	if ad_status_label and ad_queue_btn:
		var has_party = PartyManager.current_party != null
		var is_leader = false
		var lp = get_tree().get_first_node_in_group("player")
		if is_instance_valid(lp) and has_party:
			is_leader = (lp.db_id == PartyManager.current_party.id)
			
		if is_in_ad_queue:
			ad_status_label.text = "ESTADO: GRUPO INSCRITO (ESPERANDO EVENTO)"
			ad_status_label.modulate = Color.GREEN
			ad_queue_btn.text = "CANCELAR INSCRIPCIÓN"
			ad_queue_btn.disabled = not is_leader if has_party else false
		else:
			ad_status_label.text = "ESTADO: DISPONIBLE"
			ad_status_label.modulate = Color.WHITE
			if has_party:
				if is_leader:
					ad_queue_btn.text = "INSCRIBIR GRUPO"
					ad_queue_btn.disabled = false
				else:
					ad_queue_btn.text = "SOLO LÍDER PUEDE INSCRIBIR"
					ad_queue_btn.disabled = true
			else:
				ad_queue_btn.text = "INSCRIBIRSE (SOLO)"
				ad_queue_btn.disabled = false
				
	if arena_status_label and arena_queue_btn:
		if is_in_arena_queue:
			arena_status_label.text = "ESTADO: BUSCANDO PARTIDA PVP..."
			arena_status_label.modulate = Color.GREEN
			arena_queue_btn.text = "CANCELAR BÚSQUEDA"
		else:
			arena_status_label.text = "ESTADO: DISPONIBLE"
			arena_status_label.modulate = Color.WHITE
			arena_queue_btn.text = "BUSCAR PARTIDA PVP"

func _on_queue_pressed():
	if not NetworkManager: return
	
	if is_in_queue:
		NetworkManager.send_event("leaveExtractionQueue", {})
		is_in_queue = false
		notify("HAS SALIDO DE LA COLA", "warn")
	else:
		NetworkManager.send_event("joinExtractionQueue", {})
		notify("UNIÉNDOSE A LA COLA...", "info")
	
	_update_ui()

func _on_ad_queue_pressed():
	if not NetworkManager: return
	
	if is_in_ad_queue:
		NetworkManager.send_event("leaveAltarDefenseQueue", {})
		is_in_ad_queue = false
		notify("INSCRIPCIÓN CANCELADA", "warn")
	else:
		NetworkManager.send_event("registerAltarDefenseParty", {})
		if PartyManager.current_party == null:
			is_in_ad_queue = true
			notify("TE HAS INSCRITO AL EVENTO", "success")
		else:
			notify("ENVIANDO INVITACIÓN A LOS COMPAÑEROS...", "info")
			
	_update_ui()

func _on_queue_joined(data: Dictionary):
	is_in_queue = true
	var pos = data.get("position", 1)
	notify("ESTÁS EN LA COLA (POSICIÓN: " + str(int(pos)) + ")", "success")
	_update_ui()

func _on_match_found(_data: Dictionary):
	is_in_queue = false
	is_open = false
	visible = false
	notify("¡PARTIDA ENCONTRADA! SALTANDO...", "success")
	_update_ui()

func _on_match_countdown(data: Dictionary):
	is_in_queue = true
	var time = data.get("remaining", 0)
	var ps = data.get("players", 0)
	var min_p = data.get("minPlayers", 0)
	if status_label:
		status_label.text = "PARTIDA INICIANDO EN %ds (%d/%d)" % [time, ps, min_p]
		status_label.modulate = Color.YELLOW

func notify(msg: String, type: String = "info"):
	var hud = get_tree().get_first_node_in_group("hud")
	if hud and hud.has_method("notify"):
		hud.notify(msg, type)

func _on_arena_queue_pressed():
	if not NetworkManager: return
	if is_in_arena_queue:
		NetworkManager.send_event("leaveArenaQueue", {})
		is_in_arena_queue = false
		notify("BÚSQUEDA CANCELADA", "warn")
	else:
		NetworkManager.send_event("joinArenaQueue", {})
		notify("UNIÉNDOSE A LA COLA DE ARENAS...", "info")
	_update_ui()

func _on_arena_queue_joined(_data):
	is_in_arena_queue = true
	notify("TE HAS UNIDO A LA COLA DE ARENAS", "success")
	_update_ui()

func _on_arena_queue_update(data):
	var count = data.get("count", 0)
	if arena_status_label and is_in_arena_queue:
		arena_status_label.text = "BUSCANDO PARTIDA... PILOTOS EN COLA: " + str(count)

func _on_arena_match_started(_data):
	is_in_arena_queue = false
	is_open = false
	visible = false
	notify("¡PARTIDA DE ARENA ENCONTRADA! PREPARANDO COMBATE...", "success")
	_update_ui()

func _on_extraction_cancelled(_d) -> void:
	is_in_queue = false
	_update_ui()

func _on_ad_cancelled(_d) -> void:
	is_in_ad_queue = false
	_update_ui()

func _on_ad_success(_d) -> void:
	is_in_ad_queue = false
	is_open = false
	visible = false
	_update_ui()

func _on_arena_left() -> void:
	is_in_arena_queue = false
	_update_ui()

func _on_arena_finished(_d) -> void:
	is_in_arena_queue = false
	_update_ui()

func _exit_tree() -> void:
	if UIWindowManager.is_reparenting:
		return
	var vp := get_viewport()
	if is_instance_valid(vp) and vp.size_changed.is_connected(queue_redraw):
		vp.size_changed.disconnect(queue_redraw)
	if NetworkManager:
		for pair in [
			["extraction_queue_joined", _on_queue_joined],
			["extraction_match_found", _on_match_found],
			["extraction_match_countdown", _on_match_countdown],
			["extraction_match_cancelled", _on_extraction_cancelled],
			["altar_defense_cancelled", _on_ad_cancelled],
			["altar_defense_success", _on_ad_success],
			["arena_queue_joined", _on_arena_queue_joined],
			["arena_queue_left", _on_arena_left],
			["arena_queue_update", _on_arena_queue_update],
			["arena_match_started", _on_arena_match_started],
			["arena_finished", _on_arena_finished],
		]:
			if NetworkManager.is_connected(pair[0], pair[1]):
				NetworkManager.disconnect(pair[0], pair[1])

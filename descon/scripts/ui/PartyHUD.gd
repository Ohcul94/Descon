extends HUDWindow

# PartyHUD.gd (HUD Draggable v1.50)
# Administra la lista de aliados y el arrastre de la ventana.

var MEMBER_ROW_SCENE = preload("res://scenes/ui/PartyMemberRow.tscn")

@onready var members_list = get_node_or_null("VBoxContainer/MembersList")

func _ready():
	window_id = "PartyHUD"
	header_height = 30 # Definir zona de arrastre superior
	z_index = 50
	pivot_offset = Vector2.ZERO
	
	# v167.30: Exorcismo de Títulos Superpuestos (Limpiar el .tscn)
	var drag_handler = get_node_or_null("DragHandler")
	if drag_handler and drag_handler is Panel:
		drag_handler.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
		drag_handler.mouse_filter = Control.MOUSE_FILTER_IGNORE
		drag_handler.visible = false
	for child in get_children():
		if child is Label:
			if "ESCUADRON" in child.text.to_upper() or "SQUAD" in child.text.to_upper():
				child.visible = false
				child.queue_free()
		elif child is Control and child.name != "VBoxContainer":
			# Buscar recursivamente si no es el contenedor de miembros
			for gc in child.get_children():
				if gc is Label and "ESCUADRON" in gc.text.to_upper():
					gc.visible = false; gc.queue_free()
	
	super._ready() # Iniciar HUDWindow (Draggable)
	
	# v167.30: Inyección de Cabecera Profesional (Estilo Sistema Recon)
	# _create_drag_handler()
	
	# Centrar verticalmente los contenedores del HUD de equipo
	var box = get_node_or_null("VBoxContainer")
	if box:
		box.alignment = BoxContainer.ALIGNMENT_CENTER
	if members_list:
		members_list.alignment = BoxContainer.ALIGNMENT_CENTER
	
	if PartyManager:
		PartyManager.party_updated.connect(_on_party_updated)
		visible = PartyManager.current_party != null
	_refresh_list()

func _create_drag_handler():
	# v167.30: Panel con Estilo Neón Cyan (Idéntico a Minimapa/Chat)
	var handle = Panel.new()
	handle.name = "Header"
	handle.custom_minimum_size = Vector2(170, 25)
	handle.mouse_filter = Control.MOUSE_FILTER_PASS
	
	var sb = StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0.6) # Translucidez táctica
	sb.border_width_bottom = 1
	sb.border_color = Color.CYAN
	handle.add_theme_stylebox_override("panel", sb)
	
	var label = Label.new()
	label.text = "ESCUADRÓN"
	label.add_theme_font_size_override("font_size", 13)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.modulate = Color.CYAN
	handle.add_child(label)
	
	add_child(handle)
	move_child(handle, 0)
	
	# Ajustar margen de la lista de miembros
	var box = get_node_or_null("VBoxContainer")
	if box: box.offset_top = 30

func _process(_delta):
	if visible and is_instance_valid(members_list):
		for row in members_list.get_children():
			if row.has_method("update_bars"):
				row.update_bars()

func _on_party_updated(_data):
	visible = PartyManager.current_party != null
	_refresh_list()

func _refresh_list():
	if not is_instance_valid(members_list): return
	
	for child in members_list.get_children():
		child.queue_free()
		
	var party = PartyManager.current_party
	if not party: 
		custom_minimum_size.y = 40 # Tamaño mínimo si está solo
		size.y = 40
		return
	
	var members = party.get("members", [])
	var names = party.get("names", [])
	
	# v306.19: TAMAÑO DINÁMICO AJUSTADO CON MARGEN DE SEGURIDAD
	# Altura base = Margen superior (30) + Margen inferior (30)
	# Fila = Alto de fila real (~55) + Separación (8) = 65px
	var row_height = 65
	var base_height = 60 
	var final_height = base_height + (members.size() * row_height)
	custom_minimum_size.y = final_height
	size.y = final_height
	
	for i in range(members.size()):
		var id = str(members[i])
		var p_name = names[i] if names.size() > i else "Piloto"
		
		var row = MEMBER_ROW_SCENE.instantiate()
		row.size_flags_horizontal = Control.SIZE_SHRINK_CENTER # Centrar horizontalmente la fila
		members_list.add_child(row)
		if row.has_method("setup"):
			row.setup(id, p_name)
	
	# v306.16: Forzar actualización del marco si existe
	var frame = get_node_or_null("SciFiFrame")
	if frame: frame.queue_redraw()

extends Control

# SkillsHUD.gd (v1.0 - Componente de Habilidades)

var _ammo_nodes = {}
var _max_cds = {}
var _touch_registry = {}
var _is_interference_ui_active = false
var _cooldown_fill_shader: Shader = null

# Apuntado MOBA: el drag se sigue a nivel HUD (no del botón) para que
# funcione aunque el dedo salga del rectángulo chiquito del slot.
var _aim_drag_active: bool = false
var _aim_touch_index: int = -1
var _aim_origin_vp: Vector2 = Vector2.ZERO
var _aim_node: Control = null

# v301.4: Cache de texturas de íconos para no recargar desde disco en cada frame
var _skill_icon_cache: Dictionary = {}

# Iconos de munición (estilo skill icons) — 1 por tipo, compartido entre tiers
var _ammo_icon_cache: Dictionary = {}
var _ammo_icon_paths: Dictionary = {
	"laser": "res://assets/Municiones/Iconos/laser/Laser.png",
	"missile": "res://assets/Municiones/Iconos/missile/Missile.png",
	"mine": "res://assets/Municiones/Iconos/mine/Mine.png",
	"siphon": "res://assets/Municiones/Iconos/siphon/Siphon.png",
	"emp": "res://assets/Municiones/Iconos/emp/Emp.png",
	"electron": "res://assets/Municiones/Iconos/electron/Electron.png",
	"melee": "res://assets/Municiones/Iconos/melee/Melee.png",
	"heal": "res://assets/Municiones/Iconos/heal/Heal.png",
}

var _skill_icon_paths: Dictionary = {
	"BLINK": "res://assets/Skills/Iconos/Utilidad/Destello/Destello.png",
	"TURBO-IMPULSO": "res://assets/Skills/Iconos/Utilidad/Turbo Impulso/Turbo Impulso.png",
	"HYPER-DASH": "res://assets/Skills/Iconos/Utilidad/HyperDash/HyperDash.png",
	"INVULNERABILIDAD": "res://assets/Skills/Iconos/Utilidad/Invulnerabilidad/Invulnerabilidad.png",
	"STEALTH": "res://assets/Skills/Iconos/Utilidad/Invisibilidad/Invisibilidad.png",
	"RESURRECCION": "res://assets/Skills/Iconos/Utilidad/Resurrecion/Resurrecion.png",
	"REFLECT-OMEGA": "res://assets/Skills/Iconos/Ataque/Reflect/Reflect.png",
	"ESFERA DE TERROR": "res://assets/Skills/Iconos/Ataque/Miedo/Miedo.png",
	"PROVOCACION": "res://assets/Skills/Iconos/Ataque/Provocacion/Provocacion.png",
	"HOOKSHOT": "res://assets/Skills/Iconos/Ataque/Hookshot/Hookshot.png",

	"VINCULO VITAL": "res://assets/Skills/Iconos/Cura/Vinculo Vital/Vinculo Vital.png",
	"REGENERACION ALFA": "res://assets/Skills/Iconos/Cura/Regeneracion Alfa/Regeneracion Alfa.png",
	"BALIZA DE CURACION": "res://assets/Skills/Iconos/Cura/Baliza Curativa/Baliza Curativa.png",
	"AUTO-REPARACION": "res://assets/Skills/Iconos/Cura/Auto Reparacion/AutoReparacion.png",
	"NANO-REGENERACION": "res://assets/Skills/Iconos/Cura/Nano Regeneracion/Nano Regeneracion.png",
	"ESCUDO CELULAR": "res://assets/Skills/Iconos/Defensa/Escudo Celular/Escudo Celular.png",
	"SMOKE-BOMB": "res://assets/Skills/Iconos/Defensa/Bomba de Humo/Bomba de Humo.png",
	"FROST-TRAIL": "res://assets/Skills/Iconos/Defensa/Camino de Hielo/Camino de Hielo.png",
	"BARRERA DE VIENTO": "res://assets/Skills/Iconos/Defensa/Barrera de Viento/Barrera de Viento.png",
	"ULT_SOBRECARGA": "res://assets/Skills/Iconos/Definitivas/Sobrecarga Omega/Sobrecarga Omega.png",
	"ULT_EJECUCION": "res://assets/Skills/Iconos/Definitivas/Sentencia de Ejecucion/Sentencia de Ejecucion.png",
	"ULT_BASTION": "res://assets/Skills/Iconos/Definitivas/Bastion Colosal/Bastion Colosal.png",
	"ULT_VORTICE": "res://assets/Skills/Iconos/Definitivas/Pulso Disruptor/Pulso Disruptor.png",
	"ULT_FLORECER": "res://assets/Skills/Iconos/Definitivas/Florecer Vital/Florecer Vital.png",
	"ULT_SANTUARIO": "res://assets/Skills/Iconos/Definitivas/Santuario Purificador/Santuario Purificador.png",
	"ULT_FANTASMA": "res://assets/Skills/Iconos/Definitivas/Paso Fantasma/Paso Fantasma.png",
	"ULT_OVERCLOCK": "res://assets/Skills/Iconos/Definitivas/Overclock Temporal/Overclock Temporal.png",
}

var s1 = null
var s2 = null
var s3 = null
var s4 = null

var sb_slot = null
var sl = null
var smi = null
var sei = null


func _ready():
	print("[SkillsHUD] Iniciando componente modular.")
	
	s1 = get_node_or_null("Sphere1Slot")
	s2 = get_node_or_null("Sphere2Slot")
	s3 = get_node_or_null("Sphere3Slot")
	s4 = get_node_or_null("Sphere4Slot")
	
	sb_slot = get_node_or_null("BasicAttackSlot")
	sl = get_node_or_null("LaserSlot")
	smi = get_node_or_null("MissileSlot")
	sei = get_node_or_null("MineSlot")
	
	# Inyectar dinámicamente el slot dedicado de Ataque Básico a la izquierda de Q (LaserSlot)
	if not sb_slot and sl:
		sb_slot = sl.duplicate()
		sb_slot.name = "BasicAttackSlot"
		sl.get_parent().add_child(sb_slot)
		sl.get_parent().move_child(sb_slot, 0)
		for child in sb_slot.find_children("*", "Label", true, false):
			if child.name == "ammo-q" or child.name == "ammo-w" or child.name == "ammo-e":
				child.visible = false
			else:
				child.text = ""
		for child_ctrl in sb_slot.get_children():
			if child_ctrl.name in ["TouchButton", "AimIndicatorBG", "AimIndicator", "AmmoIconRect", "CooldownOverlay", "BindingLabel"]:
				sb_slot.remove_child(child_ctrl)
				child_ctrl.queue_free()
		print("[SkillsHUD] BasicAttackSlot inyectado dinámicamente.")
	
	# v230.10: Inyección dinámica del 4to slot si no existe en la escena
	if not s4 and s3:
		s4 = s3.duplicate()
		s4.name = "Sphere4Slot"
		s3.get_parent().add_child(s4)
		if not s3.get_parent() is BoxContainer:
			s4.position = s3.position + Vector2(s3.size.x + 10, 0)
		
		for child in s4.find_children("*", "Label", true, false):
			child.text = ""
		print("[SkillsHUD] Sphere4Slot inyectado dinámicamente.")

	if s1: _make_clickable(s1, _on_sphere_slot_gui_input.bind(null, 0))
	if s2: _make_clickable(s2, _on_sphere_slot_gui_input.bind(null, 1))
	if s3: _make_clickable(s3, _on_sphere_slot_gui_input.bind(null, 2))
	if s4: _make_clickable(s4, _on_sphere_slot_gui_input.bind(null, 3))
	
	if sb_slot: _make_clickable(sb_slot, _on_basic_slot_gui_input.bind(null))
	if sl: _make_clickable(sl, _on_base_slot_gui_input.bind(null, 0))
	if smi: _make_clickable(smi, _on_base_slot_gui_input.bind(null, 1))
	if sei: _make_clickable(sei, _on_base_slot_gui_input.bind(null, 2))
	
	_ammo_nodes[0] = get_node_or_null("LaserSlot/ammo-q")
	_ammo_nodes[1] = get_node_or_null("MissileSlot/ammo-w")
	_ammo_nodes[2] = get_node_or_null("MineSlot/ammo-e")
	for idx in _ammo_nodes:
		if is_instance_valid(_ammo_nodes[idx]): _ammo_nodes[idx].visible = false

	if NetworkManager:
		if not NetworkManager.interference_event.is_connected(_on_interference_event):
			NetworkManager.interference_event.connect(_on_interference_event)
		if NetworkManager.config_updated.is_connected(_on_config_updated):
			NetworkManager.config_updated.disconnect(_on_config_updated)
		NetworkManager.config_updated.connect(_on_config_updated)
			
	_ensure_ammo_popup()
	set_process(true)

func _process(_delta):
	var p_node = get_tree().get_first_node_in_group("player")
	if not is_instance_valid(p_node) or p_node.get("is_dead") or p_node.get("entity_id") == "":
		return
	
	# Monitoreo de hover de 2 segundos para desplegar popup arriba del cuadrito
	if is_instance_valid(_current_hover_slot):
		var btn = _current_hover_slot.get_node_or_null("TouchButton") as Button
		var is_hovering = false
		if is_instance_valid(btn):
			is_hovering = btn.is_hovered()
		else:
			is_hovering = _current_hover_slot.get_global_rect().has_point(_current_hover_slot.get_global_mouse_position())
		
		if not is_hovering:
			_on_slot_mouse_exited(_current_hover_slot)
		else:
			var mouse_busy = Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) or _aim_drag_active
			if mouse_busy:
				_hover_click_suppressed = true
				_hover_timer = 0.0
				_hover_triggered = false
				_hide_ammo_popup()
			elif not _hover_click_suppressed and not _hover_triggered:
				_hover_timer += _delta
				if _hover_timer >= 2.0:
					_hover_triggered = true
					_show_ammo_popup_for_slot(_current_hover_slot)

	_update_basic_attack_ui(p_node, get_node_or_null("BasicAttackSlot"))
	_update_skill_ui(0, p_node, get_node_or_null("LaserSlot"))
	_update_skill_ui(1, p_node, get_node_or_null("MissileSlot"))
	_update_ultimate_slot_ui(p_node, get_node_or_null("MineSlot"))
	
	_update_sphere_ui(0, p_node, get_node_or_null("Sphere1Slot"))
	_update_sphere_ui(1, p_node, get_node_or_null("Sphere2Slot"))
	_update_sphere_ui(2, p_node, get_node_or_null("Sphere3Slot"))
	_update_sphere_ui(3, p_node, get_node_or_null("Sphere4Slot"))
	
	_update_all_slot_combo_badges(p_node)
	_sync_hud_keys()
	
	# Efecto Glitch en slots si hay interferencia
	if _is_interference_ui_active:
		for slot in find_children("*Slot", "Control", true, false):
			if not slot.has_meta("orig_pos"): slot.set_meta("orig_pos", slot.position)
			var op = slot.get_meta("orig_pos")
			
			slot.position = op + Vector2(randf_range(-1.5, 1.5), randf_range(-1.5, 1.5))
			slot.modulate.a = randf_range(0.6, 0.9)
	else:
		for slot in find_children("*Slot", "Control", true, false):
			if slot.has_meta("orig_pos"):
				slot.position = slot.get_meta("orig_pos")
				slot.modulate.a = 1.0
				slot.remove_meta("orig_pos")

func _on_interference_event(data: Dictionary):
	var duration = data.get("duration", 4000.0) / 1000.0
	set_interference_mode(true)
	await get_tree().create_timer(duration).timeout
	set_interference_mode(false)

func set_interference_mode(p_active: bool):
	_is_interference_ui_active = p_active
	for slot in find_children("*Slot", "Control", true, false):
		if p_active:
			slot.modulate = Color(1.0, 0.3, 0.3, 0.8) # Rojo Interferencia
		else:
			slot.modulate = Color(1, 1, 1, slot.modulate.a)

func _sync_hud_keys():
	var all_slots = find_children("*Slot", "Control", true, false)
	var slot_to_action = {
		"BasicAttackSlot": "basic_attack",
		"LaserSlot": "slot_1", "MissileSlot": "slot_2", "MineSlot": "slot_3",
		"Sphere1Slot": "slot_4", "Sphere2Slot": "slot_5", 
		"Sphere3Slot": "slot_6", "Sphere4Slot": "slot_7"
	}

	for slot in all_slots:
		var action = slot_to_action.get(slot.name, "")
		if action == "": continue
		
		var lbl = slot.get_node_or_null("BindingLabel")
		if not is_instance_valid(lbl):
			lbl = Label.new()
			lbl.name = "BindingLabel"
			lbl.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
			lbl.grow_horizontal = Control.GROW_DIRECTION_BOTH
			lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			lbl.offset_top = 8 
			lbl.add_theme_font_size_override("font_size", 12)
			lbl.add_theme_color_override("font_color", Color.WHITE)
			lbl.add_theme_color_override("font_outline_color", Color.BLACK)
			lbl.add_theme_constant_override("outline_size", 4)
			slot.add_child(lbl)
			
		if is_instance_valid(lbl):
			var evs = InputMap.action_get_events(action)
			if evs.size() > 0:
				var txt = evs[0].as_text().replace(" (Physical)", "").replace(" - Physical", "")
				if txt.begins_with("Mouse Button"): txt = "M" + txt.replace("Mouse Button ", "")
				lbl.text = txt.to_upper()
			else:
				lbl.text = "-"
			
			slot.move_child(lbl, slot.get_child_count() - 1)
			lbl.visible = true
		
		# ¿Hay icono de munición visible? Si sí, el label de tipo "Label" queda oculto
		var ammo_icon = slot.get_node_or_null("AmmoIconRect") as TextureRect
		var has_ammo_icon = is_instance_valid(ammo_icon) and ammo_icon.visible and ammo_icon.texture != null

		for child in slot.get_children():
			if child is Label and child.name != "BindingLabel" and child.name != "CD":
				if child.name == "Key" or child.name == "ammo-q" or child.name == "ammo-w" or child.name == "ammo-e":
					child.visible = false
					continue
				if child.name in ["UltEmojiLabel", "BasicEmojiLabel", "BasicPassiveBadge", "BasicFinisherStar"]:
					continue
				if slot.name == "MineSlot" and child.name == "Label":
					child.visible = false
					continue
				# El label central de tipo de munición se oculta si hay icono
				if child.name == "Label" and has_ammo_icon:
					child.visible = false
					continue
				child.visible = true
				child.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				child.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
				child.grow_horizontal = Control.GROW_DIRECTION_BOTH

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

func _fmt_time_ms(v) -> String:
	var sec = float(v) / 1000.0
	return _fmt_num(sec) + "s"

func _fmt_num(v) -> String:
	var f = float(v)
	if abs(f - round(f)) < 0.0001:
		return str(int(round(f)))
	var s = "%.2f" % f
	while s.ends_with("0"):
		s = s.substr(0, s.length() - 1)
	if s.ends_with("."):
		s = s.substr(0, s.length() - 1)
	return s

var _current_hover_slot: Control = null
var _hover_timer: float = 0.0
var _hover_triggered: bool = false
var _hover_click_suppressed: bool = false
var _ammo_popup: PanelContainer = null
var _ammo_popup_content: VBoxContainer = null

func _ensure_ammo_popup():
	if is_instance_valid(_ammo_popup):
		return
	_ammo_popup = PanelContainer.new()
	_ammo_popup.name = "AmmoHUDHoverPopup"
	_ammo_popup.top_level = true
	_ammo_popup.z_index = 250
	_ammo_popup.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ammo_popup.visible = false
	_ammo_popup.custom_minimum_size = Vector2(250, 0)

	var sb = StyleBoxFlat.new()
	sb.bg_color = Color(0.015, 0.04, 0.08, 0.95)
	sb.border_color = Color(0.0, 0.85, 1.0, 0.85)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	sb.shadow_color = Color(0, 0, 0, 0.7)
	sb.shadow_size = 8
	sb.shadow_offset = Vector2(0, 2)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	_ammo_popup.add_theme_stylebox_override("panel", sb)

	_ammo_popup_content = VBoxContainer.new()
	_ammo_popup_content.name = "ContentVBox"
	_ammo_popup_content.alignment = BoxContainer.ALIGNMENT_BEGIN
	_ammo_popup_content.add_theme_constant_override("separation", 3)
	_ammo_popup_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ammo_popup_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ammo_popup_content.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_ammo_popup.add_child(_ammo_popup_content)

	var target_parent = get_parent()
	if not is_instance_valid(target_parent):
		target_parent = self
	target_parent.add_child(_ammo_popup)

func _on_slot_mouse_entered(slot_node: Control):
	if not (slot_node in [sb_slot, sl, smi, sei, s1, s2, s3, s4]):
		return
	if _current_hover_slot == slot_node:
		return
	_current_hover_slot = slot_node
	_hover_timer = 0.0
	_hover_triggered = false
	_hover_click_suppressed = Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)

func _on_slot_mouse_exited(slot_node: Control):
	if _current_hover_slot == slot_node:
		_current_hover_slot = null
		_hover_timer = 0.0
		_hover_triggered = false
		_hover_click_suppressed = false
		_hide_ammo_popup()

func _hide_ammo_popup():
	if is_instance_valid(_ammo_popup):
		_ammo_popup.visible = false

func _show_ammo_popup_for_slot(slot: Control):
	if not is_instance_valid(slot):
		return
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) or _aim_drag_active:
		return
	var p_node = get_tree().get_first_node_in_group("player")
	if not is_instance_valid(p_node):
		return

	var has_content := false
	if slot == sb_slot:
		has_content = _update_basic_attack_popup_content(p_node)
	elif slot == sl or slot == smi:
		if not p_node.get("ammo_slots"): return
		var slot_idx = 0 if slot == sl else 1
		if slot_idx >= p_node.ammo_slots.size(): return
		var type = str(p_node.ammo_slots[slot_idx]).to_lower()
		if type.is_empty(): return
		var t_idx = int(p_node.selected_ammo.get(type, 0)) if p_node.get("selected_ammo") else 0
		_update_popup_content(type, t_idx, p_node)
		has_content = true
	elif slot == sei:
		has_content = _update_ultimate_popup_content(p_node)
	elif slot in [s1, s2, s3, s4]:
		var sph_idx = 0
		if slot == s2: sph_idx = 1
		elif slot == s3: sph_idx = 2
		elif slot == s4: sph_idx = 3
		has_content = _update_sphere_skill_popup_content(sph_idx, p_node)

	if not has_content:
		return

	_ammo_popup.visible = true
	_ammo_popup.size = Vector2(250, 0)
	_ammo_popup.reset_size()
	var min_s = _ammo_popup.get_combined_minimum_size()
	var popup_w = max(min_s.x, 250.0)
	var popup_h = max(min_s.y, 40.0)
	_ammo_popup.size = Vector2(popup_w, popup_h)

	var slot_rect = slot.get_global_rect()
	var center_x = slot_rect.position.x + (slot_rect.size.x * 0.5) - (popup_w * 0.5)
	var top_y = slot_rect.position.y - popup_h - 12.0

	var vp_size = get_viewport_rect().size
	center_x = clamp(center_x, 10.0, vp_size.x - popup_w - 10.0)
	top_y = max(10.0, top_y)

	_ammo_popup.global_position = Vector2(center_x, top_y)

func _update_popup_content(type: String, t_idx: int, ref):
	_ensure_ammo_popup()
	if not is_instance_valid(_ammo_popup_content):
		return

	for child in _ammo_popup_content.get_children():
		_ammo_popup_content.remove_child(child)
		child.queue_free()

	var type_names = {
		"laser": "LÁSER FRONTAL", "missile": "MISIL TÁCTICO", "mine": "MINA DE PROXIMIDAD",
		"melee": "CORTADOR MELEE", "heal": "PROYECTIL CURATIVO", "siphon": "ROBO DE VIDA",
		"emp": "PULSO EMP", "electron": "ELECTRÓN"
	}
	var type_colors = {
		"laser": Color(0.3, 0.85, 1.0), "missile": Color(1.0, 0.55, 0.2), "mine": Color(1.0, 0.85, 0.2),
		"melee": Color(1.0, 0.35, 0.35), "heal": Color(0.35, 1.0, 0.55), "siphon": Color(1.0, 0.45, 0.95),
		"emp": Color(0.4, 0.65, 1.0), "electron": Color(0.35, 0.95, 1.0)
	}

	var name_str = type_names.get(type, type.to_upper())
	var accent_color = type_colors.get(type, Color(0.0, 0.85, 1.0))

	var sb = _ammo_popup.get_theme_stylebox("panel") as StyleBoxFlat
	if sb:
		sb.border_color = accent_color

	var title_lbl = Label.new()
	title_lbl.text = "=== " + name_str + " ==="
	title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title_lbl.add_theme_font_size_override("font_size", 11)
	title_lbl.add_theme_color_override("font_color", accent_color)
	title_lbl.add_theme_color_override("font_outline_color", Color.BLACK)
	title_lbl.add_theme_constant_override("outline_size", 3)
	_ammo_popup_content.add_child(title_lbl)

	var cfg = {}
	if GameConstants:
		var ammo_base = GameConstants.SHOP_ITEMS.get("ammo", {})
		var list = ammo_base.get(type, [])
		if typeof(list) == TYPE_ARRAY and t_idx >= 0 and t_idx < list.size():
			cfg = list[t_idx] if typeof(list[t_idx]) == TYPE_DICTIONARY else {}

	var default_ranges = {"laser": 500.0, "missile": 800.0, "mine": 1100.0, "melee": 200.0, "heal": 600.0, "siphon": 600.0, "emp": 500.0, "electron": 500.0}
	var default_speeds = {"laser": 1000.0, "missile": 800.0, "mine": 1200.0, "melee": 1500.0, "heal": 1000.0, "siphon": 1200.0, "emp": 800.0, "electron": 600.0}
	var default_cds = {"laser": 1000.0, "missile": 3000.0, "mine": 5000.0, "melee": 1000.0, "heal": 2000.0, "siphon": 3000.0, "emp": 4000.0, "electron": 4000.0}

	var ts = get_tree().get_first_node_in_group("talent_system")
	var dyn_bonuses: Dictionary = ts.get_dynamic_bonuses() if is_instance_valid(ts) else {}
	var dmg_bonus = dyn_bonuses.get("ammo:" + type + ":damage", null)
	var r_bonus = dyn_bonuses.get("ammo:" + type + ":range", null)
	var spd_bonus = dyn_bonuses.get("ammo:" + type + ":bulletSpeed", null)
	var cd_bonus = dyn_bonuses.get("ammo:" + type + ":cooldown", null)

	var ship_dmg = float(ref.base_laser_damage) if (is_instance_valid(ref) and "base_laser_damage" in ref) else 100.0

	var add_line = func(text: String, col: Color):
		var lbl = Label.new()
		lbl.text = text
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lbl.add_theme_font_size_override("font_size", 10)
		lbl.add_theme_color_override("font_color", col)
		lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
		lbl.add_theme_constant_override("outline_size", 2)
		_ammo_popup_content.add_child(lbl)

	# 1. Daño
	var mults = GameConstants.AMMO_MULTIPLIERS.get(type, [1.0]) if GameConstants else [1.0]
	var base_m = float(mults[t_idx]) if (typeof(mults) == TYPE_ARRAY and t_idx < mults.size() and mults[t_idx] != null) else 1.0
	var base_dmg = round(ship_dmg * base_m)
	if dmg_bonus:
		var d_val = float(dmg_bonus.get("val", 0.0))
		var total_m = base_m
		if dmg_bonus.get("flat", false):
			total_m += d_val
			var final_dmg = round(ship_dmg * total_m)
			var added_dmg = final_dmg - base_dmg
			add_line.call("💥 Daño: %s + %s = %s DMG" % [_fmt_num(base_dmg), _fmt_num(added_dmg), _fmt_num(final_dmg)], Color(1.0, 0.45, 0.45))
		elif d_val != 0.0:
			total_m = base_m * (1.0 + d_val)
			var final_dmg = round(ship_dmg * total_m)
			var added_dmg = final_dmg - base_dmg
			add_line.call("💥 Daño: %s + %s (+%s%%) = %s DMG" % [_fmt_num(base_dmg), _fmt_num(added_dmg), _fmt_num(d_val * 100.0), _fmt_num(final_dmg)], Color(1.0, 0.45, 0.45))
		else:
			add_line.call("💥 Daño: %s DMG (x%s)" % [_fmt_num(base_dmg), _fmt_num(base_m)], Color(1.0, 0.45, 0.45))
	else:
		add_line.call("💥 Daño: %s DMG (x%s)" % [_fmt_num(base_dmg), _fmt_num(base_m)], Color(1.0, 0.45, 0.45))

	# 2. Alcance
	var base_r = float(cfg.range) if cfg.has("range") else float(default_ranges.get(type, 500.0))
	if r_bonus:
		var r_val = float(r_bonus.get("val", 0.0))
		if r_bonus.get("flat", false):
			var total_r = base_r + r_val
			add_line.call("🎯 Alcance: %s + %s = %s" % [_fmt_num(base_r), _fmt_num(r_val), _fmt_num(total_r)], Color(0.35, 0.9, 1.0))
		elif r_val != 0.0:
			var added = base_r * r_val
			var total_r = base_r * (1.0 + r_val)
			add_line.call("🎯 Alcance: %s + %s (+%s%%) = %s" % [_fmt_num(base_r), _fmt_num(added), _fmt_num(r_val * 100.0), _fmt_num(total_r)], Color(0.35, 0.9, 1.0))
		else:
			add_line.call("🎯 Alcance: %s" % [_fmt_num(base_r)], Color(0.35, 0.9, 1.0))
	else:
		add_line.call("🎯 Alcance: %s" % [_fmt_num(base_r)], Color(0.35, 0.9, 1.0))

	# 3. Velocidad
	var base_spd = float(cfg.bulletSpeed) if cfg.has("bulletSpeed") else float(default_speeds.get(type, 800.0))
	if spd_bonus:
		var s_val = float(spd_bonus.get("val", 0.0))
		if spd_bonus.get("flat", false):
			var total_spd = base_spd + s_val
			add_line.call("⚡ Velocidad: %s + %s = %s" % [_fmt_num(base_spd), _fmt_num(s_val), _fmt_num(total_spd)], Color(1.0, 0.9, 0.35))
		elif s_val != 0.0:
			var added = base_spd * s_val
			var total_spd = base_spd * (1.0 + s_val)
			add_line.call("⚡ Velocidad: %s + %s (+%s%%) = %s" % [_fmt_num(base_spd), _fmt_num(added), _fmt_num(s_val * 100.0), _fmt_num(total_spd)], Color(1.0, 0.9, 0.35))
		else:
			add_line.call("⚡ Velocidad: %s" % [_fmt_num(base_spd)], Color(1.0, 0.9, 0.35))
	else:
		add_line.call("⚡ Velocidad: %s" % [_fmt_num(base_spd)], Color(1.0, 0.9, 0.35))

	# 4. Cooldown
	var base_cd_ms = float(cfg.cooldown) if cfg.has("cooldown") else float(default_cds.get(type, 1000.0))
	var cd_red = abs(float(cd_bonus.get("val", 0.0))) if cd_bonus else 0.0
	if is_instance_valid(ts) and ts.has_method("get_bonuses"):
		cd_red += abs(float(ts.get_bonuses().get("fire_rate_pct", 0.0)))
	if is_instance_valid(ref) and bool(ref.get("ultimate_passive_active")) and str(ref.get("equipped_ultimate")) != "" and NetworkManager and NetworkManager.server_config:
		var u_cd_cfg = NetworkManager.server_config.get("skillsData", {}).get(str(ref.get("equipped_ultimate")), {})
		if typeof(u_cd_cfg) == TYPE_DICTIONARY:
			var u_ps = u_cd_cfg.get("passive", {}).get("stats", {})
			if typeof(u_ps) == TYPE_DICTIONARY:
				cd_red += abs(float(u_ps.get("fireRatePct", 0.0))) / 100.0
	if cd_red > 0.001:
		var total_cd_ms = max(50.0, base_cd_ms * maxf(0.1, 1.0 - cd_red))
		var diff_ms = base_cd_ms - total_cd_ms
		var base_cd_s = _fmt_time_ms(base_cd_ms)
		var total_cd_s = _fmt_time_ms(total_cd_ms)
		add_line.call("⏱️ Recarga: %s - %s (-%s%%) = %s" % [base_cd_s, _fmt_time_ms(diff_ms), _fmt_num(cd_red * 100.0), total_cd_s], Color(0.4, 1.0, 0.5))
	else:
		add_line.call("⏱️ Recarga: %s" % [_fmt_time_ms(base_cd_ms)], Color(0.4, 1.0, 0.5))

	# 5. Canalizado
	if cfg.has("castTimeMs") and int(cfg.castTimeMs) > 0:
		var base_cast_ms = float(cfg.castTimeMs)
		var cast_red = 0.0
		var cast_bonus = dyn_bonuses.get("ammo:" + type + ":castTimeMs", null)
		if cast_bonus:
			cast_red += abs(float(cast_bonus.get("val", 0.0)))
		if is_instance_valid(ts) and ts.has_method("get_bonuses"):
			cast_red += abs(float(ts.get_bonuses().get("cast_time_reduction", 0.0)))
		if is_instance_valid(ref) and bool(ref.get("ultimate_passive_active")) and str(ref.get("equipped_ultimate")) != "" and NetworkManager and NetworkManager.server_config:
			var uc_cfg = NetworkManager.server_config.get("skillsData", {}).get(str(ref.get("equipped_ultimate")), {})
			if typeof(uc_cfg) == TYPE_DICTIONARY:
				var uc_ps = uc_cfg.get("passive", {}).get("stats", {})
				if typeof(uc_ps) == TYPE_DICTIONARY:
					cast_red += abs(float(uc_ps.get("castTimeReductionPct", 0.0))) / 100.0
		if cast_red > 0.001:
			var total_cast_ms = roundf(base_cast_ms * maxf(0.1, 1.0 - cast_red))
			add_line.call("⏳ Canalizado: %s (-%s%%) = %s" % [_fmt_time_ms(base_cast_ms), _fmt_num(cast_red * 100.0), _fmt_time_ms(total_cast_ms)], Color(0.85, 0.85, 1.0))
		else:
			add_line.call("⏳ Canalizado: " + _fmt_time_ms(base_cast_ms), Color(0.85, 0.85, 1.0))

	# 6. Radio de explosión
	if cfg.has("explosionRadius") and int(cfg.explosionRadius) > 0:
		add_line.call("💣 Radio de explosión: " + _fmt_num(cfg.explosionRadius), Color(1.0, 0.65, 0.25))

	# 7. Duración en mapa
	if cfg.has("lifetimeMs") and int(cfg.lifetimeMs) > 0:
		add_line.call("⏳ Duración en mapa: " + _fmt_time_ms(cfg.lifetimeMs), Color(0.75, 0.75, 0.85))

	# 8. Efectos específicos
	match type:
		"heal":
			if cfg.has("healPctPvE"):
				add_line.call("💚 Cura: +" + _fmt_num(cfg.healPctPvE) + "% de daño como vida (PvE)", Color(0.35, 1.0, 0.55))
			if cfg.has("healPctVictimPvP") or cfg.has("healPctAttackerPvP"):
				add_line.call("💚 Cura PvP: aliado +" + _fmt_num(cfg.get("healPctVictimPvP", 80)) + "% / atacante +" + _fmt_num(cfg.get("healPctAttackerPvP", 30)) + "%", Color(0.35, 1.0, 0.55))
		"siphon":
			if cfg.has("siphonPct"):
				add_line.call("🔮 Robo de vida: absorbe +" + _fmt_num(cfg.siphonPct) + "% de daño", Color(1.0, 0.45, 0.95))
		"emp":
			if cfg.has("silenceDurationMs"):
				add_line.call("📡 Silencio EMP: anula habilidades por " + _fmt_time_ms(cfg.silenceDurationMs), Color(0.4, 0.65, 1.0))
		"melee":
			if cfg.has("slowDurationMs"):
				add_line.call("⚔️ Ralentización: %s (-%s vel.)" % [_fmt_time_ms(cfg.slowDurationMs), _fmt_num(cfg.get("slowAmount", 200))], Color(1.0, 0.55, 0.35))
		"electron":
			if cfg.has("speedBuffPct"):
				add_line.call("⚛️ Buff Velocidad: +%s%% por impacto (%s, máx %s acum.)" % [_fmt_num(cfg.speedBuffPct), _fmt_time_ms(cfg.get("speedBuffDurationMs", 3000)), _fmt_num(cfg.get("speedBuffMaxStacks", 4))], Color(0.35, 0.95, 1.0))

func _find_skill_cfg_for_popup(skill_key: String) -> Dictionary:
	var server_skills = NetworkManager.server_config.get("skillsData", {}) if NetworkManager and NetworkManager.server_config else {}
	if server_skills.has(skill_key) and typeof(server_skills[skill_key]) == TYPE_DICTIONARY:
		return server_skills[skill_key]
	var needle = skill_key.to_upper().strip_edges().replace("Ó", "O").replace("É", "E").replace("Í", "I").replace("Á", "A").replace("Ú", "U").replace("Ü", "U")
	for k in server_skills.keys():
		var kn = str(k).to_upper().strip_edges().replace("Ó", "O").replace("É", "E").replace("Í", "I").replace("Á", "A").replace("Ú", "U").replace("Ü", "U")
		if kn == needle and typeof(server_skills[k]) == TYPE_DICTIONARY:
			return server_skills[k]
	if GameConstants and GameConstants.SKILLS_DATA.has(needle):
		return GameConstants.SKILLS_DATA[needle]
	return {}

func _branch_color_for_popup(type_str: String) -> Color:
	var t = type_str.to_lower()
	if "ataque" in t: return Color(1.0, 0.35, 0.35)
	if "defensa" in t: return Color(0.35, 0.78, 1.0)
	if "curacion" in t or "curación" in t: return Color(0.4, 1.0, 0.55)
	if "utilidad" in t or "movimiento" in t: return Color(1.0, 0.88, 0.3)
	return Color(0.0, 0.85, 1.0)

func _populate_skill_popup(title_str: String, accent_color: Color, cfg: Dictionary, is_ult: bool = false, passive_on: bool = false):
	_ensure_ammo_popup()
	if not is_instance_valid(_ammo_popup_content):
		return
	for child in _ammo_popup_content.get_children():
		_ammo_popup_content.remove_child(child)
		child.queue_free()

	var sb = _ammo_popup.get_theme_stylebox("panel") as StyleBoxFlat
	if sb:
		sb.border_color = accent_color

	var title_lbl = Label.new()
	title_lbl.text = "=== " + title_str.to_upper() + " ==="
	title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_lbl.add_theme_font_size_override("font_size", 11)
	title_lbl.add_theme_color_override("font_color", accent_color)
	title_lbl.add_theme_color_override("font_outline_color", Color.BLACK)
	title_lbl.add_theme_constant_override("outline_size", 3)
	_ammo_popup_content.add_child(title_lbl)

	var desc_txt = str(cfg.get("desc", "")).strip_edges()
	if desc_txt != "":
		var d_lbl = Label.new()
		d_lbl.text = desc_txt
		d_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		d_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		d_lbl.custom_minimum_size = Vector2(226, 0)
		d_lbl.add_theme_font_size_override("font_size", 9)
		d_lbl.add_theme_color_override("font_color", Color(0.88, 0.9, 0.96, 0.85))
		_ammo_popup_content.add_child(d_lbl)

	var add_line = func(text: String, col: Color):
		var lbl = Label.new()
		lbl.text = text
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.add_theme_font_size_override("font_size", 10)
		lbl.add_theme_color_override("font_color", col)
		lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
		lbl.add_theme_constant_override("outline_size", 2)
		_ammo_popup_content.add_child(lbl)

	var s_type = str(cfg.get("type", "")).to_lower()
	var amount_val = float(cfg.get("amount", 0))
	if amount_val > 0.0:
		if "curacion" in s_type or "curación" in s_type:
			add_line.call("💚 Curación: " + _fmt_num(amount_val) + " pts", Color(0.35, 1.0, 0.55))
		elif "defensa" in s_type:
			if str(cfg.get("ultEffect", "")) == "fortress_pulse" or not cfg.has("ultEffect"):
				add_line.call("🛡️ Escudo: +" + _fmt_num(amount_val) + " pts", Color(0.4, 0.85, 1.0))
		elif "utilidad" in s_type and str(cfg.get("ultEffect", "")) == "phantom_surge":
			add_line.call("💨 Velocidad: +" + _fmt_num(amount_val) + "%", Color(1.0, 0.9, 0.35))
		else:
			add_line.call("💥 Potencia/Daño: " + _fmt_num(amount_val) + " pts", Color(1.0, 0.45, 0.45))

	if cfg.has("heal_amount") and float(cfg.heal_amount) > 0:
		add_line.call("💚 Sanación Onda: " + _fmt_num(cfg.heal_amount) + " pts", Color(0.35, 1.0, 0.55))
	if cfg.has("executeBonusPct") and float(cfg.executeBonusPct) > 0:
		add_line.call("🗡️ Bonus Ejecución: hasta +" + _fmt_num(cfg.executeBonusPct) + "%", Color(1.0, 0.35, 0.45))
	if cfg.has("silenceMs") and float(cfg.silenceMs) > 0:
		add_line.call("🔇 Silencio: " + _fmt_time_ms(cfg.silenceMs), Color(0.55, 0.75, 1.0))
	if cfg.has("dmgReductionPct") and float(cfg.dmgReductionPct) > 0:
		add_line.call("🛡️ Reducción Daño: -" + _fmt_num(cfg.dmgReductionPct) + "%", Color(0.45, 0.85, 1.0))
	if cfg.has("cdResetPct") and float(cfg.cdResetPct) > 0:
		var pct_val := float(cfg.cdResetPct)
		if pct_val >= 100.0:
			add_line.call("⏳ Reinicia CD Habilidades: 100% (exc. Definitiva)", Color(0.35, 0.95, 1.0))
		else:
			add_line.call("⏳ Reset CD Habilidades: -" + _fmt_num(pct_val) + "%", Color(0.35, 0.95, 1.0))
	if cfg.has("slow_amount") and float(cfg.slow_amount) > 0:
		add_line.call("❄️ Ralentización: -" + _fmt_num(float(cfg.slow_amount) * 100.0) + "%", Color(0.55, 0.88, 1.0))
	if cfg.has("taunt_duration") and float(cfg.taunt_duration) > 0:
		add_line.call("😡 Provocación: " + _fmt_time_ms(cfg.taunt_duration), Color(1.0, 0.55, 0.35))
	if cfg.has("revive_hp_pct") and float(cfg.revive_hp_pct) > 0:
		add_line.call("🕊️ Revive: %s%% HP / %s%% Esc." % [_fmt_num(cfg.revive_hp_pct), _fmt_num(cfg.get("revive_shield_pct", 0))], Color(0.4, 1.0, 0.65))
	if cfg.has("range") and float(cfg.range) > 0:
		add_line.call("🎯 Alcance: " + _fmt_num(cfg.range), Color(0.35, 0.9, 1.0))
	if cfg.has("rampUpMs") or cfg.has("rampDownMs"):
		var max_spd = float(cfg.get("speed", 0))
		var start_spd = float(cfg.get("startSpeed", 0))
		var up_ms = float(cfg.get("rampUpMs", 0))
		var hold_ms = float(cfg.get("holdMaxMs", 0))
		var down_ms = float(cfg.get("rampDownMs", 0))
		var total_ms = up_ms + hold_ms + down_ms
		if total_ms <= 0.0 and cfg.has("duration"):
			total_ms = float(cfg.duration)
			if total_ms < 100.0: total_ms *= 1000.0
		if start_spd > 0:
			add_line.call("🛫 Vel. Inicial: +" + _fmt_num(start_spd) + " px/s", Color(1.0, 0.9, 0.35))
		add_line.call("🚀 Vel. Extra Máx.: +" + _fmt_num(max_spd) + " px/s", Color(1.0, 0.9, 0.35))
		if up_ms > 0:
			add_line.call("📈 Subida Progresiva: " + _fmt_time_ms(up_ms), Color(0.7, 0.95, 1.0))
		if hold_ms > 0:
			add_line.call("⏸️ Tiempo en Máx.: " + _fmt_time_ms(hold_ms), Color(0.85, 0.85, 1.0))
		if down_ms > 0:
			add_line.call("📉 Descenso Progresivo: " + _fmt_time_ms(down_ms), Color(1.0, 0.78, 0.45))
		if total_ms > 0:
			add_line.call("⏳ Duración Total: " + _fmt_time_ms(total_ms), Color(0.85, 0.85, 1.0))
	else:
		if cfg.has("duration") and float(cfg.duration) > 0:
			var dur_ms = float(cfg.duration)
			if dur_ms < 100.0: dur_ms *= 1000.0
			add_line.call("⏳ Duración: " + _fmt_time_ms(dur_ms), Color(0.85, 0.85, 1.0))
		if cfg.has("speed") and float(cfg.speed) > 0:
			add_line.call("⚡ Velocidad Constante: +" + _fmt_num(cfg.speed) + " px/s", Color(1.0, 0.9, 0.35))

	var base_cd_ms = float(cfg.get("cd", 10000.0))
	if base_cd_ms < 100.0: base_cd_ms *= 1000.0
	var ts = get_tree().get_first_node_in_group("talent_system")
	var red_pct = 0.0
	if is_instance_valid(ts) and ts.has_method("get_bonuses"):
		var b = ts.get_bonuses()
		red_pct = abs(float(b.get("cooldown_reduction", 0.0)))
	var skill_id_str = str(cfg.get("id", ""))
	if is_instance_valid(ts) and skill_id_str != "" and ts.has_method("get_dynamic_bonuses"):
		var dyn = ts.get_dynamic_bonuses()
		var scd = dyn.get("skill:" + skill_id_str + ":cd", null)
		if scd: red_pct += abs(float(scd.get("val", 0.0)))
	if red_pct > 0.001:
		var total_cd = maxf(100.0, base_cd_ms * maxf(0.1, 1.0 - red_pct))
		add_line.call("⏱️ Recarga: %s (-%s%%) = %s" % [_fmt_time_ms(base_cd_ms), _fmt_num(red_pct * 100.0), _fmt_time_ms(total_cd)], Color(0.4, 1.0, 0.5))
	else:
		add_line.call("⏱️ Recarga: " + _fmt_time_ms(base_cd_ms), Color(0.4, 1.0, 0.5))

	if cfg.has("castTimeMs") and int(cfg.castTimeMs) > 0:
		add_line.call("⏳ Canalizado: " + _fmt_time_ms(cfg.castTimeMs), Color(0.85, 0.85, 1.0))

	if is_ult:
		var passive_cfg = cfg.get("passive", {})
		var ps = passive_cfg.get("stats", {}) if typeof(passive_cfg) == TYPE_DICTIONARY else {}
		var pas_parts: Array = []
		if typeof(ps) == TYPE_DICTIONARY:
			if float(ps.get("dmgPct", 0)) != 0: pas_parts.append("+%s%% Daño" % _fmt_num(ps.get("dmgPct")))
			if float(ps.get("fireRatePct", 0)) != 0: pas_parts.append("+%s%% Cadencia" % _fmt_num(ps.get("fireRatePct")))
			if float(ps.get("executeDmgPct", 0)) != 0: pas_parts.append("+%s%% Ejecución (<40%% HP)" % _fmt_num(ps.get("executeDmgPct")))
			if float(ps.get("shieldPct", 0)) != 0: pas_parts.append("+%s%% Escudo" % _fmt_num(ps.get("shieldPct")))
			if float(ps.get("hpPct", 0)) != 0: pas_parts.append("+%s%% Vida" % _fmt_num(ps.get("hpPct")))
			if float(ps.get("ccReductionPct", 0)) != 0: pas_parts.append("-%s%% Duración CC" % _fmt_num(ps.get("ccReductionPct")))
			if float(ps.get("healPct", 0)) != 0: pas_parts.append("+%s%% Curación" % _fmt_num(ps.get("healPct")))
			if float(ps.get("healSpeedBuffPct", 0)) != 0: pas_parts.append("+%s%% Vel. al curar" % _fmt_num(ps.get("healSpeedBuffPct")))
			if float(ps.get("speedPct", 0)) != 0: pas_parts.append("+%s%% Velocidad" % _fmt_num(ps.get("speedPct")))
			if float(ps.get("cooldownReduction", 0)) != 0: pas_parts.append("-%s%% Recarga" % _fmt_num(ps.get("cooldownReduction")))
			if float(ps.get("castTimeReductionPct", 0)) != 0: pas_parts.append("-%s%% Casteo" % _fmt_num(ps.get("castTimeReductionPct")))
		var pas_summary = ", ".join(pas_parts)
		if passive_on:
			add_line.call("★ Pasiva ACTIVA" + (": " + pas_summary if pas_summary != "" else ""), Color(0.35, 1.0, 0.5))
		else:
			add_line.call("⚠ Pasiva INACTIVA" + (" (" + pas_summary + ")" if pas_summary != "" else " (híbrido)"), Color(1.0, 0.78, 0.3))

func _update_ultimate_popup_content(p_node) -> bool:
	var ult_key = str(p_node.get("equipped_ultimate")) if p_node.get("equipped_ultimate") != null else ""
	if ult_key == "":
		return false
	var cfg = _find_skill_cfg_for_popup(ult_key)
	if cfg.is_empty():
		return false
	var pub_name = str(cfg.get("name", ult_key))
	var accent = _branch_color_for_popup(str(cfg.get("type", "Ataque")))
	var passive_on = bool(p_node.get("ultimate_passive_active")) if p_node.get("ultimate_passive_active") != null else false
	_populate_skill_popup(pub_name, accent, cfg, true, passive_on)
	return true

func _update_sphere_skill_popup_content(sphere_idx: int, p_node) -> bool:
	var sm = p_node.get_node_or_null("SpheresManager")
	if not is_instance_valid(sm) or sphere_idx < 0 or sphere_idx >= sm.spheres_data.size():
		return false
	var eq = sm.spheres_data[sphere_idx].get("equipped")
	if eq == null:
		return false
	var sk_name = ""
	if typeof(eq) == TYPE_DICTIONARY:
		sk_name = str(eq.get("skill_name", eq.get("name", "")))
	elif "skill_name" in eq:
		sk_name = str(eq.skill_name)
	if sk_name == "":
		return false
	var cfg = _find_skill_cfg_for_popup(sk_name)
	var pub_name = str(cfg.get("name", sk_name)) if not cfg.is_empty() else sk_name
	var s_type = str(cfg.get("type", eq.get("type", "") if typeof(eq) == TYPE_DICTIONARY else ""))
	var accent = _branch_color_for_popup(s_type)
	if cfg.is_empty():
		var desc_fallback = str(eq.description) if "description" in eq else ""
		cfg = {"desc": desc_fallback, "type": s_type}
	_populate_skill_popup(pub_name, accent, cfg, false, false)
	return true

func _get_cooldown_fill_shader() -> Shader:
	if _cooldown_fill_shader == null:
		_cooldown_fill_shader = Shader.new()
		_cooldown_fill_shader.code = "shader_type canvas_item;
render_mode blend_mix;
uniform float progress : hint_range(0.0, 1.0) = 1.0;
void fragment() {
	vec4 color = COLOR;
	float gray = dot(color.rgb, vec3(0.299, 0.587, 0.114));
	
	vec2 uv = UV - vec2(0.5);
	float angle = atan(uv.y, uv.x);
	float target_angle = fract((angle + PI / 2.0) / (2.0 * PI));
	
	if (target_angle < progress) {
		COLOR = color;
	} else {
		COLOR = vec4(vec3(gray), color.a);
	}
}"
	return _cooldown_fill_shader

var _cooldown_dark_shader: Shader = null

func _get_cooldown_dark_shader() -> Shader:
	if _cooldown_dark_shader == null:
		_cooldown_dark_shader = Shader.new()
		_cooldown_dark_shader.code = "shader_type canvas_item;
render_mode blend_mix;
uniform float progress : hint_range(0.0, 1.0) = 1.0;
void fragment() {
	vec2 uv = UV - vec2(0.5);
	float angle = atan(uv.y, uv.x);
	float target_angle = fract((angle + PI / 2.0) / (2.0 * PI));
	if (target_angle >= 1.0 - progress) {
		COLOR = vec4(0.0, 0.0, 0.0, 0.55);
	} else {
		COLOR = vec4(0.0);
	}
}"
	return _cooldown_dark_shader

func _update_ultimate_slot_ui(ref, slot):
	if not slot: return
	var l_fill = slot.get_node_or_null("Fill")
	if l_fill: l_fill.visible = false
	var l_cd = slot.get_node_or_null("CD")
	var l_am = _ammo_nodes.get(2)
	if is_instance_valid(l_am): l_am.visible = false

	var ult_key: String = str(ref.get("equipped_ultimate")) if ref.get("equipped_ultimate") != null else ""
	var passive_on: bool = bool(ref.get("ultimate_passive_active")) if ref.get("ultimate_passive_active") != null else false
	var skills_data = NetworkManager.server_config.get("skillsData", {}) if NetworkManager and NetworkManager.server_config else {}
	var ult_cfg = skills_data.get(ult_key, {}) if ult_key != "" else {}

	# Icono de la Definitiva si tiene uno configurado
	var icon_rect = slot.get_node_or_null("AmmoIconRect") as TextureRect
	var has_icon = false
	if ult_key != "":
		var icon_path = str(ult_cfg.get("icon", "")) if typeof(ult_cfg) == TYPE_DICTIONARY else ""
		if icon_path == "" or not ResourceLoader.exists(icon_path):
			icon_path = _skill_icon_paths.get(ult_key.to_upper().strip_edges(), "")
		if icon_path != "" and ResourceLoader.exists(icon_path):
			if not is_instance_valid(icon_rect):
				icon_rect = TextureRect.new()
				icon_rect.name = "AmmoIconRect"
				icon_rect.layout_mode = 1
				icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
				slot.add_child(icon_rect)
			icon_rect.layout_mode = 1
			icon_rect.anchor_left = 0.0
			icon_rect.anchor_top = 0.0
			icon_rect.anchor_right = 1.0
			icon_rect.anchor_bottom = 1.0
			icon_rect.offset_left = 6
			icon_rect.offset_top = 6
			icon_rect.offset_right = -6
			icon_rect.offset_bottom = -6
			var fill_node_u = slot.get_node_or_null("Fill")
			var target_u_idx = fill_node_u.get_index() + 1 if is_instance_valid(fill_node_u) else 0
			if icon_rect.get_index() != target_u_idx:
				slot.move_child(icon_rect, target_u_idx)
			var ult_tex: Texture2D = _skill_icon_cache.get(icon_path, null)
			if ult_tex == null:
				ult_tex = load(icon_path)
				if ult_tex:
					_skill_icon_cache[icon_path] = ult_tex
			icon_rect.texture = ult_tex
			icon_rect.visible = (ult_tex != null)
			has_icon = (ult_tex != null)
	if not has_icon and is_instance_valid(icon_rect):
		icon_rect.texture = null
		icon_rect.visible = false

	# Cooldown real de la Definitiva
	var cds = ref.get("cooldowns")
	if cds == null: cds = {}
	var rv = float(cds.get("ultimate", 0.0))
	var max_cd = float(ult_cfg.get("cd", 35000.0)) / 1000.0 if typeof(ult_cfg) == TYPE_DICTIONARY else 35.0
	if max_cd <= 0.05: max_cd = 35.0

	var overlay = slot.get_node_or_null("CooldownOverlay") as ColorRect
	if rv > 0.05:
		var progress = clamp(rv / max_cd, 0.0, 1.0)
		if not is_instance_valid(overlay):
			overlay = ColorRect.new()
			overlay.name = "CooldownOverlay"
			overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
			slot.add_child(overlay)
		slot.move_child(overlay, _cooldown_overlay_index(slot))
		var mat = overlay.material as ShaderMaterial
		if not mat or mat.shader != _get_cooldown_dark_shader():
			mat = ShaderMaterial.new()
			mat.shader = _get_cooldown_dark_shader()
			overlay.material = mat
		mat.set_shader_parameter("progress", progress)
		overlay.visible = true
	elif is_instance_valid(overlay):
		overlay.visible = false

	if l_cd:
		l_cd.visible = rv > 0.05
		l_cd.text = str(snapped(rv, 0.1))
		l_cd.add_theme_color_override("font_outline_color", Color.BLACK)
		l_cd.add_theme_constant_override("outline_size", 4)
		l_cd.add_theme_font_size_override("font_size", 12)

	# Tinte dorado si la pasiva está activa, normal si es híbrido o vacío
	if ult_key != "" and passive_on:
		slot.modulate = Color(1.0, 0.92, 0.55, 1.0)
	else:
		slot.modulate = Color(1, 1, 1, 1)

	slot.tooltip_text = ""
	var btn_s = slot.get_node_or_null("TouchButton")
	if is_instance_valid(btn_s):
		btn_s.tooltip_text = ""
	var ult_type_str: String = str(ult_cfg.get("type", "Ataque")).to_lower() if typeof(ult_cfg) == TYPE_DICTIONARY else "ataque"
	var branch_col: Color = Color.WHITE
	if "ataque" in ult_type_str: branch_col = Color(1.0, 0.35, 0.35)
	elif "defensa" in ult_type_str: branch_col = Color(0.35, 0.78, 1.0)
	elif "curacion" in ult_type_str or "curación" in ult_type_str: branch_col = Color(0.4, 1.0, 0.5)
	elif "utilidad" in ult_type_str or "movimiento" in ult_type_str: branch_col = Color(1.0, 0.9, 0.35)

	for child in slot.find_children("*", "Label", true, false):
		if not child.name in ["BindingLabel", "CD", "ammo-q", "ammo-w", "ammo-e", "Key", "UltEmojiLabel"]:
			child.visible = false

	var emoji_lbl = slot.get_node_or_null("UltEmojiLabel") as Label
	if not has_icon:
		if not is_instance_valid(emoji_lbl):
			emoji_lbl = Label.new()
			emoji_lbl.name = "UltEmojiLabel"
			emoji_lbl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			emoji_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			emoji_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			emoji_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			slot.add_child(emoji_lbl)
			var fill_node_e = slot.get_node_or_null("Fill")
			if is_instance_valid(fill_node_e):
				slot.move_child(emoji_lbl, fill_node_e.get_index() + 1)
			slot.move_child(emoji_lbl, _cooldown_overlay_index(slot))
		emoji_lbl.visible = true
		if ult_key == "":
			emoji_lbl.text = "ULT"
			emoji_lbl.add_theme_font_size_override("font_size", 16)
			emoji_lbl.modulate = Color(1, 1, 1, 0.55)
		else:
			var emoji_ic = str(ult_cfg.get("emojiIcon", "")) if typeof(ult_cfg) == TYPE_DICTIONARY else ""
			if emoji_ic != "":
				emoji_lbl.text = emoji_ic
				emoji_lbl.add_theme_font_size_override("font_size", 44)
				emoji_lbl.modulate = branch_col
			else:
				var pub_name = str(ult_cfg.get("name", ult_key)) if typeof(ult_cfg) == TYPE_DICTIONARY else ult_key
				emoji_lbl.text = pub_name.substr(0, 6).to_upper()
				emoji_lbl.add_theme_font_size_override("font_size", 15)
				emoji_lbl.modulate = branch_col
	elif is_instance_valid(emoji_lbl):
		emoji_lbl.visible = false

func _update_basic_attack_ui(ref, slot):
	if not is_instance_valid(slot) or not is_instance_valid(ref):
		return
	var style_cfg: Dictionary = ref.get_basic_style_cfg() if ref.has_method("get_basic_style_cfg") else {}
	var passive_cfg: Dictionary = ref.get_basic_passive_cfg() if ref.has_method("get_basic_passive_cfg") else {}
	var l_fill = slot.get_node_or_null("Fill")
	if l_fill: l_fill.visible = false
	slot.material = null
	slot.tooltip_text = ""
	var btn_s = slot.get_node_or_null("TouchButton")
	if is_instance_valid(btn_s): btn_s.tooltip_text = ""

	var is_locked_cc: bool = bool(ref.get("is_stunned")) or (bool(ref.get("is_polymorphed")) and not bool(ref.get("poly_can_use_skills")))
	if is_locked_cc:
		slot.modulate = Color(0.5, 0.25, 0.7, 0.85)
	elif _is_interference_ui_active:
		slot.modulate = Color(1.0, 0.3, 0.3, 0.8)
	else:
		slot.modulate = Color(1, 1, 1, 1)

	var c_len: int = maxi(1, int(ref.get("basic_combo_length")) if ref.get("basic_combo_length") != null else 3)
	var c_req_hits: int = clampi(int(ref.get("basic_required_hits")) if ref.get("basic_required_hits") != null else maxi(1, c_len - 1), 1, maxi(1, c_len - 1))
	var c_step: int = int(ref.get("basic_combo_step")) if ref.get("basic_combo_step") != null else 0
	var c_fin_ready: bool = bool(ref.get("basic_finisher_ready")) if ref.get("basic_finisher_ready") != null else false
	var c_expires_ms: int = int(ref.get("basic_combo_expires_at_ms")) if ref.get("basic_combo_expires_at_ms") != null else 0
	var now_ticks: int = Time.get_ticks_msec()
	var stacks_alive: bool = (c_step > 0 or c_fin_ready) and (c_expires_ms <= 0 or now_ticks < c_expires_ms)
	if not stacks_alive:
		c_step = 0
		c_fin_ready = false
	var finisher_ready: bool = (c_len == 1) or (stacks_alive and c_fin_ready)
	var fin_col_str: String = str(style_cfg.get("finisherColor", "#ffd166"))
	var fin_col: Color = Color(fin_col_str) if Color.html_is_valid(fin_col_str) else Color(1.0, 0.85, 0.25)

	# Icono del estilo equipado (cambia a finisherIconPath cuando el Ataque Mejorado está listo)
	var icon_path: String = str(style_cfg.get("iconPath", ""))
	var fin_icon_path: String = str(style_cfg.get("finisherIconPath", ""))
	if finisher_ready and fin_icon_path != "" and ResourceLoader.exists(fin_icon_path):
		icon_path = fin_icon_path
	var icon_tex: Texture2D = null
	if icon_path != "" and ResourceLoader.exists(icon_path):
		icon_tex = load(icon_path) as Texture2D

	var icon_rect := slot.get_node_or_null("AmmoIconRect") as TextureRect
	var emoji_lbl := slot.get_node_or_null("BasicEmojiLabel") as Label
	if icon_tex != null:
		if not is_instance_valid(icon_rect):
			icon_rect = TextureRect.new()
			icon_rect.name = "AmmoIconRect"
			icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
			icon_rect.anchor_left = 0.0; icon_rect.anchor_top = 0.0
			icon_rect.anchor_right = 1.0; icon_rect.anchor_bottom = 1.0
			icon_rect.offset_left = 6; icon_rect.offset_top = 6
			icon_rect.offset_right = -6; icon_rect.offset_bottom = -6
			slot.add_child(icon_rect)
			var fill_node_b = slot.get_node_or_null("Fill")
			if is_instance_valid(fill_node_b):
				slot.move_child(icon_rect, fill_node_b.get_index() + 1)
		icon_rect.texture = icon_tex
		icon_rect.visible = true
		icon_rect.modulate = fin_col.lerp(Color.WHITE, 0.35) if finisher_ready else Color.WHITE
		if is_instance_valid(emoji_lbl): emoji_lbl.visible = false
	else:
		if is_instance_valid(icon_rect): icon_rect.visible = false
		if not is_instance_valid(emoji_lbl):
			emoji_lbl = Label.new()
			emoji_lbl.name = "BasicEmojiLabel"
			emoji_lbl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			emoji_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			emoji_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			emoji_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			slot.add_child(emoji_lbl)
			var fill_node_e = slot.get_node_or_null("Fill")
			if is_instance_valid(fill_node_e):
				slot.move_child(emoji_lbl, fill_node_e.get_index() + 1)
		emoji_lbl.text = str(style_cfg.get("icon", "⚔️"))
		emoji_lbl.modulate = fin_col if finisher_ready else Color.WHITE
		emoji_lbl.add_theme_font_size_override("font_size", 26 if finisher_ready else 24)
		emoji_lbl.visible = true

	for ch in slot.get_children():
		if ch is Label and not (ch.name in ["BindingLabel", "CD", "BasicEmojiLabel", "BasicPassiveBadge", "BasicFinisherStar"]):
			ch.visible = false

	# Cooldown overlay oscuro + numeritos de CD idénticos a habilidades y municiones
	var rv: float = float(ref.get("basic_attack_cd")) if ref.get("basic_attack_cd") != null else 0.0
	var max_cd: float = maxf(0.1, float(ref.get("basic_attack_max_cd")) if ref.get("basic_attack_max_cd") != null else 0.5)
	var overlay := slot.get_node_or_null("CooldownOverlay") as ColorRect
	if rv > 0.05:
		var progress: float = clampf(rv / max_cd, 0.0, 1.0)
		if not is_instance_valid(overlay):
			overlay = ColorRect.new()
			overlay.name = "CooldownOverlay"
			overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
			slot.add_child(overlay)
		slot.move_child(overlay, _cooldown_overlay_index(slot))
		var mat := overlay.material as ShaderMaterial
		if not mat or mat.shader != _get_cooldown_dark_shader():
			mat = ShaderMaterial.new()
			mat.shader = _get_cooldown_dark_shader()
			overlay.material = mat
		mat.set_shader_parameter("progress", progress)
		overlay.visible = true
	elif is_instance_valid(overlay):
		overlay.visible = false

	var l_cd := slot.get_node_or_null("CD") as Label
	if not is_instance_valid(l_cd):
		l_cd = Label.new()
		l_cd.name = "CD"
		l_cd.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		l_cd.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l_cd.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l_cd.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.add_child(l_cd)
	l_cd.visible = rv > 0.05
	l_cd.text = str(snapped(rv, 0.1))
	l_cd.modulate = Color.WHITE
	l_cd.add_theme_color_override("font_color", Color.WHITE)
	l_cd.add_theme_color_override("font_outline_color", Color.BLACK)
	l_cd.add_theme_constant_override("outline_size", 4)
	l_cd.add_theme_font_size_override("font_size", 12)
	# Asegurar que CD siempre quede por encima del CooldownOverlay y del icono
	if is_instance_valid(overlay):
		var target_cd_idx: int = clampi(overlay.get_index() + 1, 0, slot.get_child_count() - 1)
		if l_cd.get_index() < target_cd_idx:
			slot.move_child(l_cd, target_cd_idx)
	else:
		slot.move_child(l_cd, slot.get_child_count() - 1)

	# Barra finita de duración restante de los stacks del combo (comboResetMs)
	var timer_bg := slot.get_node_or_null("BasicComboTimerBg") as ColorRect
	var timer_fill: ColorRect = null
	if not is_instance_valid(timer_bg):
		timer_bg = ColorRect.new()
		timer_bg.name = "BasicComboTimerBg"
		timer_bg.color = Color(0.05, 0.08, 0.14, 0.85)
		timer_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		timer_bg.anchor_left = 0.0; timer_bg.anchor_right = 1.0
		timer_bg.anchor_top = 1.0; timer_bg.anchor_bottom = 1.0
		timer_bg.offset_left = 8; timer_bg.offset_right = -8
		timer_bg.offset_top = -14; timer_bg.offset_bottom = -11
		slot.add_child(timer_bg)
		timer_fill = ColorRect.new()
		timer_fill.name = "BasicComboTimerFill"
		timer_fill.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		timer_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		timer_bg.add_child(timer_fill)
	else:
		timer_fill = timer_bg.get_node_or_null("BasicComboTimerFill") as ColorRect

	var reset_total_ms: float = maxf(250.0, float(style_cfg.get("comboResetMs", 2500.0)))
	if stacks_alive and c_expires_ms > now_ticks:
		var rem_ratio: float = clampf(float(c_expires_ms - now_ticks) / reset_total_ms, 0.0, 1.0)
		timer_bg.visible = true
		if is_instance_valid(timer_fill):
			timer_fill.anchor_right = rem_ratio
			timer_fill.color = fin_col if finisher_ready else Color(0.3, 0.9, 1.0, 0.95)
		slot.move_child(timer_bg, slot.get_child_count() - 1)
	else:
		timer_bg.visible = false

	# Indicadores de cargas acumuladas hacia el Remate (c_req_hits puntitos según config del estilo)
	var prep_count: int = maxi(0, c_req_hits) if c_len > 1 else 0
	var pips_box := slot.get_node_or_null("BasicComboPips") as HBoxContainer
	if not is_instance_valid(pips_box):
		pips_box = HBoxContainer.new()
		pips_box.name = "BasicComboPips"
		pips_box.alignment = BoxContainer.ALIGNMENT_CENTER
		pips_box.add_theme_constant_override("separation", 4)
		pips_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pips_box.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
		pips_box.offset_left = 6; pips_box.offset_right = -6
		pips_box.offset_top = -9; pips_box.offset_bottom = -3
		slot.add_child(pips_box)
	if c_step > 0 and prep_count > 0:
		pips_box.visible = true
		while pips_box.get_child_count() < prep_count:
			var pip := ColorRect.new()
			pip.custom_minimum_size = Vector2(11, 4)
			pip.mouse_filter = Control.MOUSE_FILTER_IGNORE
			pips_box.add_child(pip)
		var accent_str: String = str(style_cfg.get("color", "#00e5ff"))
		var accent_c: Color = Color(accent_str) if Color.html_is_valid(accent_str) else Color.CYAN
		for i in range(pips_box.get_child_count()):
			var p_rect := pips_box.get_child(i) as ColorRect
			p_rect.visible = i < prep_count
			if i < c_step:
				p_rect.color = fin_col if finisher_ready else accent_c
			else:
				p_rect.color = Color(0.25, 0.3, 0.38, 0.65)
		slot.move_child(pips_box, slot.get_child_count() - 1)
	else:
		pips_box.visible = false

	# Eliminar estrella residual si existiera (el slot se ilumina amarillo al estar listo el remate)
	var old_star: Node = slot.get_node_or_null("BasicFinisherStar") as Node
	if is_instance_valid(old_star):
		old_star.queue_free()

	# Mini badge de pasiva equipada (esquina inferior derecha)
	var pas_lbl := slot.get_node_or_null("BasicPassiveBadge") as Label
	if not is_instance_valid(pas_lbl):
		pas_lbl = Label.new()
		pas_lbl.name = "BasicPassiveBadge"
		pas_lbl.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
		pas_lbl.offset_left = -22; pas_lbl.offset_right = -2
		pas_lbl.offset_top = -24; pas_lbl.offset_bottom = -6
		pas_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		pas_lbl.add_theme_font_size_override("font_size", 12)
		pas_lbl.add_theme_color_override("font_outline_color", Color.BLACK)
		pas_lbl.add_theme_constant_override("outline_size", 3)
		pas_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.add_child(pas_lbl)
	if not passive_cfg.is_empty():
		pas_lbl.text = str(passive_cfg.get("icon", "✦"))
		pas_lbl.visible = true
		var flash_until: int = int(ref.get("basic_passive_trigger_until_ms")) if ref.get("basic_passive_trigger_until_ms") != null else 0
		pas_lbl.scale = Vector2(1.25, 1.25) if Time.get_ticks_msec() < flash_until else Vector2.ONE
		slot.move_child(pas_lbl, slot.get_child_count() - 1)
	else:
		pas_lbl.visible = false

func _update_basic_attack_popup_content(ref) -> bool:
	_ensure_ammo_popup()
	if not is_instance_valid(_ammo_popup_content):
		return false
	for child in _ammo_popup_content.get_children():
		_ammo_popup_content.remove_child(child)
		child.queue_free()

	var style_cfg: Dictionary = ref.get_basic_style_cfg() if ref.has_method("get_basic_style_cfg") else {}
	var passive_cfg: Dictionary = ref.get_basic_passive_cfg() if ref.has_method("get_basic_passive_cfg") else {}
	if style_cfg.is_empty():
		return false

	var col_str: String = str(style_cfg.get("color", "#00e5ff"))
	var accent_c: Color = Color(col_str) if Color.html_is_valid(col_str) else Color.CYAN
	var sb := _ammo_popup.get_theme_stylebox("panel") as StyleBoxFlat
	if sb:
		sb.border_color = accent_c

	var add_lbl := func(txt: String, col: Color, fsize: int = 10):
		var l := Label.new()
		l.text = txt
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(230, 0)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.add_theme_font_size_override("font_size", fsize)
		l.add_theme_color_override("font_color", col)
		l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
		l.add_theme_constant_override("outline_size", 2)
		_ammo_popup_content.add_child(l)

	add_lbl.call("⚔️ " + str(style_cfg.get("name", "ATAQUE BÁSICO")).to_upper(), accent_c, 12)
	if str(style_cfg.get("desc", "")) != "":
		add_lbl.call(str(style_cfg.get("desc", "")), Color(0.82, 0.88, 0.96), 10)

	var ship_dmg: float = float(ref.get("base_laser_damage")) if ref.get("base_laser_damage") != null else 100.0
	var dmg_pct: float = float(style_cfg.get("damagePct", 100.0))
	var fin_dmg_pct: float = float(style_cfg.get("finisherDamagePct", round(dmg_pct * float(style_cfg.get("finisherMult", 1.4)))))
	var est_dmg: float = round(ship_dmg * (dmg_pct / 100.0))
	var est_fin: float = round(ship_dmg * (fin_dmg_pct / 100.0))
	add_lbl.call("💥 Daño: %s (%s%%) · Remate: %s (%s%%)" % [_fmt_num(est_dmg), _fmt_num(dmg_pct), _fmt_num(est_fin), _fmt_num(fin_dmg_pct)], Color(1.0, 0.5, 0.5))
	var raw_cast_ms: float = float(style_cfg.get("castTimeMs", 0.0))
	var cd_txt: String = _fmt_time_ms(style_cfg.get("cooldownMs", 480))
	var fin_cd_txt: String = _fmt_time_ms(style_cfg.get("finisherCooldownMs", style_cfg.get("cooldownMs", 480)))
	if raw_cast_ms > 0.0:
		add_lbl.call("🎯 Alcance: %s px · ⏱️ CD: %s / %s · ⏳ Casteo: %s" % [_fmt_num(style_cfg.get("range", 220)), cd_txt, fin_cd_txt, _fmt_time_ms(raw_cast_ms)], Color(0.45, 0.92, 1.0))
	else:
		add_lbl.call("🎯 Alcance: %s px · ⏱️ CD: %s / %s" % [_fmt_num(style_cfg.get("range", 220)), cd_txt, fin_cd_txt], Color(0.45, 0.92, 1.0))

	if not passive_cfg.is_empty():
		var p_col_str: String = str(passive_cfg.get("color", "#ffd166"))
		var p_col: Color = Color(p_col_str) if Color.html_is_valid(p_col_str) else Color("#ffd166")
		add_lbl.call("— Pasiva: %s %s —" % [str(passive_cfg.get("icon", "✦")), str(passive_cfg.get("name", ""))], p_col, 11)
		add_lbl.call(str(passive_cfg.get("desc", "")), Color(0.92, 0.95, 1.0), 10)
	else:
		add_lbl.call("Pasiva: Ninguna equipada (Configurar en F1)", Color(0.6, 0.65, 0.72), 10)

	return true

func _update_skill_ui(slot_idx: int, ref, slot):
	if not slot or not ref.get("ammo_slots"): return
	if slot_idx < 0 or slot_idx >= ref.ammo_slots.size(): return
	var type = ref.ammo_slots[slot_idx]
	var l_fill = slot.get_node_or_null("Fill")
	var l_cd = slot.get_node_or_null("CD")
	var l_am = _ammo_nodes.get(slot_idx)
	if is_instance_valid(l_am):
		l_am.visible = false
	
	var cds = ref.get("cooldowns")
	if cds == null: cds = {}
	var rv = cds.get(type, 0.0)
	
	if l_fill:
		l_fill.visible = false
		
	if not _max_cds.has(type) or rv > _max_cds[type]:
		_max_cds[type] = max(rv, 0.5)
	if rv < 0.01:
		_max_cds[type] = lerp(_max_cds[type], 0.5, 0.01)

	var max_cd = _max_cds[type]
	
	# Asegurar que el slot no tenga material propio
	slot.material = null
	
	# v410: Tinte de Silencio (Polimorfia) o Interferencia
	var is_silenced = (ref.get("is_polymorphed") == true and not ref.get("poly_can_use_skills")) or ref.get("is_silenced") == true
	if is_silenced:
		slot.modulate = Color(0.5, 0.25, 0.7, 0.85) # Violeta de silencio
	elif _is_interference_ui_active:
		slot.modulate = Color(1.0, 0.3, 0.3, 0.8) # Rojo de interferencia
	else:
		slot.modulate = Color(1, 1, 1, 1)
	
	# Icono de munición del slot (según tipo equipado en ammo_slots)
	_update_ammo_slot_icon(slot, type)
	# Limpiar tooltip nativo del motor para usar el popup flotante centrado de 2s
	slot.tooltip_text = ""
	var btn_s = slot.get_node_or_null("TouchButton")
	if is_instance_valid(btn_s):
		btn_s.tooltip_text = ""

	# Control de Overlay de Cooldown Oscuro (encima del icono)
	var overlay = slot.get_node_or_null("CooldownOverlay") as ColorRect
	if rv > 0.05 and max_cd > 0.05:
		var progress = clamp(rv / max_cd, 0.0, 1.0)
		if not is_instance_valid(overlay):
			overlay = ColorRect.new()
			overlay.name = "CooldownOverlay"
			overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
			slot.add_child(overlay)
		# Siempre por encima del icono y Fill, debajo de labels de texto
		slot.move_child(overlay, _cooldown_overlay_index(slot))

		var mat = overlay.material as ShaderMaterial
		if not mat or mat.shader != _get_cooldown_dark_shader():
			mat = ShaderMaterial.new()
			mat.shader = _get_cooldown_dark_shader()
			overlay.material = mat
		mat.set_shader_parameter("progress", progress)
		overlay.visible = true
	else:
		if is_instance_valid(overlay):
			overlay.visible = false
	
	if l_cd:
		l_cd.visible = rv > 0.05
		l_cd.text = str(snapped(rv, 0.1))
		l_cd.add_theme_color_override("font_outline_color", Color.BLACK)
		l_cd.add_theme_constant_override("outline_size", 4)
		l_cd.add_theme_font_size_override("font_size", 12)
			
	if l_am and ref.get("ammo") != null:
		var a_list = ref.get("ammo").get(type, [0])
		var _a_count = a_list[0] if a_list.size() > 0 else 0
		
		var main_label = null
		for child in slot.get_children():
			if child is Label and not child.name in ["BindingLabel", "CD", "ammo-q", "ammo-w", "ammo-e", "Key"]:
				main_label = child
				break
		if main_label:
			var type_names = {
				"laser": "LÁSER",
				"missile": "MISIL",
				"mine": "MINA",
				"melee": "MELEE",
				"heal": "CURAR",
				"siphon": "SIFÓN",
				"emp": "EMP",
				"electron": "ELECTRÓN"
			}
			# Si hay icono cargado, ocultar el label de texto (el icono ya identifica el tipo)
			var has_icon = slot.get_node_or_null("AmmoIconRect") != null and (slot.get_node_or_null("AmmoIconRect") as TextureRect).texture != null
			main_label.visible = not has_icon
			if not has_icon:
				main_label.text = type_names.get(type, type.to_upper())
		
		# Munición como ítem directo: ocultar contador numérico de balas
		l_am.visible = false

func _update_sphere_ui(id: int, ref, slot):
	if not slot: return
	var l_fill = slot.get_node_or_null("Fill")
	
	var key = "sphere_" + str(id)
	var cds = ref.get("cooldowns")
	if cds == null: cds = {}
	var rv = cds.get(key, 0.0)
	
	var sm = ref.get_node_or_null("SpheresManager")
	var skill = null
	var max_cd = 1.0
	var type_color = Color.WHITE
	var installed_sphere_color = Color.TRANSPARENT
	var has_installed_sphere = false
	
	if is_instance_valid(sm) and sm.spheres_data.size() > id:
		var slot_data = sm.spheres_data[id]
		var sp_dict = slot_data.get("sphere") if typeof(slot_data) == TYPE_DICTIONARY else null
		if sp_dict != null and typeof(sp_dict) == TYPE_DICTIONARY and not sp_dict.is_empty():
			has_installed_sphere = true
		var sp_cname = sm.installed_color_name(slot_data) if sm.has_method("installed_color_name") else ""
		match sp_cname.to_lower():
			"roja": installed_sphere_color = Color(0.95, 0.35, 0.32)
			"azul": installed_sphere_color = Color(0.32, 0.72, 0.98)
			"verde": installed_sphere_color = Color(0.35, 0.9, 0.45)
			"amarilla": installed_sphere_color = Color(0.98, 0.9, 0.35)
		if installed_sphere_color != Color.TRANSPARENT:
			has_installed_sphere = true

		skill = slot_data["equipped"]
		if skill:
			var s_name = ""
			if typeof(skill) == TYPE_DICTIONARY: s_name = skill.get("skill_name", "")
			else: s_name = str(skill.skill_name)
			
			# v320.40: Limpiar acentos para coincidir exactamente con Constants.gd
			var clean_name = s_name.to_upper().strip_edges().replace("Ó", "O").replace("É", "E").replace("Í", "I").replace("Á", "A").replace("Ú", "U").replace("Ü", "U")
			if GameConstants.SKILLS_DATA.has(clean_name):
				max_cd = float(GameConstants.SKILLS_DATA[clean_name].get("cd", 5000.0)) / 1000.0
			elif "cooldown" in skill:
				max_cd = skill.cooldown
				
			var raw_type = "ataque"
			if typeof(skill) == TYPE_DICTIONARY: raw_type = str(skill.get("type", "ataque")).to_lower()
			else: raw_type = str(skill.get("type")).to_lower() if skill.get("type") else "ataque"
			
			if "ataque" in raw_type: type_color = Color.RED
			elif "defensa" in raw_type: type_color = Color.AQUA
			elif "curación" in raw_type or "curacion" in raw_type: type_color = Color.GREEN
			elif "utilidad" in raw_type or "movimiento" in raw_type: type_color = Color.YELLOW
			else: type_color = Color.WHITE
			
	if l_fill:
		l_fill.visible = false
		
	# Asegurar que el slot no tenga material propio
	slot.material = null
	
	var progress = 1.0
	if rv > 0.05 and max_cd > 0.05:
		progress = clamp(1.0 - (rv / max_cd), 0.0, 1.0)
	
	var l_cd = slot.get_node_or_null("CD")
	if not l_cd:
		l_cd = Label.new()
		l_cd.name = "CD"
		l_cd.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l_cd.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l_cd.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		l_cd.add_theme_color_override("font_color", Color.WHITE)
		l_cd.add_theme_color_override("font_outline_color", Color.BLACK)
		l_cd.add_theme_constant_override("outline_size", 4)
		l_cd.add_theme_font_size_override("font_size", 12)
		slot.add_child(l_cd)
	
	if is_instance_valid(l_cd):
		l_cd.visible = rv > 0.05
		l_cd.text = str(snapped(rv, 0.1))
		l_cd.modulate = Color.WHITE
		l_cd.add_theme_color_override("font_outline_color", Color.BLACK)
		l_cd.add_theme_constant_override("outline_size", 4)
		l_cd.add_theme_font_size_override("font_size", 12)
	
	# v410: Tinte de Silencio (Polimorfia) o Interferencia
	var is_silenced = (ref.get("is_polymorphed") == true and not ref.get("poly_can_use_skills")) or ref.get("is_silenced") == true
	if is_silenced:
		slot.modulate = Color(0.5, 0.25, 0.7, 0.85) # Violeta de silencio
	elif _is_interference_ui_active:
		slot.modulate = Color(1.0, 0.3, 0.3, 0.8) # Rojo de interferencia
	else:
		slot.modulate = Color(1, 1, 1, slot.modulate.a) 
	
	var sb = StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0.6) if skill else Color(0, 0, 0, 0.25)
	sb.draw_center = true
	sb.border_width_left = 2; sb.border_width_right = 2; sb.border_width_top = 2; sb.border_width_bottom = 2
	if skill:
		sb.border_color = type_color
	elif has_installed_sphere and installed_sphere_color != Color.TRANSPARENT:
		sb.border_color = Color(installed_sphere_color.r, installed_sphere_color.g, installed_sphere_color.b, 0.65)
	else:
		sb.border_color = Color(0.2, 0.2, 0.2, 0.5)
	sb.set_corner_radius_all(10)
	sb.set_content_margin_all(2)
	sb.anti_aliasing = true

	# Indicador discreto de color de esfera instalada en la esquina superior derecha
	var sp_dot = slot.get_node_or_null("SphereDot") as Panel
	if has_installed_sphere and installed_sphere_color != Color.TRANSPARENT:
		if not is_instance_valid(sp_dot):
			sp_dot = Panel.new()
			sp_dot.name = "SphereDot"
			sp_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
			sp_dot.z_index = 15
			sp_dot.anchor_left = 1.0; sp_dot.anchor_right = 1.0
			sp_dot.anchor_top = 0.0; sp_dot.anchor_bottom = 0.0
			sp_dot.offset_left = -13; sp_dot.offset_right = -4
			sp_dot.offset_top = 4; sp_dot.offset_bottom = 13
			slot.add_child(sp_dot)
		sp_dot.visible = true
		if not sp_dot.has_meta("sphere_col") or sp_dot.get_meta("sphere_col") != installed_sphere_color:
			var dot_sb = StyleBoxFlat.new()
			dot_sb.bg_color = installed_sphere_color
			dot_sb.border_width_left = 1; dot_sb.border_width_right = 1
			dot_sb.border_width_top = 1; dot_sb.border_width_bottom = 1
			dot_sb.border_color = Color(0.05, 0.05, 0.08, 0.9)
			dot_sb.set_corner_radius_all(5)
			sp_dot.add_theme_stylebox_override("panel", dot_sb)
			sp_dot.set_meta("sphere_col", installed_sphere_color)
	elif is_instance_valid(sp_dot):
		sp_dot.visible = false
	
	if slot.has_method("add_theme_stylebox_override"):
		slot.add_theme_stylebox_override("normal", sb)
		slot.add_theme_stylebox_override("hover", sb)
		slot.add_theme_stylebox_override("pressed", sb)
		slot.add_theme_stylebox_override("disabled", sb)
		if slot is PanelContainer:
			slot.add_theme_stylebox_override("panel", sb)
	
	var skill_icon_tex: Texture2D = null
	var equipped_name = ""
	if skill:
		if typeof(skill) == TYPE_DICTIONARY: equipped_name = skill.get("skill_name", "")
		elif "skill_name" in skill: equipped_name = str(skill.skill_name)
		
		if equipped_name != "":
			var clean_name = equipped_name.to_upper().strip_edges().replace("Ó", "O").replace("É", "E").replace("Í", "I").replace("Á", "A").replace("Ú", "U").replace("Ü", "U")
			var lookup_name = clean_name
			
			if _skill_icon_cache.has(clean_name):
				skill_icon_tex = _skill_icon_cache[clean_name]
			else:
				var icon_path = _skill_icon_paths.get(clean_name, "")
				if icon_path == "" or not ResourceLoader.exists(icon_path):
					var server_skills = {}
					if NetworkManager and NetworkManager.server_config:
						server_skills = NetworkManager.server_config.get("skillsData", {})
					# Claves del server suelen llevar acentos (VÍNCULO VITAL, etc.)
					var lookup_accented = equipped_name.to_upper().strip_edges()
					if server_skills.has(lookup_name):
						icon_path = server_skills[lookup_name].get("icon", "")
					elif server_skills.has(lookup_accented):
						icon_path = server_skills[lookup_accented].get("icon", "")
					else:
						for sk_key in server_skills:
							if str(sk_key).to_upper().strip_edges().replace("Ó", "O").replace("É", "E").replace("Í", "I").replace("Á", "A").replace("Ú", "U").replace("Ü", "U") == clean_name:
								icon_path = server_skills[sk_key].get("icon", "")
								break
				
				if icon_path != "" and ResourceLoader.exists(icon_path):
					skill_icon_tex = load(icon_path)
				if skill_icon_tex:
					_skill_icon_cache[clean_name] = skill_icon_tex
	
	if skill_icon_tex:
		var icon_rect = slot.get_node_or_null("SkillIconRect") as TextureRect
		if not is_instance_valid(icon_rect):
			icon_rect = TextureRect.new()
			icon_rect.name = "SkillIconRect"
			icon_rect.layout_mode = 1
			icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
			icon_rect.anchor_left = 0.0
			icon_rect.anchor_top = 0.0
			icon_rect.anchor_right = 1.0
			icon_rect.anchor_bottom = 1.0
			icon_rect.offset_left = 6; icon_rect.offset_right = -6
			icon_rect.offset_top = 6; icon_rect.offset_bottom = -6

			slot.add_child(icon_rect)

			var target_idx = 0
			var fill_node = slot.get_node_or_null("Fill")
			if is_instance_valid(fill_node):
				target_idx = max(target_idx, fill_node.get_index() + 1)
			slot.move_child(icon_rect, target_idx)
		icon_rect.texture = skill_icon_tex
		
		# Aplicar Shader de CD Radial al icono de la esfera
		if progress < 1.0:
			var mat = icon_rect.material as ShaderMaterial
			if not mat or mat.shader != _get_cooldown_fill_shader():
				mat = ShaderMaterial.new()
				mat.shader = _get_cooldown_fill_shader()
				icon_rect.material = mat
			mat.set_shader_parameter("progress", progress)
		else:
			icon_rect.material = null
	elif not skill:
		var old_icon = slot.get_node_or_null("SkillIconRect")
		if is_instance_valid(old_icon):
			old_icon.queue_free()

	for child in slot.get_children():
		if child is Label:
			if child.name == "CD":
				child.modulate = Color.WHITE
				child.add_theme_color_override("font_color", Color.WHITE)
				child.add_theme_color_override("font_outline_color", Color.BLACK)
				child.add_theme_constant_override("outline_size", 4)
				child.add_theme_font_size_override("font_size", 12)
			elif child.name == "Key":
				pass
			elif child.name == "BindingLabel":
				child.modulate.a = 1.0


func _on_config_updated(_config: Dictionary = {}):
	_skill_icon_cache.clear()
	_ammo_icon_cache.clear()

func clear_icon_cache():
	_skill_icon_cache.clear()
	_ammo_icon_cache.clear()

# Obtiene (con cache) la textura del icono de munición para un tipo dado
func _get_ammo_icon(ammo_type: String) -> Texture2D:
	if ammo_type.is_empty():
		return null
	var key = ammo_type.to_lower()
	if _ammo_icon_cache.has(key):
		return _ammo_icon_cache[key]
	var path = _ammo_icon_paths.get(key, "")
	if path == "" or not ResourceLoader.exists(path):
		_ammo_icon_cache[key] = null
		return null
	var tex = load(path) as Texture2D
	_ammo_icon_cache[key] = tex
	return tex

# Crea/actualiza el TextureRect del icono dentro de un slot del HUD
func _update_ammo_slot_icon(slot, ammo_type: String):
	if not slot:
		return
	var icon = slot.get_node_or_null("AmmoIconRect") as TextureRect
	var tex = _get_ammo_icon(ammo_type)
	if tex == null:
		if is_instance_valid(icon):
			icon.visible = false
			icon.texture = null
		return
	if not is_instance_valid(icon):
		icon = TextureRect.new()
		icon.name = "AmmoIconRect"
		# Idéntico a SkillIconRect: FULL_RECT simétrico + KEEP_ASPECT_CENTERED
		icon.layout_mode = 1
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.add_child(icon)
		# Debajo de Fill y CooldownOverlay, encima del fondo del panel
		var fill_node = slot.get_node_or_null("Fill")
		var start_idx = 0
		if is_instance_valid(fill_node):
			start_idx = fill_node.get_index() + 1
		slot.move_child(icon, start_idx)
	icon.texture = tex
	icon.visible = true
	# Mismos insets que SkillIconRect (6) — el rect cuadrado llena el slot y KEEP_ASPECT centra el PNG
	icon.layout_mode = 1
	icon.anchor_left = 0.0
	icon.anchor_top = 0.0
	icon.anchor_right = 1.0
	icon.anchor_bottom = 1.0
	icon.offset_left = 6
	icon.offset_top = 6
	icon.offset_right = -6
	icon.offset_bottom = -6
	icon.size_flags_horizontal = Control.SIZE_FILL
	icon.size_flags_vertical = Control.SIZE_FILL
	# Asegurar orden: Fill < icon < CooldownOverlay
	var fill_n = slot.get_node_or_null("Fill")
	if is_instance_valid(fill_n) and icon.get_index() < fill_n.get_index():
		slot.move_child(icon, fill_n.get_index() + 1)

# Índice correcto para el overlay de cooldown (encima del icono, debajo de labels)
func _cooldown_overlay_index(slot) -> int:
	# Buscar el índice más alto entre Fill y AmmoIconRect
	var idx = 0
	var fill_n = slot.get_node_or_null("Fill")
	if is_instance_valid(fill_n):
		idx = max(idx, fill_n.get_index())
	var icon_n = slot.get_node_or_null("AmmoIconRect")
	if is_instance_valid(icon_n):
		idx = max(idx, icon_n.get_index())
	return idx + 1

func _make_clickable(node: Control, callback: Callable):
	if not node: return
	node.mouse_filter = Control.MOUSE_FILTER_STOP
	
	var btn = node.get_node_or_null("TouchButton")
	if not btn:
		btn = Button.new()
		btn.name = "TouchButton"
		btn.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		btn.modulate.a = 0 
		btn.mouse_filter = Control.MOUSE_FILTER_STOP
		node.add_child(btn)
		node.move_child(btn, 0)
		
		var aim_bg = Panel.new()
		aim_bg.name = "AimIndicatorBG"
		aim_bg.size = Vector2(160, 160)
		aim_bg.position = (node.size / 2) - Vector2(80, 80)
		aim_bg.visible = false
		aim_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		
		var style_bg = StyleBoxFlat.new()
		style_bg.bg_color = Color(0, 0.5, 1, 0.1)
		style_bg.set_border_width_all(2); style_bg.border_color = Color(0, 0.5, 1, 0.3)
		style_bg.set_corner_radius_all(80)
		aim_bg.add_theme_stylebox_override("panel", style_bg)
		node.add_child(aim_bg)
		
		var aim = Panel.new()
		aim.name = "AimIndicator"
		aim.size = Vector2(40, 40)
		aim.position = (node.size / 2) - Vector2(20, 20)
		aim.visible = false
		aim.mouse_filter = Control.MOUSE_FILTER_IGNORE
		
		var style_aim = StyleBoxFlat.new()
		style_aim.bg_color = Color(0, 0.8, 1, 0.4)
		style_aim.set_border_width_all(2); style_aim.border_color = Color(0, 0.8, 1, 0.9)
		style_aim.set_corner_radius_all(20)
		aim.add_theme_stylebox_override("panel", style_aim)
		node.add_child(aim)
	
	if btn.has_meta("_basic_hud_bound"):
		_touch_registry[node] = callback
		return
	btn.set_meta("_basic_hud_bound", true)
	if not btn.gui_input.is_connected(_on_touch_button_input.bind(node, callback)):
		btn.gui_input.connect(_on_touch_button_input.bind(node, callback))
	if not btn.mouse_entered.is_connected(_on_slot_mouse_entered.bind(node)):
		btn.mouse_entered.connect(_on_slot_mouse_entered.bind(node))
	if not btn.mouse_exited.is_connected(_on_slot_mouse_exited.bind(node)):
		btn.mouse_exited.connect(_on_slot_mouse_exited.bind(node))
	_touch_registry[node] = callback

func _on_basic_slot_gui_input(event: InputEvent):
	var p = get_tree().get_first_node_in_group("player")
	if not is_instance_valid(p):
		return
	if event == null:
		if p.has_method("trigger_skill_by_id"):
			p.trigger_skill_by_id("basic_attack")
		elif p.has_method("trigger_basic_attack"):
			p.trigger_basic_attack()
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			if p.has_method("trigger_skill_by_id"):
				p.trigger_skill_by_id("basic_attack")
		else:
			var sc = p._skill_controller
			if is_instance_valid(sc) and sc.is_aiming and sc.current_skill.get("id") == "basic_attack":
				if sc.config.get("cast_mode") == 1:
					sc.execute_skill()

func _on_sphere_slot_gui_input(event: InputEvent, id: int):
	if event == null: 
		var p = get_tree().get_first_node_in_group("player")
		if is_instance_valid(p): p.trigger_skill_by_id("sphere_" + str(id))
		return
		
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		var p = get_tree().get_first_node_in_group("player")
		if is_instance_valid(p) and p.has_method("trigger_skill_by_id"):
			if event.pressed:
				var s_id = "sphere_" + str(id)
				p.trigger_skill_by_id(s_id)
			else:
				var sc = p._skill_controller
				if is_instance_valid(sc) and sc.is_aiming:
					if sc.config.get("cast_mode") == 1:
						sc.execute_skill()

func _on_base_slot_gui_input(event: InputEvent, slot_idx: int):
	var p = get_tree().get_first_node_in_group("player")
	if not is_instance_valid(p): return
	var skill_id = ""
	if slot_idx == 2:
		skill_id = "ultimate"
	else:
		if not p.get("ammo_slots"): return
		if slot_idx < 0 or slot_idx >= p.ammo_slots.size(): return
		skill_id = p.ammo_slots[slot_idx]
	if event == null: 
		p.trigger_skill_by_id(skill_id)
		return

	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			p.trigger_skill_by_id(skill_id)
		else:
			var sc = p._skill_controller
			if is_instance_valid(sc) and sc.is_aiming:
				if sc.config.get("cast_mode") == 1:
					sc.execute_skill()

func _vp_pos_from_local(node: Control, local_pos: Vector2) -> Vector2:
	return node.get_global_transform() * local_pos

func _set_aim_indicators_visible(node: Control, visible_flag: bool, vp_pos: Vector2 = Vector2.ZERO):
	if not is_instance_valid(node): return
	var aim = node.get_node_or_null("AimIndicator")
	var aim_bg = node.get_node_or_null("AimIndicatorBG")
	if aim_bg:
		aim_bg.visible = visible_flag
		if visible_flag:
			aim_bg.global_position = vp_pos - (aim_bg.size / 2)
	if aim:
		aim.visible = visible_flag
		if visible_flag:
			aim.global_position = vp_pos - (aim.size / 2)

func _on_touch_button_input(event: InputEvent, node: Control, callback: Callable):
	var p = get_tree().get_first_node_in_group("player")
	if not is_instance_valid(p) or not p._skill_controller: return
	var sc = p._skill_controller
	var is_mobile = get_node_or_null("/root/SettingsManager") and SettingsManager.mobile_mode
	
	# PRESS — solo inicia el aim; drag/release los maneja SkillsHUD._input
	var is_press = (event is InputEventScreenTouch and event.pressed) or \
				   (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT)
	
	if is_press:
		_hover_click_suppressed = true
		_hide_ammo_popup()
		_hover_timer = 0.0
		_hover_triggered = false
		# En Android el ataque básico debe seguir el mismo flujo que municiones y
		# habilidades (press -> drag -> release). Antes se disparaba el callback y
		# se salía sin marcar _aim_drag_active, por lo que el release nunca
		# ejecutaba el ataque y el slot quedaba tildado apuntando para siempre.
		# En PC se conserva el comportamiento anterior para no alterar el mouse.
		if node == sb_slot and not is_mobile:
			callback.call()
			get_viewport().set_input_as_handled()
			return
		# Un solo aim a la vez: evita doble start por emulación touch→mouse
		# y que un segundo dedo robe el apuntado.
		if _aim_drag_active:
			get_viewport().set_input_as_handled()
			return
		
		var vp_pos = _vp_pos_from_local(node, event.position)
		_aim_drag_active = true
		_aim_touch_index = event.index if event is InputEventScreenTouch else 0
		_aim_origin_vp = vp_pos
		_aim_node = node
		node.set_meta("touch_index", _aim_touch_index)
		node.set_meta("touch_origin_global", vp_pos)
		callback.call()
		
		if is_mobile:
			var s_type = sc.current_skill.get("type", -1) if is_instance_valid(sc) else -1
			# Solo mostrar indicador de joystick/drag táctil en el botón si la habilidad es DIRECCIONAL (0) o ÁREA (2)
			if s_type == 0 or s_type == 2:
				_set_aim_indicators_visible(node, true, vp_pos)
			else:
				_set_aim_indicators_visible(node, false)
		
		get_viewport().set_input_as_handled()
		return

	# RELEASE — fallback si por algún motivo llega al botón (normalmente lo come _input)
	var is_release = (event is InputEventScreenTouch and not event.pressed) or \
					 (event is InputEventMouseButton and not event.pressed and event.button_index == MOUSE_BUTTON_LEFT)
	
	if is_release and _aim_drag_active and node == _aim_node:
		_finish_aim_drag(sc, is_mobile)
		get_viewport().set_input_as_handled()
		return

func _finish_aim_drag(sc, is_mobile: bool):
	if is_instance_valid(_aim_node):
		_set_aim_indicators_visible(_aim_node, false)
		_aim_node.remove_meta("touch_index")
		_aim_node.remove_meta("touch_origin_global")
	
	if sc.is_aiming:
		# En móvil y en modo ON_RELEASE: al soltar el dedo se dispara al instante
		if is_mobile or sc.config.get("cast_mode") == 1:
			sc.execute_skill()
	
	sc.external_aim_vector = Vector2.ZERO
	_aim_drag_active = false
	_aim_touch_index = -1
	_aim_origin_vp = Vector2.ZERO
	_aim_node = null

func _update_aim_drag_from_vp(sc, vp_pos: Vector2):
	if not is_instance_valid(_aim_node): return
	
	var s_type = sc.current_skill.get("type", -1)
	# Habilidades INSTANT o POINT_CLICK (como Reflect o Escudo Celular) no usan arrastre direccional
	if s_type != 0 and s_type != 2:
		sc.external_aim_vector = Vector2.ZERO
		return
	
	var diff_global = vp_pos - _aim_origin_vp
	
	var cam = get_viewport().get_camera_2d()
	var zoom_val = cam.zoom.x if cam else 1.0
	var world_diff = diff_global / zoom_val
	
	var raw_range = sc.current_skill.get("range")
	var max_range = 500.0
	if raw_range != null and (raw_range is int or raw_range is float or raw_range is String):
		max_range = float(raw_range)
	if max_range <= 0.0:
		max_range = 500.0
	var sensitivity = SettingsManager.mobile_aim_sensitivity if SettingsManager else 1.0
	
	# Umbral: un micro-drag en táctil (> 5px) ya debe apuntar
	if diff_global.length() > 5.0:
		var screen_dir = diff_global.normalized()
		var map_node = get_tree().get_first_node_in_group("map")
		var oriented_dir = screen_dir
		if is_instance_valid(map_node) and map_node.has_method("get_camera_oriented_direction"):
			oriented_dir = map_node.get_camera_oriented_direction(screen_dir)
		
		var px_for_max = 80.0 / maxf(sensitivity, 0.01)
		var mapped_range = clamp(world_diff.length() * max_range / px_for_max, 10.0, max_range)
		sc.external_aim_vector = oriented_dir * mapped_range
	else:
		sc.external_aim_vector = Vector2.ZERO
	
	_set_aim_indicators_visible(_aim_node, true, vp_pos)

func _input(event: InputEvent):
	if not _aim_drag_active: return
	var p = get_tree().get_first_node_in_group("player")
	if not is_instance_valid(p) or not p._skill_controller: return
	var sc = p._skill_controller
	var is_mobile = get_node_or_null("/root/SettingsManager") and SettingsManager.mobile_mode
	
	# TOUCH DRAG — sigue el dedo aunque salga del botón
	if event is InputEventScreenDrag:
		if _aim_touch_index != -1 and event.index != _aim_touch_index:
			return
		if is_mobile and sc.is_aiming:
			_update_aim_drag_from_vp(sc, event.position)
			get_viewport().set_input_as_handled()
		return
	
	# TOUCH RELEASE — solo si es el dedo del aim (evita que un segundo toque corte el cast)
	if event is InputEventScreenTouch and not event.pressed:
		if _aim_touch_index != -1 and event.index != _aim_touch_index:
			return
		_finish_aim_drag(sc, is_mobile)
		get_viewport().set_input_as_handled()
		return
	
	# Emulación mouse (F10 / testing móvil en PC) o Android que solo reporta MouseMotion
	if event is InputEventMouseMotion:
		if is_mobile and sc.is_aiming and (_aim_touch_index == 0 or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)):
			_update_aim_drag_from_vp(sc, event.position)
			get_viewport().set_input_as_handled()
		return
	
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		if _aim_touch_index != 0 and _aim_touch_index != -1: return
		_finish_aim_drag(sc, is_mobile)
		get_viewport().set_input_as_handled()
		return

func _norm_combo_key(raw: String) -> String:
	return raw.strip_edges().to_lower().replace("á", "a").replace("é", "e").replace("í", "i").replace("ó", "o").replace("ú", "u").replace("ü", "u")

func _get_equipped_sphere_skill_name(p_node, idx: int) -> String:
	var sm = p_node.get_node_or_null("SpheresManager")
	if not is_instance_valid(sm) or not ("spheres_data" in sm) or idx < 0 or idx >= sm.spheres_data.size():
		return ""
	var sd = sm.spheres_data[idx]
	if typeof(sd) != TYPE_DICTIONARY or sd.get("equipped") == null:
		return ""
	var eq = sd.get("equipped")
	if typeof(eq) == TYPE_DICTIONARY:
		return str(eq.get("skill_name", ""))
	if "skill_name" in eq:
		return str(eq.skill_name)
	return ""

func _pool_has_equipped_generator(pool: Dictionary, eq_ammos: Dictionary, eq_skills: Dictionary, p_node = null) -> bool:
	var gens = pool.get("generators", {})
	if typeof(gens) == TYPE_DICTIONARY:
		var ga = gens.get("ammos", [])
		if typeof(ga) == TYPE_ARRAY:
			for a in ga:
				var ca = _norm_combo_key(str(a))
				if ca == "*" or eq_ammos.has(ca):
					return true
		var gs = gens.get("skills", [])
		if typeof(gs) == TYPE_ARRAY:
			for s in gs:
				var cs = _norm_combo_key(str(s))
				if cs == "*" or eq_skills.has(cs):
					return true
	# También contar pasiva de Ataque Básico que genere cargas para este pool
	if is_instance_valid(p_node) and p_node.has_method("get_basic_passive_cfg"):
		var bp: Dictionary = p_node.get_basic_passive_cfg()
		if not bp.is_empty() and str(bp.get("effectType", "")) == "generate_charge_pool":
			var eparams: Variant = bp.get("effectParams", {})
			if typeof(eparams) == TYPE_DICTIONARY and str(eparams.get("poolId", "")) == str(pool.get("id", "")):
				return true
	return false

func _update_all_slot_combo_badges(p_node):
	var pools_cfg := {}
	if NetworkManager and typeof(NetworkManager.server_config) == TYPE_DICTIONARY:
		var cc = NetworkManager.server_config.get("combatCombosConfig", {})
		if typeof(cc) == TYPE_DICTIONARY:
			var cp = cc.get("chargePools", {})
			if typeof(cp) == TYPE_DICTIONARY:
				pools_cfg = cp

	var ammo0 = ""
	var ammo1 = ""
	var eq_ammos := {}
	if p_node.get("ammo_slots") is Array:
		if p_node.ammo_slots.size() > 0:
			ammo0 = str(p_node.ammo_slots[0])
			if ammo0 != "": eq_ammos[_norm_combo_key(ammo0)] = true
		if p_node.ammo_slots.size() > 1:
			ammo1 = str(p_node.ammo_slots[1])
			if ammo1 != "": eq_ammos[_norm_combo_key(ammo1)] = true

	var ult_key = str(p_node.get("equipped_ultimate")) if p_node.get("equipped_ultimate") != null else ""
	var sk0 = _get_equipped_sphere_skill_name(p_node, 0)
	var sk1 = _get_equipped_sphere_skill_name(p_node, 1)
	var sk2 = _get_equipped_sphere_skill_name(p_node, 2)
	var sk3 = _get_equipped_sphere_skill_name(p_node, 3)

	var eq_skills := {}
	for sk in [ult_key, sk0, sk1, sk2, sk3]:
		var nsk = _norm_combo_key(sk)
		if nsk != "": eq_skills[nsk] = true

	_update_slot_combo_badges(get_node_or_null("LaserSlot"), "ammo", ammo0, p_node, pools_cfg, eq_ammos, eq_skills)
	_update_slot_combo_badges(get_node_or_null("MissileSlot"), "ammo", ammo1, p_node, pools_cfg, eq_ammos, eq_skills)
	_update_slot_combo_badges(get_node_or_null("MineSlot"), "skill", ult_key, p_node, pools_cfg, eq_ammos, eq_skills)
	_update_slot_combo_badges(get_node_or_null("Sphere1Slot"), "skill", sk0, p_node, pools_cfg, eq_ammos, eq_skills)
	_update_slot_combo_badges(get_node_or_null("Sphere2Slot"), "skill", sk1, p_node, pools_cfg, eq_ammos, eq_skills)
	_update_slot_combo_badges(get_node_or_null("Sphere3Slot"), "skill", sk2, p_node, pools_cfg, eq_ammos, eq_skills)
	_update_slot_combo_badges(get_node_or_null("Sphere4Slot"), "skill", sk3, p_node, pools_cfg, eq_ammos, eq_skills)

func _update_slot_combo_badges(slot: Control, action_kind: String, action_key: String, p_node, pools_cfg: Dictionary, eq_ammos: Dictionary, eq_skills: Dictionary):
	if not is_instance_valid(slot):
		return
	var norm_key = _norm_combo_key(action_key)
	var matches := []
	if norm_key != "" and not pools_cfg.is_empty():
		var has_shield = float(p_node.get("max_shield")) > 0.0
		for pid in pools_cfg:
			var pool = pools_cfg[pid]
			if typeof(pool) != TYPE_DICTIONARY or pool.get("enabled", true) == false:
				continue
			if not _pool_has_equipped_generator(pool, eq_ammos, eq_skills, p_node):
				continue
			var dets = pool.get("detonators", [])
			if typeof(dets) != TYPE_ARRAY:
				continue
			var best_min := -1
			for d in dets:
				if typeof(d) != TYPE_DICTIONARY or d.get("enabled", true) == false:
					continue
				if str(d.get("effectType", "")) == "shield_restore" and not has_shield:
					continue
				var tt = str(d.get("triggerType", "any"))
				if tt != "any" and tt != action_kind:
					continue
				var trigs = d.get("triggers", [])
				if typeof(trigs) != TYPE_ARRAY:
					continue
				var hit := false
				for t in trigs:
					var ct = _norm_combo_key(str(t))
					if ct == "*" or ct == norm_key:
						hit = true
						break
				if hit:
					var d_min = maxi(1, int(d.get("minStacks", 1)))
					if best_min < 0 or d_min < best_min:
						best_min = d_min
			if best_min > 0:
				matches.append({
					"id": str(pid),
					"pool": pool,
					"min_stacks": best_min
				})

	var box = slot.get_node_or_null("ComboBadgesTop") as HBoxContainer
	if matches.is_empty():
		if is_instance_valid(box):
			box.visible = false
		return

	if slot.clip_contents:
		slot.clip_contents = false

	if not is_instance_valid(box):
		box = HBoxContainer.new()
		box.name = "ComboBadgesTop"
		box.alignment = BoxContainer.ALIGNMENT_CENTER
		box.add_theme_constant_override("separation", 3)
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.z_index = 25
		box.anchor_left = 0.0
		box.anchor_right = 1.0
		box.anchor_top = 0.0
		box.anchor_bottom = 0.0
		box.offset_left = -8.0
		box.offset_right = 8.0
		box.offset_top = -34.0
		box.offset_bottom = -4.0
		slot.add_child(box)

	box.visible = true

	# Ajustar cantidad exacta de mini-badges sin destruir/recrear cada frame
	while box.get_child_count() < matches.size():
		box.add_child(_create_combo_badge_node())
	for c_idx in range(box.get_child_count()):
		box.get_child(c_idx).visible = (c_idx < matches.size())

	var active_charges: Dictionary = p_node.get("active_combo_charges") if (p_node.get("active_combo_charges") is Dictionary) else {}

	for i in range(matches.size()):
		var m = matches[i]
		var pid: String = m.id
		var pool: Dictionary = m.pool
		var min_req: int = m.min_stacks
		var eff_max_st: int = maxi(min_req, int(pool.get("maxStacks", 5)))
		var emoji: String = str(pool.get("icon", "⚡"))
		var col_str: String = str(pool.get("color", "#ffe066"))
		var accent: Color = Color(col_str) if Color.html_is_valid(col_str) else Color("#ffe066")

		var ch: Dictionary = active_charges.get(pid, {})
		var stacks := int(ch.get("stacks", 0))
		var t_left := float(ch.get("time_left", 0.0))
		var t_tot := maxf(0.5, float(ch.get("total", float(pool.get("durationMs", 8000)) / 1000.0)))
		var can_det := stacks >= min_req
		var is_max := can_det and stacks >= eff_max_st and stacks > 0

		var badge: PanelContainer = box.get_child(i)
		var state_sig := "%s|%d|%d|%d|%s|%s|%s|%s" % [pid, stacks, min_req, eff_max_st, str(can_det), str(is_max), emoji, col_str]
		if str(badge.get_meta("state_sig", "")) != state_sig:
			badge.set_meta("state_sig", state_sig)
			var sb = badge.get_theme_stylebox("panel") as StyleBoxFlat
			var icon_lbl = badge.get_node_or_null("VBox/TopRow/IconLabel") as Label
			var cnt_lbl = badge.get_node_or_null("VBox/TopRow/CountLabel") as Label
			var bar_fill = badge.get_node_or_null("VBox/TimerBg/TimerFill") as ColorRect

			if icon_lbl:
				icon_lbl.text = emoji
			if cnt_lbl:
				# Mientras no alcanza el mínimo para detonar (ej: 0/2, 1/2), muestra el mínimo requerido; al activarse muestra el tope real (ej: 2/5 o ★5/5)
				var st_text := ("★%d/%d" % [stacks, eff_max_st]) if is_max else ("%d/%d" % [stacks, min_req] if not can_det else ("%d/%d" % [stacks, eff_max_st]))
				cnt_lbl.text = st_text

			if can_det:
				var border_col = Color(1.0, 0.85, 0.2, 1.0) if is_max else accent
				if sb:
					sb.bg_color = Color(accent.r * 0.28, accent.g * 0.28, accent.b * 0.28, 0.95)
					sb.border_color = border_col
					sb.border_width_left = 2; sb.border_width_top = 2
					sb.border_width_right = 2; sb.border_width_bottom = 2
				if icon_lbl:
					icon_lbl.modulate = Color.WHITE
				if cnt_lbl:
					cnt_lbl.modulate = Color(1.0, 0.88, 0.28) if is_max else Color.WHITE
				if bar_fill:
					bar_fill.color = border_col
			else:
				# Gris / apagado mientras tiene 0 cargas o todavía no alcanza el mínimo para detonar
				if sb:
					sb.bg_color = Color(0.08, 0.09, 0.12, 0.88)
					sb.border_color = Color(0.52, 0.55, 0.62, 0.45)
					sb.border_width_left = 1; sb.border_width_top = 1
					sb.border_width_right = 1; sb.border_width_bottom = 1
				if icon_lbl:
					icon_lbl.modulate = Color(0.28, 0.28, 0.30, 0.42)
				if cnt_lbl:
					cnt_lbl.modulate = Color(0.72, 0.76, 0.82, 0.86) if stacks > 0 else Color(0.55, 0.58, 0.64, 0.68)
				if bar_fill:
					bar_fill.color = Color(0.58, 0.62, 0.70, 0.75)

		# Actualizar barra de tiempo restante suave
		var timer_bg = badge.get_node_or_null("VBox/TimerBg") as Control
		var timer_fill = badge.get_node_or_null("VBox/TimerBg/TimerFill") as ColorRect
		if is_instance_valid(timer_bg) and is_instance_valid(timer_fill):
			timer_bg.visible = (stacks > 0 and t_left > 0.0)
			if timer_bg.visible:
				timer_fill.anchor_right = clampf(t_left / t_tot, 0.0, 1.0)

func _create_combo_badge_node() -> PanelContainer:
	var pc = PanelContainer.new()
	pc.custom_minimum_size = Vector2(40, 26)
	pc.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var sb = StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.09, 0.12, 0.85)
	sb.border_width_left = 1; sb.border_width_top = 1
	sb.border_width_right = 1; sb.border_width_bottom = 1
	sb.border_color = Color(0.55, 0.58, 0.65, 0.45)
	sb.set_corner_radius_all(5)
	sb.content_margin_left = 4; sb.content_margin_right = 4
	sb.content_margin_top = 2; sb.content_margin_bottom = 2
	pc.add_theme_stylebox_override("panel", sb)

	var vb = VBoxContainer.new()
	vb.name = "VBox"
	vb.add_theme_constant_override("separation", 1)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pc.add_child(vb)

	var top = HBoxContainer.new()
	top.name = "TopRow"
	top.alignment = BoxContainer.ALIGNMENT_CENTER
	top.add_theme_constant_override("separation", 2)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(top)

	var icon_lbl = Label.new()
	icon_lbl.name = "IconLabel"
	icon_lbl.text = "⚡"
	icon_lbl.add_theme_font_size_override("font_size", 12)
	icon_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(icon_lbl)

	var cnt_lbl = Label.new()
	cnt_lbl.name = "CountLabel"
	cnt_lbl.text = "0/1"
	cnt_lbl.add_theme_font_size_override("font_size", 10)
	cnt_lbl.add_theme_color_override("font_outline_color", Color.BLACK)
	cnt_lbl.add_theme_constant_override("outline_size", 3)
	cnt_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(cnt_lbl)

	var t_bg = ColorRect.new()
	t_bg.name = "TimerBg"
	t_bg.custom_minimum_size = Vector2(0, 3)
	t_bg.color = Color(0, 0, 0, 0.55)
	t_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t_bg.visible = false
	vb.add_child(t_bg)

	var t_fill = ColorRect.new()
	t_fill.name = "TimerFill"
	t_fill.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	t_fill.color = Color(1, 1, 1, 0.8)
	t_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t_bg.add_child(t_fill)

	return pc

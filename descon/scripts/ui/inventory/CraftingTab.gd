extends Control

# CraftingTab.gd - MÓDULO DE CRAFTEO GALÁCTICO (v3.1)

const CurrencyUI = preload("res://scripts/ui/CurrencyUI.gd")
const StatColors = preload("res://scripts/ui/StatColors.gd")

var inv_main = null

# Referencias a nodos dinámicos para actualización parcial (sin reconstruir)
var _built = false
var _materials_built = false
var _tab_materials_node: Control = null
var _material_qty_labels: Dictionary = {} # item_id -> Label
var _resource_by_id: Dictionary = {} # caché O(1) de recursos
var _scroll_container: ScrollContainer = null
var _recipe_cards: Array = [] # [{recipe, qty_line_edit, btn, btn_plus, btn_minus, ing_labels, hubs_val_lbl, ohcu_val_lbl, current_qty, max_qty}]
var _collapsed_sections: Dictionary = {} # { section_key: bool }
var _sections_registry: Dictionary = { "recipe": [], "mat": [] } # [{key, grid, chev, header_panel}]
var _prefs_loaded: bool = false
var _safe_zone_banner: PanelContainer = null
const CRAFT_PREFS_PATH = "user://crafting_ui_prefs.cfg"

func _is_in_safe_zone() -> bool:
	return GameConstants.is_safe_zone()

func _update_safe_zone_banner():
	if _safe_zone_banner and is_instance_valid(_safe_zone_banner):
		_safe_zone_banner.visible = not _is_in_safe_zone()

func setup(p_inv_main):
	inv_main = p_inv_main

func update_ui():
	if not inv_main: return
	
	# Si ya está construido, solo actualizar valores dinámicos
	if _built and _scroll_container and is_instance_valid(_scroll_container):
		_refresh_values()
		return
	
	# Primera vez: construir UI completa
	_build_full_ui()

func _build_full_ui():
	# Limpiar hijos anteriores
	for child in get_children():
		remove_child(child)
		child.queue_free()
	
	_recipe_cards.clear()
	_material_qty_labels.clear()
	_resource_by_id.clear()
	_sections_registry = { "recipe": [], "mat": [] }
	_load_collapse_prefs()
	_built = false
	_materials_built = false
	_tab_materials_node = null

	var resources_list = GameConstants.FULL_CONFIG.get("shopItems", {}).get("resources", [])
	for res in resources_list:
		if res is Dictionary:
			_resource_by_id[str(res.get("id", ""))] = res
		
	# Contenedor Principal
	var main_v = VBoxContainer.new()
	main_v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	main_v.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(main_v)
	mouse_filter = Control.MOUSE_FILTER_STOP
	
	# --- TÍTULO Y DESCRIPCIÓN DE LA PESTAÑA ---
	var header = VBoxContainer.new()
	header.add_theme_constant_override("separation", 2)
	main_v.add_child(header)
	
	var title = Label.new()
	title.text = "FORJA Y SÍNTESIS INTERESTELAR"
	title.add_theme_font_size_override("font_size", 14)
	title.modulate = Color.CYAN
	header.add_child(title)
	
	var desc = Label.new()
	desc.text = "Combina minerales y esencias espaciales para fabricar módulos, armas o refinar materiales superiores."
	desc.add_theme_font_size_override("font_size", 13)
	desc.modulate = Color(0.7, 0.7, 0.8, 0.8)
	header.add_child(desc)
	
	var sep = ColorRect.new()
	sep.custom_minimum_size = Vector2(0, 1.5)
	sep.color = Color(0, 0.8, 1, 0.2)
	header.add_child(sep)
	
	var margin_top = Control.new()
	margin_top.custom_minimum_size = Vector2(0, 5)
	main_v.add_child(margin_top)
	
	# Banner de aviso si el jugador no está en una Zona Segura
	_safe_zone_banner = PanelContainer.new()
	var sb_safe = StyleBoxFlat.new()
	sb_safe.bg_color = Color(0.28, 0.07, 0.07, 0.9)
	sb_safe.set_border_width_all(1)
	sb_safe.border_color = Color(1.0, 0.35, 0.35, 0.75)
	sb_safe.set_corner_radius_all(6)
	sb_safe.set_content_margin_all(8)
	_safe_zone_banner.add_theme_stylebox_override("panel", sb_safe)
	var safe_lbl = Label.new()
	safe_lbl.text = "🛡️ CRAFTEO BLOQUEADO: Solo puedes craftear dentro de una Zona Segura."
	safe_lbl.add_theme_font_size_override("font_size", 13)
	safe_lbl.modulate = Color(1.0, 0.75, 0.75)
	safe_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_safe_zone_banner.add_child(safe_lbl)
	_safe_zone_banner.visible = not _is_in_safe_zone()
	main_v.add_child(_safe_zone_banner)
	
	# --- SUB TABS CONTAINER ---
	var sub_tabs = TabContainer.new()
	sub_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sub_tabs.mouse_filter = Control.MOUSE_FILTER_PASS
	main_v.add_child(sub_tabs)
	
	var sb_tabs = StyleBoxFlat.new()
	sb_tabs.bg_color = Color(0.01, 0.02, 0.05, 0.4)
	sub_tabs.add_theme_stylebox_override("panel", sb_tabs)
	
	# --- SUB TAB 1: RECETAS ---
	var tab_recipes = Control.new()
	tab_recipes.name = "Recetas"
	sub_tabs.add_child(tab_recipes)
	
	var recipes = GameConstants.FULL_CONFIG.get("craftingRecipes", [])
	var categories = GameConstants.FULL_CONFIG.get("craftingCategories", [])
	_build_grouped_cards(tab_recipes, recipes, categories, true, 3)
	
	# --- SUB TAB 2: MATERIALES (Construcción diferida al entrar a la subpestaña) ---
	var tab_materials = Control.new()
	tab_materials.name = "Materiales"
	sub_tabs.add_child(tab_materials)
	_tab_materials_node = tab_materials
	sub_tabs.tab_changed.connect(func(idx: int):
		if idx == 1 and not _materials_built and is_instance_valid(_tab_materials_node):
			_materials_built = true
			var res_list = GameConstants.FULL_CONFIG.get("shopItems", {}).get("resources", [])
			var cats = GameConstants.FULL_CONFIG.get("craftingCategories", [])
			_build_grouped_cards(_tab_materials_node, res_list, cats, false, 4)
	)
	
	_built = true

func _build_owned_counts() -> Dictionary:
	var counts: Dictionary = {}
	if inv_main == null:
		return counts
	for item in inv_main.inventory_items:
		if item is Dictionary:
			var iid := str(item.get("id", ""))
			if iid != "":
				counts[iid] = int(counts.get(iid, 0)) + int(item.get("amount", 1))
	return counts

func _refresh_values():
	_update_safe_zone_banner()
	var in_safe = _is_in_safe_zone()
	var owned_map := _build_owned_counts()

	if _materials_built:
		for mat_id in _material_qty_labels:
			var mlbl = _material_qty_labels[mat_id]
			if is_instance_valid(mlbl):
				var qty: int = int(owned_map.get(mat_id, 0))
				mlbl.text = "En Inventario: " + str(qty)
				mlbl.modulate = StatColors.POSITIVE if qty > 0 else StatColors.NEGATIVE

	for card in _recipe_cards:
		var recipe = card["recipe"]
		var current_qty = card["current_qty"]
		var max_qty = _calculate_max_qty(recipe, owned_map)
		card["max_qty"] = max_qty
		
		# Actualizar ingredientes
		var ingredients = recipe.get("ingredients", [])
		for i in range(ingredients.size()):
			if i >= card["ing_labels"].size():
				break
			var ref = card["ing_labels"][i]
			var ing = ingredients[i]
			var ing_id = ing.get("itemId", "")
			var required_amount = int(ing.get("amount", 1))
			
			var owned_amount = int(owned_map.get(ing_id, 0))
			
			ref["owned"] = owned_amount
			var total_needed = required_amount * current_qty
			ref["lbl"].text = str(owned_amount) + " / " + str(total_needed)
			if owned_amount >= total_needed:
				ref["lbl"].modulate = StatColors.POSITIVE
			else:
				ref["lbl"].modulate = StatColors.NEGATIVE
		
		# Actualizar costos
		var hubs_cost_base = int(recipe.get("costHubs", 0))
		var ohcu_cost_base = int(recipe.get("costOhcu", 0))
		
		if card["hubs_val_lbl"] and is_instance_valid(card["hubs_val_lbl"]):
			var total_hubs = hubs_cost_base * current_qty
			var col_h := Color(-1, -1, -1) if inv_main.hubs >= total_hubs else StatColors.NEGATIVE
			CurrencyUI.update_badge(card["hubs_val_lbl"], total_hubs, "", null, col_h)
		
		if card["ohcu_val_lbl"] and is_instance_valid(card["ohcu_val_lbl"]):
			var total_ohcu = ohcu_cost_base * current_qty
			var col_o := Color(-1, -1, -1) if inv_main.ohcu >= total_ohcu else StatColors.NEGATIVE
			CurrencyUI.update_badge(card["ohcu_val_lbl"], total_ohcu, "", null, col_o)
		
		# Ajustar qty si max_qty cambió
		if current_qty > max_qty:
			current_qty = max(max_qty, 1)
			card["current_qty"] = current_qty
			if is_instance_valid(card["qty_line_edit"]):
				card["qty_line_edit"].text = str(current_qty)
		
		# Actualizar estado del botón
		var can_do = true
		for ref in card["ing_labels"]:
			if ref["owned"] < ref["required"] * current_qty:
				can_do = false
				break
		if can_do and hubs_cost_base > 0 and inv_main.hubs < hubs_cost_base * current_qty:
			can_do = false
		if can_do and ohcu_cost_base > 0 and inv_main.ohcu < ohcu_cost_base * current_qty:
			can_do = false
		
		if is_instance_valid(card["btn"]):
			if can_do and in_safe:
				card["btn"].text = "CRAFTEAR"
				card["btn"].disabled = false
				card["btn"].modulate = Color.WHITE
			elif not in_safe:
				card["btn"].text = "SOLO ZONA SEGURA"
				card["btn"].disabled = true
				card["btn"].modulate = Color(0.65, 0.35, 0.35, 0.75)
			else:
				card["btn"].text = "CRAFTEAR"
				card["btn"].disabled = true
				card["btn"].modulate = Color(0.4, 0.4, 0.4, 0.6)
		
		# Actualizar estado de +/- según max_qty
		if is_instance_valid(card["btn_plus"]):
			card["btn_plus"].disabled = (current_qty >= max_qty)
		if is_instance_valid(card["btn_minus"]):
			card["btn_minus"].disabled = (current_qty <= 1)

func _load_collapse_prefs():
	if _prefs_loaded: return
	_prefs_loaded = true
	var cfg = ConfigFile.new()
	if cfg.load(CRAFT_PREFS_PATH) == OK:
		var saved = cfg.get_value("crafting", "collapsed", {})
		if typeof(saved) == TYPE_DICTIONARY:
			_collapsed_sections = saved.duplicate()

func _save_collapse_prefs():
	var cfg = ConfigFile.new()
	cfg.set_value("crafting", "collapsed", _collapsed_sections)
	cfg.save(CRAFT_PREFS_PATH)

func _is_section_collapsed(section_key: String) -> bool:
	return bool(_collapsed_sections.get(section_key, false))

func _toggle_section(section_key: String, mode_key: String):
	var next_state = not _is_section_collapsed(section_key)
	_collapsed_sections[section_key] = next_state
	_save_collapse_prefs()
	for entry in _sections_registry.get(mode_key, []):
		if entry["key"] == section_key:
			if is_instance_valid(entry["grid"]):
				entry["grid"].visible = not next_state
			if is_instance_valid(entry["chev"]):
				entry["chev"].text = "▶" if next_state else "▼"
			break

func _set_all_sections(mode_key: String, collapse: bool):
	for entry in _sections_registry.get(mode_key, []):
		var k = entry["key"]
		_collapsed_sections[k] = collapse
		if is_instance_valid(entry["grid"]):
			entry["grid"].visible = not collapse
		if is_instance_valid(entry["chev"]):
			entry["chev"].text = "▶" if collapse else "▼"
	_save_collapse_prefs()

func _build_grouped_cards(parent: Control, items: Array, categories: Array, is_recipe: bool, columns: int):
	var mode_key = "recipe" if is_recipe else "mat"

	var root_v = VBoxContainer.new()
	root_v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root_v.add_theme_constant_override("separation", 6)
	parent.add_child(root_v)

	# Barra superior: buscador rápido + Expandir todo / Colapsar todo
	var top_bar = HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 8)
	root_v.add_child(top_bar)

	var search_edit = LineEdit.new()
	search_edit.placeholder_text = "🔍 Filtrar recetas por nombre..." if is_recipe else "🔍 Filtrar materiales..."
	search_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	search_edit.custom_minimum_size = Vector2(180, 26)
	search_edit.add_theme_font_size_override("font_size", 12)
	top_bar.add_child(search_edit)

	var btn_exp = Button.new()
	btn_exp.text = "▼ Expandir todo"
	btn_exp.add_theme_font_size_override("font_size", 13)
	btn_exp.pressed.connect(func(): _set_all_sections(mode_key, false))
	top_bar.add_child(btn_exp)

	var btn_col = Button.new()
	btn_col.text = "▶ Colapsar todo"
	btn_col.add_theme_font_size_override("font_size", 13)
	btn_col.pressed.connect(func(): _set_all_sections(mode_key, true))
	top_bar.add_child(btn_col)

	var scr = ScrollContainer.new()
	scr.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scr.mouse_filter = Control.MOUSE_FILTER_PASS
	root_v.add_child(scr)
	
	if is_recipe:
		_scroll_container = scr
	
	var main_v = VBoxContainer.new()
	main_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main_v.add_theme_constant_override("separation", 8)
	scr.add_child(main_v)
	
	if items.is_empty():
		var empty_lbl = Label.new()
		empty_lbl.text = "No hay recetas de crafteo cargadas en la base de datos galáctica." if is_recipe else "No hay materiales registrados en la base de datos galáctica."
		empty_lbl.modulate = Color.DARK_GRAY
		empty_lbl.add_theme_font_size_override("font_size", 13)
		main_v.add_child(empty_lbl)
		return
	
	var groups = []
	for cat in categories:
		groups.append({"cat": cat, "items": []})
	var untagged = {"cat": null, "items": []}
	
	for item in items:
		var tags = item.get("tags", [])
		var placed = false
		for g in groups:
			if tags.has(g["cat"].get("id", "")):
				g["items"].append(item)
				placed = true
				break
		if not placed:
			untagged["items"].append(item)
	
	var any_section = false
	for g in groups:
		if g["items"].is_empty():
			continue
		any_section = true
		var sec_key = mode_key + ":" + str(g["cat"].get("id", "unknown"))
		var chev_lbl = _append_section_header(main_v, g["cat"], g["items"].size(), sec_key, mode_key)
		var grid_node = _append_item_grid(main_v, g["items"], is_recipe, columns, sec_key)
		_sections_registry[mode_key].append({"key": sec_key, "grid": grid_node, "chev": chev_lbl})
	
	if not untagged["items"].is_empty():
		any_section = true
		var sec_key_u = mode_key + ":__untagged__"
		var chev_lbl_u = _append_section_header(main_v, null, untagged["items"].size(), sec_key_u, mode_key)
		var grid_node_u = _append_item_grid(main_v, untagged["items"], is_recipe, columns, sec_key_u)
		_sections_registry[mode_key].append({"key": sec_key_u, "grid": grid_node_u, "chev": chev_lbl_u})

	search_edit.text_changed.connect(func(q: String):
		var q_low = q.strip_edges().to_lower()
		for entry in _sections_registry.get(mode_key, []):
			var g_node: GridContainer = entry["grid"]
			if not is_instance_valid(g_node): continue
			var any_match = false
			for card_node in g_node.get_children():
				var card_name = str(card_node.get_meta("search_name", "")).to_lower()
				var visible_card = (q_low == "" or q_low in card_name)
				card_node.visible = visible_card
				if visible_card: any_match = true
			if q_low != "":
				g_node.visible = any_match
				if is_instance_valid(entry["chev"]): entry["chev"].text = "▼" if any_match else "▶"
			else:
				var col_state = _is_section_collapsed(entry["key"])
				g_node.visible = not col_state
				if is_instance_valid(entry["chev"]): entry["chev"].text = "▶" if col_state else "▼"
	)
	
	if not any_section:
		var empty_lbl = Label.new()
		empty_lbl.text = "No hay recetas de crafteo cargadas en la base de datos galáctica." if is_recipe else "No hay materiales registrados en la base de datos galáctica."
		empty_lbl.modulate = Color.DARK_GRAY
		empty_lbl.add_theme_font_size_override("font_size", 13)
		main_v.add_child(empty_lbl)

func _append_item_grid(parent: Control, group_items: Array, is_recipe: bool, columns: int, section_key: String = "") -> GridContainer:
	var grid = GridContainer.new()
	grid.columns = columns
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 15)
	grid.add_theme_constant_override("v_separation", 15)
	if section_key != "":
		grid.visible = not _is_section_collapsed(section_key)
	parent.add_child(grid)
	for item in group_items:
		if is_recipe:
			_create_recipe_card(item, grid)
		else:
			_create_material_card(item, grid)
	return grid

func _append_section_header(parent: Control, cat, count: int, section_key: String = "", mode_key: String = "recipe") -> Label:
	var col = Color.from_string(cat.get("color", "#00d2ff"), Color.CYAN) if cat else Color(0.65, 0.65, 0.65)
	var is_col = _is_section_collapsed(section_key) if section_key != "" else false

	var header_panel = PanelContainer.new()
	header_panel.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var sb_h = StyleBoxFlat.new()
	sb_h.bg_color = Color(col.r, col.g, col.b, 0.08)
	sb_h.border_width_left = 3
	sb_h.border_width_bottom = 1
	sb_h.border_color = Color(col.r, col.g, col.b, 0.45)
	sb_h.set_corner_radius_all(4)
	sb_h.content_margin_left = 10
	sb_h.content_margin_right = 10
	sb_h.content_margin_top = 6
	sb_h.content_margin_bottom = 6
	header_panel.add_theme_stylebox_override("panel", sb_h)
	parent.add_child(header_panel)

	var hb = HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header_panel.add_child(hb)

	var chev_lbl = Label.new()
	chev_lbl.text = "▶" if is_col else "▼"
	chev_lbl.add_theme_font_size_override("font_size", 13)
	chev_lbl.add_theme_color_override("font_color", col)
	chev_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(chev_lbl)
	
	var icon_lbl = Label.new()
	icon_lbl.text = cat.get("icon", "🏷️") if cat else "📦"
	icon_lbl.add_theme_font_size_override("font_size", 13)
	icon_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(icon_lbl)
	
	var name_lbl = Label.new()
	name_lbl.text = str(cat.get("name", "Categoría")).to_upper() if cat else "SIN CATEGORÍA"
	name_lbl.add_theme_font_size_override("font_size", 14)
	name_lbl.add_theme_color_override("font_color", col)
	name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(name_lbl)
	
	var count_lbl = Label.new()
	count_lbl.text = "(%d)" % count
	count_lbl.add_theme_font_size_override("font_size", 12)
	count_lbl.modulate = Color(0.7, 0.75, 0.85, 0.85)
	count_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(count_lbl)
	
	var spacer = Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(spacer)

	if section_key != "":
		header_panel.gui_input.connect(func(ev: InputEvent):
			if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
				_toggle_section(section_key, mode_key)
				get_viewport().set_input_as_handled()
		)
	return chev_lbl

func _get_item_icon(category: String, item_id: String) -> String:
	var shop = GameConstants.FULL_CONFIG.get("shopItems", {})
	if category == "ammo":
		for type in shop.get("ammo", {}):
			for item in shop["ammo"][type]:
				if item.get("id", "") == item_id:
					return item.get("icon", "")
	elif shop.has(category):
		var list = shop.get(category, [])
		for item in list:
			if item.get("id", "") == item_id:
				return item.get("icon", "")
	var resources = shop.get("resources", [])
	for res in resources:
		if res.get("id", "") == item_id:
			return res.get("icon", "")
	return ""

func _calculate_max_qty(recipe: Dictionary, owned_map: Dictionary = {}) -> int:
	var max_qty = 99
	var use_map := not owned_map.is_empty()
	var ingredients = recipe.get("ingredients", [])
	for ing in ingredients:
		var ing_id = ing.get("itemId", "")
		var required = int(ing.get("amount", 1))
		if required <= 0:
			continue
		var owned = 0
		if use_map:
			owned = int(owned_map.get(ing_id, 0))
		else:
			for item in inv_main.inventory_items:
				if item.get("id", "") == ing_id:
					owned += int(item.get("amount", 1))
		var possible = int(floor(float(owned) / float(required)))
		if possible < max_qty:
			max_qty = possible
	
	var hubs_cost = int(recipe.get("costHubs", 0))
	if hubs_cost > 0:
		var possible = int(floor(float(inv_main.hubs) / float(hubs_cost)))
		if possible < max_qty:
			max_qty = possible
	
	var ohcu_cost = int(recipe.get("costOhcu", 0))
	if ohcu_cost > 0:
		var possible = int(floor(float(inv_main.ohcu) / float(ohcu_cost)))
		if possible < max_qty:
			max_qty = possible
	
	return max_qty

func _create_recipe_card(recipe: Dictionary, parent: Control):
	var p = PanelContainer.new()
	p.custom_minimum_size = Vector2(290, 280)
	p.set_meta("search_name", str(recipe.get("name", "")) + " " + str(recipe.get("desc", "")))
	
	var sb = StyleBoxFlat.new()
	sb.bg_color = Color(0.01, 0.03, 0.08, 0.7)
	sb.border_width_top = 2
	sb.border_color = Color(0, 0.8, 1, 0.15)
	sb.border_width_left = 1
	sb.border_width_right = 1
	sb.border_width_bottom = 1
	sb.corner_radius_top_left = 6
	sb.corner_radius_top_right = 6
	sb.corner_radius_bottom_left = 6
	sb.corner_radius_bottom_right = 6
	p.add_theme_stylebox_override("panel", sb)
	
	var v = VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.add_theme_constant_override("separation", 6)
	p.add_child(v)
	
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	
	var icon_path = _get_item_icon(recipe.get("resultCategory", ""), recipe.get("resultItemId", ""))
	if icon_path.is_empty():
		icon_path = recipe.get("icon", "")
	var tex_container = CenterContainer.new()
	v.add_child(tex_container)
	
	var base_scale = float(recipe.get("iconScale", 1.0))
	var recipe_item = { "id": recipe.get("resultItemId", ""), "icon": icon_path }
	var icon_tex = ModelIconGenerator.make_icon_rect(recipe_item, icon_path, Vector2(48, 48) * base_scale)
	if icon_tex:
		icon_tex.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		icon_tex.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		tex_container.add_child(icon_tex)
	else:
		var icon_spacer = Control.new()
		icon_spacer.custom_minimum_size = Vector2(48, 48) * base_scale
		tex_container.add_child(icon_spacer)
	
	var name_lbl = Label.new()
	name_lbl.text = recipe.get("name", "Receta")
	name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_lbl.add_theme_font_size_override("font_size", 14)
	name_lbl.modulate = Color.GOLD
	v.add_child(name_lbl)
	
	var desc_lbl = Label.new()
	desc_lbl.text = recipe.get("desc", "")
	desc_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_lbl.add_theme_font_size_override("font_size", 12)
	desc_lbl.modulate = Color(0.6, 0.6, 0.7, 0.8)
	v.add_child(desc_lbl)
	
	var sep_mid = ColorRect.new()
	sep_mid.custom_minimum_size = Vector2(0, 1)
	sep_mid.color = Color(0, 0.8, 1, 0.1)
	v.add_child(sep_mid)
	
	var ing_scroll = ScrollContainer.new()
	ing_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(ing_scroll)
	
	var ing_v = VBoxContainer.new()
	ing_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ing_v.add_theme_constant_override("separation", 3)
	ing_scroll.add_child(ing_v)
	
	var max_qty = _calculate_max_qty(recipe)
	var current_qty = 1
	
	var ing_labels: Array = []
	var hubs_val_lbl: Control = null
	var ohcu_val_lbl: Control = null
	
	var ingredients = recipe.get("ingredients", [])
	for ing in ingredients:
		var ing_id = ing.get("itemId", "")
		var required_amount = int(ing.get("amount", 1))
		
		var mat_info = _get_resource_info(ing_id)
		var mat_name = mat_info.get("name", ing_id)
		var mat_color_str = mat_info.get("color", "#ffffff")
		var mat_color = Color.from_string(mat_color_str, Color.WHITE)
		
		var owned_amount = 0
		for item in inv_main.inventory_items:
			if item.get("id", "") == ing_id:
				owned_amount += int(item.get("amount", 1))
				
		var ing_row = HBoxContainer.new()
		ing_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ing_row.add_theme_constant_override("separation", 6)
		ing_v.add_child(ing_row)
		
		var ing_icon_path = mat_info.get("icon", "")
		var ing_icon_tex = ModelIconGenerator.make_icon_rect(mat_info, str(ing_icon_path), Vector2(16, 16))
		if ing_icon_tex:
			ing_row.add_child(ing_icon_tex)
		else:
			var ing_icon_spacer = Control.new()
			ing_icon_spacer.custom_minimum_size = Vector2(16, 16)
			ing_row.add_child(ing_icon_spacer)
		
		var ing_name_lbl = Label.new()
		ing_name_lbl.text = mat_name
		ing_name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ing_name_lbl.add_theme_font_size_override("font_size", 13)
		ing_name_lbl.modulate = mat_color
		ing_row.add_child(ing_name_lbl)
		
		var ing_qty_lbl = Label.new()
		var total_needed = required_amount * current_qty
		ing_qty_lbl.text = str(owned_amount) + " / " + str(total_needed)
		ing_qty_lbl.add_theme_font_size_override("font_size", 13)
		if owned_amount >= total_needed:
			ing_qty_lbl.modulate = StatColors.POSITIVE
		else:
			ing_qty_lbl.modulate = StatColors.NEGATIVE
		ing_row.add_child(ing_qty_lbl)
		
		ing_labels.append({"lbl": ing_qty_lbl, "owned": owned_amount, "required": required_amount, "ing_id": ing_id})
		
	var hubs_cost_base = int(recipe.get("costHubs", 0))
	var ohcu_cost_base = int(recipe.get("costOhcu", 0))
	
	if hubs_cost_base > 0 or ohcu_cost_base > 0:
		var cost_row = HBoxContainer.new()
		cost_row.add_theme_constant_override("separation", 8)
		v.add_child(cost_row)

		var lbl = Label.new()
		lbl.text = "Costo:"
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.add_theme_font_size_override("font_size", 13)
		lbl.modulate = Color(0.8, 0.8, 0.8)
		cost_row.add_child(lbl)

		if hubs_cost_base > 0:
			hubs_val_lbl = CurrencyUI.create_badge("hubs", hubs_cost_base, 9)
			if inv_main.hubs < hubs_cost_base:
				CurrencyUI.update_badge(hubs_val_lbl, hubs_cost_base, "", null, StatColors.NEGATIVE)
			cost_row.add_child(hubs_val_lbl)

		if ohcu_cost_base > 0:
			ohcu_val_lbl = CurrencyUI.create_badge("ohcu", ohcu_cost_base, 9)
			if inv_main.ohcu < ohcu_cost_base:
				CurrencyUI.update_badge(ohcu_val_lbl, ohcu_cost_base, "", null, StatColors.NEGATIVE)
			cost_row.add_child(ohcu_val_lbl)

	# SELECTOR DE CANTIDAD + BOTÓN DE FABRICAR
	var craft_row = HBoxContainer.new()
	craft_row.add_theme_constant_override("separation", 6)
	v.add_child(craft_row)
	
	var btn_minus = Button.new()
	btn_minus.text = "−"
	btn_minus.custom_minimum_size = Vector2(28, 30)
	btn_minus.add_theme_font_size_override("font_size", 14)
	craft_row.add_child(btn_minus)
	
	var qty_line_edit = LineEdit.new()
	qty_line_edit.text = "1"
	qty_line_edit.custom_minimum_size = Vector2(40, 30)
	qty_line_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	qty_line_edit.add_theme_font_size_override("font_size", 13)
	qty_line_edit.max_length = 2
	craft_row.add_child(qty_line_edit)
	
	var btn_plus = Button.new()
	btn_plus.text = "+"
	btn_plus.custom_minimum_size = Vector2(28, 30)
	btn_plus.add_theme_font_size_override("font_size", 14)
	craft_row.add_child(btn_plus)
	
	var btn = Button.new()
	btn.text = "CRAFTEAR"
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.custom_minimum_size = Vector2(0, 30)
	btn.add_theme_font_size_override("font_size", 12)
	craft_row.add_child(btn)
	
	# Guardar referencia a la card
	var card_data = {
		"recipe": recipe,
		"qty_line_edit": qty_line_edit,
		"btn": btn,
		"btn_plus": btn_plus,
		"btn_minus": btn_minus,
		"ing_labels": ing_labels,
		"hubs_val_lbl": hubs_val_lbl,
		"ohcu_val_lbl": ohcu_val_lbl,
		"current_qty": 1,
		"max_qty": max_qty,
	}
	_recipe_cards.append(card_data)
	
	# Función para actualizar labels dinámicos
	var update_labels = func(qty: int):
		for ref in ing_labels:
			var total_needed = ref["required"] * qty
			ref["lbl"].text = str(ref["owned"]) + " / " + str(total_needed)
			if ref["owned"] >= total_needed:
				ref["lbl"].modulate = StatColors.POSITIVE
			else:
				ref["lbl"].modulate = StatColors.NEGATIVE
		
		if hubs_val_lbl and is_instance_valid(hubs_val_lbl):
			var total_hubs = hubs_cost_base * qty
			var col_h := Color(-1, -1, -1) if inv_main.hubs >= total_hubs else StatColors.NEGATIVE
			CurrencyUI.update_badge(hubs_val_lbl, total_hubs, "", null, col_h)
		
		if ohcu_val_lbl and is_instance_valid(ohcu_val_lbl):
			var total_ohcu = ohcu_cost_base * qty
			var col_o := Color(-1, -1, -1) if inv_main.ohcu >= total_ohcu else StatColors.NEGATIVE
			CurrencyUI.update_badge(ohcu_val_lbl, total_ohcu, "", null, col_o)
		
		var can_do = true
		for ref in ing_labels:
			if ref["owned"] < ref["required"] * qty:
				can_do = false
				break
		if can_do and hubs_cost_base > 0 and inv_main.hubs < hubs_cost_base * qty:
			can_do = false
		if can_do and ohcu_cost_base > 0 and inv_main.ohcu < ohcu_cost_base * qty:
			can_do = false
		
		var in_safe_local = _is_in_safe_zone()
		if is_instance_valid(btn):
			if can_do and in_safe_local:
				btn.text = "CRAFTEAR"
				btn.disabled = false
				btn.modulate = Color.WHITE
			elif not in_safe_local:
				btn.text = "SOLO ZONA SEGURA"
				btn.disabled = true
				btn.modulate = Color(0.65, 0.35, 0.35, 0.75)
			else:
				btn.text = "CRAFTEAR"
				btn.disabled = true
				btn.modulate = Color(0.4, 0.4, 0.4, 0.6)
	
	var apply_qty = func():
		var txt = qty_line_edit.text.strip_edges()
		if txt.is_valid_int():
			var q = int(txt)
			if q < 1:
				q = 1
			if q > max_qty:
				q = max_qty
			card_data["current_qty"] = q
			qty_line_edit.text = str(q)
			update_labels.call(q)
		else:
			qty_line_edit.text = str(card_data["current_qty"])
	
	btn_minus.pressed.connect(func():
		var cq = card_data["current_qty"]
		if cq > 1:
			cq -= 1
			card_data["current_qty"] = cq
			qty_line_edit.text = str(cq)
			update_labels.call(cq)
			btn_plus.disabled = false
			btn_minus.disabled = (cq <= 1)
	)
	
	btn_plus.pressed.connect(func():
		var cq = card_data["current_qty"]
		var mq = card_data["max_qty"]
		if cq < mq:
			cq += 1
			card_data["current_qty"] = cq
			qty_line_edit.text = str(cq)
			update_labels.call(cq)
			btn_minus.disabled = false
			btn_plus.disabled = (cq >= mq)
	)
	
	qty_line_edit.focus_exited.connect(func(): apply_qty.call())
	qty_line_edit.text_submitted.connect(func(_t): apply_qty.call())
	
	qty_line_edit.text_changed.connect(func(new_text: String):
		var filtered = ""
		for c in new_text:
			if c in "0123456789":
				filtered += c
		if filtered != new_text:
			qty_line_edit.text = filtered
			qty_line_edit.caret_column = filtered.length()
	)
	
	if max_qty <= 0:
		btn.disabled = true
		btn.modulate = Color(0.4, 0.4, 0.4, 0.6)
		qty_line_edit.text = "0"
		qty_line_edit.editable = false
		btn_plus.disabled = true
		btn_minus.disabled = true
	if not _is_in_safe_zone():
		btn.text = "SOLO ZONA SEGURA"
		btn.disabled = true
		btn.modulate = Color(0.65, 0.35, 0.35, 0.75)
	
	btn.pressed.connect(func(): _on_craft_pressed(recipe, card_data["current_qty"]))
	
	parent.add_child(p)

func _create_material_card(res: Dictionary, parent: Control):
	var p = PanelContainer.new()
	p.custom_minimum_size = Vector2(210, 160)
	p.set_meta("search_name", str(res.get("name", "")) + " " + str(res.get("desc", "")))
	
	var sb = StyleBoxFlat.new()
	sb.bg_color = Color(0.01, 0.03, 0.08, 0.7)
	sb.border_width_top = 2
	var mat_color_str = res.get("color", "#00ffff")
	var mat_color = Color.from_string(mat_color_str, Color.WHITE)
	sb.border_color = mat_color
	sb.border_width_left = 1
	sb.border_width_right = 1
	sb.border_width_bottom = 1
	sb.border_color = Color(mat_color.r, mat_color.g, mat_color.b, 0.15)
	sb.corner_radius_top_left = 6
	sb.corner_radius_top_right = 6
	sb.corner_radius_bottom_left = 6
	sb.corner_radius_bottom_right = 6
	p.add_theme_stylebox_override("panel", sb)
	
	var v = VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.add_theme_constant_override("separation", 6)
	p.add_child(v)
	
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	
	var icon_path = res.get("icon", "")
	var tex_container = CenterContainer.new()
	v.add_child(tex_container)
	
	var base_scale = float(res.get("iconScale", 1.0))
	var icon_tex = ModelIconGenerator.make_icon_rect(res, str(icon_path), Vector2(48, 48) * base_scale)
	if icon_tex:
		icon_tex.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		icon_tex.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		tex_container.add_child(icon_tex)
	else:
		var icon_spacer = Control.new()
		icon_spacer.custom_minimum_size = Vector2(48, 48) * base_scale
		tex_container.add_child(icon_spacer)
	
	var name_lbl = Label.new()
	name_lbl.text = res.get("name", "Material")
	name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_lbl.add_theme_font_size_override("font_size", 13)
	name_lbl.modulate = mat_color
	v.add_child(name_lbl)
	
	var desc_lbl = Label.new()
	desc_lbl.text = res.get("desc", "")
	desc_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_lbl.add_theme_font_size_override("font_size", 12)
	desc_lbl.modulate = Color(0.6, 0.6, 0.7, 0.8)
	v.add_child(desc_lbl)
	
	var owned_amount = 0
	for item in inv_main.inventory_items:
		if item.get("id", "") == res.get("id", ""):
			owned_amount += int(item.get("amount", 1))
			
	var qty_lbl = Label.new()
	qty_lbl.text = "En Inventario: " + str(owned_amount)
	qty_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	qty_lbl.add_theme_font_size_override("font_size", 13)
	qty_lbl.modulate = StatColors.POSITIVE if owned_amount > 0 else StatColors.NEGATIVE
	v.add_child(qty_lbl)
	_material_qty_labels[str(res.get("id", ""))] = qty_lbl
	
	parent.add_child(p)

func _get_resource_info(item_id: String) -> Dictionary:
	if _resource_by_id.has(item_id):
		return _resource_by_id[item_id]
	var resources = GameConstants.FULL_CONFIG.get("shopItems", {}).get("resources", [])
	for res in resources:
		if res.get("id", "") == item_id:
			_resource_by_id[item_id] = res
			return res
	return {}

func _on_craft_pressed(recipe: Dictionary, quantity: int = 1):
	if not _is_in_safe_zone():
		if inv_main and inv_main.has_method("_show_message_modal"):
			inv_main._show_message_modal("CRAFTEO BLOQUEADO", "Solo puedes craftear dentro de una Zona Segura.")
		elif inv_main and inv_main.has_method("_show_modal"):
			inv_main._show_modal("CRAFTEO BLOQUEADO", "Solo puedes craftear dentro de una Zona Segura.", func(): pass)
		return
	var recipe_id = recipe.get("id", "")
	var recipe_name = recipe.get("name", "Objeto")
	
	var qty_text = ""
	if quantity > 1:
		qty_text = str(quantity) + "x "
	
	var msg = "¿Deseas fabricar [color=yellow]" + qty_text + recipe_name + "[/color] consumiendo los materiales necesarios?"
	inv_main._show_modal("CONFIRMAR CRAFTEO", msg, func():
		NetworkManager.send_event("craftItem", {"recipeId": recipe_id, "quantity": quantity})
		if AudioManager and AudioManager.has_method("play_ui_buy_craft"):
			AudioManager.play_ui_buy_craft()
	)

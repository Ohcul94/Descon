class_name RequirementsValidator
extends RefCounted

# ============================================================
# Validador local UX de requisitos de equipamiento, esferas,
# talentos y portales sellados.
# El servidor siempre es la autoridad; esto solo brinda feedback
# inmediato en la interfaz antes de enviar solicitudes.
# ============================================================

static func check_equip_requirements(
	server_config: Dictionary,
	completed_quests_cache: Array,
	unlocks_cache: Array,
	tree: SceneTree,
	item_id: String = "",
	skill_name: String = "",
	ammo_type: String = "",
	ammo_tier: int = -1
) -> Dictionary:
	var reqs: Array = []
	if ammo_type != "":
		reqs = get_ammo_requirements(server_config, ammo_type, max(0, ammo_tier))
	elif skill_name != "":
		reqs = get_skill_requirements(server_config, skill_name)
	elif item_id != "":
		reqs = get_item_requirements(server_config, item_id)
	return run_requirements_check(reqs, server_config, completed_quests_cache, unlocks_cache, tree)


static func check_sphere_slot_requirements(
	server_config: Dictionary,
	completed_quests_cache: Array,
	unlocks_cache: Array,
	tree: SceneTree,
	sphere_slot: int
) -> Dictionary:
	var reqs: Array = []
	var pilot_cfg: Dictionary = server_config.get("pilotConfig", {}) if server_config.has("pilotConfig") else {}
	var slots: Array = pilot_cfg.get("sphereSlotRequirements", []) if typeof(pilot_cfg) == TYPE_DICTIONARY else []
	if typeof(slots) == TYPE_ARRAY and slots.size() > sphere_slot and sphere_slot >= 0:
		var slot_entry: Variant = slots[sphere_slot]
		if typeof(slot_entry) == TYPE_DICTIONARY:
			var s_reqs: Variant = slot_entry.get("requirements", [])
			if typeof(s_reqs) == TYPE_ARRAY:
				reqs = s_reqs
	return run_requirements_check(reqs, server_config, completed_quests_cache, unlocks_cache, tree)


static func run_requirements_check(
	reqs: Array,
	server_config: Dictionary,
	completed_quests_cache: Array,
	unlocks_cache: Array,
	tree: SceneTree
) -> Dictionary:
	if reqs.is_empty():
		return {"ok": true, "msg": ""}

	var level: int = 1
	var player_node: Node = tree.get_first_node_in_group("player") if tree != null else null
	if is_instance_valid(player_node) and "level" in player_node:
		level = int(player_node.level)

	for req in reqs:
		if typeof(req) != TYPE_DICTIONARY:
			continue
		var type_str: String = str(req.get("type", "")).to_lower()
		if type_str == "level":
			var min_lvl: int = int(req.get("min", 0))
			if level < min_lvl:
				return {"ok": false, "msg": "REQUIERE NIVEL " + str(min_lvl)}
		elif type_str == "quest_completed":
			var qid: String = str(req.get("questId", ""))
			if qid == "":
				continue
			if not completed_quests_cache.has(qid):
				var qname: String = qid
				var quests = server_config.get("questsConfig", []) if server_config.has("questsConfig") else []
				for q in quests:
					if typeof(q) == TYPE_DICTIONARY and str(q.get("id", "")) == qid:
						qname = str(q.get("name", qid))
						break
				return {"ok": false, "msg": "REQUIERE MISIÓN COMPLETADA: " + qname}
		elif type_str == "unlock":
			var unlock_key: String = str(req.get("key", ""))
			if unlock_key == "":
				continue
			if not unlocks_cache.has(unlock_key):
				var ulabel: String = str(req.get("label", unlock_key))
				return {"ok": false, "msg": "REQUIERE DESBLOQUEO: " + ulabel}
		elif type_str == "spheres":
			# Requisitos legacy de esferas deshabilitados (reemplazados por 'part_colors')
			continue
		elif type_str == "part_colors":
			var needed_parts: Array = req.get("parts", [])
			if typeof(needed_parts) != TYPE_ARRAY or needed_parts.is_empty():
				continue
			var p_counts: Dictionary = count_player_sphere_colors(tree)
			var summed_parts := {}
			for n in needed_parts:
				if typeof(n) != TYPE_DICTIONARY:
					continue
				var p_col: String = normalize_sphere_color(str(n.get("color", "")))
				var p_cnt: int = int(n.get("count", 0))
				if p_col == "" or p_cnt <= 0:
					continue
				summed_parts[p_col] = int(summed_parts.get(p_col, 0)) + p_cnt
			for p_col in summed_parts:
				if int(p_counts.get(p_col, 0)) < int(summed_parts[p_col]):
					return {"ok": false, "msg": "REQUIERE " + part_colors_requirement_text(needed_parts)}
		elif type_str == "talent":
			var talent_id: String = str(req.get("talentId", ""))
			if talent_id == "":
				continue
			var min_lvl: int = max(1, int(req.get("minLevel", 1)))
			var tc: Dictionary = server_config.get("talentsConfig", {}) if server_config.has("talentsConfig") else {}
			var all_talents: Array = tc.get("talents", []) if typeof(tc) == TYPE_DICTIONARY else []
			var target_cat: String = ""
			var target_name: String = talent_id
			var cat_idx: int = -1
			var cat_counter: Dictionary = {}
			for t in all_talents:
				if typeof(t) != TYPE_DICTIONARY:
					continue
				var c_id: String = str(t.get("category", ""))
				var idx_in_cat: int = int(cat_counter.get(c_id, 0))
				cat_counter[c_id] = idx_in_cat + 1
				if str(t.get("id", "")) == talent_id:
					target_cat = c_id
					target_name = str(t.get("name", talent_id))
					cat_idx = idx_in_cat
					break
			if cat_idx >= 0:
				var ts = tree.get_first_node_in_group("talent_system") if tree != null else null
				if not is_instance_valid(ts) and is_instance_valid(player_node):
					ts = player_node.get_node_or_null("TalentSystem")
				var tree_data: Dictionary = ts.get("skill_tree") if is_instance_valid(ts) and ts.get("skill_tree") != null else {}
				var branch: Array = tree_data.get(target_cat, []) if typeof(tree_data.get(target_cat)) == TYPE_ARRAY else []
				var cur_lvl: int = int(branch[cat_idx]) if cat_idx < branch.size() else 0
				if cur_lvl < min_lvl:
					return {"ok": false, "msg": "REQUIERE TALENTO: " + target_name + " (Nv. " + str(min_lvl) + ")"}
	return {"ok": true, "msg": ""}


static func get_portal_seal_quest(
	server_config: Dictionary,
	completed_quests_cache: Array,
	source_zone: Variant,
	portal_label: String
) -> String:
	if portal_label == "":
		return ""
	var quests_cfg: Array = server_config.get("questsConfig", []) if server_config.has("questsConfig") else []
	for q_def in quests_cfg:
		if typeof(q_def) != TYPE_DICTIONARY:
			continue
		var pg_raw: String = str(q_def.get("portalGate", ""))
		if pg_raw == "" or not pg_raw.contains("|"):
			continue
		var parts: PackedStringArray = pg_raw.split("|")
		if str(parts[0]) != str(source_zone) or "|".join(parts.slice(1)) != portal_label:
			continue
		if completed_quests_cache.has(str(q_def.get("id", ""))):
			continue
		var maps_a: Dictionary = server_config.get("mapsConfig", {}) if server_config.has("mapsConfig") else {}
		var zone_cfg_a: Dictionary = maps_a.get(str(source_zone), {})
		var objs_a: Array = zone_cfg_a.get("objects", []) if typeof(zone_cfg_a) == TYPE_DICTIONARY else []
		var portal_dest: String = ""
		for o in objs_a:
			if typeof(o) == TYPE_DICTIONARY and o.get("type", "") == "door" and str(o.get("label", "")) == portal_label:
				portal_dest = str(o.get("targetZoneId", ""))
				break
		if q_def.get("targetType", "") == "explore" and portal_dest != "" and str(q_def.get("targetId", "")) == portal_dest:
			continue
		return str(q_def.get("name", q_def.get("id", "")))
	return ""


static func get_sector_seal_quest(
	server_config: Dictionary,
	completed_quests_cache: Array,
	dest_zone: Variant
) -> String:
	var quests_cfg: Array = server_config.get("questsConfig", []) if server_config.has("questsConfig") else []
	for q_def in quests_cfg:
		if typeof(q_def) != TYPE_DICTIONARY:
			continue
		var pg_raw: String = str(q_def.get("portalGate", ""))
		if pg_raw == "":
			continue
		if completed_quests_cache.has(str(q_def.get("id", ""))):
			continue
		if not pg_raw.contains("|"):
			if q_def.get("targetType", "") == "explore" and str(q_def.get("targetId", "")) == str(dest_zone):
				continue
			if str(pg_raw) == str(dest_zone):
				return str(q_def.get("name", q_def.get("id", "")))
			continue
		var parts: PackedStringArray = pg_raw.split("|")
		var gate_zone: String = parts[0]
		var gate_label: String = "|".join(parts.slice(1))
		if gate_label == "":
			if q_def.get("targetType", "") == "explore" and str(q_def.get("targetId", "")) == str(dest_zone):
				continue
			if str(gate_zone) == str(dest_zone):
				return str(q_def.get("name", q_def.get("id", "")))
			continue
		var maps: Dictionary = server_config.get("mapsConfig", {}) if server_config.has("mapsConfig") else {}
		var zone_cfg: Dictionary = maps.get(str(gate_zone), {})
		var objs: Array = zone_cfg.get("objects", []) if typeof(zone_cfg) == TYPE_DICTIONARY else []
		for o in objs:
			if typeof(o) == TYPE_DICTIONARY and o.get("type", "") == "door" and str(o.get("label", "")) == gate_label:
				if str(o.get("targetZoneId", "")) == str(dest_zone):
					if q_def.get("targetType", "") == "explore" and str(q_def.get("targetId", "")) == str(dest_zone):
						continue
					return str(q_def.get("name", q_def.get("id", "")))
	return ""


static func get_ammo_requirements(server_config: Dictionary, ammo_type: String, ammo_tier: int = 0) -> Array:
	var shop: Dictionary = server_config.get("shopItems", {}) if server_config.has("shopItems") else {}
	var ammo = shop.get("ammo", {})
	if typeof(ammo) != TYPE_DICTIONARY or not ammo.has(ammo_type):
		return []
	var list = ammo[ammo_type]
	if typeof(list) != TYPE_ARRAY or list.is_empty():
		return []
	var idx = clamp(ammo_tier, 0, list.size() - 1)
	var entry = list[idx]
	if typeof(entry) == TYPE_DICTIONARY:
		return entry.get("requirements", [])
	return []


static func get_item_requirements(server_config: Dictionary, item_id: String) -> Array:
	var lower_id: String = item_id.to_lower()
	if lower_id.begins_with("am_"):
		var shop: Dictionary = server_config.get("shopItems", {}) if server_config.has("shopItems") else {}
		var ammo: Dictionary = shop.get("ammo", {})
		for sub in ammo.keys():
			var list = ammo[sub]
			if typeof(list) != TYPE_ARRAY:
				continue
			for a in list:
				if typeof(a) == TYPE_DICTIONARY and str(a.get("id", "")).to_lower() == lower_id:
					return a.get("requirements", [])
		return []
	var shop_items: Dictionary = server_config.get("shopItems", {}) if server_config.has("shopItems") else {}
	var cats: Array = ["weapons", "shields", "engines", "extras", "extra", "resources"]
	for cat in cats:
		var list = shop_items.get(cat, [])
		if typeof(list) != TYPE_ARRAY:
			continue
		for it in list:
			if typeof(it) == TYPE_DICTIONARY and str(it.get("id", "")).to_lower() == lower_id:
				return it.get("requirements", [])
	return []


static func get_skill_requirements(server_config: Dictionary, skill_name: String) -> Array:
	var skills: Dictionary = server_config.get("skillsData", {}) if server_config.has("skillsData") else {}
	var needle: String = normalize_skill_key(skill_name)
	for key in skills.keys():
		if normalize_skill_key(str(key)) == needle:
			var entry = skills[key]
			if typeof(entry) == TYPE_DICTIONARY:
				return entry.get("requirements", [])
	return []


static func normalize_skill_key(p_name: String) -> String:
	var n: String = p_name.to_upper().strip_edges()
	n = n.replace("Ó", "O").replace("É", "E").replace("Í", "I").replace("Á", "A").replace("Ú", "U").replace("Ü", "U")
	return n


static func normalize_sphere_color(p_raw: String) -> String:
	var n: String = p_raw.to_lower().strip_edges()
	n = n.replace("ó", "o").replace("é", "e").replace("í", "i").replace("á", "a").replace("ú", "u").replace("ü", "u")
	match n:
		"roja", "rojo", "red", "ataque": return "roja"
		"azul", "blue", "defensa": return "azul"
		"verde", "green", "curacion": return "verde"
		"amarilla", "amarillo", "yellow", "utilidad": return "amarilla"
	return ""


static func sphere_color_from_skill_type(p_type: String) -> String:
	var t: String = p_type.to_lower()
	t = t.replace("ó", "o").replace("é", "e").replace("í", "i").replace("á", "a").replace("ú", "u").replace("ü", "u")
	if t == "ataque": return "roja"
	if t == "defensa": return "azul"
	if t == "curacion": return "verde"
	return "amarilla"


static func sphere_color_of(p_sphere) -> String:
	if typeof(p_sphere) != TYPE_DICTIONARY:
		return ""
	var installed = p_sphere.get("sphere")
	if typeof(installed) == TYPE_DICTIONARY and not installed.is_empty():
		var c: String = normalize_sphere_color(str(installed.get("role", installed.get("type", installed.get("sphereColor", "")))))
		if c != "":
			return c
	var explicit: String = normalize_sphere_color(str(p_sphere.get("type", "")))
	if explicit != "":
		return explicit
	return ""


static func part_color_label(p_color: String, p_count: int) -> String:
	match p_color:
		"roja": return "%d %s (ATAQUE)" % [p_count, "PARTES ROJAS" if p_count > 1 else "PARTE ROJA"]
		"azul": return "%d %s (DEFENSA)" % [p_count, "PARTES AZULES" if p_count > 1 else "PARTE AZUL"]
		"verde": return "%d %s (CURACIÓN)" % [p_count, "PARTES VERDES" if p_count > 1 else "PARTE VERDE"]
		"amarilla": return "%d %s (UTILIDAD)" % [p_count, "PARTES AMARILLAS" if p_count > 1 else "PARTE AMARILLA"]
	return "%d PARTE%s %s" % [p_count, "S" if p_count > 1 else "", p_color.to_upper()]


static func part_colors_requirement_text(p_needed: Array) -> String:
	var summed := {}
	var order := []
	for n in p_needed:
		if typeof(n) != TYPE_DICTIONARY:
			continue
		var c: String = normalize_sphere_color(str(n.get("color", "")))
		var cnt: int = int(n.get("count", 0))
		if c == "" or cnt <= 0:
			continue
		if not summed.has(c):
			summed[c] = 0
			order.append(c)
		summed[c] += cnt
	var parts: Array = []
	for c in order:
		parts.append(part_color_label(c, int(summed[c])))
	if parts.is_empty():
		return "PARTES DE COLOR"
	if parts.size() == 1:
		return str(parts[0])
	var txt: String = ""
	for i in range(parts.size() - 1):
		txt += str(parts[i])
		if i < parts.size() - 2:
			txt += ", "
	return txt + " Y " + str(parts[parts.size() - 1])


static func count_player_sphere_colors(tree: SceneTree) -> Dictionary:
	var counts := {}
	if tree == null:
		return counts
	var player_node = tree.get_first_node_in_group("player")
	if not is_instance_valid(player_node):
		return counts
	var sm = player_node.get_node_or_null("SpheresManager")
	if not is_instance_valid(sm):
		return counts
	for s in sm.spheres_data:
		var c: String = sphere_color_of(s)
		if c != "":
			counts[c] = int(counts.get(c, 0)) + 1
	return counts


static func sphere_color_label(p_color: String, p_count: int) -> String:
	var single: Dictionary = {"roja": "ROJA", "azul": "AZUL", "verde": "VERDE", "amarilla": "AMARILLA"}
	var plural: Dictionary = {"roja": "ROJAS", "azul": "AZULES", "verde": "VERDES", "amarilla": "AMARILLAS"}
	var word: String = str(single.get(p_color, p_color.to_upper()))
	if p_count > 1:
		word = str(plural.get(p_color, word + "S"))
	return "%d ESFERA%s %s" % [p_count, "S" if p_count > 1 else "", word]


static func sphere_requirement_text(p_needed: Array) -> String:
	var summed := {}
	var order := []
	for n in p_needed:
		if typeof(n) != TYPE_DICTIONARY:
			continue
		var c: String = normalize_sphere_color(str(n.get("color", "")))
		var cnt: int = int(n.get("count", 0))
		if c == "" or cnt <= 0:
			continue
		if not summed.has(c):
			summed[c] = 0
			order.append(c)
		summed[c] += cnt

	var parts: Array = []
	for c in order:
		var cnt: int = summed[c]
		parts.append(sphere_color_label(c, cnt))

	if parts.is_empty():
		return "ESFERAS DE COLORES"
	if parts.size() == 1:
		return str(parts[0])
	var txt: String = ""
	for i in range(parts.size() - 1):
		txt += str(parts[i])
		if i < parts.size() - 2:
			txt += ", "
	return txt + " Y " + str(parts[parts.size() - 1])

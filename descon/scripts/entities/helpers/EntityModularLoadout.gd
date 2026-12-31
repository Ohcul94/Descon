class_name EntityModularLoadout
extends Object

# ==============================================================================
# EntityModularLoadout.gd - Sistema visual de equipamiento modular por slot 3D
# Acopla/desacopla GLBs de armas, escudos y motores en los sockets Socket_*
# definidos en el GLB de la nave base (estilo Albion Online).
# ==============================================================================

const FALLBACK_ASSETS := {
	"las1": "res://assets/Armas/Arma1/Arma1.glb",
	"las2": "res://assets/Armas/Arma2/Arma2.glb",
	"las3": "res://assets/Armas/Arma3/Arma3.glb",
	"sh1":  "res://assets/Escudos/Escudo1/Escudo1.glb",
	"sh2":  "res://assets/Escudos/Escudo2/Escudo2.glb",
	"sh3":  "res://assets/Escudos/Escudo3/Escudo3.glb",
	"en1":  "res://assets/Motores/Motor1/Motor1.glb",
	"en2":  "res://assets/Motores/Motor2/Motor2.glb",
	"en3":  "res://assets/Motores/Motor3/Motor3.glb",
}

const MAX_SLOTS_PER_CAT := 3

static func resolve_asset_path(item_id: String, category: String) -> String:
	if item_id == "":
		return ""
	# 1. Buscar primero en Constants.SHOP_ITEMS sincronizado desde Server/config.json
	var tree = Engine.get_main_loop() as SceneTree
	if tree:
		var constants = tree.root.get_node_or_null("/root/Constants")
		if constants and typeof(constants.SHOP_ITEMS) == TYPE_DICTIONARY:
			var arr = constants.SHOP_ITEMS.get(category, [])
			if typeof(arr) == TYPE_ARRAY:
				for it in arr:
					if typeof(it) == TYPE_DICTIONARY and str(it.get("id", "")) == item_id:
						var ap := str(it.get("assetPath", ""))
						if ap != "":
							return ap
	# 2. Fallback directo por ID conocido
	return str(FALLBACK_ASSETS.get(item_id, ""))

static func _load_scene(glb_path: String) -> PackedScene:
	if glb_path == "" or not ResourceLoader.exists(glb_path):
		return null
	var tree = Engine.get_main_loop() as SceneTree
	if tree:
		var vfx = tree.root.get_node_or_null("/root/VFXSystem")
		if vfx and vfx.has_method("get_cached_resource"):
			var cached = vfx.get_cached_resource(glb_path)
			if cached is PackedScene:
				return cached
	var res = load(glb_path)
	return res as PackedScene

static func _find_node_by_name(root: Node, target_name: String) -> Node3D:
	if not is_instance_valid(root):
		return null
	if root is Node3D and String(root.name) == target_name:
		return root as Node3D
	for c in root.get_children():
		var found = _find_node_by_name(c, target_name)
		if found != null:
			return found
	return null

static func _clear_socket(socket: Node3D) -> void:
	if not is_instance_valid(socket):
		return
	for c in socket.get_children():
		if c.has_meta("is_modular_part"):
			socket.remove_child(c)
			c.queue_free()

static func has_modular_sockets(model_root: Node) -> bool:
	if not is_instance_valid(model_root):
		return false
	return _find_node_by_name(model_root, "Socket_Weapon_0") != null \
		or _find_node_by_name(model_root, "Socket_Shield_0") != null \
		or _find_node_by_name(model_root, "Socket_Engine_0") != null

static func normalize_loadout(raw) -> Dictionary:
	var out := {"w": [], "s": [], "e": []}
	if typeof(raw) != TYPE_DICTIONARY:
		return out
	for k in ["w", "s", "e"]:
		var arr = raw.get(k, [])
		if typeof(arr) == TYPE_ARRAY:
			for it in arr:
				var item_id := ""
				if typeof(it) == TYPE_STRING:
					item_id = it
				elif typeof(it) == TYPE_DICTIONARY:
					item_id = str(it.get("id", it.get("itemId", "")))
				if item_id != "":
					out[k].append(item_id)
	return out

static func loadout_signature(loadout: Dictionary) -> String:
	var n = normalize_loadout(loadout)
	return "%s|%s|%s" % [",".join(n["w"]), ",".join(n["s"]), ",".join(n["e"])]

static func apply_to_model(model_root: Node, raw_loadout) -> bool:
	"""Acopla los GLBs correspondientes en cada socket de `model_root`.
	Devuelve true si el modelo soporta sockets modulares y se aplicó el loadout."""
	if not has_modular_sockets(model_root):
		return false

	var loadout = normalize_loadout(raw_loadout)

	var cat_map := [
		{"key": "w", "shop_cat": "weapons", "prefix": "Socket_Weapon_"},
		{"key": "s", "shop_cat": "shields", "prefix": "Socket_Shield_"},
		{"key": "e", "shop_cat": "engines", "prefix": "Socket_Engine_"},
	]

	for cfg in cat_map:
		var ids: Array = loadout[cfg["key"]]
		for idx in range(MAX_SLOTS_PER_CAT):
			var sock: Node3D = _find_node_by_name(model_root, "%s%d" % [cfg["prefix"], idx])
			if sock == null:
				continue
			_clear_socket(sock)
			if idx < ids.size():
				var item_id: String = str(ids[idx])
				var glb_path := resolve_asset_path(item_id, cfg["shop_cat"])
				var scene := _load_scene(glb_path)
				if scene != null:
					var inst = scene.instantiate()
					inst.set_meta("is_modular_part", true)
					inst.set_meta("modular_item_id", item_id)
					# Limpiar luces internas si trajera
					for l in inst.find_children("*", "Light3D", true):
						l.queue_free()
					sock.add_child(inst)

	# Si hay al menos 1 motor equipado, desactivar el ThrusterBase de emergencia
	# para que las llamas salgan SOLO de los motores equipados.
	var has_engines: bool = loadout["e"].size() > 0
	var base_thruster_on = _find_node_by_name(model_root, "ThrusterBase")
	var base_thruster_off = _find_node_by_name(model_root, "_ThrusterBase_Idle")
	if has_engines and base_thruster_on != null:
		base_thruster_on.name = "_ThrusterBase_Idle"
	elif not has_engines and base_thruster_off != null:
		base_thruster_off.name = "ThrusterBase"

	return true

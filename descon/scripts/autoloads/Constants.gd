extends Node

# Constants.gd (v255.20 - REESTRUCTURACIÓN TOTAL DE ENTIDADES Y IDS)
# Mapa de IDs normalizado: 1-99 Enemigos Regulares, 100+ Bosses.

func _ready():
	if NetworkManager:
		if not NetworkManager.admin_config_updated.is_connected(_on_config_updated):
			NetworkManager.admin_config_updated.connect(_on_config_updated)
		if not NetworkManager.config_updated.is_connected(_on_config_updated):
			NetworkManager.config_updated.connect(_on_config_updated)
		if not NetworkManager.connection_lost.is_connected(_on_connection_lost):
			NetworkManager.connection_lost.connect(_on_connection_lost)

var is_loaded: bool = false
var FULL_CONFIG = {}
var MARKET_CONFIG = {} # v500.0: Casa de Subastas (recibe config.marketConfig del servidor)
var MECHANICS_LIB: Dictionary = {}
var MOVEMENT_LIB: Dictionary = {}
var DEFENSE_LIB: Dictionary = {}
var BASIC_ATTACKS_CONFIG: Dictionary = {}
var TUTORIAL_CONFIG: Dictionary = {}

func _on_connection_lost():
	is_loaded = false

func update_from_server(config):
	_on_config_updated(config)

func _on_config_updated(config):
	if typeof(config) != TYPE_DICTIONARY or config.is_empty(): return
	if is_loaded and config == FULL_CONFIG: return
	FULL_CONFIG = config
	
	if config.has("shipModels"):
		SHIP_MODELS = config.shipModels
		_normalize_inherited_ships()
	if config.has("enemyModels"): ENEMY_MODELS = config.enemyModels
	if config.has("shopItems") and typeof(config.shopItems) == TYPE_DICTIONARY:
		SHOP_ITEMS = config.shopItems
		if not SHOP_ITEMS.has("ammo"):
			SHOP_ITEMS["ammo"] = {}
	if config.has("ammoMultipliers"): AMMO_MULTIPLIERS = config.ammoMultipliers
	if config.has("hordeConfig"): HORDES_CONFIG = config.hordeConfig
	if config.has("skillsData"): SKILLS_DATA = config.skillsData
	if config.has("mapsConfig"): MAPS_CONFIG = config.mapsConfig
	if config.has("marketConfig"): MARKET_CONFIG = config.marketConfig # v500.0: Casa de Subastas
	if config.has("mechanicsLib"): MECHANICS_LIB = config.mechanicsLib
	if config.has("movementLib"): MOVEMENT_LIB = config.movementLib
	if config.has("defenseLib"): DEFENSE_LIB = config.defenseLib
	if config.has("basicAttacksConfig"): BASIC_ATTACKS_CONFIG = config.basicAttacksConfig
	if config.has("tutorialConfig"): TUTORIAL_CONFIG = config.tutorialConfig
	is_loaded = true
	
	print("[CONSTANTS] Configuración sincronizada con el servidor.")
	InventoryCache.preload_from_config(config)
	var vfx_sys = get_node_or_null("/root/VFXSystem")
	if vfx_sys and vfx_sys.has_method("sync_mechanics_from_config"):
		vfx_sys.sync_mechanics_from_config(config)

var GAME_CONFIG = {
	"worldSize": 10000.0,
	"version": "2.5.5-Elite"
}

var MAPS_CONFIG = {}

var HORDES_CONFIG = {}

var SHIP_MODELS = []

func get_base_ship() -> Dictionary:
	if not (SHIP_MODELS is Array) or SHIP_MODELS.is_empty():
		return {}
	for s in SHIP_MODELS:
		if typeof(s) == TYPE_DICTIONARY and s.get("isBase", false) == true:
			return s
	for s in SHIP_MODELS:
		if typeof(s) == TYPE_DICTIONARY and int(s.get("id", -1)) == 1:
			return s
	return SHIP_MODELS[0]

func get_ship_by_id(ship_id: int) -> Dictionary:
	if SHIP_MODELS is Array:
		for s in SHIP_MODELS:
			if typeof(s) == TYPE_DICTIONARY and int(s.get("id", -1)) == ship_id:
				return s
	return get_base_ship()

func get_slot_limits() -> Dictionary:
	var base = get_base_ship()
	var raw_limits = base.get("slotLimits", {})
	if typeof(raw_limits) != TYPE_DICTIONARY: raw_limits = {}
	return {
		"maxW": max(1, int(raw_limits.get("maxW", 5))),
		"maxS": max(1, int(raw_limits.get("maxS", 5))),
		"maxE": max(1, int(raw_limits.get("maxE", 5))),
		"maxTotal": max(3, int(raw_limits.get("maxTotal", 8))),
		"respecEnabled": bool(raw_limits.get("respecEnabled", true)),
		"respecCostHubs": max(0, int(raw_limits.get("respecCostHubs", 0))),
		"respecCostOhcu": max(0, int(raw_limits.get("respecCostOhcu", 0))),
		"respecRefundItems": bool(raw_limits.get("respecRefundItems", false))
	}

func get_effective_slots(extra_slots: Dictionary = {}) -> Dictionary:
	var base = get_base_ship()
	var raw_limits = base.get("slotLimits", {})
	if typeof(raw_limits) != TYPE_DICTIONARY: raw_limits = {}
	var max_w = max(1, int(raw_limits.get("maxW", 5)))
	var max_s = max(1, int(raw_limits.get("maxS", 5)))
	var max_e = max(1, int(raw_limits.get("maxE", 5)))
	var max_total = max(3, int(raw_limits.get("maxTotal", 8)))

	var ew = max(0, int(extra_slots.get("w", 0))) if typeof(extra_slots) == TYPE_DICTIONARY else 0
	var es = max(0, int(extra_slots.get("s", 0))) if typeof(extra_slots) == TYPE_DICTIONARY else 0
	var ee = max(0, int(extra_slots.get("e", 0))) if typeof(extra_slots) == TYPE_DICTIONARY else 0

	ew = min(ew, max(0, max_w - 1))
	es = min(es, max(0, max_s - 1))
	ee = min(ee, max(0, max_e - 1))

	var max_craftable = max(0, max_total - 3)
	var sum_extra = ew + es + ee
	if sum_extra > max_craftable:
		var excess = sum_extra - max_craftable
		var re = min(ee, excess); ee -= re; excess -= re
		var rs = min(es, excess); es -= rs; excess -= rs
		var rw = min(ew, excess); ew -= rw

	return { "w": 1 + ew, "s": 1 + es, "e": 1 + ee, "x": 1 }

func _normalize_inherited_ships():
	if not (SHIP_MODELS is Array) or SHIP_MODELS.is_empty(): return
	var base = get_base_ship()
	var base_slots = base.get("slots", { "w": 1, "s": 1, "e": 1, "x": 1 })
	var base_limits = base.get("slotLimits", { "maxW": 5, "maxS": 5, "maxE": 5, "maxTotal": 8 })
	for i in range(SHIP_MODELS.size()):
		var s = SHIP_MODELS[i]
		if typeof(s) != TYPE_DICTIONARY: continue
		s["slots"] = base_slots.duplicate() if typeof(base_slots) == TYPE_DICTIONARY else { "w": 1, "s": 1, "e": 1, "x": 1 }
		s["slotLimits"] = base_limits.duplicate() if typeof(base_limits) == TYPE_DICTIONARY else { "maxW": 5, "maxS": 5, "maxE": 5, "maxTotal": 8 }
		if int(s.get("id", -1)) != int(base.get("id", 1)):
			s["isBase"] = false
			s["inheritsBase"] = true
			s["hp"] = base.get("hp", 0)
			s["shield"] = base.get("shield", 0)
			s["speed"] = base.get("speed", 0)
			s["vision"] = base.get("vision", 0)
			s["baseDmg"] = base.get("baseDmg", 0)
		else:
			s["isBase"] = true

var SHOP_ITEMS = {
	"ammo": {},
	"weapons": [],
	"shields": [],
	"engines": [],
	"extras": []
}

var ENEMY_MODELS = {}

var AMMO_MULTIPLIERS = {}

var SKILLS_DATA = {}

func is_safe_zone(zone_id = null) -> bool:
	var z_val = zone_id
	if z_val == null:
		var p_node = get_tree().get_first_node_in_group("player")
		if is_instance_valid(p_node) and "current_zone" in p_node:
			z_val = p_node.current_zone
		else:
			z_val = 1
	if z_val is String:
		if z_val.begins_with("extract_") or z_val.begins_with("dungeon"):
			return false
	var z_int = int(z_val)
	var z_str = str(z_int)
	var map_cfg = MAPS_CONFIG.get(z_str, {}) if (MAPS_CONFIG is Dictionary) else {}
	if map_cfg is Dictionary and map_cfg.has("pvpMode") and str(map_cfg["pvpMode"]) != "":
		return str(map_cfg["pvpMode"]) == "safe_zone"
	var lobby_id = 1
	if FULL_CONFIG is Dictionary and FULL_CONFIG.has("pilotConfig") and FULL_CONFIG.pilotConfig is Dictionary:
		lobby_id = int(FULL_CONFIG.pilotConfig.get("startingMapId", 1))
	return z_int == lobby_id

func get_skill_display_name(skill_key: String) -> String:
	var raw: String = skill_key.strip_edges()
	if raw == "":
		return ""
	var clean_u: String = raw.to_upper().replace("Ó", "O").replace("É", "E").replace("Í", "I").replace("Á", "A").replace("Ú", "U").replace("Ü", "U")
	if SKILLS_DATA is Dictionary:
		if SKILLS_DATA.has(raw) and typeof(SKILLS_DATA[raw]) == TYPE_DICTIONARY:
			return str(SKILLS_DATA[raw].get("name", SKILLS_DATA[raw].get("label", raw)))
		for k in SKILLS_DATA.keys():
			var sk_cfg = SKILLS_DATA[k]
			if typeof(sk_cfg) != TYPE_DICTIONARY:
				continue
			var k_u: String = str(k).to_upper().strip_edges().replace("Ó", "O").replace("É", "E").replace("Í", "I").replace("Á", "A").replace("Ú", "U").replace("Ü", "U")
			if k_u == clean_u or str(sk_cfg.get("id", "")).to_upper() == clean_u:
				return str(sk_cfg.get("name", sk_cfg.get("label", str(k))))
			if clean_u == "REFLECT" and "REFLECT" in k_u:
				return str(sk_cfg.get("name", sk_cfg.get("label", str(k))))
	return raw


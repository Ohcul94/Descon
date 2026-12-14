extends Node

# Constants.gd (v255.20 - REESTRUCTURACIÓN TOTAL DE ENTIDADES Y IDS)
# Mapa de IDs normalizado: 1-99 Enemigos Regulares, 100+ Bosses.

func _ready():
	if NetworkManager:
		if not NetworkManager.admin_config_updated.is_connected(_on_config_updated):
			NetworkManager.admin_config_updated.connect(_on_config_updated)
		if not NetworkManager.config_updated.is_connected(_on_config_updated):
			NetworkManager.config_updated.connect(_on_config_updated)

var FULL_CONFIG = {}
var MARKET_CONFIG = {} # v500.0: Casa de Subastas (recibe config.marketConfig del servidor)
var MECHANICS_LIB: Dictionary = {}
var MOVEMENT_LIB: Dictionary = {}
var DEFENSE_LIB: Dictionary = {}
var BASIC_ATTACKS_CONFIG: Dictionary = {}
var TUTORIAL_CONFIG: Dictionary = {}

func _on_config_updated(config):
	if typeof(config) != TYPE_DICTIONARY: return
	FULL_CONFIG = config
	
	if config.has("shipModels"):
		SHIP_MODELS = config.shipModels
		_normalize_inherited_ships()
	if config.has("enemyModels"): ENEMY_MODELS = config.enemyModels
	if config.has("shopItems"): SHOP_ITEMS = config.shopItems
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
	
	print("[CONSTANTS] Configuración sincronizada con el servidor.")
	var vfx_sys = get_node_or_null("/root/VFXSystem")
	if vfx_sys and vfx_sys.has_method("sync_mechanics_from_config"):
		vfx_sys.sync_mechanics_from_config(config)

var GAME_CONFIG = {
	"worldSize": 10000.0,
	"version": "2.5.5-Elite"
}

var MAPS_CONFIG = {
	"1": { "name": "Loby", "pvpMode": "safe_zone", "desc": "Zona segura de reunión y comercio.", "color": "#ffffff", "warpCost": 0, "minLevel": 1, "minX": -9600.0, "minY": -6788.225, "width": 22400.0, "height": 15839.192, "music": { "enabled": true, "path": "res://Sonido/musica/Descond.mp3", "volumePercent": 60 } },
	"2": { "name": "Mapa 2", "desc": "Zona de entrenamiento básico y recolección.", "color": "#00ff00", "warpCost": 0, "minLevel": 1, "minX": -12800.0, "minY": -4525.483, "width": 28800.0, "height": 18101.934 },
	"3": { "name": "Mapa 3", "desc": "Sector hostil con recursos de nivel medio.", "color": "#ffff00", "warpCost": 10, "minLevel": 5, "minX": -6400.0, "minY": -6788.225, "width": 16000.0, "height": 15839.192 },
	"4": { "name": "Mapa 4", "desc": "Nebulosa densa con piratas espaciales.", "color": "#ffaa00", "warpCost": 25, "minLevel": 10, "minX": -6400.0, "minY": -4525.483, "width": 16000.0, "height": 13576.45 },
	"5": { "name": "Mapa 5", "desc": "Zona de asteroides inestables.", "color": "#ff5500", "warpCost": 50, "minLevel": 15, "minX": 0.0, "minY": 0.0, "width": 9600.0, "height": 11313.709 },
	"6": { "name": "Mapa 6", "desc": "Borde exterior: Peligro extremo.", "color": "#ff0000", "warpCost": 100, "minLevel": 20, "minX": 0.0, "minY": 0.0, "width": 10000.0, "height": 10000.0 },
	"7": { "name": "Mapa 7", "desc": "Sector de invasión: Hordas detectadas.", "color": "#aa0000", "warpCost": 200, "minLevel": 25, "minX": 0.0, "minY": 0.0, "width": 10000.0, "height": 10000.0 },
	"8": { "name": "Mapa 8", "desc": "Guarida de Jefes: Requiere escolta.", "color": "#550000", "warpCost": 500, "minLevel": 30, "minX": 0.0, "minY": 0.0, "width": 10000.0, "height": 10000.0 },
	"9": { "name": "Arena PVP", "desc": "Zona de combate táctico y enfrentamiento por equipos. Destruye el nexo enemigo.", "color": "#aa00ff", "warpCost": 0, "minLevel": 1, "minX": 0.0, "minY": 0.0, "width": 10000.0, "height": 10000.0 },
	"10": { "name": "Zona de Extracción", "desc": "Sector Prohibido: Alta radiación y presencia de la flota oscura. Solo para misiones de extracción.", "color": "#ff0055", "warpCost": 50, "minLevel": 10, "minX": 0.0, "minY": 0.0, "width": 20000.0, "height": 20000.0 },
	"11": { "name": "Defensa del Altar", "desc": "Protege el Altar Sagrado del ataque de las oleadas de naves enemigas.", "color": "#ff00aa", "warpCost": 100, "minLevel": 10, "minX": 0.0, "minY": 0.0, "width": 10000.0, "height": 10000.0 },
}

var HORDES_CONFIG = {
	"active": true,
	"currentWaveIndex": 0,
	"map": 7,
	"timeBetweenWaves": 5,
	"waves": [
		{ "enemies": [ { "count": 3, "type": "1" } ], "name": "Fase 1: Reconocimiento", "rewardMultiplier": 1 },
		{ "enemies": [ { "count": 5, "type": "1" }, { "count": 3, "type": "2" }, { "count": 5, "type": "5" } ], "name": "Fase 2: Asalto", "rewardMultiplier": 1.5 },
		{ "enemies": [ { "count": 8, "type": "3" }, { "count": 4, "type": "7" }, { "count": 2, "type": "8" } ], "name": "Fase 3: Incursión Pesada", "rewardMultiplier": 2 },
		{ "enemies": [ { "count": 10, "type": "4" }, { "count": 5, "type": "6" }, { "count": 1, "type": "101" } ], "name": "Fase 4: El Gran Juicio", "rewardMultiplier": 3 }
	]
}

var SHIP_MODELS = [
	{ "id": 1, "isBase": true, "name": "Roncorrorincus 1", "hp": 3000, "shield": 1000, "speed": 250, "baseDmg": 5, "slots": { "e": 1, "s": 1, "w": 1, "x": 1 }, "slotLimits": { "maxW": 5, "maxS": 5, "maxE": 5, "maxTotal": 8 }, "prices": { "hubs": 0, "ohcu": 0 }, "vision": 1300 },
	{ "id": 2, "isBase": false, "inheritsBase": true, "name": "Vulture-G2", "prices": { "hubs": 10000, "ohcu": 1000 } },
	{ "id": 3, "isBase": false, "inheritsBase": true, "name": "Falcon-A3", "prices": { "hubs": 20000, "ohcu": 2000 } },
	{ "id": 4, "isBase": false, "inheritsBase": true, "name": "Titan-S4", "prices": { "hubs": 30000, "ohcu": 3000 } },
	{ "id": 5, "isBase": false, "inheritsBase": true, "name": "Wraith-X5", "prices": { "hubs": 0, "ohcu": 6000 } },
	{ "id": 6, "isBase": false, "inheritsBase": true, "name": "Galactus-Z6", "prices": { "hubs": 0, "ohcu": 10000 } }
]

func get_base_ship() -> Dictionary:
	if not (SHIP_MODELS is Array) or SHIP_MODELS.is_empty():
		return { "id": 1, "isBase": true, "name": "Nave Básica", "hp": 3000, "shield": 1000, "speed": 250, "baseDmg": 100, "vision": 1300, "slots": { "w": 1, "s": 1, "e": 1, "x": 1 }, "slotLimits": { "maxW": 5, "maxS": 5, "maxE": 5, "maxTotal": 8 } }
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
		"respecCostHubs": max(0, int(raw_limits.get("respecCostHubs", 50000))),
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
	var base_slots = { "w": 1, "s": 1, "e": 1, "x": 1 }
	var base_limits = base.get("slotLimits", { "maxW": 5, "maxS": 5, "maxE": 5, "maxTotal": 8 })
	for i in range(SHIP_MODELS.size()):
		var s = SHIP_MODELS[i]
		if typeof(s) != TYPE_DICTIONARY: continue
		s["slots"] = base_slots.duplicate()
		s["slotLimits"] = base_limits.duplicate() if typeof(base_limits) == TYPE_DICTIONARY else { "maxW": 5, "maxS": 5, "maxE": 5, "maxTotal": 8 }
		if int(s.get("id", -1)) != int(base.get("id", 1)):
			s["isBase"] = false
			s["inheritsBase"] = true
			s["hp"] = base.get("hp", 3000)
			s["shield"] = base.get("shield", 1000)
			s["speed"] = base.get("speed", 250)
			s["vision"] = base.get("vision", 1300)
			s["baseDmg"] = base.get("baseDmg", 100)
		else:
			s["isBase"] = true

var SHOP_ITEMS = {
	"ammo": {
		"laser": [
			{ "id": "am_l1", "name": "Láser", "prices": { "hubs": 1000, "ohcu": 10 }, "range": 500, "icon": "res://assets/Municiones/Iconos/laser/Laser.png", "sound": "res://Sonido/sfx/Disparos/Lasers/laser_nuevo.ogg", "soundVolumePercent": 42, "soundMaxDist": 1000 }
		],
		"mine": [
			{ "id": "am_n1", "name": "Mina", "prices": { "hubs": 10000, "ohcu": 1 }, "range": 1100, "bulletSpeed": 1200, "explosionRadius": 150, "lifetimeMs": 10000, "deceleration": 2.0, "icon": "res://assets/Municiones/Iconos/mine/Mine.png", "sound": "res://Sonido/sfx/Disparos/Minas/mina_nueva.ogg", "soundVolumePercent": 45, "soundMaxDist": 1000 }
		],
		"missile": [
			{ "id": "am_m1", "name": "Misil", "prices": { "hubs": 5000, "ohcu": 1 }, "range": 800, "icon": "res://assets/Municiones/Iconos/missile/Missile.png", "sound": "res://Sonido/sfx/Disparos/Misiles/misil_nuevo.ogg", "soundVolumePercent": 45, "soundMaxDist": 1100 }
		],
		"electron": [
			{ "id": "am_el1", "name": "Electrón", "prices": { "hubs": 4000, "ohcu": 5 }, "range": 500, "bulletSpeed": 600, "explosionRadius": 100, "icon": "res://assets/Municiones/Iconos/electron/Electron.png", "sound": "res://Sonido/sfx/Disparos/Electron/electron_disparo.ogg", "soundVolumePercent": 45, "soundMaxDist": 1050 }
		],
		"siphon": [
			{ "id": "am_s1", "name": "Vampire Beam", "prices": { "hubs": 3000, "ohcu": 3 }, "range": 600, "bulletSpeed": 1200, "icon": "res://assets/Municiones/Iconos/siphon/Siphon.png", "sound": "res://Sonido/sfx/Disparos/Siphon/siphon_disparo.ogg", "soundVolumePercent": 45, "soundMaxDist": 1050 }
		],
		"emp": [
			{ "id": "am_e1", "name": "EMP Pulse", "prices": { "hubs": 4000, "ohcu": 4 }, "range": 500, "bulletSpeed": 800, "icon": "res://assets/Municiones/Iconos/emp/Emp.png", "sound": "res://Sonido/sfx/Disparos/EMP/emp_disparo.ogg", "soundVolumePercent": 48, "soundMaxDist": 1100 }
		],
		"melee": [
			{ "id": "am_mel1", "name": "Melee", "prices": { "hubs": 2000, "ohcu": 2 }, "range": 200, "icon": "res://assets/Municiones/Iconos/melee/Melee.png", "sound": "res://Sonido/sfx/Disparos/Melee/melee_disparo.ogg", "soundVolumePercent": 45, "soundMaxDist": 1000 }
		],
		"heal": [
			{ "id": "am_h1", "name": "Curativa", "prices": { "hubs": 3000, "ohcu": 3 }, "range": 600, "icon": "res://assets/Municiones/Iconos/heal/Heal.png", "sound": "res://Sonido/sfx/Disparos/Heal/heal_disparo.ogg", "soundVolumePercent": 45, "soundMaxDist": 1000 }
		]
	},
	"weapons": [
		{ "id": "las1", "name": "Láser LF-1", "desc": "Láser básico.", "base": 100, "icon": "res://assets/Armas/Arma1/Arma1.png", "prices": { "hubs": 10000, "ohcu": 10 } },
		{ "id": "las2", "name": "Láser LF-2", "desc": "Mejora en potencia.", "base": 250, "icon": "res://assets/Armas/Arma2/Arma2.png", "prices": { "hubs": 50000, "ohcu": 50 } },
		{ "id": "las3", "name": "Láser LF-3", "desc": "Estándar militar.", "base": 600, "icon": "res://assets/Armas/Arma3/Arma3.png", "prices": { "hubs": 200000, "ohcu": 200 } },
		{ "id": "las4", "name": "Láser LF-4", "desc": "Vanguardia tecnológica.", "base": 1500, "icon": "res://assets/Armas/Arma4/Arma4.png", "prices": { "hubs": 1000000, "ohcu": 1000 } },
		{ "id": "las5", "name": "Láser Prometheus", "desc": "Poder solar concentrado.", "base": 5000, "icon": "res://assets/Armas/Arma5/Arma5.png", "prices": { "hubs": 0, "ohcu": 5000 }, "premium": true },
		{ "id": "las6", "name": "Cañón Hyper", "desc": "Disruptor de materia.", "base": 15000, "icon": "res://assets/Armas/Arma6/Arma6.png", "prices": { "hubs": 0, "ohcu": 15000 }, "premium": true }
	],
	"shields": [
		{ "id": "sh1", "name": "Escudo S1", "desc": "Protección básica.", "base": 1000, "icon": "res://assets/Escudos/Escudo1/Escudo1.png", "prices": { "hubs": 10000, "ohcu": 10 } },
		{ "id": "sh2", "name": "Escudo S2", "desc": "Reforzado con titanio.", "base": 5000, "icon": "res://assets/Escudos/Escudo2/Escudo2.png", "prices": { "hubs": 100000, "ohcu": 100 } },
		{ "id": "sh3", "name": "Escudo SG3", "desc": "Campo gravitacional.", "base": 15000, "icon": "res://assets/Escudos/Escudo3/Escudo3.png", "prices": { "hubs": 500000, "ohcu": 500 } },
		{ "id": "sh4", "name": "Escudo NX", "desc": "Reparación por nanobots.", "base": 40000, "icon": "res://assets/Escudos/Escudo4/Escudo4.png", "prices": { "hubs": 2000000, "ohcu": 2000 } },
		{ "id": "sh5", "name": "Escudo Fusion", "desc": "Tecnología alienígena.", "base": 100000, "icon": "res://assets/Escudos/Escudo5/Escudo5.png", "prices": { "hubs": 0, "ohcu": 10000 }, "premium": true },
		{ "id": "sh6", "name": "Generador Z+", "desc": "Casi invulnerable.", "base": 250000, "icon": "res://assets/Escudos/Escudo6/Escudo6.png", "prices": { "hubs": 0, "ohcu": 25000 }, "premium": true }
	],
	"engines": [
		{ "id": "en1", "name": "Motor M1", "desc": "Propulsión química.", "base": 20, "icon": "res://assets/Motores/Motor1/Motor1.png", "prices": { "hubs": 5000, "ohcu": 5 } },
		{ "id": "en2", "name": "Motor M2", "desc": "Estándar iónico.", "base": 50, "icon": "res://assets/Motores/Motor2/Motor2.png", "prices": { "hubs": 50000, "ohcu": 50 } },
		{ "id": "en3", "name": "Motor M3", "desc": "Núcleo de plasma.", "base": 100, "icon": "res://assets/Motores/Motor3/Motor3.png", "prices": { "hubs": 300000, "ohcu": 300 } }
	],
	"extras": [
		{ "id": "ext1", "name": "CPU de Salto", "desc": "Optimiza el salto hiperespacial.", "prices": { "hubs": 50000, "ohcu": 50 } },
		{ "id": "ext2", "name": "Radar Táctico", "desc": "Mayor alcance de escaneo.", "prices": { "hubs": 100000, "ohcu": 100 } }
	]
}

var ENEMY_MODELS = {
	"1": { "name": "Enemigo 1", "hp": 500, "shield": 100, "rewardHubs": 100, "rewardOhcu": 1, "rewardExp": 150 },
	"2": { "name": "Enemigo 2", "hp": 800, "shield": 300, "rewardHubs": 200, "rewardOhcu": 2, "rewardExp": 200 },
	"3": { "name": "Enemigo 3", "hp": 1200, "shield": 600, "rewardHubs": 350, "rewardOhcu": 3, "rewardExp": 300 },
	"4": { "name": "Enemigo 4", "hp": 8000, "shield": 4500, "rewardHubs": 3500, "rewardOhcu": 35, "rewardExp": 1500 },
	"5": { "name": "Enemigo 5", "hp": 1500, "shield": 800, "rewardHubs": 500, "rewardOhcu": 5, "rewardExp": 400 },
	"6": { "name": "Enemigo 6", "hp": 15000, "shield": 5000, "rewardHubs": 5000, "rewardOhcu": 50, "rewardExp": 250 },
	"7": { "name": "Enemigo 7", "hp": 3000, "shield": 1500, "rewardHubs": 1000, "rewardOhcu": 10, "rewardExp": 600 },
	"8": { "name": "Enemigo 8", "hp": 5000, "shield": 3000, "rewardHubs": 2500, "rewardOhcu": 25, "rewardExp": 1200 },
	"9": { "name": "Enemigo 9", "hp": 9000, "shield": 4000, "rewardHubs": 3800, "rewardOhcu": 38, "rewardExp": 1800 },
	"10": { "name": "Enemigo 10", "hp": 11000, "shield": 5500, "rewardHubs": 4200, "rewardOhcu": 42, "rewardExp": 2200 },
	"11": { "name": "Enemigo 11", "hp": 13000, "shield": 6500, "rewardHubs": 4800, "rewardOhcu": 48, "rewardExp": 2800 },
	"14": { "name": "Enemigo 14", "hp": 16000, "shield": 8000, "rewardHubs": 5500, "rewardOhcu": 55, "rewardExp": 3000, "assetPath": "res://assets/Enemigos/3D/Enemigo14/Enemigo14.glb", "icon": "", "rotX": 0, "rotY": 90, "rotZ": 0, "scale": 2.0 },
	"15": { "name": "Enemigo 15", "hp": 20000, "shield": 10000, "rewardHubs": 6500, "rewardOhcu": 65, "rewardExp": 3500, "assetPath": "res://assets/Enemigos/3D/Enemigo15/Enemigo15.glb", "icon": "", "rotX": 0, "rotY": 90, "rotZ": 0, "scale": 2.0 },
	
	"101": { "name": "Lord Titán", "hp": 100000, "shield": 50000, "rewardHubs": 50000, "rewardOhcu": 500, "rewardExp": 10000, "isBoss": true },
	"102": { "name": "Ancient Titán", "hp": 200000, "shield": 100000, "rewardHubs": 0, "rewardOhcu": 1000, "rewardExp": 25000, "isBoss": true },
	"103": { "name": "Mechanic Boss", "hp": 150000, "shield": 75000, "rewardHubs": 200000, "rewardOhcu": 2000, "rewardExp": 50000, "isBoss": true },
	"104": { "name": "Stellar Guardian", "hp": 300000, "shield": 150000, "rewardHubs": 500000, "rewardOhcu": 5000, "rewardExp": 100000, "isBoss": true, "assetPath": "res://assets/Enemigos/3D/Bosses/Boss4/Animaciones/AnimacionesBoss4.glb", "icon": "res://assets/Enemigos/2D/Bosses/Boss4/Boss4.png", "rotX": 0, "rotY": 180, "rotZ": 0, "scale": 6.0, "posY": 0.1, "animIdle": "1", "animRun": "5", "animAttack": "4", "animDie": "3" },
	"105": { "name": "Titán Carmesí", "hp": 400000, "shield": 200000, "rewardHubs": 750000, "rewardOhcu": 7500, "rewardExp": 150000, "isBoss": true, "assetPath": "res://assets/Enemigos/3D/Bosses/Boss5/Animaciones/AnimacionesBoss5.glb", "icon": "res://assets/Enemigos/2D/Bosses/Boss5/Boss5.png", "rotX": 0, "rotY": -90, "rotZ": 0, "scale": 6.0, "animIdle": "1", "animRun": "5", "animAttack": "4", "animDie": "3" },
	"106": { "name": "Dragón Demoníaco", "hp": 500000, "shield": 250000, "rewardHubs": 1000000, "rewardOhcu": 10000, "rewardExp": 200000, "isBoss": true, "assetPath": "res://assets/Enemigos/3D/Bosses/Boss6/Animaciones/AnimacionesBoss6.glb", "icon": "res://assets/Enemigos/2D/Bosses/Boss6/Boss6.png", "rotX": 0, "rotY": -90, "rotZ": 0, "scale": 6.0, "animIdle": "1", "animRun": "5", "animAttack": "4", "animDie": "3" },
	"107": { "name": "Dragón Cromático", "hp": 600000, "shield": 300000, "rewardHubs": 1250000, "rewardOhcu": 12500, "rewardExp": 250000, "isBoss": true, "assetPath": "res://assets/Enemigos/3D/Bosses/Boss7/Animaciones/AnimacionesBoss7.glb", "icon": "res://assets/Enemigos/2D/Bosses/Boss7/Boss7.png", "rotX": 0, "rotY": -90, "rotZ": 0, "scale": 6.0, "animIdle": "1", "animRun": "5", "animAttack": "4", "animDie": "3" },
	"110": { "name": "Araña Robótica", "hp": 350000, "shield": 150000, "rewardHubs": 500000, "rewardOhcu": 5000, "rewardExp": 100000, "isBoss": true, "assetPath": "res://assets/Enemigos/3D/Bosses/Boss10/ArañaRobotica.glb", "icon": "res://assets/Enemigos/2D/Bosses/Boss10/Boss10.png", "rotX": 0, "rotY": 0, "rotZ": 0, "scale": 1.8, "animIdle": "Salto", "animRun": "Caminar", "animAttack": "Mordida", "animDie": "Salto" }
}

var AMMO_MULTIPLIERS = {
	"laser": [1],
	"missile": [2],
	"mine": [3],
	"melee": [3],
	"heal": [0.5],
	"siphon": [0.7],
	"emp": [0.5],
	"electron": [0.4]
}

var SKILLS_DATA = {
	"ESCUDO CELULAR": { "id": "SK-DEF-01", "type": "Defensa", "aimType": 1, "desc": "Inyecta plasma en los generadores para restaurar el escudo.", "amount": 600, "cd": 5000.0, "range": 500, "canTargetOthers": true, "targetFilters": { "allies": true, "enemies": false, "bosses": false, "players": true }, "sound": "res://Sonido/sfx/Habilidades/escudo_celular.ogg", "soundVolumePercent": 50, "soundMaxDist": 1400 },
	"AUTO-REPARACIÓN": { "id": "SK-HEAL-01", "type": "Curación", "desc": "Drones de reparación restauran la integridad del casco.", "amount": 400, "cd": 5000.0, "range": 500, "canTargetOthers": true, "targetFilters": { "allies": true, "enemies": false, "bosses": false, "players": true }, "sound": "res://Sonido/sfx/Habilidades/auto_reparacion.ogg", "soundVolumePercent": 50, "soundMaxDist": 1400 },
	"NANO-REGENERACIÓN": { "id": "SK-HEAL-02", "type": "Curación", "desc": "Inyecta nanobots que reparan el casco de forma continua.", "amount": 300, "cd": 12000.0, "range": 0, "canTargetOthers": true, "targetFilters": { "allies": true, "enemies": false, "bosses": false, "players": true }, "sound": "res://Sonido/sfx/Habilidades/nano_regeneracion.ogg", "soundVolumePercent": 50, "soundMaxDist": 1400 },
	"REGENERACIÓN ALFA": { "id": "SK-HEAL-03", "type": "Curación", "desc": "Un pulso de alta energía que deposita un núcleo en el suelo para restaurar 1500 HP de casco al recogerlo.", "amount": 1500, "cd": 20000.0, "range": 600, "duration": 60000.0, "radius": 100.0, "canTargetOthers": false, "targetFilters": { "allies": true, "enemies": false, "bosses": false, "players": true }, "sound": "res://Sonido/sfx/Habilidades/regeneracion_alfa.ogg", "soundVolumePercent": 50, "soundMaxDist": 1450 },
	"VÍNCULO VITAL": { "id": "SK-HEAL-04", "type": "Curación", "desc": "Enlaza un rayo curativo continuo a un aliado que restaura HP periódicamente. El lazo se corta si se alejan demasiado.", "amount": 250, "cd": 15000.0, "range": 350, "duration": 10000.0, "breakRange": 500.0, "tickInterval": 1000.0, "canTargetOthers": true, "targetFilters": { "allies": true, "enemies": false, "bosses": false, "players": true }, "sound": "res://Sonido/sfx/Habilidades/vinculo_vital.ogg", "soundVolumePercent": 50, "soundMaxDist": 1400 },
	"TURBO-IMPULSO": { "id": "SK-UTIL-01", "type": "Utilidad", "desc": "Acelera progresivamente los motores hasta alcanzar una velocidad extra máxima y luego desciende de forma gradual.", "speed": 280, "startSpeed": 0, "rampUpMs": 1500, "holdMaxMs": 500, "rampDownMs": 2000, "speedCurve": "smooth", "duration": 4000, "cd": 12000.0, "range": 0, "canTargetOthers": true, "targetFilters": { "allies": true, "enemies": false, "bosses": false, "players": true }, "sound": "res://Sonido/sfx/Habilidades/turbo_impulso.ogg", "soundVolumePercent": 50, "soundMaxDist": 1400 },
	"HYPER-DASH": { "id": "SK-UTIL-02", "name": "HIPER-IMPULSO", "type": "Utilidad", "desc": "Propulsión instantánea que otorga un aumento de velocidad constante durante un breve instante.", "speed": 500, "duration": 600, "cd": 12000.0, "range": 500, "canTargetOthers": false, "sound": "res://Sonido/sfx/Habilidades/hyper_dash.ogg", "soundVolumePercent": 50, "soundMaxDist": 1400 },
	"INVULNERABILIDAD": { "id": "SK-UTIL-03", "name": "INVULNERABILIDAD", "type": "Utilidad", "desc": "Te vuelve inmune a todo daño durante 2 segundos.", "duration": 2.0, "cd": 30000.0, "range": 0, "canTargetOthers": false, "sound": "res://Sonido/sfx/Habilidades/invulnerabilidad.ogg", "soundVolumePercent": 55, "soundMaxDist": 1500 },
	"BLINK": { "id": "SK-UTIL-04", "name": "DESTELLO", "type": "Utilidad", "aimType": 0, "desc": "Teletransportación instantánea al punto seleccionado.", "range": 450, "cd": 15000.0, "canTargetOthers": false, "sound": "res://Sonido/sfx/Habilidades/blink.ogg", "soundVolumePercent": 50, "soundMaxDist": 1400 },
	"REFLECT-OMEGA": { "id": "SK-ATK-01", "name": "REFLEJO OMEGA", "type": "Ataque", "aimType": 1, "desc": "Crea un campo de resonancia que refleja daño hostil.", "reflect_mult": 1.5, "amount": 500, "cd": 5000.0, "range": 500, "duration": 3000, "canTargetOthers": true, "targetFilters": { "allies": true, "enemies": false, "bosses": false, "players": true }, "sound": "res://Sonido/sfx/Habilidades/reflect_omega.ogg", "soundVolumePercent": 50, "soundMaxDist": 1450 },
	"REFLECT": { "id": "SK-ATK-01", "name": "REFLEJO OMEGA", "type": "Ataque", "aimType": 1, "desc": "Crea un campo de resonancia que refleja daño hostil.", "reflect_mult": 1.5, "amount": 500, "cd": 5000.0, "range": 500, "duration": 3000, "canTargetOthers": true, "targetFilters": { "allies": true, "enemies": false, "bosses": false, "players": true }, "sound": "res://Sonido/sfx/Habilidades/reflect_omega.ogg", "soundVolumePercent": 50, "soundMaxDist": 1450 },
	"ESFERA DE TERROR": { "id": "SK-ATK-02", "name": "ESFERA DE TERROR", "type": "Ataque", "desc": "Lanza una esfera de energía oscura que daña y aterroriza al objetivo.", "amount": 1, "duration": 1000, "cd": 10000.0, "range": 800, "radius": 150, "canTargetOthers": false, "sound": "res://Sonido/sfx/Habilidades/esfera_de_terror.ogg", "soundVolumePercent": 55, "soundMaxDist": 1500 },
	"SMOKE-BOMB": { "id": "SK-DEF-03", "name": "BOMBA DE HUMO", "type": "Defensa", "desc": "Lanza una bomba de humo que silencia y ciega a los enemigos en el área.", "duration": 6, "radius": 180, "cd": 12000.0, "range": 0, "amount": 1, "canTargetOthers": false, "sound": "res://Sonido/sfx/Habilidades/smoke_bomb.ogg", "soundVolumePercent": 50, "soundMaxDist": 1450 },
	"STEALTH": { "id": "SK-UTIL-05", "name": "INVISIBILIDAD", "type": "Utilidad", "desc": "Te vuelve invisible para enemigos y jugadores fuera de tu grupo.", "duration": 8, "cd": 25000.0, "range": 0, "canTargetOthers": false, "sound": "res://Sonido/sfx/Habilidades/stealth.ogg", "soundVolumePercent": 50, "soundMaxDist": 1200 },
	"FROST-TRAIL": { "id": "SK-DEF-04", "name": "CAMINO DE HIELO", "type": "Defensa", "desc": "Deja un rastro de escarcha que ralentiza a los enemigos.", "duration": 6, "slow_amount": 0.5, "radius": 120, "cd": 18000.0, "range": 0, "canTargetOthers": false, "sound": "res://Sonido/sfx/Habilidades/frost_trail.ogg", "soundVolumePercent": 50, "soundMaxDist": 1400 },
	"BARRERA DE VIENTO": { "id": "SK-DEF-05", "name": "BARRERA DE VIENTO", "type": "Defensa", "desc": "Crea una barrera de viento que repele a los objetivos seleccionados.", "duration": 6, "width": 150, "cd": 20000.0, "range": 400, "canTargetOthers": false, "targetFilters": { "allies": false, "enemies": true, "bosses": false, "players": false, "blockProjectiles": false }, "sound": "res://Sonido/sfx/Habilidades/barrera_de_viento.ogg", "soundVolumePercent": 50, "soundMaxDist": 1450 },
	"BALIZA DE CURACION": { "id": "SK-HEAL-05", "name": "BALIZA DE CURACIÓN", "type": "Curación", "aimType": 2, "desc": "Despliega una baliza que emite ondas de curación periódicas a los aliados cercanos.", "duration": 8000.0, "pulse_interval": 1500.0, "heal_amount": 250, "cd": 18000.0, "range": 500, "radius": 200.0, "canTargetOthers": false, "targetFilters": { "allies": true, "enemies": false, "bosses": false, "players": true }, "sound": "res://Sonido/sfx/Habilidades/baliza_de_curacion.ogg", "soundVolumePercent": 50, "soundMaxDist": 1450 },
	"PROVOCACION": { "id": "SK-DEF-06", "name": "PROVOCACIÓN", "type": "Defensa", "desc": "Provoca a todos los enemigos en el área elegida, forzándolos a atacarte.", "taunt_duration": 4000.0, "cd": 15000.0, "range": 450, "radius": 220.0, "canTargetOthers": false, "targetFilters": { "allies": false, "enemies": true, "bosses": true, "players": false }, "sound": "res://Sonido/sfx/Habilidades/provocacion.ogg", "soundVolumePercent": 50, "soundMaxDist": 1500 },
	"RESURRECCIÓN": { "id": "SK-UTIL-06", "name": "RESURRECCIÓN", "type": "Utilidad", "aimType": 2, "desc": "Canaliza un haz de energía en el área seleccionada para resucitar a los aliados caídos.", "cd": 45000.0, "range": 500, "radius": 200.0, "revive_hp_pct": 50, "revive_shield_pct": 20, "canTargetOthers": false, "targetFilters": { "allies": true, "enemies": false, "bosses": false, "players": true, "clan": true }, "sound": "res://Sonido/sfx/Habilidades/resurreccion.ogg", "soundVolumePercent": 55, "soundMaxDist": 1600 },
	"HOOKSHOT": { "id": "SK-ATK-03", "name": "GANCHO ABISAL", "type": "Ataque", "aimType": 0, "desc": "Dispara un gancho que viaja hacia el enemigo, dañándolo y arrastrándote hasta él.", "amount": 300, "cd": 12000.0, "range": 600, "speed": 2000, "pull_speed": 1500, "duration": 2000, "canTargetOthers": true, "targetFilters": { "allies": false, "enemies": true, "bosses": true, "players": false, "clan": false, "blockProjectiles": false }, "sound": "res://Sonido/sfx/Habilidades/hookshot.ogg", "soundVolumePercent": 50, "soundMaxDist": 1450 },
	"DIMENSIÓN EXTRAÑA": { "id": "SK-DEF-07", "type": "Defensa", "desc": "Te transporta a una dimensión paralela tenebrosa con estética violeta. Oculta aliados y entorno, permitiendo convocar enemigos desde esa realidad.", "power_value": 5.0, "cd": 30000.0, "range": 500, "duration": 5000.0, "activation": 1000, "targets": { "enemies": true, "bosses": true, "players": false, "allies": false }, "summonConfig": { "canSummon": true, "enemyTypes": [], "maxEnemies": 5 }, "canTargetOthers": false, "sound": "res://Sonido/sfx/Habilidades/dimension_extrana.ogg", "soundVolumePercent": 55, "soundMaxDist": 1600 }
}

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


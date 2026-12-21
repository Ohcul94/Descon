extends Node

# AudioManager.gd (Sound Control v2.0 - SFX Adaptable 2D sin costo de FPS)
# Gestiona música y efectos de sonido con modulación de pitch, anti-fatiga y prioridades.
# v2.0: + Modulación adaptable (pitch_scale + jitter), impactos contextuales (shield/hull/crit/blocked/reflect/heal/siphon/catch/explosion),
#         cadencia de combo en básicos, prioridad de voces y precarga de streams tras sincronización de config.
# v1.10: + SFX por path (res://Sonido/sfx/...) con volumen + maxDist + soporte bus SFX
#        Hybrid: sonido por librería (mechanicsLib) y override por instancia. Skills: skillsData.sound
#        2D posicional: atenuación lineal según distancia al jugador (maxDist).
# v1.05: Música por zona (bucle MP3/OGG/WAV) configurable desde AdminDash > Cartografía

var _sfx_players: Array = []
var _sfx_player_meta: Array = [] # [{ "start_ms": int, "priority": int }]
var _music_player: AudioStreamPlayer = null
var _current_music_path: String = ""
var _current_music_zone: String = ""
var _current_music_volume_percent: float = 100.0

# cache de streams por path {path: AudioStream}
var _sfx_cache: Dictionary = {}
var _sfx_cooldown: Dictionary = {} # anti-spam {cooldown_key: next_allowed_msec}
var _sfx_missing_warned: Dictionary = {} # {path: true} para no spamear warnings de paths inexistentes

const SFX_SPAM_MS: int = 80
const DEFAULT_IMPACT_SOUND: String = "res://Sonido/sfx/Impactos/impacto_base.ogg"
const FALLBACK_IMPACT_SOUND: String = "res://Sonido/sfx/Impactos/impacto_suave_01.mp3"
const DEFAULT_ENEMY_DEATH_SOUND: String = "res://Sonido/sfx/Muerte/enemigo_explosion.ogg"

const IMPACT_HULL_SOUNDS: Array = [
	"res://Sonido/sfx/Impactos/impacto_base.ogg",
	"res://Sonido/sfx/Impactos/impacto_suave_01.mp3",
	"res://Sonido/sfx/Impactos/impacto_suave_02.mp3"
]
const PLAYER_DEATH_SOUND: String = "res://Sonido/sfx/Muerte/player_death.wav"

const UI_CLICK_SOUND: String = "res://Sonido/sfx/UI/ui_click.wav"
const UI_EQUIP_SOUND: String = "res://Sonido/sfx/UI/ui_equip.wav"
const UI_UNEQUIP_SOUND: String = "res://Sonido/sfx/UI/ui_unequip.wav"
const UI_BUY_CRAFT_SOUND: String = "res://Sonido/sfx/UI/ui_buy_craft.wav"
const UI_ERROR_SOUND: String = "res://Sonido/sfx/UI/ui_error.wav"

const LEVEL_UP_SOUND: String = "res://Sonido/sfx/Recompensas/level_up.wav"
const QUEST_COMPLETE_SOUND: String = "res://Sonido/sfx/Recompensas/quest_complete.wav"
const LOOT_OPEN_SOUND: String = "res://Sonido/sfx/Recompensas/loot_open.wav"
const RESOURCE_COLLECT_SOUND: String = "res://Sonido/sfx/Recompensas/resource_collect.wav"
const PORTAL_WARP_SOUND: String = "res://Sonido/sfx/Mecanicas/portal_warp.wav"

const IMPACT_PROFILES: Dictionary = {
	"shield":    { "pitch": 1.20, "jitter": 0.05, "vol_db": -4.0, "max_dist": 1050.0, "cd_ms": 65,  "prio": 2 },
	"hull":      { "pitch": 0.94, "jitter": 0.06, "vol_db": -3.5, "max_dist": 1050.0, "cd_ms": 65,  "prio": 2 },
	"crit":      { "pitch": 1.10, "jitter": 0.04, "vol_db": -1.5, "max_dist": 1150.0, "cd_ms": 55,  "prio": 3 },
	"finisher":  { "pitch": 0.65, "jitter": 0.04, "vol_db": -1.0, "max_dist": 1200.0, "cd_ms": 55,  "prio": 3 },
	"blocked":   { "pitch": 0.68, "jitter": 0.04, "vol_db": -8.0, "max_dist": 900.0,  "cd_ms": 100, "prio": 1 },
	"immune":    { "pitch": 0.68, "jitter": 0.04, "vol_db": -8.0, "max_dist": 900.0,  "cd_ms": 100, "prio": 1 },
	"reflect":   { "pitch": 1.40, "jitter": 0.04, "vol_db": -3.5, "max_dist": 1100.0, "cd_ms": 70,  "prio": 2 },
	"heal":      { "pitch": 1.32, "jitter": 0.04, "vol_db": -7.0, "max_dist": 950.0,  "cd_ms": 90,  "prio": 1 },
	"siphon":    { "pitch": 0.84, "jitter": 0.05, "vol_db": -5.0, "max_dist": 950.0,  "cd_ms": 85,  "prio": 2 },
	"catch":     { "pitch": 1.45, "jitter": 0.03, "vol_db": -5.0, "max_dist": 950.0,  "cd_ms": 60,  "prio": 2 },
	"explosion": { "pitch": 0.74, "jitter": 0.05, "vol_db": -2.0, "max_dist": 1350.0, "cd_ms": 75,  "prio": 3 }
}

func _ready():
	process_mode = Node.PROCESS_MODE_ALWAYS
	if AudioServer.get_bus_count() == 0:
		AudioServer.add_bus()
		AudioServer.set_bus_name(0, "Master")
	# Crear buses por categoría si no existen (todos envían a Master)
	for bus_name in ["Music", "UI", "Skills", "Combat", "Impacts", "Mechanics", "Events", "SFX"]:
		_ensure_bus(bus_name)

	# Pre-pools de reproductores de audio (cada sonido asigna su bus según categoría)
	for i in range(24):
		var p = AudioStreamPlayer.new()
		p.bus = "Combat"
		add_child(p)
		_sfx_players.append(p)
		_sfx_player_meta.append({ "start_ms": 0, "priority": 0 })

	_music_player = AudioStreamPlayer.new()
	_music_player.name = "MusicPlayer"
	_music_player.bus = "Music"
	_music_player.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_music_player)
	call_deferred("apply_settings")

	var nm: Node = get_node_or_null("/root/NetworkManager")
	if is_instance_valid(nm):
		if nm.has_signal("config_updated") and not nm.config_updated.is_connected(_on_config_synced):
			nm.config_updated.connect(_on_config_synced)
		if nm.has_signal("admin_config_updated") and not nm.admin_config_updated.is_connected(_on_config_synced):
			nm.admin_config_updated.connect(_on_config_synced)
		if nm.has_signal("level_up") and not nm.level_up.is_connected(_on_nm_level_up):
			nm.level_up.connect(_on_nm_level_up)
		if nm.has_signal("loot_content") and not nm.loot_content.is_connected(_on_nm_loot_content):
			nm.loot_content.connect(_on_nm_loot_content)
		if nm.has_signal("resource_collected") and not nm.resource_collected.is_connected(_on_nm_resource_collected):
			nm.resource_collected.connect(_on_nm_resource_collected)
		if nm.has_signal("game_notification") and not nm.game_notification.is_connected(_on_nm_game_notification):
			nm.game_notification.connect(_on_nm_game_notification)

	var tree: SceneTree = get_tree()
	if is_instance_valid(tree) and not tree.node_added.is_connected(_on_tree_node_added):
		tree.node_added.connect(_on_tree_node_added)
		call_deferred("_bind_existing_buttons")
	call_deferred("preload_configured_sfx")

func _exit_tree():
	var nm: Node = get_node_or_null("/root/NetworkManager")
	if is_instance_valid(nm):
		if nm.has_signal("config_updated") and nm.config_updated.is_connected(_on_config_synced):
			nm.config_updated.disconnect(_on_config_synced)
		if nm.has_signal("admin_config_updated") and nm.admin_config_updated.is_connected(_on_config_synced):
			nm.admin_config_updated.disconnect(_on_config_synced)
		if nm.has_signal("level_up") and nm.level_up.is_connected(_on_nm_level_up):
			nm.level_up.disconnect(_on_nm_level_up)
		if nm.has_signal("loot_content") and nm.loot_content.is_connected(_on_nm_loot_content):
			nm.loot_content.disconnect(_on_nm_loot_content)
		if nm.has_signal("resource_collected") and nm.resource_collected.is_connected(_on_nm_resource_collected):
			nm.resource_collected.disconnect(_on_nm_resource_collected)
		if nm.has_signal("game_notification") and nm.game_notification.is_connected(_on_nm_game_notification):
			nm.game_notification.disconnect(_on_nm_game_notification)
	var tree: SceneTree = get_tree()
	if is_instance_valid(tree) and tree.node_added.is_connected(_on_tree_node_added):
		tree.node_added.disconnect(_on_tree_node_added)

func _bind_existing_buttons():
	var root: Window = get_tree().root
	if is_instance_valid(root):
		_scan_and_bind_buttons(root)

func _scan_and_bind_buttons(node: Node):
	if node is BaseButton:
		_bind_button(node)
	elif node is TabContainer or node is TabBar:
		_bind_tabs(node)
	for child in node.get_children():
		_scan_and_bind_buttons(child)

func _on_tree_node_added(node: Node):
	if node is BaseButton:
		_bind_button(node)
	elif node is TabContainer or node is TabBar:
		_bind_tabs(node)

func _bind_button(btn: BaseButton):
	if not is_instance_valid(btn):
		return
	if not btn.pressed.is_connected(_on_any_button_pressed):
		btn.pressed.connect(_on_any_button_pressed)

func _bind_tabs(tab_node: Node):
	if not is_instance_valid(tab_node):
		return
	if tab_node.has_signal("tab_clicked") and not tab_node.is_connected("tab_clicked", _on_any_tab_clicked):
		tab_node.connect("tab_clicked", _on_any_tab_clicked)

func _on_any_button_pressed():
	play_ui_click()

func _on_any_tab_clicked(_tab: int):
	play_ui_click()

func _on_nm_level_up(_data = null):
	play_level_up()

func _on_nm_loot_content(_data = null):
	play_loot_open()

func _on_nm_resource_collected(_data = null):
	play_resource_collect()

func _on_nm_game_notification(data: Variant):
	if typeof(data) != TYPE_DICTIONARY:
		return
	var d: Dictionary = data
	var ntype: String = str(d.get("type", "info")).to_lower()
	var msg: String = str(d.get("msg", "")).to_lower()
	if ntype == "error":
		play_ui_error()
	elif "misión" in msg and ("completad" in msg or "recompensa" in msg):
		play_quest_complete()

func _on_config_synced(_cfg = null):
	call_deferred("preload_configured_sfx")

func _ensure_bus(bus_name: String):
	if AudioServer.get_bus_index(bus_name) == -1:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.get_bus_count() - 1, bus_name)
		AudioServer.set_bus_send(AudioServer.get_bus_index(bus_name), "Master")

const AUDIO_BUSES: Array = ["Music", "UI", "Skills", "Combat", "Impacts", "Mechanics", "Events", "SFX"]

func _resolve_bus_category(bus: String, path: String = "", cooldown_key: String = "") -> Dictionary:
	var b_lower: String = bus.strip_edges().to_lower()
	match b_lower:
		"ui":
			return { "bus": "UI", "category": "ui" }
		"skills", "skill":
			return { "bus": "Skills", "category": "skills" }
		"combat", "basic", "ammo":
			return { "bus": "Combat", "category": "combat" }
		"impacts", "impact", "death":
			return { "bus": "Impacts", "category": "impacts" }
		"mechanics", "mechanic":
			return { "bus": "Mechanics", "category": "mechanics" }
		"events", "event", "rewards", "chat":
			return { "bus": "Events", "category": "events" }
		"music":
			return { "bus": "Music", "category": "music" }
		_:
			# Fallback para llamadas legacy que todavía pasan "SFX": clasificar por key o carpeta
			var k_lower: String = cooldown_key.to_lower()
			var p_lower: String = path.to_lower()
			if k_lower.begins_with("ammo_") or k_lower.begins_with("basic_") or "/disparos/" in p_lower or "/basicos/" in p_lower:
				return { "bus": "Combat", "category": "combat" }
			if k_lower.begins_with("skill_") or "/habilidades/" in p_lower:
				return { "bus": "Skills", "category": "skills" }
			if k_lower.begins_with("impact_") or k_lower.contains("death") or "/impactos/" in p_lower or "/muerte/" in p_lower:
				return { "bus": "Impacts", "category": "impacts" }
			if k_lower.begins_with("mech_") or k_lower.begins_with("meteor_") or "/mecanicas/" in p_lower:
				return { "bus": "Mechanics", "category": "mechanics" }
			if k_lower.begins_with("ui_") or "/ui/" in p_lower:
				return { "bus": "UI", "category": "ui" }
			if "/recompensas/" in p_lower or k_lower in ["level_up", "quest_complete", "loot_open", "resource_collect", "portal_warp", "whisper_chime"]:
				return { "bus": "Events", "category": "events" }
			return { "bus": "SFX", "category": "combat" }

# Compat: firma antigua play_sfx(stream, vol, bus) sigue funcionando
func play_sfx(p_stream: Variant, p_vol: float = 0.0, bus: String = "SFX"):
	if typeof(p_stream) == TYPE_STRING:
		# Nuevo: play_sfx("res://Sonido/sfx/xxx.ogg")
		play_sfx_path(str(p_stream), Vector2.INF, p_vol, 1200.0, bus)
		return
	if not p_stream or not (p_stream is AudioStream): return
	var resolved: Dictionary = _resolve_bus_category(bus)
	var cat: String = str(resolved["category"])
	var target_bus: String = str(resolved["bus"])
	var sm = get_node_or_null("/root/SettingsManager")
	if sm and sm.has_method("is_audio_category_muted") and sm.is_audio_category_muted(cat):
		return
	if sm and sm.has_method("get_audio_category_volume") and sm.get_audio_category_volume(cat) <= 0.0:
		return
	for i in range(_sfx_players.size()):
		var p: AudioStreamPlayer = _sfx_players[i]
		if not p.playing:
			p.stream = p_stream
			p.volume_db = clampf(p_vol, -40.0, 6.0)
			p.pitch_scale = 1.0
			p.bus = target_bus
			p.play()
			_sfx_player_meta[i] = { "start_ms": Time.get_ticks_msec(), "priority": 1 }
			return

func play_sfx_path(
	path: String,
	pos: Variant = Vector2.INF,
	extra_vol_db: float = 0.0,
	max_dist: float = 1200.0,
	bus: String = "SFX",
	pitch_scale: float = 1.0,
	pitch_jitter: float = 0.0,
	cooldown_ms: int = SFX_SPAM_MS,
	cooldown_key: String = "",
	priority: int = 1,
	is_remote: bool = false
) -> bool:
	if path.is_empty(): return false
	# anti-spam
	var now: int = Time.get_ticks_msec()
	var cd_k: String = cooldown_key if not cooldown_key.is_empty() else path
	if cooldown_ms > 0 and _sfx_cooldown.has(cd_k) and now < _sfx_cooldown[cd_k]:
		return false
	if cooldown_ms > 0:
		_sfx_cooldown[cd_k] = now + cooldown_ms

	var resolved: Dictionary = _resolve_bus_category(bus, path, cd_k)
	var target_bus: String = str(resolved["bus"])
	var category: String = str(resolved["category"])
	var remote_sound: bool = is_remote or ("_remote_" in cd_k)

	# mute/volumen por categoría (y master + otros jugadores)
	var sm = get_node_or_null("/root/SettingsManager")
	if sm:
		if sm.has_method("is_audio_category_muted"):
			if sm.is_audio_category_muted(category):
				return false
			if remote_sound and sm.is_audio_category_muted("other_players"):
				return false
		elif sm.get("sfx_muted") and sm.sfx_muted:
			return false
		if sm.has_method("get_audio_category_volume"):
			if sm.get_audio_category_volume(category) <= 0.0:
				return false
			if sm.get_audio_category_volume("master") <= 0.0:
				return false
			if remote_sound and sm.get_audio_category_volume("other_players") <= 0.0:
				return false

	var stream: AudioStream = _load_sfx(path)
	if stream == null:
		return false
	# atenuación por distancia si hay posición
	var atten_db: float = 0.0
	if pos is Vector2 and pos != Vector2.INF:
		var listener = _get_listener_pos()
		if listener != Vector2.INF:
			var dist = listener.distance_to(pos)
			if dist > max_dist:
				return false
			# caida lineal: 0db a 0 distancia, -18db a maxDist
			atten_db = -18.0 * (dist / maxf(1.0, max_dist))

	# Multiplicador opcional para sonidos de otros jugadores (habilidades/disparos/impactos remotos)
	var remote_db: float = 0.0
	if remote_sound and sm and sm.has_method("get_audio_category_volume"):
		var other_pct: float = clampf(sm.get_audio_category_volume("other_players"), 0.0, 100.0)
		if other_pct < 100.0:
			remote_db = linear_to_db(maxf(other_pct / 100.0, 0.001))

	# El volumen de cada categoría y Master se aplica en el bus de Godot (actualización en vivo)
	var final_db = clamp(extra_vol_db + atten_db + remote_db, -40.0, 6.0)
	var final_pitch = clamp(pitch_scale * (1.0 + randf_range(-pitch_jitter, pitch_jitter) if pitch_jitter > 0.0 else 1.0), 0.45, 2.2)

	var chosen_idx: int = -1
	for i in range(_sfx_players.size()):
		if not _sfx_players[i].playing:
			chosen_idx = i
			break

	# Si los 24 canales están ocupados, robar el de menor prioridad / más antiguo
	if chosen_idx == -1:
		var best_score: float = INF
		for i in range(_sfx_players.size()):
			var meta: Dictionary = _sfx_player_meta[i]
			var p_prio: int = int(meta.get("priority", 1))
			if p_prio > priority:
				continue
			var age_penalty: float = float(meta.get("start_ms", 0)) * 0.001
			var score: float = float(p_prio) * 1000000.0 + age_penalty
			if score < best_score:
				best_score = score
				chosen_idx = i
		if chosen_idx == -1:
			return false

	var p: AudioStreamPlayer = _sfx_players[chosen_idx]
	p.stream = stream
	p.volume_db = final_db
	p.pitch_scale = final_pitch
	p.bus = target_bus
	p.play()
	_sfx_player_meta[chosen_idx] = { "start_ms": now, "priority": priority }
	return true

func _load_sfx(path: String) -> AudioStream:
	if _sfx_cache.has(path):
		return _sfx_cache[path]
	if _sfx_missing_warned.has(path):
		return null
	# Paths no configurados desde AdminDash o fallbacks legacy ("laser", "ui_click") no deben spamear warnings
	if path.is_empty() or not path.begins_with("res://"):
		_sfx_missing_warned[path] = true
		return null
	if not ResourceLoader.exists(path):
		push_warning("[AUDIO] SFX no existe: " + path)
		_sfx_missing_warned[path] = true
		return null
	var s = load(path)
	if s == null:
		push_warning("[AUDIO] No se pudo cargar SFX: " + path)
		_sfx_missing_warned[path] = true
		return null
	if s is AudioStreamWAV:
		s.loop_mode = AudioStreamWAV.LOOP_DISABLED
	elif s is AudioStreamOggVorbis:
		s.loop = false
	elif s is AudioStreamMP3:
		s.loop = false
	_sfx_cache[path] = s
	return s

func preload_configured_sfx():
	# Precarga única tras sincronizar config para evitar micro-tirones al disparar por primera vez
	for p in IMPACT_HULL_SOUNDS:
		if ResourceLoader.exists(p): _load_sfx(p)
	for p in [DEFAULT_ENEMY_DEATH_SOUND, PLAYER_DEATH_SOUND, UI_CLICK_SOUND, UI_EQUIP_SOUND, UI_UNEQUIP_SOUND, UI_BUY_CRAFT_SOUND, UI_ERROR_SOUND, LEVEL_UP_SOUND, QUEST_COMPLETE_SOUND, LOOT_OPEN_SOUND, RESOURCE_COLLECT_SOUND, PORTAL_WARP_SOUND, "res://Sonido/sfx/Mecanicas/meteor_fall.wav", "res://Sonido/sfx/Mecanicas/meteor_impact.wav"]:
		if ResourceLoader.exists(p): _load_sfx(p)

	if not GameConstants:
		return
	if "SKILLS_DATA" in GameConstants and GameConstants.SKILLS_DATA is Dictionary:
		for sk_cfg in GameConstants.SKILLS_DATA.values():
			if sk_cfg is Dictionary:
				var sp: String = str(sk_cfg.get("sound", ""))
				if sp.begins_with("res://"):
					_load_sfx(sp)
	if "BASIC_ATTACKS_CONFIG" in GameConstants and GameConstants.BASIC_ATTACKS_CONFIG is Dictionary:
		var styles = GameConstants.BASIC_ATTACKS_CONFIG.get("styles", {})
		if styles is Dictionary:
			for st_cfg in styles.values():
				if st_cfg is Dictionary:
					var bp: String = str(st_cfg.get("sound", ""))
					if bp.begins_with("res://"):
						_load_sfx(bp)
					var fp: String = str(st_cfg.get("finisherSound", ""))
					if fp.begins_with("res://"):
						_load_sfx(fp)
	if "SHOP_ITEMS" in GameConstants and GameConstants.SHOP_ITEMS is Dictionary:
		var ammo_dict = GameConstants.SHOP_ITEMS.get("ammo", {})
		if ammo_dict is Dictionary:
			for arr in ammo_dict.values():
				if arr is Array:
					for item in arr:
						if item is Dictionary:
							var ap: String = str(item.get("sound", ""))
							if ap.begins_with("res://"):
								_load_sfx(ap)

func _get_listener_pos() -> Vector2:
	var player = get_tree().get_first_node_in_group("player")
	if is_instance_valid(player):
		return player.global_position
	var cam = get_tree().get_first_node_in_group("map")
	if is_instance_valid(cam) and "player" in cam and is_instance_valid(cam.player):
		return cam.player.global_position
	return Vector2.INF

func _get_sfx_volume_offset() -> float:
	var sm = get_node_or_null("/root/SettingsManager")
	if sm == null or not ("sfx_volume" in sm): return 0.0
	if sm.sfx_muted: return -80.0
	var v = clamp(float(sm.sfx_volume), 0.0, 100.0)
	if v <= 0.0: return -80.0
	if v >= 100.0: return 0.0
	return linear_to_db(v / 100.0)

func stop_all_sfx():
	for p in _sfx_players:
		p.stop()

# ─── Helpers de alto nivel ────────────────────────────────────────────────
func _resolve_skill_cfg(skill_name: String) -> Variant:
	if not GameConstants or not ("SKILLS_DATA" in GameConstants) or not (GameConstants.SKILLS_DATA is Dictionary):
		return null
	var data = GameConstants.SKILLS_DATA.get(skill_name, null)
	if data != null:
		return data
	# Fallback para alias conocidos ("REFLECT" -> "REFLECT-OMEGA", "HIPER-IMPULSO" -> "HYPER-DASH", etc.)
	var clean_u: String = skill_name.strip_edges().to_upper().replace("Ó", "O").replace("É", "E").replace("Í", "I").replace("Á", "A").replace("Ú", "U").replace("Ü", "U")
	if clean_u == "REFLECT":
		data = GameConstants.SKILLS_DATA.get("REFLECT-OMEGA", null)
		if data != null:
			return data
	for k in GameConstants.SKILLS_DATA.keys():
		var cfg = GameConstants.SKILLS_DATA[k]
		if typeof(cfg) != TYPE_DICTIONARY:
			continue
		var k_u: String = str(k).to_upper().strip_edges().replace("Ó", "O").replace("É", "E").replace("Í", "I").replace("Á", "A").replace("Ú", "U").replace("Ü", "U")
		var n_u: String = str(cfg.get("name", "")).to_upper().strip_edges().replace("Ó", "O").replace("É", "E").replace("Í", "I").replace("Á", "A").replace("Ú", "U").replace("Ü", "U")
		if k_u == clean_u or n_u == clean_u or str(cfg.get("id", "")).to_upper() == clean_u:
			return cfg
	return null

func play_skill_sound(skill_name: String, pos: Variant = Vector2.INF, is_remote: bool = false):
	if skill_name.is_empty(): return
	var data = _resolve_skill_cfg(skill_name)
	if data == null or typeof(data) != TYPE_DICTIONARY: return
	var path = str(data.get("sound", ""))
	if path.is_empty(): return
	var pct = float(data.get("soundVolumePercent", data.get("soundVolume", 100.0)))
	var vol = linear_to_db(clamp(pct / 100.0, 0.0001, 1.0))
	var maxd = float(data.get("soundMaxDist", 1400.0))
	var is_ult: bool = bool(data.get("isUltimate", false)) or skill_name.begins_with("ULT_")
	if is_ult:
		maxd = maxf(maxd, 1600.0)
	if is_remote:
		vol -= 3.5
		maxd = minf(maxd, 1250.0)
	var cd_key: String = ("skill_remote_" if is_remote else "skill_local_") + skill_name
	var prio: int = 5 if is_ult else (3 if is_remote else 4)
	play_sfx_path(path, pos, vol, maxd, "Skills", 1.0, 0.03, 90, cd_key, prio, is_remote)

func play_basic_attack_sound(style_cfg: Dictionary, pos: Variant = Vector2.INF, is_finisher: bool = false, step: int = 1, is_remote: bool = false) -> bool:
	if style_cfg.is_empty():
		return false
	var path: String = ""
	if is_finisher:
		path = str(style_cfg.get("finisherSound", ""))
	if path.is_empty():
		path = str(style_cfg.get("sound", ""))
	if path.is_empty():
		return false

	var pct: float = float(style_cfg.get("soundVolumePercent", 75.0))
	var vol_db: float = linear_to_db(clampf(pct / 100.0, 0.0001, 1.0))
	var max_dist: float = float(style_cfg.get("soundMaxDist", 1000.0))
	var pitch: float = 1.0
	var jitter: float = 0.05

	if is_finisher:
		if str(style_cfg.get("finisherSound", "")).is_empty():
			pitch = 0.65
		jitter = 0.04
	elif step == 2:
		pitch = 1.06
	elif step >= 3:
		pitch = 1.11

	if is_remote:
		vol_db -= 5.0
		max_dist = minf(max_dist * 0.85, 900.0)

	var style_id: String = str(style_cfg.get("id", style_cfg.get("category", "basic")))
	var cd_key: String = ("basic_remote_" if is_remote else "basic_local_") + style_id
	var cd_ms: int = 85 if is_remote else 55
	var prio: int = 1 if is_remote else 3
	return play_sfx_path(path, pos, vol_db, max_dist, "Combat", pitch, jitter, cd_ms, cd_key, prio, is_remote)

func play_impact_sound(impact_kind: String = "hull", pos: Variant = Vector2.INF, is_remote: bool = false, extra_vol_db: float = 0.0, ammo_type: String = "") -> bool:
	var path: String = DEFAULT_IMPACT_SOUND
	if not ResourceLoader.exists(path):
		path = FALLBACK_IMPACT_SOUND
	var prof: Dictionary = IMPACT_PROFILES.get(impact_kind, IMPACT_PROFILES["hull"])
	var pitch: float = float(prof.get("pitch", 1.0))
	var jitter: float = float(prof.get("jitter", 0.05))
	var vol_db: float = float(prof.get("vol_db", -1.5)) + extra_vol_db
	var max_dist: float = float(prof.get("max_dist", 1050.0))
	var cd_ms: int = int(prof.get("cd_ms", 65))
	var prio: int = int(prof.get("prio", 2))

	# Variante sutil de intensidad sobre el impacto base según munición
	var ammo_l: String = ammo_type.strip_edges().to_lower()
	if ammo_l in ["missile", "ice_missile", "mine", "orbital_mine", "bomb"]:
		vol_db += 2.2
		pitch *= 0.86
	elif ammo_l in ["electron", "emp"]:
		vol_db += 0.8
		pitch *= 1.10
	elif ammo_l == "melee":
		vol_db += 1.2
		pitch *= 0.94

	if is_remote:
		vol_db -= 5.5
		max_dist = minf(max_dist, 850.0)
		cd_ms = maxi(cd_ms, 110)
		prio = maxi(0, prio - 1)

	var cd_key: String = ("impact_remote_" if is_remote else "impact_local_") + impact_kind + ("_" + ammo_l if not ammo_l.is_empty() else "")
	return play_sfx_path(path, pos, vol_db, max_dist, "Impacts", pitch, jitter, cd_ms, cd_key, prio, is_remote)

func play_enemy_death_sound(pos: Variant = Vector2.INF, is_boss: bool = false, custom_path: String = "") -> bool:
	var path: String = custom_path if (not custom_path.is_empty() and ResourceLoader.exists(custom_path)) else DEFAULT_ENEMY_DEATH_SOUND
	var pitch: float = 0.78 if is_boss else 1.0
	var jitter: float = 0.04 if is_boss else 0.08
	var vol_db: float = 1.5 if is_boss else -3.0
	var max_dist: float = 1800.0 if is_boss else 1350.0
	var cd_ms: int = 80 if is_boss else 65
	var cd_key: String = "enemy_death_boss" if is_boss else "enemy_death_regular"
	var prio: int = 5 if is_boss else 3
	return play_sfx_path(path, pos, vol_db, max_dist, "Impacts", pitch, jitter, cd_ms, cd_key, prio)

# ─── SFX de UI, Recompensas y Eventos de Jugador ──────────────────────────
func play_ui_click() -> bool:
	return play_sfx_path(UI_CLICK_SOUND, Vector2.INF, -3.5, 1200.0, "UI", 1.0, 0.03, 55, "ui_click", 1)

func play_ui_equip() -> bool:
	return play_sfx_path(UI_EQUIP_SOUND, Vector2.INF, -0.5, 1200.0, "UI", 1.0, 0.03, 70, "ui_equip", 4)

func play_ui_unequip() -> bool:
	return play_sfx_path(UI_UNEQUIP_SOUND, Vector2.INF, -1.0, 1200.0, "UI", 1.0, 0.03, 70, "ui_unequip", 4)

func play_ui_buy_craft() -> bool:
	return play_sfx_path(UI_BUY_CRAFT_SOUND, Vector2.INF, -2.0, 1200.0, "UI", 1.0, 0.02, 120, "ui_buy_craft", 3)

func play_ui_error() -> bool:
	return play_sfx_path(UI_ERROR_SOUND, Vector2.INF, -2.5, 1200.0, "UI", 1.0, 0.02, 180, "ui_error", 3)

func play_level_up() -> bool:
	return play_sfx_path(LEVEL_UP_SOUND, Vector2.INF, -1.0, 1200.0, "Events", 1.0, 0.0, 300, "level_up", 5)

func play_quest_complete() -> bool:
	return play_sfx_path(QUEST_COMPLETE_SOUND, Vector2.INF, -1.5, 1200.0, "Events", 1.0, 0.0, 300, "quest_complete", 4)

func play_loot_open() -> bool:
	return play_sfx_path(LOOT_OPEN_SOUND, Vector2.INF, -2.5, 1200.0, "Events", 1.0, 0.03, 150, "loot_open", 3)

func play_resource_collect() -> bool:
	return play_sfx_path(RESOURCE_COLLECT_SOUND, Vector2.INF, -2.0, 1200.0, "Events", 1.0, 0.03, 150, "resource_collect", 3)

func play_player_death() -> bool:
	return play_sfx_path(PLAYER_DEATH_SOUND, Vector2.INF, 0.0, 1200.0, "Impacts", 1.0, 0.0, 500, "player_death", 5)

func play_portal_warp() -> bool:
	return play_sfx_path(PORTAL_WARP_SOUND, Vector2.INF, -7.0, 1200.0, "Events", 1.0, 0.01, 350, "portal_warp", 4)

func play_mechanic_sound(mech_type: String, mech_instance: Variant = null, pos: Variant = Vector2.INF):
	# Hybrid: si la instancia trae soundOverride/sound no vacío, usa eso; si no, usa lib
	var path: String = ""
	var pct: float = 100.0
	var maxd: float = 1200.0
	var lib_sound: String = ""
	var lib_pct: float = 100.0
	var lib_maxd: float = 1200.0
	# buscar en libs
	var mech_lib = null
	if GameConstants:
		if "MECHANICS_LIB" in GameConstants and mech_type in GameConstants.MECHANICS_LIB:
			mech_lib = GameConstants.MECHANICS_LIB[mech_type]
		elif "DEFENSE_LIB" in GameConstants and mech_type in GameConstants.DEFENSE_LIB:
			mech_lib = GameConstants.DEFENSE_LIB[mech_type]
		elif "MOVEMENT_LIB" in GameConstants and mech_type in GameConstants.MOVEMENT_LIB:
			mech_lib = GameConstants.MOVEMENT_LIB[mech_type]
	if mech_lib:
		lib_sound = str(mech_lib.get("sound", ""))
		lib_pct = float(mech_lib.get("soundVolumePercent", mech_lib.get("soundVolume", 100.0)))
		lib_maxd = float(mech_lib.get("soundMaxDist", 1200.0))
	# override por instancia (hybrid)
	if mech_instance is Dictionary:
		var inst_sound = str(mech_instance.get("sound", mech_instance.get("soundOverride", "")))
		if not inst_sound.is_empty():
			path = inst_sound
			pct = float(mech_instance.get("soundVolumePercent", mech_instance.get("soundVolume", lib_pct)))
			maxd = float(mech_instance.get("soundMaxDist", lib_maxd))
		else:
			path = lib_sound
			pct = lib_pct
			maxd = lib_maxd
	else:
		path = lib_sound
		pct = lib_pct
		maxd = lib_maxd
	if path.is_empty(): return
	var vol = linear_to_db(clamp(pct / 100.0, 0.0001, 1.0))
	play_sfx_path(path, pos, vol, maxd, "Mechanics", 1.0, 0.05, SFX_SPAM_MS, "mech_" + mech_type, 2)

# ─── MÚSICA DE LA ZONA ────────────────────────────────────────────────────
func play_zone_music(zone_id):
	var z_str = str(zone_id)
	var map_cfg = {}
	var maps_cfg = GameConstants.get("MAPS_CONFIG")
	if maps_cfg and maps_cfg.has(z_str):
		map_cfg = maps_cfg[z_str]
	var music_cfg = map_cfg.get("music", {})
	var path = music_cfg.get("path", "")
	var enabled = music_cfg.get("enabled", true)
	var volume_percent = clamp(float(music_cfg.get("volumePercent", 60)), 0.0, 100.0)
	if not enabled or path.is_empty():
		stop_zone_music()
		return
	if path == _current_music_path and _music_player.playing:
		apply_settings()
		return
	var stream = load(path)
	if stream == null:
		push_warning("[AUDIO] No se pudo cargar la música: " + path)
		stop_zone_music()
		return
	if stream is AudioStreamWAV:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	elif stream is AudioStreamOggVorbis:
		stream.loop = true
	elif stream is AudioStreamMP3:
		stream.loop = true
	_music_player.stream = stream
	_current_music_path = path
	_current_music_zone = z_str
	_current_music_volume_percent = volume_percent
	_music_player.play()
	apply_settings()
	print("[AUDIO] Música de zona '", z_str, "' → ", path, " (vol mapa ", volume_percent, "%)")

func stop_zone_music():
	if _music_player and _music_player.playing:
		_music_player.stop()
	_current_music_path = ""
	_current_music_zone = ""

func _apply_bus_state(bus_name: String, volume_percent: float, muted: bool):
	var idx: int = AudioServer.get_bus_index(bus_name)
	if idx == -1:
		return
	var v: float = clampf(volume_percent, 0.0, 100.0)
	AudioServer.set_bus_mute(idx, muted or v <= 0.0)
	if v <= 0.0:
		AudioServer.set_bus_volume_db(idx, -80.0)
	else:
		AudioServer.set_bus_volume_db(idx, linear_to_db(v / 100.0))

func apply_settings():
	var sm = get_node_or_null("/root/SettingsManager")
	if sm == null: return
	# Bus Master (controla TODO el juego en tiempo real)
	var master_vol: float = float(sm.get("audio_master_volume")) if "audio_master_volume" in sm else 100.0
	var master_muted: bool = bool(sm.get("audio_master_muted")) if "audio_master_muted" in sm else false
	_apply_bus_state("Master", master_vol, master_muted)

	# Música de zona (usuario * volumen del mapa)
	var music_vol: float = float(sm.get("music_volume")) if "music_volume" in sm else 60.0
	var music_muted: bool = bool(sm.get("music_muted")) if "music_muted" in sm else false
	_apply_bus_state("Music", music_vol, music_muted)
	if is_instance_valid(_music_player):
		var map_pct: float = clampf(_current_music_volume_percent, 0.0, 100.0)
		if map_pct <= 0.0:
			_music_player.volume_db = -80.0
		else:
			_music_player.volume_db = linear_to_db(map_pct / 100.0)

	apply_sfx_settings()

func apply_sfx_settings():
	var sm = get_node_or_null("/root/SettingsManager")
	if sm == null: return
	_apply_bus_state("UI", float(sm.ui_volume) if "ui_volume" in sm else 50.0, bool(sm.ui_muted) if "ui_muted" in sm else false)
	_apply_bus_state("Skills", float(sm.skills_volume) if "skills_volume" in sm else 50.0, bool(sm.skills_muted) if "skills_muted" in sm else false)
	_apply_bus_state("Combat", float(sm.combat_volume) if "combat_volume" in sm else 50.0, bool(sm.combat_muted) if "combat_muted" in sm else false)
	_apply_bus_state("Impacts", float(sm.impacts_volume) if "impacts_volume" in sm else 40.0, bool(sm.impacts_muted) if "impacts_muted" in sm else false)
	_apply_bus_state("Mechanics", float(sm.mechanics_volume) if "mechanics_volume" in sm else 50.0, bool(sm.mechanics_muted) if "mechanics_muted" in sm else false)
	_apply_bus_state("Events", float(sm.events_volume) if "events_volume" in sm else 55.0, bool(sm.events_muted) if "events_muted" in sm else false)
	_apply_bus_state("SFX", float(sm.combat_volume) if "combat_volume" in sm else 50.0, bool(sm.combat_muted) if "combat_muted" in sm else false)

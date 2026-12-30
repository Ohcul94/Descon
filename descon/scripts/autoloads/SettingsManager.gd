extends Node

# SettingsManager.gd (v1.2 - Defaults & Reset)
# Maneja persistencia de teclas y configuración de casteo

const SETTINGS_PATH = "user://settings.cfg"

var config_file = ConfigFile.new()

# Mapeo por defecto: A=Ataque Básico, Q-W=Municiones, 1=Definitiva, E-R-D-F=Esferas
var default_keys = {
	"basic_attack": KEY_A,
	"slot_1": KEY_Q, "slot_2": KEY_W, "slot_3": KEY_1, "slot_4": KEY_E,
	"slot_5": KEY_R, "slot_6": KEY_D, "slot_7": KEY_F,
	"ui_inventory": KEY_V, "ui_logistics": KEY_F1, "ui_menu": KEY_ESCAPE, "ui_events": KEY_F2, "ui_housing": KEY_F3, "ui_battlepass": KEY_F4,
	"ui_talents": KEY_T, "ui_clan": KEY_G, "ui_quests": KEY_L, "ui_combos": KEY_K,
	"ui_map": KEY_TAB, "ui_galaxy_map": KEY_M, "ui_party": KEY_P, "ui_pvp_toggle": KEY_Z, "ui_stats": KEY_C,
	"auto_target_self": KEY_ALT, # v4.9: Atajo para auto-casteo
	"portal_jump": KEY_SPACE, # Atajo para portal de salto
	"toggle_free_camera": KEY_O, # Atajo para cámara libre 3D
	"chat_toggle": KEY_ENTER, # Atajo para chat
	"loot_claim": KEY_SPACE, # Atajo para abrir cofres de botín y recolectar
	"ui_inspect": KEY_Y, # Atajo para inspeccionar objetivo (jugadores y jefes/enemigos)
	"stay_still": KEY_S # Atajo para quedarse quieto (detener navegación)
}
var cast_mode_cache: int = 1 # v267.10: Cache local del modo de casteo
var graphics_quality: int = 0 # 0: Baja, 1: Media, 2: Alta
var hit_flash_enabled: bool = true
var camera_shake_enabled: bool = true
var camera_shake_intensity: float = 1.0
var click_sensitivity: float = 1.0 
var skill_magnetism: float = 1.0   
var mouse_sensitivity: float = 1.0 # Velocidad del cursor virtual
var skill_aim_speed: float = 1.0   # Suavizado de apuntado de habilidades
var mobile_mode: bool = false           # v266.670: Modo Celular MOBA

# Estado de cámara que persiste entre mapas (NO se guarda en disco, se reinicia al cerrar el juego)
var cam_fixed_zoom: float = 0.35
var cam_free_active: bool = false
var cam_free_h: float = 0.0
var cam_free_v: float = 25.0
var cam_free_zoom: float = 17.5
var cam_free_orbit: bool = true
var cam_use_orthogonal: bool = false
var camera_use_orthogonal: bool = false
var mobile_aim_sensitivity: float = 1.0 # v266.700: Sensibilidad de apuntado MOBA (profundidad)
var mobile_invert_y: bool = true        # v266.760: Invertir eje Y en apuntado movil
var mobile_camera_edit_enabled: int = 0  # v420.600: 0=Fija, 1=Libre Editable, 2=Libre Bloqueada
var mobile_camera_sensitivity: float = 1.0  # v420.600: Sensibilidad de órbita táctil
var pc_camera_sensitivity: float = 1.0      # Sensibilidad de rotación con mouse en PC
var fps_limit: int = 60                 # Límite de FPS (30, 60, 90, 120)
var show_stars: bool = true             # Activar estrellas en el cielo (activado por defecto)
var show_sky_effects: bool = true       # Activar efectos avanzados del cielo (nebulosa, auroras, planetas)
var minimap_rotate: bool = false        # Minimapa rotatorio (gira con la nave)
var window_mode: int = 0                 # 0: Ventana, 1: Pantalla Completa, 2: Ventana sin Bordes
var screen_resolution: String = "1280x720"
var render_scale_3d: float = 0.75          # Escala interna 3D (0.3 a 1.0)

# Mapeo de clicks configurables (PC)
var control_move_btn: String = "RMB" # "RMB" o "LMB"
var control_cam_rotate_btn: String = "LMB" # "LMB" o "RMB"
var control_target_btn: String = "LMB" # "LMB" o "RMB"



# v420.900 / v910.0: Ajustes granulares de audio por categoría
var audio_master_volume: float = 100.0   # Volumen maestro (0-100)
var audio_master_muted: bool = false     # Silenciar TODO el juego
var music_volume: float = 60.0           # Música de la zona (0-100)
var music_muted: bool = false
var ui_volume: float = 50.0              # Sonidos de menúes e interfaz (botones, equipar, errores)
var ui_muted: bool = false
var skills_volume: float = 50.0          # Habilidades y definitivas
var skills_muted: bool = false
var combat_volume: float = 50.0          # Ataques básicos y disparos de munición
var combat_muted: bool = false
var impacts_volume: float = 40.0         # Impactos y explosiones (muertes)
var impacts_muted: bool = false
var mechanics_volume: float = 50.0       # Mecánicas de enemigos y jefes
var mechanics_muted: bool = false
var events_volume: float = 55.0          # Nivel, misiones, botín, recursos, portales, susurros
var events_muted: bool = false
var other_players_volume: float = 70.0   # Multiplicador para habilidades/disparos/impactos de otros jugadores
var other_players_muted: bool = false
# Compatibilidad legacy (se mantienen sincronizados con combat_volume / sfx global)
var sfx_volume: float = 50.0
var sfx_muted: bool = false

# Configuraciones de tamaño de letra de forma independiente
var font_size_player_name: int = 13
var font_size_player_stats: int = 10
var font_size_enemy_name: int = 13
var font_size_enemy_stats: int = 10
var font_size_chat_bubble: int = 10
var font_size_menus: int = 12

# Configuraciones de negrita de forma independiente (Por defecto desactivadas)
var bold_player_name: bool = false
var bold_player_stats: bool = false
var bold_enemy_name: bool = false
var bold_enemy_stats: bool = false
var bold_chat_bubble: bool = false
var bold_menus: bool = false

# Visibilidad de elementos de UI de entidades
var show_player_tags: bool = true
var show_own_name_tag: bool = false
var show_enemy_tags: bool = true
var show_player_bars: bool = true
var show_enemy_bars: bool = true
var show_player_stats: bool = true
var show_enemy_stats: bool = true

# Visibilidad de esferas orbitales (desactivadas por defecto para menor ruido visual)
var show_own_spheres: bool = false
var show_other_spheres: bool = false

var bold_font: SystemFont = null

static func is_mobile_platform() -> bool:
	return OS.has_feature("mobile") or OS.has_feature("android") or OS.has_feature("ios")

# --- PERFIL WEB OBLIGATORIO ---
# En navegador (WebGL2, un solo hilo) el juego corre con un perfil fijo de máximo rendimiento:
# calidad Baja, 30 FPS, sin estrellas ni efectos de cielo y escala 3D reducida (con tope).
const WEB_FPS_LIMIT := 30
const WEB_RENDER_SCALE_DEFAULT := 0.5
const WEB_RENDER_SCALE_MIN := 0.3
const WEB_RENDER_SCALE_MAX := 0.6

static func is_web_platform() -> bool:
	return OS.has_feature("web")

func apply_web_profile() -> void:
	if not is_web_platform():
		return
	graphics_quality = 0
	fps_limit = WEB_FPS_LIMIT
	show_stars = false
	show_sky_effects = false
	# Primera vez en web: arrancar en la escala por defecto; luego se respeta el slider (dentro del tope)
	if not config_file.has_section_key("graphics", "web_profile_v1"):
		render_scale_3d = WEB_RENDER_SCALE_DEFAULT
		config_file.set_value("graphics", "web_profile_v1", true)
	render_scale_3d = clampf(render_scale_3d, WEB_RENDER_SCALE_MIN, WEB_RENDER_SCALE_MAX)
	print("[SETTINGS] Perfil Web aplicado: calidad Baja, ", WEB_FPS_LIMIT, " FPS, sin estrellas, escala 3D ", render_scale_3d)

func _ready():
	# v303.01: Soporte para argumentos de lanzamiento (--mobile) o plataforma móvil nativa (Android/iOS)
	if is_mobile_platform():
		mobile_mode = true
		print("[SETTINGS] Modo Celular activado por plataforma móvil detectada.")
	for arg in OS.get_cmdline_user_args():
		if arg == "--mobile":
			mobile_mode = true
			print("[SETTINGS] Forzando Modo Celular vía comando.")
	
	load_settings()
	if is_mobile_platform():
		mobile_mode = true
	if is_web_platform():
		apply_web_profile()
		save_settings()
	apply_fps_limit(fps_limit)
	cam_use_orthogonal = camera_use_orthogonal
	
	# Verificar si se pasaron posicion o tamano de ventana por linea de comandos (ej: lanzador debug)
	var has_cmdline_win_args = false
	for arg in OS.get_cmdline_args():
		if arg == "--win_pos" or arg == "--win_size":
			has_cmdline_win_args = true
			break
	
	# v303.02: Si iniciamos en modo celular, ajustar ventana inmediatamente
	if mobile_mode:
		call_deferred("_apply_mobile_window_size")
	elif not has_cmdline_win_args:
		call_deferred("apply_window_mode", window_mode)
		
	# Conectar hook de escalado de interfaz dinámico
	if not get_tree().node_added.is_connected(_on_node_added):
		get_tree().node_added.connect(_on_node_added)

func _apply_mobile_window_size():
	# Solo aplicar tamaño de ventana simulada en PC (si no es un dispositivo movil real)
	var os = OS.get_name()
	if os == "Android" or os == "iOS":
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)
		return
		
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(Vector2i(450, 800))
	call_deferred("_center_window_on_usable_screen")

func reset_to_factory():
	print("[SETTINGS] Reseteando a configuración de fábrica...")
	for action in default_keys:
		_apply_key_to_inputmap(action, default_keys[action])
	
	# Reset Cast Mode
	var player = get_tree().get_first_node_in_group("player")
	if player and player.get("_skill_controller"):
		player._skill_controller.config.cast_mode = 1 # ON_RELEASE
	
	graphics_quality = 0 # Restaurar a Baja (prioriza fluidez en cualquier PC)
	control_move_btn = "RMB"
	control_cam_rotate_btn = "LMB"
	control_target_btn = "LMB"
	hit_flash_enabled = true
	camera_shake_enabled = true
	camera_shake_intensity = 1.0
	click_sensitivity = 1.0
	skill_magnetism = 1.0
	mouse_sensitivity = 1.0
	skill_aim_speed = 1.0
	mobile_mode = false
	mobile_aim_sensitivity = 1.0
	mobile_invert_y = true
	mobile_camera_edit_enabled = 0
	mobile_camera_sensitivity = 1.0
	pc_camera_sensitivity = 1.0
	fps_limit = 30 if is_mobile_platform() else 60
	camera_use_orthogonal = false
	cam_use_orthogonal = false
	show_stars = true
	show_sky_effects = true
	minimap_rotate = false
	audio_master_volume = 100.0
	audio_master_muted = false
	music_volume = 60.0
	music_muted = false
	ui_volume = 50.0
	ui_muted = false
	skills_volume = 50.0
	skills_muted = false
	combat_volume = 50.0
	combat_muted = false
	impacts_volume = 40.0
	impacts_muted = false
	mechanics_volume = 50.0
	mechanics_muted = false
	events_volume = 55.0
	events_muted = false
	other_players_volume = 70.0
	other_players_muted = false
	sfx_volume = 50.0
	sfx_muted = false
	apply_audio_settings()
	show_player_tags = true
	show_own_name_tag = false
	show_enemy_tags = true
	show_player_bars = true
	show_enemy_bars = true
	show_player_stats = true
	show_enemy_stats = true
	show_own_spheres = false
	show_other_spheres = false
	window_mode = 0
	screen_resolution = "1280x720"
	render_scale_3d = 0.60 if is_mobile_platform() else 0.75
	if is_web_platform():
		# Reiniciar también la escala web a su valor por defecto
		if config_file.has_section_key("graphics", "web_profile_v1"):
			config_file.erase_section_key("graphics", "web_profile_v1")
		apply_web_profile()
	apply_window_mode(0)
	apply_resolution("1280x720")
	apply_fps_limit(fps_limit)
	
	font_size_player_name = 13
	font_size_player_stats = 10
	font_size_enemy_name = 13
	font_size_enemy_stats = 10
	font_size_chat_bubble = 10
	font_size_menus = 12
	
	bold_player_name = false
	bold_player_stats = false
	bold_enemy_name = false
	bold_enemy_stats = false
	bold_chat_bubble = false
	bold_menus = false
	
	apply_menu_fonts_live()
	update_entity_tags_live()
	
	save_settings()
	# Forzar actualización de HUD
	var hud = get_tree().get_first_node_in_group("main_hud")
	if hud and hud.has_method("_sync_hud_keys"): hud._sync_hud_keys()

func save_settings():
	var player = get_tree().get_first_node_in_group("player")
	if player and player.get("_skill_controller"):
		cast_mode_cache = player._skill_controller.config.cast_mode
		
	config_file.set_value("combat", "cast_mode", cast_mode_cache)
	config_file.set_value("graphics", "quality", graphics_quality)
	config_file.set_value("graphics", "fps_limit", fps_limit)
	config_file.set_value("graphics", "camera_use_orthogonal", camera_use_orthogonal)
	config_file.set_value("graphics", "show_stars", show_stars)
	config_file.set_value("graphics", "show_sky_effects", show_sky_effects)
	config_file.set_value("graphics", "minimap_rotate", minimap_rotate)
	config_file.set_value("graphics", "window_mode", window_mode)
	config_file.set_value("graphics", "screen_resolution", screen_resolution)
	config_file.set_value("graphics", "render_scale_3d", render_scale_3d)
	config_file.set_value("audio", "audio_master_volume", audio_master_volume)
	config_file.set_value("audio", "audio_master_muted", audio_master_muted)
	config_file.set_value("audio", "music_volume", music_volume)
	config_file.set_value("audio", "music_muted", music_muted)
	config_file.set_value("audio", "ui_volume", ui_volume)
	config_file.set_value("audio", "ui_muted", ui_muted)
	config_file.set_value("audio", "skills_volume", skills_volume)
	config_file.set_value("audio", "skills_muted", skills_muted)
	config_file.set_value("audio", "combat_volume", combat_volume)
	config_file.set_value("audio", "combat_muted", combat_muted)
	config_file.set_value("audio", "impacts_volume", impacts_volume)
	config_file.set_value("audio", "impacts_muted", impacts_muted)
	config_file.set_value("audio", "mechanics_volume", mechanics_volume)
	config_file.set_value("audio", "mechanics_muted", mechanics_muted)
	config_file.set_value("audio", "events_volume", events_volume)
	config_file.set_value("audio", "events_muted", events_muted)
	config_file.set_value("audio", "other_players_volume", other_players_volume)
	config_file.set_value("audio", "other_players_muted", other_players_muted)
	config_file.set_value("audio", "sfx_volume", sfx_volume)
	config_file.set_value("audio", "sfx_muted", sfx_muted)
	config_file.set_value("accessibility", "hit_flash", hit_flash_enabled)
	config_file.set_value("accessibility", "camera_shake", camera_shake_enabled)
	config_file.set_value("accessibility", "camera_shake_intensity", camera_shake_intensity)
	config_file.set_value("accessibility", "click_sensitivity", click_sensitivity)
	config_file.set_value("accessibility", "skill_magnetism", skill_magnetism)
	config_file.set_value("accessibility", "mouse_sensitivity", mouse_sensitivity)
	config_file.set_value("accessibility", "skill_aim_speed", skill_aim_speed)
	config_file.set_value("accessibility", "mobile_mode", mobile_mode)
	config_file.set_value("accessibility", "mobile_aim_sensitivity", mobile_aim_sensitivity)
	config_file.set_value("accessibility", "mobile_invert_y", mobile_invert_y)
	config_file.set_value("accessibility", "mobile_camera_edit_enabled", mobile_camera_edit_enabled)
	config_file.set_value("accessibility", "mobile_camera_sensitivity", mobile_camera_sensitivity)
	config_file.set_value("accessibility", "pc_camera_sensitivity", pc_camera_sensitivity)
	config_file.set_value("accessibility", "font_size_player_name", font_size_player_name)
	config_file.set_value("accessibility", "font_size_player_stats", font_size_player_stats)
	config_file.set_value("accessibility", "font_size_enemy_name", font_size_enemy_name)
	config_file.set_value("accessibility", "font_size_enemy_stats", font_size_enemy_stats)
	config_file.set_value("accessibility", "font_size_chat_bubble", font_size_chat_bubble)
	config_file.set_value("accessibility", "font_size_menus", font_size_menus)
	config_file.set_value("accessibility", "bold_player_name", bold_player_name)
	config_file.set_value("accessibility", "bold_player_stats", bold_player_stats)
	config_file.set_value("accessibility", "bold_enemy_name", bold_enemy_name)
	config_file.set_value("accessibility", "bold_enemy_stats", bold_enemy_stats)
	config_file.set_value("accessibility", "bold_chat_bubble", bold_chat_bubble)
	config_file.set_value("accessibility", "bold_menus", bold_menus)
	config_file.set_value("interface", "show_player_tags", show_player_tags)
	config_file.set_value("interface", "show_own_name_tag", show_own_name_tag)
	config_file.set_value("interface", "show_enemy_tags", show_enemy_tags)
	config_file.set_value("interface", "show_player_bars", show_player_bars)
	config_file.set_value("interface", "show_enemy_bars", show_enemy_bars)
	config_file.set_value("interface", "show_player_stats", show_player_stats)
	config_file.set_value("interface", "show_enemy_stats", show_enemy_stats)
	config_file.set_value("interface", "show_own_spheres", show_own_spheres)
	config_file.set_value("interface", "show_other_spheres", show_other_spheres)
	
	config_file.set_value("controls_mapping", "move_btn", control_move_btn)
	config_file.set_value("controls_mapping", "cam_rotate_btn", control_cam_rotate_btn)
	config_file.set_value("controls_mapping", "target_btn", control_target_btn)
	

	for action in default_keys:
		var events = InputMap.action_get_events(action)
		if events.size() > 0:
			var event = events[0]
			if event is InputEventKey:
				config_file.set_value("keys", action, event.physical_keycode)
			elif event is InputEventMouseButton:
				config_file.set_value("keys", action, "MOUSE_" + str(event.button_index))
	config_file.set_value("keys", "keymap_v2_basic_attack", true)
	
	config_file.save(SETTINGS_PATH)

func load_settings():
	# v901.2: Partir siempre de un ConfigFile limpio (reflejar solo el archivo en disco,
	# sin claves residuales de la sesión anterior) para que los defaults apliquen bien.
	config_file = ConfigFile.new()
	var err = config_file.load(SETTINGS_PATH)
	
	# Migración única de teclas por defecto al introducir Ataque Básico en A:
	# Si el archivo viene de antes (sin keymap_v2_basic_attack) y conserva las teclas heredadas
	# en slot_3..7 (E, R, A, D, F), se reacomodan al layout nuevo (1, E, R, D, F + basic_attack=A).
	var needs_v2_migration = (err == OK and not config_file.has_section_key("keys", "keymap_v2_basic_attack"))
	if needs_v2_migration:
		var old_s3 = config_file.get_value("keys", "slot_3", KEY_E)
		var old_s4 = config_file.get_value("keys", "slot_4", KEY_R)
		var old_s5 = config_file.get_value("keys", "slot_5", KEY_A)
		if old_s3 == KEY_E:
			config_file.set_value("keys", "slot_3", KEY_1)
		if old_s4 == KEY_R:
			config_file.set_value("keys", "slot_4", KEY_E)
		if old_s5 == KEY_A:
			config_file.set_value("keys", "slot_5", KEY_R)
		if not config_file.has_section_key("keys", "basic_attack"):
			config_file.set_value("keys", "basic_attack", KEY_A)
		config_file.set_value("keys", "keymap_v2_basic_attack", true)
		config_file.save(SETTINGS_PATH)
	
	# Aplicar todas las teclas del mapeo, usando el default si no existe en el archivo
	for action in default_keys:
		var default_val = default_keys[action]
		var val = config_file.get_value("keys", action, default_val)
		# Mapa grande: los cfg viejos tenían M en ui_map (antes abría el mapa galáctico).
		# Solo se migra ese valor heredado a TAB; si el jugador eligió otra tecla, se respeta.
		if action == "ui_map" and val == KEY_M:
			val = KEY_TAB
			config_file.set_value("keys", action, KEY_TAB)
			config_file.save(SETTINGS_PATH)
		# Inventario estilo Mu Online: migrar de F1 viejo a V por defecto si tenía F1
		if action == "ui_inventory" and val == KEY_F1:
			val = KEY_V
			config_file.set_value("keys", action, KEY_V)
		# Recolectar / abrir cofres: migrar de Y a ESPACIO por defecto si tenía Y
		if action == "loot_claim" and val == KEY_Y:
			val = KEY_SPACE
			config_file.set_value("keys", action, KEY_SPACE)
		_apply_key_to_inputmap(action, val)
	
	if err == OK:
		cast_mode_cache = config_file.get_value("combat", "cast_mode", 1)
		graphics_quality = config_file.get_value("graphics", "quality", 0)
		var is_mob = is_mobile_platform()
		fps_limit = config_file.get_value("graphics", "fps_limit", 30 if is_mob else 60)
		camera_use_orthogonal = config_file.get_value("graphics", "camera_use_orthogonal", false)
		show_stars = config_file.get_value("graphics", "show_stars", true)
		show_sky_effects = config_file.get_value("graphics", "show_sky_effects", true)
		minimap_rotate = config_file.get_value("graphics", "minimap_rotate", false)
		window_mode = config_file.get_value("graphics", "window_mode", 0)
		screen_resolution = config_file.get_value("graphics", "screen_resolution", "1280x720")
		if screen_resolution == "1280x800":
			screen_resolution = "1280x720"
		var default_scale = 0.60 if is_mob else 0.75
		render_scale_3d = config_file.get_value("graphics", "render_scale_3d", default_scale)
		# v905.2: En móviles, si viene de una versión anterior con render_scale_3d en 1.0 (que provoca calentamiento en QHD+),
		# inicializarlo inteligentemente en 0.75 una sola vez, permitiendo luego al usuario mover el slider libremente.
		if is_mob and not config_file.has_section_key("graphics", "mobile_thermal_v1"):
			if render_scale_3d > 0.80:
				render_scale_3d = 0.75
			config_file.set_value("graphics", "mobile_thermal_v1", true)
			save_settings()
		audio_master_volume = float(config_file.get_value("audio", "audio_master_volume", 100.0))
		audio_master_muted = bool(config_file.get_value("audio", "audio_master_muted", false))
		music_volume = float(config_file.get_value("audio", "music_volume", 60.0))
		music_muted = bool(config_file.get_value("audio", "music_muted", false))
		# Migración suave desde sfx_volume / sfx_muted heredados
		sfx_volume = float(config_file.get_value("audio", "sfx_volume", 50.0))
		sfx_muted = bool(config_file.get_value("audio", "sfx_muted", false))
		ui_volume = float(config_file.get_value("audio", "ui_volume", sfx_volume))
		ui_muted = bool(config_file.get_value("audio", "ui_muted", sfx_muted))
		skills_volume = float(config_file.get_value("audio", "skills_volume", sfx_volume))
		skills_muted = bool(config_file.get_value("audio", "skills_muted", sfx_muted))
		combat_volume = float(config_file.get_value("audio", "combat_volume", sfx_volume))
		combat_muted = bool(config_file.get_value("audio", "combat_muted", sfx_muted))
		impacts_volume = float(config_file.get_value("audio", "impacts_volume", minf(sfx_volume, 40.0)))
		impacts_muted = bool(config_file.get_value("audio", "impacts_muted", sfx_muted))
		mechanics_volume = float(config_file.get_value("audio", "mechanics_volume", sfx_volume))
		mechanics_muted = bool(config_file.get_value("audio", "mechanics_muted", sfx_muted))
		events_volume = float(config_file.get_value("audio", "events_volume", minf(sfx_volume + 5.0, 100.0)))
		events_muted = bool(config_file.get_value("audio", "events_muted", sfx_muted))
		other_players_volume = float(config_file.get_value("audio", "other_players_volume", 70.0))
		other_players_muted = bool(config_file.get_value("audio", "other_players_muted", false))
		call_deferred("apply_audio_settings")
		hit_flash_enabled = config_file.get_value("accessibility", "hit_flash", true)
		camera_shake_enabled = config_file.get_value("accessibility", "camera_shake", true)
		camera_shake_intensity = config_file.get_value("accessibility", "camera_shake_intensity", 1.0)
		click_sensitivity = config_file.get_value("accessibility", "click_sensitivity", 1.0)
		skill_magnetism = config_file.get_value("accessibility", "skill_magnetism", 1.0)
		mouse_sensitivity = config_file.get_value("accessibility", "mouse_sensitivity", 1.0)
		skill_aim_speed = config_file.get_value("accessibility", "skill_aim_speed", 1.0)
		mobile_mode = config_file.get_value("accessibility", "mobile_mode", false)
		mobile_aim_sensitivity = config_file.get_value("accessibility", "mobile_aim_sensitivity", 1.0)
		mobile_invert_y = config_file.get_value("accessibility", "mobile_invert_y", true)
		var raw_val = config_file.get_value("accessibility", "mobile_camera_edit_enabled", 0)
		mobile_camera_edit_enabled = 1 if typeof(raw_val) == TYPE_BOOL and raw_val else (0 if typeof(raw_val) == TYPE_BOOL else int(raw_val))
		mobile_camera_sensitivity = config_file.get_value("accessibility", "mobile_camera_sensitivity", 1.0)
		pc_camera_sensitivity = config_file.get_value("accessibility", "pc_camera_sensitivity", 1.0)
		font_size_player_name = config_file.get_value("accessibility", "font_size_player_name", 13)
		font_size_player_stats = config_file.get_value("accessibility", "font_size_player_stats", 10)
		font_size_enemy_name = config_file.get_value("accessibility", "font_size_enemy_name", 13)
		font_size_enemy_stats = config_file.get_value("accessibility", "font_size_enemy_stats", 10)
		font_size_chat_bubble = config_file.get_value("accessibility", "font_size_chat_bubble", 10)
		font_size_menus = config_file.get_value("accessibility", "font_size_menus", 12)
		bold_player_name = config_file.get_value("accessibility", "bold_player_name", false)
		bold_player_stats = config_file.get_value("accessibility", "bold_player_stats", false)
		bold_enemy_name = config_file.get_value("accessibility", "bold_enemy_name", false)
		bold_enemy_stats = config_file.get_value("accessibility", "bold_enemy_stats", false)
		bold_chat_bubble = config_file.get_value("accessibility", "bold_chat_bubble", false)
		bold_menus = config_file.get_value("accessibility", "bold_menus", false)
		show_player_tags = config_file.get_value("interface", "show_player_tags", true)
		show_own_name_tag = config_file.get_value("interface", "show_own_name_tag", false)
		show_enemy_tags = config_file.get_value("interface", "show_enemy_tags", true)
		show_player_bars = config_file.get_value("interface", "show_player_bars", true)
		show_enemy_bars = config_file.get_value("interface", "show_enemy_bars", true)
		show_player_stats = config_file.get_value("interface", "show_player_stats", true)
		show_enemy_stats = config_file.get_value("interface", "show_enemy_stats", true)
		show_own_spheres = config_file.get_value("interface", "show_own_spheres", false)
		show_other_spheres = config_file.get_value("interface", "show_other_spheres", false)
		
		control_move_btn = config_file.get_value("controls_mapping", "move_btn", "RMB")
		control_cam_rotate_btn = config_file.get_value("controls_mapping", "cam_rotate_btn", "LMB")
		control_target_btn = config_file.get_value("controls_mapping", "target_btn", "LMB")
		
		print("[SETTINGS] Configuración cargada.")
	else:
		cast_mode_cache = 1
		graphics_quality = 0
		fps_limit = 30 if is_mobile_platform() else 60
		camera_use_orthogonal = false
		show_stars = true
		show_sky_effects = true
		minimap_rotate = false
		window_mode = 0
		screen_resolution = "1280x720"
		render_scale_3d = 0.60 if is_mobile_platform() else 0.75
		audio_master_volume = 100.0
		audio_master_muted = false
		music_volume = 60.0
		music_muted = false
		ui_volume = 50.0
		ui_muted = false
		skills_volume = 50.0
		skills_muted = false
		combat_volume = 50.0
		combat_muted = false
		impacts_volume = 40.0
		impacts_muted = false
		mechanics_volume = 50.0
		mechanics_muted = false
		events_volume = 55.0
		events_muted = false
		other_players_volume = 70.0
		other_players_muted = false
		sfx_volume = 50.0
		sfx_muted = false
		call_deferred("apply_audio_settings")
		hit_flash_enabled = true
		camera_shake_enabled = true
		camera_shake_intensity = 1.0
		click_sensitivity = 1.0
		skill_magnetism = 1.0
		mouse_sensitivity = 1.0
		skill_aim_speed = 1.0
		mobile_mode = false
		mobile_aim_sensitivity = 1.0
		mobile_invert_y = true
		mobile_camera_edit_enabled = 0
		mobile_camera_sensitivity = 1.0
		font_size_player_name = 13
		font_size_player_stats = 10
		font_size_enemy_name = 13
		font_size_enemy_stats = 10
		font_size_chat_bubble = 10
		font_size_menus = 12
		bold_player_name = false
		bold_player_stats = false
		bold_enemy_name = false
		bold_enemy_stats = false
		bold_chat_bubble = false
		bold_menus = false
		show_player_tags = true
		show_own_name_tag = false
		show_enemy_tags = true
		show_player_bars = true
		show_enemy_bars = true
		show_player_stats = true
		show_enemy_stats = true
		show_own_spheres = false
		show_other_spheres = false
		
		control_move_btn = "RMB"
		control_cam_rotate_btn = "LMB"
		control_target_btn = "LMB"
		
		print("[SETTINGS] Usando configuración por defecto.")

func apply_fps_limit(limit: int):
	if is_web_platform():
		limit = WEB_FPS_LIMIT # En web el límite es fijo (el navegador ya sincroniza con requestAnimationFrame)
	fps_limit = limit
	Engine.max_fps = limit
	# Si es de 90 o 120 FPS y estamos en PC, desactivar vsync para poder superar los 60 hz si es que la pantalla no da más
	if limit > 60:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	else:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED)
	print("[SETTINGS] Límite de FPS aplicado: ", limit, " (VSync: ", "OFF" if limit > 60 else "ON", ")")

func apply_window_mode(mode: int):
	window_mode = mode
	var os = OS.get_name()
	if os == "Android" or os == "iOS" or os == "Web":
		return

	match mode:
		0: # Ventana
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
			apply_resolution(screen_resolution)
		1: # Pantalla Completa
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		2: # Ventana sin Bordes (Borderless Fullscreen)
			var screen_idx = DisplayServer.window_get_current_screen()
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
			DisplayServer.window_set_position(DisplayServer.screen_get_position(screen_idx))
			DisplayServer.window_set_size(DisplayServer.screen_get_size(screen_idx))
	print("[SETTINGS] Modo de ventana aplicado: ", mode)

func apply_resolution(res_str: String):
	screen_resolution = res_str
	var os = OS.get_name()
	if os == "Android" or os == "iOS" or os == "Web":
		return
	
	var screen_idx = DisplayServer.window_get_current_screen()
	var usable_rect = DisplayServer.screen_get_usable_rect(screen_idx)
	var screen_res = usable_rect.size
	var w = 1280
	var h = 720
	
	if res_str == "Auto" or res_str == "Nativa" or res_str == "Auto / Nativa" or res_str == "":
		# Resolución automática de ventana: 85% del área útil de la pantalla (centrada)
		w = int(screen_res.x * 0.85)
		h = int(screen_res.y * 0.85)
	else:
		var parts = res_str.split("x")
		if parts.size() == 2:
			w = int(parts[0])
			h = int(parts[1])

	# Asegurar que no sea más grande que el área útil del monitor
	if w > screen_res.x: w = screen_res.x
	if h > screen_res.y: h = screen_res.y

	if w > 0 and h > 0:
		# Si la ventana estaba en pantalla completa o maximizada, forzar ventana normal primero
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
		DisplayServer.window_set_size(Vector2i(w, h))
		_center_window_on_usable_screen()
		call_deferred("_center_window_on_usable_screen")
		print("[SETTINGS] Resolución de ventana aplicada: ", w, "x", h)


func _center_window_on_usable_screen():
	var os = OS.get_name()
	if os == "Android" or os == "iOS" or os == "Web":
		return
	if DisplayServer.window_get_mode() != DisplayServer.WINDOW_MODE_WINDOWED:
		return
	var screen_idx = DisplayServer.window_get_current_screen()
	var usable_rect = DisplayServer.screen_get_usable_rect(screen_idx)
	var win_size = DisplayServer.window_get_size_with_decorations()
	var pos_x = usable_rect.position.x + maxi(0, (usable_rect.size.x - win_size.x) / 2)
	var pos_y = usable_rect.position.y + maxi(0, (usable_rect.size.y - win_size.y) / 2)
	DisplayServer.window_set_position(Vector2i(pos_x, pos_y))

func _apply_key_to_inputmap(action: String, val):
	if not InputMap.has_action(action): InputMap.add_action(action)
	InputMap.action_erase_events(action)
	
	var new_event = null
	if typeof(val) == TYPE_INT or typeof(val) == TYPE_FLOAT:
		new_event = InputEventKey.new()
		new_event.physical_keycode = int(val)
	elif typeof(val) == TYPE_STRING and val.begins_with("MOUSE_"):
		new_event = InputEventMouseButton.new()
		new_event.button_index = int(val.replace("MOUSE_", ""))
	
	if new_event:
		InputMap.action_add_event(action, new_event)

func get_cast_mode() -> int:
	return cast_mode_cache

func get_graphics_quality() -> int:
	if is_web_platform():
		return 0 # Web: siempre calidad Baja
	return graphics_quality

# v420.900 / v910.0: Aplicar en vivo los ajustes de audio (master, música y categorías SFX) al AudioManager
func apply_audio_settings():
	var audio = get_node_or_null("/root/AudioManager")
	if audio:
		if audio.has_method("apply_settings"):
			audio.apply_settings()
		if audio.has_method("apply_sfx_settings"):
			audio.apply_sfx_settings()

func apply_music_settings():
	apply_audio_settings()

func apply_sfx_settings():
	apply_audio_settings()

func is_audio_category_muted(category: String) -> bool:
	if audio_master_muted:
		return true
	match category.to_lower():
		"music":
			return music_muted
		"ui":
			return ui_muted
		"skills":
			return skills_muted
		"combat":
			return combat_muted
		"impacts":
			return impacts_muted
		"mechanics":
			return mechanics_muted
		"events":
			return events_muted
		"other_players":
			return other_players_muted
		"sfx":
			return sfx_muted and combat_muted and skills_muted and impacts_muted and mechanics_muted and events_muted
		_:
			return false

func get_audio_category_volume(category: String) -> float:
	match category.to_lower():
		"master":
			return clampf(audio_master_volume, 0.0, 100.0)
		"music":
			return clampf(music_volume, 0.0, 100.0)
		"ui":
			return clampf(ui_volume, 0.0, 100.0)
		"skills":
			return clampf(skills_volume, 0.0, 100.0)
		"combat":
			return clampf(combat_volume, 0.0, 100.0)
		"impacts":
			return clampf(impacts_volume, 0.0, 100.0)
		"mechanics":
			return clampf(mechanics_volume, 0.0, 100.0)
		"events":
			return clampf(events_volume, 0.0, 100.0)
		"other_players":
			return clampf(other_players_volume, 0.0, 100.0)
		"sfx":
			return clampf(sfx_volume, 0.0, 100.0)
		_:
			return 100.0

func set_all_audio_muted(muted: bool):
	audio_master_muted = muted
	save_settings()
	apply_audio_settings()

# --- FUNCIONES DE ESCALADO DINÁMICO DE FUENTES ---

func update_entity_tags_live():
	for ent in get_tree().get_nodes_in_group("entities"):
		if is_instance_valid(ent):
			if ent.has_method("_force_update_tags"):
				ent._force_update_tags()
			if is_instance_valid(ent.get("_ui_wrapper")):
				ent._ui_wrapper.queue_redraw()

func update_entity_hud_live():
	for ent in get_tree().get_nodes_in_group("entities"):
		if is_instance_valid(ent) and is_instance_valid(ent._ui_wrapper):
			ent._ui_wrapper.queue_redraw()

func update_entity_spheres_live():
	for ent in get_tree().get_nodes_in_group("entities"):
		if is_instance_valid(ent) and ent.has_method("_force_update_spheres"):
			ent._force_update_spheres()

func apply_menu_fonts_live():
	var roots = []
	for hud in get_tree().get_nodes_in_group("hud"):
		roots.append(hud)
	for ui in get_tree().get_nodes_in_group("inventory_ui"):
		roots.append(ui)
	for chat in get_tree().get_nodes_in_group("chat_ui"):
		roots.append(chat)
	for settings in get_tree().get_nodes_in_group("settings_ui"):
		roots.append(settings)
	for stats_ui in get_tree().get_nodes_in_group("player_stats_ui"):
		roots.append(stats_ui)
	
	for r in roots:
		apply_menu_font_sizes_recursive(r, font_size_menus)

func get_bold_font() -> SystemFont:
	if not bold_font:
		bold_font = SystemFont.new()
		bold_font.font_weight = 700 # Peso de negrita (Bold)
	return bold_font

func apply_menu_font_sizes_recursive(node: Node, base_size: int):
	if not is_instance_valid(node): return
	
	if node is Control:
		node.set_meta("fonts_scaled", true)
		var default_ref = 12
		var ratio = float(base_size) / float(default_ref)
		
		# Aplicar negrita a nivel de nodo
		if bold_menus:
			if not node is RichTextLabel:
				node.add_theme_font_override("font", get_bold_font())
			else:
				node.add_theme_font_override("normal_font", get_bold_font())
		else:
			if not node is RichTextLabel:
				node.remove_theme_font_override("font")
			else:
				node.remove_theme_font_override("normal_font")
		
		if node is Label:
			var orig = node.get_meta("orig_font_size", -1)
			if orig == -1:
				orig = node.get_theme_font_size("font_size")
				if orig <= 0 or orig > 100: orig = 12
				node.set_meta("orig_font_size", orig)
			node.add_theme_font_size_override("font_size", int(round(orig * ratio)))
		elif node is Button:
			var orig = node.get_meta("orig_font_size", -1)
			if orig == -1:
				orig = node.get_theme_font_size("font_size")
				if orig <= 0 or orig > 100: orig = 12
				node.set_meta("orig_font_size", orig)
			node.add_theme_font_size_override("font_size", int(round(orig * ratio)))
		elif node is RichTextLabel:
			var orig = node.get_meta("orig_font_size", -1)
			if orig == -1:
				orig = node.get_theme_font_size("normal_font_size")
				if orig <= 0 or orig > 100: orig = 12
				node.set_meta("orig_font_size", orig)
			node.add_theme_font_size_override("normal_font_size", int(round(orig * ratio)))
			node.add_theme_font_size_override("bold_font_size", int(round(orig * ratio)))
		elif node is LineEdit or node is TextEdit:
			var orig = node.get_meta("orig_font_size", -1)
			if orig == -1:
				orig = node.get_theme_font_size("font_size")
				if orig <= 0 or orig > 100: orig = 12
				node.set_meta("orig_font_size", orig)
			node.add_theme_font_size_override("font_size", int(round(orig * ratio)))
		elif node is TabContainer:
			var orig = node.get_meta("orig_font_size", -1)
			if orig == -1:
				orig = node.get_theme_font_size("font_size")
				if orig <= 0 or orig > 100: orig = 12
				node.set_meta("orig_font_size", orig)
			node.add_theme_font_size_override("font_size", int(round(orig * ratio)))
		elif node is OptionButton:
			var orig = node.get_meta("orig_font_size", -1)
			if orig == -1:
				orig = node.get_theme_font_size("font_size")
				if orig <= 0 or orig > 100: orig = 12
				node.set_meta("orig_font_size", orig)
			node.add_theme_font_size_override("font_size", int(round(orig * ratio)))
			
	for child in node.get_children():
		apply_menu_font_sizes_recursive(child, base_size)

func _on_node_added(node: Node):
	if node is Control:
		if node.name == "NameTag" or node.get_meta("is_chat_bubble", false) or node.name.begins_with("Wreckage_"):
			return
		
		# v312.1: Bypass rápido para evitar lag en etiquetas de combate dinámicas
		var parent = node.get_parent()
		if parent:
			if parent.name.begins_with("Wreckage_"):
				return
			var script = parent.get_script()
			if script and script.get_path().ends_with("DamageText.gd"):
				return

		if node.has_meta("fonts_scaled") and node.get_meta("fonts_scaled"):
			return
		if not node.is_inside_tree(): return
		await node.get_tree().process_frame
		if is_instance_valid(node) and node.is_inside_tree():
			if node.has_meta("fonts_scaled") and node.get_meta("fonts_scaled"):
				return
			# Si pertenece a las interfaces o HUDs principales
			apply_menu_font_sizes_recursive(node, font_size_menus)

extends Node2D
class_name BaseMap

signal camera_mode_changed(enabled: bool)

# Precarga de recursos estáticos a nivel de clase para optimización y consistencia
const TEXTURE_NOISE_531 = preload("res://VFX/textures/T_VFX_Noise_531.png")
const TEXTURE_NOISE_21D = preload("res://VFX/textures/T_VFX_Noise21d_tiled.png")
const SHADER_GROUND_RELIEF = preload("res://Mapas/shaders/ground_relief.gdshader")
const TEXTURE_NOISE_019 = preload("res://VFX/textures/T_VFX_Noise_019.png")
const SHADER_BORDER_NEBULA = preload("res://Mapas/shaders/border_nebula.gdshader")
const SHADER_STARFIELD = preload("res://Mapas/shaders/starfield.gdshader")
const SHADER_DOME_STARFIELD = preload("res://Mapas/shaders/dome_starfield.gdshader")
const SHADER_CELESTIAL_PLANET = preload("res://Mapas/shaders/celestial_planet.gdshader")
const SHADER_CELESTIAL_RINGS = preload("res://Mapas/shaders/celestial_rings.gdshader")
const MODEL_PORTAL_ICON = preload("res://assets/Puertas/3D/Puerta2/Puerta2.glb")
const MODEL_VAULT_ICON = preload("res://assets/Contenedores/Baules/3D/Baul1/Baul1.glb")
const MODEL_LOOT_ICON = preload("res://assets/Contenedores/Cofres/3D/Cofre1/Cofre1.glb")
const AMBIENT_BIRDS_FLOCK_SCENE = preload("res://VFX/scenes/environment/AmbientBirdsFlock.tscn")


# Script Base para Mapas Instanciados con Soporte 3D Dinámico.
# Permite definir propiedades específicas por cada nivel y autogenera lienzos 3D.

@export var world_size: float = 4000.0
@export var map_height: float = 4000.0
@export var map_min_x: float = 0.0
@export var map_min_y: float = 0.0
@export var zone_name: String = "SECTOR DESCONOCIDO"
@export var zone_id: Variant = 1:  # Variant: acepta int (zonas normales) y String (arena_x, extract_x)
	set(val):
		var v_str = str(val)
		if "." in v_str and v_str.is_valid_float():
			var v_float = float(v_str)
			if v_float == int(v_float):
				zone_id = int(v_float)
			else:
				zone_id = val
		elif typeof(val) == TYPE_STRING and val.is_valid_int():
			zone_id = int(val)
		else:
			zone_id = val
		if is_node_ready():
			if str(zone_id) == "1" or _is_altar_defense_zone():
				if is_instance_valid(fog_of_war):
					fog_of_war.queue_free()
					fog_of_war = null
					print("[BaseMap] Fog eliminada tras actualizar zone_id = ", zone_id)
@export var scale_factor: float = 0.02 # Relación 2D a 3D
@export var camera_height: float = 30.0
@export var use_orthogonal: bool = false
@export var enable_camera_headlight: bool = false
@export var enable_fog_of_war: bool = true

# Referencias dinámicas
var viewport_container: SubViewportContainer = null
var sub_viewport: SubViewport = null
var camera_3d: Camera3D = null
var asteroids_3d: Node3D = null
var player_node: Node2D = null
var border_ring_node: Node3D = null
var rock_data_list: Array = []
var multimeshes: Dictionary = {}
var rock_angle: float = 0.0
var fog_of_war: FogOfWarManager = null

# Sistema de Cielo Dinámico y Ciclo Atmosférico AAA
var _sky_cycle_time: float = 0.0
var _sky_cycle_speed: float = 1.0 # 1.0 = normal (ciclo completo de 4 minutos)
var _current_sky_weights: Vector4 = Vector4(1.0, 0.0, 0.0, 0.0)
var celestial_planet: Node3D = null
var _cached_sky_dir_light: DirectionalLight3D = null
var _cached_sky_world_env: WorldEnvironment = null

# correction_z dinámico: 1.0 / sin(tilt_angle) calculado desde la inclinación real de la cámara
var correction_z: float = 1.41421356

# v420.5: Cursor 3D World-Space (estilo LoL/Dota2)
# Vive en el SubViewport — se mueve via raycast al plano Y=0 cada frame.
# Elimina todas las conversiones Screen→Canvas→SubViewport que causaban desfase.
var cursor_3d: Node3D = null
var mouse_world_pos_3d: Vector3 = Vector3.ZERO   # Posición 3D exacta del cursor en el mundo
var mouse_world_pos_2d: Vector2 = Vector2.ZERO   # Equivalente en espacio lógico 2D del mapa
var _has_custom_3d_scene: bool = false
var terrain_node: Node3D = null
# v530.0: Muros perimetrales 2D que bloquean exactamente en el borde de la nebulosa (0..map_width, 0..map_height)
# v531.0: Nebulosa FANTASMA — solo visual para saber límites aproximados (pixeles del AdminDash).
# Si enable_physical_border=false, NO hay colisión ni choque; puedes atravesar libremente.
@export var enable_physical_border: bool = false # false = fantasma visual-only, true = choque duro
var _perimeter_walls_2d: Array = []

# Límites de zoom de cámara optimizados y consistentes
const MIN_CAM_ZOOM: float = 0.18
const MAX_CAM_ZOOM: float = 0.44  # v1000.5: Acortado (antes 0.55) para evitar zoom out excesivo
const DEFAULT_CAM_ZOOM: float = 0.35

var fixed_cam_zoom: float = DEFAULT_CAM_ZOOM

# Variables para Cámara Híbrida (1ª / 3ª Persona WoW-Style)
var hybrid_cam_h: float = 180.0
var hybrid_cam_v: float = 12.0
var _lmb_dragging: bool = false
var _lmb_drag_last: Vector2 = Vector2.ZERO
var use_hybrid_camera: bool = false
var _smoothed_target_3d: Vector3 = Vector3.ZERO
var _smoothed_yaw: float = 0.0
var _camera_initialized: bool = false
var _classic_cam_smoothed_y: float = -999.0
@export var terrain_collision_height_threshold: float = 0.8
@export var ambient_rat_count: int = 8
@export var ambient_scorpion_count: int = 8
@export var ambient_birds_enabled: bool = true
@export var ambient_bird_flocks_count: int = 1
@export var max_ship_terrain_height: float = 0.8





# Free Camera (orbit/free mode) — toggle con tecla O
var free_cam_active: bool = false
var free_cam_h: float = 0.0    # ángulo horizontal en grados (0 = vista por defecto idéntica a cámara fija)
var free_cam_v: float = 25.0   # ángulo vertical (25° = inclinación de la cámara fija original)
var free_cam_zoom: float = 17.5
var free_cam_center: Vector3 = Vector3.ZERO
var free_orbit_mode: bool = true  # true=orbita jugador, false=libre (WASD)
var _mid_dragging: bool = false
var _drag_last: Vector2 = Vector2.ZERO

var _was_mobile_camera_edit: int = 0

# v600.0: OccluderFader - paredes/objetos que se hacen transparentes (A+B dither) cuando tapan la cámara
var _occluder_fader: OccluderFader = null
const OccluderFaderScript = preload("res://scripts/systems/OccluderFader.gd")
const MAP_RAT_SCRIPT = preload("res://scripts/entities/MapRat.gd")
const MAP_SCORPION_SCRIPT = preload("res://scripts/entities/MapScorpion.gd")
const ROCK_SPIDER_SCRIPT = preload("res://scripts/entities/RockCritter_Spider.gd")
const ROCK_WORM_SCRIPT = preload("res://scripts/entities/RockCritter_Worm.gd")
const CRITTER_CULL_DIST := 140.0
var custom_scene_instance: Node = null


# Referencia a la textura de fondo principal
@onready var map_background: TextureRect = get_node_or_null("ParallaxBackground/MapWorldLayer/MapBackground")

func _ready():
	# Ajustar automáticamente el fondo al tamaño del mundo si es necesario
	if is_instance_valid(map_background):
		map_background.visible = false
		adjust_background()
		
	# Configurar acciones de input para cámara libre
	_register_input_actions()
		
	# Configurar el lienzo 3D dinámico si no existe en la escena inmediatamente
	_setup_3d_dynamic()
	
	# Restaurar estado de cámara de la sesión actual (persiste entre warps)
	_restore_camera_state()
	
	# v307.0: Inyectar luz de cámara frontal (Headlight) si no existe ya en la cámara para evitar naves negras
	if enable_camera_headlight and is_instance_valid(camera_3d) and not camera_3d.has_node("CameraHeadlight"):
		var headlight = DirectionalLight3D.new()
		headlight.name = "CameraHeadlight"
		headlight.light_color = Color(0.9, 0.95, 1.0)
		headlight.light_energy = 0.3
		headlight.light_specular = 0.1
		headlight.shadow_enabled = false
		camera_3d.add_child(headlight)
		
	# Si mobile edit mode está activo en Settings, forzar cámara libre
	var sm_init = get_node_or_null("/root/SettingsManager")
	var is_mob_cam_edit = 0
	if sm_init and "mobile_camera_edit_enabled" in sm_init:
		is_mob_cam_edit = int(sm_init.mobile_camera_edit_enabled)
	if sm_init and sm_init.mobile_mode:
		free_cam_active = (is_mob_cam_edit != 0)
		_was_mobile_camera_edit = is_mob_cam_edit
		emit_signal("camera_mode_changed", free_cam_active)
	
	# Establecer metadato estático autoritario para sincronizar con proyectiles y entidades
	self.set_meta("correction_z", correction_z)
	
	# v430.1: Conectar señales de sincronización de configuración del servidor
	if NetworkManager:
		if not NetworkManager.config_updated.is_connected(_on_network_config_updated):
			NetworkManager.config_updated.connect(_on_network_config_updated)
		if not NetworkManager.admin_config_updated.is_connected(_on_network_config_updated):
			NetworkManager.admin_config_updated.connect(_on_network_config_updated)
			
	# v650.0: Deshabilitar niebla de guerra en el Lobby (zona 1) por ser mapa amistoso
	# v770.1: Deshabilitar también en Defensa del Altar (sin exploración, combate directo por oleadas)
	# v770.8: Forzar desactivado para 11 incluso si FULL_CONFIG aún no llegó y limpiar cualquier fog preexistente
	if str(zone_id) == "11":
		enable_fog_of_war = false
		if is_instance_valid(fog_of_war):
			fog_of_war.queue_free()
			fog_of_war = null
	if enable_fog_of_war and str(zone_id) != "1" and not _is_altar_defense_zone():
		_setup_fog_of_war()
	else:
		# Asegurar que no quede fog residual en altar/lobby
		if is_instance_valid(fog_of_war):
			fog_of_war.queue_free()
			fog_of_war = null
		# También limpiar quad del FogOfWar en la cámara si quedó huérfano
		if is_instance_valid(camera_3d):
			var fq = camera_3d.get_node_or_null("FogOfWarQuad")
			if is_instance_valid(fq):
				fq.queue_free()
		if is_instance_valid(sub_viewport):
			var fv = sub_viewport.get_node_or_null("FogOfWarVolume3D")
			if is_instance_valid(fv):
				fv.queue_free()
			var fp = sub_viewport.get_node_or_null("FogOfWarPlane")
			if is_instance_valid(fp):
				fp.queue_free()
	
	# v600.0: Inicializar sistema de oclusión (A+B dither) - sin romper nada, solo overlay
	_setup_occluder_fader()
	# v770.8: Si es altar, forzar iluminación idéntica a Mapa2 (sobrescribe custom 2.0->1.1)
	if _is_altar_defense_zone() or str(zone_id) == "11":
		_force_altar_lighting_to_map2()

# Helper para detectar zona Defensa del Altar (reutiliza FULL_CONFIG dinámico)
# v770.5: fallback a "11" si FULL_CONFIG aún no llegó (evita que fog se active en primer frame)
func _is_altar_defense_zone() -> bool:
	var zid = str(zone_id)
	if "." in zid and zid.is_valid_float():
		var zf = float(zid)
		if zf == int(zf):
			zid = str(int(zf))
	if zid == "11":
		return true
	var full_cfg = GameConstants.get("FULL_CONFIG")
	if full_cfg and full_cfg.has("gameModes") and full_cfg.gameModes.has("altar_defense"):
		var ad_maps = full_cfg.gameModes.altar_defense.get("maps", [])
		for m in ad_maps:
			if str(m) == zid:
				return true
	return false

# Registrar acciones de input para cámara libre si no existen
func _register_input_actions():
	if not InputMap.has_action("toggle_free_camera"):
		InputMap.add_action("toggle_free_camera")
		var ev = InputEventKey.new()
		ev.keycode = KEY_O
		InputMap.action_add_event("toggle_free_camera", ev)

func _force_altar_lighting_to_map2():
	# v770.8: Fuerza iluminación idéntica a Mapa2 (copia exacta de MapEditor3D_2_Mapa_2.tscn)
	# Mapa2: DirectionalLight transform 45° isométrica, color 1.0/0.95/0.9 energy 1.6 bias 0.02 normal_bias 0.5
	if not is_instance_valid(sub_viewport):
		return
	var nodes = []
	nodes.append_array(sub_viewport.find_children("*", "DirectionalLight3D", true, false))
	# También buscar en custom_scene_instance por si está bajo otro root
	if is_instance_valid(custom_scene_instance):
		nodes.append_array(custom_scene_instance.find_children("*", "DirectionalLight3D", true, false))
	for n in nodes:
		if n is DirectionalLight3D:
			var light = n as DirectionalLight3D
			light.light_color = Color(1.0, 0.95, 0.9, 1.0)
			light.light_energy = 1.6
			light.light_specular = 0.3
			var sm_altar = get_node_or_null("/root/SettingsManager")
			var q_altar = sm_altar.get_graphics_quality() if sm_altar else 1
			light.shadow_enabled = (q_altar > 0)
			light.shadow_bias = 0.02
			light.shadow_normal_bias = 0.5
			light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
			light.directional_shadow_max_distance = 65.0
			# Transform estándar de Mapa2
			light.transform = Transform3D(Vector3(0.70710677, 0, -0.70710677), Vector3(-0.5, 0.70710677, -0.5), Vector3(0.5, 0.70710677, 0.5), Vector3.ZERO)
			print("[BaseMap] Iluminación altar forzada a Mapa2 para ", n.get_path())
	var envs = []
	envs.append_array(sub_viewport.find_children("*", "WorldEnvironment", true, false))
	if is_instance_valid(custom_scene_instance):
		envs.append_array(custom_scene_instance.find_children("*", "WorldEnvironment", true, false))
	for e in envs:
		if e is WorldEnvironment and is_instance_valid(e.environment):
			var env = e.environment
			env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
			env.ambient_light_color = Color(0.3, 0.32, 0.4)
			env.ambient_light_energy = 1.5
			env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
			env.adjustment_enabled = true
			env.adjustment_contrast = 1.1
			env.adjustment_saturation = 1.05
			print("[BaseMap] Ambiente altar forzado a Mapa2 para ", e.get_path())

func _setup_fog_of_war():
	# v650.0: Deshabilitar niebla de guerra en el Lobby (zona 1) por ser mapa amistoso
	# v770.1: Y en Defensa del Altar (combate sin niebla, igual que pide el usuario)
	# v770.5: fallback 11 para cubrir primer frame sin FULL_CONFIG
	if str(zone_id) == "1" or _is_altar_defense_zone():
		if is_instance_valid(fog_of_war):
			fog_of_war.queue_free()
			fog_of_war = null
			print("[BaseMap] Niebla desactivada para zona ", zone_id, " (lobby/altar)")
		return
	if not is_instance_valid(camera_3d):
		return
	if is_instance_valid(fog_of_war):
		fog_of_war.queue_free()
		
	fog_of_war = FogOfWarManager.new()
	fog_of_war.name = "FogOfWarManager"
	add_child(fog_of_war)
	fog_of_war.setup(self)
	print("[BaseMap] Sistema de Niebla de Guerra AAA inicializado.")

# v600.0: Sistema de Oclusión A+B (geométrico + dither) - No toca materiales base, solo overlay
func _setup_occluder_fader():
	if is_instance_valid(_occluder_fader):
		return
	if not OccluderFaderScript:
		return
	_occluder_fader = OccluderFaderScript.new()
	_occluder_fader.name = "OccluderFader"
	add_child(_occluder_fader)
	print("[BaseMap] OccluderFader (A+B dither) inicializado - paredes se desvanecen sin romper sorting.")

func _clear_occluders():
	if is_instance_valid(_occluder_fader):
		_occluder_fader.clear_all()

func adjust_background():
	_setup_starfield()
	if is_instance_valid(map_background):
		# v311.1: Adaptar fondo dinámicamente al tamaño del mundo con un margen del 50%
		var bg_margin = world_size * 0.5
		map_background.offset_left = -bg_margin
		map_background.offset_top = -bg_margin
		map_background.offset_right = world_size + bg_margin
		map_background.offset_bottom = world_size + bg_margin
	
	# v306.3: Consolidar el sistema de Lienzo Único registrando el mapa en el grupo global
	add_to_group("map")

	# v400.4: Diferir el inicio un frame completo para esperar a que la escena vieja se destruya y libere del árbol
	_deferred_ready()

func _deferred_ready():
	print("[BaseMap _deferred_ready] Entrando a deferred ready. Esperando process_frame...")
	await get_tree().process_frame
	
	# v770.12: Re-sincronizar el zoom de la cámara con el alto real de pantalla ya renderizado
	# Evita que al warpear a un mapa la cámara inicie calculada con alto fallback (1080p) y requiera scroll para corregirse.
	if free_cam_active or use_hybrid_camera:
		_sync_zooms_from_free()
	else:
		_sync_free_from_fixed()
	
	print("[BaseMap _deferred_ready] process_frame completado. Llamando a _spawn_map_objects...")
	_spawn_map_objects()
	_create_sky_dome()
	_create_celestial_planet()

func _setup_starfield():
	var bg = get_node_or_null("ParallaxBackground/StaticLayer/SpaceBG")
	if is_instance_valid(bg):
		bg.visible = false

func _create_sky_dome():
	if not is_instance_valid(sub_viewport):
		return
	var existing = sub_viewport.get_node_or_null("SkyDome")
	if is_instance_valid(existing):
		return
	var dome = MeshInstance3D.new()
	dome.name = "SkyDome"
	var mesh = SphereMesh.new()
	mesh.radius = 250.0
	mesh.height = 500.0
	mesh.radial_segments = 24
	mesh.rings = 16
	mesh.flip_faces = true
	var mat = ShaderMaterial.new()
	mat.shader = SHADER_DOME_STARFIELD
	mat.render_priority = -128
	dome.material_override = mat
	dome.mesh = mesh
	sub_viewport.add_child(dome)
	
	# La cúpula estelar siempre debe estar visible como fondo espacial base para evitar "Hall of Mirrors"
	dome.visible = true
	_update_dome_stars_parameter(dome)
	print("[BaseMap] Cúpula estelar 3D creada y configurada.")

func _update_dome_stars_parameter(dome: MeshInstance3D):
	var show_s = true
	var show_fx = true
	var sm = get_node_or_null("/root/SettingsManager")
	if sm:
		if "show_stars" in sm:
			show_s = sm.show_stars
		if "show_sky_effects" in sm:
			show_fx = sm.show_sky_effects
		if sm.get_graphics_quality() == 0:
			show_fx = false
	var mat = dome.material_override
	if mat is ShaderMaterial:
		mat.set_shader_parameter("u_show_stars", 1.0 if show_s else 0.0)
		mat.set_shader_parameter("u_show_sky_effects", 1.0 if show_fx else 0.0)

func update_sky_dome_visibility():
	if not is_instance_valid(sub_viewport):
		return
	var dome = sub_viewport.get_node_or_null("SkyDome")
	if is_instance_valid(dome):
		dome.visible = true # Siempre visible para evitar "Hall of Mirrors"
		_update_dome_stars_parameter(dome)
		print("[BaseMap] Parámetros visuales de cúpula estelar actualizados.")
	_update_celestial_planet_visibility()

func _create_celestial_planet():
	if not is_instance_valid(sub_viewport):
		return
	var existing = sub_viewport.get_node_or_null("CelestialPlanet")
	if is_instance_valid(existing):
		celestial_planet = existing
		return

	celestial_planet = Node3D.new()
	celestial_planet.name = "CelestialPlanet"

	# 1. Cuerpo del Planeta: Esfera 3D con sombreado marciano procedural en la gama de los rojos
	var planet_mesh = MeshInstance3D.new()
	planet_mesh.name = "PlanetSphere"
	var sphere = SphereMesh.new()
	sphere.radius = 14.0
	sphere.height = 28.0
	sphere.radial_segments = 32
	sphere.rings = 16
	planet_mesh.mesh = sphere
	var mat_planet = ShaderMaterial.new()
	mat_planet.shader = SHADER_CELESTIAL_PLANET
	mat_planet.render_priority = -120
	planet_mesh.material_override = mat_planet
	celestial_planet.add_child(planet_mesh)

	# 2. Cinturón de rocas low-poly (MultiMesh = 1 draw call y ~4,800 triángulos totales)
	var rock_orbit = Node3D.new()
	rock_orbit.name = "RockOrbit"
	rock_orbit.rotation_degrees = Vector3(65.0, 25.0, 0.0)

	var num_rocks = 160
	var rock_mm = MultiMeshInstance3D.new()
	rock_mm.name = "RockMultiMesh"
	rock_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var mm = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.instance_count = num_rocks
	mm.visible_instance_count = num_rocks

	var rock_mesh = SphereMesh.new()
	rock_mesh.radius = 0.5
	rock_mesh.height = 0.85
	rock_mesh.radial_segments = 5
	rock_mesh.rings = 3
	mm.mesh = rock_mesh

	var rock_mat = StandardMaterial3D.new()
	rock_mat.albedo_color = Color(0.45, 0.32, 0.25)
	rock_mat.disable_fog = true
	rock_mat.render_priority = -118
	rock_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rock_mm.material_override = rock_mat

	for i in range(num_rocks):
		var a = randf() * TAU
		var d = pow(randf(), 0.6) * 17.0 + 17.0
		var s = randf_range(0.25, 0.9)
		var pos = Vector3(cos(a) * d, sin(a) * d, randf_range(-1.8, 1.8) * (1.0 - (d - 17.0) / 34.0))
		var rot = Vector3(randf() * TAU, randf() * TAU, randf() * TAU)
		var t = Transform3D(Basis.from_euler(rot), pos)
		t = t.scaled(Vector3(s * randf_range(0.8, 1.3), s * randf_range(0.6, 1.1), s * randf_range(0.8, 1.3)))
		mm.set_instance_transform(i, t)

	rock_mm.multimesh = mm
	rock_orbit.add_child(rock_mm)
	celestial_planet.add_child(rock_orbit)

	sub_viewport.add_child(celestial_planet)
	_update_celestial_planet_visibility()
	print("[BaseMap] Planeta Marte con Anillo Espeso y Órbita Rocosa creado en la escena.")

func _configure_celestial_rock_materials(node: Node) -> void:
	if node is MeshInstance3D:
		var mi = node as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for s in range(mi.get_surface_override_material_count()):
			var mat = mi.get_surface_override_material(s)
			if mat is StandardMaterial3D:
				var m_clone = mat.duplicate() as StandardMaterial3D
				m_clone.disable_fog = true
				m_clone.render_priority = -118
				m_clone.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
				m_clone.emission_enabled = true
				m_clone.emission = Color(0.24, 0.16, 0.12)
				m_clone.emission_energy_multiplier = 0.6
				mi.set_surface_override_material(s, m_clone)
		var active_mat = mi.material_override
		if active_mat is StandardMaterial3D:
			var m_clone = active_mat.duplicate() as StandardMaterial3D
			m_clone.disable_fog = true
			m_clone.render_priority = -118
			m_clone.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
			m_clone.emission_enabled = true
			m_clone.emission = Color(0.24, 0.16, 0.12)
			m_clone.emission_energy_multiplier = 0.6
			mi.material_override = m_clone
		elif active_mat == null and mi.mesh != null:
			for s in range(mi.mesh.get_surface_count()):
				var s_mat = mi.mesh.surface_get_material(s)
				if s_mat is StandardMaterial3D:
					var m_clone = s_mat.duplicate() as StandardMaterial3D
					m_clone.disable_fog = true
					m_clone.render_priority = -118
					m_clone.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
					m_clone.emission_enabled = true
					m_clone.emission = Color(0.24, 0.16, 0.12)
					m_clone.emission_energy_multiplier = 0.6
					mi.set_surface_override_material(s, m_clone)
				elif s_mat == null:
					var fallback_mat = StandardMaterial3D.new()
					fallback_mat.albedo_color = Color(0.55, 0.42, 0.35)
					fallback_mat.disable_fog = true
					fallback_mat.render_priority = -118
					fallback_mat.emission_enabled = true
					fallback_mat.emission = Color(0.24, 0.16, 0.12)
					fallback_mat.emission_energy_multiplier = 0.6
					mi.set_surface_override_material(s, fallback_mat)
	for child in node.get_children():
		_configure_celestial_rock_materials(child)

func _update_celestial_planet_visibility():
	if not is_instance_valid(celestial_planet):
		return
	var show_fx = true
	var sm = get_node_or_null("/root/SettingsManager")
	if sm:
		if "show_sky_effects" in sm:
			show_fx = sm.show_sky_effects
		if sm.get_graphics_quality() == 0:
			show_fx = false
	celestial_planet.visible = show_fx

func _process_sky_atmosphere_cycle(delta: float, dome: MeshInstance3D):
	if not is_instance_valid(dome):
		return
	var mat = dome.material_override as ShaderMaterial
	if not is_instance_valid(mat):
		return
		
	_sky_cycle_time += delta
	
	# Período de ciclo completo: 240 segundos (4 minutos)
	const CYCLE_DURATION = 240.0
	var progress = fposmod(_sky_cycle_time * _sky_cycle_speed, CYCLE_DURATION) / CYCLE_DURATION
	
	# 4 estados cíclicos:
	# 0: Noche Profunda -> 1: Amanecer Dorado -> 2: Día Astral -> 3: Tormenta de Auroras -> 0: Noche
	var p4 = progress * 4.0
	var state_idx = int(p4) % 4
	var t = fposmod(p4, 1.0)
	# Curva de suavizado Hermite (smoothstep)
	t = t * t * (3.0 - 2.0 * t)
	
	var w = Vector4.ZERO
	if state_idx == 0:
		w = Vector4(1.0 - t, t, 0.0, 0.0)
	elif state_idx == 1:
		w = Vector4(0.0, 1.0 - t, t, 0.0)
	elif state_idx == 2:
		w = Vector4(0.0, 0.0, 1.0 - t, t)
	else:
		w = Vector4(t, 0.0, 0.0, 1.0 - t)
		
	_current_sky_weights = w
	
	mat.set_shader_parameter("u_cycle_time", _sky_cycle_time)
	mat.set_shader_parameter("u_cycle_progress", progress)
	mat.set_shader_parameter("u_state_weights", w)
	
	# Colores cinematográficos de luz estelar/solar y ambiente por cada estado
	# Noche: Luz estelar fría plateada, ambiente azul/gris
	var col_light_night = Color(0.88, 0.92, 1.0)
	var col_amb_night = Color(0.24, 0.26, 0.38)
	
	# Amanecer: Luz solar dorada cálida, ambiente ámbar sutil
	var col_light_dawn = Color(1.0, 0.90, 0.78)
	var col_amb_dawn = Color(0.32, 0.28, 0.36)
	
	# Día Astral: Luz limpia brillante, ambiente zafiro
	var col_light_day = Color(1.0, 0.97, 0.92)
	var col_amb_day = Color(0.28, 0.32, 0.44)
	
	# Aurora: Luz cósmica mística turquesa/cian, ambiente etéreo
	var col_light_aurora = Color(0.85, 0.98, 0.95)
	var col_amb_aurora = Color(0.25, 0.32, 0.40)
	
	# Colores de bruma de horizonte (coinciden exactamente con el shader del cielo para fundir el suelo de forma invisible)
	var col_fog_night = Color(0.06, 0.08, 0.14)
	var col_fog_dawn = Color(0.28, 0.14, 0.06)
	var col_fog_day = Color(0.14, 0.22, 0.36)
	var col_fog_aurora = Color(0.04, 0.22, 0.25)

	var target_light = col_light_night * w.x + col_light_dawn * w.y + col_light_day * w.z + col_light_aurora * w.w
	var target_amb = col_amb_night * w.x + col_amb_dawn * w.y + col_amb_day * w.z + col_amb_aurora * w.w
	var target_fog = col_fog_night * w.x + col_fog_dawn * w.y + col_fog_day * w.z + col_fog_aurora * w.w
	
	if is_instance_valid(sub_viewport):
		# 1. Luz Direccional (Sol/Estrella del sector) - Cacheados para evitar find_children en cada frame
		if not is_instance_valid(_cached_sky_dir_light):
			for child in sub_viewport.find_children("*", "DirectionalLight3D", true, false):
				if child is DirectionalLight3D:
					_cached_sky_dir_light = child
					break
		if is_instance_valid(_cached_sky_dir_light):
			_cached_sky_dir_light.light_color = _cached_sky_dir_light.light_color.lerp(target_light, delta * 0.5)
			
		# 2. Luz Ambiental (WorldEnvironment) - Cacheados para evitar find_children en cada frame
		if not is_instance_valid(_cached_sky_world_env):
			for env_node in sub_viewport.find_children("*", "WorldEnvironment", true, false):
				if env_node is WorldEnvironment and is_instance_valid(env_node.environment):
					_cached_sky_world_env = env_node
					break
		if is_instance_valid(_cached_sky_world_env) and is_instance_valid(_cached_sky_world_env.environment):
			var env = _cached_sky_world_env.environment
			env.ambient_light_color = env.ambient_light_color.lerp(target_amb, delta * 0.5)
			if env.ambient_light_energy < 1.3:
				env.ambient_light_energy = 1.5
			# Armonización de niebla con el horizonte:
			if env.fog_enabled:
				env.fog_light_color = env.fog_light_color.lerp(target_fog, delta * 0.5)

		# 3. Posicionamiento en el plano visual alejado en la escena, traslación celeste y órbita rocosa
		if is_instance_valid(celestial_planet):
			var show_fx = true
			var sm = get_node_or_null("/root/SettingsManager")
			if sm and "show_sky_effects" in sm:
				show_fx = sm.show_sky_effects
			celestial_planet.visible = show_fx
			
			if show_fx:
				# A. POSICIONAMIENTO FÍSICO EN LA ESCENA (ALEJADO EN EL FIRMAMENTO COMO ESTABA ANTES):
				# Anclado con respecto al centro del mapa / posición del jugador en el horizonte lejano
				var target_center = free_cam_center
				if not is_instance_valid(player_node):
					var players = get_tree().get_nodes_in_group("player")
					if players.size() > 0:
						player_node = players[0]
				if is_instance_valid(player_node):
					var pp = player_node.position
					target_center = Vector3(pp.x * scale_factor, 0.0, pp.y * scale_factor * correction_z)
				
				# B. TRASLACIÓN CONTINUA EN EL PLANO VISUAL ASTRONÓMICO:
				# Se traslada lentamente a lo largo del firmamento noreste
				var trans_p = _sky_cycle_time * 0.012
				var celestial_x = 92.0 + sin(trans_p) * 42.0
				var celestial_y = 80.0 + cos(trans_p * 0.6) * 8.0
				var celestial_z = -160.0 + cos(trans_p) * 16.0
				
				celestial_planet.global_position = target_center + Vector3(celestial_x, celestial_y, celestial_z)
				
				# C. ROTACIÓN SUAVE DE LA ESFERA Y CINTURÓN DE ROCAS:
				var sphere_node = celestial_planet.get_node_or_null("PlanetSphere")
				if is_instance_valid(sphere_node):
					sphere_node.rotate_y(delta * 0.005)
					if sphere_node is MeshInstance3D and sphere_node.material_override is ShaderMaterial:
						(sphere_node.material_override as ShaderMaterial).set_shader_parameter("u_time", _sky_cycle_time)

				var rock_orbit = celestial_planet.get_node_or_null("RockOrbit") as Node3D
				if is_instance_valid(rock_orbit):
					# Las rocas orbitan suavemente en el plano del anillo (1 draw call, 0 costo CPU, 0 re-upload a VRAM)
					rock_orbit.rotate_object_local(Vector3.FORWARD, delta * 0.007)

				# D. ROTACIÓN Y WOBBLE LEVE DEL PLANETA:
				var wobble_angle = sin(_sky_cycle_time * 0.08) * 0.03
				var wobble_tilt = cos(_sky_cycle_time * 0.06) * 0.02
				celestial_planet.rotation_degrees = Vector3(wobble_tilt * 57.2958, celestial_planet.rotation_degrees.y + delta * 0.003, wobble_angle * 57.2958)

func setup_map():
	_classic_cam_smoothed_y = -999.0
	_cached_sky_dir_light = null
	_cached_sky_world_env = null
	_setup_dynamic_3d_map_layout()

func _on_network_config_updated(_config):
	print("[BaseMap] Configuración del servidor recibida. Regenerando layout 3D...")
	_setup_dynamic_3d_map_layout()
	_update_doors_warp_metadata()
func _setup_dynamic_3d_map_layout():
	# Obtener dimensiones dinámicas del mapa desde MAPS_CONFIG (AdminDash Cartografia)
	# v530.0: Se calcula ANTES de verificar sub_viewport para que el muro 2D siempre se genere (no depende del lienzo 3D)
	var local_map_width = world_size
	var local_map_height = world_size
	var z_id_str = str(zone_id)
	if "." in z_id_str and z_id_str.is_valid_float():
		var z_float = float(z_id_str)
		if z_float == int(z_float):
			z_id_str = str(int(z_float))
			
	var map_cfg = {}
	if GameConstants.MAPS_CONFIG.has(z_id_str):
		map_cfg = GameConstants.MAPS_CONFIG[z_id_str]
		if map_cfg.has("minX"):
			map_min_x = float(map_cfg.minX)
		if map_cfg.has("minY"):
			map_min_y = float(map_cfg.minY)
		if map_cfg.has("width") and float(map_cfg.width) > 0:
			local_map_width = float(map_cfg.width)
			local_map_height = float(map_cfg.width)
			world_size = local_map_width
			self.map_height = local_map_height
		if map_cfg.has("height") and float(map_cfg.height) > 0:
			local_map_height = float(map_cfg.height)
			self.map_height = local_map_height
	else:
		# Sin config (arenas dinámicas, extracción) — reflejar world_size en map_height para consistencia
		self.map_height = local_map_height

	# v531.0: Nebulosa FANTASMA — solo visual. Si enable_physical_border==false, NO crea muros (puedes atravesar).
	# ANTES de cualquier return pero solo si el choque está habilitado. Visual (NebulaWalls 3D) sigue siempre.
	if not enable_physical_border:
		_clear_perimeter_collisions_2d()
		# Opcional: log solo una vez para saber que está en modo fantasma
		if _perimeter_walls_2d.size() == 0 and local_map_width > 0:
			print("[BaseMap] Nebulosa modo FANTASMA (visual-only): ", local_map_width, "x", local_map_height, " — sin colisión, paso libre")
	else:
		if _perimeter_walls_2d.size() == 0:
			_create_perimeter_collisions_2d(local_map_width, local_map_height)
		else:
			_update_perimeter_collisions_2d(local_map_width, local_map_height)

	# Sincronizar exports para que Player.gd lea map_height correctamente (fix rectangular)
	self.map_height = local_map_height
	self.world_size = local_map_width

	if is_instance_valid(sub_viewport):
		var old_auto = sub_viewport.get_node_or_null("NebulaWalls_Auto")
		if is_instance_valid(old_auto):
			old_auto.queue_free()
		var old_walls = sub_viewport.find_child("NebulaWalls", true, false)
		if is_instance_valid(old_walls):
			old_walls.queue_free()

	var margin_2d = max(world_size * 3.0, 20000.0)
	var ground_size_x = (local_map_width + margin_2d * 2.0) * scale_factor
	var ground_size_z = (local_map_height + margin_2d * 2.0) * scale_factor * correction_z
	var center_x = (local_map_width / 2.0) * scale_factor
	var center_z = (local_map_height / 2.0) * scale_factor * correction_z
	var y_ground = 0.0



	var fog_start_3d = max(local_map_width * scale_factor * 0.25, 15.0)
	var fog_end_3d = max(local_map_width * scale_factor * 0.75, 60.0)

	# Variables locales declaradas al inicio de la función para evitar shadowing / re-declaraciones
	var plane_mesh: PlaneMesh = null
	var ground_mat: Material = null

	# v500.0: Buscar Ground3D (ya sea directo en viewport o dentro de la escena personalizada del editor)
	var existing_ground = sub_viewport.find_child("Ground3D", true, false) if is_instance_valid(sub_viewport) else null
	if is_instance_valid(existing_ground):
		if not existing_ground.visible:
			print("[BaseMap] Ground3D personalizado está desactivado (visible = false). Omitiendo.")
			return
			
		# Si existe pero está vacío (sirve de placeholder), rellenarlo dinámicamente con la malla y nebulosas por defecto del Lobby
		var ground_mesh = existing_ground.get_node_or_null("GroundMesh")
		if not is_instance_valid(ground_mesh):
			print("[BaseMap] Ground3D personalizado detectado como placeholder. Generando malla y nebulosas del Lobby...")
			ground_mesh = MeshInstance3D.new()
			ground_mesh.name = "GroundMesh"
			plane_mesh = PlaneMesh.new()
			plane_mesh.size = Vector2(ground_size_x, ground_size_z)
			ground_mesh.mesh = plane_mesh
			ground_mesh.position = Vector3.ZERO # Local al placeholder
			
			ground_mat = _create_ground_material()
			_apply_ground_fog(ground_mat, fog_start_3d, fog_end_3d)
			ground_mesh.material_override = ground_mat
			existing_ground.add_child(ground_mesh)
			
			# Posicionar el placeholder en el centro
			existing_ground.position = Vector3(center_x, y_ground, center_z)
		else:
			# Si ya tiene la malla, simplemente redimensionar
			_resize_existing_ground(existing_ground, ground_size_x, ground_size_z, center_x, center_z, y_ground, local_map_width, local_map_height, fog_start_3d, fog_end_3d)
		return

	# v500.2: Opción para omitir la creación del suelo decorativo gris por defecto
	var hide_default_ground = map_cfg.get("hideDefaultGround", false)
	if hide_default_ground or _has_custom_3d_scene:
		print("[BaseMap] Suelo genérico omitido (hideDefaultGround o escena 3D personalizada activa).")
		return

	# Crear suelo 3D decorativo (superficie estelar / lunar)
	var ground_root = Node3D.new()
	ground_root.name = "Ground3D"
	sub_viewport.add_child(ground_root)

	var mesh_instance = MeshInstance3D.new()
	mesh_instance.name = "GroundMesh"
	plane_mesh = PlaneMesh.new()
	plane_mesh.size = Vector2(ground_size_x, ground_size_z)
	mesh_instance.mesh = plane_mesh
	mesh_instance.position = Vector3(center_x, y_ground, center_z)

	ground_mat = _create_ground_material()
	_apply_ground_fog(ground_mat, fog_start_3d, fog_end_3d)
	mesh_instance.material_override = ground_mat
	ground_root.add_child(mesh_instance)

func _resize_existing_ground(ground_root: Node3D, gs_x: float, gs_z: float, cx: float, cz: float, y: float, _map_w: float, _map_h: float, fog_start: float, fog_end: float):
	var mesh_node = ground_root.get_node_or_null("GroundMesh")
	if is_instance_valid(mesh_node) and mesh_node is MeshInstance3D:
		var pm = mesh_node.mesh
		if pm is PlaneMesh:
			pm.size = Vector2(gs_x, gs_z)
		mesh_node.position = Vector3(cx, y, cz)
		var ground_mat = _create_ground_material()
		_apply_ground_fog(ground_mat, fog_start, fog_end)
		mesh_node.material_override = ground_mat

	var walls = ground_root.get_node_or_null("NebulaWalls")
	if is_instance_valid(walls):
		walls.queue_free()

func _resize_quad(parent: Node3D, node_name: String, size: Vector2, pos: Vector3, rot: Vector3, mat: Material = null):
	var node = parent.get_node_or_null(node_name)
	if is_instance_valid(node) and node is MeshInstance3D:
		var mesh = node.mesh
		if mesh is QuadMesh:
			mesh.size = size
		node.position = pos
		node.rotation_degrees = rot
		if mat:
			node.material_override = mat

func _ensure_standalone_nebula_walls(_map_w: float, _map_h: float, _fog_start: float, _fog_end: float):
	if is_instance_valid(sub_viewport):
		var auto_root = sub_viewport.get_node_or_null("NebulaWalls_Auto")
		if is_instance_valid(auto_root):
			auto_root.queue_free()

func _update_standalone_nebula_walls(root: Node3D, map_w: float, map_h: float, fog_end: float):
	if not is_instance_valid(root):
		return
	var wall_height = 50.0
	var y_wall = wall_height * 0.3
	var min_x = 0.0
	var max_x = map_w * scale_factor
	var min_z = 0.0
	var max_z = map_h * scale_factor * correction_z
	var nebula_width = fog_end * 0.8
	var wall_mat = _create_nebula_material()
	if wall_mat is ShaderMaterial:
		wall_mat.set_shader_parameter("u_alpha_scale", 1.15)
	_resize_quad(root, "WallTop", Vector2(max_x - min_x + nebula_width * 2.0, wall_height), Vector3((max_x + min_x) / 2.0, y_wall, min_z), Vector3.ZERO, wall_mat)
	_resize_quad(root, "WallBottom", Vector2(max_x - min_x + nebula_width * 2.0, wall_height), Vector3((max_x + min_x) / 2.0, y_wall, max_z), Vector3.ZERO, wall_mat)
	_resize_quad(root, "WallLeft", Vector2(max_z - min_z + nebula_width * 2.0, wall_height), Vector3(min_x, y_wall, (max_z + min_z) / 2.0), Vector3(0, 90, 0), wall_mat)
	_resize_quad(root, "WallRight", Vector2(max_z - min_z + nebula_width * 2.0, wall_height), Vector3(max_x, y_wall, (max_z + min_z) / 2.0), Vector3(0, 90, 0), wall_mat)
	print("[BaseMap] NebulaWalls_Auto actualizada: ", map_w, "x", map_h)

func _create_ground_material() -> Material:
	# v530.1: Piso negro plano — el usuario pidió fondo negro sin textura ni líneas diagonales
	var mat = StandardMaterial3D.new()
	mat.albedo_color = Color(0.0, 0.0, 0.0, 1.0)
	mat.roughness = 1.0
	mat.metallic = 0.0
	mat.metallic_specular = 0.0
	mat.emission_enabled = false
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat

func _apply_ground_fog(mat: Material, fog_start: float, fog_end: float):
	# v530.1: Con piso negro plano la niebla es innecesaria; si es ShaderMaterial (mapas viejos), mantener compatibilidad
	if mat is ShaderMaterial:
		mat.set_shader_parameter("u_fog_start", fog_start)
		mat.set_shader_parameter("u_fog_end", fog_end)
		mat.set_shader_parameter("u_fog_color", Color(0.0, 0.0, 0.0, 1.0))
		mat.set_shader_parameter("u_horizon_glow_color", Vector3(0.0, 0.0, 0.0))

func _create_nebula_material() -> ShaderMaterial:
	var mat = ShaderMaterial.new()
	mat.shader = SHADER_BORDER_NEBULA
	mat.set_shader_parameter("u_noise_tex", TEXTURE_NOISE_019)
	mat.set_shader_parameter("u_color_a", Color(0.12, 0.01, 0.22, 0.6))
	mat.set_shader_parameter("u_color_b", Color(0.01, 0.18, 0.38, 0.35))
	mat.set_shader_parameter("u_color_c", Color(0.45, 0.03, 0.28, 0.4))
	mat.set_shader_parameter("u_speed", 0.3)
	mat.set_shader_parameter("u_alpha_scale", 0.9)
	mat.set_shader_parameter("u_horizon_fade", 0.5)
	return mat

func _create_nebula_wall(parent: Node3D, name_str: String, size: Vector2, pos: Vector3, rot: Vector3, mat: Material):
	var wall = MeshInstance3D.new()
	wall.name = name_str
	var mesh = QuadMesh.new()
	mesh.size = size
	wall.mesh = mesh
	wall.material_override = mat
	wall.position = pos
	wall.rotation_degrees = rot
	parent.add_child(wall)

# v530.0: Limpia los muros 2D del perímetro anterior (evita duplicados al cambiar de zona o hot-reload de config)
func _clear_perimeter_collisions_2d():
	for w in _perimeter_walls_2d:
		if is_instance_valid(w):
			w.queue_free()
	_perimeter_walls_2d.clear()
	# Fallback por si quedaron nodos huérfanos con el nombre antiguo
	for child in get_children():
		if child.name.begins_with("Perimeter"):
			child.queue_free()

# v530.0: Crea 4 StaticBody2D exactamente en los bordes lógicos del mapa (0..map_w, 0..map_h)
# Son los que hacen que el jugador "choque" con la nebulosa. Grosor 80px evita túnel a alta velocidad.
# v531.0: Si enable_physical_border==false, esta función es no-op (fantasma visual-only)
func _create_perimeter_collisions_2d(map_w: float, map_h: float):
	if not enable_physical_border:
		return
	_clear_perimeter_collisions_2d()
	if map_w <= 0 or map_h <= 0:
		return
	var thickness: float = 80.0
	var walls_data = [
		{"name": "PerimeterTop", "size": Vector2(map_w + thickness * 2.0, thickness), "pos": Vector2(map_w * 0.5, -thickness * 0.5)},
		{"name": "PerimeterBottom", "size": Vector2(map_w + thickness * 2.0, thickness), "pos": Vector2(map_w * 0.5, map_h + thickness * 0.5)},
		{"name": "PerimeterLeft", "size": Vector2(thickness, map_h + thickness * 2.0), "pos": Vector2(-thickness * 0.5, map_h * 0.5)},
		{"name": "PerimeterRight", "size": Vector2(thickness, map_h + thickness * 2.0), "pos": Vector2(map_w + thickness * 0.5, map_h * 0.5)},
	]
	for wd in walls_data:
		var body = StaticBody2D.new()
		body.name = wd.name
		body.collision_layer = 2
		body.collision_mask = 0
		body.add_to_group("perimeter_wall")
		var col = CollisionShape2D.new()
		var rect = RectangleShape2D.new()
		rect.size = wd.size
		col.shape = rect
		body.add_child(col)
		body.position = wd.pos
		add_child(body)
		_perimeter_walls_2d.append(body)
	print("[BaseMap] Muros perimetrales 2D creados (choque con nebulosa): ", map_w, "x", map_h, " grosor ", thickness)

# v530.0: Actualiza la posición/tamaño de los muros perimetrales ya existentes (hot-reload sin recrear)
# v531.0: Si fantasma, limpiar y salir
func _update_perimeter_collisions_2d(map_w: float, map_h: float):
	if not enable_physical_border:
		_clear_perimeter_collisions_2d()
		return
	if _perimeter_walls_2d.size() != 4:
		_create_perimeter_collisions_2d(map_w, map_h)
		return
	var thickness: float = 80.0
	var idx = 0
	for wd in [
		{"size": Vector2(map_w + thickness * 2.0, thickness), "pos": Vector2(map_w * 0.5, -thickness * 0.5)},
		{"size": Vector2(map_w + thickness * 2.0, thickness), "pos": Vector2(map_w * 0.5, map_h + thickness * 0.5)},
		{"size": Vector2(thickness, map_h + thickness * 2.0), "pos": Vector2(-thickness * 0.5, map_h * 0.5)},
		{"size": Vector2(thickness, map_h + thickness * 2.0), "pos": Vector2(map_w + thickness * 0.5, map_h * 0.5)},
	]:
		var body = _perimeter_walls_2d[idx]
		if is_instance_valid(body):
			body.position = wd.pos
			var col = body.get_child(0) as CollisionShape2D
			if col and col.shape is RectangleShape2D:
				(col.shape as RectangleShape2D).size = wd.size
		idx += 1

# v530.1: Deja el piso negro plano — quita el azul y las líneas diagonales de GridVisual / GroundPlane en escenas pre-diseñadas
func _fix_scene_floor_to_black(root: Node):
	if not is_instance_valid(root):
		return
	var stack: Array = [root]
	while stack.size() > 0:
		var n = stack.pop_back() as Node
		if n is MeshInstance3D:
			var m = n as MeshInstance3D
			# GridVisual y GroundPlane son los que traen el azul (0.05,0.08,0.15) y la malla subdividida
			if m.name == "GridVisual" or m.name == "GroundPlane" or m.name.begins_with("Grid"):
				if OS.get_name() == "Web":
					m.visible = true
					var ground_mat = StandardMaterial3D.new()
					var alb_tex: Texture2D = null
					var nrm_tex: Texture2D = null
					var z_id = str(zone_id)
					if z_id == "1":
						if ResourceLoader.exists("res://Mapas/assets/Mapa1/Terreno/Placa de Metal Poly/Normal + Albedo/packed_albedo_height.png"):
							alb_tex = load("res://Mapas/assets/Mapa1/Terreno/Placa de Metal Poly/Normal + Albedo/packed_albedo_height.png")
						if ResourceLoader.exists("res://Mapas/assets/Mapa1/Terreno/Placa de Metal Poly/Normal + Albedo/packed_normal_roughness.png"):
							nrm_tex = load("res://Mapas/assets/Mapa1/Terreno/Placa de Metal Poly/Normal + Albedo/packed_normal_roughness.png")
						ground_mat.uv1_scale = Vector3(120, 120, 1)
					elif z_id == "2":
						if ResourceLoader.exists("res://Mapas/assets/Mapa2/Terreno/rock023_alb_ht.png"):
							alb_tex = load("res://Mapas/assets/Mapa2/Terreno/rock023_alb_ht.png")
						if ResourceLoader.exists("res://Mapas/assets/Mapa2/Terreno/rock023_nrm_rgh.png"):
							nrm_tex = load("res://Mapas/assets/Mapa2/Terreno/rock023_nrm_rgh.png")
						ground_mat.uv1_scale = Vector3(150, 150, 1)
					elif z_id == "3":
						if ResourceLoader.exists("res://Mapas/assets/Mapa3/Terreno/Rocas de arena costeras/Normal + Albedo/Rocas de Arena Costeras.png"):
							alb_tex = load("res://Mapas/assets/Mapa3/Terreno/Rocas de arena costeras/Normal + Albedo/Rocas de Arena Costeras.png")
						if ResourceLoader.exists("res://Mapas/assets/Mapa3/Terreno/Rocas de arena costeras/Normal + Albedo/packed_normal_roughness.png"):
							nrm_tex = load("res://Mapas/assets/Mapa3/Terreno/Rocas de arena costeras/Normal + Albedo/packed_normal_roughness.png")
						ground_mat.uv1_scale = Vector3(150, 150, 1)
					elif z_id == "4":
						if ResourceLoader.exists("res://Mapas/assets/Mapa4/Terreno/Placa Metalica Poly/Normal + Albedo/packed_albedo_height.png"):
							alb_tex = load("res://Mapas/assets/Mapa4/Terreno/Placa Metalica Poly/Normal + Albedo/packed_albedo_height.png")
						if ResourceLoader.exists("res://Mapas/assets/Mapa4/Terreno/Placa Metalica Poly/Normal + Albedo/packed_normal_roughness.png"):
							nrm_tex = load("res://Mapas/assets/Mapa4/Terreno/Placa Metalica Poly/Normal + Albedo/packed_normal_roughness.png")
						ground_mat.uv1_scale = Vector3(85, 85, 1)
					else:
						if ResourceLoader.exists("res://Mapas/assets/Mapa2/Terreno/rock023_alb_ht.png"):
							alb_tex = load("res://Mapas/assets/Mapa2/Terreno/rock023_alb_ht.png")
						ground_mat.uv1_scale = Vector3(150, 150, 1)
					
					if alb_tex:
						ground_mat.albedo_texture = alb_tex
						ground_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
					else:
						ground_mat.albedo_color = Color(0.2, 0.22, 0.25, 1.0)
					if nrm_tex:
						ground_mat.normal_enabled = true
						ground_mat.normal_texture = nrm_tex
					ground_mat.roughness = 0.88
					ground_mat.metallic = 0.08
					ground_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
					m.material_override = ground_mat
					if m.mesh is PlaneMesh:
						m.mesh.subdivide_width = 1
						m.mesh.subdivide_depth = 1
					print("[BaseMap] Web: GridVisual/GroundPlane configurado con textura de terreno (zona ", z_id, "): ", m.get_path())
				else:
					var black = StandardMaterial3D.new()
					black.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
					black.albedo_color = Color(0.0, 0.0, 0.0, 1.0)
					black.roughness = 1.0
					black.metallic = 0.0
					black.emission_enabled = false
					black.cull_mode = BaseMaterial3D.CULL_DISABLED
					m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					m.material_override = black
					# Quitar subdivisión aparente: si es PlaneMesh, reducir a 1x1 para que sea perfectamente plano
					if m.mesh is PlaneMesh:
						m.mesh.subdivide_width = 1
						m.mesh.subdivide_depth = 1
					print("[BaseMap] GridVisual/GroundPlane forzado a negro plano: ", m.get_path())
		for child in n.get_children():
			stack.append(child)


func _resolve_map_editor_path(z_id: String) -> String:
	# v530.2: Resolver path del MapEditor3D con fallbacks (Loby es excepción: MapEditor3D_1_Loby.tscn)
	# v770.2: Añadir soporte para mapas de evento (Evento_1_Extraccion, Evento_2_Defensa_Altar, Evento_3_PVP) - igual que Mapa_2
	var candidates: Array[String] = []
	if z_id == "1":
		candidates = [
			"res://Mapas/editor_3d/MapEditor3D_1_Loby.tscn",
			"res://Mapas/editor_3d/MapEditor3D_1_Lobby.tscn",
			"res://Mapas/editor_3d/MapEditor3D_1_Mapa_1.tscn",
			"res://Mapas/editor_3d/MapEditor3D_1_Loby.scn",
			"res://Mapas/editor_3d/MapEditor3D_1_Mapa_1.scn"
		]
	else:
		candidates = [
			"res://Mapas/editor_3d/MapEditor3D_" + z_id + "_Mapa_" + z_id + ".tscn",
			"res://Mapas/editor_3d/MapEditor3D_" + z_id + "_Mapa_" + z_id + ".scn",
			"res://Mapas/editor_3d/MapEditor3D_" + z_id + "_Loby.tscn",
			"res://Mapas/editor_3d/MapEditor3D_" + z_id + "_Lobby.tscn"
		]
		# v770.2: Eventos — buscar por tipo antes de fallback genérico (funciona exactamente igual que Mapa2)
		# Se resuelve dinámicamente según FULL_CONFIG para no hardcodear IDs
		var full_cfg = GameConstants.get("FULL_CONFIG")
		if full_cfg and full_cfg.has("gameModes"):
			# Defensa del Altar
			if full_cfg.gameModes.has("altar_defense"):
				var ad_maps = full_cfg.gameModes.altar_defense.get("maps", [])
				var is_ad = false
				for m in ad_maps:
					if str(m) == z_id:
						is_ad = true
						break
				if is_ad:
					candidates.push_front("res://Mapas/editor_3d/MapEditor3D_Evento_2_Defensa_Altar.tscn")
			# Extracción
			if full_cfg.gameModes.has("extraction"):
				var ext = full_cfg.gameModes.extraction
				var ext_maps = ext.get("maps", [])
				if typeof(ext_maps) == TYPE_ARRAY:
					var is_ext = false
					for m in ext_maps:
						if str(m) == z_id:
							is_ext = true
							break
					if is_ext:
						candidates.push_front("res://Mapas/editor_3d/MapEditor3D_Evento_1_Extraccion.tscn")
			# Arenas PVP
			if full_cfg.gameModes.has("arenas"):
				var am = full_cfg.gameModes.arenas.get("maps", [])
				var is_ar = false
				for m in am:
					if str(m) == z_id:
						is_ar = true
						break
				if is_ar:
					candidates.push_front("res://Mapas/editor_3d/MapEditor3D_Evento_3_PVP.tscn")
		# Fallbacks estáticos por si FULL_CONFIG aún no llegó (carga inicial)
		if z_id == "13":
			if not "res://Mapas/editor_3d/MapEditor3D_13_Dungeon_2.tscn" in candidates:
				candidates.push_front("res://Mapas/editor_3d/MapEditor3D_13_Dungeon_2.tscn")
		if z_id == "12":
			if not "res://Mapas/editor_3d/MapEditor3D_12_Dungeon_1.tscn" in candidates:
				candidates.push_front("res://Mapas/editor_3d/MapEditor3D_12_Dungeon_1.tscn")
		if z_id == "11":
			if not "res://Mapas/editor_3d/MapEditor3D_Evento_2_Defensa_Altar.tscn" in candidates:
				candidates.push_front("res://Mapas/editor_3d/MapEditor3D_Evento_2_Defensa_Altar.tscn")
		if z_id == "10":
			if not "res://Mapas/editor_3d/MapEditor3D_Evento_1_Extraccion.tscn" in candidates:
				candidates.push_front("res://Mapas/editor_3d/MapEditor3D_Evento_1_Extraccion.tscn")
		if z_id == "9":
			if not "res://Mapas/editor_3d/MapEditor3D_Evento_3_PVP.tscn" in candidates:
				candidates.push_front("res://Mapas/editor_3d/MapEditor3D_Evento_3_PVP.tscn")
	for p in candidates:
		if ResourceLoader.exists(p):
			return p
	return candidates[0]

func _setup_3d_dynamic():
	var z_id_str = str(zone_id)
	if "." in z_id_str and z_id_str.is_valid_float():
		var z_float = float(z_id_str)
		if z_float == int(z_float):
			z_id_str = str(int(z_float))
	var scene_3d_path = _resolve_map_editor_path(z_id_str)
	_has_custom_3d_scene = ResourceLoader.exists(scene_3d_path)
	var ui_scale_3d := float(ProjectSettings.get_setting("display/window/stretch/scale", 1.0))

	# Si ya existe ViewportCanvas en la escena (como en Map_Extraction), vincular referencias y retornar
	var existing_canvas = get_node_or_null("ViewportCanvas")
	if is_instance_valid(existing_canvas):
		viewport_container = existing_canvas.get_node_or_null("SubViewportContainer")
		if is_instance_valid(viewport_container):
			viewport_container.stretch = true
			viewport_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
			viewport_container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			# v1001.0: Desacople UI/3D. El contenedor crece en unidades locales por
			# display/window/stretch/scale y se dibuja a esa misma escala, de modo que
			# el SubViewport sigue renderizando a resolucion plena (1920x1080) mientras
			# la UI vive en el espacio de contenido reducido (1422x800).
			if ui_scale_3d > 0.0 and ui_scale_3d != 1.0:
				viewport_container.anchor_right *= ui_scale_3d
				viewport_container.anchor_bottom *= ui_scale_3d
				viewport_container.pivot_offset = Vector2.ZERO
				viewport_container.scale = Vector2.ONE / ui_scale_3d
			sub_viewport = viewport_container.get_node_or_null("SubViewport")
			if is_instance_valid(sub_viewport):
				sub_viewport.transparent_bg = true
				sub_viewport.own_world_3d = true
				sub_viewport.handle_input_locally = false
				sub_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
				if "physics_interpolation_mode" in sub_viewport:
					sub_viewport.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
				camera_3d = sub_viewport.get_node_or_null("Camera3D")
				if is_instance_valid(camera_3d) and enable_camera_headlight:
					_apply_camera_headlight(camera_3d)
				asteroids_3d = sub_viewport.get_node_or_null("Asteroids3D")
				
				# Cargar escena 3D del editor de forma síncrona.
				# La cámara (camera_3d) ya está en el árbol, por lo que Terrain3D puede inicializarse sin problemas.
				# Eliminamos los nodos duplicados de la instancia ANTES de agregarla al Viewport para evitar parpadeos y conflictos.
				if ResourceLoader.exists(scene_3d_path):
					var scene_res = load(scene_3d_path)
					if scene_res:
						var scene_inst = scene_res.instantiate()
						
						var ed_cam = scene_inst.get_node_or_null("Camera3D")
						if is_instance_valid(ed_cam):
							scene_inst.remove_child(ed_cam)
							ed_cam.queue_free()
							
						_disable_physics_interpolation_recursive(scene_inst)
						sub_viewport.add_child(scene_inst)
						custom_scene_instance = scene_inst
						_has_custom_3d_scene = true
						print("[BaseMap] Cargada escena 3D pre-diseñada en canvas existente (síncrono): ", scene_3d_path)
						
						# Buscar y registrar el nodo de Terrain3D
						terrain_node = _find_terrain_node_recursive(scene_inst)
						if is_instance_valid(terrain_node):
							print("[BaseMap] Vinculado Terrain3D en canvas existente. Clase: ", terrain_node.get_class())
							_optimize_terrain_node(terrain_node)
						
						# v530.1: Piso negro plano
						_fix_scene_floor_to_black(scene_inst)
				
				# Aplicar iluminación mejorada cenital de arriba y ambiental de soporte siempre
				_apply_ambient_and_zenith_lights(sub_viewport)
				
				# Precalentar pool de VFX en este SubViewport (evita freeze del primer tiro de láser)
				if VFXSystem and VFXSystem.has_method("prewarm_vfx_pool_for_subviewport"):
					VFXSystem.prewarm_vfx_pool_for_subviewport(sub_viewport)
				
				# Crear cursor 3D world-space
				_create_world_cursor()
		return

	# Si es un mapa 2D puro (Lobby, Default, etc.), crear lienzo 3D de alta gama programáticamente
	print("[BaseMap] Generando lienzo 3D autoritario para el Mapa: ", zone_name)
	var canvas = CanvasLayer.new()
	canvas.name = "ViewportCanvas"
	canvas.layer = -5
	add_child(canvas)
	
	viewport_container = SubViewportContainer.new()
	viewport_container.name = "SubViewportContainer"
	viewport_container.grow_horizontal = Control.GROW_DIRECTION_BOTH
	viewport_container.grow_vertical = Control.GROW_DIRECTION_BOTH
	viewport_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	viewport_container.stretch = true
	canvas.add_child(viewport_container)
	viewport_container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# v1001.0: Desacople UI/3D (ver comentario en el path de canvas existente).
	if ui_scale_3d > 0.0 and ui_scale_3d != 1.0:
		viewport_container.anchor_right *= ui_scale_3d
		viewport_container.anchor_bottom *= ui_scale_3d
		viewport_container.pivot_offset = Vector2.ZERO
		viewport_container.scale = Vector2.ONE / ui_scale_3d
	
	sub_viewport = SubViewport.new()
	sub_viewport.name = "SubViewport"
	sub_viewport.transparent_bg = true
	sub_viewport.own_world_3d = true
	sub_viewport.handle_input_locally = false
	sub_viewport.size = get_viewport().size
	sub_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	if "physics_interpolation_mode" in sub_viewport:
		sub_viewport.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	viewport_container.add_child(sub_viewport)
	
	# Cámara 3D ortogonal de perspectiva bloqueada (Mirando hacia abajo en el eje Y)
	# ¡CREADA ANTES de instanciar la escena 3D para que Terrain3D registre la cámara activa correctamente!
	camera_3d = Camera3D.new()
	camera_3d.name = "Camera3D"
	camera_3d.fov = 55.0
	camera_3d.transform = Transform3D(
		Basis(
			Vector3(1, 0, 0),
			Vector3(0, 0, -1),
			Vector3(0, 1, 0)
		),
		Vector3.ZERO
	)
	camera_3d.current = true
	sub_viewport.add_child(camera_3d)
	if enable_camera_headlight:
		_apply_camera_headlight(camera_3d)

	# Cargar escena 3D del editor de forma síncrona
	# La cámara (camera_3d) ya está en el árbol, por lo que Terrain3D puede inicializarse sin problemas.
	# Eliminamos los nodos duplicados de la instancia ANTES de agregarla al Viewport para evitar parpadeos y conflictos.
	if ResourceLoader.exists(scene_3d_path):
		var scene_res = load(scene_3d_path)
		if scene_res:
			var scene_inst = scene_res.instantiate()
			
			var ed_cam = scene_inst.get_node_or_null("Camera3D")
			if is_instance_valid(ed_cam):
				scene_inst.remove_child(ed_cam)
				ed_cam.queue_free()
				
			_disable_physics_interpolation_recursive(scene_inst)
			sub_viewport.add_child(scene_inst)
			custom_scene_instance = scene_inst
			_has_custom_3d_scene = true
			print("[BaseMap] Cargada escena 3D pre-diseñada (síncrono): ", scene_3d_path)
			
			# Buscar y registrar el nodo de Terrain3D
			terrain_node = _find_terrain_node_recursive(scene_inst)
			if is_instance_valid(terrain_node):
				print("[BaseMap] Vinculado Terrain3D de la escena personalizada. Clase: ", terrain_node.get_class())
				_optimize_terrain_node(terrain_node)
			
			# v530.1: Piso negro plano
			_fix_scene_floor_to_black(scene_inst)

	_apply_ambient_and_zenith_lights(sub_viewport)
	
	# Precalentar pool de VFX en este SubViewport (evita freeze del primer tiro de láser)
	if VFXSystem and VFXSystem.has_method("prewarm_vfx_pool_for_subviewport"):
		VFXSystem.prewarm_vfx_pool_for_subviewport(sub_viewport)
	
	# Crear cursor 3D world-space
	_create_world_cursor()
		
	# Manejar redimensionamiento de pantalla de forma reactiva
	var root_vp := get_tree().get_root()
	if is_instance_valid(root_vp) and not root_vp.size_changed.is_connected(_on_root_viewport_size_changed):
		root_vp.size_changed.connect(_on_root_viewport_size_changed)
 

# v500.8: Obtiene la altura real del Terrain3D en un punto lógico 2D
func get_terrain_height_at_pos(pos_2d: Vector2) -> float:
	if is_instance_valid(terrain_node):
		var pos_3d = Vector3(pos_2d.x * scale_factor, 0.0, pos_2d.y * scale_factor * correction_z)
		var height = 0.0
		
		# v1000.0: Soporte multi-versión resiliente (data en v1.0.2+, storage en v0.9, o método directo)
		height = TerrainCollisionBaker2D.get_height_at_3d_pos(terrain_node, pos_3d)
		
		if is_nan(height) or is_inf(height):
			height = 0.0
			
		return height
			
	return 0.0

# v500.8: Busca recursivamente cualquier nodo de clase o nombre "Terrain3D" de forma robusta
func _find_terrain_node_recursive(node: Node) -> Node:
	if not is_instance_valid(node):
		return null
	if node.is_class("Terrain3D") or "Terrain3D" in node.name:
		return node
	for child in node.get_children():
		var found = _find_terrain_node_recursive(child)
		if found:
			return found
	return null

# v905.1: Optimizar Terrain3D desactivando la proyección de sombras (el suelo es la base 2.5D, no proyecta sombras hacia abajo)
func _optimize_terrain_node(t_node: Node) -> void:
	if not is_instance_valid(t_node):
		return
	if OS.get_name() == "Web":
		if "visible" in t_node:
			t_node.visible = false
		t_node.set_process(false)
		t_node.set_physics_process(false)
		print("[BaseMap] Web: Terrain3D desactivado (usando piso texturizado PBR compatible con WebGL2).")
		return
	if "cast_shadow" in t_node:
		t_node.set("cast_shadow", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	elif t_node.has_method("set_cast_shadows"):
		t_node.set_cast_shadows(false)
	print("[BaseMap] Terrain3D optimizado: proyección de sombras desactivada (piso base 2.5D).")

# Desactivar recursivamente interpolación de físicas en nodos 3D/terreno para evitar warnings deprecados en Godot 4.7
static func _disable_physics_interpolation_recursive(node: Node) -> void:
	if not is_instance_valid(node):
		return
	if "physics_interpolation_mode" in node:
		node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	for child in node.get_children():
		_disable_physics_interpolation_recursive(child)
 

func _apply_ambient_and_zenith_lights(sub_vp: SubViewport):
	if not is_instance_valid(sub_vp):
		return

		
	# Verificar si la escena personalizada ya tiene su propio WorldEnvironment
	var has_custom_env = false
	for child in sub_vp.get_children():
		if child.name != "Camera3D" and child.name != "SkyDome" and child.name != "WorldCursor3D" and child.name != "WorldEnvironment" and child.name != "DirectionalLight3D":
			if child.find_child("WorldEnvironment", true, false) != null:
				has_custom_env = true
				break

	# Obtener calidad gráfica actual
	var quality = 1 # Por defecto Media
	if get_node_or_null("/root/SettingsManager"):
		quality = SettingsManager.get_graphics_quality()

	var is_mobile_device = OS.has_feature("mobile") or OS.has_feature("android") or OS.has_feature("ios")

	var current_renderer = ""
	if ProjectSettings.has_setting("rendering/renderer/rendering_method"):
		current_renderer = ProjectSettings.get_setting("rendering/renderer/rendering_method")
		
	# 1. WorldEnvironment (Asegurar luz ambiental clara de soporte duplicada)
	if not has_custom_env:
		var env_node = sub_vp.get_node_or_null("WorldEnvironment")
		if not is_instance_valid(env_node):
			env_node = WorldEnvironment.new()
			env_node.name = "WorldEnvironment"
			sub_vp.add_child(env_node)
			
		var env = env_node.environment
		if is_instance_valid(env):
			env = env.duplicate()
			env_node.environment = env
		else:
			env = Environment.new()
			env_node.environment = env
			
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color(0.28, 0.30, 0.42) # Espacio azul/gris suave pero iluminado
		env.ambient_light_energy = 1.5 # Alta energía base para que los modelos nunca queden a oscuras

		env.tonemap_mode = Environment.TONE_MAPPER_FILMIC

		# Configuración de GLOW (Efecto de brillo) según calidad
		if quality == 0:
			env.glow_enabled = false
		else:
			env.glow_enabled = true
			if is_mobile_device:
				env.glow_intensity = 0.5
				env.glow_strength = 1.0
				env.glow_bloom = 0.10
			else:
				env.glow_intensity = 0.6
				env.glow_strength = 1.2
				env.glow_bloom = 0.15
			env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
			env.glow_hdr_threshold = 1.2

		env.adjustment_enabled = true
		env.adjustment_contrast = 1.1
		env.adjustment_saturation = 1.05

		# Habilitar oclusión ambiental (SSAO) e iluminación indirecta (SSIL) según calidad y renderizador activo
		var ssao_active = false
		var ssil_active = false
		
		# SSAO y SSIL no están soportados en el renderizador gl_compatibility
		if current_renderer != "gl_compatibility":
			if quality == 1: # Media
				ssao_active = true
			elif quality == 2: # Alta
				ssao_active = true
				ssil_active = true
				
		env.ssao_enabled = ssao_active
		if ssao_active:
			env.ssao_intensity = 1.5
			env.ssao_power = 1.2
			env.ssao_detail = 0.5
			
		# SSIL sólo está disponible en Forward+
		if current_renderer == "forward_plus":
			env.ssil_enabled = ssil_active
			if ssil_active:
				env.ssil_intensity = 1.0
	else:
		# Si la escena personalizada ya tiene WorldEnvironment, nos aseguramos de que el por defecto no interfiera
		# y aplicamos los recortes de calidad gráfica (glow/ssao/volumetric_fog) sobre el personalizado.
		var env_node = sub_vp.get_node_or_null("WorldEnvironment")
		if is_instance_valid(env_node):
			env_node.queue_free()
		for custom_env_node in sub_vp.find_children("*", "WorldEnvironment", true, false):
			if custom_env_node is WorldEnvironment and custom_env_node != env_node and is_instance_valid(custom_env_node.environment):
				var c_env = custom_env_node.environment
				c_env.volumetric_fog_enabled = false
				if current_renderer == "gl_compatibility":
					c_env.ssao_enabled = false
					c_env.ssil_enabled = false
				if quality == 0:
					c_env.glow_enabled = false
					c_env.ssao_enabled = false
					c_env.ssil_enabled = false

	# Configuración de Render Scale y Calidad 3D en el Viewport (se aplica independientemente del Env)
	# Para dispositivos de gama baja (calidad = 0), bajamos la resolución de renderizado 3D al 30% (muy liviano, se ve pixelado pero corre fluido)
	# Para calidad media, al 60%. Para calidad alta, al 100% en PC y 75% en Celular.
	# Nota: Esto no afecta las letras/HUD/UI, que siguen viéndose perfectamente nítidos y legibles.
	var render_scale = 0.60
	var sm = get_node_or_null("/root/SettingsManager")
	if sm and "render_scale_3d" in sm:
		render_scale = sm.render_scale_3d
	else:
		if quality == 0:
			render_scale = 0.35 if is_mobile_device else 0.30
		elif quality == 1:
			render_scale = 0.60
		elif quality == 2:
			render_scale = 0.75 if is_mobile_device else 1.0

	var scale_mode = Viewport.SCALING_3D_MODE_BILINEAR
	var msaa_mode = Viewport.MSAA_DISABLED
	var screen_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	var lod_threshold = 8.0 # Simplifica enormemente los polígonos de los modelos 3D lejanos

	if is_mobile_device:
		# Perfil térmico y de rendimiento optimizado para móviles (pantallas con alta densidad de DPI)
		if quality == 1:
			scale_mode = Viewport.SCALING_3D_MODE_BILINEAR
			msaa_mode = Viewport.MSAA_DISABLED
			screen_aa = Viewport.SCREEN_SPACE_AA_DISABLED
			lod_threshold = 3.5
		elif quality == 2:
			scale_mode = Viewport.SCALING_3D_MODE_BILINEAR
			msaa_mode = Viewport.MSAA_DISABLED # En móviles con >400 DPI, MSAA 2X sobrecalienta sin beneficio visible
			screen_aa = Viewport.SCREEN_SPACE_AA_DISABLED
			lod_threshold = 2.0
	else:
		# Perfil PC intacto (máxima fidelidad gráfica para monitores grandes)
		if quality == 1:
			scale_mode = Viewport.SCALING_3D_MODE_FSR if current_renderer == "forward_plus" else Viewport.SCALING_3D_MODE_BILINEAR
			msaa_mode = Viewport.MSAA_DISABLED
			screen_aa = Viewport.SCREEN_SPACE_AA_FXAA if current_renderer != "gl_compatibility" else Viewport.SCREEN_SPACE_AA_DISABLED
			lod_threshold = 2.0
		elif quality == 2:
			scale_mode = Viewport.SCALING_3D_MODE_FSR if current_renderer == "forward_plus" else Viewport.SCALING_3D_MODE_BILINEAR
			msaa_mode = Viewport.MSAA_DISABLED if current_renderer == "gl_compatibility" else Viewport.MSAA_2X
			screen_aa = Viewport.SCREEN_SPACE_AA_FXAA if current_renderer != "gl_compatibility" else Viewport.SCREEN_SPACE_AA_DISABLED
			lod_threshold = 1.5

	sub_vp.scaling_3d_scale = render_scale
	sub_vp.scaling_3d_mode = scale_mode
	sub_vp.msaa_3d = msaa_mode
	sub_vp.screen_space_aa = screen_aa
	sub_vp.mesh_lod_threshold = lod_threshold

	# Verificar si la escena personalizada ya tiene su propia DirectionalLight3D
	var has_custom_light = false
	for child in sub_vp.get_children():
		if child.name != "Camera3D" and child.name != "SkyDome" and child.name != "WorldCursor3D" and child.name != "WorldEnvironment" and child.name != "DirectionalLight3D":
			if child.find_child("DirectionalLight3D", true, false) != null:
				has_custom_light = true
				break

	for child in sub_vp.get_children():
		if child is Light3D:
			child.shadow_enabled = false

	# 2. Luz Direccional Principal (Simula el sol o estrella del sector)
	if not has_custom_light:
		var main_light = sub_vp.get_node_or_null("DirectionalLight3D")
		if not is_instance_valid(main_light) or not main_light is DirectionalLight3D:
			main_light = DirectionalLight3D.new()
			main_light.name = "DirectionalLight3D"
			sub_vp.add_child(main_light)
			
		# Rotación hacia abajo: -65° en X (iluminación cenital limpia), 35° en Y
		main_light.rotation_degrees = Vector3(-65, 35, 0)
		main_light.light_color = Color(1.0, 0.92, 0.85) # Luz estelar
		main_light.light_energy = 1.1 
		
		# Sombras nativas 3D profesionales según la calidad gráfica del juego
		var native_shadows = true
		if quality == 0: 
			native_shadows = false
				
		main_light.shadow_enabled = native_shadows
		if native_shadows:
			main_light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
			main_light.directional_shadow_max_distance = 50.0 if is_mobile_device else 65.0
			main_light.shadow_bias = 0.04
			main_light.shadow_normal_bias = 1.5
			if is_mobile_device:
				sub_vp.positional_shadow_atlas_size = 1024 if quality == 2 else 512
			else:
				sub_vp.positional_shadow_atlas_size = 2048 if quality == 2 else 1024
			sub_vp.positional_shadow_atlas_16_bits = true
		else:
			sub_vp.positional_shadow_atlas_size = 0
	else:
		# Si la escena ya tiene su luz, nos aseguramos de que la por defecto no interfiera
		var main_light = sub_vp.get_node_or_null("DirectionalLight3D")
		if is_instance_valid(main_light):
			main_light.queue_free()
		# Optimizar sombras según calidad gráfica en la DirectionalLight3D personalizada
		var custom_shadows_enabled = (quality > 0)
		for custom_l in sub_vp.find_children("*", "DirectionalLight3D", true, false):
			if custom_l is DirectionalLight3D:
				custom_l.shadow_enabled = custom_shadows_enabled
				custom_l.directional_shadow_max_distance = 50.0 if is_mobile_device else 65.0
				custom_l.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
		if quality == 0:
			sub_vp.positional_shadow_atlas_size = 0
		elif is_mobile_device:
			sub_vp.positional_shadow_atlas_size = 1024 if quality == 2 else 512
		else:
			sub_vp.positional_shadow_atlas_size = 2048 if quality == 2 else 1024
		sub_vp.positional_shadow_atlas_16_bits = true

	# 3. Limpieza de luces secundarias (GL Compatibility solo soporta 1-2 luces direccionales de forma estable)
	# El relleno ahora se maneja 100% por la luz ambiental del WorldEnvironment
	var fill_light = sub_vp.get_node_or_null("DirectionalLight3D_Fill")
	if is_instance_valid(fill_light):
		fill_light.queue_free()

	var zenith = sub_vp.get_node_or_null("DirectionalLight3D_Zenith")
	if is_instance_valid(zenith):
		zenith.queue_free()

	if _last_applied_quality == -1:
		_last_applied_quality = quality

var _last_applied_quality: int = -1

func update_graphics_quality():
	if is_instance_valid(sub_viewport):
		var sm = get_node_or_null("/root/SettingsManager")
		var q: int = sm.get_graphics_quality() if (sm and sm.has_method("get_graphics_quality")) else 1
		var quality_changed := (_last_applied_quality != -1 and q != _last_applied_quality)
		_apply_ambient_and_zenith_lights(sub_viewport)
		update_sky_dome_visibility()
		if is_instance_valid(fog_of_war) and fog_of_war.has_method("refresh_quality_mode"):
			fog_of_war.refresh_quality_mode()
		_last_applied_quality = q
		if quality_changed and VFXSystem and VFXSystem.has_method("rewarm_shaders_for_quality_change"):
			VFXSystem.rewarm_shaders_for_quality_change(sub_viewport)

func _apply_camera_headlight(cam: Camera3D):
	if not is_instance_valid(cam):
		return
		
	# Limpieza de la luz omni anterior si existía para evitar conflictos
	var old_omni = cam.get_node_or_null("CameraOmniLight")
	if is_instance_valid(old_omni) and old_omni is OmniLight3D:
		old_omni.queue_free()
		
	var headlight = cam.get_node_or_null("CameraHeadlight")
	if is_instance_valid(headlight):
		headlight.queue_free()

# Método para forzar modo 3D perspectiva desde UI (Settings)
func set_camera_2d_mode(_active: bool):
	use_orthogonal = false

func _get_base_height_and_factor() -> Dictionary:
	var viewport_height = 1080.0
	var target_visible_height = viewport_height * scale_factor
	const BASE_FOV = 55.0
	var fov_rad = deg_to_rad(BASE_FOV / 2.0)
	var base_height = target_visible_height / (2.0 * tan(fov_rad))
	var factor = sqrt(1.0 + 1.0 / (tan(deg_to_rad(25.0)) * tan(deg_to_rad(25.0))))
	return {"base_height": base_height, "factor": factor}

func _sync_zooms_from_free():
	var res = _get_base_height_and_factor()
	var min_dist = MIN_CAM_ZOOM * res.base_height * res.factor
	var max_dist = MAX_CAM_ZOOM * res.base_height * res.factor
	free_cam_zoom = clamp(free_cam_zoom, min_dist, max_dist)
	fixed_cam_zoom = free_cam_zoom / (res.base_height * res.factor)

func _sync_free_from_fixed():
	var res = _get_base_height_and_factor()
	free_cam_zoom = fixed_cam_zoom * res.base_height * res.factor
	var min_dist = MIN_CAM_ZOOM * res.base_height * res.factor
	var max_dist = MAX_CAM_ZOOM * res.base_height * res.factor
	free_cam_zoom = clamp(free_cam_zoom, min_dist, max_dist)

# Guardar estado de cámara en SettingsManager (persiste entre mapas, no en disco)
func _save_camera_state():
	if not has_node("/root/SettingsManager"):
		return
	var sm = get_node("/root/SettingsManager")
	sm.cam_fixed_zoom = fixed_cam_zoom
	sm.cam_free_active = free_cam_active
	sm.cam_free_h = free_cam_h
	sm.cam_free_v = free_cam_v
	sm.cam_free_zoom = free_cam_zoom
	sm.cam_free_orbit = free_orbit_mode
	sm.set("cam_use_hybrid", use_hybrid_camera)

func _restore_camera_state():
	if not has_node("/root/SettingsManager"):
		return
	var sm = get_node("/root/SettingsManager")
	if sm.cam_fixed_zoom > MAX_CAM_ZOOM or sm.cam_fixed_zoom < MIN_CAM_ZOOM:
		sm.cam_fixed_zoom = DEFAULT_CAM_ZOOM
	fixed_cam_zoom = clamp(sm.cam_fixed_zoom, MIN_CAM_ZOOM, MAX_CAM_ZOOM)
	free_cam_active = sm.cam_free_active
	emit_signal("camera_mode_changed", free_cam_active)
	free_cam_h = sm.cam_free_h
	free_cam_v = sm.cam_free_v
	free_cam_zoom = sm.cam_free_zoom
	free_orbit_mode = sm.cam_free_orbit
	if sm.get("cam_use_hybrid") != null:
		use_hybrid_camera = sm.get("cam_use_hybrid")
	
	if free_cam_active or use_hybrid_camera:
		_sync_zooms_from_free()
	else:
		_sync_free_from_fixed()
	_save_camera_state()


# Actualizar cámara libre (orbit/free mode)
func _update_free_camera(shake_offset: Vector3 = Vector3.ZERO):
	if not is_instance_valid(camera_3d):
		return
	
	# En orbit mode, el centro sigue al jugador cada frame
	if free_orbit_mode and is_instance_valid(player_node):
		var pp = player_node.global_position
		var base_y = 1.0
		var wr3d = player_node.get("world_root_3d")
		if is_instance_valid(wr3d):
			base_y = wr3d.position.y
		free_cam_center = Vector3(pp.x * scale_factor, base_y, pp.y * scale_factor * correction_z)
	
	# Ángulo FIJO (no relativo a la nave) — la cámara orbita en espacio mundo, no sigue la rotación del barco
	var rad_h = deg_to_rad(free_cam_h)
	var rad_v = deg_to_rad(free_cam_v)
	
	var offset = Vector3(
		free_cam_zoom * cos(rad_v) * sin(rad_h),
		free_cam_zoom * sin(rad_v),
		free_cam_zoom * cos(rad_v) * cos(rad_h)
	)
	
	camera_3d.projection = Camera3D.PROJECTION_PERSPECTIVE
	camera_3d.position = free_cam_center + offset
	camera_3d.look_at(free_cam_center, Vector3.UP)
	# Aplicar sacudida 3D al final
	camera_3d.position += shake_offset
	
	# NO actualizar correction_z global — los assets 3D (portal, paredes, cofres, etc.)
	# se posicionaron con el tilt de la cámara fija. Si lo cambiamos, se desplazan.
	# En su lugar, calculamos uno local solo para la posición del centro si hiciera falta.

# Convierte un vector de dirección de pantalla (UI/HUD 2D) a la dirección correspondiente
# en el plano del mapa 2D según la orientación actual de la Camera3D en tiempo real.
# screen_dir: x > 0 derecha, x < 0 izquierda, y < 0 arriba (al frente), y > 0 abajo (atrás).
func get_camera_oriented_direction(screen_dir: Vector2) -> Vector2:
	if screen_dir == Vector2.ZERO:
		return Vector2.ZERO
		
	if not is_instance_valid(camera_3d):
		return screen_dir
		
	var cam_basis = camera_3d.global_transform.basis
	
	# Vector hacia ADELANTE de la cámara proyectado en el plano horizontal (suelo X-Z)
	# En Godot, -Z es hacia adelante en espacio local de la cámara
	var fwd_3d = Vector3(-cam_basis.z.x, 0.0, -cam_basis.z.z)
	if fwd_3d.length_squared() > 0.0001:
		fwd_3d = fwd_3d.normalized()
	else:
		fwd_3d = Vector3(0, 0, -1)
		
	# Vector hacia la DERECHA de la cámara proyectado en el plano horizontal
	# En Godot, +X es hacia la derecha en espacio local de la cámara
	var rgt_3d = Vector3(cam_basis.x.x, 0.0, cam_basis.x.z)
	if rgt_3d.length_squared() > 0.0001:
		rgt_3d = rgt_3d.normalized()
	else:
		rgt_3d = Vector3(1, 0, 0)
		
	# screen_dir.x: +1 derecha de pantalla
	# screen_dir.y: -1 arriba de pantalla (al frente de la vista) -> -screen_dir.y es positivo
	var move_3d = rgt_3d * screen_dir.x + fwd_3d * (-screen_dir.y)
	
	# Convertir de espacio 3D (X, Z) a coordenadas lógicas 2D del mapa (X_2d, Y_2d)
	# Z_3d = Y_2d * scale_factor * correction_z  ==>  Y_2d = Z_3d / (scale_factor * correction_z)
	var corr = correction_z if correction_z > 0.01 else 1.0
	var dir_2d = Vector2(move_3d.x, move_3d.z / corr)
	if dir_2d.length_squared() > 0.0001:
		return dir_2d.normalized() * screen_dir.length()
	return screen_dir

# v420.5: Convierte posición del mouse en pantalla al espacio del SubViewport.
# Esta es la ÚNICA conversión Screen→SubViewport en todo el sistema.
# Todos los demás sistemas deben usar mouse_world_pos_2d en lugar de hacer su propia conversión.
func _get_subvp_mouse_pos() -> Vector2:
	var mouse = get_viewport().get_mouse_position()
	if not is_instance_valid(viewport_container) or not is_instance_valid(sub_viewport):
		return mouse
	var offset = viewport_container.global_position
	var cont_sz = Vector2(viewport_container.size)
	var sub_sz = Vector2(sub_viewport.size)
	var local = mouse - offset
	# v1001.0: el contenedor puede escalar (desacople UI/3D), pasar de unidades de
	# contenido a unidades locales del contenedor antes de mapear al SubViewport.
	var cont_scale = Vector2(viewport_container.scale)
	if cont_scale.x != 0.0 and cont_scale.y != 0.0:
		local /= cont_scale
	if sub_sz.x > 0 and cont_sz.x > 0 and sub_sz != cont_sz:
		local *= sub_sz / cont_sz
	return local

# v420.5: Crea el cursor 3D world-space dentro del SubViewport.
# Estilo LoL: anillo exterior + cruz central. Vive en Y=0 (plano del suelo).
func _create_world_cursor():
	if not is_instance_valid(sub_viewport):
		return
	# Limpiar cursor viejo si existía
	var old = sub_viewport.get_node_or_null("WorldCursor3D")
	if is_instance_valid(old):
		old.queue_free()

	cursor_3d = Node3D.new()
	cursor_3d.name = "WorldCursor3D"
	cursor_3d.visible = false
	sub_viewport.add_child(cursor_3d)

	# --- Esfera del cursor (SphereMesh) ---
	var sphere = MeshInstance3D.new()
	sphere.name = "CursorSphere"
	var sphere_mesh = SphereMesh.new()
	sphere_mesh.radius = 0.38
	sphere_mesh.height = 0.76
	sphere_mesh.rings = 24
	sphere_mesh.radial_segments = 24
	sphere.mesh = sphere_mesh
	sphere.position.y = 0.38

	var sphere_mat = StandardMaterial3D.new()
	sphere_mat.albedo_color = Color(0.0, 1.0, 0.85, 0.35)
	sphere_mat.emission_enabled = true
	sphere_mat.emission = Color(0.0, 0.9, 0.75)
	sphere_mat.emission_energy_multiplier = 1.5
	sphere_mat.shading_mode = StandardMaterial3D.SHADING_MODE_UNSHADED
	sphere_mat.no_depth_test = false
	sphere_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sphere.material_override = sphere_mat
	cursor_3d.add_child(sphere)

	# --- Cruz central (4 líneas pequeñas como en LoL) ---
	var cross_size = 0.12
	var cross_thickness = 0.035
	for i in range(4):
		var bar = MeshInstance3D.new()
		var box = BoxMesh.new()
		if i < 2:
			box.size = Vector3(cross_size, 0.04, cross_thickness)
		else:
			box.size = Vector3(cross_thickness, 0.04, cross_size)
		bar.mesh = box
		var offset_dist = 0.18
		match i:
			0: bar.position = Vector3(-offset_dist, 0.05, 0)
			1: bar.position = Vector3(offset_dist, 0.05, 0)
			2: bar.position = Vector3(0, 0.05, -offset_dist)
			3: bar.position = Vector3(0, 0.05, offset_dist)
		var bar_mat = StandardMaterial3D.new()
		bar_mat.albedo_color = Color(1.0, 1.0, 1.0, 0.9)
		bar_mat.emission_enabled = true
		bar_mat.emission = Color(0.5, 1.0, 0.9)
		bar_mat.emission_energy_multiplier = 1.5
		bar_mat.shading_mode = StandardMaterial3D.SHADING_MODE_UNSHADED
		bar.material_override = bar_mat
		cursor_3d.add_child(bar)

# v420.5: Actualiza posición del cursor 3D cada frame via raycast al plano Y=0.
# En modo ortogonal (2D), oculta el cursor 3D (el SO se encarga del cursor 2D).
func _update_world_cursor():
	if not is_instance_valid(cursor_3d):
		return

	# Modo 2D: cursor del SO, sin cursor 3D
	if not is_instance_valid(camera_3d):
		cursor_3d.visible = false
		mouse_world_pos_3d = Vector3.ZERO
		mouse_world_pos_2d = Vector2.ZERO
		return

	# Raycast: mouse → SubViewport → cámara 3D → plano Y=0
	var sub_px = _get_subvp_mouse_pos()
	var ray_from = camera_3d.project_ray_origin(sub_px)
	var ray_dir = camera_3d.project_ray_normal(sub_px)
	var hit = Plane(Vector3.UP, 0.0).intersects_ray(ray_from, ray_dir * 2000.0)

	if hit != null:
		mouse_world_pos_3d = hit
		mouse_world_pos_2d = Vector2(hit.x / scale_factor, hit.z / (scale_factor * correction_z))
		cursor_3d.global_position = Vector3(hit.x, 0.05, hit.z)
		cursor_3d.visible = true
	else:
		cursor_3d.visible = false


var _cached_settings_mgr: Node = null
var _cached_sky_dome: Node3D = null
var _last_fov_vsize: Vector2 = Vector2.ZERO
var _doors_prox_timer: float = 0.0

func _process(_delta):

		
	# Sincronizar toggle de edición de cámara móvil desde SettingsManager (cacheado)
	if not is_instance_valid(_cached_settings_mgr):
		_cached_settings_mgr = get_node_or_null("/root/SettingsManager")
	var sm = _cached_settings_mgr
	if sm and sm.mobile_mode and "mobile_camera_edit_enabled" in sm:
		if sm.mobile_camera_edit_enabled != _was_mobile_camera_edit:
			_on_mobile_camera_edit_toggled(sm.mobile_camera_edit_enabled)

	# v2.4: Comparar como string para evitar el error 'String' and 'int' cuando zone_id es "extract_X" o "arena_X"
	if str(zone_id) == "100":
		return
		
	# Cúpula estelar sigue a la cámara (sin paralaje, orientación fija en espacio mundo, cacheada)
	if is_instance_valid(sub_viewport) and is_instance_valid(camera_3d):
		if not is_instance_valid(_cached_sky_dome):
			_cached_sky_dome = sub_viewport.get_node_or_null("SkyDome")
		if is_instance_valid(_cached_sky_dome):
			_cached_sky_dome.global_position = camera_3d.global_position
			_process_sky_atmosphere_cycle(_delta, _cached_sky_dome)
		
	# --- LOCALIZAR NAVE DEL JUGADOR ---
	if not is_instance_valid(player_node):
		var players = get_tree().get_nodes_in_group("player")
		if players.size() > 0:
			player_node = players[0]

	# --- CALCULAR OFFSET DE TEMBLOR (SHAKE) 3D ---
	var shake_offset = Vector3.ZERO
	if is_instance_valid(player_node) and "_shake_amount" in player_node:
		var shake = player_node._shake_amount
		if shake > 0.05:
			# Convertir la vibración 2D al espacio 3D multiplicando por scale_factor (0.02)
			var shake_3d = shake * scale_factor
			shake_offset = Vector3(
				randf_range(-shake_3d, shake_3d),
				randf_range(-shake_3d, shake_3d),
				randf_range(-shake_3d, shake_3d)
			)

	# --- CONTROL COMPETITIVO DE CÁMARA (Estilo LoL / Wild Rift) ---
	# Bloquea el campo de visión horizontal al estándar 16:9 idéntico para todos.
	# Ninguna pantalla (celular 20:9, monitor ultrawide 21:9 o pantalla completa)
	# puede ver más mapa hacia los costados que un jugador estándar de PC.
	if is_instance_valid(camera_3d):
		var cur_vsize = get_viewport().get_visible_rect().size
		if cur_vsize != _last_fov_vsize or camera_3d.projection != Camera3D.PROJECTION_PERSPECTIVE:
			_last_fov_vsize = cur_vsize
			camera_3d.projection = Camera3D.PROJECTION_PERSPECTIVE
			var cur_aspect = cur_vsize.x / maxf(1.0, cur_vsize.y)
			const REF_ASPECT = 16.0 / 9.0 # Estándar competitivo (1.777778)
			const BASE_FOV = 55.0
			if cur_aspect > REF_ASPECT:
				var tan_half_h = tan(deg_to_rad(BASE_FOV / 2.0)) * REF_ASPECT
				camera_3d.fov = 2.0 * rad_to_deg(atan(tan_half_h / cur_aspect))
			else:
				camera_3d.fov = BASE_FOV

	# Salvaguarda anti-atasco: nunca mantener arrastre de cámara si el botón físico no está presionado
	# o si el modo/control ya no permite arrastrar cámara en BaseMap.
	var can_drag_cam = (free_cam_active or use_hybrid_camera) and not (SettingsManager and SettingsManager.mobile_mode) and not _is_social_camera_blocking_input()
	if _lmb_dragging and (not can_drag_cam or not _is_cam_rotate_button_pressed()):
		_lmb_dragging = false
		set_meta("lmb_dragged", false)
	if _mid_dragging and (not free_cam_active or not can_drag_cam or not Input.is_mouse_button_pressed(MOUSE_BUTTON_MIDDLE)):
		_mid_dragging = false

	# --- CÁMARA LIBRE (ORBIT/FREE MODE) ---
	if has_meta("social_camera_override") and get_meta("social_camera_override"):
		pass # Control de cámara cedido exclusivamente a SocialMediaCamera
	elif free_cam_active and is_instance_valid(camera_3d):
		# WASD para paneo en free mode (no orbit) — ignorar si el usuario está escribiendo en chat/inputs
		var focus_ctrl = get_viewport().gui_get_focus_owner()
		var is_typing_cam = (focus_ctrl is LineEdit or focus_ctrl is TextEdit)
		if not free_orbit_mode and not is_typing_cam:
			var dt = get_process_delta_time()
			var rad_h = deg_to_rad(free_cam_h)
			var fwd = Vector3(sin(rad_h), 0, cos(rad_h)).normalized()
			var rgt = Vector3(cos(rad_h), 0, -sin(rad_h)).normalized()
			var pan_speed = 20.0 * (free_cam_zoom / 20.0)
			if Input.is_key_pressed(KEY_W):
				free_cam_center -= fwd * pan_speed * dt
			if Input.is_key_pressed(KEY_S):
				free_cam_center += fwd * pan_speed * dt
			if Input.is_key_pressed(KEY_A):
				free_cam_center -= rgt * pan_speed * dt
			if Input.is_key_pressed(KEY_D):
				free_cam_center += rgt * pan_speed * dt
			# Limitar paneo a los bordes del mapa + margen 10 uds 2D
			var margin_x = 10.0 * scale_factor
			var margin_z = 10.0 * scale_factor * correction_z
			var max_x = world_size * scale_factor
			var max_z = world_size * scale_factor * correction_z
			free_cam_center.x = clamp(free_cam_center.x, -margin_x, max_x + margin_x)
			free_cam_center.z = clamp(free_cam_center.z, -margin_z, max_z + margin_z)
		_update_free_camera(shake_offset)
	else:
		var target_pos = Vector2.ZERO
		if is_instance_valid(player_node):
			target_pos = player_node.global_position
				
		if is_instance_valid(camera_3d):
			self.set_meta("correction_z", correction_z)
			
			if use_hybrid_camera:
				# --- MODO TERCERA PERSONA WoW-Style (Sin Zoom) ---
				var player_rot_y = 0.0
				if is_instance_valid(player_node):
					player_rot_y = -player_node.rotation - PI/2.0
				
				# Auto-alineación horizontal detrás de la nave cuando se mueve y NO arrastramos
				if is_instance_valid(player_node) and player_node.get("is_moving") and not _lmb_dragging:
					var target_rad_h = deg_to_rad(180.0)
					hybrid_cam_h = lerp_angle(deg_to_rad(hybrid_cam_h), target_rad_h, 0.05 * 60.0 * get_process_delta_time())
					hybrid_cam_h = rad_to_deg(hybrid_cam_h)
				
				# Punto central de la nave flotante
				var base_y = 1.0
				if is_instance_valid(player_node):
					var wr3d = player_node.get("world_root_3d")
					if is_instance_valid(wr3d):
						base_y = wr3d.position.y
						
				var target_3d = Vector3(target_pos.x * scale_factor, base_y + 0.3, target_pos.y * scale_factor * correction_z)
				
				# Inicialización en el primer frame de uso para evitar transiciones kilométricas
				if not _camera_initialized:
					_smoothed_target_3d = target_3d
					_smoothed_yaw = player_rot_y
					_camera_initialized = true
				else:
					# Lerp suave de posición y rotación (yaw) de la cámara
					var dt = get_process_delta_time()
					_smoothed_target_3d = _smoothed_target_3d.lerp(target_3d, 0.08 * 60.0 * dt)
					_smoothed_yaw = lerp_angle(_smoothed_yaw, player_rot_y, 0.08 * 60.0 * dt)
				
				var rad_h = _smoothed_yaw + deg_to_rad(hybrid_cam_h - 180.0)
				var rad_v = deg_to_rad(hybrid_cam_v)
				
				# Distancia de órbita dinámica sincronizada con el zoom general
				var orbit_dist = free_cam_zoom
				
				var offset = Vector3(
					orbit_dist * cos(rad_v) * sin(rad_h),
					orbit_dist * sin(rad_v),
					orbit_dist * cos(rad_v) * cos(rad_h)
				)
				
				camera_3d.position = _smoothed_target_3d + offset
				camera_3d.look_at(_smoothed_target_3d, Vector3.UP)
				camera_3d.position += shake_offset
			else:
				# --- CÁMARA CLÁSICA (Aérea Fija Original 25°) ---
				# Altura de diseño base constante (1080p).
				# Mantiene la distancia de la cámara y tamaño relativo de las naves idénticos
				# tanto en ventana como en pantalla completa (estilo LoL).
				var base_design_height = 1080.0
				var target_visible_height = base_design_height * scale_factor
				var base_height_val = target_visible_height / (2.0 * tan(deg_to_rad(camera_3d.fov / 2.0)))
				var dynamic_height_from_ship = base_height_val * fixed_cam_zoom
				
				var base_y = 1.0
				if is_instance_valid(player_node):
					var wr3d = player_node.get("world_root_3d")
					if is_instance_valid(wr3d):
						base_y = wr3d.position.y
				
				# v1000.2: Suavizado cinemático vertical (elimina saltitos por relieve manteniendo sincronía horizontal 1:1)
				var dt = get_process_delta_time()
				if _classic_cam_smoothed_y < -900.0 or absf(_classic_cam_smoothed_y - base_y) > 0.5:
					_classic_cam_smoothed_y = base_y
				else:
					_classic_cam_smoothed_y = lerp(_classic_cam_smoothed_y, base_y, clamp(dt * 6.0, 0.0, 1.0))
				
				camera_3d.position.y = dynamic_height_from_ship + _classic_cam_smoothed_y
				
				var z_offset = dynamic_height_from_ship / tan(deg_to_rad(25.0))
				var corrected_target_z = target_pos.y * scale_factor * correction_z
				var cam_x = target_pos.x * scale_factor
				camera_3d.position.x = cam_x
				camera_3d.position.z = corrected_target_z + z_offset
				camera_3d.look_at(Vector3(cam_x, _classic_cam_smoothed_y, corrected_target_z), Vector3.UP)
				camera_3d.position += shake_offset
	
	_update_world_cursor()
 
	# Chequear cercanía a puertas interactivas del mapa con throttle (evita 60 Hz sobre questsConfig/InputMap)
	_doors_prox_timer += _delta
	if _doors_prox_timer >= 0.15:
		_doors_prox_timer = 0.0
		_check_doors_proximity()
	_update_interact_visibility()
	
	# Rotación procedimental continua de puertas 3D estilo Extracción
	if active_doors_3d.size() > 0:
		var time = Time.get_ticks_msec() * 0.001
		var index = 0
		for portal in active_doors_3d:
			if is_instance_valid(portal):
				portal.rotate_object_local(Vector3.FORWARD, _delta * 0.8)
				var phase_offset = index * 1.5
				var wobble_x = sin(time * 1.5 + phase_offset) * 0.06
				var wobble_y = cos(time * 1.1 + phase_offset) * 0.06
				portal.rotation.x = deg_to_rad(-45.0) + wobble_x
				portal.rotation.y = deg_to_rad(-90.0) + wobble_y
				index += 1
	
	# v600.0: Oclusión fade (A+B dither) - paredes/objetos transparentes cuando tapan la visión
	# Seguro: solo usa material_overlay con shader dither, no toca colisiones ni materiales base.
	if is_instance_valid(_occluder_fader) and is_instance_valid(camera_3d) and is_instance_valid(player_node):
		var cam_pos = camera_3d.global_position
		var target_y = 1.0
		var wr3d2 = player_node.get("world_root_3d")
		if is_instance_valid(wr3d2):
			target_y = wr3d2.position.y
		else:
			# Fallback: leer la altura del terreno de forma dinámica para mapas 2.5D con elevaciones
			target_y = get_terrain_height_at_pos(player_node.global_position)
			
		var target_pos = Vector3(player_node.global_position.x * scale_factor, target_y + 0.3, player_node.global_position.y * scale_factor * correction_z)
		_occluder_fader.update_occlusion(cam_pos, target_pos, _delta)


# _process removido al no haber asteroides decorativos que rotar

func _spawn_altar_if_configured():
	if not is_instance_valid(sub_viewport): return
	
	# Si ya hay un altar configurado e instanciado en objects, no spawnear otro
	var z_str = str(zone_id)
	if is_instance_valid(custom_scene_instance):
		for child in custom_scene_instance.get_children():
			if is_instance_valid(child) and child.get_meta("obj_type", "") == "altar":
				print("[BaseMap] Altar ya existe en custom_scene_instance (3D). Evitando spawn duplicado.")
				return

	if GameConstants.MAPS_CONFIG.has(z_str):
		var map_cfg = GameConstants.MAPS_CONFIG[z_str]
		if map_cfg.has("objects") and map_cfg.objects is Array:
			for obj in map_cfg.objects:
				if obj is Dictionary and obj.get("type") == "altar":
					print("[BaseMap] Altar ya configurado en objects. Evitando spawn duplicado.")
					return

	
	var full_config = GameConstants.get("FULL_CONFIG")
	if not full_config or not full_config.has("gameModes") or not full_config.gameModes.has("altar_defense"):
		return
		
	var ad_config = full_config.gameModes.altar_defense
	if not ad_config.has("maps") or not (ad_config.maps is Array):
		return
		
	var map_included = false
	for m in ad_config.maps:
		if str(m) == str(zone_id):
			map_included = true
			break
			
	if not map_included:
		return
		
	var altar_pos_data = ad_config.get("altarPos")
	if not altar_pos_data or not altar_pos_data.has("x") or not altar_pos_data.has("y"):
		return
		
	var altar_pos = Vector2(float(altar_pos_data.x), float(altar_pos_data.y))
	print("[BaseMap] Spawneando Altar 3D en la posición: ", altar_pos)
	
	var altar_scene = load("res://assets/Altares/3D/Altar1/Altar1.glb")
	if altar_scene:
		var altar_3d = altar_scene.instantiate()
		altar_3d.name = "Altar3D"
		# Rotación vertical recta (mirando hacia el sur/cámara en el eje Y)
		altar_3d.rotation_degrees = Vector3(0, 180, 0)
		altar_3d.position = Vector3(altar_pos.x * scale_factor, 0.0, altar_pos.y * scale_factor * correction_z)
		# Escalamos para hacerlo bastante visible y destacado (15.0 de escala o 12.0)
		altar_3d.scale = Vector3(15.0, 15.0, 15.0)
		
		# Agregamos luz omni para iluminar el altar con un brillo verde neón místico
		var light = OmniLight3D.new()
		light.name = "AltarLight"
		light.position = Vector3(0, 2.0, 0)
		light.light_color = Color(0, 1.0, 0.5) 
		light.light_energy = 5.0
		light.omni_range = 15.0
		altar_3d.add_child(light)
		
		sub_viewport.add_child(altar_3d)

		# --- AÑADIR COLLIDERS 2D PARA EL ALTAR ---
		# 1. Area2D lógica para capturar impactos y daño
		var altar_area = Area2D.new()
		altar_area.name = "AltarArea2D"
		altar_area.collision_layer = 1 | 2
		altar_area.collision_mask = 1 | 2
		altar_area.global_position = altar_pos
		altar_area.add_to_group("altar")
		
		var col_shape = CollisionShape2D.new()
		var circle = CircleShape2D.new()
		circle.radius = 120.0
		col_shape.shape = circle
		altar_area.add_child(col_shape)
		add_child(altar_area)

		# 2. StaticBody2D físico para obstruir paso de naves
		var static_body = StaticBody2D.new()
		static_body.name = "AltarStaticBody2D"
		static_body.collision_layer = 2
		static_body.collision_mask = 0
		static_body.global_position = altar_pos
		
		var static_col = CollisionShape2D.new()
		var static_circle = CircleShape2D.new()
		static_circle.radius = 100.0
		static_col.shape = static_circle
		static_body.add_child(static_col)
		add_child(static_body)
		
		print("[BaseMap] Colliders 2D del Altar instanciados (Radio lógico: 120, Físico: 100)")
	else:
		print("[BaseMap] ADVERTENCIA: No se pudo cargar res://assets/Altares/3D/Altar1/Altar1.glb")

# Variables para el sistema de puertas interactivas estilo extracción
var active_doors: Array = []
var active_doors_3d: Array = []
var _altar_doors_locked: bool = true # v770.11: Defensa del Altar - puertas ocultas hasta fin de fase/oleada
# v: Sistema de botones de acción múltiple (portal / vault / market / loot) en la parte inferior
var interact_canvas: CanvasLayer = null
var interact_hbox: HBoxContainer = null
var _interact_buttons: Dictionary = {} # key -> { "cell", "desc_label", "click_button" }
var _interact_icons: Dictionary = {} # key -> { "viewport", "holder" }
var _near_door_active: bool = false # Portal cercano (puertas del mapa base)
var _near_extract_portal_active: bool = false # Portal de extracción cercano (Map_Extraction)
# Variables para el sistema de interacción de vaults, market y loot drops
var active_vault_node: Node = null
var active_market_node: Node = null # v500.0: Terminal del Mercado
var active_loot_node: Node = null
var active_resource_node: Node = null # Nodo de recurso recolectable cercano

# v400.1: Spawnear objetos del mundo desde mapsConfig del servidor con física, rotaciones y comportamiento Premium
# Lee objects[] de mapsConfig e instancia los modelos 3D y colisiones correspondientes
func _spawn_map_objects():
	var z_str = str(zone_id)
	# v400.5: Si zone_id viene como float (ej: 1.0), normalizar a entero para que coincida con las llaves de MAPS_CONFIG
	if "." in z_str and z_str.is_valid_float():
		var z_float = float(z_str)
		if z_float == int(z_float):
			z_str = str(int(z_float))
			
	# ARENA FIX: Si zone_id es un matchId dinámico (ej: "arena_1234567_42"), resolver el
	# mapId base desde los datos del match o desde la config del servidor.
	# El MapEditor3D guarda los objetos bajo el ID numérico del mapa (ej: "9"),
	# no bajo el matchId que es temporal y único por partida.
	if z_str.begins_with("arena_"):
		var resolved = false
		# Prioridad 1: Usar el mapId del match actual (enviado por el server en arenaMatchStarted)
		if NetworkManager and NetworkManager.current_arena_data.has("mapId"):
			z_str = str(NetworkManager.current_arena_data.mapId)
			print("[BaseMap _spawn_map_objects] Arena: zone_id dinámico resuelto a mapId=", z_str)
			resolved = true
		# Prioridad 2: Usar el primer mapa configurado en gameModes.arenas
		if not resolved:
			var full_cfg = GameConstants.get("FULL_CONFIG")
			if full_cfg and full_cfg.has("gameModes") and full_cfg.gameModes.has("arenas"):
				var arena_maps = full_cfg.gameModes.arenas.get("maps", [])
				if arena_maps.size() > 0:
					z_str = str(arena_maps[0])
					print("[BaseMap _spawn_map_objects] Arena: zone_id resuelto desde config a mapId=", z_str)
					resolved = true
		if not resolved:
			print("[BaseMap _spawn_map_objects] Arena: no se pudo resolver mapId para zone_id=", zone_id)
			return
			
	print("[BaseMap _spawn_map_objects] Iniciando spawn. zone_id es: ", z_str)
	
	if _has_custom_3d_scene:
		_spawn_objects_from_custom_scene()
		return
		
	if not (z_str in GameConstants.MAPS_CONFIG):
		print("[BaseMap _spawn_map_objects] ERROR: zone_id ", z_str, " no encontrada en MAPS_CONFIG. Configs disponibles: ", GameConstants.MAPS_CONFIG.keys())
		return
	var map_cfg = GameConstants.MAPS_CONFIG[z_str]
	print("[BaseMap _spawn_map_objects] Encontrada config para zona ", z_str, ". Objetos: ", map_cfg.get("objects"))
	if not map_cfg.has("objects") or not (map_cfg.objects is Array):
		print("[BaseMap _spawn_map_objects] ADVERTENCIA: No hay un array de objetos en la config de la zona.")
		return
		
	var vault_script = load("res://scripts/entities/Vault.gd")
	var market_script = load("res://scripts/entities/MarketTerminal.gd") # v500.0
	
	for obj in map_cfg.objects:
		if not (obj is Dictionary and obj.has("x") and obj.has("y")):
			continue
		var obj_pos = Vector2(float(obj.x), float(obj.y))
		var obj_type = str(obj.get("type", "chest"))
		var obj_label = str(obj.get("label", ""))
		
		match obj_type:
			"altar":
				# Altar de Defensa del Altar editable en 3D
				var altar_scene = load("res://assets/Altares/3D/Altar1/Altar1.glb")
				if altar_scene:
					var scale_val = float(obj.get("scale", 15.0))
					var rot_y = float(obj.get("rotY", 180.0))
					var y_offset = float(obj.get("yOffset", 0.0))
					
					var altar_3d = _instantiate_map_object_3d(altar_scene.resource_path, obj_pos, Vector3.ONE * scale_val, Vector3(0, rot_y, 0), Color(0, 1.0, 0.5), y_offset)
					if is_instance_valid(altar_3d):
						# Luz omni para brillo místico
						var light = OmniLight3D.new()
						light.name = "AltarLight"
						light.position = Vector3(0, 2.0, 0)
						light.light_color = Color(0, 1.0, 0.5) 
						light.light_energy = 5.0
						light.omni_range = 15.0
						altar_3d.add_child(light)
						
					# Area2D lógica para capturar impactos y daño
					var altar_area = Area2D.new()
					altar_area.name = "AltarArea2D"
					altar_area.collision_layer = 1 | 2
					altar_area.collision_mask = 1 | 2
					altar_area.global_position = obj_pos
					altar_area.add_to_group("altar")
					
					var col_shape = CollisionShape2D.new()
					var circle = CircleShape2D.new()
					circle.radius = 120.0
					col_shape.shape = circle
					altar_area.add_child(col_shape)
					add_child(altar_area)

					# StaticBody2D físico para obstruir paso de naves
					var static_body = StaticBody2D.new()
					static_body.name = "AltarStaticBody2D"
					static_body.collision_layer = 2
					static_body.collision_mask = 0
					static_body.global_position = obj_pos
					
					var static_col = CollisionShape2D.new()
					var static_circle = CircleShape2D.new()
					static_circle.radius = 100.0
					static_col.shape = static_circle
					static_body.add_child(static_col)
					add_child(static_body)
					print("[BaseMap] Altar instanciado correctamente desde objects config: ", obj_pos)
			"chest":
				# Baúl Premium: instanciar el script Vault.gd (ya tiene su propia lógica 3D, colisión y rango)
				if vault_script:
					var vault = Area2D.new()
					vault.name = "MapVault_" + obj_label.replace(" ", "_")
					vault.set_script(vault_script)
					vault.set_meta("custom_scale", float(obj.get("scale", 1.0)))
					vault.set_meta("custom_rot_y", float(obj.get("rotY", 0.0)))
					vault.set_meta("custom_y_offset", float(obj.get("yOffset", 0.0)))
					# ¡IMPORTANTE!: Añadir al árbol primero, luego asignar global_position
					add_child(vault)
					vault.global_position = obj_pos
					print("[BaseMap] Baúl instanciado correctamente: ", obj_label, " @ ", obj_pos)
			"market":
				# v500.0: Terminal del Mercado / Casa de Subastas (infraestructura del lobby)
				if market_script:
					var market = Area2D.new()
					market.name = "MapMarket_" + obj_label.replace(" ", "_")
					market.set_script(market_script)
					market.set_meta("custom_scale", float(obj.get("scale", 2.0)))
					market.set_meta("custom_rot_y", float(obj.get("rotY", 0.0)))
					market.set_meta("custom_y_offset", float(obj.get("yOffset", 0.0)))
					market.set_meta("asset_path", str(obj.get("assetPath", "")))
					add_child(market)
					market.global_position = obj_pos
					print("[BaseMap] Terminal de Mercado instanciado correctamente: ", obj_label, " @ ", obj_pos)
			"door":
				# Puerta de Warp Interactiva estilo Extracción: Area2D lógica para proximidad
				var target_z = str(obj.get("targetZoneId", "1"))
				# Si el mapa destino está marcado como visible = false en MAPS_CONFIG, no renderizar la puerta ni crear la colisión
				if GameConstants.get("MAPS_CONFIG") and GameConstants.MAPS_CONFIG.has(target_z):
					var target_map_cfg = GameConstants.MAPS_CONFIG[target_z]
					if target_map_cfg.has("visible") and target_map_cfg.get("visible") == false:
						print("[BaseMap] Omitiendo puerta al mapa inactivo: ", target_z)
						continue

				var door = Area2D.new()
				door.name = "MapDoor_" + obj_label.replace(" ", "_")
				door.collision_mask = 1  # Detectar jugador
				door.collision_layer = 0
				
				var col = CollisionShape2D.new()
				var circle = CircleShape2D.new()
				circle.radius = 300.0  # Rango de proximidad idéntico al evento de extracción
				col.shape = circle
				door.add_child(col)
				
				# Guardar metadatos del warp
				var _warp_tx = float(obj.get("targetX", 5000))
				var _warp_ty = float(obj.get("targetY", 5000))
				var _warp_tz = str(obj.get("targetZoneId", "1"))
				door.set_meta("targetZoneId", _warp_tz)
				door.set_meta("targetX", _warp_tx)
				door.set_meta("targetY", _warp_ty)
				door.set_meta("door_label", obj_label)
				print("[BaseMap] Puerta '", obj_label, "' -> Zona ", _warp_tz, " coord: (", _warp_tx, ", ", _warp_ty, ") obj raw: ", obj)
				
				# Cargar modelo 3D en el viewport global (usar el assetPath guardado o el de extracción como fallback)
				var model_path = str(obj.get("assetPath", ""))
				if model_path == "":
					model_path = "res://assets/Puertas/3D/Puerta2/Puerta2.glb"
				
				var scale_val = float(obj.get("scale", 1.0))
				var rot_y = float(obj.get("rotY", 0.0))
				var y_offset = float(obj.get("yOffset", 2.5))
				var model_node = _instantiate_map_object_3d(model_path, obj_pos, Vector3.ONE * scale_val, Vector3(0, rot_y, 0), Color(0.0, 0.9, 1.0), y_offset)
				if is_instance_valid(model_node):
					active_doors_3d.append(model_node)
				
				add_child(door)
				door.global_position = obj_pos
				active_doors.append(door)
				# v770.11: En Defensa del Altar las puertas deben permanecer ocultas hasta fin de fase/oleada
				if _is_altar_defense_zone():
					door.visible = false
					door.set_meta("altar_locked", true)
					if is_instance_valid(model_node):
						model_node.visible = false
					_altar_doors_locked = true
				
				# Crear la UI de salto si no existe aún
				if not is_instance_valid(interact_hbox):
					_create_portal_jump_ui()
				
				print("[BaseMap] Puerta interactiva instanciada (estilo Extracción): ", obj_label, " -> Zona ", obj.get("targetZoneId", "?"))
			"spawner":
				# v770.12: Spawner de enemigos Defensa del Altar - Puerta3
				var spawner_model_path = str(obj.get("assetPath", "res://assets/Puertas/3D/Puerta3/3D/Puerta3.glb"))
				if spawner_model_path == "":
					spawner_model_path = "res://assets/Puertas/3D/Puerta3/3D/Puerta3.glb"
				var spawner_scale = float(obj.get("scale", 5.0))
				var spawner_rot = float(obj.get("rotY", 0.0))
				var spawner_yoff = float(obj.get("yOffset", 2.5))
				# Usar color rojizo para distinguir de puertas de escape (azul)
				var spawner_node = _instantiate_map_object_3d(spawner_model_path, obj_pos, Vector3.ONE * spawner_scale, Vector3(0, spawner_rot, 0), Color(1.0, 0.2, 0.2), spawner_yoff)
				# No necesita Area2D interactiva, solo visual + datos lógicos para spawnear enemigos
				# Guardar metadata para debug si hace falta
				if is_instance_valid(spawner_node):
					spawner_node.set_meta("spawner_label", obj_label)
					spawner_node.set_meta("spawner_radius", float(obj.get("radius", 500)))
					spawner_node.set_meta("spawner_enemyId", str(obj.get("enemyId", "1")))
					spawner_node.set_meta("spawner_count", int(obj.get("count", 10)))
				print("[BaseMap] Spawner enemigo (Puerta3) instanciado: ", obj_label, " @ ", obj_pos, " radius ", obj.get("radius", 500), " enemy ", obj.get("enemyId", "1"))
			
			"tower":
				# Torre Premium estilo PVP: Marcador visual 3D + Colisión sólida física real
				var tower = StaticBody2D.new()
				tower.name = "MapTower_" + obj_label.replace(" ", "_")
				tower.collision_layer = 2  # Capa física para colisionar y bloquear al jugador
				tower.collision_mask = 0
				
				var col = CollisionShape2D.new()
				var circle = CircleShape2D.new()
				circle.radius = 60.0  # Radio físico real para colisión del pilar
				col.shape = circle
				tower.add_child(col)
				
				# Instanciar el modelo 3D en el viewport global (usar el assetPath guardado o el de PVP como fallback)
				var model_path = str(obj.get("assetPath", ""))
				if model_path == "":
					model_path = "res://assets/Arenas PVP/3D/Torres/Torre1/Torre1.glb"
				
				var scale_val = float(obj.get("scale", 1.0))
				var rot_y = float(obj.get("rotY", 0.0))
				var y_offset = float(obj.get("yOffset", 2.5))
				_instantiate_map_object_3d(model_path, obj_pos, Vector3.ONE * scale_val, Vector3(0, rot_y, 0), Color(1.0, 0.5, 0.0), y_offset)
				
				tower.add_to_group("towers")
				add_child(tower)
				tower.global_position = obj_pos
				print("[BaseMap] Torre (Pilar PVP) instanciado correctamente: ", obj_label, " @ ", obj_pos)
			
			"wall":
				# Pared de Dungeon: Colisión sólida 2D + Visual 3D
				var wall_body = StaticBody2D.new()
				wall_body.name = "MapWall_" + obj_label.replace(" ", "_")
				wall_body.collision_layer = 2  # Colisionar con naves
				wall_body.collision_mask = 0
				
				var scale_val = float(obj.get("scale", 1.0))
				var rot_y = float(obj.get("rotY", 0.0))
				var y_offset = float(obj.get("yOffset", 0.5))
				
				var model_path = str(obj.get("assetPath", ""))
				var model_node = null
				if model_path != "":
					model_node = _instantiate_map_object_3d(model_path, obj_pos, Vector3(scale_val, scale_val, scale_val), Vector3(0, rot_y, 0), Color(0.9, 0.3, 0.1), y_offset)
				else:
					print("[BaseMap] Pared contenedora sin mesh (solo colliders): ", obj_label, " @ ", obj_pos)
				
				var custom_size = Vector2(100.0 * scale_val, 20.0 * scale_val)
				var custom_offset = Vector2.ZERO
				
				# --- CONFIGURACIÓN DE COLLIDERS (MANUALES MÚLTIPLES O SIMPLE/AUTODETECTADA) ---
				if obj.has("colliders"):
					for c_obj in obj.colliders:
						var c_type = str(c_obj.type)
						var c_width = float(c_obj.get("width", 0.0))
						var c_height = float(c_obj.get("height", 0.0))
						var c_off_x = float(c_obj.get("offsetX", 0.0))
						var c_off_y = float(c_obj.get("offsetY", 0.0))
						var c_rot = float(c_obj.get("rot", 0.0))
						
						var sub_offset = Vector2(c_off_x, c_off_y) * scale_val
						sub_offset = sub_offset.rotated(deg_to_rad(-rot_y))
						
						if c_type == "circle":
							# v700.8: Elipse anisotrópica - Oeste-Este usa scale_factor, Norte-Sur usa scale_factor*correction_z
							var rx = c_width * scale_val * 0.5
							var ry = c_height * scale_val * 0.5
							# Compatibilidad con datos viejos donde width==height (isotrópico)
							if ry <= 0.0 or abs(ry - rx) < 0.01:
								ry = rx / correction_z
							var poly = CollisionPolygon2D.new()
							var pts = PackedVector2Array()
							var segs = 32
							for i in range(segs):
								var ang = TAU * float(i) / float(segs)
								pts.append(Vector2(cos(ang) * rx, sin(ang) * ry))
							poly.polygon = pts
							poly.position = sub_offset
							poly.rotation = deg_to_rad(-(rot_y + c_rot))
							wall_body.add_child(poly)
						else:
							var sub_col = CollisionShape2D.new()
							var sub_size = Vector2(c_width, c_height) * scale_val
							var rect = RectangleShape2D.new()
							rect.size = sub_size
							sub_col.shape = rect
							sub_col.position = sub_offset
							sub_col.rotation = deg_to_rad(-(rot_y + c_rot))
							wall_body.add_child(sub_col)
				else:
					var col = CollisionShape2D.new()
					var col_type = str(obj.get("colType", ""))
					var col_width = float(obj.get("colWidth", 0.0))
					var col_height = float(obj.get("colHeight", 0.0))
					var col_offset_x = float(obj.get("colOffsetX", 0.0))
					var col_offset_y = float(obj.get("colOffsetY", 0.0))
					var col_rot = float(obj.get("colRot", 0.0))
					
					custom_size = Vector2(100.0 * scale_val, 20.0 * scale_val)
					custom_offset = Vector2.ZERO
					var is_circle = false
					
					if col_type != "":
						if col_type == "circle":
							is_circle = true
							custom_size = Vector2(col_width, col_height) * scale_val
							# Si datos viejos isotrópicos (colHeight == colWidth), derivar ry correcto
							if custom_size.y <= 0.0 or abs(custom_size.y - custom_size.x) < 0.01:
								custom_size.y = custom_size.x / correction_z
						else:
							custom_size = Vector2(col_width, col_height) * scale_val
						custom_offset = Vector2(col_offset_x, col_offset_y) * scale_val
					else:
						if is_instance_valid(model_node):
							var aabb = _calculate_local_aabb(model_node)
							var s_factor = scale_factor
							var corr_z = correction_z
							
							var w_2d = (aabb.size.x / s_factor) * scale_val
							var h_2d = (aabb.size.z / (s_factor * corr_z)) * scale_val
							
							if w_2d > 1.0 and h_2d > 1.0:
								custom_size = Vector2(w_2d, h_2d)
								var aabb_center = aabb.position + aabb.size / 2.0
								custom_offset.x = (aabb_center.x / s_factor) * scale_val
								custom_offset.y = (aabb_center.z / (s_factor * corr_z)) * scale_val
								
								var ratio = w_2d / h_2d
								if ratio >= 0.82 and ratio <= 1.22:
									is_circle = true
					
					# Rotar el offset local de acuerdo a la rotación 2D del padre (-rot_y)
					custom_offset = custom_offset.rotated(deg_to_rad(-rot_y))
					
					if is_circle:
						# v700.8: Elipse anisotrópica - igual que CSGCylinder custom scene
						var rx = custom_size.x * 0.5
						var ry = custom_size.y * 0.5
						var poly = CollisionPolygon2D.new()
						var pts = PackedVector2Array()
						var segs = 32
						for i in range(segs):
							var ang = TAU * float(i) / float(segs)
							pts.append(Vector2(cos(ang) * rx, sin(ang) * ry))
						poly.polygon = pts
						poly.position = custom_offset
						poly.rotation = deg_to_rad(-(rot_y + col_rot))
						wall_body.add_child(poly)
						# Mantener `col` dummy para no romper add_child posterior? No, ya añadimos poly. Crear col solo si no es círculo.
					else:
						var rect = RectangleShape2D.new()
						rect.size = custom_size
						col.shape = rect
						col.position = custom_offset
						col.rotation = deg_to_rad(-(rot_y + col_rot))
						wall_body.add_child(col)
				
				wall_body.add_to_group("walls")
				add_child(wall_body)
				wall_body.global_position = obj_pos
				# print("[BaseMap] Pared con autodetect-collider instanciada: ", obj_label, " @ ", obj_pos, " size: ", custom_size, " offset: ", custom_offset)
			
			"decor":
				var scale_val = float(obj.get("scale", 1.0))
				var rot_y = float(obj.get("rotY", 0.0))
				var y_offset = float(obj.get("yOffset", 0.5))
				var model_path = str(obj.get("assetPath", ""))
				if model_path != "":
					_instantiate_map_object_3d(model_path, obj_pos, Vector3.ONE * scale_val, Vector3(0, rot_y, 0), Color(0.8, 0.8, 0.8), y_offset)
					# print("[BaseMap] Objeto decorativo (sin colisión) instanciado: ", obj_label, " @ ", obj_pos, " escala: ", scale_val, " rot: ", rot_y)
			
			"spawn":
				# Punto de spawn visual solamente (sin colisión), decorativo
				var model_path = str(obj.get("assetPath", ""))
				if model_path != "" and ResourceLoader.exists(model_path):
					var scale_val = float(obj.get("scale", 1.0))
					var rot_y = float(obj.get("rotY", 0.0))
					var y_offset = float(obj.get("yOffset", 0.0))
					_instantiate_map_object_3d(model_path, obj_pos, Vector3.ONE * scale_val, Vector3(0, rot_y, 0), Color(0.0, 1.0, 0.5), y_offset)
				# print("[BaseMap] Spawn point registrado: ", obj_label, " @ ", obj_pos)
			
			_:
				print("[BaseMap] Tipo de objeto desconocido: ", obj_type, " @ ", obj_pos)



# Instanciar modelo 3D del objeto en el Viewport global del mapa
func _instantiate_map_object_3d(asset_path: String, pos_2d: Vector2, scale_3d: Vector3, rotation_3d: Vector3, light_color: Color, y_offset: float = 0.5) -> Node3D:
	print("[BaseMap _instantiate_map_object_3d] Intentando instanciar: ", asset_path, " @ ", pos_2d)
	if not is_instance_valid(sub_viewport):
		print("[BaseMap _instantiate_map_object_3d] ERROR: sub_viewport es INVÁLIDO o NULO.")
		return null
		
	var scene = null
	var vfx_sys = get_node_or_null("/root/VFXSystem")
	if vfx_sys and vfx_sys.has_method("get_cached_resource"):
		scene = vfx_sys.get_cached_resource(asset_path)
	elif ResourceLoader.exists(asset_path):
		scene = load(asset_path)
	if not scene:
		print("[BaseMap _instantiate_map_object_3d] ADVERTENCIA: Falló al cargar ", asset_path, ". Usando cilindro 3D de fallback.")
		# Fallback visual simple
		var fallback = CSGCylinder3D.new()
		fallback.radius = scale_3d.x * 0.3
		fallback.height = scale_3d.y * 1.5
		var mat = StandardMaterial3D.new()
		mat.albedo_color = light_color
		mat.emission_enabled = true
		mat.emission = light_color * 0.5
		fallback.material = mat
		fallback.position = Vector3(pos_2d.x * scale_factor, y_offset, pos_2d.y * scale_factor * correction_z)
		sub_viewport.add_child(fallback)
		if is_instance_valid(_occluder_fader):
			_occluder_fader.register_occluder(fallback)
		return fallback
		
	var obj = scene.instantiate()
	obj.position = Vector3(pos_2d.x * scale_factor, y_offset, pos_2d.y * scale_factor * correction_z)
	obj.scale = scale_3d
	obj.rotation_degrees = rotation_3d
	
	var light = OmniLight3D.new()
	light.light_color = light_color
	light.light_energy = 4.0
	light.omni_range = 10.0
	light.position = Vector3(0, 3.0, 0)
	obj.add_child(light)
	
	sub_viewport.add_child(obj)
	# Reproducir en bucle las animaciones propias de decorativos animados (arboles/plantas)
	var _asset_file := asset_path.get_file().to_lower()
	if _asset_file.contains("arbol") or _asset_file.contains("planta"):
		_start_model_loop_animations(obj)
	if _asset_file.contains("piedras_apiladas"):
		_spawn_rock_critters(obj)
	# v600.0: Registrar como occluder si es alto (pared/objeto que puede tapar). Seguro: solo overlay dither.
	if is_instance_valid(_occluder_fader):
		var is_tall = y_offset > 0.35 or scale_3d.x > 0.7 or scale_3d.y > 0.7
		# Heurística por tipo: decor/wall/tower/pillar/altar son siempre oclusores; chest/vault solo si son altos
		if is_tall or asset_path.contains("Pared") or asset_path.contains("Torre") or asset_path.contains("Pilar") or asset_path.contains("Altar"):
			_occluder_fader.register_occluder(obj)
	return obj


# Reproducir en bucle las animaciones de un modelo instanciado (desfase aleatorio por instancia)
func _start_model_loop_animations(model: Node) -> void:
	var players: Array[AnimationPlayer] = []
	_collect_animation_players(model, players)
	for player in players:
		var host := player.get_parent()
		if host == null:
			continue
		var clip_index := 0
		for lib_name in player.get_animation_library_list():
			var lib := player.get_animation_library(lib_name)
			if lib == null:
				continue
			for anim_name in lib.get_animation_list():
				var anim := lib.get_animation(anim_name)
				if anim == null:
					continue
				anim.loop_mode = Animation.LOOP_LINEAR
				var target := player
				var play_key: StringName = anim_name
				if lib_name != &"":
					play_key = StringName(String(lib_name) + "/" + String(anim_name))
				if clip_index > 0:
					# Un solo clip por AnimationPlayer: los clips van a un player propio
					target = AnimationPlayer.new()
					target.root_node = player.root_node
					var own_lib := AnimationLibrary.new()
					own_lib.add_animation(anim_name, anim)
					target.add_animation_library(&"", own_lib)
					play_key = anim_name
					host.add_child(target)
				target.play(play_key)
				var length: float = anim.get_length()
				if length > 0.0:
					target.seek(randf() * length, true)
				clip_index += 1
	# Culling: pausar animaciones del árbol cuando sale de pantalla (no renderiza)
	if model is Node3D and players.size() > 0:
		_attach_tree_anim_cull(model as Node3D, players)


func _attach_tree_anim_cull(tree: Node3D, players: Array[AnimationPlayer]) -> void:
	if tree.get_node_or_null("AnimScreenCull") != null:
		return
	var mi := _find_mesh_instance_recursive(tree)
	if mi == null:
		return
	var notifier := VisibleOnScreenNotifier3D.new()
	notifier.name = "AnimScreenCull"
	notifier.aabb = (tree.global_transform.affine_inverse() * (mi.global_transform * mi.get_aabb())).grow(0.5)
	tree.add_child(notifier)
	# IMPORTANTE: NO tocar tree.visible. El notifier es hijo del árbol: si se oculta el árbol,
	# el notifier deja de detectar y el árbol no vuelve nunca. Godot ya hace frustum culling solo.
	notifier.screen_exited.connect(func():
		for p in players:
			if is_instance_valid(p) and p.is_playing():
				p.pause()
	)
	notifier.screen_entered.connect(func():
		for p in players:
			if is_instance_valid(p) and not p.is_playing():
				p.play()
	)


func _collect_animation_players(node: Node, out: Array[AnimationPlayer]) -> void:
	if node is AnimationPlayer:
		out.append(node)
	for child in node.get_children():
		_collect_animation_players(child, out)


# Buscar instancias de modelos animados (arbol/planta) dentro de la escena del mapa
func _batch_flora_to_multimesh(flora_root: Node) -> void:
	var groups: Dictionary = {}
	var nodes_to_remove: Array[Node] = []
	for item in flora_root.get_children():
		if not (item is Node3D):
			continue
		var item_3d: Node3D = item as Node3D
		var meshes: Array = item_3d.find_children("*", "MeshInstance3D", true, false)
		for m_node in meshes:
			if m_node is MeshInstance3D:
				var mi: MeshInstance3D = m_node as MeshInstance3D
				if mi.mesh == null:
					continue
				var key_mesh: Mesh = mi.mesh
				if not groups.has(key_mesh):
					groups[key_mesh] = []
				var rel_xform: Transform3D = (flora_root as Node3D).global_transform.affine_inverse() * mi.global_transform
				var arr_xforms: Array = groups[key_mesh]
				arr_xforms.append(rel_xform)
		nodes_to_remove.append(item)

	for r_node in nodes_to_remove:
		r_node.queue_free()

	var batch_idx: int = 0
	for m_key in groups.keys():
		var mesh_res: Mesh = m_key as Mesh
		var xforms: Array = groups[m_key]
		if xforms.is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh_res
		mm.instance_count = xforms.size()
		for i in range(xforms.size()):
			var xf: Transform3D = xforms[i]
			mm.set_instance_transform(i, xf)
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "FloraBatch_%d" % batch_idx
		mmi.multimesh = mm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		flora_root.add_child(mmi)
		batch_idx += 1
	print("[BaseMap] ForestFlora batched en %d MultiMeshInstance3D (%d nodos originales)." % [batch_idx, nodes_to_remove.size()])

func _start_scene_loop_animations(node: Node) -> void:
	if not is_instance_valid(node):
		return
	var n_low: String = node.name.to_lower()
	if n_low == "caveoccluders" or n_low == "foresttrees" or n_low == "forestflora":
		return
	var src := String(node.scene_file_path)
	if src == "" and node.has_meta("asset_path"):
		src = str(node.get_meta("asset_path"))
	var low := src.to_lower()
	if low.contains("arbol") or low.contains("planta"):
		_start_model_loop_animations(node)
		return
	for child in node.get_children():
		_start_scene_loop_animations(child)


func _spawn_rock_critters(rock: Node3D) -> void:
	if not is_instance_valid(rock):
		return
	if rock.get_node_or_null("CritterNav") != null:
		return
	var mi := _find_mesh_instance_recursive(rock)
	if mi == null or mi.mesh == null:
		return
	var nav := StaticBody3D.new()
	nav.name = "CritterNav"
	nav.collision_layer = 1 << 29
	nav.collision_mask = 0
	var cs := CollisionShape3D.new()
	cs.shape = mi.mesh.create_trimesh_shape()
	nav.add_child(cs)
	rock.add_child(nav)
	var count := randi_range(1, 2)
	for i in count:
		var bug: Node3D = (ROCK_SPIDER_SCRIPT if randi() % 2 == 0 else ROCK_WORM_SCRIPT).new()
		bug.name = "Critter"
		rock.add_child(bug)
		bug.setup(rock)
		_attach_critter_cull(bug)


func _attach_critter_cull(critter: Node3D) -> void:
	if not is_instance_valid(critter):
		return
	var notifier := VisibleOnScreenNotifier3D.new()
	notifier.name = "ScreenCull"
	var aabb := AABB()
	var first := true
	var stack: Array[Node] = [critter]
	while stack.size() > 0:
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			var wa: AABB = (n as MeshInstance3D).global_transform * (n as MeshInstance3D).get_aabb()
			if first:
				aabb = wa
				first = false
			else:
				aabb = aabb.merge(wa)
		for c in n.get_children():
			if c is Node3D:
				stack.append(c)
	if first:
		aabb = AABB(critter.global_position - Vector3.ONE, Vector3.ONE * 2.0)
	# AABB local al notifier (hijo del critter) con margen para evitar culling prematuro al rotar/caminar
	var local_box: AABB = critter.global_transform.affine_inverse() * aabb if critter is Node3D else AABB(Vector3.ONE * -1, Vector3.ONE * 2)
	notifier.aabb = local_box.grow(1.5)
	critter.add_child(notifier)
	# IMPORTANTE: NO tocar critter.visible (ocultaría al notifier hijo y el bicho no volvería nunca).
	# Solo se congela la lógica fuera de pantalla; el render ya lo descarta el frustum culling.
	notifier.screen_exited.connect(func():
		if is_instance_valid(critter):
			critter.set_physics_process(false)
			critter.set_process(false)
	)
	notifier.screen_entered.connect(func():
		if is_instance_valid(critter):
			critter.set_physics_process(true)
			critter.set_process(true)
	)


func _find_mesh_instance_recursive(node: Node) -> MeshInstance3D:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		return node as MeshInstance3D
	for c in node.get_children():
		var r := _find_mesh_instance_recursive(c)
		if r != null:
			return r
	return null


func _spawn_map_rats(root: Node3D) -> void:
	if not is_instance_valid(root):
		return
	if root.get_node_or_null("AmbientRats") != null:
		return
	print("[BaseMap] _spawn_map_rats: iniciando. root=", root.name, " zone_id=", zone_id)
	var bounds := _compute_content_aabb(root)
	print("[BaseMap] _spawn_map_rats: bounds=", bounds)
	if bounds.size.x < 4.0 or bounds.size.z < 4.0:
		print("[BaseMap] Ratas omitidas: bounds de contenido demasiado pequeños")
		return
	var container := Node3D.new()
	container.name = "AmbientRats"
	root.add_child(container)
	var terrain := _find_terrain_node_recursive(root)
	print("[BaseMap] _spawn_map_rats: terrain=", terrain)
	if is_instance_valid(terrain):
		bounds = bounds.grow(bounds.get_longest_axis_size() * 0.35)
	var min_sep := 28.0
	var placed: Array[Vector3] = []
	var wanted := maxi(0, ambient_rat_count)
	var attempts := 0
	while placed.size() < wanted and attempts < wanted * 30:
		attempts += 1
		var x := randf_range(bounds.position.x + bounds.size.x * 0.06, bounds.end.x - bounds.size.x * 0.06)
		var z := randf_range(bounds.position.z + bounds.size.z * 0.06, bounds.end.z - bounds.size.z * 0.06)
		var too_close := false
		for p in placed:
			if Vector2(x, z).distance_to(Vector2(p.x, p.z)) < min_sep:
				too_close = true
				break
		if too_close:
			continue
		var rat: Node3D = MAP_RAT_SCRIPT.new()
		rat.name = "Rat_%d" % placed.size()
		container.add_child(rat)
		rat.call("setup_rat", root, terrain, bounds)
		rat.call("place_now")
		var spawn_y: float = rat.global_position.y
		if rat.get("pos") != null and rat.get("pos") is Vector3:
			spawn_y = rat.get("pos").y
		if is_nan(spawn_y) or absf(spawn_y) > 500.0:
			print("[BaseMap] Rata ", rat.name, " descartada y=", spawn_y)
			rat.queue_free()
			continue
		placed.append(rat.global_position if rat.global_position != Vector3.ZERO else rat.position)
	print("[BaseMap] Ratas ambientales spawneadas: ", placed.size(), " (intentos=", attempts, ")")


func _spawn_map_scorpions(root: Node3D) -> void:
	var bounds := _compute_content_aabb(root)
	print("[BaseMap] _spawn_map_scorpions: bounds=", bounds)
	if bounds.size.x < 4.0 or bounds.size.z < 4.0:
		print("[BaseMap] Escorpiones omitidos: bounds de contenido demasiado pequeños")
		return
	var container := Node3D.new()
	container.name = "AmbientScorpions"
	root.add_child(container)
	var terrain := _find_terrain_node_recursive(root)
	print("[BaseMap] _spawn_map_scorpions: terrain=", terrain)
	if is_instance_valid(terrain):
		bounds = bounds.grow(bounds.get_longest_axis_size() * 0.35)
	var min_sep := 28.0
	var placed: Array[Vector3] = []
	var wanted := maxi(0, ambient_scorpion_count)
	var attempts := 0
	while placed.size() < wanted and attempts < wanted * 30:
		attempts += 1
		var x := randf_range(bounds.position.x + bounds.size.x * 0.06, bounds.end.x - bounds.size.x * 0.06)
		var z := randf_range(bounds.position.z + bounds.size.z * 0.06, bounds.end.z - bounds.size.z * 0.06)
		var too_close := false
		for p in placed:
			if Vector2(x, z).distance_to(Vector2(p.x, p.z)) < min_sep:
				too_close = true
				break
		if too_close:
			continue
		var scorpion: Node3D = MAP_SCORPION_SCRIPT.new()
		scorpion.name = "Scorpion_%d" % placed.size()
		container.add_child(scorpion)
		scorpion.call("setup_scorpion", root, terrain, bounds)
		scorpion.call("place_now")
		var spawn_y: float = scorpion.global_position.y
		if scorpion.get("pos") != null and scorpion.get("pos") is Vector3:
			spawn_y = scorpion.get("pos").y
		if is_nan(spawn_y) or absf(spawn_y) > 500.0:
			print("[BaseMap] Escorpión ", scorpion.name, " descartado y=", spawn_y)
			scorpion.queue_free()
			continue
		placed.append(scorpion.global_position if scorpion.global_position != Vector3.ZERO else scorpion.position)
	print("[BaseMap] Escorpiones ambientales spawneados: ", placed.size(), " (intentos=", attempts, ")")


func _spawn_ambient_birds(root: Node3D) -> void:
	if not ambient_birds_enabled or not is_instance_valid(root):
		return
	if root.get_node_or_null("AmbientBirds") != null:
		return
	var container := Node3D.new()
	container.name = "AmbientBirds"
	root.add_child(container)
	
	var bounds := _compute_content_aabb(root)
	if bounds.size.x < 4.0 or bounds.size.z < 4.0:
		var max_x = world_size * scale_factor
		var max_z = map_height * scale_factor * correction_z
		bounds = AABB(Vector3(0.0, 0.0, 0.0), Vector3(max_x, 5.0, max_z))
	
	var terrain := _find_terrain_node_recursive(root)
	var wanted := maxi(1, ambient_bird_flocks_count)
	for i in range(wanted):
		var flock = AMBIENT_BIRDS_FLOCK_SCENE.instantiate()
		flock.name = "Flock_%d" % i
		
		# Distribución aleatoria dentro del área jugable
		var x := randf_range(bounds.position.x + bounds.size.x * 0.15, bounds.end.x - bounds.size.x * 0.15)
		var z := randf_range(bounds.position.z + bounds.size.z * 0.15, bounds.end.z - bounds.size.z * 0.15)
		var y := 0.0
		if is_instance_valid(terrain) and terrain.has_method("get_height"):
			var th = terrain.get_height(Vector3(x, 0.0, z))
			if not is_nan(th):
				y = th
		
		flock.position = Vector3(x, y + flock.fly_height, z)
		container.add_child(flock)
	print("[BaseMap] Bandadas de palomas ambientales spawneadas: ", wanted)


func _compute_content_aabb(root: Node3D) -> AABB:
	var total := AABB()
	var first := true
	var skip_names := ["camera", "light", "groundplane", "gridvisual", "mapboundary", "eventmarkers", "worldenvironment", "skydome", "terraincolliders", "luces", "critternav", "critter", "ambientrats"]
	var stack: Array[Node] = [root]
	while stack.size() > 0:
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			var nl := String(n.name).to_lower()
			var skip := false
			for s in skip_names:
				if s in nl:
					skip = true
					break
			if not skip:
				var mi := n as MeshInstance3D
				if not mi.is_inside_tree():
					continue
				var wa: AABB = mi.global_transform * mi.get_aabb()
				if first:
					total = wa
					first = false
				else:
					total = total.merge(wa)
		for c in n.get_children():
			if c is Node3D:
				stack.append(c)
	return total

# Crear UI interactiva flotante de acciones (portal / vault / market / loot)
func _create_portal_jump_ui():
	interact_canvas = CanvasLayer.new()
	interact_canvas.name = "PortalUICanvas"
	interact_canvas.layer = 100
	add_child(interact_canvas)
	
	interact_hbox = HBoxContainer.new()
	interact_hbox.name = "PortalBtnContainer"
	interact_hbox.add_to_group("portal_jump_ui")
	interact_hbox.custom_minimum_size = Vector2(80, 80)
	interact_hbox.size = Vector2(80, 80)
	interact_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	interact_hbox.add_theme_constant_override("separation", 16)
	
	interact_canvas.add_child(interact_hbox)
	interact_hbox.anchor_left = 0.5
	interact_hbox.anchor_right = 0.5
	interact_hbox.anchor_top = 1.0
	interact_hbox.anchor_bottom = 1.0
	interact_hbox.grow_horizontal = Control.GROW_DIRECTION_BOTH
	interact_hbox.grow_vertical = Control.GROW_DIRECTION_BEGIN
	interact_hbox.offset_top = -130
	interact_hbox.offset_bottom = -50
	
	interact_hbox.visible = false

# Crear (lazy) una celda de botón de acción para una categoría
func _get_or_create_interact_button(key: String) -> Dictionary:
	if _interact_buttons.has(key):
		return _interact_buttons[key]
	if not is_instance_valid(interact_canvas) or not is_instance_valid(interact_hbox):
		return {}
	
	var cell = VBoxContainer.new()
	cell.name = key.capitalize() + "Btn"
	cell.custom_minimum_size = Vector2(84, 88)
	cell.add_theme_constant_override("separation", 5)
	interact_hbox.add_child(cell)
	
	var center_slot = CenterContainer.new()
	cell.add_child(center_slot)
	
	var btn_panel = PanelContainer.new()
	btn_panel.custom_minimum_size = Vector2(62, 62)
	btn_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	center_slot.add_child(btn_panel)
	
	var icon_viewport = SubViewport.new()
	icon_viewport.name = key.capitalize() + "IconViewport"
	icon_viewport.size = Vector2(96, 96)
	icon_viewport.transparent_bg = true
	icon_viewport.own_world_3d = true
	icon_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	icon_viewport.handle_input_locally = false
	icon_viewport.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
	interact_canvas.add_child(icon_viewport)
	
	var icon_cam = Camera3D.new()
	icon_cam.name = "IconCam"
	icon_cam.current = true
	icon_cam.look_at_from_position(Vector3(0, 0.8, 1.5), Vector3.ZERO)
	icon_viewport.add_child(icon_cam)
	
	var icon_light = DirectionalLight3D.new()
	icon_light.look_at_from_position(Vector3(2, 4, 2), Vector3.ZERO)
	icon_light.light_energy = 1.5
	icon_viewport.add_child(icon_light)
	
	var icon_light2 = OmniLight3D.new()
	icon_light2.position = Vector3(-1, 0.5, 0)
	icon_light2.light_energy = 0.8
	icon_light2.omni_range = 5
	icon_viewport.add_child(icon_light2)
	
	var icon_env = WorldEnvironment.new()
	var env = Environment.new()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.85, 0.82, 0.76)
	env.ambient_light_energy = 1.9
	icon_env.environment = env
	icon_viewport.add_child(icon_env)
	
	var icon_holder = Node3D.new()
	icon_holder.name = "IconModelHolder"
	icon_viewport.add_child(icon_holder)
	
	var icon_texture = TextureRect.new()
	icon_texture.name = "IconTexture"
	icon_texture.texture = icon_viewport.get_texture()
	icon_texture.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	icon_texture.size_flags_vertical = Control.SIZE_EXPAND_FILL
	icon_texture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon_texture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon_texture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn_panel.add_child(icon_texture)
	
	var forged_style = preload("res://scripts/ui/ForgedUIStyle.gd")
	var style_normal = StyleBoxFlat.new()
	style_normal.bg_color = Color(0.042, 0.038, 0.034, 0.94)
	style_normal.border_width_left = 1
	style_normal.border_width_top = 1
	style_normal.border_width_right = 1
	style_normal.border_width_bottom = 2
	style_normal.border_color = Color(0.62, 0.50, 0.32, 0.92)
	style_normal.set_corner_radius_all(6)
	style_normal.content_margin_left = 5
	style_normal.content_margin_top = 5
	style_normal.content_margin_right = 5
	style_normal.content_margin_bottom = 5
	style_normal.shadow_color = Color(0, 0, 0, 0.72)
	style_normal.shadow_size = 8
	style_normal.anti_aliasing = true
	btn_panel.add_theme_stylebox_override("panel", style_normal)

	var style_hover = style_normal.duplicate()
	style_hover.bg_color = Color(0.095, 0.082, 0.066, 0.98)
	style_hover.border_color = Color(0.92, 0.78, 0.52, 1.0)

	var style_pressed = style_normal.duplicate()
	style_pressed.bg_color = Color(0.028, 0.025, 0.021, 0.98)
	style_pressed.border_color = Color(0.84, 0.70, 0.46, 0.95)
	
	var click_button = Button.new()
	click_button.name = "ClickButton"
	click_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	click_button.size_flags_vertical = Control.SIZE_EXPAND_FILL
	click_button.modulate.a = 0
	click_button.focus_mode = Control.FOCUS_NONE
	click_button.mouse_filter = Control.MOUSE_FILTER_STOP
	click_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn_panel.add_child(click_button)
	click_button.mouse_entered.connect(func(): btn_panel.add_theme_stylebox_override("panel", style_hover))
	click_button.mouse_exited.connect(func(): btn_panel.add_theme_stylebox_override("panel", style_normal))
	click_button.button_down.connect(func(): btn_panel.add_theme_stylebox_override("panel", style_pressed))
	click_button.button_up.connect(func(): btn_panel.add_theme_stylebox_override("panel", style_hover))
	click_button.pressed.connect(_on_interact_button_pressed.bind(key))
	
	var desc_center = CenterContainer.new()
	desc_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cell.add_child(desc_center)

	var desc_label = Label.new()
	desc_label.name = key.capitalize() + "DescLabel"
	desc_label.text = ""
	desc_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	desc_label.add_theme_font_size_override("font_size", 13)
	desc_label.add_theme_color_override("font_color", forged_style.TEXT_TITLE)
	var lbl_sb = StyleBoxFlat.new()
	lbl_sb.bg_color = Color(0.040, 0.036, 0.032, 0.90)
	lbl_sb.border_color = Color(0.54, 0.44, 0.27, 0.72)
	lbl_sb.set_border_width_all(1)
	lbl_sb.set_corner_radius_all(3)
	lbl_sb.content_margin_left = 8
	lbl_sb.content_margin_right = 8
	lbl_sb.content_margin_top = 2
	lbl_sb.content_margin_bottom = 2
	desc_label.add_theme_stylebox_override("normal", lbl_sb)
	desc_center.add_child(desc_label)
	
	cell.visible = false
	
	var parts = { "cell": cell, "desc_label": desc_label, "click_button": click_button }
	_interact_buttons[key] = parts
	_interact_icons[key] = { "viewport": icon_viewport, "holder": icon_holder }
	return parts

func _get_interact_button(key: String) -> Button:
	if not _interact_buttons.has(key):
		return null
	var cb = _interact_buttons[key].get("click_button", null)
	return cb if is_instance_valid(cb) else null

func _is_interact_visible(key: String) -> bool:
	return _interact_buttons.has(key) and is_instance_valid(_interact_buttons[key]["cell"]) and _interact_buttons[key]["cell"].visible

func _press_interact(key: String) -> void:
	var btn = _get_interact_button(key)
	if btn:
		btn.pressed.emit()

# Mostrar/ocultar una celda de botón de acción (creación lazy)
func _set_interact_button(key: String, make_visible: bool, desc: String = "") -> void:
	if make_visible:
		var parts = _get_or_create_interact_button(key)
		if parts.is_empty():
			return
		parts["cell"].visible = true
		if desc != "":
			parts["desc_label"].text = desc
	elif _interact_buttons.has(key) and is_instance_valid(_interact_buttons[key]["cell"]):
		_interact_buttons[key]["cell"].visible = false

# ¿Hay algún menú de interfaz abierto (Inventario, Config, Bóveda, Mercado, etc)?
func _is_menu_open() -> bool:
	for node in get_tree().get_nodes_in_group("inventory_ui"):
		if is_instance_valid(node) and node is CanvasItem and node.visible:
			return true
	for group in ["vault_ui", "loot_ui", "market_ui"]:
		for node in get_tree().get_nodes_in_group(group):
			if not is_instance_valid(node):
				continue
			if "is_open" in node and node.get("is_open"):
				return true
			var ctrl_root = node.get_node_or_null("control_root")
			if is_instance_valid(ctrl_root) and ctrl_root.visible:
				return true
			var overlay = node.get_node_or_null("overlay")
			if is_instance_valid(overlay) and overlay.visible and overlay.modulate.a > 0.1:
				return true
	return false

func _set_portal_icon(type: String):
	if not _interact_icons.has(type):
		return
	var holder = _interact_icons[type]["holder"]
	var viewport = _interact_icons[type]["viewport"]
	if not is_instance_valid(holder) or not is_instance_valid(viewport):
		return
	for c in holder.get_children():
		holder.remove_child(c)
		c.queue_free()
	var scene: PackedScene = null
	match type:
		"portal":
			scene = MODEL_PORTAL_ICON
		"vault":
			scene = MODEL_VAULT_ICON
		"loot":
			scene = MODEL_LOOT_ICON
		"market":
			if is_instance_valid(active_market_node) and active_market_node.get("TERMINAL_MODEL_SCENE"):
				scene = active_market_node.TERMINAL_MODEL_SCENE
			else:
				scene = load("res://Mapas/assets/Mapa1/Estructuras/3D/Decorativo3/Decorativo3.glb")
		"resource":
			if is_instance_valid(active_resource_node):
				if active_resource_node.get("icon_scene"):
					scene = active_resource_node.get("icon_scene")
				elif active_resource_node.get("asset_path") and ResourceLoader.exists(active_resource_node.asset_path):
					scene = load(active_resource_node.asset_path)
			if scene == null:
				scene = MODEL_LOOT_ICON
	if scene:
		var model = scene.instantiate()
		for child_light in model.find_children("*", "Light3D", true):
			child_light.queue_free()
		
		# Auto-centrado y auto-escalado AAA para que el asset llene el botón
		var aabb = AABB()
		var first = true
		for mesh in model.find_children("*", "MeshInstance3D", true):
			if first:
				aabb = mesh.get_aabb()
				first = false
			else:
				aabb = aabb.merge(mesh.get_aabb())
		var max_dim = max(aabb.size.x, max(aabb.size.y, aabb.size.z))
		var scale_ui = 1.0
		if max_dim > 0.001:
			scale_ui = 1.4 / max_dim
		else:
			scale_ui = 2.0
		
		model.scale = Vector3.ONE * scale_ui
		model.position = -aabb.get_center() * scale_ui
		model.rotation_degrees = Vector3(0, -90, 0)
		holder.add_child(model)
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE

func _on_map_portal_jump_pressed(target_zone: String, _tx: float, _ty: float, _portal_label: String = ""):
	print("[BaseMap] Warp interactivo presionado -> Zona ", target_zone, " coord: ", _tx, ", ", _ty, " portal: ", _portal_label)
	if NetworkManager:
		var target_val: Variant = target_zone
		if target_zone.is_valid_int():
			target_val = int(target_zone)
			
		var payload = {
			"zoneId": target_val,
			"x": _tx,
			"y": _ty
		}
		# v600.2: Enviar la etiqueta del portal usado para el sello por misión (portal específico)
		if _portal_label != "":
			payload["portalLabel"] = _portal_label
		if AudioManager and AudioManager.has_method("play_portal_warp"):
			AudioManager.play_portal_warp()
		NetworkManager.send_event("changeZone", payload)

# Manejador genérico del botón de interacción (portal / vault / market / loot)
func _on_interact_button_pressed(key: String):
	match key:
		"portal":
			var btn = _get_interact_button("portal")
			if not btn:
				return
			var target = btn.get_meta("target_zone", "1")
			if has_method("_on_portal_jump_pressed") and btn.get_meta("use_extraction_handler", false):
				call("_on_portal_jump_pressed", target)
			else:
				var tx = btn.get_meta("targetX", 5000)
				var ty = btn.get_meta("targetY", 5000)
				var plabel = btn.get_meta("portal_label", "")
				_on_map_portal_jump_pressed(target, tx, ty, plabel)
		"vault":
			if is_instance_valid(active_vault_node) and active_vault_node.has_method("_interact"):
				active_vault_node._interact()
		"market":
			if is_instance_valid(active_market_node) and active_market_node.has_method("_interact"):
				active_market_node._interact()
		"loot":
			if is_instance_valid(active_loot_node) and active_loot_node.has_method("_interact"):
				active_loot_node._interact()
		"resource":
			if is_instance_valid(active_resource_node) and active_resource_node.has_method("_interact"):
				active_resource_node._interact()

# Actualizar visibilidad de los botones de acción (portal / vault / market / loot)
func _update_interact_visibility():
	if not is_instance_valid(interact_hbox):
		return
	if _is_menu_open():
		interact_hbox.visible = false
		return
	_set_interact_button("portal", _near_door_active or _near_extract_portal_active)
	_set_interact_button("vault", is_instance_valid(active_vault_node))
	_set_interact_button("market", is_instance_valid(active_market_node))
	_set_interact_button("loot", is_instance_valid(active_loot_node))
	_set_interact_button("resource", is_instance_valid(active_resource_node))
	interact_hbox.visible = (_near_door_active or _near_extract_portal_active
		or is_instance_valid(active_vault_node) or is_instance_valid(active_market_node)
		or is_instance_valid(active_loot_node) or is_instance_valid(active_resource_node))

# Mostrar botón de loot directamente (llamado desde LootDrop)
func _show_loot_button(loot: Node):
	if not is_instance_valid(interact_hbox):
		_create_portal_jump_ui()
	active_loot_node = loot
	var key_text = _get_bound_interact_key("loot_claim")
	_set_interact_button("loot", true, "ABRIR COFRE [" + key_text + " / Clic]")
	_set_portal_icon("loot")
	_update_interact_visibility()

func _hide_loot_button():
	active_loot_node = null
	_update_interact_visibility()

# Mostrar botón de recolección directamente (llamado desde ResourceNode)
func _show_resource_button(res_node: Node):
	if not is_instance_valid(interact_hbox):
		_create_portal_jump_ui()
	active_resource_node = res_node
	var key_text = _get_bound_interact_key("loot_claim")
	_set_interact_button("resource", true, "RECOLECTAR [" + key_text + " / Clic]")
	_set_portal_icon("resource")
	_update_interact_visibility()

func _hide_resource_button():
	active_resource_node = null
	_update_interact_visibility()

# Registrar/desregistrar vault para interacción
func register_vault_interaction(vault: Node):
	active_vault_node = vault
	if not is_instance_valid(interact_hbox):
		_create_portal_jump_ui()
	var key_text = _get_bound_interact_key("loot_claim")
	_set_interact_button("vault", true, "ABRIR BAÚL [" + key_text + " / Clic]")
	_set_portal_icon("vault")
	_update_interact_visibility()

func unregister_vault_interaction():
	active_vault_node = null
	_update_interact_visibility()

# v500.0: Registrar/desregistrar terminal de mercado para interacción
func register_market_interaction(market: Node):
	active_market_node = market
	if not is_instance_valid(interact_hbox):
		_create_portal_jump_ui()
	var key_text = _get_bound_interact_key("loot_claim")
	_set_interact_button("market", true, "ABRIR MERCADO [" + key_text + " / Clic]")
	_set_portal_icon("market")
	_update_interact_visibility()

func unregister_market_interaction():
	active_market_node = null
	_update_interact_visibility()

# Obtener texto de tecla interactiva
func _get_bound_interact_key(action: String) -> String:
	if not InputMap.has_action(action): return "Y"
	var events = InputMap.action_get_events(action)
	if events.size() > 0:
		var key_text = events[0].as_text().replace(" (Physical)", "").replace(" - Physical", "").to_upper()
		if key_text == "SPACE":
			key_text = "ESPACIO"
		return key_text
	return "Y"

# vUpdate: Actualizar metadatos warp de puertas existentes cuando AdminDash guarda nueva config
func _update_doors_warp_metadata():
	if active_doors.size() == 0:
		return
	var z_str = str(zone_id)
	if "." in z_str and z_str.is_valid_float():
		var z_float = float(z_str)
		if z_float == int(z_float):
			z_str = str(int(z_float))
	if not (z_str in GameConstants.MAPS_CONFIG):
		return
	var map_cfg = GameConstants.MAPS_CONFIG[z_str]
	if not map_cfg.has("objects") or not (map_cfg.objects is Array):
		return
	var door_idx = 0
	for obj in map_cfg.objects:
		if not (obj is Dictionary and obj.has("x") and obj.has("y")):
			continue
		var obj_type = str(obj.get("type", ""))
		if obj_type != "door":
			continue
		if door_idx < active_doors.size() and is_instance_valid(active_doors[door_idx]):
			var door = active_doors[door_idx]
			var new_tx = float(obj.get("targetX", 5000))
			var new_ty = float(obj.get("targetY", 5000))
			var new_tz = str(obj.get("targetZoneId", "1"))
			var old_tx = door.get_meta("targetX", 5000.0)
			door.set_meta("targetX", new_tx)
			door.set_meta("targetY", new_ty)
			door.set_meta("targetZoneId", new_tz)
			if old_tx != new_tx:
				print("[BaseMap] Puerta #", door_idx, " targetX actualizado: ", old_tx, " -> ", new_tx)
		door_idx += 1

# Procesar la cercanía al jugador para activar la interacción de puertas
func _check_doors_proximity():
	# v770.11: Bloquear proximidad de puertas en Defensa del Altar hasta fin de fase/oleada
	if _is_altar_defense_zone() and _altar_doors_locked:
		_near_door_active = false
		return
	if active_doors.size() == 0:
		_near_door_active = false
		return
		
	if not is_instance_valid(player_node):
		var players = get_tree().get_nodes_in_group("player")
		if players.size() > 0:
			player_node = players[0]
			
	var active_near_door = null
	if is_instance_valid(player_node):
		for door in active_doors:
			if is_instance_valid(door):
				var dist = player_node.global_position.distance_to(door.global_position)
				# Detección dentro del radio de 300px
				if dist <= 300.0:
					active_near_door = door
					break
					
	if active_near_door != null:
		_near_door_active = true
		var parts = _get_or_create_interact_button("portal")
		if not parts.is_empty():
			var click_btn = parts["click_button"]
			# v600.2: Etiqueta del portal usado (para sellos por misión de portal específico)
			click_btn.set_meta("portal_label", active_near_door.get_meta("door_label", ""))
			# v600.2: Sello visual si una misión activa selló este portal específico
			var seal_quest: String = ""
			if NetworkManager:
				seal_quest = NetworkManager.get_portal_seal_quest(zone_id, active_near_door.get_meta("door_label", ""))
			if seal_quest != "":
				parts["desc_label"].text = "🔒 PORTAL SELLADO - " + seal_quest
				parts["desc_label"].modulate = Color(1.0, 0.4, 0.4)
				click_btn.disabled = true
				_set_portal_icon("portal")
				return
			else:
				parts["desc_label"].modulate = Color.WHITE
				click_btn.disabled = false
				var target_zone = active_near_door.get_meta("targetZoneId", "1")
				var tx = active_near_door.get_meta("targetX", 5000)
				var ty = active_near_door.get_meta("targetY", 5000)
				
				var target_name = "Lobby / Hangar"
				if GameConstants.get("MAPS_CONFIG") and GameConstants.MAPS_CONFIG.has(target_zone):
					target_name = GameConstants.MAPS_CONFIG[target_zone].get("name", "Sector " + target_zone)
				elif target_zone == "1":
					target_name = "Lobby / Hangar"
				else:
					target_name = "Sector " + target_zone
					
				var bind_key_text = "ESPACIO"
				if InputMap.has_action("portal_jump"):
					var events = InputMap.action_get_events("portal_jump")
					if events.size() > 0:
						bind_key_text = events[0].as_text().replace(" (Physical)", "").replace(" - Physical", "").to_upper()
						if bind_key_text == "SPACE":
							bind_key_text = "ESPACIO"
							
				parts["desc_label"].text = "ENTRAR A " + target_name.to_upper() + " [" + bind_key_text + " / Clic]"
				click_btn.set_meta("target_zone", target_zone)
				click_btn.set_meta("targetX", tx)
				click_btn.set_meta("targetY", ty)
				click_btn.set_meta("use_extraction_handler", false)
		_set_portal_icon("portal")
	else:
		_near_door_active = false

# v770.11: Control de visibilidad de puertas en Defensa del Altar (solo visibles entre fases/oleadas)
func _set_altar_doors_visible(p_visible: bool):
	if not _is_altar_defense_zone():
		return
	_altar_doors_locked = not p_visible
	for d in active_doors:
		if is_instance_valid(d):
			d.visible = p_visible
			d.monitoring = p_visible
			d.monitorable = p_visible
			# compat: también ocultar colisión si usamos monitor
			if d.has_meta("altar_locked"):
				d.set_meta("altar_locked", not p_visible)
	for m in active_doors_3d:
		if is_instance_valid(m):
			m.visible = p_visible
	if not p_visible:
		_near_door_active = false
		_update_interact_visibility()
	print("[BaseMap] Puertas Altar visible=", p_visible, " locked=", _altar_doors_locked)

func _get_cam_rotate_button() -> int:
	if SettingsManager and SettingsManager.get("control_cam_rotate_btn") == "RMB":
		return MOUSE_BUTTON_RIGHT
	return MOUSE_BUTTON_LEFT

func _is_cam_rotate_button_pressed() -> bool:
	return Input.is_mouse_button_pressed(_get_cam_rotate_button())

func _reset_camera_drag_state() -> void:
	_lmb_dragging = false
	_mid_dragging = false
	set_meta("lmb_dragged", false)

func _is_social_camera_blocking_input() -> bool:
	return has_meta("social_camera_override") and bool(get_meta("social_camera_override"))

func _is_mouse_over_blocking_ui(pos: Vector2) -> bool:
	var hovered = get_viewport().gui_get_hovered_control()
	if hovered != null and not (hovered is SubViewportContainer):
		return true
	var hud_check = get_tree().get_first_node_in_group("hud")
	if hud_check and hud_check.has_method("_is_pos_over_priority_ui") and hud_check._is_pos_over_priority_ui(pos):
		return true
	return false

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_reset_camera_drag_state()

# Atajo de teclado para entrar al portal si el contenedor está visible
func _input(event):
	# v433: No robar teclas si el jugador está escribiendo (chat, inventario, etc)
	if event is InputEventKey:
		var focus_node = get_viewport().gui_get_focus_owner()
		if focus_node is LineEdit or focus_node is TextEdit:
			return

	if event.is_action_pressed("toggle_free_camera") and not event.is_echo():
		var new_mode_name = ""
		if not free_cam_active and not use_hybrid_camera:
			# De Fija a Libre
			free_cam_active = true
			use_hybrid_camera = false
			_sync_free_from_fixed()
			new_mode_name = "CÁMARA LIBRE"
		elif free_cam_active:
			# De Libre a 3D + Seguimiento
			free_cam_active = false
			use_hybrid_camera = true
			_sync_zooms_from_free()
			_camera_initialized = false
			new_mode_name = "CÁMARA 3D + SEGUIMIENTO"
		else:
			# De 3D + Seguimiento a Fija
			free_cam_active = false
			use_hybrid_camera = false
			_sync_zooms_from_free()
			new_mode_name = "CÁMARA FIJA"
		
		_reset_camera_drag_state()
		emit_signal("camera_mode_changed", free_cam_active)
		_save_camera_state()
		if has_node("/root/SettingsManager"):
			get_node("/root/SettingsManager").cam_free_active = free_cam_active
		var hud_f = get_tree().get_first_node_in_group("hud")
		if hud_f and hud_f.has_method("notify"):
			hud_f.notify(new_mode_name, "success")
		print("[BaseMap] MODO DE CÁMARA CAMBIADO A: ", new_mode_name)
		get_viewport().set_input_as_handled()

	# Click/drag para rotación de cámara (configurable: por defecto LMB)
	if event is InputEventMouseButton:
		# v302.145: En Modo Celular, la rotación de cámara es EXCLUSIVA del panel táctil (CameraJoystick).
		# Se bloquea totalmente el arrastre en la pantalla general para evitar desincronizaciones o giros accidentales.
		if SettingsManager and SettingsManager.mobile_mode:
			_reset_camera_drag_state()
			return

		var cam_btn = _get_cam_rotate_button()
		if event.button_index == cam_btn:
			# Al soltar el botón, SIEMPRE limpiar _lmb_dragging aunque el cursor esté sobre UI o haya cambiado el modo
			if not event.pressed:
				var was_lmb_dragging = _lmb_dragging
				var had_dragged = get_meta("lmb_dragged", false)
				_lmb_dragging = false
				set_meta("lmb_dragged", false)
				# Si se arrastró en el mapa, consumimos el evento para evitar selección accidental.
				# Si fue un click limpio, permitimos que pase para seleccionar enemigos o interactuar.
				if was_lmb_dragging and had_dragged and (free_cam_active or use_hybrid_camera) and not _is_social_camera_blocking_input() and not _is_mouse_over_blocking_ui(event.position):
					get_viewport().set_input_as_handled()
				return
			# Si estamos en Cámara Fija o SocialMediaCamera tiene el control, no permitir iniciar arrastre
			if (not free_cam_active and not use_hybrid_camera) or _is_social_camera_blocking_input():
				return
			if _is_mouse_over_blocking_ui(event.position):
				return
			_lmb_dragging = true
			_lmb_drag_last = event.position
			set_meta("lmb_dragged", false)

	# Scroll para zoom en cámara fija
	if not free_cam_active and not use_hybrid_camera and not _is_social_camera_blocking_input() and event is InputEventMouseButton and event.pressed:
		if (event.button_index == MOUSE_BUTTON_WHEEL_UP or event.button_index == MOUSE_BUTTON_WHEEL_DOWN):
			if _is_mouse_over_blocking_ui(event.position):
				return
			if event.button_index == MOUSE_BUTTON_WHEEL_UP:
				fixed_cam_zoom = max(MIN_CAM_ZOOM, fixed_cam_zoom - 0.04)
			else:
				fixed_cam_zoom = min(MAX_CAM_ZOOM, fixed_cam_zoom + 0.04)
			_sync_free_from_fixed()
			_save_camera_state()
			get_viewport().set_input_as_handled()

	# Middle-click drag para orbitar (solo en cámara libre)
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_MIDDLE:
		# Al soltar MMB, SIEMPRE limpiar _mid_dragging aunque esté sobre UI o haya salido de cámara libre
		if not event.pressed:
			var was_mid = _mid_dragging
			_mid_dragging = false
			if was_mid and free_cam_active and not _is_social_camera_blocking_input() and not _is_mouse_over_blocking_ui(event.position):
				get_viewport().set_input_as_handled()
			return
		if not free_cam_active or _is_social_camera_blocking_input():
			return
		if _is_mouse_over_blocking_ui(event.position):
			return
		_mid_dragging = true
		_drag_last = event.position
		get_viewport().set_input_as_handled()
		
	# Scroll para zoom en cámaras 3D (Cámara Libre y Cámara 3D + Seguimiento)
	if (free_cam_active or use_hybrid_camera) and not _is_social_camera_blocking_input() and event is InputEventMouseButton and event.pressed:
		if (event.button_index == MOUSE_BUTTON_WHEEL_UP or event.button_index == MOUSE_BUTTON_WHEEL_DOWN):
			if _is_mouse_over_blocking_ui(event.position):
				return
			if event.button_index == MOUSE_BUTTON_WHEEL_UP:
				free_cam_zoom -= 2.0
			else:
				free_cam_zoom += 2.0
			_sync_zooms_from_free()
			_save_camera_state()
			get_viewport().set_input_as_handled()
	
	# Motion drag para orbitar (como MMO: arrastrar con LMB en híbrida o libre, o MMB en libre)
	if event is InputEventMouseMotion:
		if (SettingsManager and SettingsManager.mobile_mode) or _is_social_camera_blocking_input():
			_reset_camera_drag_state()
			return
		var cam_btn = _get_cam_rotate_button()
		var cam_mask = MOUSE_BUTTON_MASK_RIGHT if cam_btn == MOUSE_BUTTON_RIGHT else MOUSE_BUTTON_MASK_LEFT
		var pc_sens = SettingsManager.pc_camera_sensitivity if (SettingsManager and "pc_camera_sensitivity" in SettingsManager) else 1.0
		if _lmb_dragging:
			if (not free_cam_active and not use_hybrid_camera) or not Input.is_mouse_button_pressed(cam_btn) or (event.button_mask & cam_mask) == 0:
				_lmb_dragging = false
				set_meta("lmb_dragged", false)
			else:
				var rel = event.relative
				set_meta("lmb_dragged", true)
				if free_cam_active:
					free_cam_h += rel.x * 0.15 * pc_sens
					free_cam_v = clamp(free_cam_v + rel.y * 0.15 * pc_sens, 1.0, 85.0)
				else:
					hybrid_cam_h += rel.x * 0.15 * pc_sens
					hybrid_cam_v = clamp(hybrid_cam_v + rel.y * 0.15 * pc_sens, -60.0, 85.0)

				_save_camera_state()
				get_viewport().set_input_as_handled()
		elif _mid_dragging:
			if not free_cam_active or not Input.is_mouse_button_pressed(MOUSE_BUTTON_MIDDLE) or (event.button_mask & MOUSE_BUTTON_MASK_MIDDLE) == 0:
				_mid_dragging = false
			else:
				var delta = event.position - _drag_last
				free_cam_h += delta.x * 0.3 * pc_sens
				free_cam_v = clamp(free_cam_v + delta.y * 0.3 * pc_sens, 1.0, 85.0)
				_drag_last = event.position
				_save_camera_state()
				get_viewport().set_input_as_handled()

		
	if event.is_action_pressed("portal_jump") and not event.is_echo():
		if _is_interact_visible("portal"):
			var p_btn = _get_interact_button("portal")
			if p_btn and not p_btn.disabled:
				_press_interact("portal")
				get_viewport().set_input_as_handled()

	if event.is_action_pressed("loot_claim") and not event.is_echo():
		for k in ["vault", "market", "loot", "resource"]:
			if _is_interact_visible(k):
				_press_interact(k)
				get_viewport().set_input_as_handled()
				break
	
# Alternar edición de cámara móvil desde Settings
func _on_mobile_camera_edit_toggled(state: int):
	var sm = get_node_or_null("/root/SettingsManager")
	if not sm or not sm.mobile_mode:
		return
	_reset_camera_drag_state()
	free_cam_active = (state != 0)
	emit_signal("camera_mode_changed", free_cam_active)
	free_orbit_mode = true
	if state != 0:
		_sync_free_from_fixed()
		_restore_camera_state()
	else:
		_sync_zooms_from_free()
		_save_camera_state()
	_was_mobile_camera_edit = state

# Lee la tecla bindeada para mostrar en notificaciones
func _get_bound_key_text(action: String) -> String:
	if not InputMap.has_action(action): return "?"
	var events = InputMap.action_get_events(action)
	if events.size() > 0:
		var e = events[0]
		if e is InputEventKey:
			var kc = e.physical_keycode if e.physical_keycode != 0 else e.keycode
			if kc != 0:
				return OS.get_keycode_string(kc).to_upper()
		elif e is InputEventMouseButton:
			return "M" + str(e.button_index)
	return "?"

func _calculate_local_aabb(node: Node3D) -> AABB:
	var total_aabb = AABB()
	var first = true
	if not is_instance_valid(node):
		return total_aabb
	
	# Pila guarda [nodo, transform_acumulado_relativo_al_root]
	var stack = [[node, Transform3D.IDENTITY]]
	while stack.size() > 0:
		var item = stack.pop_back()
		var curr = item[0]
		var accum_trans = item[1]
		
		var local_aabb = AABB()
		var has_aabb = false
		
		# En Godot 4, los nodos que heredan de VisualInstance3D (incluye GeometryInstance3D, CSGShape3D, MeshInstance3D) tienen get_aabb()
		if curr.has_method("get_aabb"):
			local_aabb = curr.get_aabb()
			has_aabb = true
		elif curr is MeshInstance3D and curr.mesh:
			local_aabb = curr.mesh.get_aabb()
			has_aabb = true
			
		if has_aabb:
			var trans_aabb = accum_trans * local_aabb
			if first:
				total_aabb = trans_aabb
				first = false
			else:
				total_aabb = total_aabb.merge(trans_aabb)
				
		for child in curr.get_children():
			if child is Node3D:
				var child_trans = accum_trans * child.transform
				stack.append([child, child_trans])
	return total_aabb

func _setup_terrain_2d_colliders():
	if not is_instance_valid(custom_scene_instance):
		return
		
	# 1. Caso A: La escena ya contiene el nodo pre-horneado "TerrainColliders" con metadata
	var baked_container = custom_scene_instance.get_node_or_null("TerrainColliders")
	if not is_instance_valid(baked_container):
		baked_container = custom_scene_instance.find_child("TerrainColliders", true, false)
		
	if is_instance_valid(baked_container) and baked_container.has_meta("terrain_polygons"):
		var polys = baked_container.get_meta("terrain_polygons")
		if polys is Array and polys.size() > 0:
			TerrainCollisionBaker2D.spawn_2d_colliders(self, polys, "MapWall_Terrain")
			print("[BaseMap] %d colisionadores 2D cargados instantáneamente desde TerrainColliders pre-horneado." % polys.size())
			return
			
	# 2. Caso B: La escena tiene Terrain3D pero no ha sido pre-horneada. Hornear dinámicamente al cargar.
	if is_instance_valid(terrain_node):
		print("[BaseMap] Terrain3D detectado sin pre-horneado. Generando colisiones 2D automáticas...")
		var polys = TerrainCollisionBaker2D.generate_terrain_polygons(
			terrain_node,
			world_size,
			map_height if map_height > 0.0 else world_size,
			scale_factor,
			correction_z,
			max_ship_terrain_height, # Umbral de altura predeterminado (montañas)
			1.0, # Paso de muestreo
			400.0, # Área mínima
			2.0,
			map_min_x,
			map_min_y
		)
		if polys.size() > 0:
			TerrainCollisionBaker2D.spawn_2d_colliders(self, polys, "MapWall_Terrain")
			print("[BaseMap] %d colisionadores 2D generados dinámicamente para Terrain3D." % polys.size())

func _spawn_objects_from_custom_scene():
	print("[BaseMap] Generando colisiones físicas 2D desde la escena 3D local...")
	var market_script = load("res://scripts/entities/MarketTerminal.gd")
	
	if not is_instance_valid(custom_scene_instance):
		return
		
	# Generar o cargar colisiones 2D del terreno (Terrain3D) de forma no destructiva
	_setup_terrain_2d_colliders()
		
	var target_root = custom_scene_instance
	
	# Reproducir en bucle las animaciones de decorativos animados (arboles/plantas)
	# instanciados directamente en la escena del mapa (no pasan por _instantiate_map_object_3d).
	_start_scene_loop_animations(target_root)
		
	# Función lambda local para buscar metadatos de tipo de objeto de manera ultra flexible
	# Soportando variantes como "Obj Type", "objtype", "ObjType", "obj_type", etc.
	var get_flexible_obj_type = func(node: Node) -> String:
		if not is_instance_valid(node):
			return ""
		for meta_name in node.get_meta_list():
			var clean = meta_name.to_lower().replace("_", "").replace(" ", "")
			if clean == "objtype":
				return str(node.get_meta(meta_name))
		return ""
		
	# v700.3: Procesar recursivamente toda la escena a partir de target_root
	var nodes_stack = []
	for child in target_root.get_children():
		if is_instance_valid(child) and child is Node:
			nodes_stack.append(child)
			
	while nodes_stack.size() > 0:
		var child = nodes_stack.pop_back()
		if not is_instance_valid(child):
			continue
			
		# Ignorar nodos de infraestructura del sistema por defecto de forma segura
		var name_lower = child.name.to_lower()
		if child.is_class("Terrain3D") or "terrain3d" in name_lower or name_lower == "terraincolliders":
			continue
		if child.is_class("WorldEnvironment") or "worldenvironment" in name_lower:
			continue
		if child is Camera3D or "camera" in name_lower:
			continue
		if child is Light3D or "light" in name_lower or child.name == "Luces":
			continue
		if name_lower == "groundplane" or name_lower == "gridvisual" or name_lower == "mapboundaryvisual" or name_lower == "eventmarkers":
			if name_lower == "mapboundaryvisual":
				var flora_grp: Node = child.get_node_or_null("ForestFlora")
				if is_instance_valid(flora_grp):
					_batch_flora_to_multimesh(flora_grp)
			continue
		if name_lower == "caveoccluders":
			for sub_occ in child.get_children():
				if is_instance_valid(sub_occ):
					for occ_part in sub_occ.get_children():
						if occ_part is Node3D and is_instance_valid(_occluder_fader):
							occ_part.set_meta("use_aabb_occlusion", true)
							occ_part.set_meta("custom_faded_alpha", 0.12)
							_occluder_fader.register_occluder(occ_part)
							for ap in occ_part.find_children("*", "AnimationPlayer", true, false):
								if ap is AnimationPlayer:
									(ap as AnimationPlayer).stop()
									(ap as AnimationPlayer).active = false
			continue

			
		# Obtener la metadata de tipo de objeto usando la función flexible
		var obj_type = get_flexible_obj_type.call(child)
		
		# --- DIAGNÓSTICO: ver qué nodo se procesa ---
		var is_collider_node = child is CollisionPolygon3D or child is CSGBox3D or child is CSGCylinder3D or (child.has_method("get_class") and child.get_class() == "CollisionPolygon3D")
		
		# Es una carpeta si: no hereda de Node3D (es un Node simple) O es un Node3D puro sin metadata
		var is_folder = false
		if not child is Node3D:
			is_folder = true
		elif child.get_class() == "Node3D" and obj_type == "" and not is_collider_node:
			is_folder = true
			
		# Si es un simple Node organizador (carpeta) sin metadata, meter sus hijos al stack.
		if is_folder:
			for sub_child in child.get_children():
				if is_instance_valid(sub_child) and sub_child is Node:
					nodes_stack.append(sub_child)
			continue
			
		# Detectar si el nodo tiene colisionadores hijos personalizados (CSGBox3D/CSGCylinder3D o CollisionPolygon3D)
		var has_custom_colliders = false
		for sub_child in child.get_children():
			if sub_child is CSGBox3D or sub_child is CSGCylinder3D or sub_child is CollisionPolygon3D or sub_child.get_class() == "CollisionPolygon3D":
				has_custom_colliders = true
				break
				
		# Agregar los hijos de este objeto al stack para que sus colisionadores/hijos se procesen individualmente.
		# Al no ser una carpeta (is_folder es false aquí), solo agregamos los hijos que sean colisionadores reales
		# para evitar procesar y registrar las mallas visuales internas de los GLB como paredes/oclusores duplicados.
		if child.get_child_count() > 0:
			for sub_child in child.get_children():
				if is_instance_valid(sub_child) and sub_child is Node:
					var sub_obj_type = get_flexible_obj_type.call(sub_child)
					var is_mesh_child = sub_child is MeshInstance3D
					var is_collider = sub_child is CSGBox3D or sub_child is CSGCylinder3D or sub_child is CollisionPolygon3D or sub_child is CollisionShape3D or sub_child.name.to_lower().contains("collider") or (not is_mesh_child and sub_child.name.to_lower().contains("pared")) or sub_obj_type != ""
					if is_collider:
						nodes_stack.append(sub_child)
			
		# Si no tiene metadata pero es una caja/polígono o nodo bajo una carpeta, por defecto es pared ("wall")
		if obj_type == "":
			obj_type = "wall"
			
		# v530.2: Si es un CollisionPolygon3D, proyectar sus vértices directamente a física 2D
		if child is CollisionPolygon3D or child.get_class() == "CollisionPolygon3D":
			var poly3d = child as CollisionPolygon3D
			var vertices3d = poly3d.polygon
			var points_2d = PackedVector2Array()
			var poly_label = str(child.name)
			
			for pt in vertices3d:
				var local_3d = Vector3(pt.x, pt.y, 0.0)
				var global_3d = poly3d.global_transform * local_3d
				var pt_2d = Vector2(
					global_3d.x / scale_factor,
					global_3d.z / (scale_factor * correction_z)
				)
				points_2d.append(pt_2d)
				
			if points_2d.size() >= 3:
				var wall_body = StaticBody2D.new()
				wall_body.name = "MapWallPoly_" + poly_label.replace(" ", "_")
				wall_body.collision_layer = 2
				wall_body.collision_mask = 0
				
				var col_poly = CollisionPolygon2D.new()
				col_poly.polygon = points_2d
				wall_body.add_child(col_poly)
				wall_body.add_to_group("walls")
				wall_body.add_to_group("obstacles")
				add_child(wall_body)
				print("[BaseMap] Polígono 2D autogenerado desde 3D: ", wall_body.name, " con ", points_2d.size(), " vértices.")
			continue
			
		var obj_label = str(child.name)
		
		# Convertir la posición 3D local del objeto en coordenadas 2D lógicas del juego
		var pos_3d = child.position
		var obj_pos = Vector2(
			pos_3d.x / scale_factor,
			pos_3d.z / (scale_factor * correction_z)
		)
		
		var scale_val = child.scale.x
		var rot_y = rad_to_deg(child.rotation.y)
		var y_offset = pos_3d.y
		
		var _critter_path = str(child.get_meta("asset_path", child.name))
		if _critter_path.to_lower().contains("piedras_apiladas"):
			_spawn_rock_critters(child)
		
		# v600.X: Registrar en OccluderFader CUALQUIER objeto del mapa local que no sea un colisionador puro.
		# Así nos aseguramos de que "market", "door" y objetos sin colisionadores personalizados también se hagan transparentes al tapar la cámara.
		if is_instance_valid(_occluder_fader) and is_instance_valid(child):
			if not (child is CSGBox3D or child is CSGCylinder3D or child is CollisionPolygon3D or child.get_class() == "CollisionPolygon3D"):
				_occluder_fader.register_occluder(child)
		
		match obj_type:
			"wall":
				# Si el objeto padre tiene colisionadores hijos personalizados,
				# omitimos crear la colisión AABB genérica del padre para evitar colisión duplicada o gigante.
				if has_custom_colliders:
					if is_instance_valid(_occluder_fader) and is_instance_valid(child):
						_occluder_fader.register_occluder(child)
					continue
					
				# Crear cuerpo de colisión sólida 2D para bloquear naves
				var wall_body = StaticBody2D.new()
				wall_body.name = "MapWall_" + obj_label.replace(" ", "_")
				wall_body.collision_layer = 2
				wall_body.collision_mask = 0
				
				# v530.3: Para CSGBox3D usamos RectangleShape2D + rotación en Y
				# Esto evita la triangulación de CollisionPolygon2D que generaba
				# el triángulo fantasma de colisión en el borde del rectángulo.
				if child is CSGBox3D or child.get_class() == "CSGBox3D":
					var box_size = child.get("size")
					if box_size != null:
						# v700.9: CSGBox3D diagonal perfecto - CollisionPolygon2D con 4 esquinas proyectadas anisotrópicamente
						# Antes: RectangleShape2D + w_2d/h_2d + rot_y fallaba en diagonal porque la proyección
						# logic_x = world_x/scale , logic_y = world_z/(scale*corr) es anisotrópica. Un rectángulo rotado
						# no puede representar la cizalla resultante (izquierda se mete dentro, derecha queda hueco flotante).
						# Solución: calcular las 4 esquinas en mundo via global_transform y proyectar cada una.
						var center_2d = Vector2(
							child.global_position.x / scale_factor,
							child.global_position.z / (scale_factor * correction_z)
						)
						var half_x = box_size.x * 0.5
						var half_z = box_size.z * 0.5
						var local_corners = [
							Vector3(half_x, 0, half_z),
							Vector3(half_x, 0, -half_z),
							Vector3(-half_x, 0, -half_z),
							Vector3(-half_x, 0, half_z)
						]
						var points_rel = PackedVector2Array()
						for lc in local_corners:
							var wp = child.global_transform * lc
							var lp = Vector2(wp.x / scale_factor, wp.z / (scale_factor * correction_z))
							points_rel.append(lp - center_2d)
						var col_poly = CollisionPolygon2D.new()
						var hull = Geometry2D.convex_hull(points_rel)
						col_poly.polygon = hull if hull.size() >= 3 else points_rel
						wall_body.add_child(col_poly)
						wall_body.add_to_group("walls")
						wall_body.add_to_group("obstacles")
						add_child(wall_body)
						wall_body.global_position = center_2d
						# Log con tamaño lógico para debug comparativo (no usado para física, solo info)
						var g_scale = child.global_transform.basis.get_scale()
						var dbg_w = box_size.x * abs(g_scale.x) / scale_factor
						var dbg_h = box_size.z * abs(g_scale.z) / (scale_factor * correction_z)
						print("[BaseMap] CSGBox3D -> Polygon4: ", wall_body.name, " size_dbg=", Vector2(dbg_w, dbg_h), " pos=", center_2d, " pts=", points_rel)
						if child.name.to_lower().contains("collider") or child.get_parent() != target_root:
							child.visible = false
						elif is_instance_valid(_occluder_fader) and is_instance_valid(child):
							_occluder_fader.register_occluder(child)
					else:
						print("[BaseMap] CSGBox3D sin propiedad size, se omite: ", obj_label)
				elif child is CSGCylinder3D or child.get_class() == "CSGCylinder3D":
					# v700.8: CSGCylinder3D exacto anisotrópico - corrige Norte-Sur (Z) que quedaba +41% grande
					# Box usa: w_2d=world_w/scale_factor (Oeste-Este) , h_2d=world_d/(scale_factor*correction_z) (Norte-Sur)
					# Un cilindro 3D circular se vuelve elipse en 2D lógico (rx != ry). CircleShape2D no puede representar elipse,
					# por eso antes Oeste-Este perfecto pero Norte-Sur gigante (radius/scale_factor en ambos ejes).
					# Solución: CollisionPolygon2D elipse con rx/ry separados, pixel-perfect en ambos ejes.
					var cyl_radius = child.get("radius")
					if cyl_radius != null:
						var g_scale = child.global_transform.basis.get_scale()
						var world_rx = float(cyl_radius) * abs(g_scale.x)
						var world_ry = float(cyl_radius) * abs(g_scale.z)
						var rx_2d = world_rx / scale_factor
						var ry_2d = world_ry / (scale_factor * correction_z)
						var center_2d = Vector2(
							child.global_position.x / scale_factor,
							child.global_position.z / (scale_factor * correction_z)
						)
						# Generar elipse 32 puntos (precisión visual + colisión)
						var points = PackedVector2Array()
						var segs = 32
						for i in range(segs):
							var ang = (TAU * float(i)) / float(segs)
							points.append(Vector2(cos(ang) * rx_2d, sin(ang) * ry_2d))
						var col_poly = CollisionPolygon2D.new()
						col_poly.polygon = points
						wall_body.add_child(col_poly)
						wall_body.add_to_group("walls")
						wall_body.add_to_group("obstacles")
						add_child(wall_body)
						wall_body.global_position = center_2d
						if child.name.to_lower().contains("collider") or child.get_parent() != target_root:
							child.visible = false
						elif is_instance_valid(_occluder_fader) and is_instance_valid(child):
							_occluder_fader.register_occluder(child)
					else:
						print("[BaseMap] CSGCylinder3D sin propiedad radius, se omite: ", obj_label)
				else:
					# Para cualquier otro objeto: usar AABB en espacio global (incluye escala y rotación)
					var global_aabb: AABB
					if child.has_method("get_aabb"):
						global_aabb = child.global_transform * child.get_aabb()
					else:
						global_aabb = _calculate_local_aabb(child)
					
					var w_2d = global_aabb.size.x / scale_factor
					var h_2d = global_aabb.size.z / (scale_factor * correction_z)
					
					if w_2d < 1.0 or h_2d < 1.0:
						w_2d = 100.0 * scale_val
						h_2d = 20.0 * scale_val
					
					var aabb_center_2d = Vector2(
						global_aabb.get_center().x / scale_factor,
						global_aabb.get_center().z / (scale_factor * correction_z)
					)
					
					var col = CollisionShape2D.new()
					var ratio = w_2d / h_2d if h_2d > 0 else 1.0
					if ratio >= 0.82 and ratio <= 1.22:
						var circle = CircleShape2D.new()
						circle.radius = w_2d / 2.0
						col.shape = circle
					else:
						var rect = RectangleShape2D.new()
						rect.size = Vector2(w_2d, h_2d)
						col.shape = rect
					
					col.position = Vector2.ZERO
					wall_body.add_child(col)
					wall_body.add_to_group("walls")
					wall_body.add_to_group("obstacles")
					add_child(wall_body)
					# Usar la posición GLOBAL del centro del AABB para colocar el body
					wall_body.global_position = aabb_center_2d
					print("[BaseMap] Wall AABB global 2D: ", wall_body.name, " size=", Vector2(w_2d, h_2d), " pos=", aabb_center_2d)
					if is_instance_valid(_occluder_fader) and is_instance_valid(child):
						_occluder_fader.register_occluder(child)
				
			"door":
				# Recuperar el destino de salto priorizando GameConstants.MAPS_CONFIG (Admin Dash / Server)
				var fallback_tz = str(child.get_meta("targetZoneId", "1") if child.has_meta("targetZoneId") else "1")
				var fallback_tx = float(child.get_meta("targetX", 5000.0) if child.has_meta("targetX") else 5000.0)
				var fallback_ty = float(child.get_meta("targetY", 5000.0) if child.has_meta("targetY") else 5000.0)
				
				var target_z = fallback_tz
				var target_x = fallback_tx
				var target_y = fallback_ty
				
				var z_key = str(zone_id)
				if "." in z_key and z_key.is_valid_float():
					var z_f = float(z_key)
					if z_f == int(z_f): z_key = str(int(z_f))
					
				if GameConstants.get("MAPS_CONFIG") and GameConstants.MAPS_CONFIG.has(z_key):
					var m_cfg = GameConstants.MAPS_CONFIG[z_key]
					if m_cfg.has("objects") and m_cfg.objects is Array:
						var door_cfgs = m_cfg.objects.filter(func(o): return o is Dictionary and (o.get("type") == "door" or o.get("type") == "portal"))
						for cfg_obj in door_cfgs:
							var cfg_label = str(cfg_obj.get("label", ""))
							if cfg_label == obj_label or door_cfgs.size() == 1:
								target_z = str(cfg_obj.get("targetZoneId", target_z))
								target_x = float(cfg_obj.get("targetX", target_x))
								target_y = float(cfg_obj.get("targetY", target_y))
								break
				
				# Si el mapa destino está marcado como visible = false en MAPS_CONFIG, no renderizar ni activar colisión
				if GameConstants.get("MAPS_CONFIG") and GameConstants.MAPS_CONFIG.has(target_z):
					var target_map_cfg = GameConstants.MAPS_CONFIG[target_z]
					if target_map_cfg.has("visible") and target_map_cfg.get("visible") == false:
						print("[BaseMap] Omitiendo puerta custom 3D al mapa inactivo: ", target_z)
						child.visible = false
						continue

				# Crear área lógica de Warp / Portal interactivo
				var door = Area2D.new()
				door.name = "MapDoor_" + obj_label.replace(" ", "_")
				door.collision_mask = 1
				door.collision_layer = 0
				
				var col = CollisionShape2D.new()
				var circle = CircleShape2D.new()
				circle.radius = 300.0
				col.shape = circle
				door.add_child(col)
				
				door.set_meta("targetZoneId", target_z)
				door.set_meta("targetX", target_x)
				door.set_meta("targetY", target_y)
				door.set_meta("door_label", obj_label)
				
				add_child(door)
				door.global_position = obj_pos
				active_doors.append(door)
				active_doors_3d.append(child) # Registrar el nodo 3D de la escena para que rote en runtime
				# v770.11: Ocultar puertas en Defensa del Altar hasta fin de fase/oleada
				if _is_altar_defense_zone():
					door.visible = false
					door.set_meta("altar_locked", true)
					child.visible = false
					_altar_doors_locked = true
				
				if not is_instance_valid(interact_hbox):
					_create_portal_jump_ui()
				print("[BaseMap] Portal enlazado exitosamente: ", obj_label, " -> Destino Zona: ", target_z, " pos=(", target_x, ", ", target_y, ")")
			"spawner":
				# v770.12: Spawner de enemigos (Puerta3) - solo visual en escena custom, sin física
				# child ya es el modelo 3D Puerta3 colocado en el editor
				child.set_meta("spawner_label", obj_label)
				# El nodo ya está en la escena, solo registrar para referencia
				print("[BaseMap] Spawner enemigo (Puerta3) vinculado desde escena custom: ", obj_label, " @ ", obj_pos)
				
			"market":
				if market_script:
					var market = Area2D.new()
					market.name = "MapMarket_" + obj_label.replace(" ", "_")
					market.set_script(market_script)
					market.set_meta("custom_scale", scale_val)
					market.set_meta("custom_rot_y", rot_y)
					market.set_meta("custom_y_offset", y_offset)
					market.set_meta("asset_path", "")
					market.set_meta("skip_3d_model", true) # v700.3: Evitar duplicación visual en runtime
					add_child(market)
					market.global_position = obj_pos
					
			"tower":
				# Colisión física sólida circular para torres PVP
				var tower = StaticBody2D.new()
				tower.name = "MapTower_" + obj_label.replace(" ", "_")
				tower.collision_layer = 2
				tower.collision_mask = 0
				
				var col = CollisionShape2D.new()
				var circle = CircleShape2D.new()
				circle.radius = 60.0
				col.shape = circle
				tower.add_child(col)
				tower.add_to_group("towers")
				add_child(tower)
				tower.global_position = obj_pos
				if is_instance_valid(_occluder_fader) and is_instance_valid(child):
					_occluder_fader.register_occluder(child)
				
			"altar":
				# Altar de Defensa del Altar
				# v770.11 FIX: El radio de colisión debe ser fijo (160px área / 120px sólido), NO multiplicar por scale_val (15x)
				# Antes: 100px * 15 = 1500px de radio (3.000px de diámetro) bloqueaba todo el pasillo central y expulsaba la nave a Y:2422.
				var altar_area = Area2D.new()
				altar_area.name = "AltarArea2D"
				altar_area.collision_layer = 1 | 2
				altar_area.collision_mask = 1 | 2
				altar_area.global_position = obj_pos
				altar_area.add_to_group("altar")
				
				var col_shape = CollisionShape2D.new()
				var circle = CircleShape2D.new()
				circle.radius = 160.0
				col_shape.shape = circle
				altar_area.add_child(col_shape)
				add_child(altar_area)
				
				var static_body = StaticBody2D.new()
				static_body.name = "AltarStaticBody2D"
				static_body.collision_layer = 2
				static_body.collision_mask = 0
				static_body.global_position = obj_pos
				
				var static_col = CollisionShape2D.new()
				var static_circle = CircleShape2D.new()
				static_circle.radius = 120.0
				static_col.shape = static_circle
				static_body.add_child(static_col)
				add_child(static_body)
				print("[BaseMap] Altar instanciado desde escena 3D con colisión física de radio 120px en ", obj_pos)
				if is_instance_valid(_occluder_fader) and is_instance_valid(child):
					_occluder_fader.register_occluder(child)
					
			"chest", "vault":
				var vault_script = load("res://scripts/entities/Vault.gd")
				if vault_script:
					var vault = Area2D.new()
					vault.name = "MapVault_" + obj_label.replace(" ", "_")
					vault.set_script(vault_script)
					vault.set_meta("custom_scale", scale_val)
					vault.set_meta("custom_rot_y", rot_y)
					vault.set_meta("custom_y_offset", y_offset)
					vault.set_meta("skip_3d_model", true) # v700.3: Evitar duplicación visual en runtime
					add_child(vault)
					vault.global_position = obj_pos
					print("[BaseMap] Baúl instanciado lógicamente desde escena personalizada: ", obj_label, " @ ", obj_pos)
					
			"spawn":
				print("[BaseMap] Punto de spawn registrado lógicamente: ", obj_label, " @ ", obj_pos)
				
			"decor", "custom":
				# No requieren física sólida ni interacción lógica
				pass
				
			_:
				pass
	
	# Ratas ambientales: solo en Mapa 3 (piso + montañas via Terrain3D)
	var zid := str(zone_id)
	if "." in zid and zid.is_valid_float():
		zid = str(int(float(zid)))
	var scene_src := ""
	if is_instance_valid(custom_scene_instance):
		scene_src = String(custom_scene_instance.scene_file_path).to_lower()
	if zid == "3" or "mapa_3" in scene_src:
		print("[BaseMap] Gate de ratas OK (zone_id=", zone_id, " scene=", scene_src, ")")
		_spawn_map_rats(target_root)
	else:
		print("[BaseMap] Gate de ratas SKIP (zone_id=", zone_id, " scene=", scene_src, ")")

	# Escorpiones ambientales: solo en Mapa 2 (desierto / rocas)
	if zid == "2" or "mapa_2" in scene_src:
		print("[BaseMap] Gate de escorpiones OK (zone_id=", zone_id, " scene=", scene_src, ")")
		_spawn_map_scorpions(target_root)
	else:
		print("[BaseMap] Gate de escorpiones SKIP (zone_id=", zone_id, " scene=", scene_src, ")")

	# Aves ambientales (siluetas voladoras que se asustan y cruzan el cielo)
	_spawn_ambient_birds(target_root)

func _on_root_viewport_size_changed() -> void:
	if is_instance_valid(viewport_container) and viewport_container.stretch:
		return
	if is_instance_valid(sub_viewport):
		var vp := get_viewport()
		if is_instance_valid(vp):
			sub_viewport.size = vp.size

func _exit_tree() -> void:
	var tree := get_tree()
	if tree and is_instance_valid(tree.get_root()) and tree.get_root().size_changed.is_connected(_on_root_viewport_size_changed):
		tree.get_root().size_changed.disconnect(_on_root_viewport_size_changed)
	if NetworkManager:
		if NetworkManager.config_updated.is_connected(_on_network_config_updated):
			NetworkManager.config_updated.disconnect(_on_network_config_updated)
		if NetworkManager.admin_config_updated.is_connected(_on_network_config_updated):
			NetworkManager.admin_config_updated.disconnect(_on_network_config_updated)

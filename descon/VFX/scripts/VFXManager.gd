extends Node

# VFXSystem.gd (Architecture v164.12 - RE-SAVED)
# Manager central de efectos visuales (Explosiones, Nova, Rifts)

signal warmup_complete  # Emitida al finalizar el warmup de recursos

var _warmup_cache: Dictionary = {}
var _zone_cache: Dictionary = {} # Caché dinámica de recursos de mapa/zona (se purga al salir del mapa)
var _vfx_pools: Dictionary = {} # { scene_path: Array[Node] } (v313.6)
var _warmed_materials: Array[Material] = [] # Caché de retención fuerte de materiales (v313.8)
var _loading_refs: Dictionary = {}

var static_textures_to_cache = [
  "res://assets/Esferas/EsferaAmarilla1.png",
  "res://assets/Esferas/EsferaAzul1.png",
  "res://assets/Esferas/EsferaRoja1.png",
  "res://assets/Esferas/EsferaVerde1.png",
  "res://assets/Esferas/3D/EsferaAmarilla/EsferaAmarilla_EsferaAmarilla_basecolor.jpg",
  "res://assets/Esferas/3D/EsferaAmarilla/EsferaAmarilla_EsferaAmarilla_normal.jpg",
  "res://assets/Esferas/3D/EsferaAmarilla/EsferaAmarilla_EsferaAmarilla_rm.jpg",
  "res://assets/Esferas/3D/EsferaAzul/EsferaAzul_EsferaAzul_basecolor.jpg",
  "res://assets/Esferas/3D/EsferaRoja/EsferaRoja_EsferaRoja_basecolor.jpg",
  "res://assets/Esferas/3D/EsferaVerde/EsferaVerde_EsferaVerde_basecolor.jpg",
  "res://assets/Skills/Marco Contenedor.png",
  "res://assets/Skills/Marco Contenedor Dorado.png",
  "res://assets/Skills/Iconos/Ataque/Hookshot/Hookshot.png",
  "res://assets/Skills/Iconos/Ataque/Miedo/Miedo.png",
  "res://assets/Skills/Iconos/Ataque/Provocacion/Provocacion.png",
  "res://assets/Skills/Iconos/Ataque/Reflect/Reflect.png",
  "res://assets/Skills/Iconos/Cura/Auto Reparacion/AutoReparacion.png",
  "res://assets/Skills/Iconos/Cura/Baliza Curativa/Baliza Curativa.png",
  "res://assets/Skills/Iconos/Cura/Nano Regeneracion/Nano Regeneracion.png",
  "res://assets/Skills/Iconos/Cura/Regeneracion Alfa/Regeneracion Alfa.png",
  "res://assets/Skills/Iconos/Cura/Vinculo Vital/Vinculo Vital.png",
  "res://assets/Skills/Iconos/Defensa/Barrera de Viento/Barrera de Viento.png",
  "res://assets/Skills/Iconos/Defensa/Bomba de Humo/Bomba de Humo.png",
  "res://assets/Skills/Iconos/Defensa/Camino de Hielo/Camino de Hielo.png",
  "res://assets/Skills/Iconos/Defensa/Escudo Celular/Escudo Celular.png",
  "res://assets/Skills/Iconos/Utilidad/Destello/Destello.png",
  "res://assets/Skills/Iconos/Utilidad/Invisibilidad/Invisibilidad.png",
  "res://assets/Skills/Iconos/Utilidad/Invulnerabilidad/Invulnerabilidad.png",
  "res://assets/Skills/Iconos/Utilidad/Resurrecion/Resurrecion.png",
  "res://assets/Skills/Iconos/Utilidad/HyperDash/HyperDash.png",
  "res://assets/Skills/Iconos/Utilidad/Turbo Impulso/Turbo Impulso.png",
  "res://assets/Skills/Iconos/Definitivas/Sobrecarga Omega/Sobrecarga Omega.png",
  "res://assets/Skills/Iconos/Definitivas/Sentencia de Ejecucion/Sentencia de Ejecucion.png",
  "res://assets/Skills/Iconos/Definitivas/Bastion Colosal/Bastion Colosal.png",
  "res://assets/Skills/Iconos/Definitivas/Pulso Disruptor/Pulso Disruptor.png",
  "res://assets/Skills/Iconos/Definitivas/Florecer Vital/Florecer Vital.png",
  "res://assets/Skills/Iconos/Definitivas/Santuario Purificador/Santuario Purificador.png",
  "res://assets/Skills/Iconos/Definitivas/Paso Fantasma/Paso Fantasma.png",
  "res://assets/Skills/Iconos/Definitivas/Overclock Temporal/Overclock Temporal.png",

  # Texturas de Efectos Visuales de Habilidades y Reflect
  "res://VFX/textures/skills/Reflect (Rojo)/Reflect Aura (Transp).png",
  "res://VFX/textures/skills/Reflect (Rojo)/Reflect (Transp).png",
  "res://VFX/textures/skills/Reflect (Rojo)/Reflect Aura.png",
  "res://VFX/textures/skills/Curacion(Transp).png",
  "res://VFX/textures/skills/Curacion.png",
  "res://VFX/textures/skills/Escudo(Transp).png",
  "res://VFX/textures/skills/Escudo.png",
  "res://VFX/textures/skills/Velocidad(Transp).png",
  "res://VFX/textures/skills/Velocidad.png",

  "res://assets/Talentos/ContenedorGrande.png",
  "res://assets/UI/hand_interact.jpg",
  "res://assets/UI/Chat/Chat(Transp).png",
  "res://assets/UI/Chat/Chat.png",
  "res://assets/UI/Equipo/Equipo(Transp).png",
  "res://assets/UI/Equipo/Equipo.png",
  "res://assets/UI/Habilidades/Habilidades(Transp).png",
  "res://assets/UI/Habilidades/Habilidades.png",
  "res://assets/UI/Minimapa/Minimapa(Transp).png",
  "res://assets/UI/Minimapa/Minimapa.png",
  "res://assets/UI/Perfil/Perfil(Transp).png",
  "res://assets/UI/Perfil/Perfil.png",
  "res://assets/Armas/Arma1/Arma1.png",
  "res://assets/Armas/Arma2/Arma2.png",
  "res://assets/Armas/Arma3/Arma3.png",
  "res://assets/Armas/Arma4/Arma4.png",
  "res://assets/Armas/Arma5/Arma5.png",
  "res://assets/Armas/Arma6/Arma6.png",
  "res://assets/Escudos/Escudo1/Escudo1.png",
  "res://assets/Escudos/Escudo2/Escudo2.png",
  "res://assets/Escudos/Escudo3/Escudo3.png",
  "res://assets/Escudos/Escudo4/Escudo4.png",
  "res://assets/Escudos/Escudo5/Escudo5.png",
  "res://assets/Escudos/Escudo6/Escudo6.png",
  "res://assets/Motores/Motor1/Motor1.png",
  "res://assets/Motores/Motor2/Motor2.png",
  "res://assets/Motores/Motor3/Motor3.png",

  # Íconos y texturas de Municiones
  "res://assets/Municiones/Iconos/laser/Laser.png",
  "res://assets/Municiones/Iconos/missile/Missile.png",
  "res://assets/Municiones/Iconos/mine/Mine.png",
  "res://assets/Municiones/Iconos/melee/Melee.png",
  "res://assets/Municiones/Iconos/heal/Heal.png",
  "res://assets/Municiones/Iconos/siphon/Siphon.png",
  "res://assets/Municiones/Iconos/emp/Emp.png",
  "res://assets/Municiones/Iconos/electron/Electron.png",
  "res://assets/Municiones/Lasers/Laser1/Laser1.png",
  "res://assets/Municiones/Lasers/Laser2/Laser2-1.png",
  "res://assets/Municiones/Lasers/Laser2/Laser2.png",
  "res://assets/Municiones/Minas/Mina1/Mina1.png",
  "res://assets/Municiones/Minas/Mina2/Mina2-1.png",
  "res://assets/Municiones/Minas/Mina2/Mina2.png",
  "res://assets/Municiones/Minas/Mina3/Mina3-1.png",
  "res://assets/Municiones/Minas/Mina3/Mina3.png",
  "res://assets/Municiones/Misiles/Misil1/Misil1.png",
  "res://assets/Municiones/Misiles/Misil2/Misil2-1.png",
  "res://assets/Municiones/Misiles/Misil2/Misil2.png",
  "res://assets/Municiones/Misiles/Misil3/Misil3-1.png",
  "res://assets/Municiones/Misiles/Misil3/Misil3.png",
  "res://assets/Municiones/Siphon/Siphon1/Siphon1.png",

  # Combat-VFX textures
  "res://VFX/textures/T_VFX_FireBall_s1_alpha.jpg",
  "res://VFX/textures/T_VFX_smoke_1.PNG",
  "res://VFX/textures/T_VFX_sparks42.jpg",
  "res://VFX/textures/T_VFX_Noise_019.png",
  "res://VFX/textures/T_VFX_Noise_531.png",
  "res://VFX/textures/T_VFX_Noise21d_tiled.png",
  "res://VFX/textures/T_VFX_Flare_15.PNG",
  "res://VFX/textures/T_VFX_Glo31.png",
  "res://VFX/textures/T_VFX_sparks112.jpg",
  "res://VFX/textures/T_Hex1_inv.jpg",
  "res://VFX/textures/T_VFX_Smoke_4_alpha.PNG",
  "res://VFX/textures/T_VFX_SparklesF21.jpg",
  "res://VFX/textures/T_GW_WaterNormal_01_b.PNG",

  "res://assets/Personajes/3D/Nave11/Nave11.glb",
  "res://assets/Personajes/3D/Nave12/Nave12.glb",
  "res://assets/Personajes/3D/Nave13/Nave13.glb",
  "res://assets/Esferas/3D/EsferaAzul/EsferaAzul.glb",
  "res://assets/Esferas/3D/EsferaRoja/EsferaRoja.glb",
  "res://assets/Esferas/3D/EsferaAmarilla/EsferaAmarilla.glb",
  "res://assets/Esferas/3D/EsferaVerde/EsferaVerde.glb",
  "res://VFX/scenes/projectiles/VFX_Cube_projectile.tscn",
  "res://VFX/scenes/projectiles/VFX_Hadouken.tscn",
  "res://VFX/scenes/hits/VFX_Hit_hadouken.tscn",
  "res://VFX/scenes/hits/VFX_Hit_cyber.tscn",
  "res://VFX/scenes/anticipation/VFX_Anticipation_hadouken.tscn",
  "res://VFX/scenes/anticipation/VFX_Anticipation_wave_digital.tscn",
  "res://VFX/scenes/projectiles/VFX_Laser_projectile.tscn",
  "res://VFX/scenes/hits/VFX_Laser_Hit.tscn",
  "res://VFX/scenes/projectiles/VFX_Siphon_projectile.tscn",
  "res://VFX/scenes/hits/VFX_Siphon_Hit.tscn",
  "res://VFX/scenes/projectiles/VFX_Fire_ball_type_B.tscn",
  "res://VFX/scenes/projectiles/VFX_Fire_strike.tscn",
  "res://VFX/scenes/shields/VFX_Shield_hex.tscn",
  "res://VFX/scenes/shields/VFX_Shield_demon.tscn",
  "res://VFX/scenes/shields/VFX_Shield_yellow.tscn",
  "res://VFX/scenes/hits/VFX_Hit_Hex_Sphere.tscn",
  "res://VFX/scenes/hits/VFX_Hit_sphere_demon.tscn",
  "res://VFX/scenes/hits/VFX_Hit_sphere_green.tscn",
  "res://VFX/scenes/hits/VFX_Hit_sphere_bbasic.tscn",
  "res://VFX/scenes/anticipation/VFX_Anticipation_fire_1.tscn",
  "res://VFX/scenes/anticipation/VFX_Anticipation_fire_3.tscn",
  "res://VFX/scenes/anticipation/VFX_Anticipation_wave_1.tscn",
  "res://VFX/scenes/projectiles/VFX_Darkness_projectile.tscn",
  "res://VFX/scenes/projectiles/VFX_Electric_strike.tscn",
  "res://VFX/scenes/projectiles/VFX_Fire_ball_standar.tscn",
  "res://VFX/scenes/hits/VFX_Hit_blue_wild.tscn",
  "res://VFX/scenes/hits/VFX_Hit_dark.tscn",
  "res://VFX/scenes/hits/VFX_Hit_electric.tscn",
  "res://VFX/scenes/hits/VFX_Hit_fire_1.tscn",
  "res://VFX/scenes/hits/VFX_Hit_fire_2.tscn",
  "res://VFX/scenes/hits/VFX_Hit_fire_3.tscn",
  "res://VFX/scenes/anticipation/VFX_Laser_Anticipation.tscn",
  "res://VFX/scenes/shields/VFX_Shield_blue_basic.tscn",
  "res://VFX/scenes/shields/VFX_Shield_blue_w_pyramid.tscn",
  "res://VFX/scenes/shields/VFX_Shield_blue_wild.tscn",
  "res://VFX/scenes/projectiles/vfx_std_fire_ball.tscn"
]

var static_models_to_cache = [
	"res://assets/Personajes/3D/Nave1/futuristic+jet+3d+model_Clone1.glb",
	"res://assets/Personajes/3D/Nave2/Nave2.glb",
	"res://assets/Personajes/3D/Nave3/Nave3.glb",
	"res://assets/Personajes/3D/Nave4/Nave4.glb",
	"res://assets/Personajes/3D/Nave5/Nave5.glb",
	"res://assets/Personajes/3D/Nave6/Nave6.glb",
	"res://assets/Personajes/3D/Nave7/Nave7.glb",
	"res://assets/Personajes/3D/Nave8/Nave8.glb",
	"res://assets/Personajes/3D/Nave9/Nave9.glb",
	"res://assets/Personajes/3D/Nave10/Nave10.glb",
	"res://assets/Personajes/3D/Nave11/Nave11.glb",
	"res://assets/Personajes/3D/Nave12/Nave12.glb",
	"res://assets/Personajes/3D/Nave13/Nave13.glb",
	
	"res://assets/Enemigos/3D/Enemigo1/Enemigo1.glb",
	"res://assets/Enemigos/3D/Enemigo2/Enemigo2.glb",
	"res://assets/Enemigos/3D/Enemigo3/Enemigo3.glb",
	"res://assets/Enemigos/3D/Enemigo4/Enemigo4.glb",
	"res://assets/Enemigos/3D/Enemigo5/Enemigo5.glb",
	"res://assets/Enemigos/3D/Enemigo6/Enemigo6.glb",
	"res://assets/Enemigos/3D/Enemigo7/Enemigo7.glb",
	"res://assets/Enemigos/3D/Enemigo8/Enemigo8.glb",
	"res://assets/Enemigos/3D/Enemigo9/Enemigo9.glb",
	"res://assets/Enemigos/3D/Enemigo10/Enemigo10.glb",
	"res://assets/Enemigos/3D/Enemigo11/Enemigo11.glb",
	"res://assets/Enemigos/3D/Enemigo12/Enemigo12.glb",
	"res://assets/Enemigos/3D/Enemigo13/Enemigo13.glb",
	
	"res://assets/Enemigos/3D/Bosses/Boss1/Boss1.glb",
	"res://assets/Enemigos/3D/Bosses/Boss2/Boss2.glb",
	"res://assets/Enemigos/3D/Bosses/Boss3/Boss3.glb",
	"res://assets/Enemigos/3D/Bosses/Boss10/ArañaRobotica.glb",
	
	"res://assets/Pilares/3D/Pilar1/Pilar1.glb",
	
	"res://assets/Esferas/3D/EsferaRoja/EsferaRoja.glb",
	"res://assets/Esferas/3D/EsferaAzul/EsferaAzul.glb",
	"res://assets/Esferas/3D/EsferaVerde/EsferaVerde.glb",
	"res://assets/Esferas/3D/EsferaAmarilla/EsferaAmarilla.glb",
	
	"res://assets/Puertas/3D/Puerta2/Puerta2.glb",
	"res://assets/Contenedores/Baules/3D/Baul1/Baul1.glb",
	"res://assets/Contenedores/Cofres/3D/Cofre1/Cofre1.glb",
	"res://assets/Altares/3D/Altar1/Altar1.glb",
	"res://assets/Arenas PVP/3D/Torres/Torre1/Torre1.glb"
]

func _ready():
	add_to_group("vfx_system")
	print("[VFX] Sistema restaurado para compatibilidad de escenas.")
	
	# Iniciar el precalentamiento y caché al arrancar de forma diferida si no está el Bootloader
	var main_scene = ProjectSettings.get_setting("application/run/main_scene")
	if main_scene != "res://scenes/Bootloader.tscn":
		call_deferred("_run_shader_warmup")

func _add_loading_ship(parent: Node3D, path: String, pos: Vector3, s: float, ship_id: int = -1) -> Node3D:
	if not ResourceLoader.exists(path):
		return null
	var glb = load(path)
	if not glb:
		return null
	var model_inst = glb.instantiate()
	if not model_inst is Node3D:
		model_inst.queue_free()
		return null
	
	# Contenedor pivote para cinemática (igual a la jerarquía de _3d_model y actual_model en Entity.gd)
	var ship_container = Node3D.new()
	ship_container.name = "LoadingShipContainer"
	ship_container.position = pos
	ship_container.scale = Vector3(s, s, s)
	
	# Buscar configuración en AdminDash (GameConstants.SHIP_MODELS)
	var ship_data = {}
	if GameConstants and "SHIP_MODELS" in GameConstants and GameConstants.SHIP_MODELS is Array:
		for sm in GameConstants.SHIP_MODELS:
			if (ship_id > 0 and int(sm.get("id", -1)) == ship_id) or str(sm.get("assetPath", "")) == path:
				ship_data = sm
				break
	
	# Aplicar rotación configurada en AdminDash; si no hay, (0, 0, 0)
	var rx = float(ship_data.get("rotX", 0))
	var ry = float(ship_data.get("rotY", 0))
	var rz = float(ship_data.get("rotZ", 0))
	model_inst.rotation_degrees = Vector3(rx, ry, rz)
	
	ship_container.add_child(model_inst)
	parent.add_child(ship_container)
	return ship_container

func _create_starfield_3d(parent: Node3D):
	# MultiMesh = 1 draw call y ~3,200 triángulos totales (antes 320 nodos x 4,000 tris = 1.28M tris)
	var num_stars := 200
	var sm = SphereMesh.new()
	sm.radius = 0.02
	sm.height = 0.04
	sm.radial_segments = 4
	sm.rings = 2

	var mm = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.instance_count = num_stars
	mm.visible_instance_count = num_stars
	mm.mesh = sm

	for i in range(num_stars):
		var dir = Vector3(
			randf_range(-1.0, 1.0),
			randf_range(-1.0, 1.0),
			randf_range(-1.0, 1.0)
		).normalized()
		var dist = randf_range(12.0, 26.0)
		var pos = dir * dist
		var s = randf_range(0.7, 1.4)
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * s), pos))

		var b = randf_range(0.6, 1.0)
		var tint = randf()
		var col: Color
		if tint < 0.15: col = Color(b * 0.8, b * 0.85, b)
		elif tint < 0.3: col = Color(b, b * 0.85, b * 0.7)
		elif tint < 0.45: col = Color(b * 0.7, b * 0.8, b)
		else: col = Color(b, b, b * (0.9 + randf() * 0.1))
		mm.set_instance_color(i, col)

	var mat = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color.WHITE

	var mmi = MultiMeshInstance3D.new()
	mmi.name = "StarfieldMultiMesh"
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	parent.add_child(mmi)

func _create_nebula_clouds(parent: Node3D):
	var cols = [
		Color(0.4, 0.2, 0.6, 0.08), # Violeta
		Color(0.2, 0.5, 0.8, 0.06), # Azul
		Color(0.6, 0.15, 0.3, 0.05), # Magenta
		Color(0.1, 0.6, 0.4, 0.05)  # Verde esmeralda
	]
	for i in range(4):
		var cloud = MeshInstance3D.new()
		cloud.mesh = SphereMesh.new()
		var r = randf_range(6.0, 9.0)
		cloud.mesh.radius = r
		cloud.mesh.height = r * 2
		
		# Distribuir nebulosas en 360 grados
		var dir = Vector3(
			randf_range(-1.0, 1.0),
			randf_range(-0.5, 0.5), # Concentradas en el plano de combate
			randf_range(-1.0, 1.0)
		).normalized()
		
		cloud.position = dir * randf_range(8.0, 14.0)
		
		var mat = StandardMaterial3D.new()
		mat.albedo_color = cols[i]
		mat.emission_enabled = true
		mat.emission = cols[i]
		mat.emission_energy_multiplier = 0.5
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		cloud.material_override = mat
		cloud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cloud.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		parent.add_child(cloud)

func _create_projectile(parent: Node3D, from_pos: Vector3, to_pos: Vector3, color: Color, texture_path: String, is_emp: bool):
	var core_mat = StandardMaterial3D.new()
	core_mat.albedo_color = color
	core_mat.emission_enabled = true
	core_mat.emission = color
	core_mat.emission_energy_multiplier = 5.0

	var aura_mat = StandardMaterial3D.new()
	aura_mat.albedo_color = Color(color.r, color.g, color.b, 0.35)
	aura_mat.emission_enabled = true
	aura_mat.emission = color
	aura_mat.emission_energy_multiplier = 2.5
	aura_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	var trail_mats = []
	for i in range(4):
		var a = 0.5 - i * 0.1
		if a < 0.05: a = 0.05
		var tc = Color(color.r, color.g, color.b, a)
		var tm = StandardMaterial3D.new()
		tm.albedo_color = tc
		tm.emission_enabled = true
		tm.emission = tc
		tm.emission_energy_multiplier = 2.0
		tm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		trail_mats.append(tm)

	var all_nodes = []
	for i in range(5):
		var m = MeshInstance3D.new()
		if i == 0:
			m.mesh = SphereMesh.new()
			m.mesh.radius = 0.14
			m.mesh.height = 0.28
			m.mesh.surface_set_material(0, core_mat)
		elif i == 1:
			m.mesh = SphereMesh.new()
			m.mesh.radius = 0.35
			m.mesh.height = 0.7
			m.mesh.surface_set_material(0, aura_mat)
		else:
			var ri = i - 2
			var r = 0.08 - ri * 0.015
			if r < 0.02: r = 0.02
			m.mesh = SphereMesh.new()
			m.mesh.radius = r
			m.mesh.height = r * 2
			m.mesh.surface_set_material(0, trail_mats[ri])
		m.position = from_pos
		parent.add_child(m)
		all_nodes.append(m)

	if ResourceLoader.exists(texture_path):
		var spr = Sprite3D.new()
		spr.texture = load(texture_path)
		spr.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		spr.scale = Vector3(0.45, 0.45, 0.45)
		spr.position = from_pos
		parent.add_child(spr)
		all_nodes.append(spr)

	var light = OmniLight3D.new()
	light.light_color = color
	light.light_energy = 0.8
	light.omni_range = 3.0
	light.position = from_pos
	parent.add_child(light)
	all_nodes.append(light)

	if is_emp:
		var fm = StandardMaterial3D.new()
		fm.albedo_color = Color.WHITE
		fm.emission_enabled = true
		fm.emission = Color.WHITE
		fm.emission_energy_multiplier = 6.0
		var flash = MeshInstance3D.new()
		flash.mesh = SphereMesh.new()
		flash.mesh.radius = 0.06
		flash.mesh.height = 0.12
		flash.mesh.surface_set_material(0, fm)
		flash.position = from_pos
		parent.add_child(flash)
		all_nodes.append(flash)
		var fl = flash.create_tween().set_loops()
		fl.tween_property(flash, "scale", Vector3(2.0, 2.0, 2.0), 0.3).set_trans(Tween.TRANS_SINE)
		fl.tween_property(flash, "scale", Vector3.ONE, 0.3).set_trans(Tween.TRANS_SINE)

	var travel = parent.create_tween().set_loops()
	travel.tween_method(func(t):
		var p = from_pos.lerp(to_pos, t)
		for n in all_nodes:
			if is_instance_valid(n):
				n.position = p
	, 0.0, 1.0, 1.8).set_trans(Tween.TRANS_LINEAR)
	travel.tween_method(func(_unused):
		var p = from_pos
		for n in all_nodes:
			if is_instance_valid(n):
				n.position = p
	, 0.0, 1.0, 0.0)

func _on_login_done(_data = null):
	# Desconectar por seguridad si estaban conectadas
	if NetworkManager:
		if NetworkManager.auth_success.is_connected(_on_login_done):
			NetworkManager.auth_success.disconnect(_on_login_done)
		if NetworkManager.has_signal("login_success") and NetworkManager.login_success.is_connected(_on_login_done):
			NetworkManager.login_success.disconnect(_on_login_done)

	var canvas = _loading_refs.get("viewport_canvas")
	var cont = _loading_refs.get("viewport_display")
	var vp = _loading_refs.get("sub_viewport")
	
	if cont and is_instance_valid(cont):
		var fade_tween = cont.create_tween()
		fade_tween.tween_property(cont, "modulate:a", 0.0, 0.4)
		await fade_tween.finished
		
	if canvas and is_instance_valid(canvas):
		canvas.queue_free()
	else:
		if cont and is_instance_valid(cont):
			cont.queue_free()
		if vp and is_instance_valid(vp):
			vp.queue_free()
			
	# Restaurar el Player, HUD, mapa y entidades del juego real
	_set_world_environment_visible(true)
	_loading_refs.clear()

func start_login_cinematic():
	# Ocultar el entorno del juego real (Player, HUD, mapa, enemigos)
	_set_world_environment_visible(false)
	
	# Configurar/reutilizar la cinemática 3D de combate
	_setup_cinematic_3d()
	
	# Asegurarnos de que el viewport 3D sea visible
	var cont = _loading_refs.get("viewport_display")
	if cont and is_instance_valid(cont):
		cont.visible = true
		cont.modulate.a = 1.0
	var canvas = _loading_refs.get("viewport_canvas")
	if canvas and is_instance_valid(canvas):
		canvas.visible = true

	# Mostrar el LoginUI con fade-in
	var login_ui = get_tree().root.find_child("LoginUI", true, false)
	if login_ui:
		# Limpiar texto de estado anterior (ej. "Bienvenido!")
		var status = login_ui.get_node_or_null("Panel/VBoxContainer/ErrorLabel")
		if status:
			status.text = " "
		login_ui.visible = true
		login_ui.modulate.a = 0.0
		var fade = create_tween()
		fade.tween_property(login_ui, "modulate:a", 1.0, 0.4)

	# Conectar señal para cuando el login sea exitoso
	if NetworkManager:
		if NetworkManager.is_logged_in:
			_on_login_done()
		else:
			if not NetworkManager.auth_success.is_connected(_on_login_done):
				NetworkManager.auth_success.connect(_on_login_done, CONNECT_ONE_SHOT)
			if NetworkManager.has_signal("login_success") and not NetworkManager.login_success.is_connected(_on_login_done):
				NetworkManager.login_success.connect(_on_login_done, CONNECT_ONE_SHOT)

func _set_world_environment_visible(value: bool):
	# 1. Jugador Local
	var player = get_tree().root.find_child("Player", true, false)
	if player:
		# Modificar su visibilidad base
		player.visible = value
		
		# Ocultar/mostrar su modelo 3D y UI flotante
		var wr3d = player.get("world_root_3d")
		if wr3d and is_instance_valid(wr3d):
			wr3d.visible = value
		var uiw = player.get("_ui_wrapper")
		if uiw and is_instance_valid(uiw):
			uiw.visible = value
		var spr = player.get("sprite")
		if spr and is_instance_valid(spr):
			spr.visible = value

	# 2. Mapas activos y sus CanvasLayers de renderizado 3D
	for map in get_tree().get_nodes_in_group("map"):
		if is_instance_valid(map):
			map.visible = value
			for child in map.find_children("*", "CanvasLayer", true, false):
				child.visible = value
	var world = get_tree().root.find_child("MainGame", true, false)
	if world and "current_map_node" in world:
		var map = world.current_map_node
		if is_instance_valid(map):
			map.visible = value
			for child in map.find_children("*", "CanvasLayer", true, false):
				child.visible = value

	# 3. MainHUD (HUD de juego real)
	var main_hud = get_tree().root.find_child("MainHUD", true, false)
	if main_hud and is_instance_valid(main_hud):
		main_hud.visible = value

	# 4. Jugadores remotos y enemigos
	for entity in get_tree().get_nodes_in_group("remote_players") + get_tree().get_nodes_in_group("enemies"):
		if is_instance_valid(entity):
			entity.visible = value
			var e_wr3d = entity.get("world_root_3d")
			if e_wr3d and is_instance_valid(e_wr3d):
				e_wr3d.visible = value
			var e_uiw = entity.get("_ui_wrapper")
			if e_uiw and is_instance_valid(e_uiw):
				e_uiw.visible = value

func _setup_cinematic_3d():
	if OS.get_name() == "Web":
		return
	# Si ya existe, no creamos de nuevo
	if _loading_refs.has("viewport_canvas") and is_instance_valid(_loading_refs["viewport_canvas"]):
		return
		
	var bg_canvas = CanvasLayer.new()
	bg_canvas.layer = 1
	get_tree().root.add_child(bg_canvas)
	_loading_refs["viewport_canvas"] = bg_canvas

	var vp_container = SubViewportContainer.new()
	vp_container.name = "LoadingViewportContainer"
	vp_container.stretch = true
	vp_container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg_canvas.add_child(vp_container)
	_loading_refs["viewport_display"] = vp_container

	var sub_vp = SubViewport.new()
	sub_vp.name = "LoadingSubViewport"
	sub_vp.transparent_bg = false
	sub_vp.positional_shadow_atlas_size = 0
	sub_vp.msaa_3d = Viewport.MSAA_DISABLED
	sub_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp_container.add_child(sub_vp)
	_loading_refs["sub_viewport"] = sub_vp

	var scene_3d = Node3D.new()
	scene_3d.name = "LoadingScene3D"
	sub_vp.add_child(scene_3d)
	_loading_refs["scene_3d"] = scene_3d

	var cam = Camera3D.new()
	cam.position = Vector3(0, 0.6, 6.5)
	scene_3d.add_child(cam)
	cam.look_at_from_position(cam.position, Vector3(0, -0.1, 0))

	var key = DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-35, 40, 0)
	key.light_energy = 2.5
	key.light_color = Color(0.9, 0.95, 1.0)
	scene_3d.add_child(key)

	var fill = DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(25, -160, 0)
	fill.light_energy = 0.8
	fill.light_color = Color(0.5, 0.6, 1.0)
	scene_3d.add_child(fill)

	# Generar el campo estelar y nebulosas en 360 grados
	_create_starfield_3d(scene_3d)
	var nebula_root = Node3D.new()
	nebula_root.name = "NebulaClouds"
	scene_3d.add_child(nebula_root)
	_create_nebula_clouds(nebula_root)
	_loading_refs["nebula_root"] = nebula_root

	# Instanciar las naves de combate (respetando rotaciones configuradas en AdminDash)
	var ship1 = _add_loading_ship(scene_3d, "res://assets/Personajes/3D/Nave11/Nave11.glb", Vector3(-2.8, -0.3, -0.5), 0.65, 11)
	var ship2 = _add_loading_ship(scene_3d, "res://assets/Personajes/3D/Nave12/Nave12.glb", Vector3(2.8, 0.3, 0.5), 0.65, 12)

	# Instanciar el controlador de combate espacial cinematográfico
	var combat_script = load("res://scripts/ui/LoadingCombatController.gd")
	var combat_controller = combat_script.new()
	scene_3d.add_child(combat_controller)
	combat_controller.ship1 = ship1
	combat_controller.ship2 = ship2
	combat_controller.camera = cam

	update_login_cinematic_quality()


func update_login_cinematic_quality() -> void:
	var sub_vp = _loading_refs.get("sub_viewport")
	var sm = get_node_or_null("/root/SettingsManager")
	var quality := 1
	var r_scale := 0.75
	var show_sky := true
	if sm:
		if sm.has_method("get_graphics_quality"):
			quality = sm.get_graphics_quality()
		if "render_scale_3d" in sm:
			r_scale = float(sm.render_scale_3d)
		if "show_sky_effects" in sm:
			show_sky = bool(sm.show_sky_effects)

	if is_instance_valid(sub_vp) and sub_vp is SubViewport:
		sub_vp.scaling_3d_scale = clampf(r_scale, 0.3, 1.0)
		sub_vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
		sub_vp.msaa_3d = Viewport.MSAA_DISABLED
		sub_vp.mesh_lod_threshold = 8.0 if quality == 0 else (2.0 if quality == 1 else 1.5)

	var nebula_root = _loading_refs.get("nebula_root")
	if is_instance_valid(nebula_root):
		nebula_root.visible = (quality > 0 and show_sky)

func cleanup_cinematic():
	for key in _loading_refs.keys():
		var node = _loading_refs[key]
		if node and is_instance_valid(node):
			node.queue_free()
	_loading_refs.clear()

func reset_for_new_session():
	for key in _loading_refs.keys():
		var node = _loading_refs[key]
		if node and is_instance_valid(node):
			node.queue_free()
	_loading_refs.clear()
	call_deferred("_run_shader_warmup")

func _run_web_background_warmup() -> void:
	print("[VFXManager Web] Iniciando precarga de inventario y warmup progresivo de shaders...")
	# 1. Precarga completa de iconos, slots e inventario
	InventoryCache.preload_all()
	await get_tree().process_frame
	
	# 2. Shaders críticos de combate: compilar 1 por frame en GPU fuera de pantalla
	var core_scenes = [
		"res://VFX/scenes/projectiles/VFX_Laser_projectile.tscn",
		"res://VFX/scenes/hits/VFX_Laser_Hit.tscn",
		"res://VFX/scenes/anticipation/VFX_Laser_Anticipation.tscn",
		"res://VFX/scenes/hits/VFX_Hit_cyber.tscn",
		"res://VFX/scenes/shields/VFX_Shield_hex.tscn",
		"res://VFX/scenes/shields/VFX_Shield_green.tscn",
		"res://VFX/scenes/shields/VFX_Shield_blue_basic.tscn",
		"res://VFX/scenes/projectiles/VFX_Fire_ball_type_B.tscn",
		"res://VFX/scenes/projectiles/VFX_Fire_ball_standar.tscn",
		"res://VFX/scenes/hits/VFX_Hit_fire_1.tscn",
		"res://VFX/scenes/hits/VFX_Hit_fire_2.tscn",
		"res://VFX/scenes/hits/VFX_Hit_blue_wild.tscn",
		"res://VFX/scenes/projectiles/VFX_Siphon_projectile.tscn",
		"res://VFX/scenes/hits/VFX_Siphon_Hit.tscn",
		"res://VFX/scenes/projectiles/VFX_Hadouken.tscn",
		"res://VFX/scenes/projectiles/VFX_Cube_projectile.tscn",
		"res://scenes/entities/Enemy.tscn"
	]
	
	var tn = Node3D.new()
	tn.name = "WebWarmupRoot"
	get_tree().root.add_child(tn)
	var tc = Camera3D.new()
	tc.position = Vector3(999.0, 999.0, 1004.0)
	tn.add_child(tc)
	tc.look_at_from_position(tc.position, Vector3(999.0, 999.0, 999.0))
	
	for path in core_scenes:
		if ResourceLoader.exists(path):
			var sc = load(path)
			if sc:
				_warmup_cache[path] = sc
				var inst = sc.instantiate()
				if inst is Node3D:
					tn.add_child(inst)
					inst.position = Vector3(999.0, 999.0, 999.0)
					_cache_materials_recursive(inst)
					await get_tree().process_frame
					inst.queue_free()
				elif inst is Node2D:
					get_tree().root.add_child(inst)
					inst.position = Vector2(-9999.0, -9999.0)
					await get_tree().process_frame
					inst.queue_free()
		await get_tree().process_frame
		
	if is_instance_valid(tn):
		tn.queue_free()
	print("[VFXManager Web] Warmup progresivo completado exitosamente.")

func _run_shader_warmup():
	var login_ui = get_tree().root.find_child("LoginUI", true, false)

	# v1.1 MODO WEB: Activar LoginUI inmediatamente y precargar inventario y shaders en segundo plano progresivo
	if OS.get_name() == "Web":
		print("[VFXManager] Modo Web: activando LoginUI inmediatamente con maxima fluidez.")
		_set_world_environment_visible(true)
		if login_ui and is_instance_valid(login_ui):
			login_ui.visible = true
			login_ui.modulate.a = 1.0
		if NetworkManager:
			if not NetworkManager.auth_success.is_connected(_on_login_done):
				NetworkManager.auth_success.connect(_on_login_done)
			if NetworkManager.has_signal("login_success") and not NetworkManager.login_success.is_connected(_on_login_done):
				NetworkManager.login_success.connect(_on_login_done)
		_run_web_background_warmup()
		return

	# Ocultar el entorno de juego real al inicio (Solo PC/Android)
	_set_world_environment_visible(false)

	if login_ui:
		login_ui.visible = false

	# Inicializar la cinemática 3D PRIMERO, para que el fondo esté listo
	_setup_cinematic_3d()
	var cont = _loading_refs.get("viewport_display")
	if cont and is_instance_valid(cont):
		cont.visible = true
	var canv = _loading_refs.get("viewport_canvas")
	if canv and is_instance_valid(canv):
		canv.visible = true

	# Esperar un frame para que el 3D se renderice
	await get_tree().process_frame

	# 1. Crear e instanciar la UI de carga minimalista encima de la cinemática
	var canvas = CanvasLayer.new()
	canvas.layer = 9999
	get_tree().root.add_child(canvas)
	_loading_refs["canvas"] = canvas

	# Fondo oscuro sutil para que contraste la UI, permitiendo ver el combate
	var bg = ColorRect.new()
	bg.color = Color(0.01, 0.01, 0.03, 0.1)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	canvas.add_child(bg)
	_loading_refs["bg"] = bg

	# MarginContainer para ubicar la barra de progreso y estado bien abajo de la pantalla
	var bottom_margin = MarginContainer.new()
	bottom_margin.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bottom_margin.add_theme_constant_override("margin_left", 120)
	bottom_margin.add_theme_constant_override("margin_right", 120)
	bottom_margin.add_theme_constant_override("margin_bottom", 45)
	canvas.add_child(bottom_margin)
	_loading_refs["center"] = bottom_margin

	var vbox = VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	bottom_margin.add_child(vbox)

	# Label de Estado encima de la barra
	var status = Label.new()
	status.text = "Inicializando sistemas..."
	status.horizontal_alignment = HorizontalAlignment.HORIZONTAL_ALIGNMENT_CENTER
	status.add_theme_color_override("font_color", Color(0.8, 0.95, 0.85, 0.85))
	status.add_theme_font_size_override("font_size", 14)
	vbox.add_child(status)

	var sp_space = Control.new()
	sp_space.custom_minimum_size = Vector2(0, 6)
	vbox.add_child(sp_space)

	# ProgressBar delgada y de color verde neón brillante
	var progress = ProgressBar.new()
	progress.custom_minimum_size = Vector2(0, 10)
	progress.max_value = 100.0
	progress.value = 0.0
	progress.show_percentage = false
	
	var pb_bg = StyleBoxFlat.new()
	pb_bg.bg_color = Color(0.04, 0.05, 0.09, 0.85)
	pb_bg.border_width_left = 1
	pb_bg.border_width_top = 1
	pb_bg.border_width_right = 1
	pb_bg.border_width_bottom = 1
	pb_bg.border_color = Color(0.2, 0.95, 0.4, 0.2)
	pb_bg.corner_radius_top_left = 5
	pb_bg.corner_radius_top_right = 5
	pb_bg.corner_radius_bottom_left = 5
	pb_bg.corner_radius_bottom_right = 5
	
	var pb_fg = StyleBoxFlat.new()
	pb_fg.bg_color = Color(0.2, 0.95, 0.4, 0.9)
	pb_fg.corner_radius_top_left = 5
	pb_fg.corner_radius_top_right = 5
	pb_fg.corner_radius_bottom_left = 5
	pb_fg.corner_radius_bottom_right = 5
	pb_fg.shadow_color = Color(0.2, 0.95, 0.4, 0.45)
	pb_fg.shadow_size = 4
	
	progress.add_theme_stylebox_override("background", pb_bg)
	progress.add_theme_stylebox_override("fill", pb_fg)
	vbox.add_child(progress)

	await get_tree().process_frame

	# 3. Precargar caché centralizado de inventario, equipamiento, habilidades y municiones (v1.0)
	InventoryCache.preload_all()

	var sm_warm = get_node_or_null("/root/SettingsManager")
	var warm_quality: int = 1
	if sm_warm and sm_warm.has_method("get_graphics_quality"):
		warm_quality = int(sm_warm.get_graphics_quality())

	# En calidad Baja o Media no precargamos los 12 MapEditor3D_*.tscn completos al abrir el juego
	# (ahorra cientos de MB de RAM/VRAM y evita que PCs sin placa de video se congelen antes del Login).
	var queue = []
	var scenes: Array = []
	if warm_quality == 0:
		# Carga mínima previa al Login: solo lo indispensable; el mapa y combat VFX cargan al entrar a la zona.
		for p in [
			"res://assets/Personajes/3D/Nave11/Nave11.glb",
			"res://assets/Personajes/3D/Nave12/Nave12.glb",
			"res://assets/Personajes/3D/Nave13/Nave13.glb"
		]:
			if not queue.has(p): queue.append(p)
	else:
		for p in static_textures_to_cache:
			if not queue.has(p): queue.append(p)
		for p in static_models_to_cache:
			if not queue.has(p): queue.append(p)

		var map_assets = ["res://scenes/ui/PlayerMapUI.tscn"]
		if warm_quality == 2:
			var tools_dir = DirAccess.open("res://Mapas/editor_3d")
			if tools_dir:
				for f in tools_dir.get_files():
					if f.begins_with("MapEditor3D_") and f.ends_with(".tscn"):
						map_assets.append("res://Mapas/editor_3d/" + f)
		for p in map_assets:
			if not queue.has(p): queue.append(p)

		# Compilar shaders gráficos instanciando efectos fuera de cámara
		scenes = discover_combat_scenes()
		for p in static_models_to_cache:
			if not scenes.has(p):
				scenes.append(p)
		for p in scenes:
			if not queue.has(p): queue.append(p)

	# Iniciar solicitudes de carga multihilo en segundo plano
	var pending = []
	for path in queue:
		if ResourceLoader.exists(path) and not _warmup_cache.has(path):
			ResourceLoader.load_threaded_request(path)
			pending.append(path)

	# Bucle de espera asíncrono para mantener la cinemática de fondo a 60 FPS estables
	var total_pending = pending.size()
	while pending.size() > 0:
		var i_idx = pending.size() - 1
		while i_idx >= 0:
			if i_idx < pending.size():
				var path = pending[i_idx]
				var progress_arr = []
				var load_status = ResourceLoader.load_threaded_get_status(path, progress_arr)
				
				if load_status == ResourceLoader.THREAD_LOAD_LOADED:
					var res = ResourceLoader.load_threaded_get(path)
					_warmup_cache[path] = res
					pending.remove_at(i_idx)
				elif load_status == ResourceLoader.THREAD_LOAD_FAILED or load_status == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
					pending.remove_at(i_idx)
			i_idx -= 1
			
		var pct = 0.0
		if total_pending > 0:
			pct = (float(total_pending - pending.size()) / total_pending) * 85.0
		progress.value = pct
		status.text = "Cargando recursos del mundo: %d%%" % [int(pct)]
		
		# Esperar al siguiente frame (mantiene cinemática de fondo fluida)
		await get_tree().process_frame

	# 4. Fase de precalentamiento de shaders en GPU (85% a 95%)
	status.text = "Compilando shaders gráficos (GPU)..."
	progress.value = 85.0
	await get_tree().process_frame

	var tn = Node3D.new()
	get_tree().root.add_child(tn)
	var tc = Camera3D.new()
	tc.position = Vector3(999.0, 999.0, 1004.0)
	tn.add_child(tc)
	tc.look_at_from_position(tc.position, Vector3(999.0, 999.0, 999.0))

	var ts = scenes.size()
	var instantiated_nodes = []
	for i in range(ts):
		var sp = scenes[i]
		var s = _warmup_cache.get(sp)
		if s:
			var inst = s.instantiate()
			if inst is Node3D:
				tn.add_child(inst)
				inst.position = Vector3(999.0, 999.0, 999.0)
			elif inst is Node2D:
				get_tree().root.add_child(inst)
				inst.position = Vector2(-9999.0, -9999.0)
			else:
				get_tree().root.add_child(inst)
			
			# Extraer y retener materiales en _warmed_materials para siempre
			_cache_materials_recursive(inst)
			instantiated_nodes.append(inst)
		
		progress.value = 85.0 + (float(i) / ts) * 10.0
		# Amortiguar el lag de GPU instanciando un efecto por frame
		await get_tree().process_frame

	# v500.5: Instanciar la explosión 3D procedimental (SpaceExplosion.gd) y el Beacon3D para compilar sus shaders y partículas
	var space_expl_script = load("res://VFX/scripts/procedural/SpaceExplosion.gd")
	if space_expl_script:
		var expl_inst = space_expl_script.new()
		if expl_inst is Node3D:
			tn.add_child(expl_inst)
			expl_inst.position = Vector3(999.0, 999.0, 999.0)
			_cache_materials_recursive(expl_inst)
			instantiated_nodes.append(expl_inst)

	var beacon_3d_script = load("res://VFX/scripts/procedural/Beacon3D.gd")
	if beacon_3d_script:
		var beacon_inst = beacon_3d_script.new()
		if beacon_inst is Node3D:
			tn.add_child(beacon_inst)
			beacon_inst.position = Vector3(999.0, 999.0, 999.0)
			_cache_materials_recursive(beacon_inst)
			instantiated_nodes.append(beacon_inst)

	# Precalentar shaders y partículas de Habilidades (Reflect, Auras, Shaders de Habilidades)
	var skills_warmup = _create_skills_and_auras_warmup_node()
	if skills_warmup:
		tn.add_child(skills_warmup)
		skills_warmup.position = Vector3(999.0, 999.0, 999.0)
		_cache_materials_recursive(skills_warmup)
		instantiated_nodes.append(skills_warmup)

	# Precalentar shaders y partículas del meteorito y zona de fuego para evitar caídas de FPS
	var meteor_warmup = _create_meteor_warmup_node()
	if meteor_warmup:
		tn.add_child(meteor_warmup)
		meteor_warmup.position = Vector3(999.0, 999.0, 999.0)
		_cache_materials_recursive(meteor_warmup)
		instantiated_nodes.append(meteor_warmup)

	# Precalentar shaders, mallas y partículas del Mega Láser
	var laser_warmup = _create_mega_laser_warmup_node()
	if laser_warmup:
		tn.add_child(laser_warmup)
		laser_warmup.position = Vector3(999.0, 999.0, 999.0)
		_cache_materials_recursive(laser_warmup)
		instantiated_nodes.append(laser_warmup)

	# Precalentar mallas 3D, shaders y partículas de Blink (Chispas de salida y aterrizaje suave)
	var blink_warmup = _create_blink_warmup_node()
	if blink_warmup:
		tn.add_child(blink_warmup)
		blink_warmup.position = Vector3(999.0, 999.0, 999.0)
		_cache_materials_recursive(blink_warmup)
		instantiated_nodes.append(blink_warmup)

	await get_tree().process_frame

	status.text = "Compilando graficos (GPU)..."
	progress.value = 95.0
	await get_tree().physics_frame
	await get_tree().process_frame
	
	# Liberar todos los efectos instanciados
	for inst in instantiated_nodes:
		if is_instance_valid(inst):
			if inst is CanvasItem or inst is Node3D:
				inst.visible = false
			inst.queue_free()

	if is_instance_valid(tn):
		tn.visible = false
		tn.queue_free()

	status.text = "¡Listo!"
	progress.value = 100.0

	# Desvanecer la UI de carga de forma suave
	var extw = create_tween().set_parallel(true)
	if _loading_refs.has("bg"):
		extw.tween_property(_loading_refs["bg"], "modulate:a", 0.0, 0.6).set_trans(Tween.TRANS_QUAD)
	if _loading_refs.has("center"):
		extw.tween_property(_loading_refs["center"], "modulate:a", 0.0, 0.5)
	await extw.finished

	if _loading_refs.has("canvas"):
		_loading_refs["canvas"].queue_free()
		_loading_refs.erase("canvas")
		_loading_refs.erase("bg")
		_loading_refs.erase("center")

	if login_ui and is_instance_valid(login_ui):
		login_ui.visible = true
		login_ui.modulate.a = 0.0
		var fade = create_tween()
		fade.tween_property(login_ui, "modulate:a", 1.0, 0.5)

	if NetworkManager:
		if NetworkManager.is_logged_in:
			print("[VFXManager] Usuario ya autenticado al finalizar warmup. Restaurando entorno de juego.")
			_on_login_done()
		else:
			if not NetworkManager.auth_success.is_connected(_on_login_done):
				NetworkManager.auth_success.connect(_on_login_done, CONNECT_ONE_SHOT)
			if NetworkManager.has_signal("login_success") and not NetworkManager.login_success.is_connected(_on_login_done):
				NetworkManager.login_success.connect(_on_login_done, CONNECT_ONE_SHOT)

	print("[VFX-WarmUp] Cinematic PvP activa. LoginUI visible sobre naves.")
	emit_signal("warmup_complete")


func spawn_explosion(pos: Vector2, p_scale: float = 1.0): # Renombrado scale a p_scale
	# Efecto visual de explosión 3D de alta calidad
	var current_map = get_tree().get_first_node_in_group("map")
	if is_instance_valid(current_map) and is_instance_valid(current_map.get("sub_viewport")):
		var s_factor = current_map.scale_factor if "scale_factor" in current_map else 0.02
		var correction_z = current_map.correction_z if "correction_z" in current_map else 1.41421356
		var space_expl_script = load("res://VFX/scripts/procedural/SpaceExplosion.gd")
		if space_expl_script:
			var expl = space_expl_script.new()
			expl.scale = Vector3(p_scale, p_scale, p_scale)
			var h = 0.1
			if current_map.has_method("get_terrain_height_at_pos"):
				h = current_map.get_terrain_height_at_pos(pos) + 0.1
			expl.position = Vector3(pos.x * s_factor, h, pos.y * s_factor * correction_z)
			current_map.sub_viewport.add_child(expl)

# v3.1: Generador de efectos rápidos (Teletransporte, impactos, etc)
func create_simple_vfx(pos: Vector2, type: String = "warp_exit", radius: float = 50.0):
	match type:
		"warp_exit", "warp_entry":
			_create_nova_effect(pos.x, pos.y, radius)
		_:
			_create_nova_effect(pos.x, pos.y, radius)

func handle_boss_effect(data: Dictionary):
	var type = data.get("type", "")
	var p_x = data.get("x", 0.0)
	var p_y = data.get("y", 0.0)
	
	match type:
		"vacuum":
			_create_nova_effect(p_x, p_y, data.get("radius", 1200))
		"rift":
			_create_void_rift_effect(p_x, p_y, data.get("duration", 4000) / 1000.0)
		"leech":
			var from_pos = Vector2(p_x, p_y)
			var to_id = str(data.get("to", ""))
			var to_node = null
			
			var entities = get_tree().get_nodes_in_group("entities")
			for entity in entities:
				if is_instance_valid(entity) and entity.get("entity_id") == to_id:
					to_node = entity
					break
			if not to_node:
				var pl = get_tree().get_first_node_in_group("player")
				if is_instance_valid(pl) and pl.get("entity_id") == to_id:
					to_node = pl
			
			var to_pos = to_node.global_position if is_instance_valid(to_node) else from_pos
			_create_leech_ray_vfx(from_pos, to_pos, to_node)

func _create_leech_ray_vfx(from_pos: Vector2, to_pos: Vector2, target_node: Node2D):
	# Rayo curativo verde de pilares (39ff14 -> Verde Eléctrico)
	var rayo = Line2D.new()
	rayo.width = 4.0
	rayo.default_color = Color("#39ff14")
	rayo.points = PackedVector2Array([from_pos, to_pos])
	
	var world = get_tree().get_first_node_in_group("world")
	if world: world.add_child(rayo)
	else: get_tree().root.add_child(rayo)
	
	var duration = 0.8
	var tween = rayo.create_tween().set_parallel(true)
	
	# Desvanecer ancho y color
	tween.tween_property(rayo, "width", 0.0, duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(rayo, "modulate:a", 0.0, duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	
	if is_instance_valid(target_node):
		var target_ref: WeakRef = weakref(target_node)
		var steps = 15
		for i in range(steps):
			var t = (i / float(steps)) * duration
			tween.tween_callback(func():
				var tn = target_ref.get_ref()
				if is_instance_valid(rayo) and is_instance_valid(tn):
					rayo.points = PackedVector2Array([from_pos, tn.global_position])
			).set_delay(t)
			
	tween.chain().tween_callback(rayo.queue_free)

func _create_nova_effect(p_x: float, p_y: float, radius: float):
	# Anillo de energía expansiva (bc13fe -> Violeta Neón)
	var ring = Line2D.new()
	ring.width = 6.0
	ring.default_color = Color("#bc13fe")
	ring.closed = true
	
	var pts = PackedVector2Array()
	var segments = 32
	for i in range(segments + 1):
		var phi = (i * 2.0 * PI) / segments
		pts.append(Vector2(cos(phi), sin(phi)) * 10.0)
	ring.points = pts
	
	ring.global_position = Vector2(p_x, p_y)
	
	# v240.71: Buscar el nodo World para que el efecto no se desplace con la camara
	var world = get_tree().get_first_node_in_group("world")
	if world: world.add_child(ring)
	else: get_tree().root.add_child(ring)
	
	var tween = create_tween().set_parallel(true)
	var duration = 1.5
	var final_scale = radius / 10.0
	
	tween.tween_property(ring, "scale", Vector2(final_scale, final_scale), duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tween.tween_property(ring, "modulate:a", 0.0, duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(ring.queue_free)
	
	_apply_nova_push(Vector2(p_x, p_y), radius)

func _create_void_rift_effect(p_x: float, p_y: float, duration: float):
	var rift = Polygon2D.new()
	var pts = PackedVector2Array()
	var segments = 16
	for i in range(segments):
		var phi = (i * 2.0 * PI) / segments
		pts.append(Vector2(cos(phi), sin(phi)) * 80.0)
	rift.polygon = pts
	rift.color = Color("#bc13fe")
	rift.modulate.a = 0.2
	
	rift.global_position = Vector2(p_x, p_y)
	var world = get_tree().get_first_node_in_group("world")
	if world: world.add_child(rift)
	else: get_tree().root.add_child(rift)
	
	var tween = create_tween().set_loops()
	tween.bind_node(rift)
	tween.tween_property(rift, "scale", Vector2(1.2, 1.2), 0.5).set_trans(Tween.TRANS_SINE)
	tween.tween_property(rift, "scale", Vector2(1.0, 1.0), 0.5).set_trans(Tween.TRANS_SINE)
	
	await get_tree().create_timer(duration).timeout
	if is_instance_valid(rift):
		rift.queue_free()

func _apply_nova_push(pos: Vector2, radius: float):
	var p = get_tree().get_first_node_in_group("player")
	if is_instance_valid(p):
		var dist = p.global_position.distance_to(pos)
		if dist < radius:
			var direction = (p.global_position - pos).normalized()
			if "velocity" in p:
				p.velocity += direction * 800.0


# ==========================================
# SISTEMA DE CACHÉ DE RECURSOS Y OBJECT POOLING DINÁMICO (v313.6+)
# ==========================================

## Detecta si un recurso pertenece a la zona/mapa actual (transitorio) o es global de combate (permanente)
func is_zone_asset(path: String) -> bool:
	if path.begins_with("res://Mapas/assets/"): return true
	if path.contains("/Decorativos/"): return true
	if path.contains("/Estructuras/"): return true
	if path.contains("/Terreno/"): return true
	if path.contains("/Bosses/"): return true
	if path.begins_with("res://Mapas/escenas/"): return true
	return false

## Recuperar recursos con separación limpia: los de mapa en _zone_cache y los de combate en _warmup_cache
func get_cached_resource(path: String) -> Resource:
	if path.is_empty():
		return null
		
	if is_zone_asset(path):
		if _zone_cache.has(path):
			return _zone_cache[path]
		if ResourceLoader.exists(path):
			var res_zone = load(path)
			_zone_cache[path] = res_zone
			return res_zone
		return null
	else:
		if _warmup_cache.has(path):
			return _warmup_cache[path]
		if ResourceLoader.exists(path):
			var res_global = load(path)
			_warmup_cache[path] = res_global
			return res_global
		return null

## Libera todos los recursos cacheados exclusivos del mapa/zona anterior
func purge_zone_cache() -> void:
	var count = _zone_cache.size()
	if count > 0:
		print("[VFXManager] Purgando recursos de zona anterior de la memoria RAM (Total liberados: %d)" % count)
		_zone_cache.clear()

## Descubre automáticamente todas las escenas de VFX, proyectiles, municiones y habilidades en el proyecto
func _scan_scenes_recursive(fpath: String, found: Array[String], skip_folders: Array[String] = []) -> void:
	if not DirAccess.dir_exists_absolute(fpath):
		return
	var dir = DirAccess.open(fpath)
	if not dir:
		return
	dir.list_dir_begin()
	var fname = dir.get_next()
	while fname != "":
		if fname.begins_with("."):
			fname = dir.get_next()
			continue
		if dir.current_is_dir():
			if not skip_folders.has(fname):
				_scan_scenes_recursive(fpath + "/" + fname, found, skip_folders)
		else:
			var clean = fname.replace(".remap", "")
			if clean.ends_with(".tscn"):
				var full = fpath + "/" + clean
				if not found.has(full):
					found.append(full)
		fname = dir.get_next()

func discover_combat_scenes() -> Array[String]:
	var found: Array[String] = []
	var scan_folders = [
		"res://VFX/scenes",
		"res://scenes/entities/projectiles",
		"res://scenes/projectiles"
	]
	
	for fpath in scan_folders:
		_scan_scenes_recursive(fpath, found, ["environment"])
					
	# Entidades y props de combate base indispensables
	var core_scenes = [
		"res://scenes/entities/Enemy.tscn",
		"res://scenes/entities/Ship.tscn",
		"res://scenes/ui/PartyMemberRow.tscn",
		"res://assets/Contenedores/Baules/3D/Baul1/Baul1.glb",
		"res://assets/Contenedores/Cofres/3D/Cofre1/Cofre1.glb",
		"res://assets/Altares/3D/Altar1/Altar1.glb",
		"res://assets/Pilares/3D/Pilar1/Pilar1.glb",
		"res://assets/Arenas PVP/3D/Torres/Torre1/Torre1.glb"
	]
	for cs in core_scenes:
		if ResourceLoader.exists(cs) and not found.has(cs):
			found.append(cs)
			
	return found

## Sincroniza y precarga dinámicamente cualquier VFX, munición, proyectil o habilidad nueva declarada en el servidor
func sync_mechanics_from_config(cfg: Dictionary) -> void:
	if not cfg or typeof(cfg) != TYPE_DICTIONARY: return
	
	# 1. Escanear mechanicsLib
	if cfg.has("mechanicsLib") and typeof(cfg.mechanicsLib) == TYPE_DICTIONARY:
		for m_id in cfg.mechanicsLib:
			var m_data = cfg.mechanicsLib[m_id]
			if typeof(m_data) == TYPE_DICTIONARY:
				for key in ["vfxPath", "bulletScene", "visualScene", "projectileScene", "scene"]:
					if m_data.has(key):
						_register_dynamic_combat_resource(str(m_data[key]))
						
	# 2. Escanear skillsData
	if cfg.has("skillsData") and typeof(cfg.skillsData) == TYPE_DICTIONARY:
		for s_id in cfg.skillsData:
			var s_data = cfg.skillsData[s_id]
			if typeof(s_data) == TYPE_DICTIONARY:
				for key in ["vfxPath", "bulletScene", "projectileScene", "icon", "scene"]:
					if s_data.has(key):
						_register_dynamic_combat_resource(str(s_data[key]))
						
	# 3. Escanear mecánicas de tipos de enemigos
	if cfg.has("enemyTypes") and typeof(cfg.enemyTypes) == TYPE_DICTIONARY:
		for e_id in cfg.enemyTypes:
			var e_data = cfg.enemyTypes[e_id]
			if typeof(e_data) == TYPE_DICTIONARY and e_data.has("mechanics") and typeof(e_data.mechanics) == TYPE_ARRAY:
				for mech in e_data.mechanics:
					if typeof(mech) == TYPE_DICTIONARY:
						for key in ["vfxPath", "bulletScene", "customVisual", "scene"]:
							if mech.has(key):
								_register_dynamic_combat_resource(str(mech[key]))

func _register_dynamic_combat_resource(path: String) -> void:
	if path.is_empty(): return
	if not ResourceLoader.exists(path): return
	if not _warmup_cache.has(path):
		var res = load(path)
		if res:
			_warmup_cache[path] = res
			if not _vfx_pools.has(path):
				_vfx_pools[path] = []
			print("[VFXManager] Habilidad/Mecánica dinámica registrada y cacheada en RAM: ", path)

# Obtener una instancia del pool para evitar instantiate() en combate
func get_vfx_from_pool(scene_source) -> Node:
	var path = ""
	var scene = null
	
	if typeof(scene_source) == TYPE_STRING:
		path = scene_source
	elif scene_source is PackedScene:
		path = scene_source.resource_path
		scene = scene_source
		
	if path == "" and scene_source is PackedScene:
		path = str(scene_source.get_instance_id())
		
	if path == "":
		return null
		
	if not _vfx_pools.has(path):
		_vfx_pools[path] = []
		
	var pool = _vfx_pools[path]
	while pool.size() > 0:
		var inst = pool.pop_back()
		if is_instance_valid(inst) and not inst.is_queued_for_deletion():
			_reset_vfx_node(inst)
			_apply_vfx_quality(inst)
			return inst
			
	# Si no hay en el pool, instanciar
	if not scene:
		scene = get_cached_resource(path)
	
	if scene:
		var inst = scene.instantiate()
		inst.set_meta("pool_scene_path", path)
		_apply_vfx_quality(inst)
		return inst
		
	return null

# Devolver una instancia al pool en lugar de queue_free()
func recycle_vfx_to_pool(vfx_node: Node):
	if not is_instance_valid(vfx_node):
		return
		
	var path = vfx_node.get_meta("pool_scene_path", "")
	if path == "":
		# Fallback si no proviene del pooler
		if vfx_node is CanvasItem or vfx_node is Node3D:
			vfx_node.visible = false
		vfx_node.queue_free()
		return
		
	# Remover del padre para dejarlo inactivo y libre asegurando invisibilidad
	if vfx_node is CanvasItem or vfx_node is Node3D:
		vfx_node.visible = false
	if vfx_node.get_parent():
		vfx_node.get_parent().remove_child(vfx_node)

	# Restaurar escala, posición, rotación y nombre original de prefab para evitar degradación acumulativa
	if vfx_node is Node3D:
		vfx_node.scale = Vector3.ONE
		vfx_node.position = Vector3.ZERO
		vfx_node.rotation = Vector3.ZERO
	if path != "":
		vfx_node.name = path.get_file().get_basename()
		
	if not _vfx_pools.has(path):
		_vfx_pools[path] = []
		
	# Evitar duplicar referencias del mismo objeto en el pool (v313.9)
	if not _vfx_pools[path].has(vfx_node):
		_vfx_pools[path].append(vfx_node)

# Resetear el estado del nodo del pooler recursivamente (partículas y animaciones)
func _reset_vfx_node(node: Node):
	if node is CanvasItem:
		node.visible = true
	elif node is Node3D:
		node.visible = true
		
	if node is GPUParticles3D or node is CPUParticles3D or node is GPUParticles2D or node is CPUParticles2D:
		node.emitting = false
		node.restart()
		node.emitting = true
	elif node is AnimationPlayer:
		node.stop()
		# Si tiene animación RESET, ejecutarla para restaurar todos los tracks y parámetros a valores default
		if node.has_animation("RESET"):
			node.play("RESET")
			node.advance(0.0)
			node.stop()
		elif node.has_animation("start_animation"):
			node.play("start_animation")
			node.advance(0.0)
			node.stop()
		
		# Solo reproducir autoplay si está configurado explícitamente y existe
		if node.autoplay != "" and node.has_animation(node.autoplay):
			node.play(node.autoplay)
	elif node is MeshInstance3D:
		# Salvaguarda: limpiar materiales default residuales asignados erróneamente a la superficie de la malla
		if node.mesh:
			for i in range(node.mesh.get_surface_count()):
				var smat = node.mesh.surface_get_material(i)
				if smat and smat is StandardMaterial3D and smat.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED and smat.albedo_color == Color.WHITE and smat.albedo_texture == null and not smat.emission_enabled:
					node.mesh.surface_set_material(i, null)

	for child in node.get_children():
		_reset_vfx_node(child)


# Ajustar luces dinámicas y densidad de partículas de VFX según calidad gráfica
func _apply_vfx_quality(node: Node) -> void:
	var quality := 1
	var sm = get_node_or_null("/root/SettingsManager")
	if sm and sm.has_method("get_graphics_quality"):
		quality = sm.get_graphics_quality()
	var low_q := (quality == 0)
	_apply_vfx_quality_recursive(node, low_q)


func _apply_vfx_quality_recursive(node: Node, low_q: bool) -> void:
	if node is Light3D and "light_cull_mask" in node:
		node.light_cull_mask = 0 if low_q else 0xFFFFFFFF
	elif (node is GPUParticles3D or node is CPUParticles3D) and "amount_ratio" in node:
		node.amount_ratio = 0.5 if low_q else 1.0
	for child in node.get_children():
		_apply_vfx_quality_recursive(child, low_q)

# Extraer y retener fuerte referencia de materiales para evitar que la GPU descarte shaders compilados (v313.8)
func _cache_materials_recursive(node: Node):
	if not is_instance_valid(node):
		return
		
	if node is GeometryInstance3D:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		node.extra_cull_margin = 10000.0
		node.ignore_occlusion_culling = true

	if node is MeshInstance3D:
		if node.material_override:
			_warmed_materials.append(node.material_override)
		for idx in range(node.get_surface_override_material_count()):
			var mat = node.get_surface_override_material(idx)
			if mat:
				_warmed_materials.append(mat)
		if node.mesh:
			for idx in range(node.mesh.get_surface_count()):
				var mat = node.mesh.surface_get_material(idx)
				if mat:
					_warmed_materials.append(mat)
	elif node is GPUParticles3D or node is CPUParticles3D:
		if node.material_override:
			_warmed_materials.append(node.material_override)
		if "draw_pass_1" in node and node.draw_pass_1 and "material" in node.draw_pass_1 and node.draw_pass_1.material:
			_warmed_materials.append(node.draw_pass_1.material)
		if "process_material" in node and node.process_material and node.process_material is Material:
			_warmed_materials.append(node.process_material)
	elif node is Sprite3D or node is Sprite2D:
		if "material" in node and node.material:
			_warmed_materials.append(node.material)
			
	for child in node.get_children():
		_cache_materials_recursive(child)

# v925.0: Precalentar el pool COMPLETO de efectos 3D directamente dentro del SubViewport activo del mapa.
# Incluye las 38 escenas de VFX, auras, escudos, habilidades curativas y proyectiles para móviles y PC.
func prewarm_vfx_pool_for_subviewport(sub_vp: SubViewport):
	if not is_instance_valid(sub_vp):
		return
		
	var prewarm_scenes = [
		"res://VFX/scenes/anticipation/VFX_Anticipation_fire_1.tscn",
		"res://VFX/scenes/anticipation/VFX_Anticipation_fire_3.tscn",
		"res://VFX/scenes/anticipation/VFX_Anticipation_hadouken.tscn",
		"res://VFX/scenes/anticipation/VFX_Anticipation_wave_1.tscn",
		"res://VFX/scenes/anticipation/VFX_Anticipation_wave_digital.tscn",
		"res://VFX/scenes/projectiles/VFX_Cube_projectile.tscn",
		"res://VFX/scenes/projectiles/VFX_Darkness_projectile.tscn",
		"res://VFX/scenes/projectiles/VFX_Electric_strike.tscn",
		"res://VFX/scenes/projectiles/VFX_Fire_ball_standar.tscn",
		"res://VFX/scenes/projectiles/VFX_Fire_ball_type_B.tscn",
		"res://VFX/scenes/projectiles/VFX_Fire_strike.tscn",
		"res://VFX/scenes/projectiles/VFX_Hadouken.tscn",
		"res://VFX/scenes/hits/VFX_Hit_Hex_Sphere.tscn",
		"res://VFX/scenes/hits/VFX_Hit_blue_wild.tscn",
		"res://VFX/scenes/hits/VFX_Hit_cyber.tscn",
		"res://VFX/scenes/hits/VFX_Hit_dark.tscn",
		"res://VFX/scenes/hits/VFX_Hit_electric.tscn",
		"res://VFX/scenes/hits/VFX_Hit_fire_1.tscn",
		"res://VFX/scenes/hits/VFX_Hit_fire_2.tscn",
		"res://VFX/scenes/hits/VFX_Hit_fire_3.tscn",
		"res://VFX/scenes/hits/VFX_Hit_hadouken.tscn",
		"res://VFX/scenes/hits/VFX_Hit_sphere_bbasic.tscn",
		"res://VFX/scenes/hits/VFX_Hit_sphere_demon.tscn",
		"res://VFX/scenes/hits/VFX_Hit_sphere_green.tscn",
		"res://VFX/scenes/anticipation/VFX_Laser_Anticipation.tscn",
		"res://VFX/scenes/hits/VFX_Laser_Hit.tscn",
		"res://VFX/scenes/projectiles/VFX_Laser_projectile.tscn",
		"res://VFX/scenes/shields/VFX_Shield_blue_basic.tscn",
		"res://VFX/scenes/shields/VFX_Shield_blue_w_pyramid.tscn",
		"res://VFX/scenes/shields/VFX_Shield_blue_wild.tscn",
		"res://VFX/scenes/shields/VFX_Shield_demon.tscn",
		"res://VFX/scenes/shields/VFX_Shield_green.tscn",
		"res://VFX/scenes/shields/VFX_Shield_green_plane.tscn",
		"res://VFX/scenes/shields/VFX_Shield_hex.tscn",
		"res://VFX/scenes/shields/VFX_Shield_yellow.tscn",
		"res://VFX/scenes/hits/VFX_Siphon_Hit.tscn",
		"res://VFX/scenes/projectiles/VFX_Siphon_projectile.tscn",
		"res://VFX/scenes/projectiles/vfx_std_fire_ball.tscn"
	]
	
	# Contenedor temporal de precalentamiento DENTRO del cono de visión de la cámara activa.
	# v1005.0: Se ancla directamente a Camera3D frente a la lente (Z = -2.0) con escala diminuta
	# para garantizar que el Frustum Culling de Vulkan/Godot 4 NO descarte los draw calls.
	# El telón negro de Warp cubre 100% la pantalla mientras la GPU compila los pipelines.
	var active_cam: Camera3D = sub_vp.get_camera_3d()
	if not is_instance_valid(active_cam):
		active_cam = sub_vp.get_node_or_null("Camera3D")
		if not is_instance_valid(active_cam):
			for ch in sub_vp.get_children():
				if ch is Camera3D:
					active_cam = ch
					break

	var warmup_container = Node3D.new()
	warmup_container.name = "WarmupInCameraContainer"
	
	if is_instance_valid(active_cam):
		active_cam.add_child(warmup_container)
		warmup_container.position = Vector3(0.0, 0.0, -2.0)
		warmup_container.scale = Vector3(0.005, 0.005, 0.005)
	else:
		sub_vp.add_child(warmup_container)
		warmup_container.position = Vector3.ZERO
		warmup_container.scale = Vector3(0.005, 0.005, 0.005)

	for path in prewarm_scenes:
		if not _vfx_pools.has(path):
			_vfx_pools[path] = []
		
		# Determinar profundidad de pool requerida según frecuencia de uso en combate
		var target_pool_size = 6
		var p_lower = path.to_lower()
		if "laser" in p_lower or "hit" in p_lower or "fire" in p_lower or "projectile" in p_lower or "strike" in p_lower or "hadouken" in p_lower or "ball" in p_lower or "siphon" in p_lower:
			target_pool_size = 18 # Alta frecuencia: misiles, lásers y explosiones múltiples (hasta 15+ simultáneos)
		elif "shield" in p_lower:
			target_pool_size = 8 # Escudos 3D por entidad/enemigo
		elif "anticipation" in p_lower:
			target_pool_size = 8

		var needed = target_pool_size - _vfx_pools[path].size()
		var scene = get_cached_resource(path)
		if not scene and ResourceLoader.exists(path):
			scene = load(path)
			_warmup_cache[path] = scene
			
		if scene:
			for k in range(maxi(needed, 0)):
				var inst = scene.instantiate()
				inst.set_meta("pool_scene_path", path)
				_vfx_pools[path].append(inst)
			
			# Añadir 1 instancia de muestra en warmup_container durante la pantalla de carga
			# para forzar al rasterizador GPU a compilar todos los shaders y passes sin tirones en combate
			var sample_inst = scene.instantiate()
			if sample_inst is Node3D:
				warmup_container.add_child(sample_inst)
				_reset_vfx_node(sample_inst)
				_apply_vfx_quality(sample_inst)
				_cache_materials_recursive(sample_inst)
			elif sample_inst is CanvasItem:
				sample_inst.visible = false
				warmup_container.add_child(sample_inst)
				_cache_materials_recursive(sample_inst)

	# Precalentar cachés estáticas de jefes y mecánicas complejas (Zero Shader Hitch)
	var fb_script = load("res://VFX/scripts/visuals/FireballSunVisual.gd")
	if fb_script and fb_script.has_method("_ensure_static_cache"):
		fb_script._ensure_static_cache()
	
	var bah_script = load("res://scripts/systems/BossActionHandler.gd")
	if bah_script and bah_script.has_method("_ensure_meteor_static_cache"):
		bah_script._ensure_meteor_static_cache()

	var em_script = load("res://scripts/systems/EntityManager.gd")
	if em_script:
		if em_script.has_method("_ensure_ice_storm_static_cache"):
			em_script._ensure_ice_storm_static_cache()
		if em_script.has_method("_ensure_ult_shockwave_static_cache"):
			em_script._ensure_ult_shockwave_static_cache()

	var whip_script = load("res://VFX/scripts/visuals/WhipSummonVisual.gd")
	if whip_script and whip_script.has_method("_ensure_whip_static_cache"):
		whip_script._ensure_whip_static_cache()

	var proj_script = load("res://scripts/entities/projectiles/Projectile.gd")
	if proj_script:
		if proj_script.has_method("_ensure_mega_laser_static_cache"):
			proj_script._ensure_mega_laser_static_cache()
		if proj_script.has_method("_ensure_projectile_static_cache"):
			proj_script._ensure_projectile_static_cache()

	var ent_script = load("res://scripts/entities/Entity.gd")
	if ent_script and ent_script.has_method("_ensure_entity_vfx_static_cache"):
		ent_script._ensure_entity_vfx_static_cache()

	var mech_script = load("res://VFX/scripts/visuals/EntityMechanicsVFX.gd")
	if mech_script and mech_script.has_method("_ensure_mechanics_static_cache"):
		mech_script._ensure_mechanics_static_cache()

	# Precalentar habilidades, auras y shaders de combate en el SubViewport activo
	var s_warm = _create_skills_and_auras_warmup_node()
	if s_warm:
		warmup_container.add_child(s_warm)
		_cache_materials_recursive(s_warm)

	# Precalentar también meteorito y fuego en el SubViewport activo
	var m_warm = _create_meteor_warmup_node()
	if m_warm:
		warmup_container.add_child(m_warm)
		_cache_materials_recursive(m_warm)

	# Precalentar también el Mega Láser en el SubViewport activo
	var l_warm = _create_mega_laser_warmup_node()
	if l_warm:
		warmup_container.add_child(l_warm)
		_cache_materials_recursive(l_warm)

	# Precalentar también mallas y partículas del Blink en el SubViewport activo
	var b_warm = _create_blink_warmup_node()
	if b_warm:
		warmup_container.add_child(b_warm)
		_cache_materials_recursive(b_warm)

	# Precalentar mallas y materiales de proyectiles procedurales (Electrón, Minas, Hook, Siphon, etc.)
	var p_warm = _create_projectiles_warmup_node()
	if p_warm:
		warmup_container.add_child(p_warm)
		_cache_materials_recursive(p_warm)

	# Precalentar mecánicas de enemigos (Domo, Tormenta de Hielo, Shaders de agua y scroll)
	var mech_warm = _create_enemy_mechanics_warmup_node()
	if mech_warm:
		warmup_container.add_child(mech_warm)
		_cache_materials_recursive(mech_warm)

	# Precalentar modelos GLB de enemigos del mapa actual y Admin Dash
	_prewarm_map_enemies(warmup_container, sub_vp)

	# Permitir que el motor de renderizado procese los shaders durante la pantalla de carga (Warp) antes de liberar
	var tw = warmup_container.create_tween()
	tw.tween_interval(0.6)
	tw.tween_callback(warmup_container.queue_free)

	print("[VFXManager] Pool precalentado en SubViewport con éxito (38 escenas VFX + auras + Blink + Projectiles + Mecánicas + Enemigos del mapa).")


# Recompila variantes de shader cuando el jugador cambia la Calidad Gráfica en vivo (sombras/glow/luces)
func rewarm_shaders_for_quality_change(sub_vp: SubViewport) -> void:
	if not is_instance_valid(sub_vp):
		return
	var active_cam: Camera3D = sub_vp.get_camera_3d()
	if not is_instance_valid(active_cam):
		return

	# Actualizar calidad en instancias ya existentes en el pool
	for path in _vfx_pools.keys():
		for inst in _vfx_pools[path]:
			if is_instance_valid(inst):
				_apply_vfx_quality(inst)

	var warmup_container = Node3D.new()
	warmup_container.name = "QualityRewarmContainer"
	active_cam.add_child(warmup_container)
	warmup_container.position = Vector3(0.0, 0.0, -2.0)
	warmup_container.scale = Vector3(0.005, 0.005, 0.005)

	for path in _warmup_cache.keys():
		if not (str(path).begins_with("res://VFX/scenes/") or str(path).begins_with("res://scenes/entities/projectiles/")):
			continue
		var res = _warmup_cache[path]
		if res is PackedScene:
			var sample = res.instantiate()
			if sample is Node3D:
				warmup_container.add_child(sample)
				_reset_vfx_node(sample)
				_apply_vfx_quality(sample)
			else:
				sample.queue_free()

	var p_warm = _create_projectiles_warmup_node()
	if p_warm:
		warmup_container.add_child(p_warm)

	var tw = warmup_container.create_tween()
	tw.tween_interval(0.25)
	tw.tween_callback(warmup_container.queue_free)

func _create_meteor_warmup_node() -> Node3D:
	var root = Node3D.new()
	root.name = "MeteorWarmup"

	var fire_tex = load("res://VFX/textures/T_VFX_FireBall_s1_alpha.jpg")
	var sparks_tex = load("res://VFX/textures/T_VFX_sparks42.jpg")

	# 1. Meteor Rock
	var rock = MeshInstance3D.new()
	rock.mesh = SphereMesh.new()
	var rock_mat = StandardMaterial3D.new()
	rock_mat.albedo_color = Color(0.18, 0.13, 0.1)
	rock_mat.roughness = 0.95
	rock_mat.metallic = 0.1
	rock_mat.emission_enabled = true
	rock_mat.emission = Color(1.0, 0.4, 0.05)
	rock.material_override = rock_mat
	root.add_child(rock)

	# 2. Partículas de fuego aditivas (caída y piso)
	var fire = GPUParticles3D.new()
	fire.amount = 30
	var fire_ppm = ParticleProcessMaterial.new()
	fire_ppm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	fire_ppm.emission_ring_axis = Vector3(0, 1, 0)
	fire_ppm.emission_ring_height = 0.15
	fire_ppm.emission_ring_radius = 2.0
	fire_ppm.direction = Vector3(0, 1, 0)
	fire_ppm.spread = 25.0
	fire_ppm.gravity = Vector3(0, 2.0, 0)
	var scale_curve = Curve.new()
	scale_curve.add_point(Vector2(0.0, 0.3))
	scale_curve.add_point(Vector2(0.3, 1.0))
	scale_curve.add_point(Vector2(1.0, 0.05))
	var scale_tex = CurveTexture.new()
	scale_tex.curve = scale_curve
	fire_ppm.scale_curve = scale_tex
	fire.process_material = fire_ppm
	var fire_quad = QuadMesh.new()
	fire_quad.size = Vector2(0.55, 0.75)
	fire.draw_pass_1 = fire_quad
	if fire_tex:
		var fire_mat = StandardMaterial3D.new()
		fire_mat.albedo_texture = fire_tex
		fire_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		fire_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		fire_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		fire_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		fire_mat.vertex_color_use_as_albedo = true
		fire.material_override = fire_mat
	root.add_child(fire)

	# 3. Partículas de brasas / chispas aditivas
	var embers = GPUParticles3D.new()
	embers.amount = 20
	var embers_ppm = ParticleProcessMaterial.new()
	embers_ppm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	embers_ppm.emission_ring_axis = Vector3(0, 1, 0)
	embers_ppm.emission_ring_height = 0.1
	embers_ppm.emission_ring_radius = 2.0
	embers_ppm.direction = Vector3(0, 1, 0)
	embers_ppm.gravity = Vector3(0, 1.5, 0)
	embers.process_material = embers_ppm
	var embers_quad = QuadMesh.new()
	embers_quad.size = Vector2(0.2, 0.2)
	embers.draw_pass_1 = embers_quad
	if sparks_tex:
		var embers_mat = StandardMaterial3D.new()
		embers_mat.albedo_texture = sparks_tex
		embers_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		embers_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		embers_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		embers_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		embers_mat.vertex_color_use_as_albedo = true
		embers.material_override = embers_mat
	root.add_child(embers)

	# 4. Materiales de disco y anillo conformantes
	var disc = MeshInstance3D.new()
	disc.mesh = CylinderMesh.new()
	var disc_mat = StandardMaterial3D.new()
	disc_mat.albedo_color = Color(0.85, 0.26, 0.05, 0.28)
	disc_mat.emission_enabled = true
	disc_mat.emission = Color(0.95, 0.32, 0.06)
	disc_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	disc_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	disc_mat.render_priority = 2
	disc.material_override = disc_mat
	root.add_child(disc)

	var ring = MeshInstance3D.new()
	ring.mesh = TorusMesh.new()
	var ring_mat = StandardMaterial3D.new()
	ring_mat.albedo_color = Color(1.0, 0.38, 0.06, 0.8)
	ring_mat.emission_enabled = true
	ring_mat.emission = Color(1.0, 0.45, 0.1)
	ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_mat.render_priority = 3
	ring.material_override = ring_mat
	root.add_child(ring)

	# 5. Luz cálida
	var light = OmniLight3D.new()
	light.light_color = Color(1.0, 0.45, 0.1)
	light.light_energy = 3.0
	root.add_child(light)

	return root

func _create_mega_laser_warmup_node() -> Node3D:
	var root = Node3D.new()
	root.name = "MegaLaserWarmup"

	var flare_tex = load("res://VFX/textures/T_VFX_Flare_15.PNG")
	var sparks_tex = load("res://VFX/textures/T_VFX_sparks112.jpg")

	# 1. Glow Cylinder
	var glow = MeshInstance3D.new()
	var glow_cyl = CylinderMesh.new()
	glow_cyl.top_radius = 1.0
	glow_cyl.bottom_radius = 1.0
	glow_cyl.height = 10.0
	glow.mesh = glow_cyl
	var glow_mat = StandardMaterial3D.new()
	glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	glow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	glow_mat.albedo_color = Color(1.0, 0.2, 0.02, 0.22)
	glow_mat.emission_enabled = true
	glow_mat.emission = Color(1.0, 0.15, 0.02)
	glow_mat.emission_energy_multiplier = 3.0
	glow.material_override = glow_mat
	root.add_child(glow)

	# 2. Beam Cylinder
	var beam = MeshInstance3D.new()
	var beam_cyl = CylinderMesh.new()
	beam_cyl.top_radius = 0.5
	beam_cyl.bottom_radius = 0.5
	beam_cyl.height = 10.0
	beam.mesh = beam_cyl
	var beam_mat = StandardMaterial3D.new()
	beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beam_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	beam_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	beam_mat.albedo_color = Color(1.0, 0.35, 0.05, 0.85)
	beam_mat.emission_enabled = true
	beam_mat.emission = Color(1.0, 0.35, 0.08)
	beam_mat.emission_energy_multiplier = 7.0
	beam.material_override = beam_mat
	root.add_child(beam)

	# 3. Core Cylinder
	var core = MeshInstance3D.new()
	var core_cyl = CylinderMesh.new()
	core_cyl.top_radius = 0.2
	core_cyl.bottom_radius = 0.2
	core_cyl.height = 10.0
	core.mesh = core_cyl
	var core_mat = StandardMaterial3D.new()
	core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	core_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	core_mat.albedo_color = Color(1.0, 1.0, 0.95)
	core_mat.emission_enabled = true
	core_mat.emission = Color(1.0, 1.0, 1.0)
	core_mat.emission_energy_multiplier = 14.0
	core.material_override = core_mat
	root.add_child(core)

	# 4. Muzzle Flare
	var flare_quad = MeshInstance3D.new()
	var qm = QuadMesh.new()
	qm.size = Vector2(2.0, 2.0)
	flare_quad.mesh = qm
	var flare_mat = StandardMaterial3D.new()
	flare_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flare_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	flare_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	if flare_tex:
		flare_mat.albedo_texture = flare_tex
	flare_mat.albedo_color = Color(1.0, 0.5, 0.15, 0.95)
	flare_quad.material_override = flare_mat
	root.add_child(flare_quad)

	var flare_core = MeshInstance3D.new()
	var sm = SphereMesh.new()
	sm.radius = 0.3
	sm.height = 0.6
	flare_core.mesh = sm
	var flare_core_mat = StandardMaterial3D.new()
	flare_core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flare_core_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	flare_core_mat.albedo_color = Color(1.0, 0.95, 0.85)
	flare_core_mat.emission_enabled = true
	flare_core_mat.emission = Color(1.0, 1.0, 1.0)
	flare_core_mat.emission_energy_multiplier = 12.0
	flare_core.material_override = flare_core_mat
	root.add_child(flare_core)

	# 5. Sparks GPUParticles3D
	var sparks = GPUParticles3D.new()
	sparks.amount = 35
	sparks.lifetime = 0.35
	sparks.explosiveness = 0.0
	sparks.randomness = 0.5
	sparks.local_coords = true
	sparks.emitting = true
	
	var spark_mesh = QuadMesh.new()
	spark_mesh.size = Vector2(0.5, 0.5)
	var spark_mat = StandardMaterial3D.new()
	spark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	spark_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	spark_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	if sparks_tex:
		spark_mat.albedo_texture = sparks_tex
	spark_mat.albedo_color = Color(1.0, 0.75, 0.35)
	spark_mesh.material = spark_mat
	sparks.draw_pass_1 = spark_mesh

	var pmat = ParticleProcessMaterial.new()
	pmat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pmat.emission_box_extents = Vector3(0.5, 0.5, 5.0)
	pmat.gravity = Vector3.ZERO
	pmat.spread = 180.0
	pmat.initial_velocity_min = 0.8
	pmat.initial_velocity_max = 2.5
	pmat.scale_min = 0.4
	pmat.scale_max = 1.0
	sparks.process_material = pmat
	root.add_child(sparks)

	# 6. OmniLight3D
	var light = OmniLight3D.new()
	light.light_color = Color(1.0, 0.35, 0.08)
	light.light_energy = 6.0
	root.add_child(light)

	return root

func _create_skills_and_auras_warmup_node() -> Node3D:
	var root = Node3D.new()
	root.name = "SkillsAndAurasWarmup"

	# 1. Precarga y compilación de Shaders de Habilidades y Entorno
	var shader_paths = [
		"res://VFX/shaders/custom/color_beam.gdshader",
		"res://VFX/shaders/custom/color_aura.gdshader",
		"res://VFX/shaders/custom/void_aura.gdshader",
		"res://VFX/shaders/custom/heal_aura.gdshader",
		"res://VFX/shaders/custom/aura_pulse_ring.gdshader",
		"res://VFX/shaders/custom/energy_shield.gdshader",
		"res://VFX/shaders/custom/hit_flash.gdshader",
		"res://Mapas/shaders/occluder_dither.gdshader",
		"res://VFX/shaders/custom/smoke_cloud.gdshader",
		"res://Mapas/shaders/fog_of_war.gdshader",
		"res://Mapas/shaders/fog_volumetric.gdshader",
		"res://Mapas/shaders/ground_relief.gdshader",
		"res://Mapas/shaders/border_nebula.gdshader",
		"res://Mapas/shaders/starfield.gdshader",
		"res://Mapas/shaders/dome_starfield.gdshader",
		"res://VFX/shaders/custom/dome_force_field.gdshader",
		"res://Mapas/shaders/celestial_planet.gdshader",
		"res://Mapas/shaders/celestial_rings.gdshader",
		"res://VFX/shaders/custom/water_laguna.gdshader",
		"res://VFX/shaders/custom/water_bubble.gdshader",
		"res://VFX/shaders/custom/water_waterfall.gdshader",
		"res://VFX/shaders/custom/ambient_bird.gdshader",
		"res://VFX/shaders/custom/ambient_bird_shadow.gdshader",
		"res://VFX/shaders/custom/fire_explosion.gdshader",
		"res://VFX/shaders/s_distortion_sphere_wLine.gdshader",
		"res://VFX/shaders/s_distortion_wLine.gdshader",
		"res://VFX/shaders/s_shield1.gdshader",
		"res://VFX/shaders/s_shield_color_wLine.gdshader"
	]

	for s_path in shader_paths:
		if ResourceLoader.exists(s_path):
			var s_res = load(s_path)
			if s_res is Shader:
				var m_inst = MeshInstance3D.new()
				m_inst.mesh = SphereMesh.new()
				var mat = ShaderMaterial.new()
				mat.shader = s_res
				m_inst.material_override = mat
				root.add_child(m_inst)

	# 2. Precarga e instanciación de Sprites de Habilidades (Reflect, Curación, Escudo, Velocidad, etc.)
	var vfx_textures = [
		"res://VFX/textures/skills/Reflect (Rojo)/Reflect Aura (Transp).png",
		"res://VFX/textures/skills/Reflect (Rojo)/Reflect (Transp).png",
		"res://VFX/textures/skills/Reflect (Rojo)/Reflect Aura.png",
		"res://VFX/textures/skills/Curacion(Transp).png",
		"res://VFX/textures/skills/Curacion.png",
		"res://VFX/textures/skills/Escudo(Transp).png",
		"res://VFX/textures/skills/Escudo.png",
		"res://VFX/textures/skills/Velocidad(Transp).png",
		"res://VFX/textures/skills/Velocidad.png"
	]

	for t_path in vfx_textures:
		if ResourceLoader.exists(t_path):
			var spr = Sprite3D.new()
			spr.texture = load(t_path)
			spr.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			root.add_child(spr)

	return root

func _create_blink_warmup_node() -> Node3D:
	var root = Node3D.new()
	root.name = "BlinkWarmup"

	# 1. Luz OmniLight3D de fricción e impacto
	var light = OmniLight3D.new()
	light.light_energy = 3.6
	light.light_color = Color(1.0, 0.72, 0.28)
	root.add_child(light)

	# 2. Núcleo volumétrico 3D (SphereMesh aditivo)
	var core = MeshInstance3D.new()
	var s_mesh = SphereMesh.new()
	s_mesh.radius = 0.16
	s_mesh.height = 0.32
	s_mesh.radial_segments = 10
	s_mesh.rings = 5
	core.mesh = s_mesh
	var c_mat = StandardMaterial3D.new()
	c_mat.shading_mode = StandardMaterial3D.SHADING_MODE_UNSHADED
	c_mat.blend_mode = StandardMaterial3D.BLEND_MODE_ADD
	c_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	c_mat.albedo_color = Color(3.2, 2.5, 1.4, 0.95)
	core.material_override = c_mat
	root.add_child(core)

	# 3. Malla de condensación de aterrizaje a ras de piso (SphereMesh achatada)
	var land = MeshInstance3D.new()
	var land_m = SphereMesh.new()
	land_m.radius = 0.12
	land_m.height = 0.16
	land.mesh = land_m
	var land_mat = StandardMaterial3D.new()
	land_mat.shading_mode = StandardMaterial3D.SHADING_MODE_UNSHADED
	land_mat.blend_mode = StandardMaterial3D.BLEND_MODE_ADD
	land_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	land_mat.albedo_color = Color(2.0, 1.5, 0.8, 0.75)
	land.material_override = land_mat
	root.add_child(land)

	# 4. Partículas de chispas incandescentes de salida (SphereMesh 3D)
	var sparks = CPUParticles3D.new()
	sparks.amount = 8
	var spark_mesh = SphereMesh.new()
	spark_mesh.radius = 0.038
	spark_mesh.height = 0.076
	spark_mesh.radial_segments = 6
	spark_mesh.rings = 3
	var s_mat = StandardMaterial3D.new()
	s_mat.shading_mode = StandardMaterial3D.SHADING_MODE_UNSHADED
	s_mat.blend_mode = StandardMaterial3D.BLEND_MODE_ADD
	s_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	s_mat.vertex_color_use_as_albedo = true
	spark_mesh.material = s_mat
	sparks.mesh = spark_mesh
	root.add_child(sparks)

	# 5. Partículas de fragmentos y esquirlas de roca (BoxMesh 3D con emisión)
	var chips = CPUParticles3D.new()
	chips.amount = 6
	var chip_mesh = BoxMesh.new()
	chip_mesh.size = Vector3(0.065, 0.065, 0.065)
	var chip_mat = StandardMaterial3D.new()
	chip_mat.shading_mode = StandardMaterial3D.SHADING_MODE_PER_PIXEL
	chip_mat.albedo_color = Color(0.7, 0.42, 0.25, 1.0)
	chip_mat.emission_enabled = true
	chip_mat.emission = Color(1.8, 1.0, 0.3)
	chip_mat.emission_energy_multiplier = 1.0
	chip_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	chip_mat.vertex_color_use_as_albedo = true
	chip_mesh.material = chip_mat
	chips.mesh = chip_mesh
	root.add_child(chips)

	# 6. Partículas de polvareda suave de aterrizaje 3D (SphereMesh translúcido)
	var dust = CPUParticles3D.new()
	dust.amount = 6
	var dust_m = SphereMesh.new()
	dust_m.radius = 0.045
	dust_m.height = 0.09
	dust_m.radial_segments = 6
	dust_m.rings = 3
	var d_mat = StandardMaterial3D.new()
	d_mat.shading_mode = StandardMaterial3D.SHADING_MODE_PER_PIXEL
	d_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	d_mat.vertex_color_use_as_albedo = true
	dust_m.material = d_mat
	dust.mesh = dust_m
	root.add_child(dust)

	# 7. Micro-chispas de aterrizaje
	var s_sparks = CPUParticles3D.new()
	s_sparks.amount = 4
	var ss_mesh = SphereMesh.new()
	ss_mesh.radius = 0.025
	ss_mesh.height = 0.05
	ss_mesh.radial_segments = 6
	ss_mesh.rings = 3
	var ss_mat = StandardMaterial3D.new()
	ss_mat.shading_mode = StandardMaterial3D.SHADING_MODE_UNSHADED
	ss_mat.blend_mode = StandardMaterial3D.BLEND_MODE_ADD
	ss_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ss_mat.vertex_color_use_as_albedo = true
	ss_mesh.material = ss_mat
	s_sparks.mesh = ss_mesh
	root.add_child(s_sparks)

	return root

func _create_projectiles_warmup_node() -> Node3D:
	var root = Node3D.new()
	root.name = "ProjectilesWarmup"

	var proj_script = load("res://scripts/entities/projectiles/Projectile.gd")
	if not proj_script:
		return root

	if proj_script.has_method("_ensure_projectile_static_cache"):
		proj_script._ensure_projectile_static_cache()

	# Recoger todos los materiales de municiones cacheados en Projectile.gd
	var mats = [
		proj_script.get("_ml_glow_mat"),
		proj_script.get("_ml_beam_mat"),
		proj_script.get("_ml_core_mat"),
		proj_script.get("_ml_flare_mat"),
		proj_script.get("_ml_flare_core_mat"),
		proj_script.get("_cached_mine_core_mat"),
		proj_script.get("_cached_mine_ring_mat"),
		proj_script.get("_cached_orb_mine_core_mat"),
		proj_script.get("_cached_orb_mine_ring_mat"),
		proj_script.get("_cached_hook_shaft_mat"),
		proj_script.get("_cached_hook_tip_mat"),
		proj_script.get("_cached_hook_ring_mat"),
		proj_script.get("_cached_hook_orb_mat"),
		proj_script.get("_cached_hook_chain_mat"),
		proj_script.get("_cached_fear_core_mat"),
		proj_script.get("_cached_fear_glow_mat"),
		proj_script.get("_cached_electron_body_mat"),
		proj_script.get("_cached_electron_glow_mat"),
		proj_script.get("_cached_electron_fuse_mat"),
		proj_script.get("_cached_electron_spark_mat"),
		proj_script.get("_cached_electron_subspark_mat"),
		proj_script.get("_cached_bomb_marker_mat"),
		proj_script.get("_cached_bomb_marker_fill_mat"),
		proj_script.get("_cached_shield_steal_core_mat"),
		proj_script.get("_cached_shield_steal_ring_mat"),
		proj_script.get("_cached_life_steal_core_mat"),
		proj_script.get("_cached_life_steal_ring_mat"),
		proj_script.get("_cached_poly_mat"),
		proj_script.get("_cached_exec_bone_mat"),
		proj_script.get("_cached_exec_eye_mat"),
		proj_script.get("_cached_exec_jaw_mat")
	]

	var s_mesh = SphereMesh.new()
	s_mesh.radius = 0.1
	s_mesh.height = 0.2

	for m in mats:
		if m and m is Material:
			var mi = MeshInstance3D.new()
			mi.mesh = s_mesh
			mi.material_override = m
			root.add_child(mi)

	return root

func _create_enemy_mechanics_warmup_node() -> Node3D:
	var root = Node3D.new()
	root.name = "EnemyMechanicsWarmup"

	# 1. Shaders procedurales de mecánicas de jefes (EntityMechanicsVFX)
	var em_vfx = load("res://VFX/scripts/visuals/EntityMechanicsVFX.gd")
	if em_vfx:
		if em_vfx.has_method("_ensure_mechanics_static_cache"):
			em_vfx._ensure_mechanics_static_cache()
		
		var scroll_sh = em_vfx.get("_cached_scroll_shader")
		if scroll_sh and scroll_sh is Shader:
			var mi_s = MeshInstance3D.new()
			mi_s.mesh = CylinderMesh.new()
			var sm_s = ShaderMaterial.new()
			sm_s.shader = scroll_sh
			mi_s.material_override = sm_s
			root.add_child(mi_s)

		var water_sh = em_vfx.get("_cached_water_shader")
		if water_sh and water_sh is Shader:
			var mi_w = MeshInstance3D.new()
			mi_w.mesh = SphereMesh.new()
			var sm_w = ShaderMaterial.new()
			sm_w.shader = water_sh
			mi_w.material_override = sm_w
			root.add_child(mi_w)

	# 2. Shader del Domo de Supervivencia
	var dome_shader_path = "res://VFX/shaders/custom/dome_force_field.gdshader"
	if ResourceLoader.exists(dome_shader_path):
		var d_sh = load(dome_shader_path)
		if d_sh and d_sh is Shader:
			var mi_d = MeshInstance3D.new()
			mi_d.mesh = SphereMesh.new()
			var sm_d = ShaderMaterial.new()
			sm_d.shader = d_sh
			mi_d.material_override = sm_d
			root.add_child(mi_d)

	# 3. Tormenta de Hielo de EntityManager
	var em_script = load("res://scripts/systems/EntityManager.gd")
	if em_script:
		if em_script.has_method("_ensure_ice_storm_static_cache"):
			em_script._ensure_ice_storm_static_cache()

		var ice_mats = [
			em_script.get("_is_charging_ground_mat"),
			em_script.get("_is_charging_ring_mat"),
			em_script.get("_is_ground_mat"),
			em_script.get("_is_ring_outer_mat"),
			em_script.get("_is_spike_mat"),
			em_script.get("_is_fog_mat")
		]

		var cyl_m = CylinderMesh.new()
		cyl_m.top_radius = 0.2
		cyl_m.bottom_radius = 0.2
		cyl_m.height = 0.4

		for imat in ice_mats:
			if imat and imat is Material:
				var mi_i = MeshInstance3D.new()
				mi_i.mesh = cyl_m
				mi_i.material_override = imat
				root.add_child(mi_i)

		# 4. Shockwave 3D de Definitivas (CylinderMesh + TorusMesh + StandardMaterial3D)
		if em_script.has_method("_ensure_ult_shockwave_static_cache"):
			em_script._ensure_ult_shockwave_static_cache()
		var ult_disc_m = em_script.get("_ult_disc_mesh")
		var ult_disc_mat = em_script.get("_ult_disc_mat_template")
		if ult_disc_m and ult_disc_mat:
			var mi_ud = MeshInstance3D.new()
			mi_ud.mesh = ult_disc_m
			mi_ud.material_override = ult_disc_mat
			root.add_child(mi_ud)
		var ult_ring_m = em_script.get("_ult_ring_mesh")
		var ult_ring_mat = em_script.get("_ult_ring_mat_template")
		if ult_ring_m and ult_ring_mat:
			var mi_ur = MeshInstance3D.new()
			mi_ur.mesh = ult_ring_m
			mi_ur.material_override = ult_ring_mat
			root.add_child(mi_ur)

	return root

func _prewarm_map_enemies(warmup_container: Node3D, sub_vp: SubViewport) -> void:
	var gc = get_node_or_null("/root/Constants")
	if not gc:
		gc = load("res://scripts/autoloads/Constants.gd")
	var enemy_models_cfg = {}
	if gc and "ENEMY_MODELS" in gc:
		enemy_models_cfg = gc.ENEMY_MODELS
	
	# Detectar zona actual
	var current_zone_id: int = 0
	var world_node = sub_vp.get_tree().get_first_node_in_group("world_node")
	if is_instance_valid(world_node) and "local_player" in world_node and is_instance_valid(world_node.local_player):
		var p_zone = world_node.local_player.get("current_zone")
		if p_zone != null:
			current_zone_id = int(p_zone)
	if current_zone_id == 0:
		var map_node = sub_vp.get_tree().get_first_node_in_group("map")
		if is_instance_valid(map_node) and "zone_id" in map_node:
			current_zone_id = int(map_node.zone_id)
			
	var types_to_warmup: Array[String] = []
	
	# 1. Leer tipos de la configuración de la zona en MAPS_CONFIG
	if gc and "MAPS_CONFIG" in gc and gc.MAPS_CONFIG.has(str(current_zone_id)):
		var map_cfg = gc.MAPS_CONFIG[str(current_zone_id)]
		if map_cfg.has("spawns") and map_cfg.spawns is Array:
			for sp in map_cfg.spawns:
				if sp is Dictionary and sp.has("type"):
					var st = str(sp.type)
					if not types_to_warmup.has(st):
						types_to_warmup.append(st)
						
	# 2. Tipos estándar y bosses si la lista está vacía
	if types_to_warmup.is_empty():
		types_to_warmup = ["1", "2", "3", "101"]
	else:
		for k in ["101", "102"]:
			if not types_to_warmup.has(k) and types_to_warmup.size() < 8:
				types_to_warmup.append(k)

	# 3. Precargar e instanciar cada modelo GLB único
	var loaded_paths: Array[String] = []
	for t_str in types_to_warmup:
		var glb_path = ""
		var enemy_cfg = enemy_models_cfg.get(t_str, {})
		if enemy_cfg.has("assetPath") and str(enemy_cfg.get("assetPath", "")) != "":
			glb_path = enemy_cfg.assetPath
		else:
			var t_int = int(t_str)
			match t_int:
				1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13:
					glb_path = "res://assets/Enemigos/3D/Enemigo" + str(t_int) + "/Enemigo" + str(t_int) + ".glb"
				101:
					glb_path = "res://assets/Enemigos/3D/Bosses/Boss1/Boss1.glb"
				102:
					glb_path = "res://assets/Enemigos/3D/Bosses/Boss2/Boss2.glb"
				103:
					glb_path = "res://assets/Enemigos/3D/Bosses/Boss3/Boss3.glb"
				104:
					glb_path = "res://assets/Enemigos/3D/Bosses/Boss4/Animaciones/AnimacionesBoss4.glb"
				110:
					glb_path = "res://assets/Enemigos/3D/Bosses/Boss10/ArañaRobotica.glb"
				200:
					glb_path = "res://assets/Pilares/3D/Pilar1/Pilar1.glb"
					
		if glb_path != "" and not loaded_paths.has(glb_path):
			loaded_paths.append(glb_path)
			if ResourceLoader.exists(glb_path):
				var scene_res = get_cached_resource(glb_path)
				if not scene_res:
					scene_res = load(glb_path)
					if scene_res:
						_warmup_cache[glb_path] = scene_res
				if scene_res:
					var inst = scene_res.instantiate()
					if inst is Node3D:
						inst.scale = Vector3(0.001, 0.001, 0.001)
						warmup_container.add_child(inst)
						_cache_materials_recursive(inst)

extends Area2D
class_name Projectile

# Pre-cargado estático de escenas VFX para optimizar FPS en ráfagas de red (v313.1)
const VFX_Anticipation_wave_digital_scene = preload("res://VFX/scenes/anticipation/VFX_Anticipation_wave_digital.tscn")
const VFX_Anticipation_hadouken_scene = preload("res://VFX/scenes/anticipation/VFX_Anticipation_hadouken.tscn")
const VFX_Hadouken_scene = preload("res://VFX/scenes/projectiles/VFX_Hadouken.tscn")
const VFX_Cube_projectile_scene = preload("res://VFX/scenes/projectiles/VFX_Cube_projectile.tscn")
const VFX_Hit_cyber_scene = preload("res://VFX/scenes/hits/VFX_Hit_cyber.tscn")
const VFX_Hit_hadouken_scene = preload("res://VFX/scenes/hits/VFX_Hit_hadouken.tscn")
const VFX_Laser_projectile_scene = preload("res://VFX/scenes/projectiles/VFX_Laser_projectile.tscn")
const VFX_Laser_Hit_scene = preload("res://VFX/scenes/hits/VFX_Laser_Hit.tscn")
const VFX_Siphon_projectile_scene = preload("res://VFX/scenes/projectiles/VFX_Darkness_projectile.tscn")
const VFX_Siphon_Hit_scene = preload("res://VFX/scenes/hits/VFX_Hit_dark.tscn")
const VFX_Fire_ball_type_B_scene = preload("res://VFX/scenes/projectiles/VFX_Fire_ball_type_B.tscn")
const VFX_Fire_strike_scene = preload("res://VFX/scenes/projectiles/VFX_Fire_strike.tscn")
const VFX_Hit_fire_1_scene = preload("res://VFX/scenes/hits/VFX_Hit_fire_1.tscn")

const TEXTURE_MISSILE = preload("res://assets/Municiones/Misiles/Misil1/Misil1.png")
const TEXTURE_MINE = preload("res://assets/Municiones/Minas/Mina1/Mina1.png")
const TEXTURE_MINE_3 = preload("res://assets/Municiones/Minas/Mina3/Mina3.png")
const TEXTURE_MINE_2 = preload("res://assets/Municiones/Minas/Mina2/Mina2.png")
const TEXTURE_SIPHON = preload("res://assets/Municiones/Siphon/Siphon1/Siphon1.png")
const TEXTURE_LASER = preload("res://assets/Municiones/Lasers/Laser1/Laser1.png")
const TEXTURE_EMP = preload("res://assets/Municiones/Iconos/emp/Emp.png")
const TEXTURE_ELECTRON = preload("res://assets/Municiones/Iconos/electron/Electron.png")
const TEXTURE_MELEE = preload("res://assets/Municiones/Iconos/melee/Melee.png")
const TEXTURE_HEAL = preload("res://assets/Municiones/Iconos/heal/Heal.png")

# Texturas de VFX Precargadas (v320: Mega Láser Estético y Efectos)
const TEXTURE_VFX_FLARE_15 = preload("res://VFX/textures/T_VFX_Flare_15.PNG")
const TEXTURE_VFX_GLO31 = preload("res://VFX/textures/T_VFX_Glo31.png")
const TEXTURE_VFX_SPARKS112 = preload("res://VFX/textures/T_VFX_sparks112.jpg")

const TEXTURE_CACHE = {
	"missile": TEXTURE_MISSILE,
	"ice_missile": TEXTURE_MISSILE,
	"mine": TEXTURE_MINE,
	"orbital_mine": TEXTURE_MINE_3,
	"hook": TEXTURE_MINE_2,
	"siphon": TEXTURE_SIPHON,
	"shield_steal": TEXTURE_SIPHON,
	"life_steal": TEXTURE_SIPHON,
	"laser": TEXTURE_LASER,
	"emp": TEXTURE_EMP,
	"electron": TEXTURE_ELECTRON,
	"melee": TEXTURE_MELEE,
	"heal": TEXTURE_HEAL
}

# --- Flyweight Static Cache para Mega Laser y Proyectiles 3D (Zero Allocation / Zero Shader Hitch) ---
static var _ml_glow_mat: StandardMaterial3D = null
static var _ml_beam_mat: StandardMaterial3D = null
static var _ml_core_mat: StandardMaterial3D = null
static var _ml_flare_mat: StandardMaterial3D = null
static var _ml_flare_core_mat: StandardMaterial3D = null

# Minas y Minas orbitales
static var _cached_mine_core_mesh: SphereMesh = null
static var _cached_mine_core_mat: StandardMaterial3D = null
static var _cached_mine_ring_mesh: CylinderMesh = null
static var _cached_mine_ring_mat: StandardMaterial3D = null

static var _cached_orb_mine_core_mesh: SphereMesh = null
static var _cached_orb_mine_core_mat: StandardMaterial3D = null
static var _cached_orb_mine_ring_mesh: TorusMesh = null
static var _cached_orb_mine_ring_mat: StandardMaterial3D = null

# Hook / Gancho
static var _cached_hook_shaft_mesh: CylinderMesh = null
static var _cached_hook_shaft_mat: StandardMaterial3D = null
static var _cached_hook_tip_mesh: CylinderMesh = null
static var _cached_hook_tip_mat: StandardMaterial3D = null
static var _cached_hook_ring_mesh: CylinderMesh = null
static var _cached_hook_ring_mat: StandardMaterial3D = null
static var _cached_hook_orb_mesh: SphereMesh = null
static var _cached_hook_orb_mat: StandardMaterial3D = null
static var _cached_hook_chain_mesh: CylinderMesh = null
static var _cached_hook_chain_mat: StandardMaterial3D = null

# Miedo / Esfera de terror (Calavera Espectral)
static var _cached_fear_core_mesh: SphereMesh = null
static var _cached_fear_core_mat: StandardMaterial3D = null
static var _cached_fear_glow_mesh: SphereMesh = null
static var _cached_fear_glow_mat: StandardMaterial3D = null
static var _cached_fear_jaw_mesh: BoxMesh = null
static var _cached_fear_eye_mesh: SphereMesh = null
static var _cached_fear_eye_mat: StandardMaterial3D = null
static var _cached_fear_tooth_mesh: BoxMesh = null
static var _cached_fear_tooth_mat: StandardMaterial3D = null

# Electrón / Bomba
static var _cached_electron_body_mesh: SphereMesh = null
static var _cached_electron_body_mat: StandardMaterial3D = null
static var _cached_electron_glow_mesh: SphereMesh = null

# --- Flyweight Cache para Evolución Visual "MAESTRÍA" (10/10 en los 5 nodos de munición) ---
static var _mst_init: bool = false
static var _mst_ring_mesh: TorusMesh = null
static var _mst_trail_mesh: BoxMesh = null
static var _mst_spark_mesh: BoxMesh = null
static var _mst_flash_mesh: TorusMesh = null
static var _mst_mat_cache: Dictionary = {} # key -> StandardMaterial3D

var _is_mastered_ammo: bool = false
var _mst_color_main: Color = Color(1.0, 0.82, 0.2)
var _mst_color_sec: Color = Color(1.0, 1.0, 0.7)
var _mst_fx_root: Node3D = null
var _mst_ring_a: MeshInstance3D = null
var _mst_ring_b: MeshInstance3D = null
var _mst_light: OmniLight3D = null
var _mst_trail_accum: float = 0.0
var _mst_spark_accum: float = 0.0
var _mst_saved_mats: Array = [] # [{ "mesh": MeshInstance3D, "mat": Material }]
var _mst_saved_sprite_modulate: Color = Color.WHITE
var _mst_sprite_tinted: bool = false
static var _cached_electron_glow_mat: StandardMaterial3D = null
static var _cached_electron_fuse_mesh: CylinderMesh = null
static var _cached_electron_fuse_mat: StandardMaterial3D = null
static var _cached_electron_spark_mesh: SphereMesh = null
static var _cached_electron_spark_mat: StandardMaterial3D = null
static var _cached_electron_subspark_mesh: SphereMesh = null
static var _cached_electron_subspark_mat: StandardMaterial3D = null
static var _cached_bomb_marker_mat: StandardMaterial3D = null
static var _cached_bomb_marker_fill_mat: StandardMaterial3D = null

# Drenaje de escudo y vida (Shield / Life Steal)
static var _cached_shield_steal_core_mesh: SphereMesh = null
static var _cached_shield_steal_core_mat: StandardMaterial3D = null
static var _cached_shield_steal_ring_mesh: TorusMesh = null
static var _cached_shield_steal_ring_mat: StandardMaterial3D = null

static var _cached_life_steal_core_mesh: SphereMesh = null
static var _cached_life_steal_core_mat: StandardMaterial3D = null
static var _cached_life_steal_ring_mesh: TorusMesh = null
static var _cached_life_steal_ring_mat: StandardMaterial3D = null

# Polimorfia (Cubo)
static var _cached_poly_mesh: BoxMesh = null
static var _cached_poly_mat: StandardMaterial3D = null

# Calavera Ejecutora
static var _cached_exec_cranium_mesh: SphereMesh = null
static var _cached_exec_bone_mat: StandardMaterial3D = null
static var _cached_exec_eye_mesh: SphereMesh = null
static var _cached_exec_eye_mat: StandardMaterial3D = null
static var _cached_exec_jaw_mesh: BoxMesh = null
static var _cached_exec_jaw_mat: StandardMaterial3D = null
static var _cached_exec_trail_mesh: SphereMesh = null
static var _cached_exec_trail_grad: Gradient = null

static func _ensure_mega_laser_static_cache() -> void:
	if _ml_beam_mat != null:
		return
	
	_ml_glow_mat = StandardMaterial3D.new()
	_ml_glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ml_glow_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_ml_glow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ml_glow_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_ml_glow_mat.albedo_color = Color(1.0, 0.2, 0.02, 0.22)
	_ml_glow_mat.emission_enabled = true
	_ml_glow_mat.emission = Color(1.0, 0.15, 0.02)
	_ml_glow_mat.emission_energy_multiplier = 3.0

	_ml_beam_mat = StandardMaterial3D.new()
	_ml_beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ml_beam_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_ml_beam_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_ml_beam_mat.albedo_color = Color(1.0, 0.35, 0.05, 0.85)
	_ml_beam_mat.emission_enabled = true
	_ml_beam_mat.emission = Color(1.0, 0.35, 0.08)
	_ml_beam_mat.emission_energy_multiplier = 7.0

	_ml_core_mat = StandardMaterial3D.new()
	_ml_core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ml_core_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_ml_core_mat.albedo_color = Color(1.0, 1.0, 0.95)
	_ml_core_mat.emission_enabled = true
	_ml_core_mat.emission = Color(1.0, 1.0, 1.0)
	_ml_core_mat.emission_energy_multiplier = 14.0

	_ml_flare_mat = StandardMaterial3D.new()
	_ml_flare_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ml_flare_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_ml_flare_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_ml_flare_mat.albedo_texture = TEXTURE_VFX_FLARE_15
	_ml_flare_mat.albedo_color = Color(1.0, 0.5, 0.15, 0.95)

	_ml_flare_core_mat = StandardMaterial3D.new()
	_ml_flare_core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ml_flare_core_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_ml_flare_core_mat.albedo_color = Color(1.0, 0.95, 0.85)
	_ml_flare_core_mat.emission_enabled = true
	_ml_flare_core_mat.emission = Color(1.0, 1.0, 1.0)
	_ml_flare_core_mat.emission_energy_multiplier = 12.0

static func _ensure_projectile_static_cache() -> void:
	_ensure_mega_laser_static_cache()
	if _cached_mine_core_mesh != null:
		return

	# Mina estándar
	_cached_mine_core_mesh = SphereMesh.new()
	_cached_mine_core_mesh.radius = 0.5
	_cached_mine_core_mesh.height = 1.0

	_cached_mine_core_mat = StandardMaterial3D.new()
	_cached_mine_core_mat.albedo_color = Color(1.0, 0.15, 0.05)
	_cached_mine_core_mat.emission_enabled = true
	_cached_mine_core_mat.emission = Color(1.0, 0.15, 0.05)
	_cached_mine_core_mat.emission_energy_multiplier = 5.0

	_cached_mine_ring_mesh = CylinderMesh.new()
	_cached_mine_ring_mesh.top_radius = 0.7
	_cached_mine_ring_mesh.bottom_radius = 0.7
	_cached_mine_ring_mesh.height = 0.05

	_cached_mine_ring_mat = StandardMaterial3D.new()
	_cached_mine_ring_mat.albedo_color = Color(1.0, 0.3, 0.1)
	_cached_mine_ring_mat.emission_enabled = true
	_cached_mine_ring_mat.emission = Color(1.0, 0.3, 0.1)
	_cached_mine_ring_mat.emission_energy_multiplier = 3.0

	# Mina orbital
	_cached_orb_mine_core_mesh = SphereMesh.new()
	_cached_orb_mine_core_mesh.radius = 0.35
	_cached_orb_mine_core_mesh.height = 0.7

	_cached_orb_mine_core_mat = StandardMaterial3D.new()
	_cached_orb_mine_core_mat.albedo_color = Color(0.15, 0.6, 1.0)
	_cached_orb_mine_core_mat.emission_enabled = true
	_cached_orb_mine_core_mat.emission = Color(0.15, 0.6, 1.0)
	_cached_orb_mine_core_mat.emission_energy_multiplier = 4.0

	_cached_orb_mine_ring_mesh = TorusMesh.new()
	_cached_orb_mine_ring_mesh.inner_radius = 0.5
	_cached_orb_mine_ring_mesh.outer_radius = 0.65

	_cached_orb_mine_ring_mat = StandardMaterial3D.new()
	_cached_orb_mine_ring_mat.albedo_color = Color(0.3, 0.8, 1.0)
	_cached_orb_mine_ring_mat.emission_enabled = true
	_cached_orb_mine_ring_mat.emission = Color(0.3, 0.8, 1.0)
	_cached_orb_mine_ring_mat.emission_energy_multiplier = 2.0

	# Hook
	_cached_hook_shaft_mesh = CylinderMesh.new()
	_cached_hook_shaft_mesh.top_radius = 0.03
	_cached_hook_shaft_mesh.bottom_radius = 0.03
	_cached_hook_shaft_mesh.height = 1.0

	_cached_hook_shaft_mat = StandardMaterial3D.new()
	_cached_hook_shaft_mat.albedo_color = Color(0.0, 0.7, 0.7)
	_cached_hook_shaft_mat.metallic = 0.9
	_cached_hook_shaft_mat.roughness = 0.15

	_cached_hook_tip_mesh = CylinderMesh.new()
	_cached_hook_tip_mesh.top_radius = 0.0
	_cached_hook_tip_mesh.bottom_radius = 0.03
	_cached_hook_tip_mesh.height = 0.2

	_cached_hook_tip_mat = StandardMaterial3D.new()
	_cached_hook_tip_mat.albedo_color = Color(0.0, 0.9, 0.9)
	_cached_hook_tip_mat.emission_enabled = true
	_cached_hook_tip_mat.emission = Color(0.0, 0.9, 0.9)
	_cached_hook_tip_mat.emission_energy_multiplier = 3.0

	_cached_hook_ring_mesh = CylinderMesh.new()
	_cached_hook_ring_mesh.top_radius = 0.06
	_cached_hook_ring_mesh.bottom_radius = 0.02
	_cached_hook_ring_mesh.height = 0.03

	_cached_hook_ring_mat = StandardMaterial3D.new()
	_cached_hook_ring_mat.albedo_color = Color(0.0, 0.6, 0.6)
	_cached_hook_ring_mat.metallic = 1.0
	_cached_hook_ring_mat.roughness = 0.1

	_cached_hook_orb_mesh = SphereMesh.new()
	_cached_hook_orb_mesh.radius = 0.07
	_cached_hook_orb_mesh.height = 0.14

	_cached_hook_orb_mat = StandardMaterial3D.new()
	_cached_hook_orb_mat.albedo_color = Color(0.2, 1.0, 1.0)
	_cached_hook_orb_mat.emission_enabled = true
	_cached_hook_orb_mat.emission = Color(0.2, 1.0, 1.0)
	_cached_hook_orb_mat.emission_energy_multiplier = 6.0

	_cached_hook_chain_mesh = CylinderMesh.new()
	_cached_hook_chain_mesh.top_radius = 0.008
	_cached_hook_chain_mesh.bottom_radius = 0.008
	_cached_hook_chain_mesh.height = 1.0

	_cached_hook_chain_mat = StandardMaterial3D.new()
	_cached_hook_chain_mat.albedo_color = Color(0.0, 0.9, 0.9, 0.4)
	_cached_hook_chain_mat.emission_enabled = true
	_cached_hook_chain_mat.emission = Color(0.0, 0.9, 0.9)
	_cached_hook_chain_mat.emission_energy_multiplier = 2.0
	_cached_hook_chain_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	# Fear / Esfera de Terror (Calavera Espectral Oscura + Aura Púrpura)
	_cached_fear_core_mesh = SphereMesh.new()
	_cached_fear_core_mesh.radius = 0.34
	_cached_fear_core_mesh.height = 0.68

	_cached_fear_core_mat = StandardMaterial3D.new()
	_cached_fear_core_mat.albedo_color = Color(0.14, 0.02, 0.22)
	_cached_fear_core_mat.metallic = 0.75
	_cached_fear_core_mat.roughness = 0.25
	_cached_fear_core_mat.emission_enabled = true
	_cached_fear_core_mat.emission = Color(0.35, 0.04, 0.55)
	_cached_fear_core_mat.emission_energy_multiplier = 0.9

	_cached_fear_glow_mesh = SphereMesh.new()
	_cached_fear_glow_mesh.radius = 0.50
	_cached_fear_glow_mesh.height = 1.0

	_cached_fear_glow_mat = StandardMaterial3D.new()
	_cached_fear_glow_mat.albedo_color = Color(0.8, 0.1, 0.95, 0.32)
	_cached_fear_glow_mat.emission_enabled = true
	_cached_fear_glow_mat.emission = Color(0.8, 0.1, 0.95)
	_cached_fear_glow_mat.emission_energy_multiplier = 3.2
	_cached_fear_glow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	_cached_fear_jaw_mesh = BoxMesh.new()
	_cached_fear_jaw_mesh.size = Vector3(0.32, 0.22, 0.30)

	_cached_fear_eye_mesh = SphereMesh.new()
	_cached_fear_eye_mesh.radius = 0.085
	_cached_fear_eye_mesh.height = 0.14

	_cached_fear_eye_mat = StandardMaterial3D.new()
	_cached_fear_eye_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_cached_fear_eye_mat.albedo_color = Color(2.4, 0.45, 2.8, 1.0)
	_cached_fear_eye_mat.emission_enabled = true
	_cached_fear_eye_mat.emission = Color(1.0, 0.22, 1.0)
	_cached_fear_eye_mat.emission_energy_multiplier = 8.0

	_cached_fear_tooth_mesh = BoxMesh.new()
	_cached_fear_tooth_mesh.size = Vector3(0.055, 0.11, 0.06)

	_cached_fear_tooth_mat = StandardMaterial3D.new()
	_cached_fear_tooth_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_cached_fear_tooth_mat.albedo_color = Color(1.6, 0.35, 2.0, 1.0)

	# Electrón / Bomba
	_cached_electron_body_mesh = SphereMesh.new()
	_cached_electron_body_mesh.radius = 0.4
	_cached_electron_body_mesh.height = 0.8

	_cached_electron_body_mat = StandardMaterial3D.new()
	_cached_electron_body_mat.albedo_color = Color(0.25, 0.25, 0.25)
	_cached_electron_body_mat.metallic = 0.8
	_cached_electron_body_mat.roughness = 0.3

	_cached_electron_glow_mesh = SphereMesh.new()
	_cached_electron_glow_mesh.radius = 0.5
	_cached_electron_glow_mesh.height = 1.0

	_cached_electron_glow_mat = StandardMaterial3D.new()
	_cached_electron_glow_mat.albedo_color = Color(1.0, 0.4, 0.0, 0.2)
	_cached_electron_glow_mat.emission_enabled = true
	_cached_electron_glow_mat.emission = Color(1.0, 0.4, 0.0)
	_cached_electron_glow_mat.emission_energy_multiplier = 1.0
	_cached_electron_glow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	_cached_electron_fuse_mesh = CylinderMesh.new()
	_cached_electron_fuse_mesh.top_radius = 0.03
	_cached_electron_fuse_mesh.bottom_radius = 0.05
	_cached_electron_fuse_mesh.height = 0.25

	_cached_electron_fuse_mat = StandardMaterial3D.new()
	_cached_electron_fuse_mat.albedo_color = Color(0.4, 0.3, 0.2)

	_cached_electron_spark_mesh = SphereMesh.new()
	_cached_electron_spark_mesh.radius = 0.06
	_cached_electron_spark_mesh.height = 0.12

	_cached_electron_spark_mat = StandardMaterial3D.new()
	_cached_electron_spark_mat.albedo_color = Color(1.0, 0.7, 0.0)
	_cached_electron_spark_mat.emission_enabled = true
	_cached_electron_spark_mat.emission = Color(1.0, 0.7, 0.0)
	_cached_electron_spark_mat.emission_energy_multiplier = 8.0

	_cached_electron_subspark_mesh = SphereMesh.new()
	_cached_electron_subspark_mesh.radius = 0.03
	_cached_electron_subspark_mesh.height = 0.06

	_cached_electron_subspark_mat = StandardMaterial3D.new()
	_cached_electron_subspark_mat.albedo_color = Color(1.0, 0.8, 0.2)
	_cached_electron_subspark_mat.emission_enabled = true
	_cached_electron_subspark_mat.emission = Color(1.0, 0.8, 0.2)
	_cached_electron_subspark_mat.emission_energy_multiplier = 6.0

	_cached_bomb_marker_mat = StandardMaterial3D.new()
	_cached_bomb_marker_mat.albedo_color = Color(1.0, 0.15, 0.05, 0.7)
	_cached_bomb_marker_mat.emission_enabled = true
	_cached_bomb_marker_mat.emission = Color(1.0, 0.15, 0.05)
	_cached_bomb_marker_mat.emission_energy_multiplier = 2.0
	_cached_bomb_marker_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_cached_bomb_marker_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_cached_bomb_marker_mat.no_depth_test = true
	_cached_bomb_marker_mat.render_priority = 2

	_cached_bomb_marker_fill_mat = StandardMaterial3D.new()
	_cached_bomb_marker_fill_mat.albedo_color = Color(1.0, 0.15, 0.05, 0.12)
	_cached_bomb_marker_fill_mat.emission_enabled = true
	_cached_bomb_marker_fill_mat.emission = Color(1.0, 0.15, 0.05)
	_cached_bomb_marker_fill_mat.emission_energy_multiplier = 0.5
	_cached_bomb_marker_fill_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_cached_bomb_marker_fill_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_cached_bomb_marker_fill_mat.no_depth_test = true
	_cached_bomb_marker_fill_mat.render_priority = 2

	# Shield Steal
	_cached_shield_steal_core_mesh = SphereMesh.new()
	_cached_shield_steal_core_mesh.radius = 0.4
	_cached_shield_steal_core_mesh.height = 0.8

	_cached_shield_steal_core_mat = StandardMaterial3D.new()
	_cached_shield_steal_core_mat.albedo_color = Color(0.35, 0.85, 1.0)
	_cached_shield_steal_core_mat.emission_enabled = true
	_cached_shield_steal_core_mat.emission = Color(0.3, 0.8, 1.0)
	_cached_shield_steal_core_mat.emission_energy_multiplier = 4.0

	_cached_shield_steal_ring_mesh = TorusMesh.new()
	_cached_shield_steal_ring_mesh.inner_radius = 0.55
	_cached_shield_steal_ring_mesh.outer_radius = 0.7

	_cached_shield_steal_ring_mat = StandardMaterial3D.new()
	_cached_shield_steal_ring_mat.albedo_color = Color(0.2, 0.9, 1.0)
	_cached_shield_steal_ring_mat.emission_enabled = true
	_cached_shield_steal_ring_mat.emission = Color(0.2, 0.9, 1.0)
	_cached_shield_steal_ring_mat.emission_energy_multiplier = 2.5

	# Life Steal
	_cached_life_steal_core_mesh = SphereMesh.new()
	_cached_life_steal_core_mesh.radius = 0.4
	_cached_life_steal_core_mesh.height = 0.8

	_cached_life_steal_core_mat = StandardMaterial3D.new()
	_cached_life_steal_core_mat.albedo_color = Color(0.3, 1.0, 0.4)
	_cached_life_steal_core_mat.emission_enabled = true
	_cached_life_steal_core_mat.emission = Color(0.2, 1.0, 0.3)
	_cached_life_steal_core_mat.emission_energy_multiplier = 4.0

	_cached_life_steal_ring_mesh = TorusMesh.new()
	_cached_life_steal_ring_mesh.inner_radius = 0.55
	_cached_life_steal_ring_mesh.outer_radius = 0.7

	_cached_life_steal_ring_mat = StandardMaterial3D.new()
	_cached_life_steal_ring_mat.albedo_color = Color(0.2, 0.95, 0.3)
	_cached_life_steal_ring_mat.emission_enabled = true
	_cached_life_steal_ring_mat.emission = Color(0.2, 0.95, 0.3)
	_cached_life_steal_ring_mat.emission_energy_multiplier = 2.5

	# Polimorfia
	_cached_poly_mesh = BoxMesh.new()
	_cached_poly_mesh.size = Vector3(0.35, 0.35, 0.35)

	_cached_poly_mat = StandardMaterial3D.new()
	_cached_poly_mat.albedo_color = Color(0.2, 0.8, 1.0, 0.9)
	_cached_poly_mat.emission_enabled = true
	_cached_poly_mat.emission = Color(0.2, 0.8, 1.0)
	_cached_poly_mat.emission_energy_multiplier = 3.0
	_cached_poly_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	# Calavera Ejecutora
	_cached_exec_cranium_mesh = SphereMesh.new()
	_cached_exec_cranium_mesh.radius = 0.34
	_cached_exec_cranium_mesh.height = 0.7

	_cached_exec_bone_mat = StandardMaterial3D.new()
	_cached_exec_bone_mat.albedo_color = Color(0.72, 0.68, 0.62, 0.95)
	_cached_exec_bone_mat.emission_enabled = true
	_cached_exec_bone_mat.emission = Color(0.75, 0.55, 0.9, 0.35)
	_cached_exec_bone_mat.emission_energy_multiplier = 2.0
	_cached_exec_bone_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_cached_exec_bone_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	_cached_exec_eye_mesh = SphereMesh.new()
	_cached_exec_eye_mesh.radius = 0.1
	_cached_exec_eye_mesh.height = 0.2

	_cached_exec_eye_mat = StandardMaterial3D.new()
	_cached_exec_eye_mat.albedo_color = Color(0.0, 0.0, 0.0, 0.95)
	_cached_exec_eye_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	_cached_exec_jaw_mesh = BoxMesh.new()
	_cached_exec_jaw_mesh.size = Vector3(0.55, 0.14, 0.30)

	_cached_exec_jaw_mat = StandardMaterial3D.new()
	_cached_exec_jaw_mat.albedo_color = Color(0.6, 0.55, 0.5, 0.9)
	_cached_exec_jaw_mat.emission_enabled = true
	_cached_exec_jaw_mat.emission = Color(0.75, 0.55, 0.9, 0.3)
	_cached_exec_jaw_mat.emission_energy_multiplier = 1.5
	_cached_exec_jaw_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_cached_exec_jaw_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	_cached_exec_trail_mesh = SphereMesh.new()
	_cached_exec_trail_mesh.radius = 0.08

	_cached_exec_trail_grad = Gradient.new()
	_cached_exec_trail_grad.set_color(0, Color(0.7, 0.4, 0.95, 0.6))
	_cached_exec_trail_grad.add_point(0.5, Color(0.45, 0.25, 0.75, 0.35))
	_cached_exec_trail_grad.set_color(_cached_exec_trail_grad.get_point_count() - 1, Color(0.2, 0.1, 0.4, 0.0))

# Projectile.gd (v141.72 - CONE EMP & VECTOR RENDERING)
# Clase base para todos los proyectiles con soporte de colisión y efectos cónicos para EMP. 

@export var speed: float = 800.0
@export var damage: float = 10.0
@export var owner_id: String = ""
@export var type: String = "laser" # laser, missile, mine

var owner_type: String = "player"
var enemy_type: String = "1" 
var _ult_dmg_mult: float = 1.0
var velocity: Vector2 = Vector2.ZERO
var sprite: Sprite2D = null
var _has_hit: bool = false
var max_range: float = 0.0
var _start_pos: Vector2 = Vector2.ZERO
var target_id: String = "" 
var _target_node: Node2D = null
var _owner_node: Node2D = null
var _chain_visual: Line2D = null
var lifetime: float = 6.0 
var _current_lifetime: float = 0.0
var turn_speed: float = 2.5 
var is_homing: bool = false 
var orbit_target: Node2D = null 
var orbit_radius: float = 150.0
var orbit_speed: float = 2.0
var orbit_angle_offset: float = 0.0
var orbit_start_time: float = 0.0
var strike_id: String = "" 
var _start_time_stamp: float = 0.0
var _find_target_timer: float = 0.0
var world_root_3d: Node3D = null
var _orb_mesh: MeshInstance3D = null
var _is_setup: bool = false
var _melee_fireballs_3d: Array = []
var _melee_blade_positions_3d: Array = []
var _current_data: Dictionary = {}  # Almacena el payload completo para acceso posterior

# Referencias para animación y efectos de Mega Láser (v320: Hi-Fi Sci-Fi Plasma Beam)
var _laser_hit_3d: Node3D = null
var _laser_glow_mat: StandardMaterial3D = null
var _laser_beam_mat: StandardMaterial3D = null
var _laser_core_mat: StandardMaterial3D = null
var _laser_glow_mesh: MeshInstance3D = null
var _laser_beam_mesh: MeshInstance3D = null
var _laser_core_mesh: MeshInstance3D = null
var _laser_muzzle_flare: Node3D = null
var _laser_sparks_particles: GPUParticles3D = null
var _hook_chain_3d: MeshInstance3D = null
var _bomb_ground_marker: Node3D = null
var _bomb_radius: float = 150.0
var _target_ground_height: float = 0.06

# v410: Variables de polimorfia
var poly_duration: float = 4.0
var poly_can_move: bool = false
var poly_can_use_skills: bool = false

func _ready():
	add_to_group("projectiles")
	if not body_entered.is_connected(_on_body_entered):
		body_entered.connect(_on_body_entered)
	if not area_entered.is_connected(_on_area_entered):
		area_entered.connect(_on_area_entered)
	if not body_shape_entered.is_connected(_on_body_shape_entered):
		body_shape_entered.connect(_on_body_shape_entered)
	queue_redraw()

static func _disable_shadows_recursive(node: Node) -> void:
	if not is_instance_valid(node):
		return
	if node is GeometryInstance3D:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	for child in node.get_children():
		_disable_shadows_recursive(child)

func _safe_free_3d_node(node: Node) -> void:
	if not is_instance_valid(node):
		return
	if node is Node3D:
		node.visible = false
		_disable_shadows_recursive(node)
	var p = node.get_parent()
	if is_instance_valid(p):
		p.remove_child(node)
	node.queue_free()

func _safe_free_world_root_3d() -> void:
	if is_instance_valid(_laser_hit_3d):
		_laser_hit_3d.visible = false
		VFXSystem.recycle_vfx_to_pool(_laser_hit_3d)
		_laser_hit_3d = null
	if is_instance_valid(_bomb_ground_marker):
		_safe_free_3d_node(_bomb_ground_marker)
		_bomb_ground_marker = null
	if is_instance_valid(_hook_chain_3d):
		_safe_free_3d_node(_hook_chain_3d)
		_hook_chain_3d = null
	_cleanup_mastery_vfx()
	if is_instance_valid(world_root_3d):
		var wr = world_root_3d
		world_root_3d = null
		if wr.has_meta("pool_scene_path"):
			wr.visible = false
			_disable_shadows_recursive(wr)
			VFXSystem.recycle_vfx_to_pool(wr)
		else:
			_safe_free_3d_node(wr)

var _cached_map_node: Node = null
var _cached_entity_manager: Node = null

func _get_active_map() -> Node:
	if not is_instance_valid(_cached_map_node):
		_cached_map_node = get_tree().get_first_node_in_group("map")
	return _cached_map_node

func _exit_tree() -> void:
	_safe_free_world_root_3d()

func _process(_delta):
	# Sincronización visual 3D en cada frame para evitar desfase con las naves (Entity.gd)
	if is_instance_valid(world_root_3d):
		var active_map = _get_active_map()
		var s_factor = active_map.scale_factor if is_instance_valid(active_map) and "scale_factor" in active_map else 0.02
		var correction_z = active_map.correction_z if is_instance_valid(active_map) and "correction_z" in active_map else 1.41421356
		world_root_3d.position.x = global_position.x * s_factor
		world_root_3d.position.z = global_position.y * s_factor * correction_z
		
		if type == "mine" or type == "orbital_mine":
			if type == "orbital_mine":
				world_root_3d.position.y = 0.1
			else:
				var base_h = _owner_node.world_root_3d.position.y if is_instance_valid(_owner_node) and is_instance_valid(_owner_node.get("world_root_3d")) else 1.0
				var curr_d = global_position.distance_to(_start_pos)
				var prog = clamp(curr_d / max(max_range * 0.8, 1.0), 0.0, 1.0)
				world_root_3d.position.y = lerp(base_h, 0.1, prog)
		elif type != "electron" and type != "bomb":
			world_root_3d.position.y = _aim_height()

		var dir_2d = Vector2.RIGHT.rotated(rotation)
		var diff_3d = Vector3(dir_2d.x * s_factor, 0.0, dir_2d.y * s_factor * correction_z)
		var target_yaw_3d = atan2(-diff_3d.x, -diff_3d.z)

		if _is_mastered_ammo:
			_update_mastery_vfx(_delta, active_map, world_root_3d.position, target_yaw_3d)

		if type == "mega_laser":
			world_root_3d.rotation.y = target_yaw_3d
			
			# 1. Fluctuación y vibración dinámica del haz cilíndrico de plasma (v320)
			var time = Time.get_ticks_msec() / 1000.0
			var scale_pulse = 1.0 + sin(time * 45.0) * 0.14 + cos(time * 85.0) * 0.06
			var scale_pulse_core = 1.0 + cos(time * 65.0) * 0.20 + sin(time * 110.0) * 0.08
			var scale_pulse_glow = 1.0 + sin(time * 30.0) * 0.08
			
			if is_instance_valid(_laser_beam_mesh):
				_laser_beam_mesh.scale.x = scale_pulse
				_laser_beam_mesh.scale.z = scale_pulse
			if is_instance_valid(_laser_core_mesh):
				_laser_core_mesh.scale.x = scale_pulse_core
				_laser_core_mesh.scale.z = scale_pulse_core
			if is_instance_valid(_laser_glow_mesh):
				_laser_glow_mesh.scale.x = scale_pulse_glow
				_laser_glow_mesh.scale.z = scale_pulse_glow
				
			if is_instance_valid(_laser_muzzle_flare):
				var flare_pulse = 1.0 + sin(time * 50.0) * 0.18 + cos(time * 90.0) * 0.07
				_laser_muzzle_flare.scale = Vector3(flare_pulse, flare_pulse, flare_pulse)
				
			if is_instance_valid(_laser_glow_mat):
				_laser_glow_mat.emission_energy_multiplier = 3.0 + sin(time * 35.0) * 0.6
			if is_instance_valid(_laser_beam_mat):
				_laser_beam_mat.emission_energy_multiplier = 7.0 + cos(time * 50.0) * 2.0
			if is_instance_valid(_laser_core_mat):
				_laser_core_mat.emission_energy_multiplier = 14.0 + sin(time * 70.0) * 3.0
				
			# 2. Posicionamiento del Hit VFX en la punta del láser
			if is_instance_valid(_laser_hit_3d):
				var length = max_range if max_range > 0.0 else 1000.0
				var beam_len_3d = length * s_factor
				var forward = -world_root_3d.global_transform.basis.z.normalized()
				_laser_hit_3d.global_position = world_root_3d.global_position + forward * beam_len_3d
				_laser_hit_3d.global_position.y = world_root_3d.position.y + 0.1
		elif type != "electron" and type != "bomb":
			world_root_3d.rotation.y = target_yaw_3d

		if type == "hook" and is_instance_valid(_hook_chain_3d) and is_instance_valid(_owner_node):
			var sf = s_factor
			var cz = correction_z

			var owner_3d = Vector3(
				_owner_node.global_position.x * sf,
				_owner_node.world_root_3d.position.y if is_instance_valid(_owner_node.get("world_root_3d")) else 1.0,
				_owner_node.global_position.y * sf * cz
			)
			var hook_3d = world_root_3d.global_position
			var mid = (owner_3d + hook_3d) / 2.0
			var dist = owner_3d.distance_to(hook_3d)

			_hook_chain_3d.global_position = mid
			_hook_chain_3d.scale.y = max(dist, 0.01)
			if not mid.is_equal_approx(hook_3d):
				var dir = (hook_3d - mid).normalized()
				var up_vec = Vector3.UP
				if abs(dir.dot(Vector3.UP)) > 0.99:
					up_vec = Vector3.FORWARD
				_hook_chain_3d.look_at(hook_3d, up_vec)
			_hook_chain_3d.rotate_object_local(Vector3.RIGHT, PI / 2)



func setup(p_pos: Vector2, p_angle: float, p_data: Dictionary):
	global_position = p_pos
	rotation = p_angle
	_current_data = p_data  # Guardar datos completos para acceso posterior
	_cached_map_node = get_tree().get_first_node_in_group("map")
	type = p_data.get("bulletType", p_data.get("type", "laser"))
	owner_id = str(p_data.get("enemyId", p_data.get("id", p_data.get("senderId", p_data.get("entityId", "")))))
	owner_type = p_data.get("owner_type", "player")
	enemy_type = str(p_data.get("enemyType", "1"))
	
	var raw_speed = p_data.get("bulletSpeed")
	if raw_speed == null: raw_speed = p_data.get("speed")
	speed = _safe_float(raw_speed, speed)
	if speed <= 0 and (type == "missile" or type == "ice_missile"):
		speed = 450.0 
		
	max_range = _safe_float(p_data.get("range"), 600.0)
	target_id = str(p_data.get("targetId", ""))
	
	_find_target()
	
	lifetime = _safe_float(p_data.get("lifetimeMs"), 0.0) / 1000.0
	# Calcular lifetime desde range/speed si el servidor no lo envió
	if lifetime <= 0:
		if p_data.get("isOrbiting", false):
			lifetime = 10.0 # Darle tiempo suficiente para la fase de órbita y disparo
		elif speed > 0 and max_range > 0:
			lifetime = max_range / speed + 1.0
		else:
			lifetime = 3.0
	turn_speed = _safe_float(p_data.get("turnSpeed"), 2.5)
	is_homing = bool(p_data.get("isHoming", false))
	_bomb_radius = _safe_float(p_data.get("radius", p_data.get("explosionRadius", 150.0)), 150.0)
	if _bomb_radius <= 1.0:
		_bomb_radius = 150.0
	
	var world = get_tree().get_first_node_in_group("world_node")
	
	if p_data.get("isOrbiting", false):
		if is_instance_valid(world):
			var ent_node = world.get("entities_node")
			if ent_node:
				for e in ent_node.get_children():
					if str(e.get("entity_id")) == owner_id:
						orbit_target = e
						break
		orbit_radius = _safe_float(p_data.get("orbitRadius"), 150.0)
		orbit_speed = _safe_float(p_data.get("orbitSpeed"), 2.0)
		orbit_angle_offset = _safe_float(p_data.get("orbitAngleOffset"), 0.0)
		orbit_start_time = Time.get_ticks_msec() / 1000.0
	
	strike_id = str(p_data.get("strikeId", ""))
	if p_data.has("stunDuration"): set_meta("stunDuration", p_data.stunDuration)
	if p_data.has("duration"): set_meta("duration", p_data.duration)
	
	if type == "polymorph":
		poly_duration = _safe_float(p_data.get("polyDuration", 4000), 4000) / 1000.0
		poly_can_move = bool(p_data.get("canMove", false))
		poly_can_use_skills = bool(p_data.get("canUseSkills", false))
	
	var raw_dmg = p_data.get("damageBoost")
	if raw_dmg == null: raw_dmg = p_data.get("damage")
	damage = _safe_float(raw_dmg, damage)
	_ult_dmg_mult = _safe_float(p_data.get("ultDmgMult", 1.0), 1.0)
	_start_pos = p_pos
	_start_time_stamp = Time.get_ticks_msec() / 1000.0
	if type == "melee":
		lifetime = 0.85 # 0.35s de convergencia circular + 0.5s de permanencia/desvanecimiento
	
	if type == "mega_laser":
		velocity = Vector2.ZERO
		speed = 0.0
	else:
		velocity = Vector2.RIGHT.rotated(p_angle) * speed

	if type == "melee":
		var shape_izq = CollisionShape2D.new()
		var circle_izq = CircleShape2D.new()
		circle_izq.radius = 18.0
		shape_izq.shape = circle_izq
		shape_izq.name = "ColSierIzqu"
		add_child(shape_izq)
		
		var shape_der = CollisionShape2D.new()
		var circle_der = CircleShape2D.new()
		circle_der.radius = 18.0
		shape_der.shape = circle_der
		shape_der.name = "ColSierDere"
		add_child(shape_der)
		
		var shape_tras_izq = CollisionShape2D.new()
		var circle_tras_izq = CircleShape2D.new()
		circle_tras_izq.radius = 18.0
		shape_tras_izq.shape = circle_tras_izq
		shape_tras_izq.name = "ColSierTrasIzqu"
		add_child(shape_tras_izq)
		
		var shape_tras_der = CollisionShape2D.new()
		var circle_tras_der = CircleShape2D.new()
		circle_tras_der.radius = 18.0
		shape_tras_der.shape = circle_tras_der
		shape_tras_der.name = "ColSierTrasDere"
		add_child(shape_tras_der)
	else:
		var shape = CollisionShape2D.new()
		if type == "mega_laser":
			var rect = RectangleShape2D.new()
			shape.shape = rect
		else:
			var circle = CircleShape2D.new()
			if type == "spin_ring":
				circle.radius = 35.0 
			elif type == "emp":
				circle.radius = 30.0 # Ancho de 60px
			else:
				circle.radius = 20.0 
			shape.shape = circle
		add_child(shape)
	
	collision_layer = 0
	
	if is_instance_valid(world):
		var ent_node = world.get("entities_node")
		if ent_node:
			for e in ent_node.get_children():
				if str(e.get("entity_id")) == owner_id:
					_owner_node = e
					break
	
	if type == "hook":
		_chain_visual = Line2D.new()
		_chain_visual.width = 2.0
		_chain_visual.default_color = Color(0.6, 0.6, 0.6, 0.6)
		_chain_visual.z_index = -1
		_chain_visual.top_level = true
		add_child(_chain_visual)

	if owner_type == "player" or owner_type == "remote":
		collision_mask = 1 | 2  # Jugadores detectan layer 1 (player/obstáculos) y layer 2 (enemigos)
	else:
		collision_mask = 1 | 2  # Enemigos también detectan otros enemigos (para despertar, sin hacer daño)
		
	if type == "spin_ring":
		var map_node = get_tree().get_first_node_in_group("map")
		if is_instance_valid(map_node) and map_node.get("sub_viewport") != null:
			var target_vp = map_node.sub_viewport
			world_root_3d = Node3D.new()
			world_root_3d.name = "Orb3D_" + str(get_instance_id())
			target_vp.add_child(world_root_3d)
			
			_orb_mesh = MeshInstance3D.new()
			var sphere_mesh = SphereMesh.new()
			sphere_mesh.radius = 0.45
			sphere_mesh.height = 0.9
			_orb_mesh.mesh = sphere_mesh
			
			var mat = StandardMaterial3D.new()
			mat.albedo_color = Color(0.9, 0.2, 1.0) 
			mat.emission_enabled = true
			mat.emission = Color(0.9, 0.2, 1.0)
			mat.emission_energy_multiplier = 3.0
			_orb_mesh.material_override = mat
			world_root_3d.add_child(_orb_mesh)
			
			world_root_3d.scale = Vector3.ZERO
			create_tween().tween_property(world_root_3d, "scale", Vector3.ONE, 0.15).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			
		tree_exiting.connect(_safe_free_world_root_3d)
		
	# Spawn 3D anticipation aura for heal projectiles
	if type == "heal":
		var map_node = get_tree().get_first_node_in_group("map")
		if is_instance_valid(map_node) and map_node.get("sub_viewport") != null:
			var target_vp = map_node.sub_viewport
			if VFX_Anticipation_wave_digital_scene:
				var antic = VFXSystem.get_vfx_from_pool(VFX_Anticipation_wave_digital_scene)
				antic.name = "HealAntic3D_" + str(get_instance_id())
				target_vp.add_child(antic)
				
				# Calcular posición desplazada hacia atrás de la nave (según la rotación de disparo)
				var offset_dist = 50.0 # Desplazar 50px hacia atrás
				var offset_pos = p_pos - Vector2.RIGHT.rotated(p_angle) * offset_dist
				
				# Posicionarlo a la altura correcta
				var s_factor = 0.02
				var correction_z = map_node.correction_z if is_instance_valid(map_node) and "correction_z" in map_node else 1.41421356
				antic.position.x = offset_pos.x * s_factor
				antic.position.z = offset_pos.y * s_factor * correction_z
				# Elevarlo un poco en Y para que se alinee con el chasis de la nave y no quede en el suelo
				antic.position.y = (_owner_node.world_root_3d.position.y + 0.2) if is_instance_valid(_owner_node) and is_instance_valid(_owner_node.get("world_root_3d")) else 1.2
				antic.scale = Vector3(1.2, 1.2, 1.2)
				
				# Sincronizar la rotación del aura 3D con la dirección del disparo
				antic.rotation.y = -p_angle - PI/2.0
				
				# Auto-liberar al terminar la animación
				var anim = antic.get_node_or_null("AnimationPlayer")
				if anim:
					anim.play("Init")
					anim.animation_finished.connect(func(_a): VFXSystem.recycle_vfx_to_pool(antic), CONNECT_ONE_SHOT)
				else:
					var tw = antic.create_tween()
					tw.tween_interval(1.0)
					tw.tween_callback(func(): VFXSystem.recycle_vfx_to_pool(antic))

	# Spawn 3D anticipation aura for emp (hadouken) projectiles
	if type == "emp":
		var map_node = get_tree().get_first_node_in_group("map")
		if is_instance_valid(map_node) and map_node.get("sub_viewport") != null:
			var target_vp = map_node.sub_viewport
			if VFX_Anticipation_hadouken_scene:
				var antic = VFXSystem.get_vfx_from_pool(VFX_Anticipation_hadouken_scene)
				antic.name = "HadoukenAntic3D_" + str(get_instance_id())
				target_vp.add_child(antic)
				
				# Calcular posición desplazada hacia atrás de la nave (según la rotación de disparo)
				var offset_dist = 50.0
				var offset_pos = p_pos - Vector2.RIGHT.rotated(p_angle) * offset_dist
				
				# Posicionarlo a la altura correcta
				var s_factor = 0.02
				var correction_z = map_node.correction_z if is_instance_valid(map_node) and "correction_z" in map_node else 1.41421356
				antic.position.x = offset_pos.x * s_factor
				antic.position.z = offset_pos.y * s_factor * correction_z
				# Elevarlo un poco en Y para que se alinee con el chasis de la nave y no quede en el suelo
				antic.position.y = (_owner_node.world_root_3d.position.y + 0.2) if is_instance_valid(_owner_node) and is_instance_valid(_owner_node.get("world_root_3d")) else 1.2
				antic.scale = Vector3(1.2, 1.2, 1.2)
				
				# Sincronizar la rotación del aura 3D con la dirección del disparo
				antic.rotation.y = -p_angle - PI/2.0
				
				# Auto-liberar al terminar la animación
				var anim = antic.get_node_or_null("AnimationPlayer")
				if anim:
					anim.play("Init")
					anim.animation_finished.connect(func(_a): VFXSystem.recycle_vfx_to_pool(antic), CONNECT_ONE_SHOT)
				else:
					var tw = antic.create_tween()
					tw.tween_interval(1.0)
					tw.tween_callback(func(): VFXSystem.recycle_vfx_to_pool(antic))

	_setup_visual_sprite()
	_try_apply_ammo_mastery_vfx()
	_is_setup = true
	queue_redraw()

func _setup_visual_sprite():
	if type == "spin_ring": return
	if is_instance_valid(sprite): sprite.queue_free()
	
	# Efecto 3D de proyectil EMP (Hadouken)
	if type == "emp":
		var map_node = get_tree().get_first_node_in_group("map")
		if is_instance_valid(map_node) and map_node.get("sub_viewport") != null:
			var target_vp = map_node.sub_viewport
			if VFX_Hadouken_scene:
				world_root_3d = VFXSystem.get_vfx_from_pool(VFX_Hadouken_scene)
				if is_instance_valid(world_root_3d):
					world_root_3d.name = "HadoukenProj3D_" + str(get_instance_id())
					_disable_shadows_recursive(world_root_3d)
					target_vp.add_child(world_root_3d)
					
					# Escala 3D óptima (reducida para mejor proporción)
					world_root_3d.scale = Vector3(0.85, 0.85, 0.85)
					
					tree_exiting.connect(_safe_free_world_root_3d)
					
					sprite = null
					return
		
	# Efecto 3D de bola de fuego giratoria para Melee (Fire Ball Type B en cada cuchilla)
	if type == "melee":
		sprite = null
		var map_node = get_tree().get_first_node_in_group("map")
		if is_instance_valid(map_node) and map_node.get("sub_viewport") != null:
			var target_vp = map_node.sub_viewport
			if VFX_Fire_ball_type_B_scene:
				_melee_fireballs_3d = []
				_melee_blade_positions_3d = []
				for i in range(4):
					var fb = VFXSystem.get_vfx_from_pool(VFX_Fire_ball_type_B_scene)
					if is_instance_valid(fb):
						fb.name = "MeleeFB3D_" + str(get_instance_id()) + "_" + str(i)
						_disable_shadows_recursive(fb)
						fb.scale = Vector3(0.8, 0.8, 0.8)
						# Rotar la estela estática 180° en Y desde su basis original (sin acumular al reciclar del pool)
						var trail1 = fb.get_node_or_null("Trail1_static")
						if trail1:
							if not trail1.has_meta("_orig_trail1_basis"):
								trail1.set_meta("_orig_trail1_basis", trail1.transform.basis)
							var orig_b: Basis = trail1.get_meta("_orig_trail1_basis")
							trail1.transform = Transform3D(orig_b * Basis.from_euler(Vector3(0, PI, 0)), trail1.transform.origin)
						# Activar la estela dinámica (viene invisible en la escena)
						var trail2 = fb.get_node_or_null("Trail2_dynamic")
						if trail2:
							trail2.visible = true
						target_vp.add_child(fb)
						_melee_fireballs_3d.append(fb)
						_melee_blade_positions_3d.append(Vector3.ZERO)
				tree_exiting.connect(func():
					for fb in _melee_fireballs_3d:
						if is_instance_valid(fb):
							fb.visible = false
							_disable_shadows_recursive(fb)
							VFXSystem.recycle_vfx_to_pool(fb)
					_melee_fireballs_3d.clear()
				)
		return
		
	# Efecto 3D de proyectil curativo (glowing green cube)
	if type == "heal":
		var map_node = get_tree().get_first_node_in_group("map")
		if is_instance_valid(map_node) and map_node.get("sub_viewport") != null:
			var target_vp = map_node.sub_viewport
			if VFX_Cube_projectile_scene:
				world_root_3d = VFXSystem.get_vfx_from_pool(VFX_Cube_projectile_scene)
				if is_instance_valid(world_root_3d):
					world_root_3d.name = "HealProj3D_" + str(get_instance_id())
					_disable_shadows_recursive(world_root_3d)
					target_vp.add_child(world_root_3d)
					
					# Escala 3D óptima
					world_root_3d.scale = Vector3(1.5, 1.5, 1.5)
					
					tree_exiting.connect(_safe_free_world_root_3d)
					
					sprite = null
					return
		
	# Modelo 3D para Siphon usando escena VFX pool
	if type == "siphon":
		sprite = null
		var map_node = get_tree().get_first_node_in_group("map")
		if is_instance_valid(map_node) and map_node.get("sub_viewport") != null:
			var target_vp = map_node.sub_viewport
			if VFX_Siphon_projectile_scene:
				world_root_3d = VFXSystem.get_vfx_from_pool(VFX_Siphon_projectile_scene)
				if is_instance_valid(world_root_3d):
					world_root_3d.name = "SiphonProj3D_" + str(get_instance_id())
					_disable_shadows_recursive(world_root_3d)
					target_vp.add_child(world_root_3d)
					
					world_root_3d.scale = Vector3(0.6, 0.6, 0.6)
					
					tree_exiting.connect(_safe_free_world_root_3d)
					
					return
		# Fallback a 2D si 3D falla

	# Efecto 3D de proyectil Láser (cubo rojo con estela) - v530.5 fix visibilidad (horizontal + fallback)
	if type == "laser":
		var map_node = get_tree().get_first_node_in_group("map")
		if is_instance_valid(map_node) and map_node.get("sub_viewport") != null:
			var target_vp = map_node.sub_viewport
			if VFX_Laser_projectile_scene:
				world_root_3d = VFXSystem.get_vfx_from_pool(VFX_Laser_projectile_scene)
				if is_instance_valid(world_root_3d):
					world_root_3d.name = "LaserProj3D_" + str(get_instance_id())
					_disable_shadows_recursive(world_root_3d)
					target_vp.add_child(world_root_3d)
					
					world_root_3d.scale = Vector3(0.425, 0.425, 0.425)
					
					tree_exiting.connect(_safe_free_world_root_3d)
					
					sprite = null
					return

	# Efecto 3D de proyectil de fuego (Fire Strike) para misiles
	if type == "missile" or type == "ice_missile":
		var map_node = get_tree().get_first_node_in_group("map")
		if is_instance_valid(map_node) and map_node.get("sub_viewport") != null:
			var target_vp = map_node.sub_viewport
			if VFX_Fire_strike_scene:
				world_root_3d = VFXSystem.get_vfx_from_pool(VFX_Fire_strike_scene)
				if is_instance_valid(world_root_3d):
					world_root_3d.name = "MissileProj3D_" + str(get_instance_id())
					_disable_shadows_recursive(world_root_3d)
					target_vp.add_child(world_root_3d)
					
					world_root_3d.scale = Vector3(0.75, 0.75, 0.75)
					
					tree_exiting.connect(_safe_free_world_root_3d)
					
					# Tinte azul para misiles de hielo
					if type == "ice_missile":
						var mesh = world_root_3d.get_node_or_null("MeshInstance3D")
						if mesh and mesh.material_override:
							var mat = mesh.material_override.duplicate()
							mat.albedo_color = Color(0.4, 0.7, 2.0)
							mesh.material_override = mat
						
						sprite = null
						return

	if type == "mine":
		var map_node = get_tree().get_first_node_in_group("map")
		if is_instance_valid(map_node) and map_node.get("sub_viewport") != null:
			var target_vp = map_node.sub_viewport
			_ensure_projectile_static_cache()
			world_root_3d = Node3D.new()
			world_root_3d.name = "Mine3D_" + str(get_instance_id())
			target_vp.add_child(world_root_3d)

			var core = MeshInstance3D.new()
			core.mesh = _cached_mine_core_mesh
			core.material_override = _cached_mine_core_mat
			world_root_3d.add_child(core)

			var ring = MeshInstance3D.new()
			ring.mesh = _cached_mine_ring_mesh
			ring.material_override = _cached_mine_ring_mat
			world_root_3d.add_child(ring)

			var light = OmniLight3D.new()
			light.light_color = Color(1.0, 0.15, 0.05)
			light.light_energy = 3.0
			light.omni_range = 6.0
			world_root_3d.add_child(light)

			tree_exiting.connect(_safe_free_world_root_3d)

			sprite = null
			return

	if type == "orbital_mine":
		var map_node = get_tree().get_first_node_in_group("map")
		if is_instance_valid(map_node) and map_node.get("sub_viewport") != null:
			var target_vp = map_node.sub_viewport
			_ensure_projectile_static_cache()
			world_root_3d = Node3D.new()
			world_root_3d.name = "OrbMine3D_" + str(get_instance_id())
			target_vp.add_child(world_root_3d)

			var core = MeshInstance3D.new()
			core.mesh = _cached_orb_mine_core_mesh
			core.material_override = _cached_orb_mine_core_mat
			world_root_3d.add_child(core)

			var ring = MeshInstance3D.new()
			ring.mesh = _cached_orb_mine_ring_mesh
			ring.material_override = _cached_orb_mine_ring_mat
			ring.rotation.x = PI / 2
			world_root_3d.add_child(ring)

			var light = OmniLight3D.new()
			light.light_color = Color(0.15, 0.6, 1.0)
			light.light_energy = 2.5
			light.omni_range = 5.0
			world_root_3d.add_child(light)

			tree_exiting.connect(_safe_free_world_root_3d)

			sprite = null
			return

	if type == "hook":
		var map_node = get_tree().get_first_node_in_group("map")
		if is_instance_valid(map_node) and map_node.get("sub_viewport") != null:
			var target_vp = map_node.sub_viewport
			var _s_factor = map_node.scale_factor if "scale_factor" in map_node else 0.02
			_ensure_projectile_static_cache()
			world_root_3d = Node3D.new()
			world_root_3d.name = "Hook3D_" + str(get_instance_id())
			target_vp.add_child(world_root_3d)

			var harpoon_len = 1.0
			var half_len = harpoon_len / 2.0

			var shaft = MeshInstance3D.new()
			shaft.mesh = _cached_hook_shaft_mesh
			shaft.rotation.x = PI / 2
			shaft.position.z = -half_len
			shaft.material_override = _cached_hook_shaft_mat
			world_root_3d.add_child(shaft)

			var tip = MeshInstance3D.new()
			tip.mesh = _cached_hook_tip_mesh
			tip.rotation.x = PI / 2
			tip.position.z = -harpoon_len
			tip.material_override = _cached_hook_tip_mat
			world_root_3d.add_child(tip)

			for i in range(3):
				var ring = MeshInstance3D.new()
				ring.mesh = _cached_hook_ring_mesh
				ring.position.z = -0.65 + i * 0.25
				ring.material_override = _cached_hook_ring_mat
				world_root_3d.add_child(ring)

			var orb = MeshInstance3D.new()
			orb.mesh = _cached_hook_orb_mesh
			orb.position.z = 0.05
			orb.material_override = _cached_hook_orb_mat
			world_root_3d.add_child(orb)

			var light = OmniLight3D.new()
			light.light_color = Color(0.0, 0.8, 1.0)
			light.light_energy = 5.0
			light.omni_range = 4.0
			world_root_3d.add_child(light)

			_hook_chain_3d = MeshInstance3D.new()
			_hook_chain_3d.mesh = _cached_hook_chain_mesh
			_hook_chain_3d.material_override = _cached_hook_chain_mat
			target_vp.add_child(_hook_chain_3d)

			tree_exiting.connect(_safe_free_world_root_3d)

			sprite = null
			return

	# v325.2 / v535: Efecto 3D de proyectil de Miedo (Calavera Espectral dentro de Esfera de Terror)
	if type == "fear":
		var map_node = get_tree().get_first_node_in_group("map")
		if is_instance_valid(map_node) and map_node.get("sub_viewport") != null:
			var target_vp = map_node.sub_viewport
			_ensure_projectile_static_cache()
			world_root_3d = Node3D.new()
			world_root_3d.name = "FearProj3D_" + str(get_instance_id())
			target_vp.add_child(world_root_3d)

			# Cráneo oscuro metálico (levemente achatado en pómulos)
			var core = MeshInstance3D.new()
			core.mesh = _cached_fear_core_mesh
			core.material_override = _cached_fear_core_mat
			core.position = Vector3(0.0, 0.08, 0.0)
			core.scale = Vector3(1.0, 1.04, 1.08)
			world_root_3d.add_child(core)

			# Mandíbula espectral inferior
			var jaw = MeshInstance3D.new()
			jaw.mesh = _cached_fear_jaw_mesh
			jaw.material_override = _cached_fear_core_mat
			jaw.position = Vector3(0.0, -0.22, -0.05)
			world_root_3d.add_child(jaw)

			# Ojos rasgados brillantes fucsia-púrpura (mirando hacia el frente -Z)
			for side in [-1, 1]:
				var eye = MeshInstance3D.new()
				eye.mesh = _cached_fear_eye_mesh
				eye.material_override = _cached_fear_eye_mat
				eye.position = Vector3(0.13 * side, 0.08, -0.29)
				eye.scale = Vector3(1.15, 0.72, 0.7)
				eye.rotation.z = -0.25 * side
				world_root_3d.add_child(eye)

			# Fosa nasal brillante sutil
			var nose = MeshInstance3D.new()
			nose.mesh = _cached_fear_tooth_mesh
			nose.material_override = _cached_fear_tooth_mat
			nose.position = Vector3(0.0, -0.04, -0.32)
			nose.scale = Vector3(0.75, 0.85, 0.7)
			world_root_3d.add_child(nose)

			# 3 dientes espectrales brillantes en la mandíbula
			for t_idx in [-1, 0, 1]:
				var tooth = MeshInstance3D.new()
				tooth.mesh = _cached_fear_tooth_mesh
				tooth.material_override = _cached_fear_tooth_mat
				tooth.position = Vector3(0.095 * t_idx, -0.22, -0.21)
				world_root_3d.add_child(tooth)

			# Esfera de brillo púrpura mágica externa
			var glow = MeshInstance3D.new()
			glow.mesh = _cached_fear_glow_mesh
			glow.material_override = _cached_fear_glow_mat
			world_root_3d.add_child(glow)

			# Luz omni de ambiente púrpura
			var light = OmniLight3D.new()
			light.light_color = Color(0.85, 0.12, 0.95)
			light.light_energy = 4.0
			light.omni_range = 5.5
			world_root_3d.add_child(light)

			tree_exiting.connect(_safe_free_world_root_3d)

			sprite = null
			return

	if type == "electron" or type == "bomb":
		var map_node = get_tree().get_first_node_in_group("map")
		if is_instance_valid(map_node) and map_node.get("sub_viewport") != null:
			var target_vp = map_node.sub_viewport
			var s_factor = map_node.scale_factor if "scale_factor" in map_node else 0.02
			var correction_z = map_node.correction_z if "correction_z" in map_node else 1.41421356

			_ensure_projectile_static_cache()
			world_root_3d = Node3D.new()
			world_root_3d.name = "Bomb3D_" + str(get_instance_id())
			world_root_3d.position = Vector3(global_position.x * s_factor, _aim_height(), global_position.y * s_factor * correction_z)
			target_vp.add_child(world_root_3d)

			var body = MeshInstance3D.new()
			body.mesh = _cached_electron_body_mesh
			body.material_override = _cached_electron_body_mat
			world_root_3d.add_child(body)

			var glow = MeshInstance3D.new()
			glow.mesh = _cached_electron_glow_mesh
			glow.material_override = _cached_electron_glow_mat
			world_root_3d.add_child(glow)

			var fuse = MeshInstance3D.new()
			fuse.mesh = _cached_electron_fuse_mesh
			fuse.position.y = 1.0
			fuse.material_override = _cached_electron_fuse_mat
			world_root_3d.add_child(fuse)

			var spark = MeshInstance3D.new()
			spark.mesh = _cached_electron_spark_mesh
			spark.material_override = _cached_electron_spark_mat
			spark.position.y = 0.65
			world_root_3d.add_child(spark)

			var sparks_node = Node3D.new()
			sparks_node.name = "Sparks3D"
			world_root_3d.add_child(sparks_node)
			for i in range(3):
				var s = MeshInstance3D.new()
				s.mesh = _cached_electron_subspark_mesh
				s.material_override = _cached_electron_subspark_mat
				sparks_node.add_child(s)

			var light = OmniLight3D.new()
			light.light_color = Color(1.0, 0.4, 0.0)
			light.light_energy = 4.0
			light.omni_range = 6.0
			world_root_3d.add_child(light)

			var target_2d = _start_pos + Vector2(cos(rotation), sin(rotation)) * max_range
			var exp_radius = _bomb_radius
			var r3d_bomb = exp_radius * s_factor
			_target_ground_height = _aim_height()
			var marker_pos = Vector3(target_2d.x * s_factor, _aim_height() + 0.02, target_2d.y * s_factor * correction_z)
			_bomb_ground_marker = Node3D.new()
			_bomb_ground_marker.name = "BombMarker_" + str(get_instance_id())
			_bomb_ground_marker.position = marker_pos
			_bomb_ground_marker.scale = Vector3(1.0, 1.0, correction_z)
			target_vp.add_child(_bomb_ground_marker)

			var marker_ring = MeshInstance3D.new()
			var m_ring = TorusMesh.new()
			m_ring.inner_radius = r3d_bomb * 0.92
			m_ring.outer_radius = r3d_bomb
			marker_ring.mesh = m_ring
			marker_ring.material_override = _cached_bomb_marker_mat
			marker_ring.position.y = 0.02
			_bomb_ground_marker.add_child(marker_ring)

			var marker_fill = MeshInstance3D.new()
			var m_fill: Mesh = CylinderMesh.new()
			m_fill.top_radius = r3d_bomb * 0.88
			m_fill.bottom_radius = r3d_bomb * 0.88
			m_fill.height = 0.01
			var used_conforming = false
			if is_instance_valid(map_node) and is_instance_valid(map_node.get("terrain_node")):
				var em_node2 = get_tree().get_first_node_in_group("world_node")
				if em_node2 and em_node2.has_node("EntityManager"):
					var mgr2 = em_node2.get_node("EntityManager")
					if mgr2 and mgr2.has_method("_make_circle_disc_conforming"):
						m_fill = mgr2._make_circle_disc_conforming(target_2d, exp_radius * 0.88, map_node)
						used_conforming = true
			marker_fill.mesh = m_fill
			marker_fill.material_override = _cached_bomb_marker_fill_mat
			if used_conforming:
				marker_fill.scale = Vector3(1.0, 1.0, 1.0 / correction_z)
			_bomb_ground_marker.add_child(marker_fill)

			tree_exiting.connect(_safe_free_world_root_3d)

			sprite = null
			return

	if type == "shield_steal":
		var map_node = get_tree().get_first_node_in_group("map")
		if is_instance_valid(map_node) and map_node.get("sub_viewport") != null:
			var target_vp = map_node.sub_viewport
			_ensure_projectile_static_cache()
			world_root_3d = Node3D.new()
			world_root_3d.name = "ShieldSteal3D_" + str(get_instance_id())
			target_vp.add_child(world_root_3d)

			# Orbe celeste (núcleo de energía)
			var core = MeshInstance3D.new()
			core.mesh = _cached_shield_steal_core_mesh
			core.material_override = _cached_shield_steal_core_mat
			world_root_3d.add_child(core)

			# Anillo de escudo giratorio
			var ring = MeshInstance3D.new()
			ring.mesh = _cached_shield_steal_ring_mesh
			ring.material_override = _cached_shield_steal_ring_mat
			ring.rotation.x = PI / 2
			world_root_3d.add_child(ring)

			var light = OmniLight3D.new()
			light.light_color = Color(0.3, 0.8, 1.0)
			light.light_energy = 2.5
			light.omni_range = 5.0
			world_root_3d.add_child(light)

			tree_exiting.connect(_safe_free_world_root_3d)

			sprite = null
			return

	if type == "life_steal":
		var map_node = get_tree().get_first_node_in_group("map")
		if is_instance_valid(map_node) and map_node.get("sub_viewport") != null:
			var target_vp = map_node.sub_viewport
			_ensure_projectile_static_cache()
			world_root_3d = Node3D.new()
			world_root_3d.name = "LifeSteal3D_" + str(get_instance_id())
			target_vp.add_child(world_root_3d)

			# Orbe verde (núcleo de energía vital)
			var core = MeshInstance3D.new()
			core.mesh = _cached_life_steal_core_mesh
			core.material_override = _cached_life_steal_core_mat
			world_root_3d.add_child(core)

			# Anillo de vida giratorio
			var ring = MeshInstance3D.new()
			ring.mesh = _cached_life_steal_ring_mesh
			ring.material_override = _cached_life_steal_ring_mat
			ring.rotation.x = PI / 2
			world_root_3d.add_child(ring)

			var light = OmniLight3D.new()
			light.light_color = Color(0.3, 1.0, 0.4)
			light.light_energy = 2.5
			light.omni_range = 5.0
			world_root_3d.add_child(light)

			tree_exiting.connect(_safe_free_world_root_3d)

			sprite = null
			return

	if type == "polymorph":
		# Cubito 3D como proyectil polimórfico
		var map_node = get_tree().get_first_node_in_group("map")
		if is_instance_valid(map_node) and map_node.get("sub_viewport") != null:
			var target_vp = map_node.sub_viewport
			_ensure_projectile_static_cache()
			world_root_3d = Node3D.new()
			world_root_3d.name = "PolymorphCube3D_" + str(get_instance_id())
			target_vp.add_child(world_root_3d)
			
			# Usar cubo en caché
			_orb_mesh = MeshInstance3D.new()
			_orb_mesh.mesh = _cached_poly_mesh
			_orb_mesh.material_override = _cached_poly_mat
			world_root_3d.add_child(_orb_mesh)
			
			# Luz puntual
			var light = OmniLight3D.new()
			light.light_color = Color(0.2, 0.8, 1.0)
			light.light_energy = 2.0
			light.omni_range = 5.0
			world_root_3d.add_child(light)
			
			# Rotación continua del cubo
			var tw = create_tween().set_loops()
			tw.tween_property(world_root_3d, "rotation_degrees", Vector3(0, 360, 0), 1.5).set_trans(Tween.TRANS_LINEAR)
			
			tree_exiting.connect(_safe_free_world_root_3d)
		
		sprite = null
		return

	# v413: Calavera Ejecutora (Execution / Instant Kill)
	# Skull 3D con estela estilo proyectil curativo + luz + homing (point & click).
	if type == "execution":
		var map_node = get_tree().get_first_node_in_group("map")
		if is_instance_valid(map_node) and map_node.get("sub_viewport") != null:
			var target_vp = map_node.sub_viewport
			_ensure_projectile_static_cache()
			world_root_3d = Node3D.new()
			world_root_3d.name = "ExecutionSkull3D_" + str(get_instance_id())
			target_vp.add_child(world_root_3d)

			world_root_3d.scale = Vector3(0.55, 0.55, 0.55)

			tree_exiting.connect(_safe_free_world_root_3d)

			# --- Cráneo (esfera hueso) ---
			var cranium = MeshInstance3D.new()
			cranium.mesh = _cached_exec_cranium_mesh
			cranium.material_override = _cached_exec_bone_mat
			world_root_3d.add_child(cranium)

			# --- Ojos vacíos (dos esferas negras hundidas) ---
			for side in [-1, 1]:
				var eye = MeshInstance3D.new()
				eye.mesh = _cached_exec_eye_mesh
				eye.material_override = _cached_exec_eye_mat
				eye.position = Vector3(0.11 * side, 0.03, 0.22)
				cranium.add_child(eye)

			# --- Mandíbula inferior ---
			var jaw = MeshInstance3D.new()
			jaw.mesh = _cached_exec_jaw_mesh
			jaw.material_override = _cached_exec_jaw_mat
			jaw.position = Vector3(0.0, -0.3, 0.0)
			world_root_3d.add_child(jaw)

			# --- Luz puntual violeta ---
			var light = OmniLight3D.new()
			light.light_color = Color(0.65, 0.45, 0.95)
			light.light_energy = 2.0
			light.omni_range = 4.0
			world_root_3d.add_child(light)

			# --- Estela de partículas (estilo proyectil curativo) ---
			var trail = CPUParticles3D.new()
			trail.one_shot = false
			trail.lifetime = 0.45
			trail.preprocess = 0.2
			trail.amount = 5
			trail.speed_scale = 1.0
			trail.explosiveness = 0.0
			trail.lifetime_randomness = 0.3
			trail.direction = Vector3.BACK
			trail.spread = 25.0
			trail.gravity = Vector3.ZERO
			trail.initial_velocity_min = 0.4
			trail.initial_velocity_max = 1.8
			trail.scale_amount_min = 0.18
			trail.scale_amount_max = 0.32
			trail.color = Color(0.6, 0.35, 0.95, 0.55)
			trail.color_ramp = _cached_exec_trail_grad
			trail.mesh = _cached_exec_trail_mesh
			world_root_3d.add_child(trail)

			sprite = null
			return
	var path = ""
	match type:
		"laser": path = "res://assets/Municiones/Lasers/Laser1/Laser1.png"
		"missile", "ice_missile": path = "res://assets/Municiones/Misiles/Misil1/Misil1.png"
		"mine": path = "res://assets/Municiones/Minas/Mina1/Mina1.png"
		"orbital_mine": path = "res://assets/Municiones/Minas/Mina3/Mina3.png"
		"hook": 
			path = "res://assets/Municiones/Minas/Mina2/Mina2.png"
			modulate = Color(0, 1, 1) 
		"siphon": path = "res://assets/Municiones/Siphon/Siphon1/Siphon1.png"
		"shield_steal": 
			path = "res://assets/Municiones/Siphon/Siphon1/Siphon1.png"
			modulate = Color(0.3, 0.85, 1.0)
		"life_steal": 
			path = "res://assets/Municiones/Siphon/Siphon1/Siphon1.png"
			modulate = Color(0.3, 1.0, 0.4)
		"emp": path = "res://assets/Municiones/Iconos/emp/Emp.png"
		"electron", "bomb": path = "res://assets/Municiones/Iconos/electron/Electron.png"
		"melee": path = "res://assets/Municiones/Iconos/melee/Melee.png"
		"heal": path = "res://assets/Municiones/Iconos/heal/Heal.png"
		"mega_laser":
			var length = max_range if max_range > 0.0 else 1000.0
			var beam_w = _safe_float(_current_data.get("beamWidth"), 40.0)

			for child in get_children():
				if child is CollisionShape2D and child.shape is RectangleShape2D:
					child.shape.size = Vector2(length, beam_w)
					child.position.x = child.shape.size.x / 2.0

			var map_node = get_tree().get_first_node_in_group("map")
			if is_instance_valid(map_node) and map_node.get("sub_viewport") != null:
				var target_vp = map_node.sub_viewport
				var s_factor = map_node.scale_factor if "scale_factor" in map_node else 0.02

				world_root_3d = Node3D.new()
				world_root_3d.name = "MegaLaser3D_" + str(get_instance_id())
				target_vp.add_child(world_root_3d)

				var beam_len_3d = length * s_factor
				var half_len = beam_len_3d / 2.0
				var w3d = beam_w * s_factor

				_ensure_mega_laser_static_cache()

				# 1. Capa Exterior: Corona/Halo Suave de Plasma (CylinderMesh)
				var glow = MeshInstance3D.new()
				var glow_cyl = CylinderMesh.new()
				glow_cyl.top_radius = w3d * 1.15
				glow_cyl.bottom_radius = w3d * 1.15
				glow_cyl.height = beam_len_3d
				glow_cyl.radial_segments = 24
				glow_cyl.rings = 0
				glow_cyl.cap_top = false
				glow_cyl.cap_bottom = false
				glow.mesh = glow_cyl
				glow.material_override = _ml_glow_mat
				glow.position = Vector3(0, 0.2, -half_len)
				glow.rotation_degrees = Vector3(90, 0, 0)
				world_root_3d.add_child(glow)
				
				_laser_glow_mesh = glow
				_laser_glow_mat = _ml_glow_mat

				# 2. Capa Intermedia: Haz Principal de Plasma Denso (CylinderMesh)
				var beam_mesh = MeshInstance3D.new()
				var beam_cyl = CylinderMesh.new()
				beam_cyl.top_radius = w3d * 0.48
				beam_cyl.bottom_radius = w3d * 0.48
				beam_cyl.height = beam_len_3d
				beam_cyl.radial_segments = 28
				beam_cyl.rings = 0
				beam_cyl.cap_top = false
				beam_cyl.cap_bottom = false
				beam_mesh.mesh = beam_cyl
				beam_mesh.material_override = _ml_beam_mat
				beam_mesh.position = Vector3(0, 0.2, -half_len)
				beam_mesh.rotation_degrees = Vector3(90, 0, 0)
				world_root_3d.add_child(beam_mesh)
				
				_laser_beam_mesh = beam_mesh
				_laser_beam_mat = _ml_beam_mat

				# 3. Capa Interior: Núcleo Blanco Incandescente Hiper-Concentrado (CylinderMesh)
				var core = MeshInstance3D.new()
				var core_cyl = CylinderMesh.new()
				core_cyl.top_radius = w3d * 0.16
				core_cyl.bottom_radius = w3d * 0.16
				core_cyl.height = beam_len_3d * 0.99
				core_cyl.radial_segments = 16
				core_cyl.rings = 0
				core_cyl.cap_top = true
				core_cyl.cap_bottom = true
				core.mesh = core_cyl
				core.material_override = _ml_core_mat
				core.position = Vector3(0, 0.2, -half_len)
				core.rotation_degrees = Vector3(90, 0, 0)
				world_root_3d.add_child(core)
				
				_laser_core_mesh = core
				_laser_core_mat = _ml_core_mat

				# 4. Muzzle Flare en el origen de disparo de la nave (Flare estético + núcleo)
				var muzzle_root = Node3D.new()
				muzzle_root.name = "MuzzleFlare"
				muzzle_root.position = Vector3(0, 0.2, 0)
				world_root_3d.add_child(muzzle_root)
				_laser_muzzle_flare = muzzle_root

				var flare_quad = MeshInstance3D.new()
				var qm = QuadMesh.new()
				qm.size = Vector2(w3d * 3.8, w3d * 3.8)
				flare_quad.mesh = qm
				flare_quad.material_override = _ml_flare_mat
				muzzle_root.add_child(flare_quad)

				var flare_core = MeshInstance3D.new()
				var sm = SphereMesh.new()
				sm.radius = w3d * 0.32
				sm.height = w3d * 0.64
				flare_core.mesh = sm
				flare_core.material_override = _ml_flare_core_mat
				muzzle_root.add_child(flare_core)

				# 5. Emisión de chispas y plasma volátil a lo largo del rayo
				var sparks = GPUParticles3D.new()
				sparks.name = "LaserSparks"
				sparks.amount = 35
				sparks.lifetime = 0.35
				sparks.explosiveness = 0.0
				sparks.randomness = 0.5
				sparks.local_coords = true
				
				var spark_mesh = QuadMesh.new()
				spark_mesh.size = Vector2(w3d * 0.45, w3d * 0.45)
				var spark_mat = StandardMaterial3D.new()
				spark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				spark_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
				spark_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
				spark_mat.albedo_texture = TEXTURE_VFX_SPARKS112
				spark_mat.albedo_color = Color(1.0, 0.75, 0.35)
				spark_mesh.material = spark_mat
				sparks.draw_pass_1 = spark_mesh

				var pmat = ParticleProcessMaterial.new()
				pmat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
				pmat.emission_box_extents = Vector3(w3d * 0.35, w3d * 0.35, half_len)
				pmat.gravity = Vector3.ZERO
				pmat.spread = 180.0
				pmat.initial_velocity_min = 0.8
				pmat.initial_velocity_max = 2.5
				pmat.scale_min = 0.4
				pmat.scale_max = 1.0
				sparks.process_material = pmat
				sparks.position = Vector3(0, 0.2, -half_len)
				world_root_3d.add_child(sparks)
				_laser_sparks_particles = sparks

				# 6. Luz omnidireccional cálida a lo largo del haz
				var light = OmniLight3D.new()
				light.light_color = Color(1.0, 0.35, 0.08)
				light.light_energy = 6.0
				light.omni_range = beam_len_3d * 0.7
				light.position = Vector3(0, 0.2, -half_len)
				world_root_3d.add_child(light)

				# 7. Instanciar efecto oficial de impacto de partículas en la punta del láser
				if VFX_Laser_Hit_scene:
					_laser_hit_3d = VFXSystem.get_vfx_from_pool(VFX_Laser_Hit_scene)
					_laser_hit_3d.name = "LaserHit3D_" + str(get_instance_id())
					target_vp.add_child(_laser_hit_3d)

				tree_exiting.connect(_safe_free_world_root_3d)

				sprite = null
				return

			var beam_2d = Line2D.new()
			beam_2d.width = beam_w
			beam_2d.default_color = Color(1, 0.2, 0.2, 0.8) 
			beam_2d.points = PackedVector2Array([Vector2.ZERO, Vector2(length, 0)])

			var glow_2d = Line2D.new()
			glow_2d.width = beam_w * 0.375
			glow_2d.default_color = Color(1, 1, 1, 0.9) 
			glow_2d.points = beam_2d.points
			beam_2d.add_child(glow_2d)

			add_child(beam_2d)
			return
	
	var tex = null
	if TEXTURE_CACHE.has(type):
		tex = TEXTURE_CACHE[type]
	elif path != "" and ResourceLoader.exists(path):
		tex = load(path)
		
	if tex:
			sprite = Sprite2D.new()
			sprite.texture = tex
			
			var target_size = 48.0
			if type == "mine" or type == "orbital_mine": target_size = 64.0
			elif type == "missile": target_size = 56.0
			elif type == "laser": target_size = 24.0
			
			var s = target_size / max(tex.get_width(), tex.get_height())
			if type == "orbital_mine": s = 0.08 
			sprite.scale = Vector2(s, s)
			sprite.rotation_degrees = 90
			
			if type == "ice_missile":
				sprite.modulate = Color(0.4, 0.7, 1.0) 
			elif type == "melee":
				sprite.modulate = Color(1.0, 0.65, 0.1) 
			elif type == "heal":
				sprite.modulate = Color(0.2, 0.9, 0.3) 
			elif type == "siphon":
				sprite.modulate = Color(0.8, 0.15, 0.9) 
			elif type == "shield_steal":
				sprite.modulate = Color(0.3, 0.85, 1.0) 
			elif type == "laser":
				# v530.5 fallback 2D para laser: rojo-naranja brillante
				sprite.modulate = Color(1.2, 0.35, 0.15)
				sprite.scale *= 1.1
			elif owner_type == "enemy":
				if type == "orbital_mine": sprite.modulate = Color(1.2, 1.2, 1.2) 
				else: sprite.modulate = Color(1.0, 0.3, 0.3) 
			else:
				sprite.modulate = Color(0.3, 1.0, 1.0) 
			
			add_child(sprite)
 
func _draw():
	if is_instance_valid(sprite): return

	match type:
		"spin_ring":
			var pulse = sin(Time.get_ticks_msec() * 0.02) * 3.0
			draw_circle(Vector2.ZERO, 15.0 + pulse, Color(0.85, 0.1, 0.95, 0.4))
			draw_circle(Vector2.ZERO, 10.0, Color(0.9, 0.2, 1.0, 0.85))
			draw_circle(Vector2.ZERO, 4.0, Color.WHITE)
		"fear":
			var pulse = sin(Time.get_ticks_msec() * 0.015) * 2.0
			var base_r = 14.0 + pulse
			draw_circle(Vector2.ZERO, base_r, Color(0.6, 0.05, 0.65, 0.4))
			draw_circle(Vector2.ZERO, 9.0, Color(0.12, 0.0, 0.18, 0.9))
			draw_circle(Vector2.ZERO, 4.0, Color(0.9, 0.1, 0.1, 0.8))
		"electron", "bomb":
			if is_instance_valid(world_root_3d):
				return
			var total_flight_time = max_range / max(1.0, speed)
			var t = clamp(_current_lifetime / total_flight_time, 0.0, 1.0)
			var max_height = 180.0
			var height = 4.0 * max_height * t * (1.0 - t)
			
			# Sombra en el suelo (plana en 2D, se encoge un poco al subir y se agranda al bajar)
			var shadow_radius = 16.0 * (1.0 - t * 0.3)
			var shadow_alpha = 0.35 * (1.0 - t * 0.5)
			draw_circle(Vector2.ZERO, shadow_radius, Color(0, 0, 0, shadow_alpha))
			
			# Orbe de energía celeste/azul que se desplaza hacia arriba (-height)
			var bomb_pos = Vector2(0, -height)
			var pulse = sin(Time.get_ticks_msec() * 0.015) * 2.0
			var bomb_radius = 12.0 + pulse
			
			# Aura externa
			draw_circle(bomb_pos, bomb_radius + 6.0, Color(0.2, 0.6, 1.0, 0.35))
			draw_circle(bomb_pos, bomb_radius, Color(0.4, 0.8, 1.0, 0.85))
			# Núcleo brillante
			draw_circle(bomb_pos, 5.0, Color.WHITE)
			
			# Rayos giratorios
			var spin_angle = (Time.get_ticks_msec() / 1000.0) * 12.0
			for i in range(3):
				var ang = spin_angle + (float(i) / 3.0) * TAU
				var spark_pos = bomb_pos + Vector2(cos(ang), sin(ang)) * (bomb_radius + 3.0)
				draw_circle(spark_pos, 2.0, Color(0.8, 0.95, 1.0, 0.95))
				draw_line(bomb_pos, spark_pos, Color(0.5, 0.9, 1.0, 0.6), 1.5)
		"mine":
			if is_instance_valid(world_root_3d):
				return
			draw_circle(Vector2.ZERO, 10, Color.WHITE)
			draw_circle(Vector2.ZERO, 12, Color(1, 1, 1, 0.3), false, 3.0)
		"hook":
			if is_instance_valid(world_root_3d):
				return
			draw_line(Vector2(0, 0), Vector2(-20, 0), Color.GRAY, 2.0)
			draw_arc(Vector2(5, 0), 10, -PI/2, PI/2, 8, Color.GRAY, 3.0)
		"shield_steal":
			if is_instance_valid(world_root_3d):
				return
			var pulse = sin(Time.get_ticks_msec() * 0.015) * 2.0
			draw_circle(Vector2.ZERO, 14.0 + pulse, Color(0.2, 0.75, 1.0, 0.4))
			draw_circle(Vector2.ZERO, 9.0, Color(0.3, 0.85, 1.0, 0.9))
			draw_circle(Vector2.ZERO, 4.0, Color.WHITE)
			draw_arc(Vector2.ZERO, 16.0, 0, TAU, 24, Color(0.4, 0.9, 1.0, 0.6), 2.0)
		"melee":
			# Reemplazado por fireballs 3D en _setup_visual_sprite()
			pass
		"heal":
			if is_instance_valid(world_root_3d):
				return
			# Dibujamos un mini-dron de soporte curativo (Heal Drones)
			var pulse = sin(Time.get_ticks_msec() * 0.01) * 2.0
			var base_r = 8.0 + pulse
			
			draw_circle(Vector2.ZERO, base_r, Color(0.15, 0.75, 0.25, 0.45)) # Brillo exterior verde
			draw_circle(Vector2.ZERO, 6.0, Color(0.2, 0.95, 0.35, 0.9)) # Cuerpo del dron
			draw_circle(Vector2.ZERO, 3.0, Color.WHITE) # Lente/núcleo luminoso
			
			# Brazos y mini-propulsores laterales del dron
			draw_circle(Vector2(-10, 0), 2.5, Color(0.4, 0.4, 0.4, 0.8))
			draw_circle(Vector2(10, 0), 2.5, Color(0.4, 0.4, 0.4, 0.8))
			draw_line(Vector2(-10, 0), Vector2(-12, -3), Color(0.25, 0.95, 0.35, 0.6), 1.5)
			draw_line(Vector2(10, 0), Vector2(12, -3), Color(0.25, 0.95, 0.35, 0.6), 1.5)
			
			# Cruz de curación blanca translúcida en el centro
			draw_line(Vector2(-3.5, 0), Vector2(3.5, 0), Color.WHITE, 1.5)
			draw_line(Vector2(0, -3.5), Vector2(0, 3.5), Color.WHITE, 1.5)
		"siphon":
			if is_instance_valid(world_root_3d):
				return
			# Aguja/Cristal Rúnico Plateado con Canal de Sangre (Sifón)
			var length = 18.0
			var half_w = 4.0
			
			# Cuerpo plateado/cristal (rombo alargado)
			var pts = PackedVector2Array([
				Vector2(-length, 0),
				Vector2(0, -half_w),
				Vector2(length, 0),
				Vector2(0, half_w)
			])
			draw_polygon(pts, [Color(0.85, 0.85, 0.9, 0.85)]) # Plateado/Cristal
			draw_polyline(pts, Color(0.65, 0.05, 0.75, 0.9), 1.5) # Bordes mágicos púrpuras
			
			# Canal de sangre central (haz rojo carmesí brillante de punta a punta)
			draw_line(Vector2(-length + 2.0, 0), Vector2(length - 2.0, 0), Color(0.95, 0.05, 0.1, 0.95), 2.5)
			
			# Cámara central / Gema brillante en el centro
			var time_f = Time.get_ticks_msec() / 1000.0
			var pulse = sin(time_f * 15.0) * 1.0
			draw_circle(Vector2.ZERO, 3.5 + pulse, Color(0.95, 0.05, 0.15, 0.8)) # Brillo rojo carmesí
			draw_circle(Vector2.ZERO, 2.0, Color.WHITE) # Lente central
			
			# Runas místicas grabadas a los lados (líneas púrpuras sutiles)
			draw_line(Vector2(-6, -2), Vector2(-4, -2), Color(0.8, 0.1, 0.95, 0.75), 1.0)
			draw_line(Vector2(4, 2), Vector2(6, 2), Color(0.8, 0.1, 0.95, 0.75), 1.0)
		"laser":
			if is_instance_valid(world_root_3d):
				return
			# v530.5 fallback 2D para laser: capsula rojo-naranja brillante con estela
			var t_laser = Time.get_ticks_msec() / 1000.0
			var pulse_laser = sin(t_laser * 18.0) * 0.6
			draw_circle(Vector2.ZERO, 5.0 + pulse_laser, Color(1.0, 0.25, 0.08, 0.38))
			draw_circle(Vector2.ZERO, 3.25, Color(1.0, 0.35, 0.12, 0.95))
			draw_circle(Vector2.ZERO, 1.5, Color.WHITE)
			draw_line(Vector2(-7, 0), Vector2(4, 0), Color(1.0, 0.4, 0.15, 0.85), 1.75)
			draw_line(Vector2(-10, 0), Vector2(-7, 0), Color(1.0, 0.2, 0.05, 0.32), 3.0)
		"emp":
			if is_instance_valid(world_root_3d):
				return
			# Dibujar líneas verticales sutiles que representan el frente del haz de viento (de Y=-30 a Y=30)
			draw_line(Vector2(0, -30), Vector2(0, 30), Color(0.1, 0.5, 1.0, 0.45), 4.0)
			draw_line(Vector2(-8, -20), Vector2(-8, 20), Color(0.3, 0.7, 1.0, 0.25), 2.0)
			draw_line(Vector2(8, -20), Vector2(8, 20), Color(0.3, 0.7, 1.0, 0.25), 2.0)

func release_orbit():
	orbit_target = null
	_start_pos = global_position

func stop_orbit():
	if is_instance_valid(orbit_target):
		var time = (Time.get_ticks_msec() / 1000.0) - orbit_start_time
		orbit_angle_offset = time * orbit_speed + orbit_angle_offset
		orbit_speed = 0.0

func _physics_process(delta):
	if lifetime > 0:
		_current_lifetime += delta
		if _current_lifetime >= lifetime:
			queue_free()
			return
	
	if is_instance_valid(orbit_target):
		var time = (Time.get_ticks_msec() / 1000.0) - orbit_start_time
		var angle = time * orbit_speed + orbit_angle_offset
		global_position = orbit_target.global_position + Vector2(cos(angle), sin(angle)) * orbit_radius
		rotation = angle
		velocity = Vector2.RIGHT.rotated(rotation) * speed 
		return
	
	if is_instance_valid(_chain_visual) and is_instance_valid(_owner_node):
		_chain_visual.points = PackedVector2Array([_owner_node.global_position, global_position])
	
	if target_id != "" and not is_instance_valid(_target_node):
		_find_target_timer += delta
		if _find_target_timer >= 0.25:
			_find_target_timer = 0.0
			_find_target()
	
	if is_homing and is_instance_valid(_target_node) and type != "mega_laser":
		var target_pos = _target_node.global_position
		var target_angle = (target_pos - global_position).angle()
		rotation = rotate_toward(rotation, target_angle, turn_speed * delta)
		velocity = Vector2.RIGHT.rotated(rotation) * speed
	
	elif type == "mine":
		# La mina viaja a su velocidad hacia el objetivo y desacelera suavemente en el último tramo hasta detenerse
		if max_range > 0.0:
			var curr_dist = global_position.distance_to(_start_pos)
			if curr_dist >= max_range * 0.5:
				var brake_factor = clamp((max_range - curr_dist) / (max_range * 0.5), 0.02, 1.0)
				velocity = velocity.normalized() * (speed * brake_factor)
				if curr_dist >= max_range - 2.0:
					velocity = Vector2.ZERO
		else:
			var decel = _safe_float(_current_data.get("deceleration", 3.5), 3.5)
			velocity = velocity.lerp(Vector2.ZERO, decel * delta)
	elif type == "mega_laser":
		if is_instance_valid(_owner_node):
			global_position = _owner_node.global_position
	elif type == "melee":
		velocity = velocity.lerp(Vector2.ZERO, 6.0 * delta)
		if is_instance_valid(_owner_node):
			global_position = _owner_node.global_position
			rotation = _owner_node.rotation
			
		var t = _current_lifetime / 0.35
		t = clamp(t, 0.0, 1.0)
		var rango_local = max_range if max_range > 0.0 else 150.0
		
		# Delanteras
		var theta_izq = -PI/2.0 + t * (PI/2.0)
		var pos_izq = Vector2(cos(theta_izq) * rango_local, sin(theta_izq) * rango_local)
		
		var theta_der = PI/2.0 - t * (PI/2.0)
		var pos_der = Vector2(cos(theta_der) * rango_local, sin(theta_der) * rango_local)
		
		# Traseras (Trayectoria inversa)
		var theta_tras_izq = -PI/2.0 - t * (PI/2.0)
		var pos_tras_izq = Vector2(cos(theta_tras_izq) * rango_local, sin(theta_tras_izq) * rango_local)
		
		var theta_tras_der = PI/2.0 + t * (PI/2.0)
		var pos_tras_der = Vector2(cos(theta_tras_der) * rango_local, sin(theta_tras_der) * rango_local)
		
		# Sincronización de visuales 3D (Fire Balls)
		if _melee_fireballs_3d.size() == 4:
			var map_for_fb = _get_active_map()
			var s_factor = 0.02
			var correction_z = 1.41421356
			if is_instance_valid(map_for_fb):
				if "scale_factor" in map_for_fb: s_factor = map_for_fb.scale_factor
				if "correction_z" in map_for_fb: correction_z = map_for_fb.correction_z
			
			var blade_positions_2d = [pos_izq, pos_der, pos_tras_izq, pos_tras_der]
			for i in range(4):
				var blade_global_2d = global_position + blade_positions_2d[i]
				var pos_3d = Vector3(
					blade_global_2d.x * s_factor,
					0.0,
					blade_global_2d.y * s_factor * correction_z
				)
				if is_instance_valid(_melee_fireballs_3d[i]):
					_melee_fireballs_3d[i].position = pos_3d
				_melee_blade_positions_3d[i] = pos_3d
				
		# Sincronización de colisiones físicas locales
		var col_izq = get_node_or_null("ColSierIzqu")
		var col_der = get_node_or_null("ColSierDere")
		var col_tras_izq = get_node_or_null("ColSierTrasIzqu")
		var col_tras_der = get_node_or_null("ColSierTrasDere")
		
		if is_instance_valid(col_izq) and is_instance_valid(col_der) and is_instance_valid(col_tras_izq) and is_instance_valid(col_tras_der):
			col_izq.position = pos_izq
			col_der.position = pos_der
			col_tras_izq.position = pos_tras_izq
			col_tras_der.position = pos_tras_der
			
		queue_redraw()
		
	var move_step = velocity * delta
	if type == "melee" or type == "mega_laser":
		move_step = Vector2.ZERO
	if type == "siphon":
		var time = (Time.get_ticks_msec() / 1000.0) - _start_time_stamp
		var wave_offset = cos(time * 20.0) * 6.0
		var perp = Vector2(-velocity.y, velocity.x).normalized()
		global_position += move_step + perp * (wave_offset * delta * 60.0)
		queue_redraw()
	else:
		global_position += move_step
		
	# v2.7: Bloqueo de proyectiles por Barrera de Viento (EntityManager cacheado)
	if owner_type == "enemy" and not _has_hit and type != "mega_laser" and type != "melee":
		if not is_instance_valid(_cached_entity_manager):
			var _world_em = get_tree().get_first_node_in_group("world_node")
			if is_instance_valid(_world_em) and _world_em.has_node("EntityManager"):
				_cached_entity_manager = _world_em.get_node("EntityManager")
		if is_instance_valid(_cached_entity_manager):
			var _em = _cached_entity_manager
			for _area_id in _em.active_areas.keys():
				var _area_node = _em.active_areas[_area_id]
				if not is_instance_valid(_area_node): continue
				var _filters = _area_node.get_meta("targetFilters", {})
				if not _filters.get("blockProjectiles", false): continue
				var _b_angle = _area_node.get_meta("barrier_angle", 0.0)
				var _b_width = _area_node.get_meta("barrier_width", 150.0)
				var _b_pos = _area_node.get_meta("barrier_pos", Vector2.ZERO)
				var _half_w = _b_width / 2.0
				var _perp = _b_angle + PI / 2.0
				var _ax = _b_pos.x + cos(_perp) * _half_w
				var _ay = _b_pos.y + sin(_perp) * _half_w
				var _bx = _b_pos.x - cos(_perp) * _half_w
				var _by = _b_pos.y - sin(_perp) * _half_w
				var _abx = _bx - _ax
				var _aby = _by - _ay
				var _apx = global_position.x - _ax
				var _apy = global_position.y - _ay
				var _ab2 = _abx * _abx + _aby * _aby
				var _dist = 999999.0
				if _ab2 > 0:
					var _t = clamp((_apx * _abx + _apy * _aby) / _ab2, 0.0, 1.0)
					var _cx = _ax + _t * _abx
					var _cy = _ay + _t * _aby
					_dist = Vector2(global_position.x - _cx, global_position.y - _cy).length()
				else:
					_dist = Vector2(global_position.x - _ax, global_position.y - _ay).length()
				if _dist < 50.0:
					_has_hit = true
					_explode()
					break
		
	# Detonar si el proyectil impacta contra una elevación del terreno (montaña)
	var cached_map = _get_active_map()
	if type != "electron" and type != "bomb" and not _has_hit:
		var terrain_map = cached_map
		if is_instance_valid(terrain_map) and terrain_map.has_method("get_terrain_height_at_pos"):
			var h_proj = terrain_map.get_terrain_height_at_pos(global_position)
			var threshold = 0.8
			if "terrain_collision_height_threshold" in terrain_map and terrain_map.terrain_collision_height_threshold > 0.0:
				threshold = float(terrain_map.terrain_collision_height_threshold)
			elif "max_ship_terrain_height" in terrain_map and terrain_map.max_ship_terrain_height > 0.0:
				threshold = float(terrain_map.max_ship_terrain_height)
			elif "terrain_height_threshold" in terrain_map and terrain_map.terrain_height_threshold > 0.0:
				threshold = float(terrain_map.terrain_height_threshold)
				
			if h_proj >= threshold:
				_has_hit = true
				_explode()
	
	if type == "electron" or type == "bomb":
		queue_redraw()
		if is_instance_valid(world_root_3d):
			var map_n = cached_map
			var s_factor = map_n.scale_factor if is_instance_valid(map_n) and "scale_factor" in map_n else 0.02
			var correction_z = map_n.correction_z if is_instance_valid(map_n) and "correction_z" in map_n else 1.41421356
			var total_flight_time = max_range / max(1.0, speed)
			var t = clamp(_current_lifetime / total_flight_time, 0.0, 1.0)
			var time = Time.get_ticks_msec() / 1000.0
			
			# Parábola 3D dinámica: sale desde la altura de disparo de la nave y salta hacia arriba en arco
			var max_h = 4.0
			var start_h = _aim_height()
			var height_y = start_h + sin(t * PI) * max_h
			
			world_root_3d.position.x = global_position.x * s_factor
			world_root_3d.position.z = global_position.y * s_factor * correction_z
			world_root_3d.position.y = height_y
			
			# Rotación constante en el aire para efecto de giro dinámico
			world_root_3d.rotate_x(delta * 5.0)
			world_root_3d.rotate_y(delta * 2.5)
			
			# Escala suave para aparecer y desaparecer al impactar
			var scale_val = 1.0
			if t < 0.15:
				scale_val = t / 0.15
			elif t > 0.85:
				scale_val = (1.0 - t) / 0.15
			world_root_3d.scale = Vector3(scale_val, scale_val, scale_val)
			var spark_fuse = world_root_3d.get_node_or_null("Sparks3D")
			if is_instance_valid(spark_fuse):
				for i in spark_fuse.get_child_count():
					var s = spark_fuse.get_child(i)
					if is_instance_valid(s):
						var ang = time * 15.0 + (float(i) / float(max(spark_fuse.get_child_count(), 1))) * TAU
						s.position = Vector3(cos(ang) * 0.55, 0.0, sin(ang) * 0.55)
			if is_instance_valid(_bomb_ground_marker):
				var pulse = 1.0 + sin(time * 6.0) * 0.15
				_bomb_ground_marker.scale = Vector3(pulse, 1.0, pulse)
				var marker_ring = _bomb_ground_marker.get_child(0) if _bomb_ground_marker.get_child_count() > 0 else null
				if is_instance_valid(marker_ring) and marker_ring is MeshInstance3D and marker_ring.material_override is StandardMaterial3D:
					var m = marker_ring.material_override
					m.emission_energy_multiplier = 2.0 + sin(time * 5.0) * 1.0
	
	if max_range > 0 and type != "mega_laser":
		var dist = global_position.distance_to(_start_pos)
		if dist >= max_range:
			if type == "mine":
				global_position = _start_pos + (_start_pos.direction_to(global_position) * max_range)
				velocity = Vector2.ZERO
			elif type == "electron" or type == "bomb":
				global_position = _start_pos + (_start_pos.direction_to(global_position) * max_range)
				_explode()
			else:
				queue_free()
	
	var max_map_limit = 35000.0
	var active_map = cached_map
	if is_instance_valid(active_map) and "world_size" in active_map:
		max_map_limit = float(active_map.world_size) * 1.6
		
	if global_position.length() > max_map_limit: 
		queue_free()


func _get_visual_position_of(entity: Node) -> Vector2:
	if is_instance_valid(entity):
		if entity.has_method("get_visual_position"):
			return entity.get_visual_position()
		return entity.global_position
	return Vector2.ZERO

func _on_body_entered(body):
	if _has_hit: return
	if type == "electron" or type == "bomb": return
	
	if body.has_method("take_damage"):
		if body.get("is_dead") == true or body.get("is_in_strange_dimension") == true or body.get("in_strange_dimension") == true: return
		var body_eid = ""
		if "entity_id" in body: body_eid = str(body.entity_id)
		
		if type == "orbital_mine":
			var age = (Time.get_ticks_msec() / 1000.0) - orbit_start_time
			if age < 0.3: return 
		
		if body_eid == owner_id: return
		var is_enemy_on_enemy = (owner_type == "enemy" and body.is_in_group("enemies"))
		if is_enemy_on_enemy:
			# Si el enemigo/boss ya está en combate, las municiones de otros enemigos lo atraviesan
			if bool(body.get("server_in_combat")):
				return
			# Si NO está en combate, impacta sin daño y avisa al servidor autoritativo para despertarlo
			_has_hit = true
			if NetworkManager:
				NetworkManager.send_event("enemyWakeByEnemy", {
					"enemyId": body.entity_id,
					"attackerId": owner_id
				})
			_explode()
			return
		
		var is_pvp_target = body.is_in_group("remote_players") or body.is_in_group("player")
		
		if is_pvp_target:
			if owner_type == "player" or owner_type == "remote":
				var attacker_has_pvp = false
				var target_has_pvp = false
				
				if "pvp_status" in body: target_has_pvp = body.pvp_status
				
				for entity in get_tree().get_nodes_in_group("entities"):
					if str(entity.entity_id) == owner_id:
						if "pvp_status" in entity: attacker_has_pvp = entity.pvp_status
						break
				
				if not (attacker_has_pvp and target_has_pvp):
					return
		
		_has_hit = true
		var dmg_to_deal = damage
		if is_enemy_on_enemy:
			dmg_to_deal = 0.0
		if type == "shield_steal":
			dmg_to_deal = 0.0
		if type == "life_steal":
			dmg_to_deal = 0.0
		if type == "execution":
			dmg_to_deal = 0.0
		if type == "polymorph":
			dmg_to_deal = damage
		if type == "heal":
			dmg_to_deal = 0.0
			var is_target_ally = false
			if body.has_method("get") and body.get("_is_ally") == true:
				is_target_ally = true
			elif body.is_in_group("player"):
				is_target_ally = true
				
			if is_target_ally:
				# Si es del clan o equipo, curar al objetivo
				_predict_local_heal(body, damage)
			else:
				# Si es enemigo en combate, redirigir la curación al emisor del proyectil
				if is_instance_valid(_owner_node):
					_predict_local_heal(_owner_node, damage)
					
		if AudioManager and AudioManager.has_method("play_impact_sound"):
			if type == "siphon" or type == "shield_steal" or type == "life_steal":
				AudioManager.play_impact_sound("siphon", global_position, owner_type != "player")
			elif type == "heal":
				AudioManager.play_impact_sound("heal", global_position, owner_type != "player")
			elif type == "mine" or type == "orbital_mine":
				AudioManager.play_impact_sound("explosion", global_position, owner_type != "player", 0.0, type)

		if type != "shield_steal" and type != "life_steal" and type != "execution":
			if not is_enemy_on_enemy:
				var local_hit_dmg = roundf(dmg_to_deal * _ult_dmg_mult) if _ult_dmg_mult > 1.0 else dmg_to_deal
				body.take_damage(local_hit_dmg, global_position, owner_id, type)
		
		if NetworkManager:
			if owner_type == "player" and body.is_in_group("enemies"):
				if type == "fear":
					NetworkManager.send_event("fearSphereHit", {"enemyId": body.entity_id, "damage": damage, "duration": float(get_meta("duration")) if has_meta("duration") else 3000.0})
				elif type == "hook":
					NetworkManager.send_event("enemyHit", {"enemyId": body.entity_id, "damage": damage, "bulletType": "hook"})
				else:
					NetworkManager.send_event("enemyHit", {"enemyId": body.entity_id, "damage": damage, "bulletType": type})
			elif owner_type == "player" and is_pvp_target:
				if type == "fear":
					NetworkManager.send_event("fearSphereHit", {"victimId": body.entity_id, "damage": damage, "duration": float(get_meta("duration")) if has_meta("duration") else 3000.0})
				else:
					NetworkManager.send_event("playerHitByPlayer", {"victimId": body.entity_id, "damage": damage, "bulletType": type})
			elif owner_type == "enemy" and body.is_in_group("player"):
				NetworkManager.send_event("playerHitByEnemy", {
					"damage": damage,
					"attackerType": owner_type,
					"enemyType": enemy_type,
					"bulletType": type,
					"attackerId": owner_id,
					"mechType": _current_data.get("mechType", type),
					"mId": _current_data.get("mId", ""),
					"baseDamage": _current_data.get("baseDamage", damage),
					"stunDuration": float(get_meta("stunDuration", 0)) if has_meta("stunDuration") else 0.0,
					"polyDuration": int(poly_duration * 1000) if type == "polymorph" else 0,
					"polyCanMove": poly_can_move if type == "polymorph" else true,
					"polyCanUseSkills": poly_can_use_skills if type == "polymorph" else true
				})
		
		_explode()
	elif body.is_in_group("obstacles") or body.is_in_group("walls") or body.is_in_group("terrain_walls"):
		_explode()

func _on_body_shape_entered(_body_rid, body, _body_shape_index, local_shape_index):
	if type != "melee": return
	if _has_hit: return
	if not body.has_method("take_damage"): return
	
	if local_shape_index >= 0 and local_shape_index < _melee_blade_positions_3d.size():
		var pos_3d = _melee_blade_positions_3d[local_shape_index]
		if pos_3d.length_squared() > 0.001:
			var map_node = get_tree().get_first_node_in_group("map")
			if is_instance_valid(map_node) and map_node.get("sub_viewport") != null:
				var target_vp = map_node.sub_viewport
				if VFX_Fire_ball_type_B_scene:
					var impact = VFXSystem.get_vfx_from_pool(VFX_Fire_ball_type_B_scene)
					impact.name = "MeleeImpact3D_" + str(get_instance_id())
					target_vp.add_child(impact)
					impact.position = pos_3d
					impact.scale = Vector3(0.5, 0.5, 0.5)
					var tw = impact.create_tween()
					tw.tween_interval(0.5)
					tw.tween_callback(func(): VFXSystem.recycle_vfx_to_pool(impact))

var _is_exploding: bool = false

func _explode():
	if _is_exploding: return
	_is_exploding = true
	
	if type == "electron" or type == "bomb":
		if AudioManager and AudioManager.has_method("play_impact_sound"):
			AudioManager.play_impact_sound("explosion", global_position, owner_type != "player", 0.0, type)
		_has_hit = true
		var radius = _bomb_radius if _bomb_radius > 1.0 else (float(get_meta("explosionRadius", 120.0)) if has_meta("explosionRadius") else 120.0)
		
		# 1. Efecto visual de explosión eléctrica de área
		var particles = CPUParticles2D.new()
		particles.amount = 75
		particles.lifetime = 0.5
		particles.one_shot = true
		particles.explosiveness = 0.9
		particles.spread = 180.0
		particles.gravity = Vector2.ZERO
		particles.initial_velocity_min = 150.0
		particles.initial_velocity_max = 300.0
		particles.scale_amount_min = 3.0
		particles.scale_amount_max = 8.0
		particles.z_index = 6
		
		var grad = Gradient.new()
		grad.set_color(0, Color(1.0, 0.6, 0.1, 0.95))
		grad.add_point(0.4, Color(1.0, 0.85, 0.2, 0.85))
		grad.add_point(0.7, Color(0.8, 0.2, 0.05, 0.4))
		grad.set_color(1, Color(0.0, 0.0, 0.0, 0.0))
		particles.color_ramp = grad
		
		particles.global_position = global_position
		get_parent().add_child(particles)
		particles.emitting = true
		get_tree().create_timer(0.6).timeout.connect(particles.queue_free)
		
		# Anillo de onda de choque eléctrico en área
		var wave = Line2D.new()
		wave.width = 4.0
		wave.default_color = Color(1.0, 0.5, 0.1, 0.8)
		get_parent().add_child(wave)
		var pts = PackedVector2Array()
		var steps = 32
		for i in range(steps + 1):
			var a = (float(i) / steps) * TAU
			pts.append(Vector2(cos(a), sin(a)) * radius)
		wave.points = pts
		wave.global_position = global_position
		
		var tw = wave.create_tween()
		tw.tween_property(wave, "scale", Vector2(1.2, 1.2), 0.3)
		tw.parallel().tween_property(wave, "default_color:a", 0.0, 0.3)
		tw.finished.connect(wave.queue_free)
		
		# 2. Buscar y dañar enemigos/jugadores en el radio de la explosión
		var targets_hit = []
		var entities = get_tree().get_nodes_in_group("entities")
		for ent in entities:
			if not is_instance_valid(ent) or ent.get("is_dead") == true or ent.get("is_in_strange_dimension") == true or ent.get("in_strange_dimension") == true: continue
			
			var ent_eid = ""
			if "entity_id" in ent: ent_eid = str(ent.entity_id)
			if ent_eid == owner_id: continue
			
			var is_eoe = (owner_type == "enemy" and ent.is_in_group("enemies"))
			var dist = global_position.distance_to(ent.global_position)
			if dist <= radius:
				targets_hit.append({"ent": ent, "eoe": is_eoe})
				
		for t in targets_hit:
			var ent = t["ent"]
			var eoe = t["eoe"]
			if not eoe and owner_type == "player":
				var local_aoe_dmg = roundf(damage * _ult_dmg_mult) if _ult_dmg_mult > 1.0 else damage
				ent.take_damage(local_aoe_dmg, global_position, owner_id, type)
			if NetworkManager and owner_type == "player":
				if ent.is_in_group("enemies"):
					NetworkManager.send_event("enemyHit", {"enemyId": ent.entity_id, "damage": damage, "bulletType": type})
				elif ent.is_in_group("remote_players") or ent.is_in_group("player"):
					NetworkManager.send_event("playerHitByPlayer", {"victimId": ent.entity_id, "damage": damage, "bulletType": type})

		# Clean up ground marker
		if is_instance_valid(_bomb_ground_marker):
			var tw_m = _bomb_ground_marker.create_tween()
			tw_m.tween_property(_bomb_ground_marker, "scale", Vector3.ZERO, 0.2)
			tw_m.finished.connect(_bomb_ground_marker.queue_free)
			_bomb_ground_marker = null

		# 3D explosion VFX (solo para jugador; para enemigo, EntityMechanicsVFX maneja el bomb_explode autoritativo)
		if owner_type != "enemy" and is_instance_valid(world_root_3d):
			var vp = world_root_3d.get_parent()
			if is_instance_valid(vp):
				var radius_3d = radius * 0.02

				var flash = MeshInstance3D.new()
				var flash_sphere = SphereMesh.new()
				flash_sphere.radius = radius_3d * 0.3
				flash_sphere.height = radius_3d * 0.6
				flash.mesh = flash_sphere
				var flash_mat = StandardMaterial3D.new()
				flash_mat.albedo_color = Color(1.0, 0.5, 0.1, 0.9)
				flash_mat.emission_enabled = true
				flash_mat.emission = Color(1.0, 0.5, 0.1)
				flash_mat.emission_energy_multiplier = 8.0
				flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				flash.material_override = flash_mat
				flash.position = Vector3(world_root_3d.position.x, _target_ground_height + 0.02, world_root_3d.position.z)
				vp.add_child(flash)
				var tw_f = flash.create_tween()
				tw_f.tween_property(flash, "scale", Vector3(2.5, 2.5, 2.5), 0.3)
				tw_f.parallel().tween_property(flash_mat, "albedo_color:a", 0.0, 0.3)
				tw_f.parallel().tween_property(flash_mat, "emission_energy_multiplier", 0.0, 0.3)
				tw_f.finished.connect(flash.queue_free)

				# Shockwave plano en el piso (samañado con terrain) - sin PI/2
				var shockwave = MeshInstance3D.new()
				var ring_mesh = TorusMesh.new()
				ring_mesh.inner_radius = radius_3d * 0.5
				ring_mesh.outer_radius = radius_3d * 0.55
				shockwave.mesh = ring_mesh
				var sw_mat = StandardMaterial3D.new()
				sw_mat.albedo_color = Color(1.0, 0.4, 0.05, 0.8)
				sw_mat.emission_enabled = true
				sw_mat.emission = Color(1.0, 0.4, 0.05)
				sw_mat.emission_energy_multiplier = 3.0
				sw_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				shockwave.material_override = sw_mat
				# aterrizar en suelo muestreado, no a media altura de la bomba
				var map_n = get_tree().get_first_node_in_group("map")
				var h_exp = 0.08
				if is_instance_valid(map_n):
					var em_n = get_tree().get_first_node_in_group("world_node")
					if em_n and em_n.has_node("EntityManager"):
						var mgr_e = em_n.get_node("EntityManager")
						if mgr_e and mgr_e.has_method("_sample_terrain_height"):
							h_exp = mgr_e._sample_terrain_height(global_position, map_n) + 0.06
						elif map_n.has_method("get_terrain_height_at_pos"):
							h_exp = map_n.get_terrain_height_at_pos(global_position) + 0.06
					elif map_n.has_method("get_terrain_height_at_pos"):
						h_exp = map_n.get_terrain_height_at_pos(global_position) + 0.06
					var s_f = map_n.scale_factor if "scale_factor" in map_n else 0.02
					var cz = map_n.correction_z if "correction_z" in map_n else 1.41421356
					shockwave.position = Vector3(global_position.x * s_f, h_exp, global_position.y * s_f * cz)
				else:
					shockwave.position = world_root_3d.position
					shockwave.position.y = 0.06
				vp.add_child(shockwave)
				var tw_sw = shockwave.create_tween()
				tw_sw.tween_property(shockwave, "scale", Vector3(2.5, 2.5, 2.5), 0.35)
				tw_sw.parallel().tween_property(sw_mat, "albedo_color:a", 0.0, 0.35)
				tw_sw.parallel().tween_property(sw_mat, "emission_energy_multiplier", 0.0, 0.35)
				tw_sw.finished.connect(shockwave.queue_free)

				var explight = OmniLight3D.new()
				explight.light_color = Color(0.3, 0.8, 1.0)
				explight.light_energy = 8.0
				explight.omni_range = 8.0
				explight.position = world_root_3d.position
				vp.add_child(explight)
				var tw_l = explight.create_tween()
				tw_l.tween_property(explight, "light_energy", 0.0, 0.3)
				tw_l.finished.connect(explight.queue_free)

		queue_free()
		return

	# Espectáculo celeste de impacto para shield_steal (el daño se resuelve en servidor)
	if type == "shield_steal":
		var sparks_impact = CPUParticles2D.new()
		sparks_impact.amount = 30
		sparks_impact.lifetime = 0.4
		sparks_impact.one_shot = true
		sparks_impact.explosiveness = 1.0
		sparks_impact.spread = 180.0
		sparks_impact.gravity = Vector2.ZERO
		sparks_impact.initial_velocity_min = 120.0
		sparks_impact.initial_velocity_max = 260.0
		sparks_impact.scale_amount_min = 2.0
		sparks_impact.scale_amount_max = 5.0

		var spark_grad = Gradient.new()
		spark_grad.set_color(0, Color(0.9, 1.0, 1.0, 0.95))
		spark_grad.add_point(0.3, Color(0.3, 0.85, 1.0, 0.85))
		spark_grad.set_color(1, Color(0.0, 0.0, 0.0, 0.0))
		sparks_impact.color_ramp = spark_grad

		sparks_impact.global_position = global_position
		get_parent().add_child(sparks_impact)
		sparks_impact.emitting = true

		get_tree().create_timer(0.45).timeout.connect(sparks_impact.queue_free)

		var wave = Line2D.new()
		wave.width = 3.0
		wave.default_color = Color(0.4, 0.9, 1.0, 0.8)
		get_parent().add_child(wave)
		var pts = PackedVector2Array()
		var steps = 24
		for i in range(steps + 1):
			var a = (float(i) / steps) * TAU
			pts.append(Vector2(cos(a), sin(a)) * 34.0)
		wave.points = pts
		wave.global_position = global_position

		var tw = wave.create_tween()
		tw.tween_property(wave, "scale", Vector2(1.8, 1.8), 0.35)
		tw.parallel().tween_property(wave, "default_color:a", 0.0, 0.35)
		tw.finished.connect(wave.queue_free)

	# v412: Espectáculo verde de impacto para life_steal (el daño se resuelve en servidor)
	if type == "life_steal":
		var sparks_impact = CPUParticles2D.new()
		sparks_impact.amount = 30
		sparks_impact.lifetime = 0.4
		sparks_impact.one_shot = true
		sparks_impact.explosiveness = 1.0
		sparks_impact.spread = 180.0
		sparks_impact.gravity = Vector2.ZERO
		sparks_impact.initial_velocity_min = 120.0
		sparks_impact.initial_velocity_max = 260.0
		sparks_impact.scale_amount_min = 2.0
		sparks_impact.scale_amount_max = 5.0

		var spark_grad = Gradient.new()
		spark_grad.set_color(0, Color(0.8, 1.0, 0.8, 0.95))
		spark_grad.add_point(0.3, Color(0.2, 1.0, 0.35, 0.85))
		spark_grad.set_color(1, Color(0.0, 0.0, 0.0, 0.0))
		sparks_impact.color_ramp = spark_grad

		sparks_impact.global_position = global_position
		get_parent().add_child(sparks_impact)
		sparks_impact.emitting = true

		get_tree().create_timer(0.45).timeout.connect(sparks_impact.queue_free)

		var wave = Line2D.new()
		wave.width = 3.0
		wave.default_color = Color(0.3, 1.0, 0.4, 0.8)
		get_parent().add_child(wave)
		var pts = PackedVector2Array()
		var steps = 24
		for i in range(steps + 1):
			var a = (float(i) / steps) * TAU
			pts.append(Vector2(cos(a), sin(a)) * 34.0)
		wave.points = pts
		wave.global_position = global_position

		var tw = wave.create_tween()
		tw.tween_property(wave, "scale", Vector2(1.8, 1.8), 0.35)
		tw.parallel().tween_property(wave, "default_color:a", 0.0, 0.35)
		tw.finished.connect(wave.queue_free)

	# v410: Efecto de impacto para Polimorfia (explosión de cubitos)
	if type == "polymorph":
		var cubits = CPUParticles2D.new()
		cubits.amount = 20
		cubits.lifetime = 0.5
		cubits.one_shot = true
		cubits.explosiveness = 1.0
		cubits.spread = 180.0
		cubits.gravity = Vector2.ZERO
		cubits.initial_velocity_min = 100.0
		cubits.initial_velocity_max = 240.0
		cubits.scale_amount_min = 2.0
		cubits.scale_amount_max = 4.0

		var cube_grad = Gradient.new()
		cube_grad.set_color(0, Color(0.9, 1.0, 1.0, 0.9))
		cube_grad.add_point(0.3, Color(0.2, 0.8, 1.0, 0.8))
		cube_grad.set_color(1, Color(0.0, 0.0, 0.0, 0.0))
		cubits.color_ramp = cube_grad

		cubits.global_position = global_position
		get_parent().add_child(cubits)
		cubits.emitting = true
		get_tree().create_timer(0.5).timeout.connect(cubits.queue_free)

		# Anillo de transformación
		var poly_ring = Line2D.new()
		poly_ring.width = 3.0
		poly_ring.default_color = Color(0.2, 0.8, 1.0, 0.9)
		get_parent().add_child(poly_ring)
		var ring_pts = PackedVector2Array()
		var ring_steps = 24
		for i in range(ring_steps + 1):
			var a = (float(i) / ring_steps) * TAU
			ring_pts.append(Vector2(cos(a), sin(a)) * 40.0)
		poly_ring.points = ring_pts
		poly_ring.global_position = global_position

		var tw_ring = poly_ring.create_tween()
		tw_ring.tween_property(poly_ring, "scale", Vector2(2.0, 2.0), 0.4)
		tw_ring.parallel().tween_property(poly_ring, "default_color:a", 0.0, 0.4)
		tw_ring.finished.connect(poly_ring.queue_free)
		
		# 3D impact effect en el viewport
		if is_instance_valid(world_root_3d):
			var vp = get_tree().get_first_node_in_group("map")
			if is_instance_valid(vp) and vp.get("sub_viewport") != null:
				var impact_3d = MeshInstance3D.new()
				var impact_box = BoxMesh.new()
				impact_box.size = Vector3(0.5, 0.5, 0.5)
				impact_3d.mesh = impact_box
				var impact_mat = StandardMaterial3D.new()
				impact_mat.albedo_color = Color(0.3, 0.9, 1.0, 0.8)
				impact_mat.emission_enabled = true
				impact_mat.emission = Color(0.3, 0.9, 1.0)
				impact_mat.emission_energy_multiplier = 4.0
				impact_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				impact_3d.material_override = impact_mat
				impact_3d.position = world_root_3d.position
				vp.sub_viewport.add_child(impact_3d)
				
				var tw_3d = impact_3d.create_tween()
				tw_3d.tween_property(impact_3d, "scale", Vector3(2.0, 2.0, 2.0), 0.4)
				tw_3d.parallel().tween_property(impact_mat, "albedo_color:a", 0.0, 0.4)
				tw_3d.finished.connect(impact_3d.queue_free)

	if type == "siphon":
		# 1. Efecto de Impacto (Destello de Cristal Rompiéndose)
		var sparks_impact = CPUParticles2D.new()
		sparks_impact.amount = 20
		sparks_impact.lifetime = 0.3
		sparks_impact.one_shot = true
		sparks_impact.explosiveness = 1.0
		sparks_impact.spread = 180.0
		sparks_impact.gravity = Vector2.ZERO
		sparks_impact.initial_velocity_min = 100.0
		sparks_impact.initial_velocity_max = 220.0
		sparks_impact.scale_amount_min = 1.5
		sparks_impact.scale_amount_max = 4.0
		
		var spark_grad = Gradient.new()
		spark_grad.set_color(0, Color(1.0, 0.95, 0.95, 0.95)) # Cristal blanco brillante
		spark_grad.add_point(0.3, Color(0.95, 0.05, 0.15, 0.85)) # Rojo carmesí
		spark_grad.set_color(1, Color(0.0, 0.0, 0.0, 0.0))
		sparks_impact.color_ramp = spark_grad
		
		sparks_impact.global_position = global_position
		get_parent().add_child(sparks_impact)
		sparks_impact.emitting = true
		
		get_tree().create_timer(0.4).timeout.connect(sparks_impact.queue_free)
		
		# 2. Retribución "Chupasangre" (Trayectorias de espirales rojas hacia el atacante)
		if is_instance_valid(_owner_node):
			var ret = Node2D.new()
			ret.top_level = true
			ret.global_position = global_position
			get_parent().add_child(ret)
			
			var p_ret = CPUParticles2D.new()
			p_ret.amount = 30
			p_ret.lifetime = 0.3
			p_ret.gravity = Vector2.ZERO
			p_ret.scale_amount_min = 2.0
			p_ret.scale_amount_max = 5.0
			p_ret.color = Color(0.95, 0.05, 0.1, 0.9) # Rojo brillante sangre
			ret.add_child(p_ret)
			p_ret.emitting = true
			
			var line = Line2D.new()
			line.width = 3.5
			line.default_color = Color(0.95, 0.1, 0.15, 0.9) # Rastro rojo
			line.points = PackedVector2Array([Vector2.ZERO, Vector2(-8, 0)])
			ret.add_child(line)
			
			# Script inline para la trayectoria espiral hacia el emisor
			var inline_script = GDScript.new()
			inline_script.source_code = "extends Node2D\n" + \
				"var start_pos: Vector2\n" + \
				"var owner_ref: Node2D\n" + \
				"var duration: float = 0.5\n" + \
				"var elapsed: float = 0.0\n" + \
				"func _process(delta):\n" + \
				"	if not is_instance_valid(owner_ref):\n" + \
				"		queue_free()\n" + \
				"		return\n" + \
				"	elapsed += delta\n" + \
				"	var t = elapsed / duration\n" + \
				"	if t >= 1.0:\n" + \
				"		queue_free()\n" + \
				"		return\n" + \
				"	var target_pos = owner_ref.global_position\n" + \
				"	var base_pos = start_pos.lerp(target_pos, t)\n" + \
				"	var dir = (target_pos - start_pos).normalized()\n" + \
				"	var perp = Vector2(-dir.y, dir.x)\n" + \
				"	var freq = 4.0 * PI\n" + \
				"	var amp = 35.0 * (1.0 - t)\n" + \
				"	var offset = perp * sin(t * freq) * amp\n" + \
				"	global_position = base_pos + offset\n"
			inline_script.reload()
			ret.set_script(inline_script)
			ret.set("start_pos", global_position)
			ret.set("owner_ref", _owner_node)
			ret.set_process(true)

	# Spawn 3D hit impact effect for heal projectiles
	if type == "heal":
		var map_node = get_tree().get_first_node_in_group("map")
		if is_instance_valid(map_node) and map_node.get("sub_viewport") != null:
			var target_vp = map_node.sub_viewport
			if VFX_Hit_cyber_scene:
				var hit_node = VFXSystem.get_vfx_from_pool(VFX_Hit_cyber_scene)
				hit_node.name = "HealHit3D_" + str(get_instance_id())
				target_vp.add_child(hit_node)
				
				# Posicionarlo en el lugar exacto del impacto a altura de la nave (0.0)
				var s_factor = 0.02
				var correction_z = map_node.correction_z if is_instance_valid(map_node) and "correction_z" in map_node else 1.41421356
				hit_node.position.x = global_position.x * s_factor
				hit_node.position.z = global_position.y * s_factor * correction_z
				hit_node.position.y = _aim_height()
				hit_node.scale = Vector3(1.5, 1.5, 1.5)
				
				# Auto-liberar al terminar la animación
				var anim = hit_node.get_node_or_null("AnimationPlayer")
				if anim:
					anim.play("Init")
					anim.animation_finished.connect(func(_a): VFXSystem.recycle_vfx_to_pool(hit_node), CONNECT_ONE_SHOT)
				else:
					var tw = hit_node.create_tween()
					tw.tween_interval(1.0)
					tw.tween_callback(func(): VFXSystem.recycle_vfx_to_pool(hit_node))

	# Spawn 3D hit impact effect for emp (hadouken) projectiles
	if type == "emp":
		var map_node = get_tree().get_first_node_in_group("map")
		if is_instance_valid(map_node) and map_node.get("sub_viewport") != null:
			var target_vp = map_node.sub_viewport
			if VFX_Hit_hadouken_scene:
				var hit_node = VFXSystem.get_vfx_from_pool(VFX_Hit_hadouken_scene)
				hit_node.name = "HadoukenHit3D_" + str(get_instance_id())
				target_vp.add_child(hit_node)
				
				# Posicionarlo en el lugar exacto del impacto a altura de la nave (0.0)
				var s_factor = 0.02
				var correction_z = map_node.correction_z if is_instance_valid(map_node) and "correction_z" in map_node else 1.41421356
				hit_node.position.x = global_position.x * s_factor
				hit_node.position.z = global_position.y * s_factor * correction_z
				hit_node.position.y = _aim_height()
				hit_node.scale = Vector3(0.95, 0.95, 0.95)
				
				# Auto-liberar al terminar la animación
				var anim = hit_node.get_node_or_null("AnimationPlayer")
				if anim:
					anim.play("Init")
					anim.animation_finished.connect(func(_a): VFXSystem.recycle_vfx_to_pool(hit_node), CONNECT_ONE_SHOT)
				else:
					var tw = hit_node.create_tween()
					tw.tween_interval(1.0)
					tw.tween_callback(func(): VFXSystem.recycle_vfx_to_pool(hit_node))

	# Spawn 3D hit impact effect for execution skulls (huesos/dust púrpura)
	if type == "execution":
		var map_node = get_tree().get_first_node_in_group("map")
		if is_instance_valid(map_node) and map_node.get("sub_viewport") != null:
			var target_vp = map_node.sub_viewport
			var s_factor = 0.02
			var correction_z = map_node.correction_z if is_instance_valid(map_node) and "correction_z" in map_node else 1.41421356
			var impact_pos3d = Vector3(global_position.x * s_factor, 0.2, global_position.y * s_factor * correction_z)

			var puff = CPUParticles3D.new()
			puff.one_shot = true
			puff.lifetime = 0.7
			puff.preprocess = 0.0
			puff.amount = 26
			puff.speed_scale = 1.2
			puff.explosiveness = 0.9
			puff.lifetime_randomness = 0.4
			puff.direction = Vector3.UP
			puff.spread = 140.0
			puff.gravity = Vector3.DOWN * 9.0
			puff.initial_velocity_min = 4.0
			puff.initial_velocity_max = 11.0
			puff.scale_amount_min = 0.05
			puff.scale_amount_max = 0.13
			var g = Gradient.new()
			g.set_color(0, Color(0.8, 0.7, 0.95, 0.9))
			g.add_point(0.45, Color(0.5, 0.4, 0.75, 0.55))
			g.set_color(1, Color(0.1, 0.05, 0.2, 0.0))
			puff.color_ramp = g
			var dm = SphereMesh.new()
			dm.radius = 0.06
			puff.mesh = dm
			puff.position = impact_pos3d
			target_vp.add_child(puff)
			puff.emitting = true
			target_vp.create_tween().tween_callback(puff.queue_free).set_delay(0.8)

			if VFXSystem and VFXSystem.spawn_explosion:
				VFXSystem.spawn_explosion(Vector2(global_position.x, global_position.y), 0.5)

	# Spawn 3D hit impact effect for laser projectiles
	if type == "laser":
		var map_node = get_tree().get_first_node_in_group("map")
		if is_instance_valid(map_node) and map_node.get("sub_viewport") != null:
			var target_vp = map_node.sub_viewport
			if VFX_Laser_Hit_scene:
				var hit_node = VFXSystem.get_vfx_from_pool(VFX_Laser_Hit_scene)
				hit_node.name = "LaserHit3D_" + str(get_instance_id())
				target_vp.add_child(hit_node)
				
				var s_factor = 0.02
				var correction_z = map_node.correction_z if is_instance_valid(map_node) and "correction_z" in map_node else 1.41421356
				hit_node.position.x = global_position.x * s_factor
				hit_node.position.z = global_position.y * s_factor * correction_z
				hit_node.position.y = _aim_height()
				hit_node.scale = Vector3(1.5, 1.5, 1.5)
				
				var anim = hit_node.get_node_or_null("AnimationPlayer")
				if anim:
					anim.play("Init")
					anim.animation_finished.connect(func(_a): VFXSystem.recycle_vfx_to_pool(hit_node), CONNECT_ONE_SHOT)
				else:
					var tw = hit_node.create_tween()
					tw.tween_interval(1.0)
					tw.tween_callback(func(): VFXSystem.recycle_vfx_to_pool(hit_node))

	# Spawn 3D hit impact effect for siphon projectiles
	if type == "siphon":
		print("[SIPHON HIT] Spawning 3D hit effect")
		var map_node = get_tree().get_first_node_in_group("map")
		print("[SIPHON HIT] map_node = ", map_node)
		if is_instance_valid(map_node):
			print("[SIPHON HIT] map_node.sub_viewport = ", map_node.get("sub_viewport"))
		if is_instance_valid(map_node) and map_node.get("sub_viewport") != null:
			var target_vp = map_node.sub_viewport
			print("[SIPHON HIT] VFX_Siphon_Hit_scene = ", VFX_Siphon_Hit_scene)
			if VFX_Siphon_Hit_scene:
				var hit_node = VFXSystem.get_vfx_from_pool(VFX_Siphon_Hit_scene)
				print("[SIPHON HIT] hit_node = ", hit_node)
				if is_instance_valid(hit_node):
					hit_node.name = "SiphonHit3D_" + str(get_instance_id())
					target_vp.add_child(hit_node)
					
					var s_factor = 0.02
					var correction_z = map_node.correction_z if is_instance_valid(map_node) and "correction_z" in map_node else 1.41421356
					hit_node.position.x = global_position.x * s_factor
					hit_node.position.z = global_position.y * s_factor * correction_z
					hit_node.position.y = _aim_height()
					hit_node.scale = Vector3(1.5, 1.5, 1.5)
					
					var anim = hit_node.get_node_or_null("AnimationPlayer")
					if anim:
						anim.play("Init")
						anim.animation_finished.connect(func(_a): VFXSystem.recycle_vfx_to_pool(hit_node), CONNECT_ONE_SHOT)
					else:
						var tw = hit_node.create_tween()
						tw.tween_interval(1.0)
						tw.tween_callback(func(): VFXSystem.recycle_vfx_to_pool(hit_node))
				else:
					print("[SIPHON HIT ERROR] Failed to get VFX from pool!")
			else:
				print("[SIPHON HIT ERROR] VFX_Siphon_Hit_scene is empty!")
		else:
			print("[SIPHON HIT DEBUG] No map node or sub_viewport")

	# Spawn explosion effect for missile/ice_missile projectiles
	if type == "missile" or type == "ice_missile":
		var map_node = get_tree().get_first_node_in_group("map")
		
		# Explosion 3D via VFX pool
		if is_instance_valid(map_node) and map_node.get("sub_viewport") != null:
			var target_vp = map_node.sub_viewport
			if VFX_Hit_fire_1_scene:
				var hit_node = VFXSystem.get_vfx_from_pool(VFX_Hit_fire_1_scene)
				if is_instance_valid(hit_node):
					hit_node.name = "MissileExplosion3D_" + str(get_instance_id())
					target_vp.add_child(hit_node)
					
					var s_factor = 0.02
					var correction_z = map_node.correction_z if is_instance_valid(map_node) and "correction_z" in map_node else 1.41421356
					hit_node.position.x = global_position.x * s_factor
					hit_node.position.z = global_position.y * s_factor * correction_z
					hit_node.position.y = _aim_height()
					
					var explosion_scale = 1.8 if type == "missile" else 1.5
					hit_node.scale = Vector3(explosion_scale, explosion_scale, explosion_scale)
					
					if type == "ice_missile":
						for c in hit_node.get_children():
							if c is MeshInstance3D and c.get("material_override"):
								c.material_override.albedo_color = Color(0.4, 0.7, 2.0)
					
					var anim = hit_node.get_node_or_null("AnimationPlayer")
					if anim:
						anim.play("Init")
						anim.animation_finished.connect(func(_a): VFXSystem.recycle_vfx_to_pool(hit_node), CONNECT_ONE_SHOT)
					else:
						var tw = hit_node.create_tween()
						tw.tween_interval(1.0)
						tw.tween_callback(func(): VFXSystem.recycle_vfx_to_pool(hit_node))

	if type == "emp" and not _is_exploding:
		_is_exploding = true
		velocity = Vector2.ZERO
		collision_mask = 0
		collision_layer = 0
		var tw = create_tween().set_parallel(true)
		if is_instance_valid(sprite):
			tw.tween_property(sprite, "scale", sprite.scale * 3.0, 0.25)
			tw.tween_property(sprite, "modulate:a", 0.0, 0.25)
		await tw.finished
	queue_free()

# v411: Altura 3D a la que debe volar el proyectil o spawnear su impacto.
# Se usa la altura del objetivo (jugador/enemigo común) en lugar de la del dueño,
# para que los bosses (escala mayor) no parezcan disparar al aire.
func _aim_height() -> float:
	if is_instance_valid(_target_node) and is_instance_valid(_target_node.get("world_root_3d")):
		return _target_node.world_root_3d.position.y
	var pl = get_tree().get_first_node_in_group("player")
	if is_instance_valid(pl) and is_instance_valid(pl.get("world_root_3d")):
		return pl.world_root_3d.position.y
	if is_instance_valid(_owner_node) and is_instance_valid(_owner_node.get("world_root_3d")):
		return _owner_node.world_root_3d.position.y
	return 1.0

func _find_target():
	if target_id == "": return
	
	if NetworkManager and target_id == str(NetworkManager.my_socket_id):
		_target_node = get_tree().get_first_node_in_group("player")
		if is_instance_valid(_target_node): return

	var _world_ref = get_tree().get_first_node_in_group("world_node")
	if is_instance_valid(_world_ref):
		if _world_ref.get("remote_players") != null and _world_ref.remote_players.has(target_id):
			_target_node = _world_ref.remote_players.get(target_id)
			if is_instance_valid(_target_node): return

	var entities = get_tree().get_nodes_in_group("entities")
	for e in entities:
		if e.has_method("get") and str(e.get("entity_id")) == target_id:
			_target_node = e
			return
			
	if _target_node == null:
		_target_node = get_tree().get_first_node_in_group("player")

func _on_area_entered(area):
	if _has_hit: return
	if area.is_in_group("altar") and owner_type == "enemy":
		_has_hit = true
		if area.has_method("_spawn_damage_text"):
			area.call("_spawn_damage_text", str(int(damage)), Color(1.0, 0.3, 0.3))
		if NetworkManager:
			print("[PROJ] Impactando Altar con daño: ", damage)
			NetworkManager.send_event("altarHit", {"damage": damage})
		_explode()

func _safe_float(val, default: float = 0.0) -> float:
	if val == null:
		return default
	var val_type = typeof(val)
	if val_type == TYPE_INT or val_type == TYPE_FLOAT:
		return float(val)
	elif val_type == TYPE_STRING:
		return val.to_float()
	elif val_type == TYPE_BOOL:
		return 1.0 if val else 0.0
	return default

func _predict_local_heal(target: Node2D, amount: float):
	if not is_instance_valid(target): return

	# Bonus de talentos de Curación del atacante/caster
	var heal_mult := 1.0
	var heal_flat := 0.0
	var ts = get_tree().get_first_node_in_group("talent_system")
	if is_instance_valid(ts) and ts.has_method("get_bonuses"):
		var bonuses = ts.get_bonuses()
		heal_mult += float(bonuses.get("heal_pct", 0.0))
		heal_flat += float(bonuses.get("heal_pct_flat", 0.0))
	amount = maxf(0.0, amount * heal_mult + heal_flat)

	var heal_shield = 0.0
	var heal_hp = 0.0
	
	# Curar escudo primero
	if "current_shield" in target and "max_shield" in target:
		var sh_needed = target.max_shield - target.current_shield
		if sh_needed > 0.0:
			heal_shield = min(amount, sh_needed)
			target.current_shield += heal_shield
			amount -= heal_shield
			
	# Curar vida con lo restante
	if amount > 0.0 and "current_hp" in target and "max_hp" in target:
		var hp_needed = target.max_hp - target.current_hp
		if hp_needed > 0.0:
			heal_hp = min(amount, hp_needed)
			target.current_hp += heal_hp
			
	# Disparar texto flotante
	if heal_shield > 0.0:
		if target.has_method("_spawn_damage_text"):
			target.call("_spawn_damage_text", "+" + str(int(heal_shield)), Color(0.0, 0.9, 0.9)) # Celeste
	if heal_hp > 0.0:
		if target.has_method("_spawn_damage_text"):
			target.call("_spawn_damage_text", "+" + str(int(heal_hp)), Color.GREEN) # Verde
		
	# Actualizar etiquetas de vida/escudo y stats locales
	if target.has_method("_update_tags"):
		target.call("_update_tags")
	if target.is_in_group("player") and target.has_method("_emit_stats"):
		target.call("_emit_stats")

# ═══════════════════════════════════════════════════════
# EVOLUCIÓN VISUAL "MAESTRÍA DE MUNICIÓN" (5 nodos en nivel 2 = 10/10)
# - Aplica a TODAS las municiones: laser, missile, ice_missile, mine,
#   orbital_mine, siphon, shield_steal, life_steal, emp, electron,
#   bomb, melee, heal.
# - JAMÁS modifica el tamaño (scale) ni la hitbox del proyectil.
# - Usa un Node3D hermano (_mst_fx_root) para no contaminar el object pool
#   y mantener escala consistente en todas las municiones.
# ═══════════════════════════════════════════════════════

const MASTERY_AMMO_TYPES = [
	"laser", "missile", "ice_missile", "mine", "orbital_mine",
	"siphon", "shield_steal", "life_steal", "emp", "electron",
	"bomb", "melee", "heal"
]

static func _ensure_mastery_vfx_cache() -> void:
	if _mst_init:
		return
	_mst_init = true

	_mst_ring_mesh = TorusMesh.new()
	_mst_ring_mesh.inner_radius = 0.50
	_mst_ring_mesh.outer_radius = 0.62
	_mst_ring_mesh.rings = 20
	_mst_ring_mesh.ring_segments = 8

	_mst_trail_mesh = BoxMesh.new()
	_mst_trail_mesh.size = Vector3(0.22, 0.16, 1.45)

	_mst_spark_mesh = BoxMesh.new()
	_mst_spark_mesh.size = Vector3(0.14, 0.14, 0.44)

	_mst_flash_mesh = TorusMesh.new()
	_mst_flash_mesh.inner_radius = 0.48
	_mst_flash_mesh.outer_radius = 0.66
	_mst_flash_mesh.rings = 20
	_mst_flash_mesh.ring_segments = 8

static func _get_mastery_mat(key: String, color: Color, is_emission: bool = false, emission_energy: float = 8.0) -> StandardMaterial3D:
	if _mst_mat_cache.has(key):
		return _mst_mat_cache[key]
	var mat = StandardMaterial3D.new()
	if is_emission:
		mat.albedo_color = color
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = emission_energy
	else:
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = color
	_mst_mat_cache[key] = mat
	return mat

static func _get_mastery_palette(ammo_type: String) -> Array:
	match ammo_type:
		"laser": return [Color(2.2, 1.55, 0.20, 0.95), Color(2.5, 2.25, 0.95, 1.0)]
		"missile": return [Color(2.1, 0.45, 2.4, 0.95), Color(2.4, 1.55, 0.35, 1.0)]
		"ice_missile": return [Color(0.35, 1.9, 2.6, 0.95), Color(2.0, 2.4, 2.8, 1.0)]
		"mine", "orbital_mine": return [Color(2.3, 0.28, 1.7, 0.95), Color(2.4, 1.85, 0.35, 1.0)]
		"siphon", "shield_steal", "life_steal": return [Color(1.45, 0.35, 2.5, 0.95), Color(0.35, 2.35, 1.35, 1.0)]
		"emp": return [Color(0.25, 2.1, 2.6, 0.95), Color(2.1, 2.5, 2.8, 1.0)]
		"electron", "bomb": return [Color(0.55, 1.2, 2.6, 0.95), Color(2.2, 2.4, 2.8, 1.0)]
		"melee": return [Color(2.4, 0.35, 0.55, 0.95), Color(2.5, 1.95, 0.45, 1.0)]
		"heal": return [Color(0.35, 2.4, 1.05, 0.95), Color(2.4, 2.15, 0.65, 1.0)]
		_: return [Color(2.2, 1.65, 0.25, 0.95), Color(2.4, 2.3, 1.0, 1.0)]

func _is_local_player_projectile() -> bool:
	var p = get_tree().get_first_node_in_group("player")
	if not is_instance_valid(p):
		return false
	if is_instance_valid(_owner_node) and _owner_node == p:
		return true
	var p_id = str(p.get("entity_id")) if "entity_id" in p else ""
	if p_id != "" and owner_id != "" and owner_id == p_id:
		return true
	return false

func _try_apply_ammo_mastery_vfx() -> void:
	_is_mastered_ammo = false
	if not (type in MASTERY_AMMO_TYPES):
		return
	if not _is_local_player_projectile():
		return
	var ts = get_tree().get_first_node_in_group("talent_system")
	if not is_instance_valid(ts) or not ts.has_method("is_ammo_mastered"):
		return
	if not ts.is_ammo_mastered(type):
		return

	_ensure_mastery_vfx_cache()
	_is_mastered_ammo = true
	var pal = _get_mastery_palette(type)
	_mst_color_main = pal[0]
	_mst_color_sec = pal[1]
	_mst_trail_accum = 0.0
	_mst_spark_accum = 0.0

	var mat_main = _get_mastery_mat(type + "_main", _mst_color_main, false)
	var mat_sec = _get_mastery_mat(type + "_sec", _mst_color_sec, false)
	var mat_body = _get_mastery_mat(type + "_body", Color(_mst_color_main.r * 0.55, _mst_color_main.g * 0.55, _mst_color_main.b * 0.55, 1.0), true, 7.5)

	# 1) Cambio de color / emisión del asset original (guardando para restaurar en pool)
	if is_instance_valid(world_root_3d) and not world_root_3d.has_meta("pool_scene_path"):
		_tint_procedural_meshes_mastery(world_root_3d, mat_body)
	if is_instance_valid(sprite):
		_mst_saved_sprite_modulate = sprite.modulate
		_mst_sprite_tinted = true
		sprite.modulate = Color(min(_mst_color_main.r, 1.8), min(_mst_color_main.g, 1.8), min(_mst_color_main.b, 1.8), 1.0)

	# 2) Contenedor hermano 3D en el SubViewport (no contamina pool y no hereda scale del laser)
	var map_node = get_tree().get_first_node_in_group("map")
	if is_instance_valid(map_node) and map_node.get("sub_viewport") != null:
		var target_vp = map_node.sub_viewport
		var s_factor = map_node.scale_factor if "scale_factor" in map_node else 0.02
		var correction_z = map_node.correction_z if "correction_z" in map_node else 1.41421356
		var start_pos_3d = world_root_3d.position if is_instance_valid(world_root_3d) else Vector3(global_position.x * s_factor, _aim_height(), global_position.y * s_factor * correction_z)

		_mst_fx_root = Node3D.new()
		_mst_fx_root.name = "MasteryFX_" + str(get_instance_id())
		_mst_fx_root.position = start_pos_3d
		target_vp.add_child(_mst_fx_root)

		# Doble anillo orbital contrarrotante bien notorio (aura de maestría)
		_mst_ring_a = MeshInstance3D.new()
		_mst_ring_a.mesh = _mst_ring_mesh
		_mst_ring_a.material_override = mat_main
		_mst_ring_a.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_mst_ring_a.rotation.x = 0.45
		_mst_fx_root.add_child(_mst_ring_a)

		_mst_ring_b = MeshInstance3D.new()
		_mst_ring_b.mesh = _mst_ring_mesh
		_mst_ring_b.material_override = mat_sec
		_mst_ring_b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_mst_ring_b.rotation.z = -0.55
		_mst_ring_b.scale = Vector3(0.86, 1.0, 0.86)
		_mst_fx_root.add_child(_mst_ring_b)

		# Luz maestra vibrante
		_mst_light = OmniLight3D.new()
		_mst_light.light_color = Color(clampf(_mst_color_main.r, 0.0, 1.0), clampf(_mst_color_main.g, 0.0, 1.0), clampf(_mst_color_main.b, 0.0, 1.0))
		_mst_light.light_energy = 5.5
		_mst_light.omni_range = 7.5
		_mst_fx_root.add_child(_mst_light)

		# Flash de ignición al nacer
		_spawn_mastery_ring_pulse(target_vp, start_pos_3d, mat_sec, 4.2, 0.24)

func _tint_procedural_meshes_mastery(node: Node, mat: StandardMaterial3D) -> void:
	if node is MeshInstance3D:
		_mst_saved_mats.append({ "mesh": node, "mat": node.material_override })
		node.material_override = mat
	for ch in node.get_children():
		_tint_procedural_meshes_mastery(ch, mat)

func _spawn_mastery_ring_pulse(target_vp: Node, pos_3d: Vector3, mat: StandardMaterial3D, end_scale: float, duration: float) -> void:
	if not is_instance_valid(target_vp):
		return
	var flash = MeshInstance3D.new()
	flash.mesh = _mst_flash_mesh
	flash.material_override = mat
	flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flash.position = pos_3d
	target_vp.add_child(flash)
	var tw = target_vp.create_tween()
	tw.set_parallel(true)
	tw.tween_property(flash, "scale", Vector3(end_scale, 1.0, end_scale), duration)
	tw.chain().tween_callback(flash.queue_free)

func _update_mastery_vfx(delta: float, active_map: Node, pos_3d: Vector3, yaw_3d: float) -> void:
	if is_instance_valid(_mst_fx_root):
		_mst_fx_root.position = pos_3d
		if is_instance_valid(_mst_ring_a):
			_mst_ring_a.rotation.y += delta * 5.2
			_mst_ring_a.rotation.z += delta * 2.1
		if is_instance_valid(_mst_ring_b):
			_mst_ring_b.rotation.y -= delta * 6.4
			_mst_ring_b.rotation.x += delta * 2.8
		if is_instance_valid(_mst_light):
			var pulse = 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.018)
			_mst_light.light_energy = 4.2 + pulse * 3.8

	var target_vp = active_map.sub_viewport if is_instance_valid(active_map) and active_map.get("sub_viewport") != null else null
	if not is_instance_valid(target_vp):
		return

	var mat_main = _get_mastery_mat(type + "_main", _mst_color_main, false)
	var mat_sec = _get_mastery_mat(type + "_sec", _mst_color_sec, false)

	# Estela maestra continua mientras recorre distancia
	if velocity.length_squared() > 25.0:
		_mst_trail_accum += delta
		if _mst_trail_accum >= 0.022:
			_mst_trail_accum = 0.0
			var seg = MeshInstance3D.new()
			seg.mesh = _mst_trail_mesh
			seg.material_override = mat_main
			seg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			seg.position = pos_3d
			seg.rotation.y = yaw_3d
			target_vp.add_child(seg)
			var tw = target_vp.create_tween()
			tw.tween_property(seg, "scale", Vector3(0.05, 0.05, 1.8), 0.30)
			tw.tween_callback(seg.queue_free)

		# Chispas maestras en vuelo
		_mst_spark_accum += delta
		if _mst_spark_accum >= 0.05:
			_mst_spark_accum = 0.0
			var sp = MeshInstance3D.new()
			sp.mesh = _mst_spark_mesh
			sp.material_override = mat_sec
			sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var jitter = Vector3(randf_range(-0.48, 0.48), randf_range(-0.22, 0.34), randf_range(-0.48, 0.48))
			sp.position = pos_3d + jitter * 0.6
			sp.rotation = Vector3(randf_range(-1.3, 1.3), randf_range(0.0, TAU), randf_range(-1.3, 1.3))
			target_vp.add_child(sp)
			var tw = target_vp.create_tween()
			tw.set_parallel(true)
			tw.tween_property(sp, "position", sp.position + jitter * 2.1 + Vector3(0, 0.36, 0), 0.24)
			tw.tween_property(sp, "scale", Vector3(0.04, 0.04, 0.04), 0.24)
			tw.chain().tween_callback(sp.queue_free)

func _cleanup_mastery_vfx() -> void:
	# Restaurar materiales originales en caso de mallas procedurales
	for entry in _mst_saved_mats:
		var m = entry.get("mesh")
		if is_instance_valid(m):
			m.material_override = entry.get("mat")
	_mst_saved_mats.clear()

	if _mst_sprite_tinted and is_instance_valid(sprite):
		sprite.modulate = _mst_saved_sprite_modulate
	_mst_sprite_tinted = false

	# Flash maestro de impacto/expiración si había un fx activo
	if _is_mastered_ammo and is_instance_valid(_mst_fx_root):
		var parent_vp = _mst_fx_root.get_parent()
		if is_instance_valid(parent_vp):
			var mat_sec = _get_mastery_mat(type + "_sec", _mst_color_sec, false)
			_spawn_mastery_ring_pulse(parent_vp, _mst_fx_root.position, mat_sec, 5.0, 0.26)

	if is_instance_valid(_mst_fx_root):
		_safe_free_3d_node(_mst_fx_root)
	_mst_fx_root = null
	_mst_ring_a = null
	_mst_ring_b = null
	_mst_light = null
	_is_mastered_ammo = false
